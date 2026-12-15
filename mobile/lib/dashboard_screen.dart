import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'models/logbook_plan.dart';

const _bg = Color(0xFFF2F2F7);
const _card = Colors.white;
const _surfaceLow = Color(0xFFF7F7FA);
const _surfaceContainer = Color(0xFFEDEDF2);
const _surfaceHighest = Color(0xFFDCDCE2);
const _ink = Color(0xFF1C1C1E);
const _mute = Color(0xFF636366);
const _line = Color(0xFFC6C6C8);
const _blue = Color(0xFF0058BC);
const _blueContainer = Color(0xFF0070EB);
const _green = Color(0xFF006E28);
const _greenContainer = Color(0xFF6FFB85);
const _purple = Color(0xFF4C4ACA);
const _red = Color(0xFFBA1A1A);
const _redContainer = Color(0xFFFFDAD6);
const _onRedContainer = Color(0xFF93000A);
const _amber = Color(0xFF9E4700);
const _amberContainer = Color(0xFFFFE5CC);

const _depthCard = [
  BoxShadow(color: Color(0x0D0B1C30), blurRadius: 2, offset: Offset(0, 1)),
  BoxShadow(
    color: Color(0x120B1C30),
    blurRadius: 24,
    spreadRadius: -6,
    offset: Offset(0, 10),
  ),
];

const _depthFloat = [
  BoxShadow(color: Color(0x0F0B1C30), blurRadius: 4, offset: Offset(0, 2)),
  BoxShadow(
    color: Color(0x1C0B1C30),
    blurRadius: 34,
    spreadRadius: -8,
    offset: Offset(0, 16),
  ),
];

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
    this.onCreateAi,
    super.key,
  });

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

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _workMode = 'Workplace';
  bool _modeMenuOpen = false;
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
        oldWidget.attendance?['check_in'] != widget.attendance?['check_in']) {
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

  void _syncShiftTimer() {
    _shiftTimer?.cancel();
    if (!widget.clockedIn) {
      _elapsed = Duration.zero;
      return;
    }

    _elapsed = _computeElapsed(widget.attendance?['check_in'] as String?);
    _shiftTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _elapsed = _computeElapsed(widget.attendance?['check_in'] as String?);
      });
    });
  }

  Duration _computeElapsed(String? checkInRaw) {
    if (checkInRaw == null || checkInRaw.trim().isEmpty) {
      return _elapsed + const Duration(seconds: 1);
    }
    final now = DateTime.now();
    final parsedFull = DateTime.tryParse(checkInRaw.trim());
    if (parsedFull != null) {
      final diff = now.difference(parsedFull);
      return diff.isNegative ? Duration.zero : diff;
    }

    final match = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?')
        .firstMatch(checkInRaw.trim());
    if (match != null) {
      final hour = int.tryParse(match.group(1) ?? '') ?? 0;
      final minute = int.tryParse(match.group(2) ?? '') ?? 0;
      final second = int.tryParse(match.group(3) ?? '') ?? 0;
      final start = DateTime(
        now.year,
        now.month,
        now.day,
        hour,
        minute,
        second,
      );
      final diff = now.difference(start);
      return diff.isNegative ? Duration.zero : diff;
    }

    return _elapsed + const Duration(seconds: 1);
  }

  LogbookWeek? _currentWeek() {
    final weeks = widget.plan?.weeks ?? const <LogbookWeek>[];
    if (weeks.isEmpty) return null;
    for (final week in weeks) {
      if (week.isCurrent) return week;
    }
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
    final currentWeek = _currentWeek();
    final currentWeekNumber =
        currentWeek?.number ?? _fallbackWeekNumber(DateTime.now());
    final totalWeeks = widget.plan?.totalWeeks ?? 0;
    final loggedDays = currentWeek?.done ?? 0;
    final requiredDays = currentWeek != null && currentWeek.required > 0
        ? currentWeek.required
        : (widget.plan?.workingDays.isNotEmpty == true
              ? widget.plan!.workingDays.length
              : 5);
    final openTasks = (widget.stats['open_tasks'] as num? ?? 0).toInt();
    final overdueTasks = (widget.stats['overdue_tasks'] as num? ?? 0).toInt();
    final unreadMessages = (widget.stats['unread_messages'] as num? ?? 0)
        .toInt();
    final totalEntries = (widget.stats['logbooks'] as num? ?? 0).toInt();
    final daysPresent = (widget.stats['days_present'] as num? ?? 0).toInt();
    final briefRemaining = widget.deadlines
        .where((task) => task['done'] != true)
        .length;

    return Stack(
      children: [
        ListView(
          key: const PageStorageKey('home'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 128),
          children: [
            _StitchHeroCard(
              weekNumber: currentWeekNumber,
              totalWeeks: totalWeeks,
              loggedDays: loggedDays,
              requiredDays: requiredDays,
              todayLogged: _hasTodayEntry(),
              onWriteEntry: widget.onCreate,
              onAiDraft: widget.onCreateAi ?? widget.onCreate,
            ),
            const SizedBox(height: 12),
            _StitchShiftCard(
              clockedIn: widget.clockedIn,
              attendance: widget.attendance,
              workMode: _workMode,
              menuOpen: _modeMenuOpen,
              elapsed: _elapsed,
              onToggleMenu: () =>
                  setState(() => _modeMenuOpen = !_modeMenuOpen),
              onSelectMode: (mode) => setState(() {
                _workMode = mode;
                _modeMenuOpen = false;
              }),
              onClockAction: () {
                setState(() => _modeMenuOpen = false);
                widget.onClockChange(!widget.clockedIn, workMode: _workMode);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(
                        widget.clockedIn
                            ? 'Saving clock-out…'
                            : 'Saving clock-in…',
                      ),
                      behavior: SnackBarBehavior.floating,
                      duration: const Duration(seconds: 2),
                    ),
                  );
              },
              onOpenLeave: () {
                setState(() => _modeMenuOpen = false);
                widget.onLeave();
              },
            ),
            const SizedBox(height: 14),
            _StitchMetricsRow(
              openTasks: openTasks > 0 ? openTasks : briefRemaining,
              overdueTasks: overdueTasks,
              unreadMessages: unreadMessages,
              totalEntries: totalEntries,
              daysPresent: daysPresent,
              onTapTasks: () => setState(() => _showRecentActivities = false),
              onTapMessages: widget.onOpenChat,
              onTapEntries: widget.onViewEntries,
              onTapPresent: widget.onViewAttendance,
            ),
            const SizedBox(height: 14),
            _StitchActivitySection(
              showRecentActivities: _showRecentActivities,
              deadlines: widget.deadlines,
              recentEntries: widget.recentEntries,
              onSegmentChanged: (recent) =>
                  setState(() => _showRecentActivities = recent),
              onTaskToggle: widget.onTaskToggle,
              onTapDeadline: widget.onViewCalendar,
              onTapRecent: widget.onViewEntries,
            ),
          ],
        ),
      ],
    );
  }
}

