import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/mobile_api.dart';
import 'models/logbook_plan.dart';
import 'services/clock_in_location.dart';
import 'widgets/apple_motion.dart';
import 'widgets/student_avatar.dart';

class _DashboardPalette {
  const _DashboardPalette({
    required this.isDark,
    required this.bg,
    required this.card,
    required this.surfaceLow,
    required this.surfaceContainer,
    required this.ink,
    required this.mute,
    required this.line,
    required this.cardBorder,
    required this.blue,
    required this.blueDeep,
    required this.blueTint,
    required this.green,
    required this.greenTint,
    required this.purple,
    required this.red,
    required this.redContainer,
    required this.onRedContainer,
    required this.amber,
    required this.amberSegment,
  });

  final bool isDark;
  final Color bg;
  final Color card;
  final Color surfaceLow;
  final Color surfaceContainer;
  final Color ink;
  final Color mute;
  final Color line;
  final Color cardBorder;
  final Color blue;
  final Color blueDeep;
  final Color blueTint;
  final Color green;
  final Color greenTint;
  final Color purple;
  final Color red;
  final Color redContainer;
  final Color onRedContainer;
  final Color amber;
  final Color amberSegment;

  List<BoxShadow> get cardShadow => isDark
      ? const []
      : const [
          BoxShadow(
            color: Color(0x0A0B1C30),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ];

  static _DashboardPalette of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return const _DashboardPalette(
        isDark: true,
        bg: Color(0xFF000000),
        card: Color(0xFF1C1C1E),
        surfaceLow: Color(0xFF2C2C2E),
        surfaceContainer: Color(0xFF2C2C2E),
        ink: Color(0xFFFFFFFF),
        mute: Color(0xFFAEAEB2),
        line: Color(0xFF38383A),
        cardBorder: Color(0xFF2C2C2E),
        blue: Color(0xFF0A84FF),
        blueDeep: Color(0xFF0058BC),
        blueTint: Color(0x290A84FF),
        green: Color(0xFF30D158),
        greenTint: Color(0x2930D158),
        purple: Color(0xFF7D7AFF),
        red: Color(0xFFFF453A),
        redContainer: Color(0xFF3B1618),
        onRedContainer: Color(0xFFFFB4AB),
        amber: Color(0xFFFF9F0A),
        amberSegment: Color(0xFFFF9F0A),
      );
    }
    return const _DashboardPalette(
      isDark: false,
      bg: Color(0xFFF2F2F7),
      card: Colors.white,
      surfaceLow: Color(0xFFF7F7FA),
      surfaceContainer: Color(0xFFE9E9EF),
      ink: Color(0xFF1C1C1E),
      mute: Color(0xFF636366),
      line: Color(0xFFC6C6C8),
      cardBorder: Color(0xFFE5E5EA),
      blue: Color(0xFF0058BC),
      blueDeep: Color(0xFF004799),
      blueTint: Color(0xFFE5F0FF),
      green: Color(0xFF006E28),
      greenTint: Color(0xFFE0F5E6),
      purple: Color(0xFF4C4ACA),
      red: Color(0xFFBA1A1A),
      redContainer: Color(0xFFFFDAD6),
      onRedContainer: Color(0xFF93000A),
      amber: Color(0xFF9E4700),
      amberSegment: Color(0xFFD97706),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    required this.onCreate,
    required this.onViewEntries,
    required this.onViewCalendar,
    required this.onOpenChat,
    required this.studentName,
    required this.stats,
    required this.attendance,
    required this.deadlines,
    required this.recentEntries,
    required this.clockedIn,
    required this.onClockChange,
    required this.onTaskToggle,
    required this.onViewAttendance,
    required this.onLeave,
    this.plan,
    this.api,
    this.onCreateAi,
    this.onNotificationsTap,
    this.onProfileTap,
    this.onRefresh,
    this.profileInitial = 'S',
    this.profilePhotoUrl,
    this.unreadCount = 0,
    this.activationEpoch = 0,
    super.key,
  });

  final MobileApi? api;
  final VoidCallback onCreate;
  final VoidCallback? onCreateAi;
  final VoidCallback onViewEntries;
  final VoidCallback onViewCalendar;
  final VoidCallback onOpenChat;
  final String studentName;
  final Map<String, dynamic> stats;
  final Map<String, dynamic>? attendance;
  final List<Map<String, dynamic>> deadlines;
  final List<Map<String, dynamic>> recentEntries;
  final bool clockedIn;
  final Future<void> Function(bool, {String workMode}) onClockChange;
  final Future<void> Function(int) onTaskToggle;
  final VoidCallback onViewAttendance;
  final VoidCallback onLeave;
  final LogbookPlan? plan;
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onProfileTap;
  final Future<void> Function()? onRefresh;
  final String profileInitial;
  final String? profilePhotoUrl;
  final int unreadCount;
  final int activationEpoch;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _workMode = 'Workplace';
  bool _showRecentActivities = false;
  Timer? _shiftTimer;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _syncWorkModeFromAttendance();
    _syncShiftTimer();
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attendance != widget.attendance) {
      _syncWorkModeFromAttendance();
    }
    if (oldWidget.clockedIn != widget.clockedIn ||
        oldWidget.attendance?['check_in'] != widget.attendance?['check_in'] ||
        oldWidget.attendance?['check_in_iso'] !=
            widget.attendance?['check_in_iso'] ||
        oldWidget.attendance?['check_out'] != widget.attendance?['check_out'] ||
        oldWidget.attendance?['check_out_iso'] !=
            widget.attendance?['check_out_iso']) {
      _syncShiftTimer();
    }
  }

  @override
  void dispose() {
    _shiftTimer?.cancel();
    super.dispose();
  }

  void _syncWorkModeFromAttendance() {
    final mode = (widget.attendance?['work_mode'] as String? ?? '').trim();
    if (mode.toLowerCase() == 'home' || mode.toLowerCase() == 'wfh') {
      _workMode = 'Home';
    } else if (mode.toLowerCase() == 'workplace') {
      _workMode = 'Workplace';
    }
  }

  bool get _hasCheckIn =>
      (widget.attendance?['check_in'] as String? ?? '').trim().isNotEmpty ||
      (widget.attendance?['check_in_iso'] as String? ?? '').trim().isNotEmpty;

  bool get _hasCheckOut =>
      (widget.attendance?['check_out'] as String? ?? '').trim().isNotEmpty ||
      (widget.attendance?['check_out_iso'] as String? ?? '').trim().isNotEmpty;

  bool get _isActivelyClockedIn =>
      widget.clockedIn || (_hasCheckIn && !_hasCheckOut);

  void _syncShiftTimer() {
    _shiftTimer?.cancel();
    if (!_isActivelyClockedIn) {
      _elapsed = Duration.zero;
      return;
    }

    _elapsed = _computeElapsed();
    _shiftTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _elapsed = _computeElapsed();
      });
    });
  }

  Duration _computeElapsed() => computeShiftElapsed(
    checkInIso: widget.attendance?['check_in_iso'] as String?,
    checkInRaw: widget.attendance?['check_in'] as String?,
    currentElapsed: _elapsed,
  );

  LogbookWeek? _currentWeek() {
    final weeks = widget.plan?.weeks ?? const <LogbookWeek>[];
    if (weeks.isEmpty) return null;
    for (final week in weeks) {
      if (week.isCurrent) return week;
    }
    // Not started yet -> Week 1. Finished -> last week.
    if (DateTime.now().isBefore(weeks.first.start)) return weeks.first;
    return weeks.last;
  }

  bool _hasTodayEntry() {
    final now = DateTime.now();
    final todayKey = _dateKey(now);
    final currentWeek = _currentWeek();
    if (currentWeek != null) {
      for (final day in currentWeek.days) {
        if (_dateKey(day.date) == todayKey && day.entryIds.isNotEmpty) {
          return true;
        }
      }
    }
    for (final entry in widget.recentEntries) {
      if ((entry['date'] as String?) == todayKey) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final p = _DashboardPalette.of(context);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final currentWeek = _currentWeek();
    final planStart = widget.plan?.startDate;
    final currentWeekNumber =
        currentWeek?.number ??
        (planStart != null
            ? math.max(1, _weeksSince(planStart, DateTime.now()))
            : _fallbackWeekNumber(DateTime.now()));
    final totalWeeks = widget.plan?.totalWeeks ?? 0;
    final loggedDays = currentWeek?.done ?? 0;
    final requiredDays = currentWeek != null && currentWeek.required > 0
        ? currentWeek.required
        : (widget.plan?.workingDays.isNotEmpty == true
              ? widget.plan!.workingDays.length
              : 5);
    final missingDaysCount =
        widget.plan?.weeks
            .expand((week) => week.days)
            .where((day) => day.state == 'missing')
            .length ??
        0;
    final totalEntries = (widget.stats['logbooks'] as num? ?? 0).toInt();
    final entriesWithFeedback =
        (widget.stats['entries_with_feedback'] as num? ?? 0).toInt();
    final daysPresent = (widget.stats['days_present'] as num? ?? 0).toInt();
    final daysOff = (widget.stats['days_off'] as num? ?? 0).toInt();

    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    final dockBottom = math.max(
      12.0,
      bottomSafe > 0 ? bottomSafe - 10.0 : 14.0,
    );

    final listView = ListView(
      key: const PageStorageKey('home'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: dockBottom + 88),
      children: [
          _DashboardHeroHeader(
            palette: p,
            firstName: _extractFirstName(widget.studentName),
            weekNumber: currentWeekNumber,
            totalWeeks: totalWeeks,
            loggedDays: loggedDays,
            requiredDays: requiredDays,
            plan: widget.plan,
            currentWeek: currentWeek,
            profileInitial: widget.profileInitial,
            profilePhotoUrl: widget.profilePhotoUrl,
            api: widget.api,
            unreadCount: widget.unreadCount,
            onNotificationsTap: widget.onNotificationsTap,
            onProfileTap: widget.onProfileTap,
            onTapWeekProgress: widget.onViewEntries,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppleChoreographedItem(
                  activationEpoch: widget.activationEpoch,
                  order: 0,
                  child: _LogbookFocusCard(
                    palette: p,
                    missingDaysCount: missingDaysCount,
                    todayLogged: _hasTodayEntry(),
                    onWriteEntry: widget.onCreate,
                    onAiDraft: widget.onCreateAi ?? widget.onCreate,
                  ),
                ),
                const SizedBox(height: 10),
                AppleChoreographedItem(
                  activationEpoch: widget.activationEpoch,
                  order: 1,
                  child: _ShiftCommandCard(
                    palette: p,
                    reducedMotion: reducedMotion,
                    clockedIn: widget.clockedIn,
                    attendance: widget.attendance,
                    workMode: _workMode,
                    elapsed: _elapsed,
                    onSelectMode: (mode) {
                      if (_workMode == mode) return;
                      HapticFeedback.selectionClick();
                      setState(() => _workMode = mode);
                    },
                    onClockAction: () {
                      widget.onClockChange(
                        !widget.clockedIn,
                        workMode: _workMode,
                      );
                    },
                    onOpenLeave: widget.onLeave,
                  ),
                ),
                const SizedBox(height: 10),
                AppleChoreographedItem(
                  activationEpoch: widget.activationEpoch,
                  order: 2,
                  child: _DashboardBentoRow(
                    palette: p,
                    totalEntries: totalEntries,
                    entriesWithFeedback: entriesWithFeedback,
                    daysPresent: daysPresent,
                    daysOff: daysOff,
                    onTapEntries: widget.onViewEntries,
                    onTapAttendance: widget.onViewAttendance,
                  ),
                ),
                const SizedBox(height: 12),
                AppleChoreographedItem(
                  activationEpoch: widget.activationEpoch,
                  order: 3,
                  child: _DashboardActivitySection(
                    palette: p,
                    reducedMotion: reducedMotion,
                    showRecentActivities: _showRecentActivities,
                    deadlines: widget.deadlines,
                    recentEntries: widget.recentEntries,
                    onSegmentChanged: (recent) =>
                        setState(() => _showRecentActivities = recent),
                    onTaskToggle: widget.onTaskToggle,
                    onTapDeadline: widget.onViewCalendar,
                    onTapRecent: widget.onViewEntries,
                  ),
                ),
              ],
            ),
          ),
        ],
      );

    return Container(
      color: p.bg,
      child: widget.onRefresh != null
          ? RefreshIndicator(
              onRefresh: widget.onRefresh!,
              color: p.blue,
              child: listView,
            )
          : listView,
    );
  }
}

