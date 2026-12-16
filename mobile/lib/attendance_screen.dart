import 'dart:async';

import 'package:flutter/material.dart';

import 'services/clock_in_location.dart';
import 'widgets/apple_motion.dart';

const _card = Colors.white;
const _surfaceLow = Color(0xFFF7F7FA);
const _surfaceContainer = Color(0xFFEDEDF2);
const _ink = Color(0xFF1C1C1E);
const _mute = Color(0xFF636366);
const _line = Color(0xFFC6C6C8);
const _blue = Color(0xFF0058BC);
const _blueContainer = Color(0xFF0070EB);
const _green = Color(0xFF006E28);
const _greenContainer = Color(0xFFDDFBE5);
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

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({
    required this.data,
    required this.clockedIn,
    required this.onClockChange,
    required this.onWeekChange,
    required this.onRefresh,
    this.onOpenLeave,
    this.activationEpoch = 0,
    super.key,
  });

  final Map<String, dynamic> data;
  final bool clockedIn;
  final Future<void> Function(bool, {String workMode}) onClockChange;
  final Future<void> Function(String) onWeekChange;
  final Future<void> Function() onRefresh;
  final Future<void> Function({DateTime? initialDate, String? initialType})?
  onOpenLeave;
  final int activationEpoch;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  String _workMode = 'Workplace';
  String _filter = 'All';
  String? _expandedDate;
  Timer? _shiftTimer;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _syncWorkModeFromToday();
    _syncShiftTimer();
  }

  @override
  void didUpdateWidget(covariant AttendanceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data['today'] != widget.data['today']) {
      _syncWorkModeFromToday();
    }
    final oldCheckIn = (oldWidget.data['today'] as Map?)?['check_in'];
    final newCheckIn = (widget.data['today'] as Map?)?['check_in'];
    final oldCheckInIso = (oldWidget.data['today'] as Map?)?['check_in_iso'];
    final newCheckInIso = (widget.data['today'] as Map?)?['check_in_iso'];
    if (oldWidget.clockedIn != widget.clockedIn ||
        oldCheckIn != newCheckIn ||
        oldCheckInIso != newCheckInIso) {
      _syncShiftTimer();
    }
  }

  @override
  void dispose() {
    _shiftTimer?.cancel();
    super.dispose();
  }

  Map<String, dynamic>? get _todayRecord {
    final today = widget.data['today'];
    if (today is Map) return Map<String, dynamic>.from(today);
    return null;
  }

  void _syncWorkModeFromToday() {
    final mode = (_todayRecord?['work_mode'] as String? ?? '').trim();
    if (mode.toLowerCase() == 'home' || mode.toLowerCase() == 'wfh') {
      _workMode = 'Home';
    } else if (mode.toLowerCase() == 'workplace') {
      _workMode = 'Workplace';
    }
  }

  bool get _hasCheckIn =>
      (_todayRecord?['check_in'] as String? ?? '').trim().isNotEmpty ||
      (_todayRecord?['check_in_iso'] as String? ?? '').trim().isNotEmpty;

  bool get _hasCheckOut =>
      (_todayRecord?['check_out'] as String? ?? '').trim().isNotEmpty ||
      (_todayRecord?['check_out_iso'] as String? ?? '').trim().isNotEmpty;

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
    checkInIso: _todayRecord?['check_in_iso'] as String?,
    checkInRaw: _todayRecord?['check_in'] as String?,
    currentElapsed: _elapsed,
  );

  Future<void> _openLeaveSheet({DateTime? date, String? type}) async {
    if (widget.onOpenLeave != null) {
      await widget.onOpenLeave!(initialDate: date, initialType: type);
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Day-off request form can be opened from the dashboard.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final summary = Map<String, dynamic>.from(
      widget.data['summary'] as Map? ?? const {},
    );
    final records = widget.data['records'] as List<dynamic>? ?? const [];
    final weekOptions = (widget.data['week_options'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((option) => Map<String, dynamic>.from(option))
        .toList();
    final selectedWeek = widget.data['selected_week'] as String?;
    final weekValue =
        weekOptions.any((option) => option['value'] == selectedWeek)
        ? selectedWeek
        : weekOptions.isEmpty
        ? null
        : weekOptions.first['value'] as String?;
    final todayRecord = _todayRecord;

    final filteredRecords = records.where((item) {
      final record = Map<String, dynamic>.from(item as Map);
      final status = (record['status'] as String? ?? '').toLowerCase();
      return switch (_filter) {
        'Present' => status == 'present' || status == 'pending',
        'Missed' =>
          status == 'missed' || status == 'missing' || status == 'absent',
        'Leave' => status == 'leave',
        _ => true,
      };
    }).toList();

    final presentCount =
        ((summary['month_present'] ?? summary['present']) as num? ?? 0).toInt();
    final leaveCount =
        ((summary['month_leave'] ?? summary['days_off']) as num? ?? 0).toInt();
    final missedCount =
        ((summary['month_missing'] ?? summary['missing']) as num? ?? 0).toInt();
    final baseMinutes = (summary['month_minutes'] as num? ?? 0).toInt();
    final totalMinutes = widget.clockedIn && todayRecord?['check_out'] == null
        ? baseMinutes + _elapsed.inMinutes
        : baseMinutes;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      color: _blue,
      child: ListView(
        key: const PageStorageKey('attendance'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 132),
        children: [
          AppleChoreographedItem(
            activationEpoch: widget.activationEpoch,
            order: 0,
            child: _AttendanceHeroCard(
              todayRecord: todayRecord,
              clockedIn: widget.clockedIn,
              workMode: _workMode,
              elapsed: _elapsed,
              onSelectMode: (mode) => setState(() => _workMode = mode),
              onOpenLeave: () =>
                  _openLeaveSheet(date: DateTime.now(), type: 'MC'),
              onClockAction: () {
                final clockingOut = widget.clockedIn;
                widget.onClockChange(!clockingOut, workMode: _workMode);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(
                        clockingOut ? 'Saving clock-out…' : 'Saving clock-in…',
                      ),
                      behavior: SnackBarBehavior.floating,
                      duration: const Duration(seconds: 2),
                    ),
                  );
              },
            ),
          ),
          const SizedBox(height: 14),
          AppleChoreographedItem(
            activationEpoch: widget.activationEpoch,
            order: 1,
            child: _AttendanceKpiGrid(
              presentCount: presentCount,
              totalMinutes: totalMinutes,
              leaveCount: leaveCount,
              missedCount: missedCount,
            ),
          ),
          const SizedBox(height: 16),
          AppleChoreographedItem(
            activationEpoch: widget.activationEpoch,
            order: 2,
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Attendance log',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${filteredRecords.length} ${filteredRecords.length == 1 ? 'record' : 'records'}',
                  style: const TextStyle(
                    color: _mute,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (weekOptions.isNotEmpty) ...[
            Row(
              children: [
                const Text(
                  'Period',
                  style: TextStyle(
                    color: _mute,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButton<String>(
                    key: const Key('attendance-week-filter'),
                    value: weekValue,
                    isExpanded: true,
                    underline: const SizedBox.shrink(),
                    items: weekOptions.map((option) {
                      final value = option['value'] as String;
                      return DropdownMenuItem(
                        value: value,
                        child: Text(
                          option['label'] as String? ?? value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) widget.onWeekChange(value);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: 4,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                const filters = ['All', 'Present', 'Missed', 'Leave'];
                final filter = filters[index];
                return _AttendanceFilterChip(
                  key: Key('attendance-filter-$filter'),
                  label: filter,
                  selected: _filter == filter,
                  onTap: () => setState(() => _filter = filter),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          if (filteredRecords.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              decoration: BoxDecoration(
                color: _surfaceLow,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _line.withValues(alpha: 0.5)),
              ),
              child: const Text(
                'No attendance records for this period.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _mute, fontSize: 13),
              ),
            )
          else
            for (var index = 0; index < filteredRecords.length; index++) ...[
              Builder(
                builder: (context) {
                  final record = Map<String, dynamic>.from(
                    filteredRecords[index] as Map,
                  );
                  final dateStr = record['date'] as String? ?? 'Unknown date';
                  final expanded = _expandedDate == dateStr;
                  return _AttendanceRecordCard(
                    record: record,
                    expanded: expanded,
                    onTapMissed: () {
                      setState(() {
                        _expandedDate = expanded ? null : dateStr;
                      });
                    },
                    onSubmitCorrection: (type) {
                      setState(() => _expandedDate = null);
                      _openLeaveSheet(
                        date: _parseDate(dateStr) ?? DateTime.now(),
                        type: type,
                      );
                    },
                  );
                },
              ),
              if (index != filteredRecords.length - 1)
                const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

class _AttendanceHeroCard extends StatelessWidget {
  const _AttendanceHeroCard({
    required this.todayRecord,
    required this.clockedIn,
    required this.workMode,
    required this.elapsed,
    required this.onSelectMode,
    required this.onOpenLeave,
    required this.onClockAction,
  });

  final Map<String, dynamic>? todayRecord;
  final bool clockedIn;
  final String workMode;
  final Duration elapsed;
  final ValueChanged<String> onSelectMode;
  final VoidCallback onOpenLeave;
  final VoidCallback onClockAction;

  @override
  Widget build(BuildContext context) {
    final statusRaw = (todayRecord?['status'] as String? ?? '').toLowerCase();
    final dayOffType = (todayRecord?['day_off_type'] as String? ?? '').trim();
    final checkIn = (todayRecord?['check_in'] as String? ?? '').trim();
    final checkInIso = (todayRecord?['check_in_iso'] as String? ?? '').trim();
    final checkOut = (todayRecord?['check_out'] as String? ?? '').trim();
    final checkOutIso = (todayRecord?['check_out_iso'] as String? ?? '').trim();
    final hasIn = checkIn.isNotEmpty || checkInIso.isNotEmpty;
    final hasOut = checkOut.isNotEmpty || checkOutIso.isNotEmpty;
    final isActive = clockedIn || (hasIn && !hasOut);
    final isCompleted = !isActive && hasIn && hasOut;
    final isDayOff =
        !isActive && !isCompleted && (statusRaw == 'leave' || dayOffType.isNotEmpty);

    final isMc = dayOffType.toUpperCase() == 'MC';
    final isPublicHoliday = dayOffType.toLowerCase() == 'public holiday';
    final isGreenHero = !isDayOff && (isActive || isCompleted);

    final gradientColors = isDayOff
        ? (isMc
              ? const [_red, _amber]
              : isPublicHoliday
              ? const [_blue, _blue]
              : const [_blue, _blueContainer])
        : isCompleted
        ? const [Color(0xFF005A2B), Color(0xFF007A33), Color(0xFF16A34A)]
        : isActive
        ? const [Color(0xFF006E28), Color(0xFF129A49)]
        : const [_blue, _blue, _green];
    final heroSubColor = isGreenHero
        ? const Color(0xFFE6FAEE)
        : const Color(0xFFDCE7FF);
    final heroMetaColor = isGreenHero
        ? const Color(0xFFE8FCF0)
        : const Color(0xFFE6EEFF);

    final statusLabel = isActive
        ? 'Shift active'
        : isCompleted
        ? 'Shift completed'
        : isDayOff
        ? (isMc
              ? 'On MC'
              : isPublicHoliday
              ? 'Public holiday'
              : 'On Leave')
        : 'Not clocked in';

    final workedLabel = (todayRecord?['worked'] as String? ?? '').trim();
    final shiftWindow = hasIn
        ? '${checkIn.isNotEmpty ? checkIn : 'Clocked in'} – ${hasOut ? (checkOut.isNotEmpty ? checkOut : 'Done') : 'Active'}'
        : '09:00 – 18:00';
    final timerDisplay = isDayOff
        ? 'Day off'
        : isActive
        ? _formatDuration(elapsed)
        : isCompleted
        ? (workedLabel.isNotEmpty ? workedLabel : 'Done')
        : '00:00:00';
    final isRemote = workMode.toLowerCase() == 'home';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        boxShadow: _depthCard,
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
                    Row(
                      children: [
                        Text(
                          "Today's shift",
                          style: TextStyle(
                            color: heroSubColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            ' · ${_formatCompactDate(DateTime.now())}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: heroSubColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      timerDisplay,
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'SourceCodePro',
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                key: const Key('attendance-status-pill'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: (isActive || isDayOff || isCompleted)
                            ? Colors.white
                            : const Color(0xFFFFB74D),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (isDayOff)
            _AttendanceDayOffPanel(
              dayOffType: dayOffType.isEmpty ? 'Leave' : dayOffType,
              note: todayRecord?['note'] as String?,
              isMc: isMc,
              isPublicHoliday: isPublicHoliday,
              onEditDayOff: onOpenLeave,
              onClockInInstead: onClockAction,
            )
          else ...[
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _WorkModeSegment(
                      key: const Key('attendance-mode-workplace'),
                      icon: Icons.apartment_rounded,
                      label: 'On-site',
                      selected: !isRemote,
                      selectedColor: isGreenHero ? _green : _blue,
                      onTap: () => onSelectMode('Workplace'),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _WorkModeSegment(
                      key: const Key('attendance-mode-home'),
                      icon: Icons.home_work_outlined,
                      label: 'Remote',
                      selected: isRemote,
                      selectedColor: isGreenHero ? _green : _blue,
                      onTap: () => onSelectMode('Home'),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _WorkModeSegment(
                      key: const Key('attendance-open-dayoff'),
                      icon: Icons.event_busy_outlined,
                      label: 'MC / Leave',
                      selected: false,
                      highlightedDark: true,
                      onTap: onOpenLeave,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              key: const Key('attendance-hero-location'),
              children: [
                Icon(
                  isRemote
                      ? Icons.lock_outline_rounded
                      : Icons.location_on_outlined,
                  color: heroMetaColor,
                  size: 15,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    describeAttendanceLocation(
                      todayRecord,
                      workMode: workMode,
                      clockedIn: isActive || isCompleted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: heroMetaColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  shiftWindow,
                  style: TextStyle(
                    color: heroMetaColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('attendance-clock-btn'),
                onPressed: isCompleted ? null : onClockAction,
                icon: Icon(
                  isCompleted
                      ? Icons.check_circle_outline_rounded
                      : isActive
                      ? Icons.logout_rounded
                      : Icons.login_rounded,
                  size: 20,
                ),
                label: Text(
                  isCompleted
                      ? 'Shift completed'
                      : isActive
                      ? 'Clock out'
                      : 'Clock in now',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  disabledBackgroundColor: Colors.white.withValues(alpha: 0.92),
                  foregroundColor: isActive ? _red : _blue,
                  disabledForegroundColor: isCompleted ? _green : _blue,
                  minimumSize: const Size.fromHeight(48),
                  elevation: 0,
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
        ],
      ),
    );
  }
}

class _WorkModeSegment extends StatelessWidget {
  const _WorkModeSegment({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.selectedColor = _blue,
    this.highlightedDark = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color selectedColor;
  final bool highlightedDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final background = selected
        ? Colors.white
        : highlightedDark
        ? Colors.white.withValues(alpha: 0.16)
        : Colors.transparent;
    final foreground = selected ? selectedColor : Colors.white;

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(10),
      elevation: selected ? 1 : 0,
      shadowColor: const Color(0x18000000),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: foreground),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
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

class _AttendanceDayOffPanel extends StatelessWidget {
  const _AttendanceDayOffPanel({
    required this.dayOffType,
    required this.note,
    required this.isMc,
    required this.isPublicHoliday,
    required this.onEditDayOff,
    required this.onClockInInstead,
  });

  final String dayOffType;
  final String? note;
  final bool isMc;
  final bool isPublicHoliday;
  final VoidCallback onEditDayOff;
  final VoidCallback onClockInInstead;

  @override
  Widget build(BuildContext context) {
    final icon = isMc
        ? Icons.medical_services_rounded
        : isPublicHoliday
        ? Icons.celebration_rounded
        : Icons.event_available_rounded;
    final headline = isMc
        ? 'You are on medical leave'
        : isPublicHoliday
        ? 'Public holiday today'
        : 'You are on leave';
    final subCopy = isMc
        ? 'Rest well · No need to clock in today.'
        : isPublicHoliday
        ? 'Holiday marked · No need to clock in.'
        : 'Enjoy your day off · No need to clock in.';
    final editForeground = isMc
        ? _red
        : isPublicHoliday
        ? _green
        : _blue;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: Colors.white, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subCopy,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFE6EEFF),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (note != null && note!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _WhiteGlassPill(label: dayOffType),
                _WhiteGlassPill(label: note!.trim()),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: onEditDayOff,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: editForeground,
                    minimumSize: const Size.fromHeight(40),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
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
              FilledButton(
                onPressed: onClockInInstead,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.16),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 40),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: const Text('Clock in instead'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WhiteGlassPill extends StatelessWidget {
  const _WhiteGlassPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _AttendanceKpiGrid extends StatelessWidget {
  const _AttendanceKpiGrid({
    required this.presentCount,
    required this.totalMinutes,
    required this.leaveCount,
    required this.missedCount,
  });

  final int presentCount;
  final int totalMinutes;
  final int leaveCount;
  final int missedCount;

  @override
  Widget build(BuildContext context) {
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    final hoursLabel = '${hours}h ${mins.toString().padLeft(2, '0')}m';

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _AttendanceKpiCard(
                label: 'Present',
                value: '$presentCount ${presentCount == 1 ? 'day' : 'days'}',
                icon: Icons.check_circle_outline_rounded,
                iconBg: _greenContainer,
                iconColor: _green,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _AttendanceKpiCard(
                label: 'Hours worked',
                value: hoursLabel,
                icon: Icons.schedule_rounded,
                iconBg: _surfaceContainer,
                iconColor: _blue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _AttendanceKpiCard(
                label: 'Days off',
                value: '$leaveCount ${leaveCount == 1 ? 'day' : 'days'}',
                icon: Icons.event_busy_outlined,
                iconBg: _surfaceLow,
                iconColor: _purple,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _AttendanceKpiCard(
                label: 'Missed',
                value: '$missedCount ${missedCount == 1 ? 'day' : 'days'}',
                valueColor: _red,
                icon: Icons.error_outline_rounded,
                iconBg: _redContainer,
                iconColor: _onRedContainer,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AttendanceKpiCard extends StatelessWidget {
  const _AttendanceKpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    this.valueColor = _ink,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line.withValues(alpha: 0.7)),
        boxShadow: _depthCard,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _mute,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: valueColor,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
        ],
      ),
    );
  }
}

class _AttendanceFilterChip extends StatelessWidget {
  const _AttendanceFilterChip({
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
      color: selected ? _blue : _card,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: selected
                ? null
                : Border.all(color: _line.withValues(alpha: 0.7)),
          ),
          alignment: Alignment.center,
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

class _AttendanceRecordCard extends StatelessWidget {
  const _AttendanceRecordCard({
    required this.record,
    required this.expanded,
    required this.onTapMissed,
    required this.onSubmitCorrection,
  });

  final Map<String, dynamic> record;
  final bool expanded;
  final VoidCallback onTapMissed;
  final ValueChanged<String> onSubmitCorrection;

  @override
  Widget build(BuildContext context) {
    final statusRaw = (record['status'] as String? ?? 'Unknown').toLowerCase();
    final isMissed =
        statusRaw == 'missed' ||
        statusRaw == 'missing' ||
        statusRaw == 'absent';
    final isLeave = statusRaw == 'leave';
    final isPending = statusRaw == 'pending';

    final badgeBg = isMissed
        ? _redContainer
        : isLeave
        ? _surfaceContainer
        : isPending
        ? _amberContainer
        : _greenContainer;
    final badgeFg = isMissed
        ? _onRedContainer
        : isLeave
        ? _blue
        : isPending
        ? _amber
        : _green;
    final badgeText = isMissed
        ? 'Missing'
        : isLeave
        ? 'Leave'
        : isPending
        ? 'Pending review'
        : 'Present';

    final checkIn = record['check_in'] as String?;
    final checkOut = record['check_out'] as String?;
    final times = [
      checkIn,
      checkOut,
    ].whereType<String>().where((s) => s.isNotEmpty).join(' – ');
    final workMode = (record['work_mode'] as String? ?? '').trim();
    final locationName = (record['location_name'] as String? ?? '').trim();
    final locationStatus = (record['location_status'] as String? ?? '').trim();
    final dayOffType = (record['day_off_type'] as String? ?? '').trim();
    final note = (record['note'] as String? ?? '').trim();
    final worked = (record['worked'] as String? ?? '').trim();

    final primarySubtitle = isMissed
        ? 'No clock-in recorded'
        : isLeave
        ? (dayOffType.isNotEmpty ? dayOffType : 'Day off')
        : [
            if (workMode.isNotEmpty)
              (workMode.toLowerCase() == 'home' ? 'Remote' : 'On-site'),
            if (times.isNotEmpty) times,
          ].join(' · ');

    final secondarySubtitle = isMissed
        ? (note.isNotEmpty ? note : 'Tap to submit correction or leave')
        : isLeave
        ? note
        : locationName.isNotEmpty
        ? locationName
        : (locationStatus == 'denied' ? 'Location not shared' : note);

    final hoursLabel = isMissed
        ? '—'
        : (worked.isNotEmpty
              ? worked
              : (checkIn != null &&
                        checkIn.isNotEmpty &&
                        (checkOut == null || checkOut.isEmpty)
                    ? 'Live'
                    : '—'));

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: expanded
              ? _blue.withValues(alpha: 0.6)
              : _line.withValues(alpha: 0.7),
        ),
        boxShadow: _depthCard,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: isMissed ? onTapMissed : null,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(14),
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
                            record['date'] as String? ?? 'Unknown date',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (primarySubtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              primarySubtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _mute,
                                fontSize: 12,
                              ),
                            ),
                          ],
                          if (secondarySubtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              secondarySubtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _mute,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            badgeText,
                            style: TextStyle(
                              color: badgeFg,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          hoursLabel,
                          style: const TextStyle(
                            color: _mute,
                            fontFamily: 'SourceCodePro',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (expanded && isMissed) ...[
                  const SizedBox(height: 12),
                  Divider(height: 1, color: _line.withValues(alpha: 0.6)),
                  const SizedBox(height: 10),
                  const Text(
                    'Submit correction or leave',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _CorrectionActionBtn(
                          label: 'Medical (MC)',
                          onTap: () => onSubmitCorrection('MC'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _CorrectionActionBtn(
                          label: 'Leave request',
                          onTap: () => onSubmitCorrection('Leave'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _CorrectionActionBtn(
                          label: 'Holiday',
                          onTap: () => onSubmitCorrection('Public holiday'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CorrectionActionBtn extends StatelessWidget {
  const _CorrectionActionBtn({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _surfaceContainer,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _blue,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

DateTime? _parseDate(String raw) => DateTime.tryParse(raw.trim());

String _formatCompactDate(DateTime date) {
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
  return '${weekdays[date.weekday - 1]}, ${date.day.toString().padLeft(2, '0')} ${months[date.month - 1]} ${date.year}';
}

String _formatDuration(Duration duration) {
  final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  final hours = (totalSeconds ~/ 3600).toString().padLeft(2, '0');
  final minutes = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$hours:$minutes:$seconds';
}