class _StitchHeroCard extends StatelessWidget {
  const _StitchHeroCard({
    required this.weekNumber,
    required this.totalWeeks,
    required this.loggedDays,
    required this.requiredDays,
    required this.todayLogged,
    required this.onWriteEntry,
    required this.onAiDraft,
  });

  final int weekNumber;
  final int totalWeeks;
  final int loggedDays;
  final int requiredDays;
  final bool todayLogged;
  final VoidCallback onWriteEntry;
  final VoidCallback onAiDraft;

  @override
  Widget build(BuildContext context) {
    final ringProgress = totalWeeks > 0
        ? (weekNumber / totalWeeks).clamp(0.0, 1.0)
        : (requiredDays > 0
              ? (loggedDays / requiredDays).clamp(0.0, 1.0)
              : 0.0);
    final ringLabel = totalWeeks > 0
        ? '$weekNumber/$totalWeeks'
        : '$loggedDays/$requiredDays';

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_blue, _blueContainer],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        boxShadow: _depthCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Week $weekNumber · Current week',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      todayLogged
                          ? "Today's logbook saved!"
                          : "Today's logbook is open",
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'Jost',
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$loggedDays of $requiredDays working days logged',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 48,
                height: 48,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(48, 48),
                      painter: _ProgressRingPainter(progress: ringProgress),
                    ),
                    Text(
                      ringLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'SourceCodePro',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: onWriteEntry,
            borderRadius: BorderRadius.circular(12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _SnapshotPreviewTile(
                  icon: Icons.schedule_rounded,
                  accent: Color(0xFF6FFB85),
                ),
                const SizedBox(width: 6),
                const _SnapshotPreviewTile(
                  icon: Icons.calendar_month_rounded,
                  accent: Color(0xFFADC6FF),
                ),
                const SizedBox(width: 6),
                const _SnapshotPreviewTile(
                  icon: Icons.menu_book_rounded,
                  accent: Color(0xFFC2C1FF),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x59001435),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    '3 ready',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('dashboard-new-entry'),
                  onPressed: onWriteEntry,
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text(
                    'Write entry',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: _blue,
                    elevation: 0,
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13,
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
                    'AI Draft',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0x59001435),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13,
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

class _SnapshotPreviewTile extends StatelessWidget {
  const _SnapshotPreviewTile({required this.icon, required this.accent});

  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
      ),
      child: Icon(icon, size: 17, color: accent),
    );
  }
}

