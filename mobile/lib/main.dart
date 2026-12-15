import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

import 'auth.dart';
import 'app_scroll_behavior.dart';
import 'data/mobile_api.dart';
import 'dashboard_skeleton_loader.dart';
import 'models/logbook_entry.dart';
import 'models/logbook_plan.dart';
import 'screens.dart';
import 'splash_screen.dart';
import 'widgets/daily_brief_overlay.dart';

void main() {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);
  runApp(ELogbookApp());
}

class ELogbookApp extends StatelessWidget {
  ELogbookApp({super.key, MobileApi? api}) : api = api ?? MobileApi();

  final MobileApi api;

  @override
  Widget build(BuildContext context) {
    const primary = Color(0xFF0058BC);
    const ink = Color(0xFF1C1C1E);
    const background = Color(0xFFF2F2F7);

    return MaterialApp(
      title: 'Smart eLogBook',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const AppScrollBehavior(),
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'InstrumentSans',
        colorScheme: ColorScheme.fromSeed(
          seedColor: primary,
          primary: primary,
          secondary: const Color(0xFF006E28),
          tertiary: const Color(0xFF4C4ACA),
          error: const Color(0xFFBA1A1A),
          surface: background,
        ),
        scaffoldBackgroundColor: background,
        textTheme: const TextTheme(
          headlineSmall: TextStyle(
            fontFamily: 'Jost',
            color: ink,
            fontSize: 20,
            fontWeight: FontWeight.w600,
            height: 1.3,
            letterSpacing: -0.1,
          ),
          titleLarge: TextStyle(
            fontFamily: 'InstrumentSans',
            color: ink,
            fontSize: 17,
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
          titleMedium: TextStyle(
            fontFamily: 'InstrumentSans',
            color: ink,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
          bodyMedium: TextStyle(
            fontFamily: 'InstrumentSans',
            color: Color(0xFF636366),
            fontSize: 14,
            height: 1.5,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF7F7FA),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 13,
          ),
          hintStyle: const TextStyle(color: Color(0xFF636366), fontSize: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFC6C6C8)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFC6C6C8)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: primary, width: 1.5),
          ),
        ),
      ),
      home: SplashScreen(nextScreenBuilder: _initialAuthScreen),
    );
  }

  Future<Widget> _initialAuthScreen() async {
    late final MobileSessionRestore initialSession;
    try {
      initialSession = MobileSessionRestore(
        student: await api.restoreSession(),
      );
    } catch (error) {
      initialSession = MobileSessionRestore(error: error);
    }

    return MobileAuthGate(
      api: api,
      initialSession: initialSession,
      authenticatedBuilder: (student, onSignOut) =>
          StudentShell(api: api, student: student, onSignOut: onSignOut),
    );
  }
}

class StudentShell extends StatefulWidget {
  const StudentShell({
    required this.api,
    required this.student,
    required this.onSignOut,
    super.key,
  });

  final MobileApi api;
  final JsonMap student;
  final Future<void> Function() onSignOut;

