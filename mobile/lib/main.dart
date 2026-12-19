import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

import 'auth.dart';
import 'app_scroll_behavior.dart';
import 'data/mobile_api.dart';
import 'dashboard_skeleton_loader.dart';
import 'models/logbook_entry.dart';
import 'models/logbook_plan.dart';
import 'screens.dart';
import 'services/clock_in_location.dart';
import 'catat_splash_screen.dart';
import 'widgets/app_feedback_snackbar.dart';
import 'widgets/apple_physics.dart';
import 'widgets/daily_brief_overlay.dart';
import 'widgets/student_avatar.dart';

void main() {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);
  runApp(ELogbookApp());
}

class ELogbookApp extends StatelessWidget {
  ELogbookApp({
    super.key,
    MobileApi? api,
    this.splashAudioController,
  }) : api = api ?? MobileApi();

  final MobileApi api;
  final SplashAudioController? splashAudioController;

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
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.white,
          elevation: 6,
          insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE5E5EA)),
          ),
          contentTextStyle: const TextStyle(
            fontFamily: 'InstrumentSans',
            color: ink,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
          ),
          actionTextColor: primary,
        ),
      ),
      home: CatatSplashScreen(
        nextScreenBuilder: _initialAuthScreen,
        audioController: splashAudioController,
      ),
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

/// Builds a first plan from the registration data so dates and working days
/// show correctly before the planner endpoint answers.
LogbookPlan _seedPlanFromStudent(JsonMap student) {
  final rawDays = student['working_days'];
  final days = rawDays is List
      ? rawDays.whereType<num>().map((d) => d.toInt()).toList()
      : <int>[];
  final weeks = student['internship_weeks'];
  return LogbookPlan(
    startDate: DateTime.tryParse(
      (student['internship_start'] as String?) ?? '',
    ),
    totalWeeks: weeks is num ? weeks.toInt() : 0,
    workingDays: days,
    weeks: const [],
  );
}

class StudentShell extends StatefulWidget {
  const StudentShell({
    required this.api,
    required this.student,
    required this.onSignOut,
    this.locationDetector,
    super.key,
  });

  final MobileApi api;
  final JsonMap student;
  final Future<void> Function() onSignOut;
  final ClockInLocationDetector? locationDetector;

  @override
  State<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends State<StudentShell>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static const Tolerance _normalizedSpringTolerance = Tolerance(
    distance: 0.001,
    velocity: 0.01,
  );

