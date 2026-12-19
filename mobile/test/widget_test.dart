import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:elogbook_mobile/catat_splash_screen.dart';
import 'package:elogbook_mobile/data/mobile_api.dart';
import 'package:elogbook_mobile/dashboard_screen.dart';
import 'package:elogbook_mobile/main.dart';
import 'package:elogbook_mobile/app_scroll_behavior.dart';
import 'package:elogbook_mobile/services/chat_media_cache.dart';
import 'package:elogbook_mobile/services/clock_in_location.dart';
import 'package:elogbook_mobile/services/pdf_exporter.dart';
import 'package:elogbook_mobile/widgets/apple_physics.dart';
import 'package:elogbook_mobile/widgets/app_status_dialog.dart';
import 'package:elogbook_mobile/widgets/whatsapp_media_preview.dart';

class _FakeSplashAudioController implements SplashAudioController {
  _FakeSplashAudioController({this.playError, this.splitCues = false});

  bool configured = false;
  bool prepared = false;
  final bool splitCues;
  int introCueCount = 0;
  int bookCueCount = 0;
  int meowCueCount = 0;
  Exception? playError;
  int stopCount = 0;
  bool disposed = false;

  @override
  bool get hasSplitCues => splitCues;

  @override
  Future<void> configure() async {
    configured = true;
  }

  @override
  Future<void> prepare() async {
    prepared = true;
  }

  @override
  Future<void> playIntroCue() async {
    introCueCount++;
    final error = playError;
    if (error != null) {
      playError = null;
      throw error;
    }
  }

  @override
  Future<void> playBookSpreadCue() async {
    bookCueCount++;
  }