  @override
  State<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends State<StudentShell>
    with WidgetsBindingObserver {
  int _selectedTab = 2;
  int _tabTapEpoch = 0;
  final List<bool> _tabVisited = [false, false, true, false, false];
  List<LogbookEntry> _entries = [];
  LogbookPlan _logbookPlan = const LogbookPlan(
    startDate: null,
    totalWeeks: 0,
    workingDays: [],
    weeks: [],
  );
  JsonMap _dashboard = {};
  JsonMap _attendance = {};
  String _attendanceWeek = 'recent';
  int _attendanceRangeRevision = 0;
  bool _loading = true;
  bool _refreshingAttendance = false;
  Object? _loadError;
  final ValueNotifier<int> _calendarSyncVersion = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshAttendance());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _calendarSyncVersion.dispose();
    super.dispose();
  }

  Future<void> _refresh({bool showLoading = true}) async {
    if (showLoading) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }

    try {
      final results = await Future.wait<Object>([
        widget.api.dashboard(),
        widget.api.allLogbooks(),
        widget.api.attendance(week: _attendanceWeek),
        widget.api.logbookPlanner(),
      ]);
      if (!mounted) return;

      setState(() {
        _dashboard = results[0] as JsonMap;
        _entries = (results[1] as List<JsonMap>)
            .map(LogbookEntry.fromJson)
            .toList();
        _attendance = results[2] as JsonMap;
        _attendanceWeek =
            _attendance['selected_week'] as String? ?? _attendanceWeek;
        _logbookPlan = LogbookPlan.fromJson(results[3] as JsonMap);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      if (!showLoading) rethrow;
      setState(() {
        _loadError = error;
        _loading = false;
      });
    }
  }

  Future<void> _createEntry({
    bool aiFocus = false,
    DateTime? initialDate,
    int? initialWeek,
  }) async {
    final result = await showModalBottomSheet<Object?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => NewEntrySheet(
        api: widget.api,
        plan: _logbookPlan,
        initialDate: initialDate,
        initialWeek: initialWeek,
        initialAiFocus: aiFocus,
        initialRole: (widget.student['internship_role'] as String?) ?? '',
      ),
    );
    if (!mounted || (result != true && result is! LogbookEntry)) return;

    if (result is LogbookEntry) {
      setState(() {
        final dateKey =
            '${result.date.year}-${result.date.month.toString().padLeft(2, '0')}-${result.date.day.toString().padLeft(2, '0')}';
        final next = List<LogbookEntry>.from(_entries);
        final idx = next.indexWhere(
          (e) =>
              (result.id != null && e.id == result.id) ||
              '${e.date.year}-${e.date.month.toString().padLeft(2, '0')}-${e.date.day.toString().padLeft(2, '0')}' ==
                  dateKey,
        );
        if (idx >= 0) {
          next[idx] = result;
        } else {
          next.insert(0, result);
        }
        _entries = next;
      });
    }

    try {
      await _refresh(showLoading: false);
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Logbook entry saved.'),
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(16, 0, 16, 86),
        ),
      );
  }

  Future<void> _signOut() async {
    try {
      await widget.onSignOut();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Sign-out failed: $error')));
    }
  }

  Future<void> _openProfile() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          ProfileScreen(student: widget.student, onLogout: _signOut),
    );
  }

  Future<void> _openNotifications() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _NotificationsSheet(),
  );

  Future<void> _showDayOff({DateTime? initialDate, String? initialType}) async {
    final result = await showGeneralDialog<JsonMap>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Mark a day off',
      barrierColor: const Color(0xFF1C1C1E).withValues(alpha: 0.4),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (context, animation, secondaryAnimation) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
        child: Center(
          child: SafeArea(
            child: DayOffSheet(
              api: widget.api,
              initialDate: initialDate,
              initialType: initialType,
            ),
          ),
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.06),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
    if (!mounted || result == null) return;

    try {
      await _refresh(showLoading: false);
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(result['message'] as String? ?? 'Day off saved.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _selectTab(int index) {
    if (index == _selectedTab) return;
    HapticFeedback.selectionClick();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _selectedTab = index;
      _tabTapEpoch++;
      _tabVisited[index] = true;
    });
    if (index == 3) unawaited(_refreshAttendance());
  }

  Future<void> _refreshAttendance() async {
    if (_loading || _refreshingAttendance) return;
    _refreshingAttendance = true;
    final rangeRevision = _attendanceRangeRevision;

    try {
      final results = await Future.wait<JsonMap>([
        widget.api.dashboard(),
        widget.api.attendance(week: _attendanceWeek),
      ]);
      if (!mounted) return;

      setState(() {
        _dashboard = results[0];
        if (rangeRevision == _attendanceRangeRevision) {
          _attendance = results[1];
        }
      });
    } catch (_) {
      if (mounted) {
        _showRetrySnackBar(
          'Attendance could not be refreshed. Pull down to try again.',
          () => unawaited(_refreshAttendance()),
        );
      }
    } finally {
      _refreshingAttendance = false;
    }
  }

  Future<void> _changeAttendanceWeek(String week) async {
    final previousWeek = _attendanceWeek;
    final rangeRevision = ++_attendanceRangeRevision;
    setState(() => _attendanceWeek = week);

    try {
      final attendance = await widget.api.attendance(week: week);
      if (!mounted || rangeRevision != _attendanceRangeRevision) return;

      setState(() {
        _attendance = attendance;
        _attendanceWeek = attendance['selected_week'] as String? ?? week;
      });
    } catch (_) {
      if (!mounted || rangeRevision != _attendanceRangeRevision) return;
      setState(() => _attendanceWeek = previousWeek);
      _showRetrySnackBar(
        'Could not load this attendance period.',
        () => unawaited(_changeAttendanceWeek(week)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeOut,
        child: switch (_selectedTab) {
          0 => const LogbookSkeletonLoader(key: ValueKey('logbook-skeleton')),
          1 => const CalendarSkeletonLoader(key: ValueKey('calendar-skeleton')),
          2 => const DashboardSkeletonLoader(
            key: ValueKey('dashboard-skeleton'),
          ),
          3 => const AttendanceSkeletonLoader(
            key: ValueKey('attendance-skeleton'),
          ),
          _ => const MessagesSkeletonLoader(key: ValueKey('messages-skeleton')),
        },
      );
    }
    return _buildLoadedDashboard();
  }

  Widget _buildLoadedDashboard() {
    if (_loadError != null) {
      return Scaffold(
        key: const ValueKey('dashboard-load-error'),
        backgroundColor: const Color(0xFFF2F2F7),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: const Color(0xFFE5E5EA)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x142C2C2E),
                        blurRadius: 24,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFFDAD6),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.cloud_off_rounded,
                          color: Color(0xFFBA1A1A),
                          size: 30,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'We couldn’t load your account',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Check your connection and try again.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Try again'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0058BC),
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final stats = Map<String, dynamic>.from(_dashboard['stats'] as Map);
    final deadlines = (_dashboard['deadlines'] as List<dynamic>)
        .map((task) => Map<String, dynamic>.from(task as Map))
        .toList();
    final missingDays = _logbookPlan.weeks
        .expand((week) => week.days)
        .where((day) => day.state == 'missing')
        .toList();
    final today = DateTime.now();
    final todayPlanDay = _logbookPlan.weeks
        .expand((week) => week.days)
        .where(
          (day) =>
              day.date.year == today.year &&
              day.date.month == today.month &&
              day.date.day == today.day,
        )
        .firstOrNull;
    final todayEntryDone = todayPlanDay == null
        ? null
        : todayPlanDay.state == 'done';
    final oldestMissingDay = missingDays.isEmpty
        ? null
        : (missingDays.toList()
                ..sort((first, second) => first.date.compareTo(second.date)))
              .first;
    final oldestMissingWeek = oldestMissingDay == null
        ? null
        : _logbookPlan.weeks
              .where(
                (week) => week.days.any(
                  (day) =>
                      day.date.year == oldestMissingDay.date.year &&
                      day.date.month == oldestMissingDay.date.month &&
                      day.date.day == oldestMissingDay.date.day,
                ),
              )
              .firstOrNull
              ?.number;
    final isClockedIn =
        (_dashboard['attendance'] as JsonMap?)?['check_in'] != null &&
        (_dashboard['attendance'] as JsonMap?)?['check_out'] == null;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final bottomSafeInset = MediaQuery.paddingOf(context).bottom;
    final dockBottom = math.max(
      12.0,
      bottomSafeInset > 0 ? bottomSafeInset - 10.0 : 14.0,
    );
    final firstName = _firstName(widget.student['name'] as String? ?? '');
    final unreadCount = (stats['unread_messages'] as num? ?? 0).toInt();
    final studentName = widget.student['name'] as String? ?? 'Student';
    final profileInitial = studentName.trim().isEmpty
        ? 'S'
        : studentName.trim()[0].toUpperCase();
    final pages = <Widget>[
      LogbookScreen(
        entries: _entries,
        api: widget.api,
        plan: _logbookPlan,
        onCreate: _createEntry,
        onRefresh: () => _refresh(showLoading: false),
        onNotificationsTap: _openNotifications,
        onProfileTap: _openProfile,
        profileInitial: profileInitial,
        unreadCount: unreadCount,
        studentRole: (widget.student['internship_role'] as String?) ?? '',
        keyboardOpen: keyboardOpen,
      ),
      CalendarScreen(
        api: widget.api,
        onNotificationsTap: _openNotifications,
        onProfileTap: _openProfile,
        profileInitial: profileInitial,
        unreadCount: unreadCount,
        syncVersion: _calendarSyncVersion,
        onTasksChanged: () {
          _refresh(showLoading: false).catchError((_) {});
        },
      ),
      DashboardScreen(
        onCreate: () => _createEntry(),
        onCreateAi: () => _createEntry(aiFocus: true),
        onViewEntries: () => _selectTab(0),
        onViewCalendar: () => _selectTab(1),
        onOpenChat: () => _selectTab(4),
        studentName: (widget.student['name'] as String?) ?? '',
        stats: stats,
        attendance: _dashboard['attendance'] as JsonMap?,
        deadlines: deadlines,
        recentEntries: (_dashboard['recent_entries'] as List<dynamic>)
            .map((entry) => Map<String, dynamic>.from(entry as Map))
            .toList(),
        clockedIn: isClockedIn,
        onClockChange: _clockChange,
        onTaskToggle: _taskToggle,
        onViewAttendance: () => _selectTab(3),
        onLeave: _showDayOff,
        plan: _logbookPlan,
      ),
      AttendanceScreen(
        data: _attendance,
        clockedIn: isClockedIn,
        onClockChange: _clockChange,
        onWeekChange: _changeAttendanceWeek,
        onOpenLeave: _showDayOff,
        onRefresh: _refreshAttendance,
      ),
      MessagesScreen(
        api: widget.api,
        studentId: widget.student['id'] as int,
        onNotificationsTap: _openNotifications,
        onProfileTap: _openProfile,
        profileInitial: profileInitial,
        unreadCount: unreadCount,
        headerCollapsed: keyboardOpen,
      ),
    ];
    final headerTitle = switch (_selectedTab) {
      0 => 'Daily Logbook',
      1 => 'Calendar',
      2 => 'Hi, $firstName',
      3 => 'Attendance',
      _ => 'Messages',
    };
    final headerEyebrow = switch (_selectedTab) {
      0 =>
        'Week ${_entries.isEmpty ? 1 : _entries.map((entry) => entry.week).reduce((a, b) => a > b ? a : b)} · ${_entries.length} Entries',
      1 => 'Monthly overview',
      2 => '${_shortHeaderDate(DateTime.now())} · UiTM Portal',
      3 => 'Malaysia Time',
      _ => 'Assigned Supervisors',
    };

    final isFullBleedTab =
        _selectedTab == 0 || _selectedTab == 1 || _selectedTab == 4;
    final dockFadeBase = _selectedTab == 1
        ? Colors.white
        : const Color(0xFFF2F2F7);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _selectedTab == 1
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        key: const ValueKey('student-dashboard'),
        backgroundColor: _selectedTab == 1
            ? Colors.white
            : const Color(0xFFF2F2F7),
        body: SafeArea(
          top: !isFullBleedTab,
          bottom: false,
          child: Stack(
            children: [
              Column(
                children: [
                  if (!isFullBleedTab)
                    _PrototypeHeader(
                      eyebrow: headerEyebrow,
                      title: headerTitle,
                      studentName: studentName,
                      onNotifications: _openNotifications,
                      onProfile: _openProfile,
                      useLargeHeader: true,
                      unreadCount: unreadCount,
                    ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: (_selectedTab == 0 ||
                                _selectedTab == 1 ||
                                keyboardOpen)
                            ? 0
                            : dockBottom + 68,
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: List.generate(pages.length, (index) {
                          final active = index == _selectedTab;
                          return Offstage(
                            offstage: !active,
                            child: IgnorePointer(
                              ignoring: !active,
                              child: TickerMode(
                                enabled: active,
                                child: AnimatedOpacity(
                                  opacity: active ? 1 : 0,
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOutCubic,
                                  child: AnimatedSlide(
                                    offset: active
                                        ? Offset.zero
                                        : const Offset(0, 0.015),
                                    duration: const Duration(milliseconds: 220),
                                    curve: Curves.easeOutCubic,
                                    child: _tabVisited[index]
                                        ? pages[index]
                                        : const SizedBox.shrink(),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ],
              ),
              if (!keyboardOpen)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: dockBottom + 46,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            dockFadeBase.withValues(alpha: 0.0),
                            dockFadeBase.withValues(alpha: 0.88),
                            dockFadeBase,
                          ],
                          stops: const [0.0, 0.55, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),
              if (!keyboardOpen)
                DailyBriefOverlay(
                  tasks: deadlines,
                  missingDays: missingDays,
                  todayEntryDone: todayEntryDone,
                  onToggleTask: _taskToggle,
                  onMarkAllComplete: _markAllTasksComplete,
                  onOpenLogbook: () => _selectTab(0),
                  onAddLateEntry: () {
                    _selectTab(0);
                    _createEntry(
                      initialDate: oldestMissingDay?.date,
                      initialWeek: oldestMissingWeek,
                    );
                  },
                  bottomOffset: _selectedTab == 4
                      ? dockBottom + 134
                      : _selectedTab == 0
                      ? dockBottom + 120
                      : dockBottom + 78,
                ),
              if (!keyboardOpen)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: dockBottom,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 396),
                      child: _FloatingDock(
                        selectedIndex: _selectedTab,
                        tapEpoch: _tabTapEpoch,
                        unreadCount: unreadCount,
                        onSelect: _selectTab,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showRetrySnackBar(String message, VoidCallback onRetry) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(label: 'Retry', onPressed: onRetry),
        ),
      );
  }

  JsonMap _cloneDashboardSnapshot() {
    final next = Map<String, dynamic>.from(_dashboard);
    if (_dashboard['attendance'] is Map) {
      next['attendance'] = Map<String, dynamic>.from(
        _dashboard['attendance'] as Map,
      );
    }
    if (_dashboard['stats'] is Map) {
      next['stats'] = Map<String, dynamic>.from(_dashboard['stats'] as Map);
    }
    if (_dashboard['deadlines'] is List) {
      next['deadlines'] = List<dynamic>.from(_dashboard['deadlines'] as List);
    }
    return next;
  }

  Future<void> _clockChange(
    bool clockIn, {
    String workMode = 'Workplace',
  }) async {
    final prevDashboard = _dashboard;
    final prevAttendance = _attendance;
    final nextDashboard = _cloneDashboardSnapshot();
    final currentAtt = nextDashboard['attendance'] as JsonMap?;
    final nowIso = DateTime.now().toIso8601String();
    if (clockIn) {
      nextDashboard['attendance'] = {
        ...?currentAtt,
        'status': 'present',
        'work_mode': workMode,
        'check_in': nowIso,
        'check_out': null,
      };
    } else if (currentAtt != null) {
      nextDashboard['attendance'] = {
        ...currentAtt,
        'check_out': nowIso,
      };
    }
    setState(() => _dashboard = nextDashboard);

    try {
      if (clockIn) {
        await widget.api.clockIn(workMode);
      } else {
        await widget.api.clockOut();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _dashboard = prevDashboard;
        _attendance = prevAttendance;
      });
      _showRetrySnackBar(
        'Attendance could not be updated: $error',
        () => _clockChange(clockIn, workMode: workMode),
      );
      return;
    }

    try {
      await _refresh(showLoading: false);
    } catch (_) {}
  }

  Future<void> _taskToggle(int id) async {
    final prevDashboard = _dashboard;
    final nextDashboard = _cloneDashboardSnapshot();
    final deadlines = (nextDashboard['deadlines'] as List<dynamic>? ?? const [])
        .where((item) => item is! Map || item['id'] != id)
        .toList();
    nextDashboard['deadlines'] = deadlines;
    final stats = nextDashboard['stats'] as JsonMap?;
    if (stats != null && stats['open_tasks'] is num) {
      final count = (stats['open_tasks'] as num).toInt();
      if (count > 0) stats['open_tasks'] = count - 1;
    }
    setState(() => _dashboard = nextDashboard);

    try {
      await widget.api.toggleTask(id);
    } catch (error) {
      if (!mounted) return;
      setState(() => _dashboard = prevDashboard);
      _showRetrySnackBar(
        'Task could not be updated: $error',
        () => _taskToggle(id),
      );
      return;
    }

    _calendarSyncVersion.value++;
    try {
      await _refresh(showLoading: false);
    } catch (_) {}
  }

  Future<void> _markAllTasksComplete(List<int> taskIds) async {
    final prevDashboard = _dashboard;
    final idSet = taskIds.toSet();
    final nextDashboard = _cloneDashboardSnapshot();
    final deadlines = (nextDashboard['deadlines'] as List<dynamic>? ?? const [])
        .where((item) => item is! Map || !idSet.contains(item['id']))
        .toList();
    nextDashboard['deadlines'] = deadlines;
    final stats = nextDashboard['stats'] as JsonMap?;
    if (stats != null && stats['open_tasks'] is num) {
      final count = (stats['open_tasks'] as num).toInt();
      stats['open_tasks'] = (count - taskIds.length).clamp(0, count);
    }
    setState(() => _dashboard = nextDashboard);

    Object? toggleError;
    try {
      for (final id in taskIds) {
        await widget.api.toggleTask(id);
      }
    } catch (error) {
      toggleError = error;
    }

    if (!mounted) return;
    if (toggleError != null) {
      setState(() => _dashboard = prevDashboard);
      _showRetrySnackBar(
        'Some tasks could not be updated: $toggleError',
        () => _markAllTasksComplete(taskIds),
      );
    }

    _calendarSyncVersion.value++;
    try {
      await _refresh(showLoading: false);
    } catch (_) {}
  }
}

class _FloatingDock extends StatelessWidget {
  const _FloatingDock({
    required this.selectedIndex,
    required this.tapEpoch,
    required this.unreadCount,
    required this.onSelect,
  });

  final int selectedIndex;
  final int tapEpoch;
  final int unreadCount;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    const tabs = [
      NavTabSpec(
        label: 'Logbook',
        icon: Icons.menu_book_outlined,
        activeIcon: Icons.menu_book_rounded,
      ),
      NavTabSpec(
        label: 'Calendar',
        icon: Icons.calendar_month_outlined,
        activeIcon: Icons.calendar_month_rounded,
      ),
      NavTabSpec(
        label: 'Dashboard',
        icon: Icons.home_outlined,
        activeIcon: Icons.home_rounded,
      ),
      NavTabSpec(
        label: 'Attendance',
        icon: Icons.schedule_outlined,
        activeIcon: Icons.schedule_rounded,
      ),
    ];
    final allTabs = [
      ...tabs,
      NavTabSpec(
        label: 'Messages',
        icon: Icons.chat_bubble_outline_rounded,
        activeIcon: Icons.chat_bubble_rounded,
        badgeCount: unreadCount,
      ),
    ];

    return Container(
      height: 68,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0B1C30).withValues(alpha: 0.08),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
          BoxShadow(
            color: const Color(0xFF0B1C30).withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: const Color(0xFFC6C6C8).withValues(alpha: 0.65),
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final itemWidth = constraints.maxWidth / allTabs.length;
                return Stack(
                  children: [
                    AnimatedPositioned(
                      key: const Key('dock-pill'),
                      duration: const Duration(milliseconds: 340),
                      curve: const Cubic(0.34, 1.4, 0.64, 1),
                      left: selectedIndex * itemWidth,
                      top: 0,
                      bottom: 0,
                      width: itemWidth,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFF2F2F7),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    Row(
                      children: List.generate(allTabs.length, (index) {
                        final tab = allTabs[index];
                        return Expanded(
                          child: _AnimatedDockItem(
                            key: ValueKey('dock-item-$index'),
                            spec: tab,
                            isActive: index == selectedIndex,
                            tapEpoch: index == selectedIndex ? tapEpoch : 0,
                            onTap: () => onSelect(index),
                          ),
                        );
                      }),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class NavTabSpec {
  const NavTabSpec({
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final int badgeCount;
}

class _AnimatedDockItem extends StatefulWidget {
  const _AnimatedDockItem({
    required this.spec,
    required this.isActive,
    required this.tapEpoch,
    required this.onTap,
    super.key,
  });

  final NavTabSpec spec;
  final bool isActive;
  final int tapEpoch;
  final VoidCallback onTap;

  @override
  State<_AnimatedDockItem> createState() => _AnimatedDockItemState();
}

class _AnimatedDockItemState extends State<_AnimatedDockItem>
    with TickerProviderStateMixin {
  late final AnimationController _popController;
  late final AnimationController _burstController;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _liftAnimation;
  late final Animation<double> _tiltAnimation;
  late final Animation<double> _burstScale;
  late final Animation<double> _burstOpacity;

  @override
  void initState() {
    super.initState();
    _popController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.85,
          end: 1.22,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 55,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.22,
          end: 1.1,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 45,
      ),
    ]).animate(_popController);
    _liftAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: -3), weight: 55),
      TweenSequenceItem(tween: Tween(begin: -3, end: -2), weight: 45),
    ]).animate(_popController);
    _tiltAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0, end: -5 * math.pi / 180),
        weight: 55,
      ),
      TweenSequenceItem(
        tween: Tween(begin: -5 * math.pi / 180, end: 0),
        weight: 45,
      ),
    ]).animate(_popController);
    _burstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _burstScale = Tween<double>(begin: 0.5, end: 1.55).animate(
      CurvedAnimation(parent: _burstController, curve: Curves.easeOutCubic),
    );
    _burstOpacity = Tween<double>(
      begin: 0.75,
      end: 0,
    ).animate(CurvedAnimation(parent: _burstController, curve: Curves.easeOut));
    if (widget.isActive) _popController.value = 1;
  }

  @override
  void didUpdateWidget(covariant _AnimatedDockItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _popController.forward(from: 0);
      _burstController.forward(from: 0);
    } else if (!widget.isActive && oldWidget.isActive) {
      _popController.reverse();
    } else if (widget.isActive && widget.tapEpoch != oldWidget.tapEpoch) {
      _popController.forward(from: 0);
      _burstController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _popController.dispose();
    _burstController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const primary = Color(0xFF0058BC);
    const muted = Color(0xFF636366);
    const error = Color(0xFFBA1A1A);
    final color = widget.isActive ? primary : muted;
    final key = switch (widget.spec.label) {
      'Logbook' => 'dock-logbook',
      'Calendar' => 'dock-calendar',
      'Dashboard' => 'dock-home',
      'Attendance' => 'dock-attendance',
      _ => 'dock-chat',
    };

    return Semantics(
      button: true,
      selected: widget.isActive,
      label: widget.spec.label,
      child: GestureDetector(
        key: Key(key),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 28,
                    height: 26,
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        AnimatedBuilder(
                          animation: _burstController,
                          builder: (context, _) {
                            if (!_burstController.isAnimating) {
                              return const SizedBox.shrink();
                            }
                            return Opacity(
                              opacity: _burstOpacity.value,
                              child: Transform.scale(
                                scale: _burstScale.value,
                                child: Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: primary.withValues(alpha: 0.4),
                                      width: 2,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        AnimatedBuilder(
                          animation: _popController,
                          child: Icon(
                            widget.isActive
                                ? widget.spec.activeIcon
                                : widget.spec.icon,
                            size: 22,
                            color: color,
                          ),
                          builder: (context, child) => Transform.translate(
                            offset: Offset(
                              0,
                              widget.isActive ? _liftAnimation.value : 0,
                            ),
                            child: Transform.rotate(
                              angle: widget.isActive ? _tiltAnimation.value : 0,
                              child: Transform.scale(
                                scale: widget.isActive
                                    ? _scaleAnimation.value
                                    : 1,
                                child: child,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.spec.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'InstrumentSans',
                      fontSize: 10.5,
                      fontWeight: widget.isActive
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ],
              ),
              if (widget.spec.badgeCount > 0)
                Positioned(
                  top: 0,
                  right: 10,
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 16,
                      minHeight: 16,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: const BoxDecoration(
                      color: error,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      widget.spec.badgeCount > 99
                          ? '99+'
                          : '${widget.spec.badgeCount}',
                      style: const TextStyle(
                        fontFamily: 'InstrumentSans',
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrototypeHeader extends StatelessWidget {
  const _PrototypeHeader({
    required this.eyebrow,
    required this.title,
    required this.studentName,
    required this.onNotifications,
    required this.onProfile,
    this.useLargeHeader = false,
    this.unreadCount = 0,
  });

  final String eyebrow;
  final String title;
  final String studentName;
  final VoidCallback onNotifications;
  final VoidCallback onProfile;
  final bool useLargeHeader;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    final initial = studentName.trim().isEmpty
        ? 'S'
        : studentName.trim()[0].toUpperCase();

    if (useLargeHeader) {
      return Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        color: const Color(0xFFF2F2F7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    eyebrow.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF0058BC),
                      fontFamily: 'InstrumentSans',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                    ),
                  ),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF1C1C1E),
                      fontFamily: 'Jost',
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Stack(
              clipBehavior: Clip.none,
              children: [
                IconButton(
                  onPressed: onNotifications,
                  tooltip: 'Notifications',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF1C1C1E),
                    fixedSize: const Size(40, 40),
                    side: BorderSide(
                      color: const Color(0xFFC6C6C8).withValues(alpha: 0.8),
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.notifications_outlined, size: 20),
                ),
                if (unreadCount > 0)
                  Positioned(
                    top: -2,
                    right: -2,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFBA1A1A),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '$unreadCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: onProfile,
              customBorder: const CircleBorder(),
              child: CircleAvatar(
                radius: 20,
                backgroundColor: const Color(0xFF0058BC),
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      decoration: const BoxDecoration(
        color: Color(0xFFF2F2F7),
        border: Border(bottom: BorderSide(color: Color(0x60C6C6C8))),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFE5F0FF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.menu_book_rounded,
              color: Color(0xFF0058BC),
              size: 21,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  eyebrow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF636366),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    height: 1.25,
                  ),
                ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            onPressed: onNotifications,
            tooltip: 'Notifications',
            style: IconButton.styleFrom(
              foregroundColor: const Color(0xFF1C1C1E),
              fixedSize: const Size(40, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.notifications_none_rounded, size: 22),
          ),
          InkWell(
            onTap: onProfile,
            customBorder: const CircleBorder(),
            child: CircleAvatar(
              radius: 19,
              backgroundColor: const Color(0xFF0058BC),
              child: Text(
                initial,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationsSheet extends StatefulWidget {
  const _NotificationsSheet();

  @override
  State<_NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends State<_NotificationsSheet> {
  String _filter = 'All';

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      heightFactor: 0.82,
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFFF2F2F7),
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 16, 12),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: Colors.white,
                    foregroundColor: Color(0xFF0058BC),
                    child: Icon(Icons.notifications_rounded),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Notifications',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: 'Close notifications',
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 42,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                scrollDirection: Axis.horizontal,
                children: [
                  for (final filter in ['All', 'Unread', 'Messages', 'Entries'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(filter),
                        selected: _filter == filter,
                        onSelected: (_) => setState(() => _filter = filter),
                      ),
                    ),
                ],
              ),
            ),
            const Expanded(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.notifications_none_rounded,
                        color: Color(0xFF636366),
                        size: 38,
                      ),
                      SizedBox(height: 10),
                      Text(
                        'You’re all caught up',
                        style: TextStyle(
                          color: Color(0xFF1C1C1E),
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'There are no notifications to show.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFF636366),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _firstName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return 'Student';
  return trimmed.split(RegExp(r'\s+')).first;
}

String _shortHeaderDate(DateTime date) {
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
  final day = date.day.toString().padLeft(2, '0');
  return '${weekdays[date.weekday - 1]}, $day ${months[date.month - 1]}';
}