class _DashboardHeroHeader extends StatelessWidget {
  const _DashboardHeroHeader({
    required this.palette,
    required this.firstName,
    required this.weekNumber,
    required this.totalWeeks,
    required this.loggedDays,
    required this.requiredDays,
    required this.plan,
    required this.currentWeek,
    required this.profileInitial,
    required this.unreadCount,
    required this.onTapWeekProgress,
    this.profilePhotoUrl,
    this.api,
    this.onNotificationsTap,
    this.onProfileTap,
  });

  final _DashboardPalette palette;
  final String firstName;
  final int weekNumber;
  final int totalWeeks;
  final int loggedDays;
  final int requiredDays;
  final LogbookPlan? plan;
  final LogbookWeek? currentWeek;
  final String profileInitial;
  final String? profilePhotoUrl;
  final MobileApi? api;
  final int unreadCount;
  final VoidCallback onTapWeekProgress;
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onProfileTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final topPad = MediaQuery.paddingOf(context).top;
    final hasDates = plan?.startDate != null;
    final weekLabel = !hasDates
        ? 'Internship dates not set'
        : (totalWeeks > 0
              ? 'Week $weekNumber of $totalWeeks'
              : 'Week $weekNumber');
    final subtitle = '${_shortTodayDate(DateTime.now())} · $weekLabel';
    final segments = _buildWeekSegments(p);