  int _selectedTab = 2;
  int _previousTab = 2;
  int _tabTapEpoch = 0;
  bool _isTransitioningTabs = false;
  final List<int> _tabActivationEpochs = [0, 0, 0, 0, 0];
  final List<bool> _tabVisited = [false, false, true, false, false];
  late final AnimationController _tabTransitionController;
  late JsonMap _student = Map<String, dynamic>.from(widget.student);
  List<LogbookEntry> _entries = [];
  late LogbookPlan _logbookPlan = _seedPlanFromStudent(widget.student);
  JsonMap _dashboard = {};
  JsonMap _attendance = {};
  String _attendanceWeek = 'recent';
  int _attendanceRangeRevision = 0;
  bool _loading = true;
  bool _refreshingAttendance = false;
  bool _refreshingUnread = false;
  bool _appVisible = true;
  Timer? _unreadPollTimer;
  Object? _loadError;
  final ValueNotifier<int> _calendarSyncVersion = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _tabTransitionController = AnimationController.unbounded(
      vsync: this,
      value: 1.0,
    )..addStatusListener(_onTabTransitionStatus);
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _syncUnreadTimer();
  }

  void _syncUnreadTimer() {
    if (!_appVisible) {
      _unreadPollTimer?.cancel();
      _unreadPollTimer = null;
      return;
    }
    _unreadPollTimer ??= Timer.periodic(
      const Duration(seconds: 3),
      (_) => unawaited(_refreshUnreadCount()),
    );
  }

  void _onTabTransitionStatus(AnimationStatus status) {
    if ((status == AnimationStatus.completed ||
            status == AnimationStatus.dismissed) &&
        mounted &&
        _isTransitioningTabs) {
      setState(() => _isTransitioningTabs = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible =
        state != AppLifecycleState.paused &&
        state != AppLifecycleState.hidden &&
        state != AppLifecycleState.detached;
    if (visible != _appVisible) {
      _appVisible = visible;
      _syncUnreadTimer();
    }
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshAttendance());
      unawaited(_refreshUnreadCount());
    }
  }

  @override
  void dispose() {
    _unreadPollTimer?.cancel();
    _tabTransitionController.removeStatusListener(_onTabTransitionStatus);
    _tabTransitionController.dispose();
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
        final dashStudent = _dashboard['student'];
        if (dashStudent is Map) {
          final merged = Map<String, dynamic>.from(_student);
          for (final entry in dashStudent.entries) {
            final key = entry.key.toString();
            if (entry.value != null ||
                key == 'profile_photo_url' ||
                key == 'cover_photo_url') {
              merged[key] = entry.value;
            }
          }
          _student = merged;
        }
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
        initialRole: (_student['internship_role'] as String?) ?? '',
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

    unawaited(
      showAppStatusDialog(
        context,
        tone: AppStatusTone.success,
        title: 'Entry Saved',
        message: 'Your logbook entry has been saved.',
        autoDismiss: true,
      ),
    );
    try {
      await _refresh(showLoading: false);
    } catch (_) {}
  }

  Future<void> _signOut() async {
    try {
      await widget.onSignOut();
    } catch (error) {
      if (!mounted) return;
      showAppFeedbackSnackBar(
        context,
        message: friendlyErrorMessage(
          error,
          fallback: 'Sign-out failed. Please try again.',
        ),
        tone: AppFeedbackTone.error,
      );
    }
  }

  Future<void> _openProfile() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ProfileScreen(
          api: widget.api,
          student: _student,
          onStudentUpdated: (updated) {
            if (mounted) {
              setState(() => _student = Map<String, dynamic>.from(updated));
            }
          },
          onLogout: _signOut,
        ),
      ),
    );
    if (mounted) unawaited(_refresh(showLoading: false));
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NotificationsScreen(
          api: widget.api,
          onNavigateTab: (index) {
            Navigator.pop(context);
            _selectTab(index);
          },
        ),
      ),
    );
    unawaited(_refreshUnreadCount());
  }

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

    unawaited(
      showAppStatusDialog(
        context,
        tone: AppStatusTone.success,
        title: 'Day Off Saved',
        message: result['message'] as String? ?? 'Day off saved.',
        autoDismiss: true,
      ),
    );
    try {
      await _refresh(showLoading: false);
    } catch (_) {}
  }

  void _selectTab(int index) {
    if (index == _selectedTab) return;
    HapticFeedback.selectionClick();
    FocusManager.instance.primaryFocus?.unfocus();
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final oldTab = _selectedTab;
    setState(() {
      _previousTab = oldTab;
      _selectedTab = index;
      _tabTapEpoch++;
      _tabActivationEpochs[index]++;
      _tabVisited[index] = true;
      _isTransitioningTabs = !reducedMotion;
    });
    if (reducedMotion) {
      _tabTransitionController.value = 1.0;
    } else {
      _tabTransitionController.value = 0.0;
      _tabTransitionController.animateWith(
        SpringSimulation(
          appleSpring(response: 0.34, dampingRatio: 1.0),
          0.0,
          1.0,
          0.0,
          tolerance: _normalizedSpringTolerance,
        ),
      );
    }
    if (index == 2 || index == 3) unawaited(_refreshAttendance());
    unawaited(_refreshUnreadCount());
  }

  Future<void> _refreshUnreadCount() async {
    if (!mounted || _loading || _refreshingUnread || !_appVisible) return;
    _refreshingUnread = true;
    try {
      final latestDashboard = await widget.api.dashboard();
      if (!mounted) return;
      final prevStats = _dashboard['stats'];
      final nextStats = latestDashboard['stats'];
      final prevUnread = prevStats is Map
          ? (prevStats['unread_messages'] as num? ?? 0).toInt()
          : -1;
      final nextUnread = nextStats is Map
          ? (nextStats['unread_messages'] as num? ?? 0).toInt()
          : -1;
      if (prevUnread != nextUnread ||
          _dashboard['stats']?.toString() !=
              latestDashboard['stats']?.toString()) {
        setState(() => _dashboard = latestDashboard);
      }
    } catch (_) {
      // Background unread poll fails silently.
    } finally {
      _refreshingUnread = false;
    }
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
    final todayAtt = _effectiveTodayAttendance();
    final hasCheckIn =
        (todayAtt?['check_in'] as String? ?? '').trim().isNotEmpty ||
        (todayAtt?['check_in_iso'] as String? ?? '').trim().isNotEmpty;
    final hasCheckOut =
        (todayAtt?['check_out'] as String? ?? '').trim().isNotEmpty ||
        (todayAtt?['check_out_iso'] as String? ?? '').trim().isNotEmpty;
    final isClockedIn = hasCheckIn && !hasCheckOut;
    final attendanceForScreen = todayAtt == null
        ? _attendance
        : {..._attendance, 'today': todayAtt};
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final keyboardOpen = bottomInset > 0;
    final bottomSafeInset = MediaQuery.paddingOf(context).bottom;
    final dockBottom = math.max(
      12.0,
      bottomSafeInset > 0 ? bottomSafeInset - 10.0 : 14.0,
    );
    final dockClearance = dockBottom + 68;
    final firstName = _firstName(_student['name'] as String? ?? '');
    final unreadCount = (stats['unread_messages'] as num? ?? 0).toInt();
    final studentName = _student['name'] as String? ?? 'Student';
    final profilePhotoUrl = (_student['profile_photo_url'] as String?)?.trim();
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
        profilePhotoUrl: profilePhotoUrl,
        unreadCount: unreadCount,
        studentRole: (_student['internship_role'] as String?) ?? '',
        keyboardOpen: keyboardOpen,
        activationEpoch: _tabActivationEpochs[0],
      ),
      CalendarScreen(
        api: widget.api,
        onNotificationsTap: _openNotifications,
        onProfileTap: _openProfile,
        profileInitial: profileInitial,
        profilePhotoUrl: profilePhotoUrl,
        unreadCount: unreadCount,
        syncVersion: _calendarSyncVersion,
        activationEpoch: _tabActivationEpochs[1],
        onTasksChanged: () {
          _refresh(showLoading: false).catchError((_) {});
        },
      ),
      DashboardScreen(
        api: widget.api,
        onCreate: () => _createEntry(),
        onCreateAi: () => _createEntry(aiFocus: true),
        onViewEntries: () => _selectTab(0),
        onViewCalendar: () => _selectTab(1),
        onOpenChat: () => _selectTab(4),
        studentName: (_student['name'] as String?) ?? '',
        stats: stats,
        attendance: todayAtt,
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
        onNotificationsTap: _openNotifications,
        onProfileTap: _openProfile,
        onRefresh: _refreshAttendance,
        profileInitial: profileInitial,
        profilePhotoUrl: profilePhotoUrl,
        unreadCount: unreadCount,
        activationEpoch: _tabActivationEpochs[2],
      ),
      AttendanceScreen(
        data: attendanceForScreen,
        clockedIn: isClockedIn,
        onClockChange: _clockChange,
        onWeekChange: _changeAttendanceWeek,
        onOpenLeave: _showDayOff,
        onRefresh: _refreshAttendance,
        activationEpoch: _tabActivationEpochs[3],
      ),
      MessagesScreen(
        api: widget.api,
        studentId: _student['id'] as int,
        onNotificationsTap: _openNotifications,
        onProfileTap: _openProfile,
        profileInitial: profileInitial,
        profilePhotoUrl: profilePhotoUrl,
        unreadCount: unreadCount,
        headerCollapsed: keyboardOpen,
        activationEpoch: _tabActivationEpochs[4],
        isActive: _selectedTab == 4,
        onMessagesRead: () => unawaited(_refreshUnreadCount()),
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
        _selectedTab == 0 ||
        _selectedTab == 1 ||
        _selectedTab == 2 ||
        _selectedTab == 4;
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
                      api: widget.api,
                      profilePhotoUrl: profilePhotoUrl,
                      onNotifications: _openNotifications,
                      onProfile: _openProfile,
                      useLargeHeader: true,
                      unreadCount: unreadCount,
                    ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom:
                            (_selectedTab == 0 ||
                                _selectedTab == 1 ||
                                _selectedTab == 2)
                            ? 0.0
                            : _selectedTab == 4
                            ? math.max(0.0, dockClearance - bottomInset)
                            : (keyboardOpen ? 0.0 : dockClearance),
                      ),
                      child: AnimatedBuilder(
                        animation: _tabTransitionController,
                        builder: (context, _) {
                          final progress = _tabTransitionController.value.clamp(
                            0.0,
                            1.0,
                          );
                          final dir = (_selectedTab - _previousTab) >= 0
                              ? 1.0
                              : -1.0;
                          return Stack(
                            fit: StackFit.expand,
                            children: List.generate(pages.length, (index) {
                              final isSelected = index == _selectedTab;
                              final isOutgoing =
                                  _isTransitioningTabs &&
                                  index == _previousTab &&
                                  _previousTab != _selectedTab;
                              final visible = isSelected || isOutgoing;
                              final content = _tabVisited[index]
                                  ? pages[index]
                                  : const SizedBox.shrink();
                              double opacity = isSelected ? 1.0 : 0.0;
                              Offset translate = Offset.zero;
                              double scale = 1.0;
                              if (_isTransitioningTabs && isSelected) {
                                final inv = 1.0 - progress;
                                opacity = ((progress - 0.04) / 0.96).clamp(
                                  0.0,
                                  1.0,
                                );
                                translate = Offset(dir * 32.0 * inv, 0);
                                scale = 0.972 + 0.028 * progress;
                              } else if (_isTransitioningTabs && isOutgoing) {
                                opacity = (1.0 - progress * 1.2).clamp(
                                  0.0,
                                  1.0,
                                );
                                translate = Offset(-dir * 36.0 * progress, 0);
                                scale = 1.0 - 0.028 * progress;
                              }
                              return Offstage(
                                offstage: !visible,
                                child: IgnorePointer(
                                  ignoring: !isSelected,
                                  child: TickerMode(
                                    enabled: visible,
                                    child: Opacity(
                                      opacity: opacity,
                                      child: Transform.translate(
                                        offset: translate,
                                        child: Transform.scale(
                                          scale: scale,
                                          child: content,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          );
                        },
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
    showAppFeedbackSnackBar(
      context,
      message: message,
      tone: AppFeedbackTone.error,
      actionLabel: 'Retry',
      onAction: onRetry,
    );
  }

  JsonMap? _effectiveTodayAttendance() {
    final dashRaw = _dashboard['attendance'];
    final dashAtt = dashRaw is Map ? Map<String, dynamic>.from(dashRaw) : null;
    final attRaw = _attendance['today'];
    final attToday = attRaw is Map ? Map<String, dynamic>.from(attRaw) : null;

    bool hasCheckIn(JsonMap? m) =>
        (m?['check_in'] as String? ?? '').trim().isNotEmpty ||
        (m?['check_in_iso'] as String? ?? '').trim().isNotEmpty;
    bool hasCheckOut(JsonMap? m) =>
        (m?['check_out'] as String? ?? '').trim().isNotEmpty ||
        (m?['check_out_iso'] as String? ?? '').trim().isNotEmpty;

    if (dashAtt == null) return attToday;
    if (attToday == null) return dashAtt;

    final dashDate = (dashAtt['date'] as String? ?? '').trim();
    final attDate = (attToday['date'] as String? ?? '').trim();
    if (dashDate.isNotEmpty && attDate.isNotEmpty && dashDate != attDate) {
      return dashDate.compareTo(attDate) >= 0 ? dashAtt : attToday;
    }

    final merged = <String, dynamic>{...dashAtt, ...attToday};
    if (hasCheckIn(dashAtt) && !hasCheckIn(attToday)) {
      merged['check_in'] = dashAtt['check_in'];
      merged['check_in_iso'] = dashAtt['check_in_iso'];
      merged['work_mode'] ??= dashAtt['work_mode'];
    }
    if (hasCheckOut(dashAtt) && !hasCheckOut(attToday)) {
      merged['check_out'] = dashAtt['check_out'];
      merged['check_out_iso'] = dashAtt['check_out_iso'];
    }
    return merged;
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
    final nextAttendance = Map<String, dynamic>.from(_attendance);
    final currentAtt = nextDashboard['attendance'] as JsonMap?;
    final currentToday = _attendance['today'] is Map
        ? Map<String, dynamic>.from(_attendance['today'] as Map)
        : currentAtt;
    final now = DateTime.now();
    final nowIso = now.toIso8601String();
    final nowHhMm =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final isHome =
        workMode.toLowerCase() == 'home' || workMode.toLowerCase() == 'wfh';

    if (clockIn) {
      final optimistic = {
        ...?currentAtt,
        'status': 'present',
        'work_mode': workMode,
        'check_in': nowHhMm,
        'check_in_iso': nowIso,
        'check_out': null,
        'check_out_iso': null,
        'location_status': isHome ? 'unavailable' : 'detecting',
        'location_name': null,
        'latitude': null,
        'longitude': null,
      };
      nextDashboard['attendance'] = optimistic;
      nextAttendance['today'] = Map<String, dynamic>.from(optimistic);
    } else {
      if (currentAtt != null) {
        nextDashboard['attendance'] = {
          ...currentAtt,
          'check_out': nowHhMm,
          'check_out_iso': nowIso,
        };
      }
      if (currentToday != null) {
        nextAttendance['today'] = {
          ...currentToday,
          'check_out': nowHhMm,
          'check_out_iso': nowIso,
        };
      }
    }
    setState(() {
      _dashboard = nextDashboard;
      _attendance = nextAttendance;
    });

    try {
      if (clockIn) {
        if (isHome) {
          await widget.api.clockIn(workMode, locationStatus: 'unavailable');
        } else {
          final loc =
              await (widget.locationDetector ?? detectClockInLocation)();
          if (mounted) {
            final withLocationDashboard = _cloneDashboardSnapshot();
            final dashAtt = withLocationDashboard['attendance'] as JsonMap?;
            if (dashAtt != null) {
              dashAtt['location_status'] = loc.status;
              dashAtt['latitude'] = loc.latitude;
              dashAtt['longitude'] = loc.longitude;
            }
            final withLocationAttendance = Map<String, dynamic>.from(
              _attendance,
            );
            if (withLocationAttendance['today'] is Map) {
              final attToday = Map<String, dynamic>.from(
                withLocationAttendance['today'] as Map,
              );
              attToday['location_status'] = loc.status;
              attToday['latitude'] = loc.latitude;
              attToday['longitude'] = loc.longitude;
              withLocationAttendance['today'] = attToday;
            }
            setState(() {
              _dashboard = withLocationDashboard;
              if (_attendance.isNotEmpty) _attendance = withLocationAttendance;
            });
          }
          await widget.api.clockIn(
            workMode,
            locationStatus: loc.status,
            latitude: loc.latitude,
            longitude: loc.longitude,
            accuracy: loc.accuracy,
          );
        }
      } else {
        await widget.api.clockOut();
      }
      if (mounted) {
        unawaited(
          showAppStatusDialog(
            context,
            tone: AppStatusTone.success,
            title: clockIn ? 'Clocked In' : 'Clocked Out',
            message: clockIn
                ? 'Your shift has started.'
                : 'Your shift has been recorded.',
            autoDismiss: true,
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _dashboard = prevDashboard;
        _attendance = prevAttendance;
      });
      _showRetrySnackBar(
        friendlyErrorMessage(
          error,
          fallback: 'Attendance could not be updated.',
        ),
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
        friendlyErrorMessage(
          error,
          fallback: 'Task could not be updated.',
        ),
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
        friendlyErrorMessage(
          toggleError,
          fallback: 'Some tasks could not be updated.',
        ),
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
    this.api,
    this.profilePhotoUrl,
    this.useLargeHeader = false,
    this.unreadCount = 0,
  });

  final String eyebrow;
  final String title;
  final String studentName;
  final MobileApi? api;
  final String? profilePhotoUrl;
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
              child: StudentAvatar(
                initial: initial,
                photoUrl: profilePhotoUrl,
                api: api,
                size: 40,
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
            child: StudentAvatar(
              initial: initial,
              photoUrl: profilePhotoUrl,
              api: api,
              size: 38,
            ),
          ),
        ],
      ),
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({this.api, this.onNavigateTab, super.key});

  final MobileApi? api;
  final ValueChanged<int>? onNavigateTab;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _filter = 'All';
  bool _loading = true;
  List<JsonMap> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = widget.api;
    if (api == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final data = await api.notifications();
      if (!mounted) return;
      final raw = data['items'] as List<dynamic>? ?? const [];
      setState(() {
        _items = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  List<JsonMap> get _filteredItems => _items.where((item) {
    return switch (_filter) {
      'Unread' => item['unread'] == true,
      'Messages' => item['category'] == 'messages',
      'Entries' =>
        item['category'] == 'entries' || item['category'] == 'reminders',
      _ => true,
    };
  }).toList();

  String _dateGroupLabel(String? rawIso) {
    final dt = rawIso == null ? null : DateTime.tryParse(rawIso)?.toLocal();
    if (dt == null) return 'Recent';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(dt.year, dt.month, dt.day);
    if (day == today) return 'Today';
    if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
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
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  String _timeLabel(String? rawIso) {
    final dt = rawIso == null ? null : DateTime.tryParse(rawIso)?.toLocal();
    if (dt == null) return '';
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '${hour12.toString().padLeft(2, '0')}:$minute $period';
  }

  Future<void> _markAllRead() async {
    setState(() {
      _items = _items.map((item) => {...item, 'unread': false}).toList();
    });
    try {
      await widget.api?.markAllNotificationsRead();
    } catch (_) {}
  }

  Future<void> _tapItem(JsonMap item) async {
    final id = item['id'];
    if (item['unread'] == true) {
      setState(() {
        _items = _items
            .map((e) => e['id'] == id ? {...e, 'unread': false} : e)
            .toList();
      });
      if (id is int) {
        unawaited(
          widget.api
              ?.markNotificationRead(id)
              .catchError((_) => <String, dynamic>{}),
        );
      }
    }
    final category = item['category'] as String? ?? '';
    final url = (item['url'] as String? ?? '').toLowerCase();
    final targetTab = category == 'messages' || url.contains('message')
        ? 4
        : url.contains('attendance')
        ? 3
        : url.contains('calendar')
        ? 1
        : 0;
    widget.onNavigateTab?.call(targetTab);
  }

  Future<void> _dismissItem(JsonMap item) async {
    final id = item['id'];
    setState(() {
      _items = _items.where((e) => e['id'] != id).toList();
    });
    if (id is int) {
      unawaited(
        widget.api
            ?.dismissNotification(id)
            .catchError((_) => <String, dynamic>{}),
      );
    }
  }

  List<({String? header, JsonMap? item, bool showDivider})> _buildEntries(
    List<JsonMap> filtered,
  ) {
    final rows = <({String? header, JsonMap? item, bool showDivider})>[];
    String? currentGroup;
    for (var i = 0; i < filtered.length; i++) {
      final item = filtered[i];
      final group = _dateGroupLabel(item['created_at'] as String?);
      if (group != currentGroup) {
        currentGroup = group;
        rows.add((header: group, item: null, showDivider: false));
      }
      final nextSameGroup =
          i + 1 < filtered.length &&
          _dateGroupLabel(filtered[i + 1]['created_at'] as String?) ==
              currentGroup;
      rows.add((header: null, item: item, showDivider: nextSameGroup));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = _items.any((item) => item['unread'] == true);
    final filtered = _filteredItems;
    final entries = _buildEntries(filtered);
    const filters = ['All', 'Unread', 'Messages', 'Entries'];

    return Scaffold(
      key: const Key('notifications-sheet'),
      backgroundColor: Colors.white,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('notifications-close'),
                    tooltip: 'Back',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.chevron_left_rounded,
                      size: 28,
                      color: Color(0xFF1C1C1E),
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'Notifications',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Jost',
                        color: Color(0xFF1C1C1E),
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  if (hasUnread)
                    TextButton(
                      key: const Key('notifications-mark-all-read'),
                      onPressed: _markAllRead,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF635BFF),
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Mark all',
                        style: TextStyle(
                          fontFamily: 'InstrumentSans',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  PopupMenuButton<String>(
                    tooltip: 'Options',
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      size: 21,
                      color: Color(0xFF636366),
                    ),
                    onSelected: (value) {
                      if (value == 'read_all') _markAllRead();
                      if (value == 'refresh') _load();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'read_all',
                        child: Text('Mark all read'),
                      ),
                      PopupMenuItem(
                        value: 'refresh',
                        child: Text('Refresh'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                itemCount: filters.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, idx) {
                  final f = filters[idx];
                  final selected = _filter == f;
                  return ChoiceChip(
                    label: Text(f),
                    selected: selected,
                    showCheckmark: false,
                    backgroundColor: const Color(0xFFF5F6FA),
                    selectedColor: const Color(0xFFEEEBFF),
                    side: BorderSide(
                      color: selected
                          ? const Color(0xFF635BFF).withValues(alpha: 0.35)
                          : Colors.transparent,
                    ),
                    labelStyle: TextStyle(
                      fontFamily: 'InstrumentSans',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? const Color(0xFF635BFF)
                          : const Color(0xFF636366),
                    ),
                    onSelected: (_) => setState(() => _filter = f),
                  );
                },
              ),
            ),
            const SizedBox(height: 6),
            const Divider(height: 1, color: Color(0xFFF0F1F5)),
            Expanded(
              child: _loading
                  ? const Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Color(0xFF635BFF),
                        ),
                      ),
                    )
                  : filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: const BoxDecoration(
                                color: Color(0xFFF5F6FA),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.notifications_none_rounded,
                                color: Color(0xFF635BFF),
                                size: 26,
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'You’re all caught up',
                              style: TextStyle(
                                fontFamily: 'Jost',
                                color: Color(0xFF1C1C1E),
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _filter == 'Unread'
                                  ? 'No unread notifications right now.'
                                  : 'There are no notifications to show.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontFamily: 'InstrumentSans',
                                color: Color(0xFF8E8E93),
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      color: const Color(0xFF635BFF),
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.only(bottom: 32),
                        itemCount: entries.length,
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          if (entry.header != null) {
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                              child: Text(
                                entry.header!,
                                style: const TextStyle(
                                  fontFamily: 'InstrumentSans',
                                  color: Color(0xFF8E8E93),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            );
                          }
                          final item = entry.item!;
                          final unread = item['unread'] == true;
                          final category = item['category'] as String? ?? '';
                          final (icon, iconColor, iconBg) = switch (category) {
                            'messages' => (
                              Icons.chat_bubble_outline_rounded,
                              const Color(0xFF635BFF),
                              const Color(0xFFEEEBFF),
                            ),
                            'reminders' => (
                              Icons.calendar_today_rounded,
                              const Color(0xFFEA8C00),
                              const Color(0xFFFFF3E0),
                            ),
                            _ => (
                              Icons.event_available_rounded,
                              const Color(0xFF16A34A),
                              const Color(0xFFE6F9EE),
                            ),
                          };
                          final timeText = _timeLabel(
                            item['created_at'] as String?,
                          );
                          return Dismissible(
                            key: ValueKey('notif-${item['id']}'),
                            direction: DismissDirection.endToStart,
                            onDismissed: (_) => _dismissItem(item),
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 22),
                              color: const Color(0xFFBA1A1A),
                              child: const Icon(
                                Icons.delete_outline_rounded,
                                color: Colors.white,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InkWell(
                                  onTap: () => _tapItem(item),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 14,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Container(
                                          width: 44,
                                          height: 44,
                                          decoration: BoxDecoration(
                                            color: iconBg,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            icon,
                                            size: 20,
                                            color: iconColor,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item['title'] as String? ??
                                                    item['label'] as String? ??
                                                    'Notification',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontFamily: 'InstrumentSans',
                                                  color: const Color(0xFF1C1C1E),
                                                  fontSize: 14.5,
                                                  fontWeight: unread
                                                      ? FontWeight.w700
                                                      : FontWeight.w600,
                                                ),
                                              ),
                                              if ((item['body'] as String? ??
                                                      '')
                                                  .trim()
                                                  .isNotEmpty) ...[
                                                const SizedBox(height: 3),
                                                Text(
                                                  item['body'] as String,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontFamily:
                                                        'InstrumentSans',
                                                    color: Color(0xFF6E6E73),
                                                    fontSize: 12.5,
                                                    height: 1.35,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        if (timeText.isNotEmpty || unread) ...[
                                          const SizedBox(width: 10),
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (timeText.isNotEmpty)
                                                Text(
                                                  timeText,
                                                  style: const TextStyle(
                                                    fontFamily:
                                                        'InstrumentSans',
                                                    color: Color(0xFF8E8E93),
                                                    fontSize: 11.5,
                                                    fontFeatures: [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                                ),
                                              if (unread) ...[
                                                const SizedBox(height: 6),
                                                Container(
                                                  key: const Key(
                                                    'notif-unread-badge',
                                                  ),
                                                  width: 10,
                                                  height: 10,
                                                  decoration:
                                                      const BoxDecoration(
                                                        color: Color(
                                                          0xFF635BFF,
                                                        ),
                                                        shape: BoxShape.circle,
                                                      ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                if (entry.showDivider)
                                  const Divider(
                                    height: 1,
                                    indent: 78,
                                    endIndent: 20,
                                    color: Color(0xFFF0F1F5),
                                  ),
                              ],
                            ),
                          );
                        },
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
