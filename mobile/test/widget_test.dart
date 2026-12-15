import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:elogbook_mobile/data/mobile_api.dart';
import 'package:elogbook_mobile/main.dart';
import 'package:elogbook_mobile/app_scroll_behavior.dart';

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
      expect(requests.last.body, contains('filename="evidence.pdf"'));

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
    await tester.pumpWidget(ELogbookApp(api: _FakeMobileApi()));
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.scrollBehavior, isA<AppScrollBehavior>());
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign-in connects to the student dashboard', (tester) async {
    final api = _FakeMobileApi();
    await tester.pumpWidget(ELogbookApp(api: api));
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
    await tester.pumpWidget(ELogbookApp(api: _FakeMobileApi()));

    expect(find.byKey(const Key('splash-screen')), findsOneWidget);
    expect(find.byKey(const Key('mobile-sign-in-screen')), findsNothing);

    await tester.pumpAndSettle();

    expect(find.byKey(const Key('splash-screen')), findsNothing);
    expect(find.byKey(const Key('mobile-sign-in-screen')), findsOneWidget);
    expect(find.byKey(const Key('server-url')), findsNothing);
    expect(find.byKey(const Key('email-field')), findsOneWidget);
    expect(find.byKey(const Key('password-field')), findsOneWidget);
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
      await tester.ensureVisible(find.text('Clock in now'));
      await tester.tap(find.text('Clock in now'));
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

      // Guided entry fills structured template.
      await tester.tap(find.byKey(const Key('entry-guided-btn')));
      await tester.pumpAndSettle();
      final descField = tester.widget<TextField>(
        find.byKey(const Key('description-field')),
      );
      expect(descField.controller?.text, contains('1. I [action] [task].'));

      // Merge Calendar pulls today's Calendar note & task into numbered lines.
      await tester.enterText(find.byKey(const Key('description-field')), '');
      await tester.tap(find.byKey(const Key('entry-merge-calendar-btn')));
      await tester.pumpAndSettle();
      expect(
        descField.controller?.text,
        contains('Calendar note from the API'),
      );
      expect(descField.controller?.text, contains('Calendar task'));
      expect(find.byKey(const Key('entry-check-feedback')), findsOneWidget);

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
      tester.view.viewInsets = const FakeViewPadding(bottom: 336);
      await tester.pumpAndSettle();

      final scrollFinder = find.descendant(
        of: find.byKey(const Key('messages-thread-0')),
        matching: find.byType(Scrollable),
      );
      final scrollableState = tester.state<ScrollableState>(scrollFinder);
      expect(
        scrollableState.position.maxScrollExtent -
            scrollableState.position.pixels,
        lessThanOrEqualTo(4),
      );
      expect(find.text('Message number 18'), findsOneWidget);

      await tester.tap(find.byKey(const Key('messages-dismiss-area')));
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      final textField = tester.widget<TextField>(
        find.byKey(const Key('message-input')),
      );
      expect(textField.focusNode?.hasFocus, isFalse);

      final beforeSlowScroll = scrollableState.position.maxScrollExtent;
      await tester.timedDrag(
        find.byKey(const Key('messages-thread-0')),
        const Offset(0, 55),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();
      expect(scrollableState.position.pixels, lessThan(beforeSlowScroll - 25));
      expect(tester.takeException(), isNull);
    },
  );
}

Widget _appWithShell(_FakeMobileApi api) => MaterialApp(
  home: StudentShell(api: api, student: api.student, onSignOut: () async {}),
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
  final List<String> sentClientMessageIds = [];
  int conversationCalls = 0;
  int taskToggleCalls = 0;
  int aiHelpCalls = 0;
  String? lastAiRole;
  String? lastAiBackground;
  int signInCalls = 0;
  String? dashboardError;
  bool calendarWithNote = false;
  JsonMap? attendanceOverride;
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
  final List<String> attendanceWeeks = [];

  @override
  Future<JsonMap?> restoreSession() async => null;

  @override
  Future<JsonMap> signIn({
    required String email,
    required String password,
    String? serverUrl,
  }) async {
    signInCalls++;
    return student;
  }

  @override
  Future<JsonMap> dashboard() async {
    if (dashboardError != null) {
      throw Exception(dashboardError);
    }

    return {
      'student': student,
      'attendance': attendanceOverride ?? {'status': 'not_clocked_in'},
      'stats': {'completed_entries': 0, 'pending_entries': 0},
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
  Future<JsonMap> conversation(String role) async {
    conversationCalls++;
    return {
      'conversation_id': role == 'lecturer' ? 1 : 2,
      'partner': {
        'name': role == 'lecturer' ? 'Faculty Lecturer' : 'Company Supervisor',
      },
      'messages': List<JsonMap>.from(conversationMessages),
    };
  }

  @override
  Future<JsonMap> sendMessage({
    required int conversationId,
    required String message,
    required String clientMessageId,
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
    final created = {
      'message': message,
      'sender_type': r'App\Models\Student',
      'sender_id': 7,
      'created_at': DateTime.now().toIso8601String(),
    };
    conversationMessages.add(created);
    return {'message': created};
  }

  @override
  Future<JsonMap> markMessagesRead(int conversationId) async => {};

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
  Future<JsonMap> clockIn(String workMode) async {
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