class _ProgressRingPainter extends CustomPainter {
  const _ProgressRingPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 4.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final sweep = (progress.clamp(0.05, 1.0)) * 2 * math.pi;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweep,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ProgressRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _StitchShiftCard extends StatelessWidget {
  const _StitchShiftCard({
    required this.clockedIn,
    required this.attendance,
    required this.workMode,
    required this.menuOpen,
    required this.elapsed,
    required this.onToggleMenu,
    required this.onSelectMode,
    required this.onClockAction,
    required this.onOpenLeave,
  });

  final bool clockedIn;
  final Map<String, dynamic>? attendance;
  final String workMode;
  final bool menuOpen;
  final Duration elapsed;
  final VoidCallback onToggleMenu;
  final ValueChanged<String> onSelectMode;
  final VoidCallback onClockAction;
  final VoidCallback onOpenLeave;

  @override
  Widget build(BuildContext context) {
    final statusRaw = (attendance?['status'] as String? ?? '').toLowerCase();
    final dayOffType = (attendance?['day_off_type'] as String? ?? '').trim();
    final isDayOff =
        !clockedIn && (statusRaw == 'leave' || dayOffType.isNotEmpty);

    if (isDayOff) {
      return _DayOffShiftCard(
        dayOffType: dayOffType.isEmpty ? 'Leave' : dayOffType,
        note: attendance?['note'] as String?,
        onEditDayOff: onOpenLeave,
        onClockInInstead: onClockAction,
      );
    }

    final checkIn = attendance?['check_in'] as String?;
    final checkOut = attendance?['check_out'] as String?;
    final worked = attendance?['worked'] as String?;
    final subtitle = clockedIn
        ? (checkIn != null && checkIn.isNotEmpty
              ? 'Clocked in · $checkIn'
              : 'Clocked in · Shift active')
        : (checkOut != null && checkOut.isNotEmpty
              ? 'Shift completed${worked != null && worked.isNotEmpty ? ' · $worked' : ''}'
              : 'Not clocked in · Malaysia time');

    final timerText = clockedIn ? _formatDuration(elapsed) : '00:00:00';
    final isWfh = workMode.toLowerCase() == 'home';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: clockedIn ? null : _card,
        gradient: clockedIn
            ? const LinearGradient(
                colors: [_green, _blue],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: clockedIn
              ? Colors.white.withValues(alpha: 0.25)
              : _line.withValues(alpha: 0.65),
        ),
        boxShadow: _depthCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _ShiftStatusDot(active: clockedIn),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Today's shift",
                      style: TextStyle(
                        color: clockedIn ? Colors.white : _ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: clockedIn
                            ? Colors.white.withValues(alpha: 0.9)
                            : _mute,
                        fontSize: 12,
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
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: clockedIn
                      ? Colors.white.withValues(alpha: 0.2)
                      : _surfaceLow,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  timerText,
                  style: TextStyle(
                    color: clockedIn ? Colors.white : _ink,
                    fontFamily: 'SourceCodePro',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Material(
            color: clockedIn
                ? Colors.black.withValues(alpha: 0.16)
                : _surfaceLow,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: const Key('shift-mode-dropdown'),
              onTap: onToggleMenu,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: clockedIn
                        ? Colors.white.withValues(alpha: 0.2)
                        : _line.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: clockedIn
                            ? Colors.white.withValues(alpha: 0.2)
                            : _surfaceContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        isWfh ? Icons.home_rounded : Icons.apartment_rounded,
                        size: 15,
                        color: clockedIn ? Colors.white : _blue,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isWfh ? 'WFH' : 'Workplace',
                        style: TextStyle(
                          color: clockedIn ? Colors.white : _ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      menuOpen
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: clockedIn
                          ? Colors.white.withValues(alpha: 0.85)
                          : _mute,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (menuOpen) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _line.withValues(alpha: 0.65)),
                boxShadow: _depthFloat,
              ),
              child: Column(
                children: [
                  _ModeOptionRow(
                    icon: Icons.apartment_rounded,
                    label: 'Workplace',
                    selected: !isWfh,
                    onTap: () => onSelectMode('Workplace'),
                  ),
                  const SizedBox(height: 4),
                  _ModeOptionRow(
                    icon: Icons.home_rounded,
                    label: 'WFH',
                    selected: isWfh,
                    onTap: () => onSelectMode('Home'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Divider(
                      height: 1,
                      color: _line.withValues(alpha: 0.4),
                    ),
                  ),
                  Material(
                    color: _redContainer.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      key: const Key('mark-day-off'),
                      onTap: onOpenLeave,
                      borderRadius: BorderRadius.circular(10),
                      child: const SizedBox(
                        height: 36,
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            children: [
                              Icon(
                                Icons.event_busy_rounded,
                                size: 16,
                                color: _red,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'MC / Leave',
                                  style: TextStyle(
                                    color: _onRedContainer,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: _red,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('clock-action'),
              onPressed: onClockAction,
              icon: Icon(
                clockedIn ? Icons.logout_rounded : Icons.login_rounded,
                size: 19,
              ),
              label: Text(clockedIn ? 'Clock out' : 'Clock in now'),
              style: FilledButton.styleFrom(
                backgroundColor: clockedIn ? Colors.white : _green,
                foregroundColor: clockedIn ? _red : Colors.white,
                elevation: 0,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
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

class _ShiftStatusDot extends StatelessWidget {
  const _ShiftStatusDot({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final dotColor = active ? Colors.white : _amber;
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: dotColor.withValues(alpha: 0.18),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
      ),
    );
  }
}

class _ModeOptionRow extends StatelessWidget {
  const _ModeOptionRow({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _surfaceContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 36,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Icon(icon, size: 16, color: selected ? _blue : _ink),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected ? _blue : _ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (selected)
                  const Icon(Icons.check_rounded, size: 16, color: _blue),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DayOffShiftCard extends StatelessWidget {
  const _DayOffShiftCard({
    required this.dayOffType,
    required this.note,
    required this.onEditDayOff,
    required this.onClockInInstead,
  });

  final String dayOffType;
  final String? note;
  final VoidCallback onEditDayOff;
  final VoidCallback onClockInInstead;

  @override
  Widget build(BuildContext context) {
    final lower = dayOffType.toLowerCase();
    final isMc = lower.contains('mc') || lower.contains('medical');
    final isHoliday = lower.contains('holiday');
    final gradientColors = isMc
        ? const [Color(0xFFBA1A1A), Color(0xFF93000A)]
        : isHoliday
        ? const [_green, _blue]
        : const [_blue, _blueContainer];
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
        ? _red
        : isHoliday
        ? _green
        : _blue;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: _depthCard,
      ),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(18),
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
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'No need to clock in today.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 12,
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
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  note!.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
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
                      minimumSize: const Size(0, 40),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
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
                        color: Colors.white.withValues(alpha: 0.3),
                      ),
                      backgroundColor: Colors.white.withValues(alpha: 0.15),
                      minimumSize: const Size(0, 40),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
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

class _StitchMetricsRow extends StatelessWidget {
  const _StitchMetricsRow({
    required this.openTasks,
    required this.overdueTasks,
    required this.unreadMessages,
    required this.totalEntries,
    required this.daysPresent,
    required this.onTapTasks,
    required this.onTapMessages,
    required this.onTapEntries,
    required this.onTapPresent,
  });

  final int openTasks;
  final int overdueTasks;
  final int unreadMessages;
  final int totalEntries;
  final int daysPresent;
  final VoidCallback onTapTasks;
  final VoidCallback onTapMessages;
  final VoidCallback onTapEntries;
  final VoidCallback onTapPresent;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _MetricIconTile(
            icon: Icons.checklist_rounded,
            gradientColors: const [Color(0xFFFFE5CC), Color(0xFFFFD1A6)],
            iconColor: _amber,
            value: '$openTasks',
            label: 'Open task',
            badge: overdueTasks > 0 ? '$overdueTasks!' : null,
            badgeColor: _red,
            onTap: onTapTasks,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MetricIconTile(
            icon: Icons.mark_chat_unread_rounded,
            gradientColors: const [Color(0xFFE5F0FF), Color(0xFFD0E3FF)],
            iconColor: _blue,
            value: '$unreadMessages',
            label: 'Messages',
            badge: unreadMessages > 0 ? '$unreadMessages new' : null,
            badgeColor: _blue,
            onTap: onTapMessages,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MetricIconTile(
            icon: Icons.menu_book_rounded,
            gradientColors: const [Color(0xFFECEBFF), Color(0xFFDAD8FF)],
            iconColor: _purple,
            value: '$totalEntries',
            label: 'Entries',
            onTap: onTapEntries,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MetricIconTile(
            icon: Icons.verified_rounded,
            gradientColors: const [Color(0xFFDFF6EE), Color(0xFFBDF0D8)],
            iconColor: _green,
            value: '$daysPresent ${daysPresent == 1 ? 'day' : 'days'}',
            label: 'Present',
            onTap: onTapPresent,
          ),
        ),
      ],
    );
  }
}

class _MetricIconTile extends StatelessWidget {
  const _MetricIconTile({
    required this.icon,
    required this.gradientColors,
    required this.iconColor,
    required this.value,
    required this.label,
    required this.onTap,
    this.badge,
    this.badgeColor,
  });

  final IconData icon;
  final List<Color> gradientColors;
  final Color iconColor;
  final String value;
  final String label;
  final VoidCallback onTap;
  final String? badge;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Column(
        children: [
          SizedBox(
            width: 64,
            height: 64,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: _line.withValues(alpha: 0.6)),
                    boxShadow: _depthCard,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: gradientColors,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, size: 26, color: iconColor),
                  ),
                ),
                if (badge != null)
                  Positioned(
                    top: -6,
                    right: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor ?? _blue,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _bg, width: 2),
                      ),
                      child: Text(
                        badge!,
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
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _ink,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _mute,
              fontSize: 12,
              fontWeight: FontWeight.w500,
              height: 1.15,
            ),
          ),
        ],
      ),
    );
  }
}

class _StitchActivitySection extends StatelessWidget {
  const _StitchActivitySection({
    required this.showRecentActivities,
    required this.deadlines,
    required this.recentEntries,
    required this.onSegmentChanged,
    required this.onTaskToggle,
    required this.onTapDeadline,
    required this.onTapRecent,
  });

  final bool showRecentActivities;
  final List<Map<String, dynamic>> deadlines;
  final List<Map<String, dynamic>> recentEntries;
  final ValueChanged<bool> onSegmentChanged;
  final Future<void> Function(int) onTaskToggle;
  final VoidCallback onTapDeadline;
  final VoidCallback onTapRecent;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: _SegmentButton(
                  key: const Key('tab-deadlines'),
                  label: 'Deadlines (${deadlines.length})',
                  selected: !showRecentActivities,
                  onTap: () => onSegmentChanged(false),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _SegmentButton(
                  key: const Key('tab-recent-activity'),
                  label: 'Recent activity',
                  selected: showRecentActivities,
                  onTap: () => onSegmentChanged(true),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: showRecentActivities
              ? _RecentPanel(
                  key: const ValueKey('recent-activities'),
                  entries: recentEntries,
                  onTap: onTapRecent,
                )
              : _DeadlinesPanel(
                  key: const ValueKey('deadlines'),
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
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _card : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      elevation: selected ? 1 : 0,
      shadowColor: const Color(0x140B1C30),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 36,
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? _ink : _mute,
                fontSize: 13,
                fontWeight: FontWeight.w600,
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
    required this.tasks,
    required this.onToggle,
    required this.onTapRow,
    super.key,
  });

  final List<Map<String, dynamic>> tasks;
  final Future<void> Function(int) onToggle;
  final VoidCallback onTapRow;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _line.withValues(alpha: 0.7)),
        boxShadow: _depthCard,
      ),
      child: tasks.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.task_alt_rounded, color: _green, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No open deadlines right now.',
                      style: TextStyle(color: _mute, fontSize: 13),
                    ),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < tasks.length; i++)
                  _DeadlineItemRow(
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
    required this.task,
    required this.divider,
    required this.onToggle,
    required this.onTap,
  });

  final Map<String, dynamic> task;
  final bool divider;
  final Future<void> Function(int) onToggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDone = task['done'] == true;
    final isOverdue = task['overdue'] == true;
    final title = task['title'] as String? ?? 'Task';
    final dueDate = task['due_date'] as String?;
    final subtitle = dueDate != null && dueDate.isNotEmpty
        ? (isOverdue ? '$dueDate · Overdue' : dueDate)
        : ((task['assigned'] as bool? ?? false)
              ? 'Assigned by your supervisor'
              : 'No due date');

    return InkWell(
      onTap: onTap,
      borderRadius: divider
          ? BorderRadius.zero
          : const BorderRadius.vertical(bottom: Radius.circular(22)),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: divider
              ? Border(bottom: BorderSide(color: _line.withValues(alpha: 0.5)))
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isOverdue
                    ? _redContainer.withValues(alpha: 0.55)
                    : const Color(0xFFEAF2FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _line.withValues(alpha: 0.5)),
              ),
              child: Icon(
                isOverdue ? Icons.warning_amber_rounded : Icons.event_rounded,
                size: 20,
                color: isOverdue ? _red : _blue,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isDone ? _mute : _ink,
                      fontSize: 14,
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
                      color: isOverdue ? _red : _blue,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: () {
                final id = task['id'];
                if (id is int) onToggle(id);
              },
              customBorder: const CircleBorder(),
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: isDone ? _green : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDone ? _green : _line,
                    width: 1.8,
                  ),
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: isDone ? Colors.white : Colors.transparent,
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
  const _RecentPanel({required this.entries, required this.onTap, super.key});

  final List<Map<String, dynamic>> entries;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _line.withValues(alpha: 0.7)),
        boxShadow: _depthCard,
      ),
      child: entries.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.menu_book_outlined, color: _mute, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No logbook entries yet.',
                      style: TextStyle(color: _mute, fontSize: 13),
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
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        border: i != entries.length - 1
                            ? Border(
                                bottom: BorderSide(
                                  color: _line.withValues(alpha: 0.5),
                                ),
                              )
                            : null,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: const Color(0xFFDFF6EE),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _line.withValues(alpha: 0.5),
                              ),
                            ),
                            child: const Icon(
                              Icons.menu_book_rounded,
                              size: 20,
                              color: _green,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Submitted logbook entry · Week ${entries[i]['week'] ?? ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _ink,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  entries[i]['date'] as String? ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _mute,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: _mute,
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

class _StitchDailyBriefSheet extends StatefulWidget {
  const _StitchDailyBriefSheet({
    required this.tasks,
    required this.onToggle,
    required this.onOpenLogbook,
    required this.onOpenCalendar,
  });

  final List<Map<String, dynamic>> tasks;
  final Future<void> Function(int) onToggle;
  final VoidCallback onOpenLogbook;
  final VoidCallback onOpenCalendar;

  @override
  State<_StitchDailyBriefSheet> createState() => _StitchDailyBriefSheetState();
}

class _StitchDailyBriefSheetState extends State<_StitchDailyBriefSheet> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final total = widget.tasks.length;
    final doneCount = widget.tasks.where((t) => t['done'] == true).length;
    final remaining = total - doneCount;
    final overdueCount = widget.tasks
        .where((t) => t['done'] != true && t['overdue'] == true)
        .length;
    final progress = total == 0 ? 1.0 : doneCount / total;

    final filtered = widget.tasks.where((task) {
      return switch (_filter) {
        'overdue' => task['done'] != true && task['overdue'] == true,
        'done' => task['done'] == true,
        _ => true,
      };
    }).toList();

    return FractionallySizedBox(
      heightFactor: 0.78,
      child: Container(
        decoration: const BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_blue, _blueContainer],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Row(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.checklist_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        if (remaining > 0)
                          Positioned(
                            top: -4,
                            right: -4,
                            child: Container(
                              constraints: const BoxConstraints(
                                minWidth: 18,
                                minHeight: 18,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              decoration: const BoxDecoration(
                                color: _red,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '$remaining',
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
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'YOUR DAILY BRIEF',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.7,
                            ),
                          ),
                          const Text(
                            'Tasks to complete',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            remaining == 0
                                ? 'All caught up · 0 remaining'
                                : '$remaining remaining · $overdueCount overdue',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.88),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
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
                        '$doneCount / $total done',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Close daily brief',
                      onPressed: () => Navigator.pop(context),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.16),
                        foregroundColor: Colors.white,
                        fixedSize: const Size(32, 32),
                      ),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                decoration: BoxDecoration(
                  color: _surfaceLow,
                  border: Border(
                    bottom: BorderSide(color: _line.withValues(alpha: 0.5)),
                  ),
                ),
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        backgroundColor: _surfaceHighest,
                        valueColor: const AlwaysStoppedAnimation<Color>(_green),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _BriefFilterChip(
                            label: 'All ($total)',
                            selected: _filter == 'all',
                            onTap: () => setState(() => _filter = 'all'),
                          ),
                          const SizedBox(width: 6),
                          _BriefFilterChip(
                            label: 'Overdue ($overdueCount)',
                            selected: _filter == 'overdue',
                            onTap: () => setState(() => _filter = 'overdue'),
                          ),
                          const SizedBox(width: 6),
                          _BriefFilterChip(
                            label: 'Completed ($doneCount)',
                            selected: _filter == 'done',
                            onTap: () => setState(() => _filter = 'done'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: _greenContainer.withValues(alpha: 0.5),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.task_alt_rounded,
                                  color: _green,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'All daily tasks completed',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'You’re caught up for today.',
                                style: TextStyle(color: _mute, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final task = filtered[index];
                          final isDone = task['done'] == true;
                          final isOverdue = task['overdue'] == true;
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDone ? _surfaceLow : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isOverdue && !isDone
                                    ? _red.withValues(alpha: 0.35)
                                    : _line.withValues(alpha: 0.6),
                              ),
                            ),
                            child: Row(
                              children: [
                                InkWell(
                                  onTap: () {
                                    final id = task['id'];
                                    if (id is int) widget.onToggle(id);
                                  },
                                  customBorder: const CircleBorder(),
                                  child: Container(
                                    width: 24,
                                    height: 24,
                                    decoration: BoxDecoration(
                                      color: isDone
                                          ? _green
                                          : Colors.transparent,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: isDone ? _green : _line,
                                        width: 1.8,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.check_rounded,
                                      size: 15,
                                      color: isDone
                                          ? Colors.white
                                          : Colors.transparent,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        task['title'] as String? ?? 'Task',
                                        style: TextStyle(
                                          color: isDone ? _mute : _ink,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          decoration: isDone
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        (task['due_date'] as String?) ??
                                            'No due date',
                                        style: TextStyle(
                                          color: isOverdue && !isDone
                                              ? _red
                                              : _mute,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isOverdue && !isDone)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _amberContainer,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Text(
                                      'Overdue',
                                      style: TextStyle(
                                        color: _amber,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _surfaceLow,
                  border: Border(
                    top: BorderSide(color: _line.withValues(alpha: 0.5)),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: TextButton(
                        onPressed: widget.onOpenCalendar,
                        child: const Text(
                          'View Calendar',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: TextButton.icon(
                        onPressed: widget.onOpenLogbook,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                        label: const Text(
                          'Open Logbook',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BriefFilterChip extends StatelessWidget {
  const _BriefFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _blue : Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: selected
                ? null
                : Border.all(color: _line.withValues(alpha: 0.65)),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : _mute,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

String _dateKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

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