  @override
  Future<void> playMeowCue() async {
    meowCueCount++;
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

void main() {
  test(
    'logbook create, edit and AI requests carry real file uploads',
    () async {
      final requests = <http.Request>[];
      final api = MobileApi(
        client: MockClient((request) async {
          requests.add(request);
          if (request.url.path.endsWith('/login')) {
            return http.Response(
              '{"token":"test-token","student":{"id":7}}',
              200,
            );
          }
          return http.Response('{"message":"Saved."}', 200);
        }),
        credentialStore: _MemoryCredentialStore(),
      );
      await api.signIn(
        serverUrl: 'https://api.example.test',
        email: 'student@example.test',
        password: 'password',
      );
      final file = MobileUpload(
        name: 'evidence.pdf',
        bytes: Uint8List.fromList([1, 2, 3]),
      );

      await api.aiHelp(
        description: 'Notes from today',
        activityDate: '2026-12-13',
        file: file,
      );
      expect(requests.last.url.path, '/api/mobile/logbook/ai-help');
      expect(requests.last.body, contains('name="use_file"'));
      expect(requests.last.body, contains('name="format"\r\n\r\nfree'));
      expect(requests.last.body, contains('filename="evidence.pdf"'));

      await api.aiHelp(
        description: '1. Fixed redirect route\n2. Tested on phone',
        activityDate: '2026-12-13',
      );
      expect(requests.last.body, contains('name="format"\r\n\r\nnumbered'));

      await api.createLogbook(
        date: '2026-12-13',
        weekNo: 4,
        description: 'Completed the test task.',
        attachments: [file],
      );
      expect(requests.last.url.path, '/api/mobile/logbooks');
      expect(requests.last.body, contains('name="week_no"\r\n\r\n4'));
      expect(requests.last.body, contains('name="attachments[]"'));

      await api.updateLogbook(
        id: 12,
        date: '2026-12-13',
        weekNo: 4,
        description: 'Updated the test task.',
        attachments: [file],
      );
      expect(requests.last.url.path, '/api/mobile/logbooks/12');
      expect(requests.last.method, 'POST');
      expect(requests.last.body, contains('Updated the test task.'));
    },
  );

  test(
    'attachment downloads authenticate only to the configured server',
    () async {
      final downloadRequests = <http.Request>[];
      final api = MobileApi(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/login')) {
            return http.Response(
              '{"token":"test-token","student":{"id":7}}',
              200,
            );
          }
          downloadRequests.add(request);
          return http.Response.bytes([9, 8, 7], 200);
        }),
        credentialStore: _MemoryCredentialStore(),
      );
      await api.signIn(
        serverUrl: 'https://api.example.test',
        email: 'student@example.test',
        password: 'password',
      );

      expect(
        await api.attachmentBytes('/uploads/evidence.png'),
        Uint8List.fromList([9, 8, 7]),
      );
      expect(
        downloadRequests.last.headers['authorization'],
        'Bearer test-token',
      );

      await api.attachmentBytes('https://cdn.example.test/evidence.png');
      expect(
        downloadRequests.last.headers.containsKey('authorization'),
        isFalse,
      );
    },
  );

  test('calendar day merge requests only the selected date', () async {
    final requests = <http.Request>[];
    final api = MobileApi(
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/login')) {
          return http.Response(
            '{"token":"test-token","student":{"id":7}}',
            200,
          );
        }
        return http.Response(
          '{"date":"2026-12-17","note":{"body":"Plan"},"tasks":[],"timeline":[]}',
          200,
        );
      }),
      credentialStore: _MemoryCredentialStore(),
    );

    await api.signIn(
      serverUrl: 'https://api.example.test',
      email: 'student@example.test',
      password: 'password',
    );
    await api.calendarDay(DateTime(2026, 12, 17));

    expect(requests.last.url.path, '/api/mobile/calendar/day');
    expect(requests.last.url.queryParameters, {'date': '2026-12-17'});
  });

  test(
    'saved local server address is ignored in favor of the Render service',
    () async {
      final requests = <http.Request>[];
      final credentials = _MemoryCredentialStore()
        .._values['mobile_api_base_url'] = 'http://127.0.0.1:8000'
        .._values['mobile_api_token'] = 'saved-token';
      final api = MobileApi(
        client: MockClient((request) async {
          requests.add(request);
          return http.Response('{"student":{"id":7}}', 200);
        }),
        credentialStore: credentials,
      );

      await api.restoreSession();

      expect(
        requests.single.url.origin,
        'https://elogbooksystem-5mov.onrender.com',
      );
      expect(requests.single.url.path, '/api/mobile/me');
    },
  );

  test(
    'all logbook pages are loaded before building the planner view',
    () async {
      final requestedPages = <String?>[];
      final api = MobileApi(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/login')) {
            return http.Response(
              '{"token":"test-token","student":{"id":7}}',
              200,
            );
          }
          requestedPages.add(request.url.queryParameters['page']);
          return http.Response(
            request.url.queryParameters['page'] == '1'
                ? '{"data":[{"id":1}],"current_page":1,"last_page":2}'
                : '{"data":[{"id":2}],"current_page":2,"last_page":2}',
            200,
          );
        }),
        credentialStore: _MemoryCredentialStore(),
      );
      await api.signIn(
        serverUrl: 'https://api.example.test',
        email: 'student@example.test',
        password: 'password',
      );

      final entries = await api.allLogbooks();

      expect(requestedPages, ['1', '2']);
      expect(entries.map((entry) => entry['id']), [1, 2]);
    },
  );

  test('server errors do not expose database exception details', () async {
    final api = MobileApi(
      client: MockClient(
        (_) async => http.Response(
          '{"message":"SQLSTATE[42P01]: relation personal_access_tokens does not exist"}',
          500,
        ),
      ),
      credentialStore: _MemoryCredentialStore(),
    );

    await expectLater(
      api.signIn(
        serverUrl: 'https://api.example.test',
        email: 'student@example.test',
        password: 'not-a-real-password',
      ),
      throwsA(
        isA<MobileApiException>().having(
          (error) => error.message,
          'message',
          'The server encountered an error. Please try again later or contact the administrator.',
        ),
      ),
    );
  });

  test('sendMessage retries without client_message_id if server returns 500', () async {
    final bodies = <Map<String, dynamic>>[];
    final api = MobileApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/login')) {
          return http.Response(
            '{"token":"test-token","student":{"id":7}}',
            200,
          );
        }
        final decoded = jsonDecode(request.body) as Map<String, dynamic>;
        bodies.add(decoded);
        if (decoded.containsKey('client_message_id')) {
          return http.Response(
            '{"message":"SQLSTATE[42703]: Undefined column client_message_id"}',
            500,
          );
        }
        return http.Response(
          '{"message":{"message_id":99,"message":"${decoded['message']}"}}',
          201,
        );
      }),
      credentialStore: _MemoryCredentialStore(),
    );

    await api.signIn(
      serverUrl: 'https://api.example.test',
      email: 'student@example.test',
      password: 'password',
    );

    final first = await api.sendMessage(
      conversationId: 12,
      message: 'First message',
      clientMessageId: '11111111-1111-4111-8111-111111111111',
    );
    final second = await api.sendMessage(
      conversationId: 12,
      message: 'Second message',
      clientMessageId: '22222222-2222-4222-8222-222222222222',
    );

    expect(bodies, hasLength(3));
    expect(bodies[0].containsKey('client_message_id'), isTrue);
    expect(bodies[1].containsKey('client_message_id'), isFalse);
    expect(bodies[2].containsKey('client_message_id'), isFalse);
    expect((first['message'] as Map)['message_id'], 99);
    expect((second['message'] as Map)['message'], 'Second message');
  });

  test('day-off requests use the mobile multipart API contract', () async {
    final requests = <http.Request>[];
    final api = MobileApi(
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/login')) {
          return http.Response(
            '{"token":"test-token","student":{"id":7}}',
            200,
          );
        }
        return http.Response('{"message":"Leave saved."}', 200);
      }),
      credentialStore: _MemoryCredentialStore(),
    );

    await api.signIn(
      serverUrl: 'https://api.example.test',
      email: 'student@example.test',
      password: 'password',
    );
    final result = await api.saveDayOff(
      type: 'Leave',
      date: '2025-01-10',
      note: 'Annual leave',
    );

    final request = requests.last;
    expect(request.url.path, '/api/mobile/attendance/day-off');
    expect(request.method, 'POST');
    expect(request.headers['content-type'], startsWith('multipart/form-data;'));
    expect(request.body, contains('name="day_off_type"'));
    expect(request.body, contains('name="leave_date"'));
    expect(request.body, contains('Annual leave'));
    expect(result['message'], 'Leave saved.');
  });

  test(
    'calendar schedule and task edits use persistent mobile API routes',
    () async {
      final requests = <http.Request>[];
      final api = MobileApi(
        client: MockClient((request) async {
          requests.add(request);
          if (request.url.path.endsWith('/login')) {
            return http.Response(
              '{"token":"test-token","student":{"id":7}}',
              200,
            );
          }
          return http.Response('{"item":{"id":12},"message":"Saved."}', 200);
        }),
        credentialStore: _MemoryCredentialStore(),
      );
      await api.signIn(
        serverUrl: 'https://api.example.test',
        email: 'student@example.test',
        password: 'password',
      );

      await api.createCalendarScheduleItem(
        date: '2026-12-15',
        kind: 'note',
        title: 'Review design',
        startTime: '09:00',
        endTime: '10:00',
        body: 'Check the calendar flow.',
      );
      expect(requests.last.url.path, '/api/mobile/calendar/schedule');
      expect(requests.last.method, 'POST');
      expect(requests.last.body, contains('"start_time":"09:00"'));

      await api.saveCalendarPin(date: '2026-12-15', type: 'image', imageId: 9);
      expect(requests.last.url.path, '/api/mobile/calendar/pin');
      expect(requests.last.method, 'PUT');
      expect(requests.last.body, contains('"image_id":9'));

      await api.updateCalendarScheduleItem(
        id: 12,
        date: '2026-12-15',
        kind: 'task',
        title: 'Submit report',
        startTime: '10:00',
        endTime: '11:00',
        imageId: 9,
      );
      expect(requests.last.url.path, '/api/mobile/calendar/schedule/12');
      expect(requests.last.method, 'PUT');
      expect(requests.last.body, contains('"image_id":9'));

      await api.updateTask(
        id: 14,
        title: 'Updated report',
        dueDate: '2026-12-15',
      );
      expect(requests.last.url.path, '/api/mobile/tasks/14');
      expect(requests.last.method, 'PUT');

      await api.deleteCalendarScheduleItem(12);
      expect(requests.last.url.path, '/api/mobile/calendar/schedule/12');
      expect(requests.last.method, 'DELETE');

      await api.deleteCalendarPin(date: '2026-12-15');
      expect(requests.last.url.path, '/api/mobile/calendar/pin');
      expect(requests.last.method, 'DELETE');
    },
  );

  testWidgets('app uses no-stretch bouncing scroll behavior', (tester) async {
    await tester.pumpWidget(
      ELogbookApp(
        api: _FakeMobileApi(),
        splashAudioController: _FakeSplashAudioController(),
      ),
    );
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.scrollBehavior, isA<AppScrollBehavior>());
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign-in connects to the student dashboard', (tester) async {
    final api = _FakeMobileApi();
    await tester.pumpWidget(
      ELogbookApp(
        api: api,
        splashAudioController: _FakeSplashAudioController(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in with your eLogBook account.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('email-field')),
      'student@example.test',
    );
    await tester.enterText(find.byKey(const Key('password-field')), 'password');
    await tester.ensureVisible(find.byKey(const Key('sign-in')));
    await tester.tap(find.byKey(const Key('sign-in')));
    await tester.pumpAndSettle();

    expect(api.signInCalls, 1);
    expect(find.text('Hi, Alya'), findsOneWidget);
    expect(find.text("Today's logbook is open"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('splash transitions to the real sign-in screen', (tester) async {
    final splashAudio = _FakeSplashAudioController();
    await tester.pumpWidget(
      ELogbookApp(api: _FakeMobileApi(), splashAudioController: splashAudio),
    );

    expect(find.byKey(const Key('splash-screen')), findsOneWidget);
    expect(find.byKey(const Key('mobile-sign-in-screen')), findsNothing);

    await tester.pump();
    for (var frame = 0; frame < 20 && !splashAudio.prepared; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(splashAudio.prepared, isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final splashOpacity = tester
        .widget<FadeTransition>(find.byKey(const Key('splash-entrance-fade')))
        .opacity
        .value;
    final splashScale = tester
        .widget<ScaleTransition>(find.byKey(const Key('splash-entrance-scale')))
        .scale
        .value;
    expect(splashOpacity, greaterThan(0));
    expect(splashOpacity, lessThan(1));
    expect(splashScale, greaterThan(0.94));
    expect(splashScale, lessThan(1));

    for (var frame = 0; frame < 300; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      final exitOpacity = tester
          .widget<FadeTransition>(find.byKey(const Key('splash-exit-fade')))
          .opacity
          .value;
      if (exitOpacity < 1) break;
    }
    final splashExitOpacity = tester
        .widget<FadeTransition>(find.byKey(const Key('splash-exit-fade')))
        .opacity
        .value;
    final splashExitScale = tester
        .widget<ScaleTransition>(find.byKey(const Key('splash-exit-scale')))
        .scale
        .value;
    expect(splashExitOpacity, greaterThan(0));
    expect(splashExitOpacity, lessThan(1));
    expect(splashExitScale, greaterThan(0.9));
    expect(splashExitScale, lessThan(1));

    await tester.pumpAndSettle();

    expect(find.byKey(const Key('splash-screen')), findsNothing);
    expect(find.byKey(const Key('mobile-sign-in-screen')), findsOneWidget);
    expect(find.byKey(const Key('server-url')), findsNothing);
    expect(find.byKey(const Key('email-field')), findsOneWidget);
    expect(find.byKey(const Key('password-field')), findsOneWidget);
    expect(splashAudio.configured, isTrue);
    expect(splashAudio.prepared, isTrue);
    expect(splashAudio.introCueCount, 1);
    expect(splashAudio.bookCueCount, 0);
    expect(splashAudio.meowCueCount, 0);
    expect(splashAudio.stopCount, 1);
    expect(splashAudio.disposed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('splash continues when audio playback is blocked', (
    tester,
  ) async {
    final splashAudio = _FakeSplashAudioController(
      playError: Exception('NotAllowedError'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CatatSplashScreen(
          audioController: splashAudio,
          nextScreenBuilder: () async =>
              const Scaffold(body: Text('Splash finished')),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('splash-enable-audio')), findsNothing);
    expect(find.text('Splash finished'), findsOneWidget);
    expect(splashAudio.introCueCount, 1);
    expect(tester.takeException(), isNotNull);
  });

  testWidgets('split splash cues fire once at their animation progress', (
    tester,
  ) async {
    final splashAudio = _FakeSplashAudioController(splitCues: true);
    await tester.pumpWidget(
      MaterialApp(
        home: CatatSplashScreen(
          audioController: splashAudio,
          nextScreenBuilder: () async =>
              const Scaffold(body: Text('Splash finished')),
        ),
      ),
    );

    await tester.pump();
    for (var frame = 0; frame < 20 && !splashAudio.prepared; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(splashAudio.prepared, isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 850));
    expect(splashAudio.introCueCount, 0);
    expect(splashAudio.bookCueCount, 1);
    expect(splashAudio.meowCueCount, 0);

    await tester.pump(const Duration(milliseconds: 1450));
    expect(splashAudio.bookCueCount, 1);
    expect(splashAudio.meowCueCount, 1);

    await tester.pumpAndSettle();
    expect(splashAudio.bookCueCount, 1);
    expect(splashAudio.meowCueCount, 1);
    expect(find.text('Splash finished'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dashboard fits a phone screen and has native mobile navigation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_appWithShell(_FakeMobileApi()));
      await tester.pumpAndSettle();

      expect(find.text('Hi, Alya'), findsOneWidget);
      final dashboardTitle = tester.widget<Text>(find.text('Hi, Alya'));
      expect(dashboardTitle.style?.fontFamily, 'Jost');
      expect(dashboardTitle.style?.fontSize, 28);
      expect(dashboardTitle.style?.fontWeight, FontWeight.w600);
      expect(find.byKey(const Key('dashboard-week-pulse')), findsOneWidget);
      expect(find.byKey(const Key('dashboard-bento-entries')), findsOneWidget);
      expect(
        find.byKey(const Key('dashboard-bento-attendance')),
        findsOneWidget,
      );
      expect(find.text('3 ready'), findsNothing);
      expect(find.text("Today's logbook is open"), findsOneWidget);
      expect(find.byKey(const Key('dashboard-new-entry')), findsOneWidget);
      expect(find.byKey(const Key('dashboard-ai-draft')), findsOneWidget);
      expect(find.byKey(const Key('clock-action')), findsOneWidget);
      expect(find.byKey(const Key('shift-mode-dropdown')), findsOneWidget);
      final orderedTabs = [
        'dock-logbook',
        'dock-calendar',
        'dock-home',
        'dock-attendance',
        'dock-chat',
      ].map((key) => tester.getCenter(find.byKey(Key(key))).dx).toList();
      for (var index = 1; index < orderedTabs.length; index++) {
        expect(orderedTabs[index - 1], lessThan(orderedTabs[index]));
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('dashboard shows a shimmer while loading data', (tester) async {
    final api = _DelayedDashboardApi();
    await tester.pumpWidget(_appWithShell(api));
    await tester.pump();

    expect(find.byKey(const Key('dashboard-skeleton')), findsOneWidget);

    api.dashboardCompleter.complete({
      'student': api.student,
      'attendance': {'status': 'not_clocked_in'},
      'stats': {'completed_entries': 0, 'pending_entries': 0},
      'deadlines': <JsonMap>[],
      'recent_entries': <JsonMap>[],
    });
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard-skeleton')), findsNothing);
    expect(find.text('Hi, Alya'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('animated dock keeps screen state when switching tabs', (
    tester,
  ) async {
    await tester.pumpWidget(_appWithShell(_FakeMobileApi()));
    await tester.pumpAndSettle();

    expect(find.text('Hi, Alya'), findsOneWidget);
    expect(find.byKey(const Key('dock-pill')), findsOneWidget);

    await tester.tap(find.byKey(const Key('dock-logbook')));
    await tester.pumpAndSettle();
    final searchField = find.byKey(const Key('logbook-search'));
    await tester.ensureVisible(searchField);
    await tester.enterText(searchField, 'keep this filter');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('dock-home')));
    await tester.pumpAndSettle();
    expect(find.text('Hi, Alya'), findsOneWidget);

    await tester.tap(find.byKey(const Key('dock-logbook')));
    await tester.pumpAndSettle();
    final editableText = find.descendant(
      of: searchField,
      matching: find.byType(EditableText),
    );
    expect(
      tester.widget<EditableText>(editableText).controller.text,
      'keep this filter',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dashboard error uses prototype styling without leaking details',
    (tester) async {
      final api = _FakeMobileApi()
        ..dashboardError = 'SQLSTATE private backend details';

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();

      expect(find.text('We couldn’t load your account'), findsOneWidget);
      expect(find.text('Check your connection and try again.'), findsOneWidget);
      expect(find.textContaining('SQLSTATE'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
    },
  );

  testWidgets('bottom dock opens logbook, calendar and chat', (tester) async {
    final api = _FakeMobileApi();
    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();
    expect(api.conversationCalls, 0);

    await tester.tap(find.byKey(const Key('dock-logbook')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('logbook-summary-title')), findsOneWidget);
    expect(find.byKey(const Key('daily-brief')), findsOneWidget);
    expect(find.text('No logbook entries yet'), findsOneWidget);
    expect(
      find.text('Submit a daily entry to start your logbook.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('dock-calendar')));
    await tester.pumpAndSettle();
    expect(find.text('MONTHLY OVERVIEW'), findsNothing);
    expect(find.textContaining('${DateTime.now().year}'), findsOneWidget);
    expect(find.byTooltip('Notifications'), findsOneWidget);
    expect(find.byKey(const Key('daily-brief')), findsOneWidget);

    await tester.tap(find.byKey(const Key('dock-attendance')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('daily-brief')), findsOneWidget);

    await tester.tap(find.byKey(const Key('dock-chat')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('daily-brief')), findsOneWidget);
    expect(api.conversationCalls, 1);
    expect(find.text('ASSIGNED SUPERVISORS'), findsNothing);
    expect(find.text('Messages'), findsWidgets);
    final messagesTitle = tester.widget<Text>(find.text('Messages').first);
    expect(messagesTitle.style?.fontFamily, 'Jost');
    expect(messagesTitle.style?.fontSize, 24);
    expect(messagesTitle.style?.fontWeight, FontWeight.w600);
    expect(find.text('2 contacts · Tap person to switch'), findsOneWidget);
    expect(find.byKey(const Key('messages-contact-lecturer')), findsNothing);
    expect(find.byKey(const Key('messages-contact-supervisor')), findsNothing);
    expect(find.byKey(const Key('messages-contact-toggle')), findsOneWidget);
    expect(find.text('Faculty Lecturer'), findsOneWidget);
    expect(find.byKey(const Key('message-input')), findsOneWidget);
    expect(find.byKey(const Key('messages-video-call')), findsNothing);
    expect(find.byKey(const Key('messages-contact-info')), findsOneWidget);
    expect(find.byKey(const Key('message-attachments')), findsOneWidget);
    expect(find.text('No messages yet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('messages-contact-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Company Supervisor'), findsOneWidget);

    await tester.tap(find.byKey(const Key('messages-contact-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Faculty Lecturer'), findsOneWidget);
    expect(find.byKey(const Key('send-message')), findsOneWidget);
  });

  testWidgets('empty server messages render a visible placeholder', (
    tester,
  ) async {
    final api = _FakeMobileApi()
      ..conversationMessages.add({
        'message': '',
        'sender_type': r'App\Models\Student',
        'sender_id': 7,
        'created_at': '2026-12-14 09:00:00',
      });

    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dock-chat')));
    await tester.pumpAndSettle();

    expect(find.text('Message unavailable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('messages group by date and support swipe-to-reply', (
    tester,
  ) async {
    final today = DateTime.now();
    final yesterday = today.subtract(const Duration(days: 1));
    final earlier = today.subtract(const Duration(days: 3));
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    String timestamp(DateTime date) =>
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} 09:00:00';
    final api = _FakeMobileApi()
      ..conversationMessages.addAll([
        {
          'message': 'Earlier weekly check-in',
          'sender_type': r'App\Models\Supervisor',
          'sender_id': 2,
          'created_at': timestamp(earlier),
        },
        {
          'message': 'Earlier architecture notes',
          'sender_type': r'App\Models\Supervisor',
          'sender_id': 2,
          'created_at': timestamp(earlier),
        },
        {
          'message': 'Earlier attachment feedback',
          'sender_type': r'App\Models\Supervisor',
          'sender_id': 2,
          'created_at': timestamp(earlier),
        },
        {
          'message': 'Yesterday progress update',
          'sender_type': r'App\Models\Supervisor',
          'sender_id': 2,
          'created_at': timestamp(yesterday),
        },
        {
          'message': 'Swipe this message to reply',
          'sender_type': r'App\Models\Supervisor',
          'sender_id': 2,
          'created_at': timestamp(today),
        },
      ]);

    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dock-chat')));
    await tester.pumpAndSettle();

    final thread = find.byKey(const ValueKey('messages-thread-0'));
    await tester.drag(thread, const Offset(0, 1000));
    await tester.pumpAndSettle();
    expect(
      find.text(
        '${weekdays[earlier.weekday - 1]}, ${earlier.day.toString().padLeft(2, '0')} ${months[earlier.month - 1]}',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('messages-jump-latest')), findsOneWidget);

    await tester.tap(find.byKey(const Key('messages-jump-latest')));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.byKey(const Key('message-date-Today')), findsOneWidget);

    final message = find.text('Swipe this message to reply');
    await tester.ensureVisible(message);
    await tester.drag(message, const Offset(95, 0));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('messages-reply-preview')), findsOneWidget);
    expect(find.text('Swipe this message to reply'), findsNWidgets(2));
    await tester.tap(find.byKey(const Key('dismiss-message-reply')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('messages-reply-preview')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('logbook list groups by latest week and filters by week', (
    tester,
  ) async {
    final api = _FakeMobileApi()
      ..createdEntries.addAll([
        {
          'id': 1,
          'date': '2026-12-01',
          'description': 'Earlier week task notes',
          'supervisor_status': 'validated',
          'week': 1,
          'attachments': <JsonMap>[],
        },
        {
          'id': 2,
          'date': '2026-12-08',
          'description': 'Latest week task notes',
          'supervisor_status': 'pending',
          'week': 2,
          'attachments': [
            {'id': 8},
          ],
        },
      ]);

    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dock-logbook')));
    await tester.pumpAndSettle();

    expect(find.text('Latest week task notes'), findsOneWidget);
    expect(find.text('Earlier week task notes'), findsNothing);
    expect(find.byKey(const Key('logbook-week-2')), findsOneWidget);
    expect(find.text('No files'), findsNothing);
    expect(find.text('1 file'), findsOneWidget);

    await tester.tap(find.byKey(const Key('logbook-week-1')));
    await tester.pumpAndSettle();

    expect(find.text('Earlier week task notes'), findsOneWidget);
    expect(find.text('Latest week task notes'), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('logbook-week-all')));
    await tester.tap(find.byKey(const Key('logbook-week-all')));
    await tester.pumpAndSettle();
    expect(find.text('Earlier week task notes'), findsOneWidget);
    expect(find.text('Latest week task notes'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('logbook-search'))).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const Key('logbook-new-entry'))).dy,
      ),
    );

    await tester.enterText(
      find.byKey(const Key('logbook-search')),
      'not present in the logbook',
    );
    await tester.pumpAndSettle();
    expect(find.text('No matching entries'), findsOneWidget);
    expect(find.byKey(const Key('logbook-search-clear')), findsOneWidget);
    expect(find.byKey(const Key('logbook-reset-filter')), findsOneWidget);

    await tester.tap(find.byKey(const Key('logbook-search-clear')));
    await tester.pumpAndSettle();
    expect(find.text('Earlier week task notes'), findsOneWidget);
    expect(find.text('Latest week task notes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('logbook shows real week states and saves working-day changes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = _FakeMobileApi()
      ..plannerResponse = {
        'start_date': '2026-12-07',
        'total_weeks': 1,
        'working_days': [1, 2, 3, 4, 5],
        'weeks': [
          {
            'number': 1,
            'start': '2026-12-07',
            'end': '2026-12-13',
            'required': 5,
            'done': 1,
            'missing': 2,
            'percent': 20,
            'status': 'current',
            'is_current': true,
            'days': [
              {
                'date': '2026-12-07',
                'state': 'done',
                'extra': false,
                'entry_ids': [1],
              },
              {
                'date': '2026-12-08',
                'state': 'today',
                'extra': false,
                'entry_ids': <int>[],
              },
              {
                'date': '2026-12-09',
                'state': 'missing',
                'extra': false,
                'entry_ids': <int>[],
              },
              {
                'date': '2026-12-10',
                'state': 'upcoming',
                'extra': false,
                'entry_ids': <int>[],
              },
              {
                'date': '2026-12-11',
                'state': 'upcoming',
                'extra': false,
                'entry_ids': <int>[],
              },
            ],
          },
        ],
      };
    api.createdEntries.add({
      'id': 1,
      'date': '2026-12-07',
      'description': 'Reviewed the inventory reconciliation workflow.',
      'supervisor_status': 'pending',
      'week': 1,
      'editable': true,
      'attachments': [
        {
          'id': 8,
          'name': 'inventory-photo.jpg',
          'url': '/uploads/inventory-photo.jpg',
          'kind': 'image',
        },
      ],
      'feedback': [
        {
          'comment': 'Please add the review outcome.',
          'date': '2026-12-08',
          'reviewer': 'Supervisor',
        },
      ],
    });

    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dock-logbook')));
    await tester.pumpAndSettle();

    expect(find.text('Week 1'), findsOneWidget);
    expect(find.byKey(const Key('logbook-week-header')), findsOneWidget);
    expect(find.text('Logged'), findsOneWidget);
    expect(find.text('Missing'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    await tester.tap(find.byKey(const Key('logbook-day-2026-12-07')));
    await tester.pumpAndSettle();
    expect(find.text('View details'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('AI help'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('logbook-search')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const Key('logbook-search'))).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const Key('logbook-daily-card'))).dy,
      ),
    );
    expect(find.text('inventory-photo.jpg'), findsAtLeastNWidgets(1));
    expect(find.text('Supervisor feedback'), findsOneWidget);
    expect(find.text('Please add the review outcome.'), findsOneWidget);

    await Scrollable.ensureVisible(
      tester.element(find.text('View details')),
      alignment: 0.75,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('View details'));
    await tester.pumpAndSettle();
    expect(find.text('WEEK 1'), findsOneWidget);
    expect(find.text('Hours logged'), findsOneWidget);
    expect(find.text('DAILY SUMMARY'), findsOneWidget);
    expect(find.text('Edit entry'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Schedule:'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sat').first);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(api.savedWorkingDays, [1, 2, 3, 4, 5, 6]);

    await tester.ensureVisible(
      find.byKey(const Key('logbook-status-Needs revision')),
    );
    await tester.tap(find.byKey(const Key('logbook-status-Needs revision')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('logbook-day-2026-12-09')), findsOneWidget);
    expect(find.byKey(const Key('logbook-day-2026-12-07')), findsNothing);

    await tester.drag(
      find.byKey(const Key('logbook-status-list')),
      const Offset(500, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('logbook-status-All')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('logbook-search')),
      'inventory-photo.jpg',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('logbook-day-2026-12-07')), findsOneWidget);
    expect(find.byKey(const Key('logbook-day-2026-12-09')), findsNothing);
    await tester.tap(find.byKey(const Key('logbook-search-clear')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'logbook cards stay calm on scroll, pop on tap or pill, and open pass pager on second tap',
    (tester) async {
      tester.view.physicalSize = const Size(390, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _FakeMobileApi()
        ..plannerResponse = {
          'start_date': '2026-12-07',
          'total_weeks': 1,
          'working_days': [1, 2, 3, 4, 5],
          'weeks': [
            {
              'number': 1,
              'start': '2026-12-07',
              'end': '2026-12-13',
              'required': 5,
              'done': 1,
              'missing': 1,
              'percent': 20,
              'status': 'current',
              'is_current': true,
              'days': [
                {
                  'date': '2026-12-07',
                  'state': 'done',
                  'extra': false,
                  'entry_ids': [1],
                },
                {
                  'date': '2026-12-08',
                  'state': 'today',
                  'extra': false,
                  'entry_ids': <int>[],
                },
                {
                  'date': '2026-12-09',
                  'state': 'missing',
                  'extra': false,
                  'entry_ids': <int>[],
                },
                {
                  'date': '2026-12-10',
                  'state': 'upcoming',
                  'extra': false,
                  'entry_ids': <int>[],
                },
                {
                  'date': '2026-12-11',
                  'state': 'upcoming',
                  'extra': false,
                  'entry_ids': <int>[],
                },
              ],
            },
          ],
        };
      api.createdEntries.add({
        'id': 1,
        'date': '2026-12-07',
        'description': 'Monday summary entry for wallet stack test.',
        'supervisor_status': 'pending',
        'week': 1,
        'editable': true,
        'attachments': <JsonMap>[],
      });

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-logbook')));
      await tester.pumpAndSettle();

      // Initially Today (2026-12-08) is active & popped
      expect(find.text('Write entry'), findsOneWidget);
      expect(find.text('View details'), findsNothing);

      // Scrolling down & back up must NOT change which card is popped
      await tester.drag(find.byType(ListView).first, const Offset(0, -350));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, 350));
      await tester.pumpAndSettle();

      expect(find.text('Write entry'), findsOneWidget);
      expect(find.text('View details'), findsNothing);

      // First tap on collapsed Monday pops it manually
      await tester.tap(find.byKey(const ValueKey('logbook-day-2026-12-07')));
      await tester.pumpAndSettle();

      expect(
        find.text('Monday summary entry for wallet stack test.'),
        findsAtLeastNWidgets(1),
      );
      expect(find.text('View details'), findsOneWidget);

      // Second tap on popped Monday opens expanded Pass Pager modal
      await tester.tap(find.byKey(const ValueKey('logbook-day-2026-12-07')));
      await tester.pumpAndSettle();
      expect(find.text('Back'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('attendance history filters match record status', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = _FakeMobileApi()
      ..attendanceResponse = {
        'summary': {
          'month_present': 3,
          'month_leave': 1,
          'month_missing': 2,
          'month_minutes': 980,
        },
        'records': [
          {
            'date': '2026-12-10',
            'status': 'Present',
            'work_mode': 'Workplace',
            'check_in': '09:02',
            'check_out': '17:17',
            'worked': '8h 15m',
          },
          {
            'date': '2026-12-11',
            'status': 'Leave',
            'day_off_type': 'Medical leave (MC)',
          },
          {'date': '2026-12-12', 'status': 'Missing'},
        ],
      };

    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dock-attendance')));
    await tester.pumpAndSettle();

    expect(find.text("Today's shift"), findsOneWidget);
    expect(find.text('16h 20m'), findsOneWidget);
    expect(find.text('3 days'), findsOneWidget);
    expect(find.text('2026-12-10'), findsOneWidget);
    expect(find.text('2026-12-11'), findsOneWidget);
    expect(find.text('2026-12-12'), findsOneWidget);

    await tester.tap(find.byKey(const Key('attendance-mode-home')));
    await tester.pumpAndSettle();
    expect(find.text('Remote · WFH'), findsOneWidget);

    await tester.tap(find.text('Missed').last);
    await tester.pumpAndSettle();

    expect(find.text('2026-12-10'), findsNothing);
    expect(find.text('2026-12-11'), findsNothing);
    expect(find.text('2026-12-12'), findsOneWidget);

    await tester.tap(find.text('2026-12-12'));
    await tester.pumpAndSettle();
    expect(find.text('Submit correction or leave'), findsOneWidget);
    await tester.tap(find.text('Leave request'));
    await tester.pumpAndSettle();
    expect(find.text('Mark a day off'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('attendance refreshes latest records when its tab is opened', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = _FakeMobileApi();
    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();
    expect(api.attendanceCalls, 1);
    expect(api.attendanceWeeks.single, 'recent');

    api.attendanceResponse = {
      'summary': {
        'month_present': 1,
        'month_leave': 0,
        'month_missing': 0,
        'month_minutes': 480,
      },
      'selected_week': 'recent',
      'week_options': [
        {'value': 'recent', 'label': 'Recent 60 days'},
        {'value': '1', 'label': 'Week 1'},
      ],
      'records': [
        {
          'date': '2026-12-14',
          'status': 'Present',
          'work_mode': 'Workplace',
          'check_in': '09:00',
          'check_out': '17:00',
          'worked': '8h',
        },
      ],
    };

    await tester.tap(find.byKey(const Key('dock-attendance')));
    await tester.pumpAndSettle();

    expect(api.attendanceCalls, 2);
    expect(find.text('2026-12-14'), findsOneWidget);

    await tester.tap(find.byKey(const Key('attendance-week-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Week 1').last);
    await tester.pumpAndSettle();

    expect(api.attendanceWeeks.last, '1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('attendance renders medical leave hero card when today is MC', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = _FakeMobileApi()
      ..attendanceResponse = {
        'today': {
          'status': 'leave',
          'day_off_type': 'MC',
          'note': 'Fever recovery',
        },
        'summary': {
          'month_present': 2,
          'month_leave': 1,
          'month_missing': 0,
          'month_minutes': 495,
        },
        'records': <JsonMap>[],
      };

    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dock-attendance')));
    await tester.pumpAndSettle();

    expect(find.text('You are on medical leave'), findsOneWidget);
    expect(find.text('On MC'), findsOneWidget);
    expect(find.text('Fever recovery'), findsOneWidget);
    expect(find.text('Edit MC / Leave'), findsOneWidget);
    expect(find.text('Clock in instead'), findsOneWidget);
    expect(find.text('8h 15m'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard opens the functional day-off form', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_appWithShell(_FakeMobileApi()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('shift-mode-dropdown')));
    await tester.tap(find.byKey(const Key('shift-mode-dropdown')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('mark-day-off')));
    await tester.tap(find.byKey(const Key('mark-day-off')));
    await tester.pumpAndSettle();

    expect(find.text('Mark a day off'), findsOneWidget);
    final dialogRect = tester.getRect(find.byKey(const Key('day-off-card')));
    expect(dialogRect.center.dx, closeTo(215, 1));
    expect(dialogRect.height, lessThan(600));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Please write a short reason.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dashboard shift mode dropdown, activity switcher and daily brief work',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final today = DateTime.now();
      final todayDate = today.toIso8601String().substring(0, 10);
      final yesterdayDate = today
          .subtract(const Duration(days: 1))
          .toIso8601String()
          .substring(0, 10);
      final tomorrowDate = today
          .add(const Duration(days: 1))
          .toIso8601String()
          .substring(0, 10);
      const weekdays = [
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
        'Sunday',
      ];
      const months = [
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
        'July',
        'August',
        'September',
        'October',
        'November',
        'December',
      ];
      final yesterday = today.subtract(const Duration(days: 1));
      final expectedLateEntryDate =
          '${weekdays[yesterday.weekday - 1]}, ${yesterday.day} '
          '${months[yesterday.month - 1]} ${yesterday.year}';
      final api = _FakeMobileApi()
        ..deadlinesOverride = [
          {
            'id': 11,
            'title': 'Submit Week 9 draft',
            'due_date': tomorrowDate,
            'done': false,
            'overdue': false,
          },
          {
            'id': 12,
            'title': 'Complete supervisor feedback',
            'due_date': yesterdayDate,
            'done': false,
            'overdue': true,
          },
        ]
        ..recentEntriesOverride = [
          {'id': 21, 'week': 8, 'date': '2026-12-02'},
        ]
        ..plannerResponse = {
          'start_date': yesterdayDate,
          'total_weeks': 1,
          'working_days': [1, 2],
          'weeks': [
            {
              'number': 9,
              'start': yesterdayDate,
              'end': todayDate,
              'required': 2,
              'done': 1,
              'missing': 1,
              'percent': 50,
              'status': 'current',
              'is_current': true,
              'days': [
                {
                  'date': yesterdayDate,
                  'state': 'missing',
                  'extra': false,
                  'entry_ids': <int>[],
                },
                {
                  'date': todayDate,
                  'state': 'today',
                  'extra': true,
                  'entry_ids': <int>[],
                },
              ],
            },
          ],
        };

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();

      // Switch work mode via Stitch arrow-down dropdown
      await tester.tap(find.byKey(const Key('shift-mode-dropdown')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('WFH'));
      await tester.pumpAndSettle();
      expect(find.text('WFH'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch between Deadlines and Recent activity segments
      expect(find.text('Submit Week 9 draft'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tab-recent-activity')));
      await tester.pumpAndSettle();
      expect(find.text('Submitted logbook entry · Week 8'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Move the floating Daily Brief button without opening it.
      final dailyBriefButton = find.byKey(const Key('daily-brief'));
      final originalButtonPosition = tester.getCenter(dailyBriefButton);
      await tester.drag(dailyBriefButton, const Offset(300, -120));
      await tester.pumpAndSettle();
      final movedButtonPosition = tester.getCenter(dailyBriefButton);
      expect(movedButtonPosition.dx, greaterThan(originalButtonPosition.dx));
      expect(movedButtonPosition.dy, lessThan(originalButtonPosition.dy));
      expect(movedButtonPosition.dx, closeTo(430 - 12 - 29, 1));

      // Open the persistent Daily Brief popover from the moved button.
      await tester.tap(dailyBriefButton);
      await tester.pumpAndSettle();
      expect(find.text('YOUR DAILY BRIEF'), findsOneWidget);
      expect(find.text('Tasks to complete'), findsOneWidget);
      expect(find.text('All (4)'), findsOneWidget);
      expect(find.text('Logbook (1)'), findsOneWidget);
      expect(find.text('1 past day has no logbook entry'), findsOneWidget);
      final cardDragHandle = find.byKey(
        const Key('daily-brief-card-drag-handle'),
      );
      final cardPosition = tester.getTopLeft(cardDragHandle);
      await tester.drag(cardDragHandle, const Offset(24, 18));
      await tester.pumpAndSettle();
      final movedCardPosition = tester.getTopLeft(cardDragHandle);
      expect(movedCardPosition.dx, greaterThan(cardPosition.dx));
      expect(movedCardPosition.dy, greaterThan(cardPosition.dy));

      final overdueTaskKey = const Key('daily-brief-overdue-task-12');
      expect(find.byKey(overdueTaskKey), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('daily-brief-overdue-toggle')),
        80,
        scrollable: find.descendant(
          of: find.byKey(const Key('daily-brief-content')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.byKey(const Key('daily-brief-overdue-toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(overdueTaskKey), findsNothing);
      await tester.tap(find.byKey(const Key('daily-brief-overdue-toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(overdueTaskKey), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Submit Week 9 draft'),
        120,
        scrollable: find.descendant(
          of: find.byKey(const Key('daily-brief-content')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Submit Week 9 draft'), findsOneWidget);
      await tester.tap(find.text('Submit Week 9 draft'));
      await tester.pumpAndSettle();
      expect(api.taskToggleCalls, 1);
      expect(find.text('YOUR DAILY BRIEF'), findsOneWidget);
      await tester.tap(find.text('Overdue (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Complete supervisor feedback'), findsOneWidget);
      await tester.tap(find.text('Mark all complete'));
      await tester.pumpAndSettle();
      expect(api.taskToggleCalls, 2);
      expect(find.text('No tasks to show.'), findsOneWidget);
      await tester.drag(
        find.byKey(const Key('daily-brief-tabs')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('History (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Submit Week 9 draft'), findsOneWidget);
      expect(find.text('Complete supervisor feedback'), findsOneWidget);
      await tester.drag(
        find.byKey(const Key('daily-brief-tabs')),
        const Offset(600, 0),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Logbook (1)'));
      await tester.tap(find.text('Logbook (1)'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text("Write today's logbook entry"),
        120,
        scrollable: find.descendant(
          of: find.byKey(const Key('daily-brief-content')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text("Write today's logbook entry"), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Add late entry'),
        100,
        scrollable: find.descendant(
          of: find.byKey(const Key('daily-brief-content')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.text('Add late entry'));
      await tester.pumpAndSettle();
      expect(find.text('New logbook entry'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('logbook-entry-date-label')))
            .data,
        startsWith(expectedLateEntryDate),
      );
      expect(find.text('YOUR DAILY BRIEF'), findsNothing);
      Navigator.of(tester.element(find.text('New logbook entry'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('daily-brief')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dock-item-0')));
      await tester.pumpAndSettle();
      expect(find.text('YOUR DAILY BRIEF'), findsOneWidget);
      expect(find.text('Daily Logbook'), findsOneWidget);
      await tester.tap(find.byTooltip('Minimize daily brief'));
      await tester.pumpAndSettle();
      expect(find.text('YOUR DAILY BRIEF'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('dashboard shows medical leave card when attendance is on MC', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = _FakeMobileApi()
      ..attendanceOverride = {
        'status': 'Leave',
        'day_off_type': 'MC',
        'note': 'Clinic visit',
      };

    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();

    expect(find.text('You are on medical leave'), findsOneWidget);
    expect(find.text('Clinic visit'), findsOneWidget);
    expect(find.text('Edit MC / Leave'), findsOneWidget);
    expect(find.text('Clock in instead'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('calendar notes load from the mobile API response', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _FakeMobileApi()..calendarWithNote = true;
    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dock-calendar')));
    await tester.pumpAndSettle();
    final today = find.text('${DateTime.now().day}');
    await tester.ensureVisible(today);
    await tester.tap(today);
    await tester.pumpAndSettle();

    final noteField = tester.widget<TextField>(
      find.byKey(const Key('calendar-note-field')),
    );
    expect(noteField.controller?.text, 'Calendar note from the API');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'calendar supports view modes, note pin, and inline task creation',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _FakeMobileApi()..calendarWithNote = true;
      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-calendar')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('calendar-view-Month')), findsOneWidget);
      await tester.tap(find.byKey(const Key('calendar-view-Week')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendar-view-Strip')));
      await tester.pumpAndSettle();
      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-view-Month')),
      );
      await tester.tap(find.byKey(const Key('calendar-view-Month')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Pin').first,
        300,
        scrollable: _calendarScrollable(),
      );
      await tester.drag(_calendarScrollable(), const Offset(0, -160));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pin').first);
      await tester.pumpAndSettle();
      expect(find.text('Pinned'), findsWidgets);

      await tester.scrollUntilVisible(
        find.byKey(const Key('calendar-task-input')),
        300,
        scrollable: _calendarScrollable(),
      );
      await tester.drag(_calendarScrollable(), const Offset(0, -160));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('calendar-task-input')),
        'Submit weekly reflection',
      );
      await tester.tap(find.byKey(const Key('calendar-add-task')));
      await tester.pumpAndSettle();

      expect(api.createdCalendarTasks, contains('Submit weekly reflection'));
      expect(find.text('Submit weekly reflection'), findsOneWidget);
      expect(find.text('Pinned'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('calendar filters update event indicators', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = _FakeMobileApi()..calendarWithNote = true;
    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dock-calendar')));
    await tester.pumpAndSettle();

    final today = DateTime.now();
    final dateKey =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final logbookDot = Key('calendar-logbook-dot-$dateKey');
    final taskDot = Key('calendar-task-dot-$dateKey');
    expect(find.byKey(logbookDot), findsOneWidget);
    expect(find.byKey(taskDot), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('calendar-filter-Tasks')));
    await tester.tap(find.byKey(const Key('calendar-filter-Tasks')));
    await tester.pumpAndSettle();

    expect(find.byKey(logbookDot), findsNothing);
    expect(find.byKey(taskDot), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'calendar Strip creates overlapping schedule items and edits them',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _FakeMobileApi()..calendarWithNote = true;
      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-calendar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendar-view-Strip')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('daily-brief')), findsOneWidget);
      expect(find.text('No images for this day'), findsNothing);
      expect(find.byKey(const Key('calendar-daily-schedule')), findsOneWidget);
      expect(find.byKey(const Key('calendar-note-field')), findsNothing);
      expect(find.byKey(const Key('calendar-task-input')), findsNothing);

      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-schedule-add')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('calendar-schedule-title')),
        'Review design',
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-save')));
      await tester.pumpAndSettle();
      expect(find.text('Review design'), findsOneWidget);

      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-schedule-add')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Task').last);
      await tester.enterText(
        find.byKey(const Key('calendar-schedule-title')),
        'Submit report',
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-save')));
      await tester.pumpAndSettle();

      expect(find.text('Submit report'), findsOneWidget);
      expect(find.text('Overlaps'), findsNothing);

      // Adding a second Task in an overlapping slot marks only Tasks as Overlaps.
      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-schedule-add')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Task').last);
      await tester.enterText(
        find.byKey(const Key('calendar-schedule-title')),
        'Deploy staging',
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-save')));
      await tester.pumpAndSettle();
      expect(find.text('Overlaps'), findsNWidgets(2));
      expect(
        api._calendarTimeline.any(
          (item) => item['title'] == 'Submit report' && item['kind'] == 'task',
        ),
        isTrue,
      );

      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-schedule-edit-700')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-edit-700')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('calendar-schedule-title')),
        'Review updated design',
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-save')));
      await tester.pumpAndSettle();
      expect(find.text('Review updated design'), findsOneWidget);

      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-schedule-delete-700')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-delete-700')));
      await tester.pumpAndSettle();
      expect(find.text('Review updated design'), findsNothing);
      expect(find.text('Submit report'), findsOneWidget);
      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-view-Month')),
      );
      await tester.tap(find.byKey(const Key('calendar-view-Month')));
      await tester.pumpAndSettle();
      await _scrollCalendarTargetIntoView(tester, find.text('Submit report'));
      expect(find.text('Submit report'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('calendar task titles can be edited and saved through the API', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = _FakeMobileApi()..calendarWithNote = true;
    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dock-calendar')));
    await tester.pumpAndSettle();
    await _scrollCalendarTargetIntoView(tester, find.byTooltip('Edit task'));
    await tester.tap(find.byTooltip('Edit task'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('calendar-task-edit-101')),
      'Updated calendar task',
    );
    await tester.tap(find.byTooltip('Save task'));
    await tester.pumpAndSettle();

    expect(api.updatedCalendarTasks, contains('Updated calendar task'));
    expect(find.text('Updated calendar task'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'calendar renders Stitch header, status card, and Strip timeline pills',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _FakeMobileApi()..calendarWithNote = true;
      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-calendar')));
      await tester.pumpAndSettle();

      expect(find.text('M'), findsOneWidget);
      expect(find.text('W'), findsOneWidget);
      expect(find.text('F'), findsOneWidget);
      expect(find.text('Today'), findsWidgets);
      expect(find.text('Logbook'), findsWidgets);
      expect(find.text('Attendance'), findsWidgets);
      expect(find.text('09:00 – --:--'), findsOneWidget);
      expect(find.text('Attachments (0/5 max)'), findsOneWidget);
      expect(find.text('Upload'), findsOneWidget);

      await tester.tap(find.byKey(const Key('calendar-view-Strip')));
      await tester.pumpAndSettle();

      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-schedule-add')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('calendar-schedule-title')),
        'Morning standup',
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-save')));
      await tester.pumpAndSettle();

      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-schedule-add')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Task').last);
      await tester.enterText(
        find.byKey(const Key('calendar-schedule-title')),
        'Draft logbook',
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-save')));
      await tester.pumpAndSettle();

      expect(find.text('Note'), findsWidgets);
      expect(find.text('In progress'), findsOneWidget);
      // One Note + one Task do not mark Overlaps; Notes never show Overlaps.
      expect(find.text('Overlaps'), findsNothing);

      // Add a second overlapping Task to confirm Tasks still flag Overlaps.
      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-schedule-add')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Task').last);
      await tester.enterText(
        find.byKey(const Key('calendar-schedule-title')),
        'Verify attendance sync',
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-save')));
      await tester.pumpAndSettle();
      expect(find.text('Overlaps'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'calendar Strip notes sync as bullets into Month and Week Notes card',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _FakeMobileApi()..calendarWithNote = true;
      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-calendar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('calendar-view-Strip')));
      await tester.pumpAndSettle();

      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-schedule-add')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('calendar-schedule-title')),
        'Morning standup',
      );
      await tester.enterText(
        find.byKey(const Key('calendar-schedule-body')),
        'Reviewed sprint goals',
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-save')));
      await tester.pumpAndSettle();

      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-schedule-add')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('calendar-schedule-title')),
        'Architecture review',
      );
      await tester.enterText(
        find.byKey(const Key('calendar-schedule-body')),
        'Checked API schema',
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-save')));
      await tester.pumpAndSettle();

      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-view-Month')),
      );
      await tester.tap(find.byKey(const Key('calendar-view-Month')));
      await tester.pumpAndSettle();
      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-notes-card')),
      );
      final notesCard = find.byKey(const Key('calendar-notes-card'));
      expect(notesCard, findsOneWidget);
      expect(
        find.descendant(of: notesCard, matching: find.text('Morning standup')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: notesCard,
          matching: find.text('Reviewed sprint goals'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: notesCard,
          matching: find.text('Architecture review'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: notesCard,
          matching: find.text('Checked API schema'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: notesCard,
          matching: find.byKey(const Key('calendar-note-field')),
        ),
        findsOneWidget,
      );

      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-view-Week')),
      );
      await tester.tap(find.byKey(const Key('calendar-view-Week')));
      await tester.pumpAndSettle();
      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-notes-card')),
      );
      expect(
        find.descendant(of: notesCard, matching: find.text('Morning standup')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: notesCard,
          matching: find.text('Architecture review'),
        ),
        findsOneWidget,
      );

      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-view-Strip')),
      );
      await tester.tap(find.byKey(const Key('calendar-view-Strip')));
      await tester.pumpAndSettle();
      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-schedule-edit-700')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-edit-700')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('calendar-schedule-title')),
        'Updated standup',
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-save')));
      await tester.pumpAndSettle();

      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-schedule-delete-701')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-delete-701')));
      await tester.pumpAndSettle();

      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-view-Month')),
      );
      await tester.tap(find.byKey(const Key('calendar-view-Month')));
      await tester.pumpAndSettle();
      await _scrollCalendarTargetIntoView(
        tester,
        find.byKey(const Key('calendar-notes-card')),
      );
      expect(
        find.descendant(of: notesCard, matching: find.text('Updated standup')),
        findsOneWidget,
      );
      expect(find.text('Morning standup'), findsNothing);
      expect(find.text('Architecture review'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'calendar mutations update optimistically without skeleton flash and roll back on error',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _OptimisticFakeMobileApi()..calendarWithNote = true;
      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-calendar')));
      await tester.pumpAndSettle();

      final taskCheckbox = find
          .descendant(
            of: find.byKey(const PageStorageKey('calendar')),
            matching: find.byType(Checkbox),
          )
          .first;
      await _scrollCalendarTargetIntoView(tester, taskCheckbox);
      expect(tester.widget<Checkbox>(taskCheckbox).value, isFalse);

      final toggleCompleter = Completer<JsonMap>();
      api.pendingToggle = toggleCompleter;
      await tester.tap(taskCheckbox);
      await tester.pump();

      expect(tester.widget<Checkbox>(taskCheckbox).value, isTrue);
      expect(find.byKey(const Key('calendar-skeleton')), findsNothing);

      toggleCompleter.completeError(Exception('Network offline'));
      await tester.pumpAndSettle();

      expect(tester.widget<Checkbox>(taskCheckbox).value, isFalse);
      expect(find.byKey(const Key('app-status-dialog')), findsOneWidget);
      expect(find.byKey(const Key('app-status-icon-error')), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'dashboard task toggle and clock-in update optimistically without skeleton flash',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _OptimisticFakeMobileApi()
        ..deadlinesOverride = [
          {
            'id': 11,
            'title': 'Submit Week 9 draft',
            'due_date': '2026-12-20',
            'done': false,
            'overdue': false,
          },
        ];
      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();

      final clockCompleter = Completer<JsonMap>();
      api.pendingClockIn = clockCompleter;
      await tester.ensureVisible(find.text('Clock in'));
      await tester.tap(find.text('Clock in'));
      await tester.pump();

      expect(find.text('Clock out'), findsOneWidget);
      expect(find.byKey(const Key('dashboard-skeleton')), findsNothing);

      api.attendanceOverride = {
        'status': 'present',
        'check_in': DateTime.now().toIso8601String(),
        'check_out': null,
      };
      clockCompleter.complete({'ok': true});
      await tester.pumpAndSettle();
      expect(find.text('Clock out'), findsOneWidget);

      final toggleCompleter = Completer<JsonMap>();
      api.pendingToggle = toggleCompleter;
      final deadlineCheck = find
          .descendant(
            of: find.byKey(const ValueKey('deadlines')),
            matching: find.byIcon(Icons.check_rounded),
          )
          .first;
      await tester.ensureVisible(deadlineCheck);
      await tester.tap(deadlineCheck);
      await tester.pump();

      expect(find.text('Submit Week 9 draft'), findsNothing);
      expect(find.byKey(const Key('dashboard-skeleton')), findsNothing);

      api.deadlinesOverride = [];
      toggleCompleter.complete({'ok': true});
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('student can save an entry from the mobile bottom sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _FakeMobileApi();

    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('dashboard-new-entry')));
    await tester.tap(find.byKey(const Key('dashboard-new-entry')));
    await tester.pumpAndSettle();

    expect(find.text('New logbook entry'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('description-field')),
      'Tested the weekly report flow and documented the results.',
    );
    await tester.ensureVisible(find.byKey(const Key('save-entry')));
    await tester.tap(find.byKey(const Key('save-entry')));
    await tester.pumpAndSettle();

    expect(api.createdEntries, hasLength(1));
    await tester.tap(find.byKey(const Key('dock-logbook')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Tested the weekly report flow and documented the results.'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('Tested the weekly report flow and documented the results.'),
      findsOneWidget,
    );
    final savedDesc = tester.widget<Text>(
      find.text('Tested the weekly report flow and documented the results.'),
    );
    expect(savedDesc.textAlign, TextAlign.justify);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'logbook Context Stack renders Stitch hero header, carousel, and lightbox',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _FakeMobileApi()
        ..plannerResponse = {
          'start_date': '2026-12-07',
          'total_weeks': 1,
          'working_days': [1, 2, 3, 4, 5],
          'weeks': [
            {
              'number': 1,
              'start': '2026-12-07',
              'end': '2026-12-13',
              'required': 5,
              'done': 1,
              'missing': 0,
              'percent': 20,
              'status': 'current',
              'is_current': true,
              'days': [
                {
                  'date': '2026-12-07',
                  'state': 'done',
                  'extra': false,
                  'entry_ids': [1],
                },
                {
                  'date': '2026-12-08',
                  'state': 'upcoming',
                  'extra': false,
                  'entry_ids': <int>[],
                },
              ],
            },
          ],
        };
      api.createdEntries.add({
        'id': 1,
        'date': '2026-12-07',
        'description': 'Completed REST API validation rules.',
        'supervisor_status': 'validated',
        'week': 1,
        'editable': true,
        'attachments': [
          {
            'id': 9,
            'name': 'Weekly_Report.pdf',
            'url': '/uploads/Weekly_Report.pdf',
            'kind': 'pdf',
          },
        ],
        'feedback': [
          {
            'comment': 'Well documented tasks.',
            'date': '2026-12-08',
            'reviewer': 'Farah Ismail',
          },
        ],
      });

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-logbook')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('logbook-summary-title')), findsOneWidget);
      expect(find.text('Export'), findsOneWidget);
      expect(find.byKey(const Key('logbook-week-1')), findsOneWidget);
      expect(find.text('Schedule:'), findsOneWidget);
      expect(find.text('5 days a week'), findsOneWidget);
      expect(find.text('Monday, 07 Dec'), findsOneWidget);
      expect(find.text('2026 · 1 attachment'), findsOneWidget);
      expect(find.text('PDF document · Tap to open'), findsOneWidget);
      expect(find.text('Supervisor feedback'), findsOneWidget);
      expect(find.text('Well documented tasks.'), findsOneWidget);
      expect(find.text('View details'), findsOneWidget);
      expect(find.text('AI help'), findsOneWidget);

      await tester.ensureVisible(find.text('PDF document · Tap to open'));
      await tester.tap(find.text('PDF document · Tap to open'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('logbook-lightbox-dialog')), findsOneWidget);
      expect(find.text('Supervisor: Validated'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('logbook-lightbox-dialog')),
          matching: find.byIcon(Icons.close_rounded),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('logbook-lightbox-dialog')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'logbook Stitch entry sheet supports AI consent gate, Guided entry, and Merge Calendar',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final today = DateTime.now();
      final todayKey =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      final api = _FakeMobileApi()
        ..calendarWithNote = true
        ..calendarImagesOverride = [
          {'id': 801, 'name': 'calendar-one.png', 'url': '/calendar-one.png'},
          {'id': 802, 'name': 'calendar-two.png', 'url': '/calendar-two.png'},
        ]
        ..plannerResponse = {
          'start_date': todayKey,
          'total_weeks': 1,
          'working_days': [1, 2, 3, 4, 5, 6, 7],
          'weeks': [
            {
              'number': 1,
              'start': todayKey,
              'end': todayKey,
              'required': 1,
              'done': 0,
              'missing': 0,
              'percent': 0,
              'status': 'current',
              'is_current': true,
              'days': [
                {
                  'date': todayKey,
                  'state': 'today',
                  'extra': false,
                  'entry_ids': <int>[],
                },
              ],
            },
          ],
        };
      api.pendingAttachmentBytes['/calendar-one.png'] = Completer<Uint8List>();
      api.pendingAttachmentBytes['/calendar-two.png'] = Completer<Uint8List>();

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-logbook')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Write entry'));
      await tester.tap(find.text('Write entry'));
      await tester.pumpAndSettle();

      // Tapping AI Help while consent unchecked shows amber gate warning.
      await tester.ensureVisible(find.byKey(const Key('entry-ai-help-btn')));
      await tester.tap(find.byKey(const Key('entry-ai-help-btn')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Tick the AI permission checkbox above before using AI Help.',
        ),
        findsOneWidget,
      );
      expect(api.aiHelpCalls, 0);

      // Guided entry opens step-by-step web-aligned sheet and drafts without "Today".
      await tester.tap(find.byKey(const Key('entry-guided-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('guided-entry-sheet')), findsOneWidget);
      expect(find.text('Build your entry step by step'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('guided-entry-task')),
        'User login API',
      );
      await tester.tap(find.byKey(const Key('guided-tool-Laravel')));
      await tester.ensureVisible(
        find.byKey(const Key('guided-status-finished')),
      );
      await tester.tap(find.byKey(const Key('guided-status-finished')));
      await tester.pumpAndSettle();

      final previewText = tester.widget<Text>(
        find.byKey(const Key('guided-entry-preview')),
      );
      expect(
        previewText.data,
        'Worked on User login API. Used Laravel. Finished and verified it works.',
      );

      await tester.ensureVisible(find.byKey(const Key('guided-entry-use')));
      await tester.tap(find.byKey(const Key('guided-entry-use')));
      await tester.pumpAndSettle();
      final descField = tester.widget<TextField>(
        find.byKey(const Key('description-field')),
      );
      expect(
        descField.controller?.text,
        'Worked on User login API. Used Laravel. Finished and verified it works.',
      );

      // Tapping outside inside NewEntrySheet dismisses keypad focus.
      await tester.ensureVisible(find.text('New logbook entry'));
      await tester.tap(find.text('New logbook entry'));
      await tester.pumpAndSettle();
      expect(descField.focusNode?.hasFocus, isFalse);

      // Merge Calendar pulls today's Calendar note & task into numbered lines.
      await tester.ensureVisible(find.byKey(const Key('description-field')));
      await tester.enterText(find.byKey(const Key('description-field')), '');
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('entry-merge-calendar-btn')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('entry-merge-calendar-btn')));
      await tester.pump();
      expect(api.calendarDayCalls, 1);
      expect(api.lastCalendarDayRequested, todayKey);
      expect(api.attachmentBytesCalls, 2);
      expect(find.text('Merging…'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('calendar-attachment-calendar-one.png')),
        findsOneWidget,
      );
      expect(find.text('Loading…'), findsNWidgets(2));
      api.pendingAttachmentBytes['/calendar-one.png']!.complete(
        Uint8List.fromList([1, 2, 3]),
      );
      await tester.pump();
      expect(find.text('Loading…'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(
            const ValueKey('calendar-attachment-calendar-one.png'),
          ),
          matching: find.text('Calendar'),
        ),
        findsOneWidget,
      );
      api.pendingAttachmentBytes['/calendar-two.png']!.complete(
        Uint8List.fromList([4, 5, 6]),
      );
      await tester.pumpAndSettle();
      expect(
        descField.controller?.text,
        contains('Calendar note from the API'),
      );
      expect(descField.controller?.text, contains('Calendar task'));
      expect(find.textContaining('2 attachments'), findsOneWidget);
      expect(find.byKey(const Key('entry-check-feedback')), findsOneWidget);

      // Re-merging removes a Calendar photo that was deleted after the first merge.
      api.calendarImagesOverride.removeAt(0);
      await tester.ensureVisible(
        find.byKey(const Key('entry-merge-calendar-btn')),
      );
      await tester.tap(find.byKey(const Key('entry-merge-calendar-btn')));
      await tester.pumpAndSettle();
      expect(api.calendarDayCalls, 2);
      expect(
        find.byKey(const ValueKey('calendar-attachment-calendar-one.png')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('calendar-attachment-calendar-two.png')),
        findsOneWidget,
      );
      expect(find.text('Bottom attachments (1)'), findsOneWidget);

      // Enable AI consent and trigger AI Help with role & background.
      await tester.enterText(
        find.byKey(const Key('entry-role-field')),
        'Developer',
      );
      await tester.enterText(
        find.byKey(const Key('entry-bg-field')),
        'IT Department',
      );
      await tester.ensureVisible(find.byKey(const Key('ai-consent-checkbox')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ai-consent-checkbox')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('entry-ai-help-btn')));
      await tester.pumpAndSettle();
      expect(api.aiHelpCalls, 1);
      expect(api.lastAiRole, 'Developer');
      expect(api.lastAiBackground, 'IT Department');
      expect(descField.controller?.text, '1. Drafted AI task summary.');

      await tester.ensureVisible(find.byKey(const Key('save-entry')));
      await tester.tap(find.byKey(const Key('save-entry')));
      await tester.pumpAndSettle();
      expect(api.createdEntries, hasLength(1));
      expect(find.text('Logged'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'logbook schedule save updates optimistically without skeleton flash and rolls back on error',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _OptimisticFakeMobileApi()
        ..plannerResponse = {
          'start_date': '2026-12-07',
          'total_weeks': 1,
          'working_days': [1, 2, 3, 4, 5],
          'weeks': [
            {
              'number': 1,
              'start': '2026-12-07',
              'end': '2026-12-13',
              'required': 5,
              'done': 0,
              'missing': 0,
              'percent': 0,
              'status': 'current',
              'is_current': true,
              'days': [
                {
                  'date': '2026-12-07',
                  'state': 'today',
                  'extra': false,
                  'entry_ids': <int>[],
                },
              ],
            },
          ],
        };

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-logbook')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Edit').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sat').first);
      await tester.pumpAndSettle();

      final saveCompleter = Completer<JsonMap>();
      api.pendingSaveWorkingDays = saveCompleter;
      await tester.tap(find.text('Save'));
      await tester.pump();

      expect(find.text('6 days a week'), findsOneWidget);
      expect(find.byKey(const Key('logbook-skeleton')), findsNothing);

      saveCompleter.completeError(Exception('Network offline'));
      await tester.pumpAndSettle();

      expect(find.text('5 days a week'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'iPhone safe-area padding does not inflate Calendar GridView and keyboard hides floating dock',
    (tester) async {
      tester.view.physicalSize = const Size(428, 926);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewInsets);

      final api = _FakeMobileApi()..calendarWithNote = true;
      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-calendar')));
      await tester.pumpAndSettle();

      final grid = tester.widget<GridView>(find.byType(GridView).first);
      expect(grid.padding, EdgeInsets.zero);
      expect(find.byKey(const Key('dock-pill')), findsOneWidget);

      tester.view.viewInsets = const FakeViewPadding(bottom: 336);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dock-pill')), findsNothing);
      expect(find.byKey(const Key('daily-brief')), findsNothing);

      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dock-pill')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'daily brief button drags and springs smoothly to opposite edge',
    (tester) async {
      tester.view.physicalSize = const Size(428, 926);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_appWithShell(_FakeMobileApi()));
      await tester.pumpAndSettle();

      final handle = find.byKey(const Key('daily-brief-drag-handle'));
      expect(handle, findsOneWidget);
      final initialCenter = tester.getCenter(handle);
      expect(initialCenter.dx, lessThan(100));

      await tester.fling(handle, const Offset(320, -140), 900);
      await tester.pumpAndSettle();

      final snappedCenter = tester.getCenter(handle);
      expect(snappedCenter.dx, greaterThan(300));
      expect(snappedCenter.dy, lessThan(initialCenter.dy));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'messages send valid UUID client_message_id, migrate legacy outbox IDs, and collapse header on keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(428, 926);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      final api = _FakeMobileApi();
      await api.savePendingMessages(1, [
        {
          'client_message_id': '1797329552620000',
          'message': 'Legacy pending msg',
          'time': '6:10 PM',
        },
      ]);

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-chat')));
      await tester.pumpAndSettle();

      final uuidV4 = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      expect(api.sentClientMessageIds, hasLength(1));
      expect(uuidV4.hasMatch(api.sentClientMessageIds.first), isTrue);
      expect(find.text('Legacy pending msg'), findsOneWidget);
      expect(find.textContaining('must be a valid UUID'), findsNothing);

      await tester.enterText(
        find.byKey(const Key('message-input')),
        'Fresh UUID chat message',
      );
      await tester.tap(find.byKey(const Key('send-message')));
      await tester.pumpAndSettle();

      expect(api.sentClientMessageIds, hasLength(2));
      expect(uuidV4.hasMatch(api.sentClientMessageIds.last), isTrue);
      expect(find.text('Fresh UUID chat message'), findsOneWidget);

      expect(find.byKey(const Key('messages-header-subtitle')), findsOneWidget);
      expect(find.byKey(const Key('messages-contact-toggle')), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 336);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('messages-header-subtitle')), findsNothing);
      expect(find.byKey(const Key('daily-brief')), findsNothing);
      expect(find.byKey(const Key('messages-contact-toggle')), findsOneWidget);
      expect(find.byKey(const Key('messages-contact-info')), findsOneWidget);
      expect(find.byKey(const Key('message-input')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'logbook floating day pill bar tracks user working days and jumps to selected day card',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _FakeMobileApi()
        ..plannerResponse = {
          'start_date': '2026-12-07',
          'total_weeks': 1,
          'working_days': [1, 2, 3, 4, 5],
          'weeks': [
            {
              'number': 1,
              'start': '2026-12-07',
              'end': '2026-12-13',
              'required': 5,
              'done': 1,
              'missing': 1,
              'percent': 20,
              'status': 'current',
              'is_current': true,
              'days': [
                {
                  'date': '2026-12-07',
                  'state': 'done',
                  'extra': false,
                  'entry_ids': [1],
                },
                {
                  'date': '2026-12-08',
                  'state': 'today',
                  'extra': false,
                  'entry_ids': <int>[],
                },
                {
                  'date': '2026-12-09',
                  'state': 'missing',
                  'extra': false,
                  'entry_ids': <int>[],
                },
                {
                  'date': '2026-12-10',
                  'state': 'upcoming',
                  'extra': false,
                  'entry_ids': <int>[],
                },
                {
                  'date': '2026-12-11',
                  'state': 'upcoming',
                  'extra': false,
                  'entry_ids': <int>[],
                },
              ],
            },
          ],
        };
      api.createdEntries.add({
        'id': 1,
        'date': '2026-12-07',
        'description': 'Implemented REST validation.',
        'supervisor_status': 'validated',
        'week': 1,
        'editable': true,
        'attachments': <JsonMap>[],
      });

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-logbook')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('logbook-day-pill-bar')), findsOneWidget);
      for (final dayKey in [
        '2026-12-07',
        '2026-12-08',
        '2026-12-09',
        '2026-12-10',
        '2026-12-11',
      ]) {
        expect(
          find.byKey(ValueKey('logbook-day-pill-$dayKey')),
          findsOneWidget,
        );
      }

      await tester.tap(
        find.byKey(const ValueKey('logbook-day-pill-2026-12-09')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Add late entry'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('logbook-day-pill-2026-12-08')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Write entry'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'messages keep latest chat visible above keyboard and dismiss keyboard on background tap',
    (tester) async {
      tester.view.physicalSize = const Size(428, 926);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      final api = _FakeMobileApi();
      for (var i = 1; i <= 18; i++) {
        api.conversationMessages.add({
          'message': 'Message number $i',
          'sender_type': i.isEven
              ? r'App\Models\Student'
              : r'App\Models\Lecturer',
          'sender_id': i.isEven ? 7 : 1,
          'created_at': '2026-12-15 09:${i.toString().padLeft(2, '0')}:00',
        });
      }

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-chat')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('message-input')));
      await tester.pump();

      double composerBottom() =>
          tester.getRect(find.byKey(const Key('message-input'))).bottom;

      var prevBottom = composerBottom();
      for (final inset in const [30.0, 92.0, 336.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset);
        await tester.pump();
        final nextBottom = composerBottom();
        expect(nextBottom, lessThanOrEqualTo(prevBottom + 0.5));
        prevBottom = nextBottom;
      }
      await tester.pumpAndSettle();

      final scrollFinder = find.descendant(
        of: find.byKey(const Key('messages-thread-0')),
        matching: find.byType(Scrollable),
      );
      final scrollableState = tester.state<ScrollableState>(scrollFinder);
      expect(scrollableState.position.pixels, lessThanOrEqualTo(4));
      expect(find.text('Message number 18'), findsOneWidget);

      await tester.tap(find.byKey(const Key('messages-dismiss-area')));
      prevBottom = composerBottom();
      for (final inset in const [92.0, 30.0, 0.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset);
        await tester.pump();
        final nextBottom = composerBottom();
        expect(nextBottom, greaterThanOrEqualTo(prevBottom - 0.5));
        prevBottom = nextBottom;
      }
      await tester.pumpAndSettle();
      final textField = tester.widget<TextField>(
        find.byKey(const Key('message-input')),
      );
      expect(textField.focusNode?.hasFocus, isFalse);

      await tester.timedDrag(
        find.byKey(const Key('messages-thread-0')),
        const Offset(0, 55),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();
      expect(scrollableState.position.pixels, greaterThan(25));
      expect(tester.takeException(), isNull);
    },
  );

  test('apple physics helpers match WWDC projection and rubberband curves', () {
    expect(appleProject(0), 0);
    expect(appleProject(1000, decelerationRate: 0.994), closeTo(165.67, 0.1));

    expect(appleRubberband(0, 200), 0);
    final r1 = appleRubberband(40, 200);
    final r2 = appleRubberband(160, 200);
    expect(r1, greaterThan(0));
    expect(r2, greaterThan(r1));
    expect(r2, lessThan(200 * 0.55));
    expect(appleRubberbandInverse(r1, 200), closeTo(40, 0.1));

    final critical = appleSpring(response: 0.34, dampingRatio: 1.0);
    expect(critical.mass, 1.0);
    expect(critical.stiffness, closeTo(341.5, 0.5));
    expect(critical.damping, closeTo(36.96, 0.2));
  });

  testWidgets(
    'daily brief button supports mid-flight spring interruption, boundary rubber-band return, and reduced motion',
    (tester) async {
      tester.view.physicalSize = const Size(428, 926);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_appWithShell(_FakeMobileApi()));
      await tester.pumpAndSettle();

      final handle = find.byKey(const Key('daily-brief-drag-handle'));
      expect(handle, findsOneWidget);

      // Start fling right, then interrupt mid-flight after 80ms and drag left.
      await tester.fling(handle, const Offset(320, -80), 1100);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.drag(handle, const Offset(-320, 40));
      await tester.pumpAndSettle();
      expect(tester.getCenter(handle).dx, lessThan(120));

      // Drag hard past top boundary to engage rubber-band, then settle back in bounds.
      await tester.drag(handle, const Offset(0, -1000));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(handle).dy, greaterThanOrEqualTo(75));

      // Reduced motion disables spring overshoot and snaps cleanly.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpAndSettle();
      await tester.drag(handle, const Offset(320, 0));
      await tester.pumpAndSettle();
      expect(tester.getCenter(handle).dx, greaterThan(300));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'dashboard enforces 44pt iOS touch targets, survives 1.6x text scaling, and supports dark theme',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Widget buildSubject({required ThemeData theme, double textScale = 1.0}) =>
          MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: Scaffold(
              body: DashboardScreen(
                onCreate: () {},
                onViewEntries: () {},
                onViewCalendar: () {},
                onOpenChat: () {},
                studentName: 'Alya Hassan',
                stats: const {
                  'logbooks': 12,
                  'entries_with_feedback': 4,
                  'days_present': 18,
                  'days_off': 1,
                },
                attendance: const {'status': 'not_clocked_in'},
                deadlines: const [
                  {
                    'id': 41,
                    'title': 'Submit Week 9 supervisor review form',
                    'due_date': '2026-12-10',
                    'done': false,
                    'overdue': true,
                  },
                ],
                recentEntries: const [],
                clockedIn: false,
                onClockChange: (_, {workMode = 'Workplace'}) async {},
                onTaskToggle: (_) async {},
                onViewAttendance: () {},
                onLeave: () {},
                profileInitial: 'A',
                unreadCount: 3,
              ),
            ),
          );

      await tester.pumpWidget(buildSubject(theme: ThemeData.light()));
      await tester.pumpAndSettle();

      final notifSize = tester.getSize(
        find.byKey(const Key('dashboard-notifications-btn')),
      );
      expect(notifSize.width, greaterThanOrEqualTo(44));
      expect(notifSize.height, greaterThanOrEqualTo(44));

      final profileSize = tester.getSize(
        find.byKey(const Key('dashboard-profile-btn')),
      );
      expect(profileSize.width, greaterThanOrEqualTo(44));
      expect(profileSize.height, greaterThanOrEqualTo(44));

      final writeEntrySize = tester.getSize(
        find.byKey(const Key('dashboard-new-entry')),
      );
      expect(writeEntrySize.height, greaterThanOrEqualTo(44));

      final clockInSize = tester.getSize(find.byKey(const Key('clock-action')));
      expect(clockInSize.height, greaterThanOrEqualTo(44));

      final deadlineToggleSize = tester.getSize(
        find.byKey(const ValueKey('deadline-toggle-41')),
      );
      expect(deadlineToggleSize.width, greaterThanOrEqualTo(44));
      expect(deadlineToggleSize.height, greaterThanOrEqualTo(44));

      await tester.pumpWidget(
        buildSubject(theme: ThemeData.dark(), textScale: 1.6),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hi, Alya'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'clock-in detects GPS location on-site, skips location for WFH, and still clocks in if denied',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. On-site (Workplace) captures and sends coordinates + displays place name.
      var detectorCalls = 0;
      final onSiteApi = _FakeMobileApi();
      await tester.pumpWidget(
        _appWithShell(
          onSiteApi,
          locationDetector: () async {
            detectorCalls++;
            return const ClockInLocation(
              status: 'shared',
              latitude: 3.1162,
              longitude: 101.6664,
              accuracy: 18,
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('On-site · detects location on clock-in'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.byKey(const Key('clock-action')));
      await tester.tap(find.byKey(const Key('clock-action')));
      await tester.pumpAndSettle();

      expect(detectorCalls, 1);
      expect(onSiteApi.lastClockIn, {
        'work_mode': 'Workplace',
        'location_status': 'shared',
        'latitude': 3.1162,
        'longitude': 101.6664,
        'accuracy': 18.0,
      });
      expect(find.text('Menara TM, Kuala Lumpur'), findsOneWidget);

      // 2. WFH (Home) never invokes locationDetector and sends location_status: unavailable.
      var wfhDetectorCalls = 0;
      final wfhApi = _FakeMobileApi();
      await tester.pumpWidget(
        _appWithShell(
          wfhApi,
          shellKey: const ValueKey('wfh-shell'),
          locationDetector: () async {
            wfhDetectorCalls++;
            return const ClockInLocation(
              status: 'shared',
              latitude: 3.1162,
              longitude: 101.6664,
              accuracy: 10,
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('WFH'));
      await tester.pumpAndSettle();
      expect(find.text('Remote · WFH'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('clock-action')));
      await tester.tap(find.byKey(const Key('clock-action')));
      await tester.pumpAndSettle();

      expect(wfhDetectorCalls, 0);
      expect(wfhApi.lastClockIn, {
        'work_mode': 'Home',
        'location_status': 'unavailable',
        'latitude': null,
        'longitude': null,
        'accuracy': null,
      });
      expect(
        find.text('Work from home · location not collected'),
        findsOneWidget,
      );

      // 3. Denied permission still allows clock-in and shows denied status.
      final deniedApi = _FakeMobileApi();
      await tester.pumpWidget(
        _appWithShell(
          deniedApi,
          shellKey: const ValueKey('denied-shell'),
          locationDetector: () async => const ClockInLocation(status: 'denied'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('clock-action')));
      await tester.tap(find.byKey(const Key('clock-action')));
      await tester.pumpAndSettle();

      expect(deniedApi.lastClockIn?['location_status'], 'denied');
      expect(
        find.text('Location not shared (permission denied)'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'fixes attendance shift sync, calendar Title/image picker, messages attachments, notifications redesign, and PDF export',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Attendance active shift sync & live elapsed timer from check_in_iso.
      final api = _FakeMobileApi()
        ..attendanceResponse = {
          'today': {
            'date': DateTime.now().toIso8601String().substring(0, 10),
            'status': 'Present',
            'work_mode': 'Workplace',
            'check_in': '00:05',
            'check_in_iso': DateTime.now()
                .subtract(const Duration(minutes: 25, seconds: 10))
                .toIso8601String(),
            'check_out': null,
            'location_status': 'shared',
            'location_name': 'Menara TM, Kuala Lumpur',
          },
          'summary': {
            'month_present': 6,
            'month_leave': 0,
            'month_missing': 0,
            'month_minutes': 0,
          },
          'records': <JsonMap>[],
        }
        ..notificationsOverride = [
          {
            'id': 91,
            'type': 'message',
            'category': 'messages',
            'label': 'Message',
            'title': 'New reply from Dr. Aina',
            'body': 'Please check your Week 10 PDF.',
            'url': '/student/messages',
            'unread': true,
          },
        ]
        ..conversationMessages.add({
          'message': '',
          'type': 'file',
          'attachment': {
            'url': 'https://example.test/wireframe.pdf',
            'name': 'wireframe.pdf',
            'mime': 'application/pdf',
          },
          'sender_type': r'App\Models\Student',
          'sender_id': 7,
          'created_at': DateTime.now().toIso8601String(),
        });

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();

      // Dashboard reads synced attendance['today'] and shows Clock out + non-zero timer.
      expect(find.text('Clock out'), findsOneWidget);
      expect(find.text('00:00:00'), findsNothing);

      // Attendance screen shows Shift active + Clock out + live timer.
      await tester.tap(find.byKey(const Key('dock-attendance')));
      await tester.pumpAndSettle();
      expect(find.text('Shift active'), findsOneWidget);
      expect(find.text('Not clocked in'), findsNothing);

      // 2. Notifications sheet uses segmented bar and real notifications.
      await tester.tap(find.byKey(const Key('dock-home')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dashboard-notifications-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notifications-sheet')), findsOneWidget);
      expect(find.text('New reply from Dr. Aina'), findsOneWidget);
      await tester.tap(find.byKey(const Key('notifications-mark-all-read')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('notifications-close')));
      await tester.pumpAndSettle();

      // 3. Calendar Strip composer uses Title hint and opens direct image picker sheet.
      await tester.tap(find.byKey(const Key('dock-calendar')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('calendar-view-Strip')));
      await tester.tap(find.byKey(const Key('calendar-view-Strip')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('calendar-schedule-add')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-add')));
      await tester.pumpAndSettle();
      expect(find.text('Title'), findsOneWidget);
      expect(find.text('Wireframing and review'), findsNothing);

      // Default Starts -> Ends reflects current user time with up to +60m window.
      final startWidget = tester.widget<Text>(
        find
            .descendant(
              of: find.byKey(const Key('calendar-schedule-start')),
              matching: find.byType(Text),
            )
            .last,
      );
      final endWidget = tester.widget<Text>(
        find
            .descendant(
              of: find.byKey(const Key('calendar-schedule-end')),
              matching: find.byType(Text),
            )
            .last,
      );
      int toMinutes(String hhmm) {
        final parts = hhmm.split(':');
        return int.parse(parts[0]) * 60 + int.parse(parts[1]);
      }

      final startMins = toMinutes(startWidget.data!);
      final endMins = toMinutes(endWidget.data!);
      expect(endMins - startMins, inInclusiveRange(1, 60));

      await tester.ensureVisible(
        find.byKey(const Key('calendar-schedule-image')),
      );
      await tester.tap(find.byKey(const Key('calendar-schedule-image')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('calendar-schedule-image-sheet')),
        findsOneWidget,
      );
      expect(find.text('Choose from photos'), findsOneWidget);
      expect(find.text('Take photo'), findsOneWidget);
      expect(find.textContaining('image_picker_'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // 4. Messages renders attachment without "Message unavailable" and + opens picker sheet.
      await tester.tap(find.byKey(const Key('dock-chat')));
      await tester.pumpAndSettle();
      expect(find.text('wireframe.pdf'), findsOneWidget);
      expect(find.text('Message unavailable'), findsNothing);
      await tester.tap(find.byKey(const Key('message-attachments')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('messages-attachment-sheet')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('message-attach-camera')), findsOneWidget);
      expect(find.byKey(const Key('message-attach-gallery')), findsOneWidget);
      expect(find.byKey(const Key('message-attach-file')), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // 5. Logbook Export opens University Information modal, saves placement, then exports PDF.
      String? exportedFilename;
      Uint8List? exportedBytes;
      pdfExporterOverride = (bytes, filename) async {
        exportedBytes = bytes;
        exportedFilename = filename;
      };
      addTearDown(() => pdfExporterOverride = null);
      await tester.tap(find.byKey(const Key('dock-logbook')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('logbook-export-pdf')));
      await tester.tap(find.byKey(const Key('logbook-export-pdf')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('university-export-sheet')), findsOneWidget);
      expect(find.text('University Information'), findsOneWidget);
      expect(find.text('Choose existing'), findsOneWidget);
      expect(find.text('Add new'), findsOneWidget);

      await tester.tap(find.byKey(const Key('uni-tab-new')));
      await tester.pumpAndSettle();
      expect(find.text('Upload university logo'), findsOneWidget);

      await tester.tap(find.byKey(const Key('uni-tab-existing')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('uni-department')),
        'Software Engineering',
      );
      await tester.tap(find.byKey(const Key('uni-save-export')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('university-export-sheet')), findsNothing);
      expect(api.savedUniversity?['mode'], 'existing');
      expect(api.savedUniversity?['department'], 'Software Engineering');
      expect(api.exportPdfCalls, 1);
      expect(exportedFilename, 'logbook-export.pdf');
      expect(exportedBytes, isNotNull);
      expect(
        find.text('PDF export is not available in the mobile app yet.'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'messages WhatsApp attachment tray, multi-photo preview, add-more, caption, collage grid, and lightbox',
    (tester) async {
      final png = Uint8List.fromList([
        137,
        80,
        78,
        71,
        13,
        10,
        26,
        10,
        0,
        0,
        0,
        13,
        73,
        72,
        68,
        82,
        0,
        0,
        0,
        1,
        0,
        0,
        0,
        1,
        8,
        6,
        0,
        0,
        0,
        31,
        21,
        196,
        137,
        0,
        0,
        0,
        13,
        73,
        68,
        65,
        84,
        120,
        156,
        99,
        248,
        255,
        255,
        63,
        0,
        5,
        254,
        2,
        254,
        167,
        53,
        129,
        132,
        0,
        0,
        0,
        0,
        73,
        69,
        78,
        68,
        174,
        66,
        96,
        130,
      ]);
      ChatMediaPicker.testOverride = _TestChatMediaPicker(
        multiPhotos: [
          StagedChatMedia(name: 'site_1.png', bytes: png, isImage: true),
          StagedChatMedia(name: 'site_2.png', bytes: png, isImage: true),
        ],
        cameraPhoto: StagedChatMedia(
          name: 'cam_3.png',
          bytes: png,
          isImage: true,
        ),
        documents: [
          StagedChatMedia(
            name: 'notes.txt',
            bytes: Uint8List.fromList(
              utf8.encode('Hello supervisor log notes'),
            ),
            isImage: false,
          ),
        ],
      );
      addTearDown(() => ChatMediaPicker.testOverride = null);

      final api = _FakeMobileApi()
        ..conversationMessages.add({
          'message': 'Photo from server with legacy type',
          'type': 'text',
          'attachment': {
            'url': 'https://example.test/chat/legacy.png',
            'name': 'legacy.png',
            'mime': 'image/png',
          },
          'sender_type': r'App\Models\Student',
          'sender_id': 7,
          'created_at': DateTime.now().toIso8601String(),
        });
      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dock-chat')));
      await tester.pumpAndSettle();

      // Server attachment with type=='text' and .png filename renders as image, NOT file card.
      expect(find.byKey(const Key('chat-document-card')), findsNothing);
      expect(find.text('Photo from server with legacy type'), findsOneWidget);

      // Composer shows + attachment button and quick camera icon.
      expect(find.byKey(const Key('message-quick-camera')), findsOneWidget);
      await tester.tap(find.byKey(const Key('message-attachments')));
      await tester.pumpAndSettle();

      // Inline WhatsApp-style tray shows Photos, Camera, and Document.
      expect(
        find.byKey(const Key('messages-attachment-sheet')),
        findsOneWidget,
      );
      expect(find.text('Photos'), findsOneWidget);
      expect(find.text('Camera'), findsOneWidget);
      expect(find.text('Document'), findsOneWidget);

      // Pick multi photos -> opens full-screen WhatsApp preview with 2 items.
      await tester.tap(find.byKey(const Key('message-attach-gallery')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('whatsapp-media-preview')), findsOneWidget);
      expect(find.byKey(const Key('media-preview-thumb-0')), findsOneWidget);
      expect(find.byKey(const Key('media-preview-thumb-1')), findsOneWidget);

      // Add another photo from camera inside preview (+ button -> Take another photo).
      await tester.tap(find.byKey(const Key('media-preview-add-more')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('media-preview-add-sheet')), findsOneWidget);
      await tester.tap(find.byKey(const Key('media-preview-more-camera')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('media-preview-thumb-2')), findsOneWidget);
      expect(find.text('3 / 3'), findsOneWidget);

      // Tap active thumbnail to remove 3rd item -> back to 2 photos.
      await tester.tap(find.byKey(const Key('media-preview-thumb-2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('media-preview-thumb-2')), findsNothing);
      expect(find.text('2 / 2'), findsOneWidget);

      // Caption TextField must not inherit white fill from global InputDecorationTheme.
      final captionField = tester.widget<TextField>(
        find.byKey(const Key('media-preview-caption')),
      );
      expect(captionField.decoration?.filled, isFalse);
      expect(captionField.style?.color, Colors.white);

      // Type a caption on the active photo and tap Send.
      await tester.enterText(
        find.byKey(const Key('media-preview-caption')),
        'Testing deployment today',
      );
      await tester.tap(find.byKey(const Key('media-preview-send')));
      await tester.pumpAndSettle();

      // Preview closed, 2 attachments uploaded, chat renders grouped collage + caption.
      expect(find.byKey(const Key('whatsapp-media-preview')), findsNothing);
      expect(api.sentMessages.length, 2);
      expect(api.sentMessages[0].attachmentName, 'site_1.png');
      expect(api.sentMessages[1].attachmentName, 'site_2.png');
      expect(api.sentMessages[1].message, 'Testing deployment today');
      expect(find.byKey(const Key('chat-photo-album')), findsOneWidget);
      expect(find.text('Testing deployment today'), findsOneWidget);

      // Tapping a collage tile opens the full-screen swipeable lightbox with share button.
      await tester.tap(find.byKey(const Key('chat-album-tile-0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat-photo-lightbox')), findsOneWidget);
      expect(find.byKey(const Key('lightbox-share')), findsOneWidget);
      await tester.tap(find.byKey(const Key('lightbox-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat-photo-lightbox')), findsNothing);

      // Send a document and tap the rendered WhatsApp document card to open preview.
      await tester.tap(find.byKey(const Key('message-attachments')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('message-attach-file')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('whatsapp-media-preview')), findsOneWidget);
      await tester.tap(find.byKey(const Key('media-preview-send')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat-document-card')), findsOneWidget);
      expect(find.text('notes.txt'), findsOneWidget);
      await tester.tap(find.byKey(const Key('chat-document-card')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat-document-viewer')), findsOneWidget);
      expect(find.text('Hello supervisor log notes'), findsOneWidget);
      expect(find.byKey(const Key('chat-document-share')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'dashboard syncs Shift completed from attendance and messages parse created_at_iso as Today local time',
    (tester) async {
      final nowLocal = DateTime.now();
      final api = _FakeMobileApi()
        ..attendanceResponse = {
          'today': {
            'status': 'present',
            'work_mode': 'Workplace',
            'check_in': '09:00',
            'check_out': '17:05',
            'worked': '8h 05m',
          },
          'summary': {'present': 1, 'late': 0, 'absent': 0},
          'records': const <JsonMap>[],
        }
        ..conversationMessages.add({
          'message': 'Checked in timestamp check',
          'type': 'text',
          'sender_type': r'App\Models\Student',
          'sender_id': 7,
          'created_at': '01 Jan 2020 25:99',
          'created_at_iso': nowLocal.toUtc().toIso8601String(),
        });

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();

      // Dashboard syncs completed shift from attendance['today']:
      // shows "Shift completed" (disabled), worked badge "8h 05m", not "Clock in" / "00:00:00".
      expect(find.text('Shift completed'), findsOneWidget);
      expect(find.text('Clock in'), findsNothing);
      expect(find.text('00:00:00'), findsNothing);
      expect(find.text('8h 05m'), findsOneWidget);
      final clockButton = tester.widget<ButtonStyleButton>(
        find.byKey(const Key('clock-action')),
      );
      expect(clockButton.onPressed, isNull);
      final leaveButton = tester.widget<ButtonStyleButton>(
        find.byKey(const Key('mark-day-off')),
      );
      expect(leaveButton.onPressed, isNull);

      // Switching away and back to Dashboard refreshes attendance just like Attendance tab.
      final callsBefore = api.attendanceCalls;
      await tester.tap(find.byKey(const Key('dock-logbook')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-home')));
      await tester.pumpAndSettle();
      expect(api.attendanceCalls, greaterThan(callsBefore));

      // Messages parses created_at_iso into local time under Today instead of Recent / raw UTC.
      await tester.tap(find.byKey(const Key('dock-chat')));
      await tester.pumpAndSettle();
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Recent'), findsNothing);
      expect(find.textContaining('25:99'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tab navigation runs interruptible spatial spring transition and respects reduced motion',
    (tester) async {
      final api = _FakeMobileApi();
      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();

      // Switch Dashboard -> Calendar and advance partway through the spring:
      // both outgoing Dashboard and incoming Calendar stay briefly onstage.
      await tester.tap(find.byKey(const Key('dock-calendar')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.byKey(const Key('calendar-view-Month')), findsOneWidget);
      expect(find.byKey(const Key('clock-action')), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.byKey(const Key('calendar-view-Month')), findsOneWidget);
      expect(find.byKey(const Key('clock-action')), findsNothing);

      // Interrupt mid-flight: tap Attendance then immediately tap Logbook.
      await tester.tap(find.byKey(const Key('dock-attendance')));
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tap(find.byKey(const Key('dock-logbook')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('logbook-export-pdf')), findsOneWidget);

      // Reduced motion settles immediately on tab change.
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(disableAnimations: true),
          child: _appWithShell(api),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-calendar')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('calendar-view-Month')), findsOneWidget);
      expect(find.byKey(const Key('clock-action')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'completed shift renders green gradient on Dashboard and Attendance hero card',
    (tester) async {
      final api = _FakeMobileApi()
        ..attendanceResponse = {
          'today': {
            'status': 'present',
            'work_mode': 'Workplace',
            'check_in': '09:00',
            'check_out': '17:30',
            'worked': '8h 30m',
          },
          'summary': {'present': 1, 'late': 0, 'absent': 0},
          'records': const <JsonMap>[],
        };

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();

      final dashContainers = tester.widgetList<AnimatedContainer>(
        find.descendant(
          of: find.byType(DashboardScreen),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final hasDashGreenGradient = dashContainers.any((c) {
        final dec = c.decoration;
        if (dec is! BoxDecoration || dec.gradient is! LinearGradient) {
          return false;
        }
        final colors = (dec.gradient! as LinearGradient).colors;
        return colors.length == 3 &&
            colors[0] == const Color(0xFF005A2B) &&
            colors[1] == const Color(0xFF007A33) &&
            colors[2] == const Color(0xFF16A34A);
      });
      expect(hasDashGreenGradient, isTrue);

      await tester.tap(find.byKey(const Key('dock-attendance')));
      await tester.pumpAndSettle();

      final hero = tester.widget<AnimatedContainer>(
        find
            .ancestor(
              of: find.byKey(const Key('attendance-status-pill')),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      final heroDec = hero.decoration! as BoxDecoration;
      final gradient = heroDec.gradient! as LinearGradient;
      expect(gradient.colors, const [
        Color(0xFF005A2B),
        Color(0xFF007A33),
        Color(0xFF16A34A),
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'logbook stack renders MON/TUE weekday badges, NewEntrySheet attaches via Photos/Camera/Files + Add More, and half-width week card switches smoothly',
    (tester) async {
      final png = Uint8List.fromList([
        137,
        80,
        78,
        71,
        13,
        10,
        26,
        10,
        0,
        0,
        0,
        13,
        73,
        72,
        68,
        82,
        0,
        0,
        0,
        1,
        0,
        0,
        0,
        1,
        8,
        6,
        0,
        0,
        0,
        31,
        21,
        196,
        137,
        0,
        0,
        0,
        13,
        73,
        68,
        65,
        84,
        120,
        156,
        99,
        248,
        255,
        255,
        63,
        0,
        5,
        254,
        2,
        254,
        167,
        53,
        129,
        132,
        0,
        0,
        0,
        0,
        73,
        69,
        78,
        68,
        174,
        66,
        96,
        130,
      ]);
      ChatMediaPicker.testOverride = _TestChatMediaPicker(
        multiPhotos: [
          StagedChatMedia(name: 'lab_1.png', bytes: png, isImage: true),
        ],
        cameraPhoto: StagedChatMedia(
          name: 'lab_cam.png',
          bytes: png,
          isImage: true,
        ),
        documents: [
          StagedChatMedia(
            name: 'report.pdf',
            bytes: Uint8List.fromList([1, 2, 3, 4]),
            isImage: false,
          ),
        ],
      );
      addTearDown(() => ChatMediaPicker.testOverride = null);

      final api = _FakeMobileApi()
        ..plannerResponse = {
          'start_date': '2026-12-07',
          'total_weeks': 2,
          'working_days': [1, 2, 3],
          'weeks': [
            {
              'number': 1,
              'start': '2026-12-07',
              'end': '2026-12-09',
              'done': 1,
              'total': 3,
              'days': [
                {
                  'date': '2026-12-07',
                  'state': 'done',
                  'extra': false,
                  'entry_ids': [1],
                },
                {
                  'date': '2026-12-08',
                  'state': 'missing',
                  'extra': false,
                  'entry_ids': <int>[],
                },
                {
                  'date': '2026-12-09',
                  'state': 'today',
                  'extra': false,
                  'entry_ids': <int>[],
                },
              ],
            },
            {
              'number': 2,
              'start': '2026-12-14',
              'end': '2026-12-16',
              'done': 0,
              'total': 3,
              'days': [
                {
                  'date': '2026-12-14',
                  'state': 'today',
                  'extra': false,
                  'entry_ids': <int>[],
                },
                {
                  'date': '2026-12-15',
                  'state': 'upcoming',
                  'extra': false,
                  'entry_ids': <int>[],
                },
                {
                  'date': '2026-12-16',
                  'state': 'upcoming',
                  'extra': false,
                  'entry_ids': <int>[],
                },
              ],
            },
          ],
        };
      api.createdEntries.add({
        'id': 1,
        'date': '2026-12-07',
        'description': 'Completed week 1 setup.',
        'supervisor_status': 'validated',
        'week': 1,
        'editable': true,
        'attachments': <JsonMap>[],
      });

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-logbook')));
      await tester.pumpAndSettle();

      // Switch to Week 2 so Monday 14 Dec renders with MON badge and pager has Previous week -> W1.
      await tester.tap(find.text('W2'));
      await tester.pumpAndSettle();
      final monBadge = find.byKey(const Key('logbook-day-badge-2026-12-14'));
      expect(monBadge, findsOneWidget);
      expect(
        find.descendant(of: monBadge, matching: find.text('MON')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: monBadge, matching: find.text('14')),
        findsOneWidget,
      );

      // Tap pill bar to focus & scroll Monday below the header, then tap badge to open pass pager.
      await tester.tap(
        find.byKey(const ValueKey('logbook-day-pill-2026-12-14')),
      );
      await tester.pumpAndSettle();
      await tester.tap(monBadge);
      await tester.pumpAndSettle();
      expect(find.text('WEEK 2'), findsOneWidget);

      // Hold a partial drag right to reveal the half-width Previous week card cleanly on-screen.
      final pagerBox = find.byType(PageView);
      final gesture = await tester.startGesture(tester.getCenter(pagerBox));
      await gesture.moveBy(const Offset(24, 0));
      await gesture.moveBy(const Offset(220, 0));
      await tester.pump();
      final prevSurface = find.byKey(const Key('week-jump-card-1'));
      expect(prevSurface, findsOneWidget);
      final pagerWidth = tester.getSize(pagerBox).width;
      final prevWidth = tester.getSize(prevSurface).width;
      expect(prevWidth, lessThan(pagerWidth * 0.55));

      // Continue dragging past the threshold and release to auto-switch smoothly to WEEK 1.
      await gesture.moveBy(const Offset(260, 0));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('WEEK 1'), findsOneWidget);

      // Close pager and open NewEntrySheet -> Choose Files opens Photos/Camera/Files and supports Add More.
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('logbook-day-pill-2026-12-09')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Write entry'));
      await tester.tap(find.text('Write entry'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('sheet-add-file-btn')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sheet-add-file-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('entry-attach-photos')), findsOneWidget);
      expect(find.byKey(const Key('entry-attach-camera')), findsOneWidget);
      expect(find.byKey(const Key('entry-attach-files')), findsOneWidget);

      await tester.tap(find.byKey(const Key('entry-attach-photos')));
      await tester.pumpAndSettle();
      expect(find.text('lab_1.png'), findsOneWidget);
      expect(find.text('Add More'), findsOneWidget);
      expect(find.byKey(const Key('sheet-add-more-tile')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('sheet-add-more-tile')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sheet-add-more-tile')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('entry-attach-camera')));
      await tester.pumpAndSettle();
      expect(find.text('lab_cam.png'), findsOneWidget);
      expect(find.text('Bottom attachments (2)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'messages photo cache loads remote image once and reuses cache across tab switches',
    (tester) async {
      ChatMediaCache.clearMemory();
      ChatMediaCache.disableDiskForTest = true;
      addTearDown(() {
        ChatMediaCache.disableDiskForTest = false;
        ChatMediaCache.clearMemory();
      });

      final png = Uint8List.fromList([
        137,
        80,
        78,
        71,
        13,
        10,
        26,
        10,
        0,
        0,
        0,
        13,
        73,
        72,
        68,
        82,
        0,
        0,
        0,
        1,
        0,
        0,
        0,
        1,
        8,
        6,
        0,
        0,
        0,
        31,
        21,
        196,
        137,
        0,
        0,
        0,
        13,
        73,
        68,
        65,
        84,
        120,
        156,
        99,
        248,
        255,
        255,
        63,
        0,
        5,
        254,
        2,
        254,
        167,
        53,
        129,
        132,
        0,
        0,
        0,
        0,
        73,
        69,
        78,
        68,
        174,
        66,
        96,
        130,
      ]);

      final api = _FakeMobileApi()
        ..attachmentBytesOverride = png
        ..conversationMessages.add({
          'message': 'Site photo check',
          'type': 'image',
          'sender_type': r'App\Models\Student',
          'sender_id': 7,
          'attachment': {
            'name': 'site_cached.png',
            'mime': 'image/png',
            'url': 'https://cdn.example.test/site_cached.png',
          },
          'created_at_iso': DateTime.now().toUtc().toIso8601String(),
        });

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dock-chat')));
      await tester.pumpAndSettle();
      expect(api.attachmentBytesCalls, 1);
      expect(ChatMediaCache.memoryEntryCount, 1);

      // Switch away and back to Messages: photo stays cached with 0 extra fetches.
      await tester.tap(find.byKey(const Key('dock-home')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-chat')));
      await tester.pumpAndSettle();
      expect(api.attachmentBytesCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'daily brief top-edge drag resists tightly and settles without hard jump',
    (tester) async {
      tester.view.physicalSize = const Size(428, 926);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_appWithShell(_FakeMobileApi()));
      await tester.pumpAndSettle();

      final handle = find.byKey(const Key('daily-brief-drag-handle'));
      expect(handle, findsOneWidget);

      // Drag hard straight to the top edge; rubber-band excursion stays <= 24px
      // and settles monotonically to topMin without bouncing past it.
      await tester.drag(handle, const Offset(0, -1200));
      final maxTopExcursion = 76.0 - tester.getTopLeft(handle).dy;
      expect(maxTopExcursion, lessThanOrEqualTo(24.0));

      await tester.pump(const Duration(milliseconds: 120));
      final midSettleY = tester.getTopLeft(handle).dy;
      await tester.pumpAndSettle();
      final settledY = tester.getTopLeft(handle).dy;
      expect(settledY, closeTo(76.0, 1.5));
      expect(midSettleY, lessThanOrEqualTo(settledY + 1.0));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'messages open at latest bottom on switch, sync incoming messages live with read receipts, and update unread nav badge',
    (tester) async {
      final nowUtc = DateTime.now().toUtc();
      final api = _FakeMobileApi();
      for (var i = 1; i <= 24; i++) {
        api.supervisorConversationMessages.add({
          'id': 100 + i,
          'message': 'Supervisor msg $i',
          'type': 'text',
          'sender_type': r'App\Models\Supervisor',
          'sender_id': 9,
          'created_at_iso': nowUtc
              .subtract(Duration(minutes: 30 - i))
              .toIso8601String(),
        });
      }
      api.conversationMessages.add({
        'id': 1,
        'message': 'Lecturer initial note',
        'type': 'text',
        'sender_type': r'App\Models\Lecturer',
        'sender_id': 4,
        'created_at_iso': nowUtc
            .subtract(const Duration(minutes: 40))
            .toIso8601String(),
      });

      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();

      // Unread count updates live on Dashboard after 3s poll even in unfocused (inactive) window.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(find.text('3'), findsNothing);
      api.unreadMessagesOverride = 3;
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.text('3'), findsWidgets);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      // Open Messages -> Lecturer, then tap header to switch to Supervisor.
      await tester.tap(find.byKey(const Key('dock-chat')));
      await tester.pumpAndSettle();
      expect(find.text('Lecturer initial note'), findsOneWidget);

      await tester.tap(find.byKey(const Key('messages-contact-toggle')));
      await tester.pumpAndSettle();

      // Jumps straight to the latest bottom message instead of starting at top msg 1.
      expect(find.text('Supervisor msg 24'), findsOneWidget);
      expect(find.text('Supervisor msg 1'), findsNothing);

      // Simulate split-screen unfocused Chrome window (AppLifecycleState.inactive) while
      // partner sends 3 new messages from web.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      api.markedReadConversations.clear();
      api.supervisorConversationMessages.addAll([
        {
          'id': 201,
          'message': 'Live reply 1',
          'type': 'text',
          'sender_type': r'App\Models\Supervisor',
          'sender_id': 9,
          'created_at_iso': DateTime.now().toUtc().toIso8601String(),
        },
        {
          'id': 202,
          'message': 'Live reply 2',
          'type': 'text',
          'sender_type': r'App\Models\Supervisor',
          'sender_id': 9,
          'created_at_iso': DateTime.now().toUtc().toIso8601String(),
        },
        {
          'id': 203,
          'message': 'Live reply 3',
          'type': 'text',
          'sender_type': r'App\Models\Supervisor',
          'sender_id': 9,
          'created_at_iso': DateTime.now().toUtc().toIso8601String(),
        },
      ]);
      api.unreadMessagesOverride = 0;

      // Advancing 1.5s triggers active conversation poll while inactive, shows all 3, and marks read.
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
      expect(find.text('Live reply 1'), findsOneWidget);
      expect(find.text('Live reply 2'), findsOneWidget);
      expect(find.text('Live reply 3'), findsOneWidget);
      expect(api.markedReadConversations, contains(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'messages load earlier history on scroll up, keep it across polls, and ignore diagonal reply drags',
    (tester) async {
      final today = DateTime.now();
      String timestamp(DateTime date) =>
          '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} '
          '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}:00';

      final api = _FakeMobileApi()
        ..conversationHasMoreOverride = true
        ..olderConversationMessages.addAll([
          for (var i = 1; i <= 5; i++)
            {
              'message_id': i,
              'message': 'Older archived msg $i',
              'sender_type': r'App\Models\Student',
              'sender_id': 1,
              'created_at': timestamp(today),
            },
        ])
        ..conversationMessages.addAll([
          for (var i = 6; i <= 25; i++)
            {
              'message_id': i,
              'message': 'Latest page msg $i',
              'sender_type': r'App\Models\Student',
              'sender_id': 1,
              'created_at': timestamp(today),
            },
        ]);

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-chat')));
      await tester.pumpAndSettle();

      expect(find.text('Latest page msg 25'), findsOneWidget);
      expect(find.text('Older archived msg 1'), findsNothing);

      // Diagonal vertical drag on a bubble should scroll without opening reply preview.
      final visibleBubble = find.text('Latest page msg 22');
      await tester.drag(visibleBubble, const Offset(18, 220));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('messages-reply-preview')), findsNothing);

      // Scroll all the way to the top to trigger older pagination.
      final thread = find.byKey(const ValueKey('messages-thread-0'));
      await tester.drag(thread, const Offset(0, 2200));
      await tester.pumpAndSettle();

      expect(api.recordedBeforeCursors, contains(6));
      await tester.drag(thread, const Offset(0, 1200));
      await tester.pumpAndSettle();
      expect(find.text('Older archived msg 1'), findsOneWidget);
      final scrollFinder = find.descendant(
        of: thread,
        matching: find.byType(Scrollable),
      );
      expect(
        tester.state<ScrollableState>(scrollFinder).position.pixels,
        greaterThan(0),
      );

      // Background poll tick must not wipe older loaded messages.
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
      expect(find.text('Older archived msg 1'), findsOneWidget);

      // Deliberate horizontal right swipe still opens reply preview.
      final swipeTarget = find.text('Older archived msg 1');
      await tester.ensureVisible(swipeTarget);
      await tester.drag(swipeTarget, const Offset(95, 0));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('messages-reply-preview')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'modern sign-in screen opens registration, tracks 4 steps across 2 wizard pages, and signs in new student',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _FakeMobileApi();
      await tester.pumpWidget(
        ELogbookApp(
          api: api,
          splashAudioController: _FakeSplashAudioController(),
        ),
      );
      await tester.pumpAndSettle();

      // Upgraded sign-in screen shows Keep me signed in + Create an account link.
      expect(find.byKey(const Key('keep-signed-in-checkbox')), findsOneWidget);
      expect(find.byKey(const Key('open-register-btn')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('open-register-btn')));
      await tester.tap(find.byKey(const Key('open-register-btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('mobile-register-screen')), findsOneWidget);
      expect(find.text('Your internship\nstory starts here'), findsOneWidget);
      expect(find.text('1 of 4 steps done'), findsOneWidget);

      // Fill login section -> progress advances cleanly to 2 of 4.
      await tester.enterText(
        find.byKey(const Key('register-name')),
        'Nurul Izzah Azman',
      );
      await tester.enterText(
        find.byKey(const Key('register-email')),
        'izzah@example.test',
      );
      await tester.enterText(
        find.byKey(const Key('register-password')),
        'Secret123',
      );
      await tester.enterText(
        find.byKey(const Key('register-password-confirm')),
        'Secret123',
      );
      await tester.pump();
      expect(find.text('2 of 4 steps done'), findsOneWidget);

      // Fill student details -> progress reaches 3 of 4, then tap Next to Step 2.
      await tester.enterText(
        find.byKey(const Key('register-matric')),
        '2025110501',
      );
      await tester.enterText(
        find.byKey(const Key('register-phone')),
        '0123456789',
      );
      await tester.enterText(
        find.byKey(const Key('register-course')),
        'Computer Science',
      );
      await tester.pump();
      expect(find.text('3 of 4 steps done'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('register-next')));
      await tester.tap(find.byKey(const Key('register-next')));
      await tester.pumpAndSettle();

      // Step 2: Fill required workplace fields + optional Industry supervisor.
      expect(find.text('Step 2 of 2 · Internship workplace'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('register-company-name')),
        'Petronas Digital Sdn Bhd',
      );
      await tester.enterText(
        find.byKey(const Key('register-company-address')),
        'Tower 1, KLCC, 50088 Kuala Lumpur',
      );
      await tester.enterText(
        find.byKey(const Key('register-company-phone')),
        '03-8888 1234',
      );
      await tester.enterText(
        find.byKey(const Key('register-company-email')),
        'internship@company.my',
      );
      await tester.ensureVisible(
        find.byKey(const Key('register-internship-weeks')),
      );
      await tester.enterText(
        find.byKey(const Key('register-internship-weeks')),
        '16',
      );
      await tester.ensureVisible(find.byKey(const Key('register-day-6')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('register-day-6')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('register-svo-name')));
      await tester.enterText(
        find.byKey(const Key('register-svo-name')),
        'Encik Farid Hakim',
      );
      await tester.pump();
      expect(find.text('4 of 4 steps done'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('register-submit')));
      await tester.tap(find.byKey(const Key('register-submit')));
      await tester.pumpAndSettle();

      expect(api.registerCalls, 1);
      expect(api.student['company_name'], 'Petronas Digital Sdn Bhd');
      expect(api.student['internship_weeks'], 16);
      expect(api.student['working_days'], [1, 2, 3, 4, 5, 6]);
      expect(find.text('Hi, Nurul'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'MobileApi fetchLecturers and register call mobile auth endpoints',
    () async {
      final requests = <http.Request>[];
      final store = _MemoryCredentialStore();
      final api = MobileApi(
        defaultBaseUrl: 'https://api.example.test',
        credentialStore: store,
        client: MockClient((request) async {
          requests.add(request);
          if (request.url.path.endsWith('/lecturers')) {
            return http.Response(
              '{"lecturers":[{"id":4,"name":"Dr. Aina","faculty":"FSKM"}]}',
              200,
            );
          }
          return http.Response(
            '{"token":"reg-token-99","student":{"id":12,"name":"Nurul Izzah"}}',
            201,
          );
        }),
      );

      final lecturers = await api.fetchLecturers();
      expect(lecturers, hasLength(1));
      expect(lecturers.first['name'], 'Dr. Aina');

      final student = await api.register(
        name: 'Nurul Izzah',
        email: 'izzah@example.test',
        password: 'Password123',
        passwordConfirmation: 'Password123',
        matricNo: '2025110501',
        lecturerId: 4,
        companyName: 'Petronas Digital Sdn Bhd',
        organizationAddress: 'KLCC, Kuala Lumpur',
        companyPhone: '03-8888 1234',
        companyEmail: 'internship@company.my',
        internshipStart: '2026-10-05',
        internshipWeeks: 16,
        workingDays: [1, 2, 3, 4, 5, 6],
      );
      expect(student['id'], 12);
      expect(await store.read('mobile_api_token'), 'reg-token-99');
      expect(requests.last.url.path, '/api/mobile/register');
      final sentBody = jsonDecode(requests.last.body) as Map<String, dynamic>;
      expect(sentBody['lecturer_id'], 4);
      expect(sentBody['company_name'], 'Petronas Digital Sdn Bhd');
      expect(sentBody['company_email'], 'internship@company.my');
      expect(sentBody['internship_start'], '2026-10-05');
      expect(sentBody['internship_weeks'], 16);
      expect(sentBody['working_days'], [1, 2, 3, 4, 5, 6]);
    },
  );

  testWidgets(
    'student profile displays registration, company, and photo memories without handle or follow button',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      ChatMediaCache.clearMemory();
      ChatMediaCache.disableDiskForTest = true;
      final tinyPng = Uint8List.fromList(const [
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x00,
        0x00,
        0x00,
        0x0D,
        0x49,
        0x48,
        0x44,
        0x52,
        0x00,
        0x00,
        0x00,
        0x01,
        0x00,
        0x00,
        0x00,
        0x01,
        0x08,
        0x06,
        0x00,
        0x00,
        0x00,
        0x1F,
        0x15,
        0xC4,
        0x89,
        0x00,
        0x00,
        0x00,
        0x0A,
        0x49,
        0x44,
        0x41,
        0x54,
        0x78,
        0x9C,
        0x63,
        0x00,
        0x01,
        0x00,
        0x00,
        0x05,
        0x00,
        0x01,
        0x0D,
        0x0A,
        0x2D,
        0xB4,
        0x00,
        0x00,
        0x00,
        0x00,
        0x49,
        0x45,
        0x4E,
        0x44,
        0xAE,
        0x42,
        0x60,
        0x82,
      ]);

      final api = _FakeMobileApi()
        ..attachmentBytesOverride = tinyPng
        ..profileOverride = {
          'student': {
            'id': 7,
            'name': 'Alya Hassan',
            'email': 'alya@student.test',
            'matric_no': '2025110501',
            'phone_no': '0123456789',
            'course': 'Computer Science',
            'university': 'Universiti Teknologi MARA',
            'lecturer': 'Dr. Aina Rahman',
            'lecturer_email': 'aina@uitm.edu.my',
            'lecturer_faculty': 'FSKM',
            'internship_start': '2026-10-05',
            'internship_weeks': 14,
            'working_days': 'Mon, Tue, Wed, Thu, Fri',
            'profile_photo_url': null,
            'cover_photo_url': null,
            'company': {
              'name': 'Petronas Digital Sdn Bhd',
              'department': 'Cloud Ops',
              'address': 'Tower 1, KLCC',
              'phone': '03-8888 1234',
              'email': 'internship@company.my',
            },
            'industry_supervisor': {
              'name': 'Encik Farid Hakim',
              'position': 'Tech Lead',
              'phone': '019-234 5678',
              'email': 'farid@company.my',
            },
          },
          'stats': {'entries': 5, 'photos': 2, 'weeks': 14},
          'memories': [
            {
              'id': 'logbook-1',
              'source': 'logbook',
              'label': 'Week 1 · 09 Oct',
              'title': 'Office kickoff',
              'date': '2026-10-09',
              'url': 'https://example.test/mem1.png',
              'name': 'kickoff.png',
            },
            {
              'id': 'calendar-2',
              'source': 'calendar',
              'label': 'Calendar · 16 Dec',
              'title': 'Site note',
              'date': '2026-12-16',
              'url': 'https://example.test/mem2.png',
              'name': 'note.png',
            },
          ],
        };

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dashboard-profile-btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('student-profile-screen')), findsOneWidget);
      expect(find.text('Follow'), findsNothing);
      expect(find.textContaining('@alyahassan'), findsNothing);
      expect(find.text('2025110501'), findsOneWidget);
      expect(find.text('0123456789'), findsOneWidget);
      expect(find.text('Universiti Teknologi MARA'), findsOneWidget);

      // Company tab shows workplace + optional industry supervisor details.
      await tester.tap(find.byKey(const Key('profile-tab-company')));
      await tester.pumpAndSettle();
      expect(find.text('Petronas Digital Sdn Bhd'), findsOneWidget);
      expect(find.text('Encik Farid Hakim'), findsOneWidget);

      // Memories tab shows uploaded photos grid with filter counts.
      await tester.tap(find.byKey(const Key('profile-tab-memories')));
      await tester.pumpAndSettle();
      expect(find.text('All (2)'), findsOneWidget);
      expect(find.text('Week 1 · 09 Oct'), findsOneWidget);
      expect(find.text('Calendar · 16 Dec'), findsOneWidget);

      // Edit photos sheet opens cleanly with Profile & Background cover options.
      await tester.tap(find.byKey(const Key('profile-edit-photos-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('profile-choose-avatar')), findsOneWidget);
      expect(find.byKey(const Key('profile-choose-cover')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'student profile photo shows on all five mobile navigation tabs',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      ChatMediaCache.clearMemory();
      ChatMediaCache.disableDiskForTest = true;
      final tinyPng = Uint8List.fromList(const [
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x00,
        0x00,
        0x00,
        0x0D,
        0x49,
        0x48,
        0x44,
        0x52,
        0x00,
        0x00,
        0x00,
        0x01,
        0x00,
        0x00,
        0x00,
        0x01,
        0x08,
        0x06,
        0x00,
        0x00,
        0x00,
        0x1F,
        0x15,
        0xC4,
        0x89,
        0x00,
        0x00,
        0x00,
        0x0A,
        0x49,
        0x44,
        0x41,
        0x54,
        0x78,
        0x9C,
        0x63,
        0x00,
        0x01,
        0x00,
        0x00,
        0x05,
        0x00,
        0x01,
        0x0D,
        0x0A,
        0x2D,
        0xB4,
        0x00,
        0x00,
        0x00,
        0x00,
        0x49,
        0x45,
        0x4E,
        0x44,
        0xAE,
        0x42,
        0x60,
        0x82,
      ]);

      final api = _FakeMobileApi()..attachmentBytesOverride = tinyPng;
      api.student['profile_photo_url'] = '/uploads/student-avatar.png';
      await ChatMediaCache.put(
        'http://api.example.test/uploads/student-avatar.png',
        tinyPng,
      );

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();

      // All 5 tabs live inside an IndexedStack, or at minimum each selected tab
      // displays the cached student avatar image without initial fallback.
      expect(find.byKey(const Key('student-avatar-image')), findsWidgets);

      for (final dockKey in const [
        Key('dock-logbook'),
        Key('dock-calendar'),
        Key('dock-attendance'),
        Key('dock-chat'),
      ]) {
        await tester.tap(find.byKey(dockKey));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('student-avatar-image')), findsWidgets);
        expect(tester.takeException(), isNull);
      }
    },
  );

  test('friendlyErrorMessage sanitizes socket and URI errors', () {
    const rawNetwork =
        "ClientException with SocketException: Failed host lookup: 'elogbooksystem-5mov.onrender.com' "
        '(OS Error: nodename nor servname provided, or not known, errno = 8), '
        'uri=https://elogbooksystem-5mov.onrender.com/api/mobile/logbooks/1226';
    expect(
      friendlyErrorMessage(Exception(rawNetwork)),
      'No internet connection. Check your network and try again.',
    );
    expect(
      friendlyErrorMessage(MobileApiException('Invalid credentials')),
      'Invalid credentials',
    );
  });

  testWidgets(
    'showAppStatusDialog shows success auto-dismiss and error retry/close',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  TextButton(
                    key: const Key('open-success-dialog'),
                    onPressed: () => showAppStatusDialog(
                      context,
                      tone: AppStatusTone.success,
                      title: 'Saved',
                      message: 'Logbook entry saved.',
                      autoDismiss: true,
                    ),
                    child: const Text('Success'),
                  ),
                  TextButton(
                    key: const Key('open-error-dialog'),
                    onPressed: () => showAppStatusDialog(
                      context,
                      tone: AppStatusTone.error,
                      title: 'Save failed',
                      message: "ClientException with SocketException: Failed host lookup: 'elogbooksystem-5mov.onrender.com'",
                      onRetry: () {},
                    ),
                    child: const Text('Error'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open-success-dialog')));
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const Key('app-status-dialog')), findsOneWidget);
      expect(find.byKey(const Key('app-status-icon-success')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1000));
      expect(find.byKey(const Key('app-status-dialog')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app-status-dialog')), findsNothing);

      await tester.tap(find.byKey(const Key('open-error-dialog')));
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const Key('app-status-dialog')), findsOneWidget);
      expect(find.byKey(const Key('app-status-icon-error')), findsOneWidget);
      expect(find.textContaining('ClientException'), findsNothing);
      expect(find.byKey(const Key('app-status-retry')), findsOneWidget);
      await tester.tap(find.byKey(const Key('app-status-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app-status-dialog')), findsNothing);
    },
  );

  testWidgets('NotificationsScreen groups by Today/Yesterday and marks read', (
    tester,
  ) async {
    final now = DateTime.now();
    final todayIso = DateTime(
      now.year,
      now.month,
      now.day,
      9,
      30,
    ).toIso8601String();
    final yesterday = now.subtract(const Duration(days: 1));
    final yesterdayIso = DateTime(
      yesterday.year,
      yesterday.month,
      yesterday.day,
      16,
      15,
    ).toIso8601String();

    final api = _FakeMobileApi()
      ..notificationsOverride = [
        {
          'id': 101,
          'type': 'message',
          'category': 'messages',
          'label': 'Message',
          'title': 'Supervisor replied',
          'body': 'Updated schedule attached.',
          'url': '/student/messages',
          'unread': true,
          'created_at': todayIso,
        },
        {
          'id': 102,
          'type': 'entry',
          'category': 'entries',
          'label': 'Logbook',
          'title': 'Week 10 approved',
          'body': 'Your lecturer reviewed your logbook.',
          'url': '/student/logbook',
          'unread': false,
          'created_at': yesterdayIso,
        },
      ];

    await tester.pumpWidget(_appWithShell(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dashboard-notifications-btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('notifications-sheet')), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.byKey(const Key('notif-unread-badge')), findsOneWidget);

    await tester.tap(find.byKey(const Key('notifications-mark-all-read')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notif-unread-badge')), findsNothing);

    await tester.tap(find.byKey(const Key('notifications-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notifications-sheet')), findsNothing);
  });

  testWidgets(
    'editing entry from pass pager saves, closes pager, and shows Entry Updated card',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _FakeMobileApi()
        ..plannerResponse = {
          'start_date': '2026-12-07',
          'total_weeks': 1,
          'working_days': [1, 2, 3, 4, 5],
          'weeks': [
            {
              'number': 1,
              'start': '2026-12-07',
              'end': '2026-12-13',
              'required': 5,
              'done': 1,
              'missing': 0,
              'percent': 20,
              'status': 'current',
              'is_current': true,
              'days': [
                {
                  'date': '2026-12-07',
                  'state': 'done',
                  'extra': false,
                  'entry_ids': [1],
                },
              ],
            },
          ],
        };
      api.createdEntries.add({
        'id': 1,
        'date': '2026-12-07',
        'description': 'Initial Monday logbook entry text.',
        'supervisor_status': 'pending',
        'week': 1,
        'editable': true,
        'attachments': <JsonMap>[],
      });

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dock-logbook')));
      await tester.pumpAndSettle();

      // Open Pass Pager for 2026-12-07 (already active -> single tap opens pager).
      await tester.tap(find.byKey(const ValueKey('logbook-day-2026-12-07')));
      await tester.pumpAndSettle();
      expect(find.text('Edit entry'), findsOneWidget);

      await tester.tap(find.text('Edit entry'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('description-field')),
        'Updated Monday entry saved from pass pager.',
      );
      await tester.pump();

      final updateBtn = find.text('Update Entry');
      await tester.ensureVisible(updateBtn);
      await tester.tap(updateBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      // Pager closes, updated text renders on the stack card, and Entry Updated modal appears.
      expect(find.text('Back'), findsNothing);
      expect(
        find.text('Updated Monday entry saved from pass pager.'),
        findsAtLeastNWidgets(1),
      );
      expect(find.byKey(const Key('app-status-dialog')), findsOneWidget);
      expect(find.byKey(const Key('app-status-icon-success')), findsOneWidget);
      expect(find.text('Entry Updated'), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app-status-dialog')), findsNothing);
      expect(
        api.createdEntries.first['description'],
        'Updated Monday entry saved from pass pager.',
      );
    },
  );

  testWidgets(
    'newly registered student shows Week 1 of 16 and 6 working days instead of Week 51',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final todayStr = DateTime.now().toIso8601String().substring(0, 10);
      final api = _FakeMobileApi()
        ..student['internship_start'] = todayStr
        ..student['internship_weeks'] = 16
        ..student['working_days'] = [1, 2, 3, 4, 5, 6]
        ..plannerResponse = {
          'start_date': todayStr,
          'total_weeks': 16,
          'working_days': [1, 2, 3, 4, 5, 6],
          'weeks': [
            {
              'number': 1,
              'start': todayStr,
              'end': todayStr,
              'required': 6,
              'done': 0,
              'missing': 0,
              'percent': 0,
              'status': 'current',
              'is_current': true,
              'days': <JsonMap>[],
            },
          ],
        };

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();

      expect(find.textContaining('Week 1 of 16'), findsOneWidget);
      expect(find.textContaining('Week 51'), findsNothing);
      expect(find.text('0 / 6 logged'), findsOneWidget);
    },
  );

  testWidgets(
    'student profile edit submits pending request and shows pending admin approval banner',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _FakeMobileApi()
        ..profileOverride = {
          'student': {
            'id': 7,
            'name': 'Alya Hassan',
            'email': 'alya@student.test',
            'matric_no': '2025110501',
            'phone_no': '0123456789',
            'course': 'Computer Science',
            'internship_start': '2026-10-05',
            'internship_weeks': 14,
            'working_days': 'Mon, Tue, Wed, Thu, Fri',
            'working_days_list': [1, 2, 3, 4, 5],
            'company': {
              'name': 'Old Co Sdn Bhd',
              'department': 'IT',
              'address': 'KL',
              'phone': '03-1111 2222',
              'email': 'hr@old.test',
            },
            'industry_supervisor': <String, dynamic>{},
          },
          'pending_change_request': null,
          'stats': {'entries': 0, 'photos': 0, 'weeks': 14},
          'memories': <JsonMap>[],
        };

      await tester.pumpWidget(_appWithShell(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dashboard-profile-btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('profile-edit-btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('profile-edit-phone')),
        '019-999 8888',
      );
      await tester.ensureVisible(find.byKey(const Key('profile-edit-day-6')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('profile-edit-day-6')));
      await tester.pump();

      await tester.tap(find.byKey(const Key('profile-edit-submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(api.profileChangeCalls, 1);
      expect(api.lastProfileChangePayload?['phone_no'], '019-999 8888');
      expect(
        api.lastProfileChangePayload?['working_days'],
        [1, 2, 3, 4, 5, 6],
      );
      expect(find.byKey(const Key('app-status-dialog')), findsOneWidget);
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.byKey(const Key('profile-pending-banner')), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app-status-dialog')), findsNothing);
      expect(find.text('Pending admin approval'), findsOneWidget);
    },
  );
}

Widget _appWithShell(
  _FakeMobileApi api, {
  Key? shellKey,
  ClockInLocationDetector? locationDetector,
}) => MaterialApp(
  home: StudentShell(
    key: shellKey,
    api: api,
    student: api.student,
    locationDetector: locationDetector,
    onSignOut: () async {},
  ),
);

Finder _calendarScrollable() => find
    .descendant(
      of: find.byKey(const PageStorageKey<String>('calendar')),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    )
    .first;

Future<void> _scrollCalendarTargetIntoView(
  WidgetTester tester,
  Finder target,
) async {
  final position = tester
      .state<ScrollableState>(_calendarScrollable())
      .position;
  final rect = tester.getRect(target);
  final screenHeight =
      tester.view.physicalSize.height / tester.view.devicePixelRatio;
  const topInset = 140.0;
  const bottomInset = 160.0;
  final delta = rect.top < topInset
      ? rect.top - topInset
      : rect.bottom > screenHeight - bottomInset
      ? rect.bottom - (screenHeight - bottomInset)
      : 0.0;
  if (delta != 0) {
    position.jumpTo(
      (position.pixels + delta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }
  await tester.pumpAndSettle();
}

class _FakeMobileApi extends MobileApi {
  _FakeMobileApi()
    : super(
        credentialStore: _MemoryCredentialStore(),
        defaultBaseUrl: 'http://api.example.test',
      );

  final Map<String, dynamic> student = {
    'id': 7,
    'student_id': 7,
    'name': 'Alya Hassan',
    'email': 'student@example.test',
  };
  final List<JsonMap> createdEntries = [];
  final List<String> createdCalendarTasks = [];
  final List<String> updatedCalendarTasks = [];
  final List<JsonMap> _calendarTimeline = [];
  final Map<String, JsonMap> _calendarPins = {};
  final List<JsonMap> _calendarTasks = [
    {'id': 101, 'title': 'Calendar task', 'is_completed': false},
  ];
  int _nextCalendarScheduleId = 700;
  int _nextCalendarTodoId = 800;
  final List<JsonMap> conversationMessages = [];
  final List<JsonMap> olderConversationMessages = [];
  final List<JsonMap> supervisorConversationMessages = [];
  final List<int> markedReadConversations = [];
  final List<int> recordedBeforeCursors = [];
  bool conversationHasMoreOverride = false;
  int unreadMessagesOverride = 0;
  final List<String> sentClientMessageIds = [];
  int conversationCalls = 0;
  int exportPdfCalls = 0;
  JsonMap? savedUniversity;
  int taskToggleCalls = 0;
  int aiHelpCalls = 0;
  int profileChangeCalls = 0;
  Map<String, dynamic>? lastProfileChangePayload;
  String? lastAiRole;
  String? lastAiBackground;
  int signInCalls = 0;
  int registerCalls = 0;
  String? dashboardError;
  bool calendarWithNote = false;
  List<JsonMap> calendarImagesOverride = [];
  final Map<String, Completer<Uint8List>> pendingAttachmentBytes = {};
  int calendarDayCalls = 0;
  String? lastCalendarDayRequested;
  JsonMap? attendanceOverride;
  JsonMap? profileOverride;
  JsonMap? lastClockIn;
  List<JsonMap> notificationsOverride = [];
  List<JsonMap> deadlinesOverride = [];
  List<JsonMap> recentEntriesOverride = [];
  JsonMap plannerResponse = {
    'start_date': null,
    'total_weeks': 0,
    'working_days': <int>[],
    'weeks': <JsonMap>[],
  };
  List<int> savedWorkingDays = [];
  JsonMap attendanceResponse = {
    'summary': {'present': 0, 'late': 0, 'absent': 0},
    'records': <JsonMap>[],
  };
  int attendanceCalls = 0;
  int attachmentBytesCalls = 0;
  Uint8List? attachmentBytesOverride;
  final List<String> attendanceWeeks = [];
  final List<({String message, String? attachmentName})> sentMessages = [];

  @override
  Future<Uint8List> attachmentBytes(String value) async {
    attachmentBytesCalls++;
    final pending = pendingAttachmentBytes[value];
    if (pending != null) return pending.future;
    if (attachmentBytesOverride != null) return attachmentBytesOverride!;
    return Uint8List(0);
  }

  @override
  Future<JsonMap> calendarDay(DateTime date) async {
    calendarDayCalls++;
    lastCalendarDayRequested =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    return {
      'date': lastCalendarDayRequested,
      'note': {'body': calendarWithNote ? 'Calendar note from the API' : ''},
      'images': List<JsonMap>.from(calendarImagesOverride),
      'tasks': calendarWithNote ? List<JsonMap>.from(_calendarTasks) : <JsonMap>[],
      'timeline': <JsonMap>[],
    };
  }

  @override
  Future<JsonMap?> restoreSession() async => null;

  @override
  Future<JsonMap> signIn({
    required String email,
    required String password,
    String? serverUrl,
    bool keepSignedIn = true,
  }) async {
    signInCalls++;
    return student;
  }

  @override
  Future<List<JsonMap>> fetchLecturers({String? serverUrl}) async => const [
    {'id': 4, 'name': 'Dr. Aina Rahman', 'faculty': 'Computing'},
  ];

  @override
  Future<JsonMap> register({
    String? serverUrl,
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
    required String matricNo,
    String? phoneNo,
    String? course,
    int? lecturerId,
    required String companyName,
    required String organizationAddress,
    required String companyPhone,
    required String companyEmail,
    String? companySupervisorName,
    String? companySupervisorPosition,
    String? companySupervisorPhone,
    String? companySupervisorEmail,
    String? internshipStart,
    int? internshipWeeks,
    List<int>? workingDays,
  }) async {
    registerCalls++;
    student['name'] = name.trim();
    student['email'] = email.trim();
    student['matric_no'] = matricNo.trim();
    student['company_name'] = companyName.trim();
    student['organization_address'] = organizationAddress.trim();
    student['company_phone'] = companyPhone.trim();
    student['company_email'] = companyEmail.trim();
    if (companySupervisorName != null &&
        companySupervisorName.trim().isNotEmpty) {
      student['company_supervisor_name'] = companySupervisorName.trim();
    }
    if (internshipStart != null && internshipStart.trim().isNotEmpty) {
      student['internship_start'] = internshipStart.trim();
    }
    if (internshipWeeks != null) {
      student['internship_weeks'] = internshipWeeks;
    }
    if (workingDays != null && workingDays.isNotEmpty) {
      student['working_days'] = workingDays;
    }
    return student;
  }

  @override
  Future<JsonMap> clockIn(
    String workMode, {
    String? locationStatus,
    double? latitude,
    double? longitude,
    double? accuracy,
  }) async {
    lastClockIn = {
      'work_mode': workMode,
      'location_status': locationStatus,
      'latitude': latitude,
      'longitude': longitude,
      'accuracy': accuracy,
    };
    final isHome = workMode.toLowerCase() == 'home';
    attendanceOverride = {
      'status': 'present',
      'work_mode': workMode,
      'check_in': DateTime.now().toIso8601String(),
      'check_out': null,
      'location_status': isHome
          ? 'unavailable'
          : (locationStatus ?? 'unavailable'),
      'location_name': !isHome && locationStatus == 'shared'
          ? 'Menara TM, Kuala Lumpur'
          : null,
      'latitude': isHome ? null : latitude,
      'longitude': isHome ? null : longitude,
      'location_accuracy': isHome ? null : accuracy?.round(),
    };
    return {'ok': true};
  }

  @override
  Future<JsonMap> profile() async {
    if (profileOverride != null) return profileOverride!;
    return {
      'student': student,
      'stats': {'entries': createdEntries.length, 'photos': 0, 'weeks': 14},
      'memories': <JsonMap>[],
    };
  }

  @override
  Future<JsonMap> requestProfileChange(Map<String, dynamic> fields) async {
    profileChangeCalls++;
    lastProfileChangePayload = Map<String, dynamic>.from(fields);
    final formatted = <JsonMap>[
      if (fields['phone_no'] != null)
        {'field': 'phone_no', 'label': 'Phone number', 'from': '0123456789', 'to': '${fields['phone_no']}'},
      if (fields['working_days'] != null)
        {'field': 'working_days', 'label': 'Working days', 'from': 'Mon to Fri', 'to': 'Mon, Tue, Wed, Thu, Fri, Sat'},
    ];
    return {
      'message': 'Changes submitted for admin approval.',
      'pending_change_request': {
        'id': 1,
        'status': 'pending',
        'changes': fields,
        'formatted_changes': formatted,
      },
    };
  }

  @override
  Future<JsonMap> updateProfileMedia({
    MobileUpload? avatar,
    MobileUpload? cover,
  }) async => {
    'profile_photo_url': avatar != null
        ? 'https://example.test/avatar.jpg'
        : student['profile_photo_url'],
    'cover_photo_url': cover != null
        ? 'https://example.test/cover.jpg'
        : student['cover_photo_url'],
    'student': student,
  };

  @override
  Future<JsonMap> dashboard() async {
    if (dashboardError != null) {
      throw Exception(dashboardError);
    }

    return {
      'student': student,
      'attendance': attendanceOverride ?? {'status': 'not_clocked_in'},
      'stats': {
        'completed_entries': 0,
        'pending_entries': 0,
        'unread_messages': unreadMessagesOverride,
      },
      'deadlines': deadlinesOverride,
      'recent_entries': recentEntriesOverride,
    };
  }

  @override
  Future<JsonMap> logbooks({int page = 1}) async => {
    'data': List<JsonMap>.from(createdEntries),
    'current_page': page,
    'last_page': 1,
  };

  @override
  Future<JsonMap> logbookPlanner() async => {...plannerResponse};

  @override
  Future<JsonMap> saveWorkingDays(List<int> workingDays) async {
    savedWorkingDays = List<int>.from(workingDays);
    return {'message': 'Working days saved.'};
  }

  @override
  Future<JsonMap> attendance({String week = 'recent'}) async {
    attendanceCalls++;
    attendanceWeeks.add(week);
    return {...attendanceResponse, 'selected_week': week};
  }

  @override
  Future<JsonMap> calendar(DateTime month) async {
    if (!calendarWithNote) {
      return {
        'month': month.toIso8601String(),
        'summary': {'completed': 0, 'pending': 0, 'overdue': 0},
        'weeks': <JsonMap>[],
      };
    }

    final today = DateTime.now();
    final dateKey =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    return {
      'month': month.toIso8601String(),
      'summary': {'days_present': 0, 'entries': 0, 'open_tasks': 0},
      'weeks': [
        [
          {
            'date': dateKey,
            'logs': [
              {'title': 'Calendar entry'},
            ],
            'tasks': List<JsonMap>.from(_calendarTasks),
            'attendance': {'status': 'Present', 'in': '09:00'},
            'note': 'Calendar note from the API',
            'images': <JsonMap>[],
            'pin': _calendarPins[dateKey],
            'timeline': List<JsonMap>.from(_calendarTimeline),
          },
        ],
      ],
    };
  }

  @override
  Future<JsonMap> saveCalendarPin({
    required String date,
    required String type,
    int? imageId,
  }) async {
    _calendarPins[date] = {'type': type, 'image_id': imageId};
    return {'pin': _calendarPins[date]!};
  }

  @override
  Future<JsonMap> deleteCalendarPin({required String date}) async {
    _calendarPins.remove(date);
    return {'deleted': true};
  }

  @override
  Future<JsonMap> createTask({required String title, String? dueDate}) async {
    createdCalendarTasks.add(title);
    final task = {
      'id': 102 + createdCalendarTasks.length,
      'title': title,
      'is_completed': false,
      'due_date': dueDate,
    };
    _calendarTasks.add(task);
    return {'task': task};
  }

  @override
  Future<JsonMap> updateTask({
    required int id,
    required String title,
    String? dueDate,
  }) async {
    updatedCalendarTasks.add(title);
    for (final task in _calendarTasks) {
      if (task['id'] == id) {
        task['title'] = title;
        task['due_date'] = dueDate;
      }
    }
    for (final item in _calendarTimeline) {
      if (item['todo_id'] == id) item['title'] = title;
    }
    return {'message': 'Task updated.'};
  }

  @override
  Future<JsonMap> createCalendarScheduleItem({
    required String date,
    required String kind,
    required String title,
    required String startTime,
    required String endTime,
    String body = '',
    int? imageId,
  }) async {
    int? todoId;
    if (kind == 'task') {
      todoId = _nextCalendarTodoId++;
      _calendarTasks.add({
        'id': todoId,
        'title': title,
        'done': false,
        'assigned': false,
        'due_date': date,
      });
    }
    final item = {
      'id': _nextCalendarScheduleId++,
      'kind': kind,
      'title': title,
      'body': body,
      'start': startTime,
      'end': endTime,
      'todo_id': todoId,
      'done': false,
      'assigned': false,
      'image': imageId == null
          ? null
          : {'id': imageId, 'name': 'calendar.png', 'url': '/calendar.png'},
    };
    _calendarTimeline.add(item);
    return {'item': item};
  }

  @override
  Future<JsonMap> updateCalendarScheduleItem({
    required int id,
    required String date,
    required String kind,
    required String title,
    required String startTime,
    required String endTime,
    String body = '',
    int? imageId,
  }) async {
    final item = _calendarTimeline.firstWhere((item) => item['id'] == id);
    item
      ..['kind'] = kind
      ..['title'] = title
      ..['body'] = body
      ..['start'] = startTime
      ..['end'] = endTime;
    return {'item': item};
  }

  @override
  Future<JsonMap> deleteCalendarScheduleItem(int id) async {
    _calendarTimeline.removeWhere((item) => item['id'] == id);
    return {'deleted': true};
  }

  @override
  Future<JsonMap> toggleTask(int id) async {
    taskToggleCalls++;
    for (final task in _calendarTasks) {
      if (task['id'] == id) {
        task['is_completed'] = !(task['is_completed'] == true);
      }
    }
    for (final task in deadlinesOverride) {
      if (task['id'] == id) {
        task['done'] = !(task['done'] == true);
      }
    }
    return {'ok': true};
  }

  @override
  Future<JsonMap> conversation(String role, {int? before}) async {
    conversationCalls++;
    if (before != null) {
      recordedBeforeCursors.add(before);
      final older = olderConversationMessages
          .where(
            (item) => ((item['message_id'] as num?)?.toInt() ?? 0) < before,
          )
          .toList();
      return {
        'conversation_id': role == 'lecturer' ? 1 : 2,
        'partner': {
          'name': role == 'lecturer'
              ? 'Faculty Lecturer'
              : 'Company Supervisor',
        },
        'messages': older,
        'has_more': false,
      };
    }
    final messages =
        role == 'supervisor' && supervisorConversationMessages.isNotEmpty
        ? supervisorConversationMessages
        : conversationMessages;
    return {
      'conversation_id': role == 'lecturer' ? 1 : 2,
      'partner': {
        'name': role == 'lecturer' ? 'Faculty Lecturer' : 'Company Supervisor',
      },
      'messages': List<JsonMap>.from(messages),
      'has_more': conversationHasMoreOverride,
    };
  }

  @override
  Future<JsonMap> sendMessage({
    required int conversationId,
    required String message,
    required String clientMessageId,
    MobileUpload? attachment,
  }) async {
    final uuidRegex = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    if (!uuidRegex.hasMatch(clientMessageId)) {
      throw const MobileApiException(
        'The client message id field must be a valid UUID.',
        statusCode: 422,
      );
    }
    sentClientMessageIds.add(clientMessageId);
    sentMessages.add((message: message, attachmentName: attachment?.name));
    final created = {
      'message': message,
      if (attachment != null)
        'type': ChatMediaPicker.isImageFilename(attachment.name)
            ? 'image'
            : 'file',
      if (attachment != null)
        'attachment': {
          'url': 'https://example.test/chat/${attachment.name}',
          'name': attachment.name,
          'mime': 'application/octet-stream',
        },
      'sender_type': r'App\Models\Student',
      'sender_id': 7,
      'created_at': DateTime.now().toIso8601String(),
    };
    conversationMessages.add(created);
    return {'message': created};
  }

  @override
  Future<JsonMap> markMessagesRead(int conversationId) async {
    markedReadConversations.add(conversationId);
    return {};
  }

  @override
  Future<JsonMap> notifications() async => {
    'items': notificationsOverride,
    'unread_count': notificationsOverride
        .where((n) => n['unread'] == true)
        .length,
  };

  @override
  Future<JsonMap> markAllNotificationsRead() async {
    for (final n in notificationsOverride) {
      n['unread'] = false;
    }
    return {'message': 'ok'};
  }

  @override
  Future<JsonMap> markNotificationRead(int id) async {
    for (final n in notificationsOverride) {
      if (n['id'] == id) n['unread'] = false;
    }
    return {'message': 'ok'};
  }

  @override
  Future<JsonMap> dismissNotification(int id) async {
    notificationsOverride.removeWhere((n) => n['id'] == id);
    return {'message': 'ok'};
  }

  @override
  Future<({Uint8List bytes, String filename})> downloadLogbookPdf() async {
    exportPdfCalls++;
    return (
      bytes: Uint8List.fromList('%PDF-1.4\n%fake\n'.codeUnits),
      filename: 'logbook-export.pdf',
    );
  }

  @override
  Future<JsonMap> universityInfo() async => {
    'student': {
      'university_id': 1,
      'organization_address': 'UiTM Arau',
      'department': 'IT DEPARTMENT',
    },
    'universities': [
      {
        'university_id': 1,
        'name': 'Universiti Teknologi MARA (UiTM)',
        'logo_url': null,
        'is_verified': true,
      },
    ],
  };

  @override
  Future<JsonMap> saveUniversity({
    required String mode,
    int? universityId,
    String? name,
    MobileUpload? logo,
    String? organizationAddress,
    String? department,
    bool export = true,
  }) async {
    savedUniversity = {
      'mode': mode,
      'university_id': universityId,
      'name': name,
      'organization_address': organizationAddress,
      'department': department,
      'export': export,
    };
    return {
      'message': 'University information saved.',
      'student': savedUniversity,
      'universities': const [],
    };
  }

  @override
  Future<JsonMap> aiHelp({
    required String description,
    required String activityDate,
    int? weekNo,
    String? role,
    String? background,
    bool useFile = false,
    MobileUpload? file,
    List<MobileUpload> attachments = const [],
  }) async {
    aiHelpCalls++;
    lastAiRole = role;
    lastAiBackground = background;
    return {'text': '1. Drafted AI task summary.'};
  }

  @override
  Future<JsonMap> createLogbook({
    required String date,
    required int weekNo,
    required String description,
    required List<MobileUpload> attachments,
  }) async {
    final entry = {
      'id': createdEntries.length + 1,
      'date': date,
      'description': description,
      'supervisor_status': 'pending',
      'week': weekNo,
      'attachments': <JsonMap>[],
    };
    createdEntries.add(entry);
    return {'data': entry};
  }

  @override
  Future<JsonMap> updateLogbook({
    required int id,
    required String date,
    required int weekNo,
    required String description,
    required List<MobileUpload> attachments,
  }) async {
    final updated = {
      'id': id,
      'date': date,
      'description': description,
      'supervisor_status': 'pending',
      'week': weekNo,
      'attachments': <JsonMap>[],
    };
    final idx = createdEntries.indexWhere((item) => item['id'] == id);
    if (idx >= 0) createdEntries[idx] = updated;
    return {'data': updated};
  }
}

class _DelayedDashboardApi extends _FakeMobileApi {
  final dashboardCompleter = Completer<JsonMap>();

  @override
  Future<JsonMap> dashboard() => dashboardCompleter.future;
}

class _OptimisticFakeMobileApi extends _FakeMobileApi {
  Completer<JsonMap>? pendingToggle;
  Completer<JsonMap>? pendingClockIn;
  Completer<JsonMap>? pendingSaveWorkingDays;

  @override
  Future<JsonMap> saveWorkingDays(List<int> workingDays) async {
    final completer = pendingSaveWorkingDays;
    if (completer != null) {
      pendingSaveWorkingDays = null;
      await completer.future;
    }
    return super.saveWorkingDays(workingDays);
  }

  @override
  Future<JsonMap> toggleTask(int id) async {
    final completer = pendingToggle;
    if (completer != null) {
      pendingToggle = null;
      await completer.future;
    }
    return super.toggleTask(id);
  }

  @override
  Future<JsonMap> clockIn(
    String workMode, {
    String? locationStatus,
    double? latitude,
    double? longitude,
    double? accuracy,
  }) async {
    final completer = pendingClockIn;
    if (completer != null) {
      pendingClockIn = null;
      return completer.future;
    }
    return {'ok': true};
  }
}

class _MemoryCredentialStore implements MobileCredentialStore {
  final Map<String, String> _values = {};

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }
}

class _TestChatMediaPicker extends ChatMediaPicker {
  const _TestChatMediaPicker({
    this.multiPhotos = const [],
    this.cameraPhoto,
    this.documents = const [],
  });

  final List<StagedChatMedia> multiPhotos;
  final StagedChatMedia? cameraPhoto;
  final List<StagedChatMedia> documents;

  @override
  Future<List<StagedChatMedia>> pickMultiPhotos() async => multiPhotos
      .map(
        (m) =>
            StagedChatMedia(name: m.name, bytes: m.bytes, isImage: m.isImage),
      )
      .toList();

  @override
  Future<StagedChatMedia?> capturePhoto() async => cameraPhoto == null
      ? null
      : StagedChatMedia(
          name: cameraPhoto!.name,
          bytes: cameraPhoto!.bytes,
          isImage: cameraPhoto!.isImage,
        );

  @override
  Future<List<StagedChatMedia>> pickDocuments() async => documents
      .map(
        (m) =>
            StagedChatMedia(name: m.name, bytes: m.bytes, isImage: m.isImage),
      )
      .toList();
}