    return Container(
      padding: EdgeInsets.fromLTRB(16, topPad + 16, 16, 16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
        border: Border(bottom: BorderSide(color: p.line.withValues(alpha: 0.6))),
        boxShadow: p.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hi, $firstName',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Jost',
                        color: p.ink,
                        fontSize: 28,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'InstrumentSans',
                        color: p.mute,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Semantics(
                    label: unreadCount > 0
                        ? 'Notifications, $unreadCount unread'
                        : 'Notifications',
                    button: true,
                    child: Tooltip(
                      message: 'Notifications',
                      child: InkWell(
                        key: const Key('dashboard-notifications-btn'),
                        onTap: onNotificationsTap,
                        customBorder: const CircleBorder(),
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Center(
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: p.surfaceLow,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: p.line.withValues(alpha: 0.8),
                                ),
                              ),
                              child: Icon(
                                Icons.notifications_outlined,
                                size: 20,
                                color: p.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: Container(
                          constraints: const BoxConstraints(
                            minWidth: 18,
                            minHeight: 18,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: p.red,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            unreadCount > 99 ? '99+' : '$unreadCount',
                            style: const TextStyle(
                              fontFamily: 'InstrumentSans',
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 4),
              Semantics(
                label: 'Profile',
                button: true,
                child: Tooltip(
                  message: 'Profile',
                  child: InkWell(
                    key: const Key('dashboard-profile-btn'),
                    onTap: onProfileTap,
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(
                        child: StudentAvatar(
                          initial: profileInitial,
                          photoUrl: profilePhotoUrl,
                          api: api,
                          size: 38,
                          backgroundColor: p.blue,
                          textColor: Colors.white,
                          fontSize: 15,
                          fontFamily: 'InstrumentSans',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Semantics(
            label:
                'Week $weekNumber progress, $loggedDays of $requiredDays days logged',
            button: true,
            child: InkWell(
              key: const Key('dashboard-week-pulse'),
              onTap: onTapWeekProgress,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            hasDates
                                ? 'Week $weekNumber progress'
                                : 'This week',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'InstrumentSans',
                              color: p.mute,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$loggedDays / $requiredDays logged',
                          style: TextStyle(
                            fontFamily: 'InstrumentSans',
                            color: p.ink,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (var i = 0; i < segments.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              children: [
                                Container(
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: segments[i].color,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  segments[i].label,
                                  style: TextStyle(
                                    fontFamily: 'InstrumentSans',
                                    color: segments[i].isToday ? p.ink : p.mute,
                                    fontSize: 12,
                                    fontWeight: segments[i].isToday
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    decoration: segments[i].isToday
                                        ? TextDecoration.underline
                                        : null,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                SizedBox(
                                  height: 4,
                                  child: segments[i].state == 'done'
                                      ? Container(
                                          width: 4,
                                          height: 4,
                                          decoration: BoxDecoration(
                                            color: p.green,
                                            shape: BoxShape.circle,
                                          ),
                                        )
                                      : segments[i].state == 'missing'
                                      ? Container(
                                          width: 8,
                                          height: 3,
                                          decoration: BoxDecoration(
                                            color: p.red,
                                            borderRadius: BorderRadius.circular(
                                              2,
                                            ),
                                          ),
                                        )
                                      : null,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<({String label, Color color, bool isToday, String state})>
  _buildWeekSegments(_DashboardPalette p) {
    const dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final workingDays = plan?.workingDays.toSet() ?? const <int>{1, 2, 3, 4, 5};
    final activeWeek = currentWeek;
    if (activeWeek != null) {
      final plannedDays = activeWeek.days
          .where((day) => day.extra || workingDays.contains(day.date.weekday))
          .toList();
      if (plannedDays.isNotEmpty) {
        return [
          for (final day in plannedDays)
            (
              label: dayLetters[day.date.weekday - 1],
              color: switch (day.state) {
                'done' => p.green,
                'today' => p.amberSegment,
                'missing' => p.red,
                'dayoff' => p.purple,
                _ => p.cardBorder,
              },
              isToday: day.state == 'today',
              state: day.state,
            ),
        ];
      }
    }

    final fallbackDays = workingDays.isEmpty
        ? [1, 2, 3, 4, 5]
        : (workingDays.toList()..sort());
    final todayWeekday = DateTime.now().weekday;
    return [
      for (var i = 0; i < fallbackDays.length; i++)
        (
          label: dayLetters[fallbackDays[i] - 1],
          color: i < loggedDays
              ? p.green
              : fallbackDays[i] == todayWeekday
              ? p.amberSegment
              : p.cardBorder,
          isToday: fallbackDays[i] == todayWeekday,
          state: i < loggedDays
              ? 'done'
              : (fallbackDays[i] == todayWeekday ? 'today' : 'upcoming'),
        ),
    ];
  }
}

class _LogbookFocusCard extends StatelessWidget {
  const _LogbookFocusCard({
    required this.palette,
    required this.missingDaysCount,
    required this.todayLogged,
    required this.onWriteEntry,
    required this.onAiDraft,
  });

  final _DashboardPalette palette;
  final int missingDaysCount;
  final bool todayLogged;
  final VoidCallback onWriteEntry;
  final VoidCallback onAiDraft;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final subLine = missingDaysCount > 0
        ? '$missingDaysCount past ${missingDaysCount == 1 ? 'day' : 'days'} missing'
        : (todayLogged
              ? 'All caught up for today'
              : 'Record your work and attach evidence');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [p.blue, p.blueDeep],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: p.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              todayLogged ? 'Logged today' : 'Action needed',
              style: const TextStyle(
                fontFamily: 'InstrumentSans',
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            todayLogged ? "Today's logbook saved!" : "Today's logbook is open",
            style: const TextStyle(
              color: Colors.white,
              fontFamily: 'Jost',
              fontSize: 21,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subLine,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'InstrumentSans',
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('dashboard-new-entry'),
                  onPressed: onWriteEntry,
                  icon: const Icon(Icons.edit_note_rounded, size: 19),
                  label: const Text(
                    'Write entry',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF004799),
                    elevation: 0,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontFamily: 'InstrumentSans',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('dashboard-ai-draft'),
                  onPressed: onAiDraft,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text(
                    'AI draft',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0x52001435),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontFamily: 'InstrumentSans',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ShiftCommandCard extends StatelessWidget {
  const _ShiftCommandCard({
    required this.palette,
    required this.reducedMotion,
    required this.clockedIn,
    required this.attendance,
    required this.workMode,
    required this.elapsed,
    required this.onSelectMode,
    required this.onClockAction,
    required this.onOpenLeave,
  });

  final _DashboardPalette palette;
  final bool reducedMotion;
  final bool clockedIn;
  final Map<String, dynamic>? attendance;
  final String workMode;
  final Duration elapsed;
  final ValueChanged<String> onSelectMode;
  final VoidCallback onClockAction;
  final VoidCallback onOpenLeave;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final statusRaw = (attendance?['status'] as String? ?? '').toLowerCase();
    final dayOffType = (attendance?['day_off_type'] as String? ?? '').trim();
    final isDayOff =
        !clockedIn && (statusRaw == 'leave' || dayOffType.isNotEmpty);

    if (isDayOff) {
      return _DayOffShiftCard(
        palette: p,
        dayOffType: dayOffType.isEmpty ? 'Leave' : dayOffType,
        note: attendance?['note'] as String?,
        onEditDayOff: onOpenLeave,
        onClockInInstead: onClockAction,
      );
    }

    final checkIn = attendance?['check_in'] as String?;
    final checkOut = attendance?['check_out'] as String?;
    final worked = attendance?['worked'] as String?;
    final hasCheckIn =
        (checkIn ?? '').trim().isNotEmpty ||
        (attendance?['check_in_iso'] as String? ?? '').trim().isNotEmpty;
    final hasCheckOut =
        (checkOut ?? '').trim().isNotEmpty ||
        (attendance?['check_out_iso'] as String? ?? '').trim().isNotEmpty;
    final isActive = clockedIn || (hasCheckIn && !hasCheckOut);
    final isCompleted = !isActive && hasCheckIn && hasCheckOut;
    final subtitle = isActive
        ? (checkIn != null && checkIn.isNotEmpty
              ? 'Clocked in · $checkIn'
              : 'Clocked in · Shift active')
        : isCompleted
        ? ((checkIn ?? '').trim().isNotEmpty &&
                  (checkOut ?? '').trim().isNotEmpty
              ? 'Shift completed · $checkIn – $checkOut'
              : 'Shift completed${worked != null && worked.isNotEmpty ? ' · $worked' : ''}')
        : 'Not clocked in · MYT';

    final timerText = isActive
        ? _formatDuration(elapsed)
        : isCompleted
        ? (worked != null && worked.isNotEmpty ? worked : 'Done')
        : '00:00:00';
    final isWfh = workMode.toLowerCase() == 'home';
    final hasShiftRecord = isActive || isCompleted;
    final effectiveMode =
        hasShiftRecord &&
            (attendance?['work_mode'] as String? ?? '').trim().isNotEmpty
        ? (attendance!['work_mode'] as String).trim()
        : workMode;
    final effectiveIsWfh = effectiveMode.toLowerCase() == 'home';
    final locationShared =
        !effectiveIsWfh &&
        hasShiftRecord &&
        attendance?['location_status'] == 'shared';
    final locationText = describeAttendanceLocation(
      attendance,
      workMode: workMode,
      clockedIn: hasShiftRecord,
    );

    final hasGreenShift = isActive || isCompleted;
    const greenHeroGradient = [
      Color(0xFF005A2B),
      Color(0xFF007A33),
      Color(0xFF16A34A),
    ];
    const activeGreenGradient = [
      Color(0xFF006E28),
      Color(0xFF129A49),
    ];

    return AnimatedContainer(
      duration: reducedMotion
          ? Duration.zero
          : const Duration(milliseconds: 240),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: hasGreenShift ? null : p.card,
        gradient: hasGreenShift
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isCompleted ? greenHeroGradient : activeGreenGradient,
              )
            : null,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: hasGreenShift
              ? Colors.white.withValues(alpha: 0.24)
              : p.cardBorder,
          width: 1.0,
        ),
        boxShadow: p.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _ShiftStatusDot(
                palette: p,
                active: isActive,
                completed: isCompleted,
                onGreenGradient: hasGreenShift,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Today's shift",
                      style: TextStyle(
                        fontFamily: 'Jost',
                        color: hasGreenShift ? Colors.white : p.ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'InstrumentSans',
                        color: hasGreenShift
                            ? const Color(0xFFE6FAEE)
                            : p.mute,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: hasGreenShift
                      ? Colors.black.withValues(alpha: 0.24)
                      : p.surfaceLow,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  timerText,
                  style: TextStyle(
                    color: hasGreenShift ? Colors.white : p.ink,
                    fontFamily: 'InstrumentSans',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            key: const Key('shift-mode-dropdown'),
            constraints: const BoxConstraints(minHeight: 42),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: hasGreenShift
                  ? Colors.black.withValues(alpha: 0.16)
                  : p.bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final segmentWidth = constraints.maxWidth / 2;
                return Stack(
                  children: [
                    AnimatedPositioned(
                      duration: reducedMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      left: isWfh ? segmentWidth : 0,
                      top: 0,
                      bottom: 0,
                      width: segmentWidth,
                      child: Container(
                        decoration: BoxDecoration(
                          color: hasGreenShift ? Colors.white : p.card,
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: p.isDark && !hasGreenShift
                              ? const []
                              : const [
                                  BoxShadow(
                                    color: Color(0x140B1C30),
                                    blurRadius: 4,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onSelectMode('Workplace'),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 38),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.apartment_rounded,
                                      size: 16,
                                      color: !isWfh
                                          ? (hasGreenShift
                                                ? const Color(0xFF006E28)
                                                : p.blue)
                                          : (hasGreenShift
                                                ? Colors.white.withValues(
                                                    alpha: 0.88,
                                                  )
                                                : p.mute),
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        'Workplace',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'InstrumentSans',
                                          color: !isWfh
                                              ? (hasGreenShift
                                                    ? const Color(0xFF006E28)
                                                    : p.ink)
                                              : (hasGreenShift
                                                    ? Colors.white.withValues(
                                                        alpha: 0.88,
                                                      )
                                                    : p.mute),
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onSelectMode('Home'),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 38),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.home_rounded,
                                      size: 16,
                                      color: isWfh
                                          ? (hasGreenShift
                                                ? const Color(0xFF006E28)
                                                : p.blue)
                                          : (hasGreenShift
                                                ? Colors.white.withValues(
                                                    alpha: 0.88,
                                                  )
                                                : p.mute),
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        'WFH',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'InstrumentSans',
                                          color: isWfh
                                              ? (hasGreenShift
                                                    ? const Color(0xFF006E28)
                                                    : p.ink)
                                              : (hasGreenShift
                                                    ? Colors.white.withValues(
                                                        alpha: 0.88,
                                                      )
                                                    : p.mute),
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            key: const Key('dashboard-shift-location'),
            children: [
              Icon(
                effectiveIsWfh
                    ? Icons.lock_outline_rounded
                    : Icons.location_on_outlined,
                size: 16,
                color: hasGreenShift
                    ? const Color(0xFFE8FCF0)
                    : (locationShared ? p.green : p.mute),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  locationText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'InstrumentSans',
                    color: hasGreenShift
                        ? const Color(0xFFE8FCF0)
                        : (locationShared ? p.ink : p.mute),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 5,
                child: FilledButton.icon(
                  key: const Key('clock-action'),
                  onPressed: isCompleted ? null : onClockAction,
                  icon: Icon(
                    isCompleted
                        ? Icons.check_circle_outline_rounded
                        : isActive
                        ? Icons.logout_rounded
                        : Icons.login_rounded,
                    size: 18,
                  ),
                  label: Text(
                    isCompleted
                        ? 'Shift completed'
                        : isActive
                        ? 'Clock out'
                        : 'Clock in',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: isActive
                        ? Colors.white
                        : (p.isDark ? p.blue : p.green),
                    foregroundColor: isActive ? p.red : Colors.white,
                    disabledBackgroundColor: Colors.white.withValues(
                      alpha: 0.92,
                    ),
                    disabledForegroundColor: const Color(0xFF006E28),
                    elevation: 0,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontFamily: 'InstrumentSans',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 4,
                child: FilledButton.icon(
                  key: const Key('mark-day-off'),
                  onPressed: isCompleted ? null : onOpenLeave,
                  icon: const Icon(Icons.event_busy_rounded, size: 16),
                  label: const Text(
                    'MC / leave',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: hasGreenShift
                        ? Colors.white.withValues(alpha: 0.22)
                        : p.redContainer.withValues(alpha: 0.72),
                    foregroundColor: hasGreenShift
                        ? Colors.white
                        : p.onRedContainer,
                    disabledBackgroundColor: Colors.white.withValues(
                      alpha: 0.18,
                    ),
                    disabledForegroundColor: Colors.white.withValues(
                      alpha: 0.72,
                    ),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontFamily: 'InstrumentSans',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ShiftStatusDot extends StatelessWidget {
  const _ShiftStatusDot({
    required this.palette,
    required this.active,
    this.completed = false,
    this.onGreenGradient = false,
  });

  final _DashboardPalette palette;
  final bool active;
  final bool completed;
  final bool onGreenGradient;

  @override
  Widget build(BuildContext context) {
    final dotColor = onGreenGradient
        ? Colors.white
        : (active || completed)
        ? palette.green
        : palette.amber;
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: onGreenGradient
            ? Colors.white.withValues(alpha: 0.22)
            : dotColor.withValues(alpha: 0.18),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: completed
          ? Icon(Icons.check_rounded, size: 14, color: dotColor)
          : Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
    );
  }
}

class _DayOffShiftCard extends StatelessWidget {
  const _DayOffShiftCard({
    required this.palette,
    required this.dayOffType,
    required this.note,
    required this.onEditDayOff,
    required this.onClockInInstead,
  });

  final _DashboardPalette palette;
  final String dayOffType;
  final String? note;
  final VoidCallback onEditDayOff;
  final VoidCallback onClockInInstead;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final lower = dayOffType.toLowerCase();
    final isMc = lower.contains('mc') || lower.contains('medical');
    final isHoliday = lower.contains('holiday');
    final gradientColors = isMc
        ? const [Color(0xFFBA1A1A), Color(0xFF8C0E0E)]
        : isHoliday
        ? [p.green, p.blue]
        : [p.blue, p.blueDeep];
    final icon = isMc
        ? Icons.medical_services_rounded
        : isHoliday
        ? Icons.celebration_rounded
        : Icons.event_busy_rounded;
    final title = isMc
        ? 'You are on medical leave'
        : isHoliday
        ? 'Public holiday today'
        : 'You are on leave';
    final editColor = isMc
        ? const Color(0xFFBA1A1A)
        : isHoliday
        ? const Color(0xFF006E28)
        : const Color(0xFF004799);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: p.cardShadow,
      ),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontFamily: 'Jost',
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'No need to clock in today.',
                        style: TextStyle(
                          fontFamily: 'InstrumentSans',
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (note != null && note!.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  note!.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'InstrumentSans',
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    key: const Key('mark-day-off'),
                    onPressed: onEditDayOff,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: editColor,
                      elevation: 0,
                      minimumSize: const Size(0, 44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: 'InstrumentSans',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text(
                      'Edit MC / Leave',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: OutlinedButton(
                    key: const Key('clock-action'),
                    onPressed: onClockInInstead,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                      backgroundColor: Colors.white.withValues(alpha: 0.16),
                      minimumSize: const Size(0, 44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: 'InstrumentSans',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text(
                      'Clock in instead',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardBentoRow extends StatelessWidget {
  const _DashboardBentoRow({
    required this.palette,
    required this.totalEntries,
    required this.entriesWithFeedback,
    required this.daysPresent,
    required this.daysOff,
    required this.onTapEntries,
    required this.onTapAttendance,
  });

  final _DashboardPalette palette;
  final int totalEntries;
  final int entriesWithFeedback;
  final int daysPresent;
  final int daysOff;
  final VoidCallback onTapEntries;
  final VoidCallback onTapAttendance;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Row(
      children: [
        Expanded(
          child: _BentoStatCard(
            key: const Key('dashboard-bento-entries'),
            palette: p,
            icon: Icons.menu_book_rounded,
            iconBg: p.blueTint,
            iconColor: p.blue,
            value: '$totalEntries',
            unit: totalEntries == 1 ? 'entry' : 'entries',
            caption: entriesWithFeedback > 0
                ? '$entriesWithFeedback reviewed'
                : 'Logbook total',
            captionColor: p.blue,
            onTap: onTapEntries,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _BentoStatCard(
            key: const Key('dashboard-bento-attendance'),
            palette: p,
            icon: Icons.verified_rounded,
            iconBg: p.greenTint,
            iconColor: p.green,
            value: '$daysPresent',
            unit: daysPresent == 1 ? 'day' : 'days',
            caption: daysOff > 0
                ? 'Present · $daysOff off'
                : 'Present this month',
            captionColor: p.green,
            onTap: onTapAttendance,
          ),
        ),
      ],
    );
  }
}

class _BentoStatCard extends StatelessWidget {
  const _BentoStatCard({
    required this.palette,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.value,
    required this.unit,
    required this.caption,
    required this.captionColor,
    required this.onTap,
    super.key,
  });

  final _DashboardPalette palette;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String value;
  final String unit;
  final String caption;
  final Color captionColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.cardBorder),
        boxShadow: p.cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: iconBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, size: 18, color: iconColor),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: p.mute,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        fontFamily: 'Jost',
                        color: p.ink,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        height: 1.0,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        unit,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'InstrumentSans',
                          color: p.mute,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'InstrumentSans',
                    color: captionColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardActivitySection extends StatelessWidget {
  const _DashboardActivitySection({
    required this.palette,
    required this.reducedMotion,
    required this.showRecentActivities,
    required this.deadlines,
    required this.recentEntries,
    required this.onSegmentChanged,
    required this.onTaskToggle,
    required this.onTapDeadline,
    required this.onTapRecent,
  });

  final _DashboardPalette palette;
  final bool reducedMotion;
  final bool showRecentActivities;
  final List<Map<String, dynamic>> deadlines;
  final List<Map<String, dynamic>> recentEntries;
  final ValueChanged<bool> onSegmentChanged;
  final Future<void> Function(int) onTaskToggle;
  final VoidCallback onTapDeadline;
  final VoidCallback onTapRecent;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 42),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: p.surfaceContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _SegmentButton(
                        key: const Key('tab-deadlines'),
                        palette: p,
                        label: 'Deadlines (${deadlines.length})',
                        selected: !showRecentActivities,
                        onTap: () => onSegmentChanged(false),
                      ),
                    ),
                    const SizedBox(width: 3),
                    Expanded(
                      child: _SegmentButton(
                        key: const Key('tab-recent-activity'),
                        palette: p,
                        label: 'Recent activity',
                        selected: showRecentActivities,
                        onTap: () => onSegmentChanged(true),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              key: const Key('dashboard-see-all'),
              onTap: showRecentActivities ? onTapRecent : onTapDeadline,
              borderRadius: BorderRadius.circular(10),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Center(
                    child: Text(
                      'See all',
                      style: TextStyle(
                        fontFamily: 'InstrumentSans',
                        color: p.blue,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 200),
          child: showRecentActivities
              ? _RecentPanel(
                  key: const ValueKey('recent-activities'),
                  palette: p,
                  entries: recentEntries,
                  onTap: onTapRecent,
                )
              : _DeadlinesPanel(
                  key: const ValueKey('deadlines'),
                  palette: p,
                  tasks: deadlines,
                  onToggle: onTaskToggle,
                  onTapRow: onTapDeadline,
                ),
        ),
      ],
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.palette,
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final _DashboardPalette palette;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Material(
      color: selected ? p.card : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      elevation: selected && !p.isDark ? 1 : 0,
      shadowColor: const Color(0x140B1C30),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 38),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'InstrumentSans',
                  color: selected ? p.ink : p.mute,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeadlinesPanel extends StatelessWidget {
  const _DeadlinesPanel({
    required this.palette,
    required this.tasks,
    required this.onToggle,
    required this.onTapRow,
    super.key,
  });

  final _DashboardPalette palette;
  final List<Map<String, dynamic>> tasks;
  final Future<void> Function(int) onToggle;
  final VoidCallback onTapRow;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.cardBorder),
        boxShadow: p.cardShadow,
      ),
      child: tasks.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.task_alt_rounded, color: p.green, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No open deadlines right now.',
                      style: TextStyle(
                        fontFamily: 'InstrumentSans',
                        color: p.mute,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < tasks.length; i++)
                  _DeadlineItemRow(
                    palette: p,
                    task: tasks[i],
                    divider: i != tasks.length - 1,
                    onToggle: onToggle,
                    onTap: onTapRow,
                  ),
              ],
            ),
    );
  }
}

class _DeadlineItemRow extends StatelessWidget {
  const _DeadlineItemRow({
    required this.palette,
    required this.task,
    required this.divider,
    required this.onToggle,
    required this.onTap,
  });

  final _DashboardPalette palette;
  final Map<String, dynamic> task;
  final bool divider;
  final Future<void> Function(int) onToggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final isDone = task['done'] == true;
    final isOverdue = task['overdue'] == true;
    final title = task['title'] as String? ?? 'Task';
    final dueDate = task['due_date'] as String?;
    final subtitle = dueDate != null && dueDate.isNotEmpty
        ? dueDate
        : ((task['assigned'] as bool? ?? false)
              ? 'Assigned by your supervisor'
              : 'No due date');

    return InkWell(
      onTap: onTap,
      borderRadius: divider
          ? BorderRadius.zero
          : const BorderRadius.vertical(bottom: Radius.circular(20)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        decoration: BoxDecoration(
          border: divider
              ? Border(bottom: BorderSide(color: p.line.withValues(alpha: 0.45)))
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isOverdue
                    ? p.redContainer.withValues(alpha: 0.72)
                    : p.blueTint,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                isOverdue ? Icons.warning_amber_rounded : Icons.event_rounded,
                size: 19,
                color: isOverdue ? p.red : p.blue,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'InstrumentSans',
                      color: isDone ? p.mute : p.ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      decoration: isDone ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'InstrumentSans',
                      color: isOverdue ? p.red : p.mute,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            if (isOverdue && !isDone) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: p.redContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Overdue',
                  style: TextStyle(
                    fontFamily: 'InstrumentSans',
                    color: p.onRedContainer,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 2),
            Semantics(
              label: isDone ? 'Mark $title incomplete' : 'Mark $title complete',
              button: true,
              checked: isDone,
              child: InkWell(
                key: ValueKey('deadline-toggle-${task['id']}'),
                onTap: () {
                  final id = task['id'];
                  if (id is int) onToggle(id);
                },
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: isDone ? p.green : Colors.transparent,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDone ? p.green : p.line,
                          width: 1.8,
                        ),
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: isDone ? Colors.white : Colors.transparent,
                      ),
                    ),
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

class _RecentPanel extends StatelessWidget {
  const _RecentPanel({
    required this.palette,
    required this.entries,
    required this.onTap,
    super.key,
  });

  final _DashboardPalette palette;
  final List<Map<String, dynamic>> entries;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.cardBorder),
        boxShadow: p.cardShadow,
      ),
      child: entries.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.menu_book_outlined, color: p.mute, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No logbook entries yet.',
                      style: TextStyle(
                        fontFamily: 'InstrumentSans',
                        color: p.mute,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < entries.length; i++)
                  InkWell(
                    onTap: onTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        border: i != entries.length - 1
                            ? Border(
                                bottom: BorderSide(
                                  color: p.line.withValues(alpha: 0.45),
                                ),
                              )
                            : null,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: p.greenTint,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              Icons.menu_book_rounded,
                              size: 19,
                              color: p.green,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Submitted logbook entry · Week ${entries[i]['week'] ?? ''}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'InstrumentSans',
                                    color: p.ink,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  entries[i]['date'] as String? ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'InstrumentSans',
                                    color: p.mute,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: p.mute,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

String _extractFirstName(String fullName) {
  final parts = fullName.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) return 'Student';
  return parts.first;
}

String _shortTodayDate(DateTime date) {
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
  return '${weekdays[date.weekday - 1]}, ${date.day} ${months[date.month - 1]}';
}

String _dateKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

int _weeksSince(DateTime start, DateTime date) {
  final startMonday = DateTime(
    start.year,
    start.month,
    start.day,
  ).subtract(Duration(days: start.weekday - 1));
  final dateMonday = DateTime(
    date.year,
    date.month,
    date.day,
  ).subtract(Duration(days: date.weekday - 1));
  return dateMonday.difference(startMonday).inDays ~/ 7 + 1;
}

int _fallbackWeekNumber(DateTime date) {
  final firstMonday = date.subtract(Duration(days: date.weekday - 1));
  final yearStart = DateTime(date.year, 1, 1);
  final firstYearMonday = yearStart.subtract(
    Duration(days: yearStart.weekday - 1),
  );
  return firstMonday.difference(firstYearMonday).inDays ~/ 7 + 1;
}

String _formatDuration(Duration duration) {
  final hours = duration.inHours.toString().padLeft(2, '0');
  final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
  final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
  return '$hours:$minutes:$seconds';
}
