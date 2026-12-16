import 'dart:async' show unawaited;
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'data/mobile_api.dart';
import 'logbook_attachment_viewer.dart';
import 'models/logbook_entry.dart';
import 'models/logbook_plan.dart';
import 'screens.dart';
import 'widgets/app_feedback_snackbar.dart';
import 'widgets/apple_motion.dart';
import 'widgets/student_avatar.dart';
import 'widgets/university_export_sheet.dart';

const _bg = Color(0xFFF2F2F7);
const _card = Colors.white;
const _surfaceLow = Color(0xFFF7F7FA);
const _surfaceContainer = Color(0xFFEDEDF2);
const _surfaceMutedBtn = Color(0xFFECECF1);
const _ink = Color(0xFF1C1C1E);
const _mute = Color(0xFF636366);
const _subtleText = Color(0xFF5B5B60);
const _line = Color(0xFFC6C6C8);
const _cardBorder = Color(0xFFE5E5EA);
const _blue = Color(0xFF0058BC);
const _ctaBlue = Color(0xFF0060C7);
const _green = Color(0xFF006E28);
const _greenContainer = Color(0xFF6FFB85);
const _onGreenContainer = Color(0xFF00732A);
const _loggedPillBg = Color(0xFFE0F5E6);
const _loggedPillFg = Color(0xFF11602C);
const _purple = Color(0xFF4C4ACA);
const _feedbackBg = Color(0xFFF0F0FD);
const _feedbackAccent = Color(0xFF4F46B8);
const _red = Color(0xFFBA1A1A);
const _redContainer = Color(0xFFFFDAD6);
const _onRedContainer = Color(0xFF93000A);
const _missingPillBg = Color(0xFFFDE8E6);
const _missingPillFg = Color(0xFFB3231A);
const _amber = Color(0xFF9E4700);
const _amberContainer = Color(0xFFFFE5CC);
const _onAmberContainer = Color(0xFF331500);
const _docBlueBg = Color(0xFFE3EFFD);
const _docBlueFg = Color(0xFF0058B8);
const _imgPurpleBg = Color(0xFFECE9FC);
const _imgPurpleFg = Color(0xFF4F3FB0);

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

class LogbookScreen extends StatefulWidget {
  const LogbookScreen({
    required this.entries,
    required this.api,
    required this.plan,
    required this.onCreate,
    required this.onRefresh,
    this.onNotificationsTap,
    this.onProfileTap,
    this.profileInitial = 'S',
    this.profilePhotoUrl,
    this.unreadCount = 0,
    this.studentRole = '',
    this.keyboardOpen = false,
    this.activationEpoch = 0,
    super.key,
  });

  final List<LogbookEntry> entries;
  final MobileApi api;
  final LogbookPlan plan;
  final VoidCallback onCreate;
  final Future<void> Function() onRefresh;
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onProfileTap;
  final String profileInitial;
  final String? profilePhotoUrl;
  final int unreadCount;
  final String studentRole;
  final bool keyboardOpen;
  final int activationEpoch;

  @override
  State<LogbookScreen> createState() => _LogbookScreenState();
}

class _LogbookScreenState extends State<LogbookScreen> {
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _dayCardKeys = {};
  final TextEditingController _searchController = TextEditingController();
  final Map<String, Future<Uint8List>> _attachmentBytesCache = {};

  late List<LogbookEntry> _entries;
  String _filter = 'All';
  String _query = '';
  int? _selectedWeek;
  bool _showAllWeeks = false;
  late Set<int> _workingDays;
  late Set<int> _draftWorkingDays;
  bool _isEditingSchedule = false;
  String? _expandedCardKey;
  bool _savingSchedule = false;
  final bool _exportingPdf = false;

  @override
  void initState() {
    super.initState();
    _entries = List<LogbookEntry>.from(widget.entries);
    _workingDays = widget.plan.workingDays.toSet();
    _draftWorkingDays = Set<int>.from(_workingDays);
  }

  @override
  void didUpdateWidget(covariant LogbookScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entries != widget.entries) {
      _entries = List<LogbookEntry>.from(widget.entries);
    }
    if (oldWidget.plan.workingDays != widget.plan.workingDays) {
      _workingDays = widget.plan.workingDays.toSet();
      if (!_isEditingSchedule) {
        _draftWorkingDays = Set<int>.from(_workingDays);
      }
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<Uint8List> _cachedAttachmentBytes(String url) =>
      _attachmentBytesCache.putIfAbsent(
        url,
        () => widget.api.attachmentBytes(url),
      );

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

  void _applyOptimisticEntry(LogbookEntry saved) {
    setState(() {
      final dateStr = _dateKey(saved.date);
      final idx = _entries.indexWhere(
        (e) =>
            (saved.id != null && e.id == saved.id) ||
            _dateKey(e.date) == dateStr,
      );
      if (idx >= 0) {
        _entries[idx] = saved;
      } else {
        _entries.insert(0, saved);
      }
      _expandedCardKey = dateStr;
    });
  }

  String? _resolveActiveCardKey(List<LogbookDay> days) {
    if (days.isEmpty) return null;
    if (_expandedCardKey != null &&
        days.any((d) => _dateKey(d.date) == _expandedCardKey)) {
      return _expandedCardKey;
    }
    final todayDay = days.where((d) => d.state == 'today').firstOrNull;
    if (todayDay != null) return _dateKey(todayDay.date);
    final missingDay = days.where((d) => d.state == 'missing').firstOrNull;
    if (missingDay != null) return _dateKey(missingDay.date);
    final doneDay = days
        .where((d) => _entriesForDay(d).isNotEmpty || d.state == 'done')
        .firstOrNull;
    return _dateKey((doneDay ?? days.first).date);
  }

  String _categoryForDay(LogbookDay day) {
    final dayEntries = _entriesForDay(day);
    if (day.state == 'missing' ||
        dayEntries.any((entry) => entry.status == EntryStatus.revision)) {
      return 'Needs revision';
    }
    if (dayEntries.any((entry) => entry.status == EntryStatus.validated)) {
      return 'Validated';
    }
    if (dayEntries.any((entry) => entry.status == EntryStatus.waiting)) {
      return 'Pending';
    }
    return 'Pending';
  }

  bool _dayMatchesQuery(LogbookDay day, String query) {
    if (query.isEmpty) return true;
    final dayEntries = _entriesForDay(day);
    final entryText = dayEntries
        .map(
          (entry) =>
              '${entry.title} ${entry.description} ${entry.date} ${entry.week} '
              '${entry.feedback.map((item) => item.comment).join(' ')} '
              '${entry.attachments.map((attachment) => attachment.name).join(' ')}',
        )
        .join(' ');
    final searchable =
        '${_dateKey(day.date)} ${_formatCardDate(day.date)} ${day.state} $entryText'
            .toLowerCase();
    return searchable.contains(query);
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _filter = 'All';
      _expandedCardKey = null;
    });
  }

  Widget _buildEmptyFilterState() {
    final hasEntries = _entries.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _line.withValues(alpha: 0.6)),
        boxShadow: _depthCard,
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: _surfaceContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                hasEntries
                    ? Icons.filter_list_off_rounded
                    : Icons.menu_book_outlined,
                color: _blue,
                size: 22,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              hasEntries ? 'No matching entries' : 'No logbook entries yet',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _ink,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              hasEntries
                  ? 'Try another search or reset the status filter.'
                  : 'Submit a daily entry to start your logbook.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _mute, fontSize: 13),
            ),
            if (hasEntries) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('logbook-reset-filter'),
                onPressed: _resetFilters,
                icon: const Icon(Icons.restart_alt_rounded, size: 16),
                label: const Text('Reset filters'),
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: const StadiumBorder(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  GlobalKey _cardKeyFor(String dateKey) =>
      _dayCardKeys.putIfAbsent(dateKey, () => GlobalKey());

  void _activateDayFromPill(LogbookDay day, {bool haptic = true}) {
    final key = _dateKey(day.date);
    if (haptic) HapticFeedback.selectionClick();
    setState(() => _expandedCardKey = key);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final cardBox =
          _dayCardKeys[key]?.currentContext?.findRenderObject() as RenderBox?;
      final listBox = context.findRenderObject() as RenderBox?;
      if (cardBox == null ||
          !cardBox.hasSize ||
          listBox == null ||
          !listBox.hasSize) {
        return;
      }
      final cardTopInList = cardBox
          .localToGlobal(Offset.zero, ancestor: listBox)
          .dy;
      final targetOffset = (_scrollController.offset + cardTopInList - 16.0)
          .clamp(0.0, _scrollController.position.maxScrollExtent);
      _scrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  bool _openingExportSheet = false;

  Future<void> _exportLogbookPdf() async {
    if (_openingExportSheet) return;
    _openingExportSheet = true;
    try {
      await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => UniversityExportSheet(api: widget.api),
      );
    } finally {
      _openingExportSheet = false;
    }
  }

  Future<void> _saveSchedule() async {
    if (_draftWorkingDays.isEmpty || _savingSchedule) return;
    final days = _draftWorkingDays.toList()..sort();
    final previousWorkingDays = Set<int>.from(_workingDays);

    setState(() {
      _workingDays = Set<int>.from(days);
      _isEditingSchedule = false;
      _savingSchedule = true;
    });

    try {
      await widget.api.saveWorkingDays(days);
      if (!mounted) return;
      unawaited(
        showAppStatusDialog(
          context,
          tone: AppStatusTone.success,
          title: 'Schedule Saved',
          message: 'Working days updated.',
          autoDismiss: true,
        ),
      );
      try {
        await widget.onRefresh();
      } catch (_) {}
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _workingDays = previousWorkingDays;
        _draftWorkingDays = Set<int>.from(previousWorkingDays);
      });
      _showRetrySnackBar(
        friendlyErrorMessage(
          error,
          fallback: 'Could not save working days.',
        ),
        _saveSchedule,
      );
    } finally {
      if (mounted) setState(() => _savingSchedule = false);
    }
  }

  List<LogbookEntry> _entriesForDay(LogbookDay day) {
    final byId = _entries.where(
      (entry) => entry.id != null && day.entryIds.contains(entry.id),
    );
    final byDate = _entries.where(
      (entry) =>
          entry.date.year == day.date.year &&
          entry.date.month == day.date.month &&
          entry.date.day == day.date.day &&
          !day.entryIds.contains(entry.id),
    );
    return [...byId, ...byDate];
  }

  String _effectiveDayState(LogbookDay day) {
    final hasEntries = _entriesForDay(day).isNotEmpty;
    if (hasEntries && day.state != 'done') return 'done';
    return day.state;
  }

  Future<void> _openLightbox(
    LogbookDay day,
    List<LogbookAttachment> attachments,
    int initialIndex,
  ) async {
    if (attachments.isEmpty) return;
    final entries = _entriesForDay(day);
    final status = entries.isEmpty ? EntryStatus.waiting : entries.first.status;
    await showDialog<void>(
      context: context,
      barrierColor: _ink.withValues(alpha: 0.55),
      builder: (_) => _AttachmentLightboxDialog(
        api: widget.api,
        bytesLoader: _cachedAttachmentBytes,
        dayTitle: _formatCardDate(day.date),
        supervisorStatus: status,
        attachments: attachments,
        initialIndex: initialIndex.clamp(0, attachments.length - 1),
      ),
    );
  }

  Future<void> _openPassPager(LogbookWeek week, LogbookDay initialDay) async {
    final result = await showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _LogbookPassPagerModal(
        api: widget.api,
        bytesLoader: _cachedAttachmentBytes,
        plan: widget.plan,
        week: week,
        initialDay: initialDay,
        entries: _entries,
        onWeekChanged: (weekNumber) {
          if (!mounted) return;
          setState(() {
            _showAllWeeks = false;
            _selectedWeek = weekNumber;
            _expandedCardKey = null;
          });
        },
        onCreateForDay: (date, weekNo, {bool aiFocus = false}) =>
            _createForDay(date, weekNo, aiFocus: aiFocus),
        onEditEntry: (entry, {bool aiFocus = false}) =>
            _editEntry(entry, aiFocus: aiFocus),
        onOpenLightbox: (day, atts, index) => _openLightbox(day, atts, index),
      ),
    );
    if (!mounted) return;
    if (result is int) {
      setState(() {
        _showAllWeeks = false;
        _selectedWeek = result;
        _expandedCardKey = null;
      });
      final targetWeek = widget.plan.weeks
          .where((w) => w.number == result)
          .firstOrNull;
      if (targetWeek != null && targetWeek.days.isNotEmpty) {
        await _openPassPager(targetWeek, targetWeek.days.first);
      }
      return;
    }
    if (result is LogbookEntry) {
      final isEdit = _entries.any((e) => result.id != null && e.id == result.id);
      _applyOptimisticEntry(result);
      unawaited(
        showAppStatusDialog(
          context,
          tone: AppStatusTone.success,
          title: isEdit ? 'Entry Updated' : 'Entry Saved',
          message: isEdit
              ? 'Your logbook entry has been updated.'
              : 'Your logbook entry has been saved.',
          autoDismiss: true,
        ),
      );
      widget.onRefresh().catchError((_) {});
      return;
    }
    if (result == true) {
      widget.onRefresh().catchError((_) {});
    }
  }

  Future<LogbookEntry?> _createForDay(
    DateTime date,
    int week, {
    bool aiFocus = false,
  }) async {
    final result = await showModalBottomSheet<Object?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => NewEntrySheet(
        api: widget.api,
        plan: widget.plan,
        initialDate: date,
        initialWeek: week,
        initialAiFocus: aiFocus,
        initialRole: widget.studentRole,
      ),
    );
    if (result is LogbookEntry) return result;
    return null;
  }

  Future<LogbookEntry?> _editEntry(
    LogbookEntry entry, {
    bool aiFocus = false,
  }) async {
    final result = await showModalBottomSheet<Object?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => NewEntrySheet(
        api: widget.api,
        plan: widget.plan,
        entry: entry,
        initialAiFocus: aiFocus,
        initialRole: widget.studentRole,
      ),
    );
    if (result is LogbookEntry) return result;
    return null;
  }

  Future<void> _writeOrEditDay(
    LogbookWeek week,
    LogbookDay day, {
    bool aiFocus = false,
  }) async {
    final dayEntries = _entriesForDay(day);
    final entry = dayEntries.isEmpty ? null : dayEntries.first;
    if (entry != null && !entry.editable) {
      await _openPassPager(week, day);
      return;
    }

    final saved = entry == null
        ? await _createForDay(day.date, week.number, aiFocus: aiFocus)
        : await _editEntry(entry, aiFocus: aiFocus);
    if (!mounted || saved == null) return;
    _applyOptimisticEntry(saved);
    unawaited(
      showAppStatusDialog(
        context,
        tone: AppStatusTone.success,
        title: entry == null ? 'Entry Saved' : 'Entry Updated',
        message: entry == null
            ? 'Your logbook entry has been saved.'
            : 'Your logbook entry has been updated.',
        autoDismiss: true,
      ),
    );
    widget.onRefresh().catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final entryWeeks =
        _entries
            .map((entry) => entry.week)
            .where((week) => week > 0)
            .toSet()
            .toList()
          ..sort();
    final plannerWeeks = widget.plan.weeks.map((week) => week.number).toList();
    final weeks = plannerWeeks.isEmpty ? entryWeeks : plannerWeeks;
    final latestWeek = weeks.isEmpty ? null : weeks.last;
    final currentWeek = widget.plan.weeks
        .where((week) => week.isCurrent)
        .firstOrNull
        ?.number;
    final selectedWeek = _selectedWeek ?? currentWeek ?? latestWeek;
    final activeWeek = _showAllWeeks ? null : selectedWeek;
    final planWeek = _showAllWeeks
        ? null
        : widget.plan.weeks
              .where((week) => week.number == selectedWeek)
              .firstOrNull;
    final plannedDays =
        planWeek?.days
            .where(
              (day) => day.extra || _workingDays.contains(day.date.weekday),
            )
            .toList() ??
        <LogbookDay>[];
    final hasPlannerDays = planWeek != null && plannedDays.isNotEmpty;
    final weekEntries = _entries
        .where((entry) => activeWeek == null || entry.week == activeWeek)
        .toList();
    final pendingCount = !hasPlannerDays
        ? weekEntries
              .where((entry) => entry.status == EntryStatus.waiting)
              .length
        : plannedDays.where((day) => _categoryForDay(day) == 'Pending').length;
    final revisionCount = !hasPlannerDays
        ? weekEntries
              .where((entry) => entry.status == EntryStatus.revision)
              .length
        : plannedDays
              .where((day) => _categoryForDay(day) == 'Needs revision')
              .length;
    final validatedCount = !hasPlannerDays
        ? weekEntries
              .where((entry) => entry.status == EntryStatus.validated)
              .length
        : plannedDays
              .where((day) => _categoryForDay(day) == 'Validated')
              .length;
    final allCount = hasPlannerDays ? plannedDays.length : weekEntries.length;
    final normalizedQuery = _query.trim().toLowerCase();
    final filteredDays = !hasPlannerDays
        ? <LogbookDay>[]
        : plannedDays.where((day) {
            final matchesStatus =
                _filter == 'All' || _categoryForDay(day) == _filter;
            return matchesStatus && _dayMatchesQuery(day, normalizedQuery);
          }).toList();
    final filteredEntries = weekEntries.where((entry) {
      final searchable =
          '${entry.description} ${entry.date} ${entry.week} '
                  '${entry.feedback.map((item) => item.comment).join(' ')} '
                  '${entry.attachments.map((attachment) => attachment.name).join(' ')}'
              .toLowerCase();
      final matchesQuery = searchable.contains(normalizedQuery);
      final matchesStatus = switch (_filter) {
        'Needs revision' => entry.status == EntryStatus.revision,
        'Pending' => entry.status == EntryStatus.waiting,
        'Validated' => entry.status == EntryStatus.validated,
        _ => true,
      };
      return matchesQuery && matchesStatus;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));

    final loggedCount = plannedDays
        .where((day) => _effectiveDayState(day) == 'done')
        .length;
    final missingCount = plannedDays
        .where((day) => _effectiveDayState(day) == 'missing')
        .length;
    final waitingCount = plannedDays.length - loggedCount;
    final entryStartDate = _entries.isEmpty
        ? null
        : _entries
              .map((entry) => entry.date)
              .reduce((first, date) => date.isBefore(first) ? date : first);
    final startDate = widget.plan.startDate ?? entryStartDate;
    final activeCardKey = _resolveActiveCardKey(filteredDays);

    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    final dockBottom = math.max(
      12.0,
      bottomSafe > 0 ? bottomSafe - 10.0 : 14.0,
    );
    final showDayPillBar =
        planWeek != null && filteredDays.isNotEmpty && !widget.keyboardOpen;

    return Container(
      color: _bg,
      child: Stack(
        children: [
          ListView(
            key: const PageStorageKey('logbook'),
            controller: _scrollController,
            padding: EdgeInsets.only(bottom: bottomSafe + 176),
            children: [
          AppleChoreographedItem(
            activationEpoch: widget.activationEpoch,
            order: 0,
            startOffset: const Offset(0, -10),
            startScale: 0.985,
            child: _ContextLogbookHeroHeader(
              totalEntries: _entries.length,
              startDate: startDate,
              activeWeek: activeWeek,
              showAllWeeks: _showAllWeeks,
              selectedWeek: selectedWeek,
              weeks: weeks,
              plan: widget.plan,
              entries: _entries,
              planWeek: planWeek,
              plannedDays: plannedDays,
              loggedCount: loggedCount,
              weekEntriesCount: weekEntries.length,
              workingDays: _workingDays,
              draftWorkingDays: _draftWorkingDays,
              editingSchedule: _isEditingSchedule,
              savingSchedule: _savingSchedule,
              effectiveStateForDay: _effectiveDayState,
              profileInitial: widget.profileInitial,
              profilePhotoUrl: widget.profilePhotoUrl,
              api: widget.api,
              unreadCount: widget.unreadCount,
              exportingPdf: _exportingPdf,
              onExportPdf: _exportLogbookPdf,
              onNotificationsTap: widget.onNotificationsTap,
              onProfileTap: widget.onProfileTap,
              onSelectAllWeeks: () => setState(() {
                _showAllWeeks = true;
                _selectedWeek = null;
                _expandedCardKey = null;
              }),
              onSelectWeek: (week) => setState(() {
                _showAllWeeks = false;
                _selectedWeek = week;
                _expandedCardKey = null;
              }),
              onEditSchedule: () => setState(() {
                _draftWorkingDays = Set<int>.from(_workingDays);
                _isEditingSchedule = true;
              }),
              onCancelSchedule: () => setState(() {
                _draftWorkingDays = Set<int>.from(_workingDays);
                _isEditingSchedule = false;
              }),
              onToggleWorkingDay: (day) => setState(() {
                if (_draftWorkingDays.contains(day)) {
                  if (_draftWorkingDays.length > 1) _draftWorkingDays.remove(day);
                } else {
                  _draftWorkingDays.add(day);
                }
              }),
              onSaveSchedule: _saveSchedule,
            ),
          ),
          AppleChoreographedItem(
            activationEpoch: widget.activationEpoch,
            order: 1,
            startOffset: const Offset(0, 18),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasPlannerDays) ...[
                  _WeekStackHeader(
                    key: const Key('logbook-week-header'),
                    week: planWeek,
                    filledCount: loggedCount,
                    missingCount: missingCount,
                    waitingCount: waitingCount,
                  ),
                  const SizedBox(height: 12),
                ],
                Container(
                  decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0A0B1C30),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  child: TextField(
                    key: const Key('logbook-search'),
                    controller: _searchController,
                    onChanged: (value) => setState(() => _query = value),
                    decoration: InputDecoration(
                      hintText: 'Search entries, files or comments...',
                      filled: true,
                      fillColor: _card,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: _mute,
                        size: 19,
                      ),
                      suffixIcon: _query.trim().isEmpty
                          ? null
                          : IconButton(
                              key: const Key('logbook-search-clear'),
                              tooltip: 'Clear search',
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              icon: Container(
                                width: 24,
                                height: 24,
                                decoration: const BoxDecoration(
                                  color: _surfaceContainer,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 14,
                                  color: _mute,
                                ),
                              ),
                            ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide(
                          color: _line.withValues(alpha: 0.6),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide(
                          color: _line.withValues(alpha: 0.6),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: const BorderSide(color: _blue, width: 1.5),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    key: const Key('logbook-status-list'),
                    scrollDirection: Axis.horizontal,
                    itemCount: 4,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (context, index) {
                      final filters = [
                        ('All', 'All', allCount, null),
                        ('Needs revision', 'Revision', revisionCount, _red),
                        ('Pending', 'Pending', pendingCount, _amber),
                        ('Validated', 'Validated', validatedCount, _green),
                      ];
                      final (value, label, count, dotColor) = filters[index];
                      return _FilterChipPill(
                        key: ValueKey('logbook-status-$value'),
                        label: label,
                        count: count,
                        dotColor: dotColor,
                        selected: _filter == value,
                        onTap: () => setState(() => _filter = value),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                if (planWeek != null) ...[
                  if (filteredDays.isEmpty)
                    _buildEmptyFilterState()
                  else
                    Padding(
                      key: const Key('logbook-daily-card'),
                      padding: EdgeInsets.zero,
                      child: _LogbookContextStack(
                        api: widget.api,
                        bytesLoader: _cachedAttachmentBytes,
                        days: filteredDays,
                        entries: _entries,
                        activeDayKey: activeCardKey,
                        cardKeyBuilder: _cardKeyFor,
                        onTapDay: (day) {
                          final key = _dateKey(day.date);
                          if (key != activeCardKey) {
                            setState(() => _expandedCardKey = key);
                          } else {
                            _openPassPager(planWeek, day);
                          }
                        },
                        onOpenPass: (day) => _openPassPager(planWeek, day),
                        onWriteOrEdit: (day) => _writeOrEditDay(planWeek, day),
                        onAiHelp: (day) =>
                            _writeOrEditDay(planWeek, day, aiFocus: true),
                        onOpenLightbox: _openLightbox,
                      ),
                    ),
                ],
                if (!hasPlannerDays) ...[
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      key: const Key('logbook-new-entry'),
                      onPressed: widget.onCreate,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('New entry'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _blue,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          activeWeek == null
                              ? 'All entries'
                              : 'Week $activeWeek entries',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      if (activeWeek != null && activeWeek == latestWeek)
                        const _StatusPill(
                          label: 'Latest',
                          color: _blue,
                          background: Color(0xFFE5F0FF),
                        ),
                      const SizedBox(width: 8),
                      Text(
                        '${weekEntries.length} total',
                        style: const TextStyle(
                          color: _mute,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (filteredEntries.isEmpty)
                    _buildEmptyFilterState()
                  else
                    for (final entry in filteredEntries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _EntryCard(entry: entry),
                      ),
                ],
              ],
            ),
            ),
          ),
        ],
      ),
          if (showDayPillBar)
            Positioned(
              left: 16,
              right: 16,
              bottom: dockBottom + 74,
              child: Center(
                child: _LogbookDayPillBar(
                  days: filteredDays,
                  activeKey: activeCardKey,
                  onSelectDay: (day) => _activateDayFromPill(day),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ContextLogbookHeroHeader extends StatelessWidget {
  const _ContextLogbookHeroHeader({
    required this.totalEntries,
    required this.startDate,
    required this.activeWeek,
    required this.showAllWeeks,
    required this.selectedWeek,
    required this.weeks,
    required this.plan,
    required this.entries,
    required this.planWeek,
    required this.plannedDays,
    required this.loggedCount,
    required this.weekEntriesCount,
    required this.workingDays,
    required this.draftWorkingDays,
    required this.editingSchedule,
    required this.savingSchedule,
    required this.effectiveStateForDay,
    required this.profileInitial,
    required this.unreadCount,
    this.profilePhotoUrl,
    this.api,
    this.exportingPdf = false,
    this.onExportPdf,
    required this.onSelectAllWeeks,
    required this.onSelectWeek,
    required this.onEditSchedule,
    required this.onCancelSchedule,
    required this.onToggleWorkingDay,
    required this.onSaveSchedule,
    this.onNotificationsTap,
    this.onProfileTap,
  });

  final int totalEntries;
  final DateTime? startDate;
  final int? activeWeek;
  final bool showAllWeeks;
  final int? selectedWeek;
  final List<int> weeks;
  final LogbookPlan plan;
  final List<LogbookEntry> entries;
  final LogbookWeek? planWeek;
  final List<LogbookDay> plannedDays;
  final int loggedCount;
  final int weekEntriesCount;
  final Set<int> workingDays;
  final Set<int> draftWorkingDays;
  final bool editingSchedule;
  final bool savingSchedule;
  final String Function(LogbookDay day) effectiveStateForDay;
  final String profileInitial;
  final String? profilePhotoUrl;
  final MobileApi? api;
  final int unreadCount;
  final bool exportingPdf;
  final VoidCallback? onExportPdf;
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onProfileTap;
  final VoidCallback onSelectAllWeeks;
  final ValueChanged<int> onSelectWeek;
  final VoidCallback onEditSchedule;
  final VoidCallback onCancelSchedule;
  final ValueChanged<int> onToggleWorkingDay;
  final VoidCallback onSaveSchedule;

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(20, topPad + 16, 20, 22),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
        border: Border(bottom: BorderSide(color: _line.withValues(alpha: 0.6))),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D0B1C30),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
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
                    const FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Daily Logbook',
                        key: Key('logbook-summary-title'),
                        style: TextStyle(
                          fontFamily: 'Jost',
                          color: _ink,
                          fontSize: 24,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      startDate == null
                          ? '$totalEntries entries · Start date not set'
                          : '$totalEntries entries · ${_formatShortDate(startDate!)}',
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
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    key: const Key('logbook-export-pdf'),
                    onTap: exportingPdf ? null : onExportPdf,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _surfaceContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (exportingPdf)
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _blue,
                              ),
                            )
                          else
                            const Icon(
                              Icons.picture_as_pdf_outlined,
                              size: 14,
                              color: _blue,
                            ),
                          const SizedBox(width: 4),
                          Text(
                            exportingPdf ? 'Exporting…' : 'Export',
                            style: const TextStyle(
                              color: _blue,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Material(
                        color: _surfaceLow,
                        shape: CircleBorder(
                          side: BorderSide(color: _line.withValues(alpha: 0.8)),
                        ),
                        child: InkWell(
                          onTap: onNotificationsTap,
                          customBorder: const CircleBorder(),
                          child: const SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.notifications_outlined,
                              size: 19,
                              color: _ink,
                            ),
                          ),
                        ),
                      ),
                      if (unreadCount > 0)
                        Positioned(
                          top: -3,
                          right: -3,
                          child: Container(
                            constraints: const BoxConstraints(
                              minWidth: 16,
                              minHeight: 16,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: const BoxDecoration(
                              color: _red,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              unreadCount > 99 ? '99+' : '$unreadCount',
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
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: onProfileTap,
                    customBorder: const CircleBorder(),
                    child: StudentAvatar(
                      initial: profileInitial,
                      photoUrl: profilePhotoUrl,
                      api: api,
                      size: 36,
                      backgroundColor: _blue,
                      textColor: Colors.white,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  activeWeek == null
                      ? (showAllWeeks
                            ? 'All weeks activity'
                            : 'Logbook activity')
                      : 'Week $activeWeek activity',
                  style: const TextStyle(
                    color: _mute,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(
                planWeek == null
                    ? '$weekEntriesCount ${weekEntriesCount == 1 ? 'entry' : 'entries'}'
                    : '$loggedCount / ${plannedDays.length} logged',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (planWeek != null && plannedDays.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                for (var i = 0; i < plannedDays.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: _plannedDayBarColor(
                          effectiveStateForDay(plannedDays[i]),
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
          if (weeks.isNotEmpty) ...[
            const SizedBox(height: 14),
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: weeks.length + 1,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  if (index == weeks.length) {
                    return _WeekPillButton(
                      key: const ValueKey('logbook-week-all'),
                      label: 'All',
                      selected: showAllWeeks,
                      onTap: onSelectAllWeeks,
                    );
                  }
                  final week = weeks[index];
                  final weekPlan = plan.weeks
                      .where((item) => item.number == week)
                      .firstOrNull;
                  final weekEntries = entries.where(
                    (entry) => entry.week == week,
                  );
                  final hasMissing = weekPlan != null
                      ? weekPlan.missing > 0
                      : weekEntries.any(
                          (entry) => entry.status == EntryStatus.revision,
                        );
                  final hasWaiting = weekEntries.any(
                    (entry) => entry.status == EntryStatus.waiting,
                  );
                  final dotColor = hasMissing
                      ? _red
                      : hasWaiting
                      ? _blue
                      : _green;

                  return _WeekPillButton(
                    key: ValueKey('logbook-week-$week'),
                    label: 'W$week',
                    dotColor: dotColor,
                    selected: !showAllWeeks && selectedWeek == week,
                    onTap: () => onSelectWeek(week),
                  );
                },
              ),
            ),
          ],
          if (plan.startDate != null) ...[
            const SizedBox(height: 12),
            _LogbookSchedulePanel(
              workingDays: workingDays,
              draftWorkingDays: draftWorkingDays,
              editing: editingSchedule,
              saving: savingSchedule,
              onEdit: onEditSchedule,
              onCancel: onCancelSchedule,
              onDayToggle: onToggleWorkingDay,
              onSave: onSaveSchedule,
            ),
          ],
        ],
      ),
    );
  }
}

class _WeekPillButton extends StatelessWidget {
  const _WeekPillButton({
    required this.label,
    required this.selected,
    required this.onTap,
    this.dotColor,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _blue : _surfaceLow,
      borderRadius: BorderRadius.circular(999),
      elevation: selected ? 1 : 0,
      shadowColor: const Color(0x220058BC),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: selected ? 14 : 12,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: selected
                ? null
                : Border.all(color: _line.withValues(alpha: 0.7)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!selected && dotColor != null) ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : _ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogbookSchedulePanel extends StatelessWidget {
  const _LogbookSchedulePanel({
    required this.workingDays,
    required this.draftWorkingDays,
    required this.editing,
    required this.saving,
    required this.onEdit,
    required this.onCancel,
    required this.onDayToggle,
    required this.onSave,
  });

  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  final Set<int> workingDays;
  final Set<int> draftWorkingDays;
  final bool editing;
  final bool saving;
  final VoidCallback onEdit;
  final VoidCallback onCancel;
  final ValueChanged<int> onDayToggle;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final activeSet = editing ? draftWorkingDays : workingDays;
    final dayCount = activeSet.length;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.calendar_today_outlined, color: _blue, size: 15),
              const SizedBox(width: 6),
              const Text(
                'Schedule:',
                style: TextStyle(
                  color: _mute,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  dayCount == 1 ? '1 day a week' : '$dayCount days a week',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Material(
                color: _surfaceContainer,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  onTap: saving ? null : (editing ? onCancel : onEdit),
                  borderRadius: BorderRadius.circular(999),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    child: Text(
                      editing ? 'Done' : 'Edit',
                      style: const TextStyle(
                        color: _blue,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (editing) ...[
            const SizedBox(height: 8),
            Divider(height: 1, color: _line.withValues(alpha: 0.6)),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var day = 1; day <= 7; day++) ...[
                  if (day > 1) const SizedBox(width: 4),
                  Expanded(
                    child: _ScheduleDayTile(
                      label: _days[day - 1],
                      selected: draftWorkingDays.contains(day),
                      onTap: saving ? null : () => onDayToggle(day),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Tap a day to switch on or off.',
                    style: TextStyle(color: _mute, fontSize: 11.5),
                  ),
                ),
                FilledButton(
                  onPressed: saving ? null : onSave,
                  style: FilledButton.styleFrom(
                    backgroundColor: _blue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(saving ? 'Saving…' : 'Save'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ScheduleDayTile extends StatelessWidget {
  const _ScheduleDayTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _surfaceContainer : Colors.white,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? _blue : _line),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: selected ? _blue : _mute,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _WeekStackHeader extends StatelessWidget {
  const _WeekStackHeader({
    required this.week,
    required this.filledCount,
    required this.missingCount,
    required this.waitingCount,
    super.key,
  });

  final LogbookWeek week;
  final int filledCount;
  final int missingCount;
  final int waitingCount;

  @override
  Widget build(BuildContext context) {
    final badge = switch (week.status) {
      'validated' => ('Validated', _onGreenContainer, _greenContainer),
      'revision' => ('Needs attention', _onRedContainer, _redContainer),
      'incomplete' => ('Incomplete', _onAmberContainer, _amberContainer),
      'waiting' => ('Waiting review', _blue, _surfaceContainer),
      'locked' => ('Upcoming', _mute, _surfaceContainer),
      _ => (
        week.isCurrent ? 'Current' : 'In progress',
        _blue,
        _surfaceContainer,
      ),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Text(
            'Week ${week.number}',
            style: const TextStyle(
              color: _ink,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: badge.$3.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              badge.$1,
              style: TextStyle(
                color: badge.$2,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  missingCount > 0
                      ? '$filledCount filled · $missingCount missing'
                      : '$filledCount filled · $waitingCount waiting',
                  maxLines: 1,
                  style: const TextStyle(
                    color: _mute,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContextOverlapParentData extends ContainerBoxParentData<RenderBox> {
  bool isActive = false;
  bool prevActive = false;
  int index = 0;
}

class _ContextOverlapItem extends ParentDataWidget<_ContextOverlapParentData> {
  const _ContextOverlapItem({
    required this.index,
    required this.isActive,
    required this.prevActive,
    required super.child,
  });

  final int index;
  final bool isActive;
  final bool prevActive;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as _ContextOverlapParentData;
    var needsLayout = false;
    if (data.index != index) {
      data.index = index;
      needsLayout = true;
    }
    if (data.isActive != isActive) {
      data.isActive = isActive;
      needsLayout = true;
    }
    if (data.prevActive != prevActive) {
      data.prevActive = prevActive;
      needsLayout = true;
    }
    if (needsLayout) {
      final parent = renderObject.parent;
      if (parent is RenderObject) parent.markNeedsLayout();
    }
  }

  @override
  Type get debugTypicalAncestorWidgetClass => _ContextOverlapColumn;
}

class _ContextOverlapColumn extends MultiChildRenderObjectWidget {
  const _ContextOverlapColumn({required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderContextOverlapColumn();
}

class _RenderContextOverlapColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ContextOverlapParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ContextOverlapParentData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ContextOverlapParentData) {
      child.parentData = _ContextOverlapParentData();
    }
  }

  @override
  void performLayout() {
    final childConstraints = BoxConstraints(
      minWidth: constraints.maxWidth,
      maxWidth: constraints.maxWidth,
    );
    var child = firstChild;
    var prevBottom = 0.0;
    var prevY = 0.0;
    var maxBottom = 0.0;

    while (child != null) {
      child.layout(childConstraints, parentUsesSize: true);
      final data = child.parentData! as _ContextOverlapParentData;
      late final double y;
      if (data.index == 0) {
        y = 0.0;
      } else {
        final gap = (data.isActive || data.prevActive) ? 10.0 : -10.0;
        y = math.max(prevY + 58.0, prevBottom + gap);
      }
      data.offset = Offset(0, y);
      prevY = y;
      prevBottom = y + child.size.height;
      if (prevBottom > maxBottom) maxBottom = prevBottom;
      child = data.nextSibling;
    }

    size = constraints.constrain(Size(constraints.maxWidth, maxBottom));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final activeChildren = <RenderBox>[];
    var child = firstChild;
    while (child != null) {
      final data = child.parentData! as _ContextOverlapParentData;
      if (data.isActive) {
        activeChildren.add(child);
      } else {
        context.paintChild(child, offset + data.offset);
      }
      child = data.nextSibling;
    }
    for (final activeChild in activeChildren) {
      final data = activeChild.parentData! as _ContextOverlapParentData;
      context.paintChild(activeChild, offset + data.offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final ordered = <RenderBox>[];
    var child = lastChild;
    while (child != null) {
      ordered.add(child);
      child = (child.parentData! as _ContextOverlapParentData).previousSibling;
    }
    // Hit test active children first (matching top paint z-order), then reverse child order.
    for (final c in ordered) {
      final data = c.parentData! as _ContextOverlapParentData;
      if (!data.isActive) continue;
      final hit = result.addWithPaintOffset(
        offset: data.offset,
        position: position,
        hitTest: (res, transformed) => c.hitTest(res, position: transformed),
      );
      if (hit) return true;
    }
    for (final c in ordered) {
      final data = c.parentData! as _ContextOverlapParentData;
      if (data.isActive) continue;
      final hit = result.addWithPaintOffset(
        offset: data.offset,
        position: position,
        hitTest: (res, transformed) => c.hitTest(res, position: transformed),
      );
      if (hit) return true;
    }
    return false;
  }
}

class _LogbookContextStack extends StatelessWidget {
  const _LogbookContextStack({
    required this.api,
    required this.bytesLoader,
    required this.days,
    required this.entries,
    required this.activeDayKey,
    required this.cardKeyBuilder,
    required this.onTapDay,
    required this.onOpenPass,
    required this.onWriteOrEdit,
    required this.onAiHelp,
    required this.onOpenLightbox,
  });

  final MobileApi api;
  final Future<Uint8List> Function(String url) bytesLoader;
  final List<LogbookDay> days;
  final List<LogbookEntry> entries;
  final String? activeDayKey;
  final GlobalKey Function(String dateKey) cardKeyBuilder;
  final ValueChanged<LogbookDay> onTapDay;
  final ValueChanged<LogbookDay> onOpenPass;
  final ValueChanged<LogbookDay> onWriteOrEdit;
  final ValueChanged<LogbookDay> onAiHelp;
  final Future<void> Function(
    LogbookDay day,
    List<LogbookAttachment> attachments,
    int initialIndex,
  )
  onOpenLightbox;

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _surfaceLow,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _line.withValues(alpha: 0.6)),
        ),
        child: const Text(
          'No working days selected for this week.',
          textAlign: TextAlign.center,
          style: TextStyle(color: _mute, fontSize: 13),
        ),
      );
    }

    final entriesById = {
      for (final entry in entries)
        if (entry.id != null) entry.id!: entry,
    };

    return _ContextOverlapColumn(
      children: [
        for (var i = 0; i < days.length; i++)
          Builder(
            builder: (context) {
              final day = days[i];
              final dayEntries = [
                ...day.entryIds
                    .map((id) => entriesById[id])
                    .whereType<LogbookEntry>(),
                ...entries.where(
                  (entry) =>
                      entry.date.year == day.date.year &&
                      entry.date.month == day.date.month &&
                      entry.date.day == day.date.day &&
                      !day.entryIds.contains(entry.id),
                ),
              ];
              final key = _dateKey(day.date);
              final isActive = activeDayKey == key;
              final prevActive =
                  i > 0 && activeDayKey == _dateKey(days[i - 1].date);

              return _ContextOverlapItem(
                index: i,
                isActive: isActive,
                prevActive: prevActive,
                child: KeyedSubtree(
                  key: cardKeyBuilder(key),
                  child: _ContextStackDayCard(
                    key: ValueKey('logbook-day-$key'),
                    api: api,
                    bytesLoader: bytesLoader,
                    day: day,
                    entries: dayEntries,
                    expanded: isActive,
                    onToggleExpand: () => onTapDay(day),
                    onOpenPass: () => onOpenPass(day),
                    onWriteOrEdit: () => onWriteOrEdit(day),
                    onAiHelp: () => onAiHelp(day),
                    onOpenLightbox: (atts, index) =>
                        onOpenLightbox(day, atts, index),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _ContextStackDayCard extends StatefulWidget {
  const _ContextStackDayCard({
    required this.api,
    required this.bytesLoader,
    required this.day,
    required this.entries,
    required this.expanded,
    required this.onToggleExpand,
    required this.onOpenPass,
    required this.onWriteOrEdit,
    required this.onAiHelp,
    required this.onOpenLightbox,
    super.key,
  });

  final MobileApi api;
  final Future<Uint8List> Function(String url) bytesLoader;
  final LogbookDay day;
  final List<LogbookEntry> entries;
  final bool expanded;
  final VoidCallback onToggleExpand;
  final VoidCallback onOpenPass;
  final VoidCallback onWriteOrEdit;
  final VoidCallback onAiHelp;
  final Future<void> Function(List<LogbookAttachment> atts, int idx)
  onOpenLightbox;

  @override
  State<_ContextStackDayCard> createState() => _ContextStackDayCardState();
}

class _ContextStackDayCardState extends State<_ContextStackDayCard> {
  int _slideIndex = 0;

  @override
  Widget build(BuildContext context) {
    final day = widget.day;
    final entries = widget.entries;
    final hasEntries = entries.isNotEmpty;
    final state = hasEntries && day.state != 'done' ? 'done' : day.state;
    final firstEntry = entries.isEmpty ? null : entries.first;
    final allAttachments = [for (final entry in entries) ...entry.attachments];
    final slideCount = allAttachments.length;

    final badge = switch (state) {
      'done' => (
        label: 'Logged',
        icon: Icons.check_rounded,
        bg: _loggedPillBg,
        fg: _loggedPillFg,
      ),
      'today' => (
        label: 'Today',
        icon: Icons.schedule_rounded,
        bg: _amberContainer,
        fg: _amber,
      ),
      'missing' => (
        label: 'Missing',
        icon: Icons.error_rounded,
        bg: _missingPillBg,
        fg: _missingPillFg,
      ),
      'dayoff' => (
        label: 'Day off',
        icon: Icons.weekend_rounded,
        bg: _docBlueBg,
        fg: _purple,
      ),
      _ => (
        label: 'Upcoming',
        icon: Icons.lock_rounded,
        bg: _docBlueBg,
        fg: _docBlueFg,
      ),
    };

    final borderColor = switch (state) {
      'today' => const Color(0x73F59E0B),
      'missing' => const Color(0x59E11D48),
      _ => widget.expanded ? _blue.withValues(alpha: 0.25) : _cardBorder,
    };

    final Gradient? bgGradient = switch (state) {
      'today' => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFF8EE), Colors.white, Colors.white],
      ),
      'missing' => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFF5F5), Colors.white, Colors.white],
      ),
      _ => null,
    };

    final summaryText = entries.isNotEmpty
        ? entries
              .map(
                (e) => e.description.trim().isNotEmpty
                    ? e.description.trim()
                    : e.title,
              )
              .join('\n\n')
        : switch (state) {
            'today' =>
              "Today's entry is not written yet. Add what you worked on, then attach a photo or PDF.",
            'missing' =>
              'Late entry needed. Add what you worked on or draft with AI.',
            'dayoff' => 'This date is marked as a day off.',
            _ => 'Not open yet — opens on ${_formatCardDate(day.date)}.',
          };

    final metaPillText = slideCount > 0
        ? '$slideCount ${slideCount == 1 ? 'file' : 'files'}'
        : switch (state) {
            'today' => 'Due today',
            'missing' => 'Late entry',
            'dayoff' => 'Day off',
            _ => 'Locked',
          };
    final (metaPillBg, metaPillFg) = switch (state) {
      'today' when slideCount == 0 => (
        _amberContainer.withValues(alpha: 0.7),
        _amber,
      ),
      'missing' when slideCount == 0 => (
        _missingPillBg.withValues(alpha: 0.8),
        _missingPillFg,
      ),
      _ when slideCount > 0 => (_bg, _ink),
      _ => (_bg, _subtleText),
    };

    final openMetaSuffix = slideCount > 0
        ? ' · $slideCount ${slideCount == 1 ? 'attachment' : 'attachments'}'
        : switch (state) {
            'today' => ' · Action needed',
            'missing' => ' · Needs entry',
            'dayoff' => ' · Day off',
            _ => '',
          };

    final feedbackComments = [
      for (final entry in entries)
        for (final fb in entry.feedback)
          if (fb.comment.trim().isNotEmpty) fb,
    ];

    final dayBadgeColors = switch (state) {
      'done' => (_loggedPillBg, _loggedPillFg),
      'today' => (_amberContainer, _amber),
      'missing' => (_missingPillBg, _missingPillFg),
      'dayoff' => (_docBlueBg, _purple),
      _ => (_bg, _subtleText),
    };

    return AnimatedScale(
      scale: widget.expanded ? 1.01 : 1.0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      child: Container(
        decoration: BoxDecoration(
          color: bgGradient == null ? Colors.white : null,
          gradient: bgGradient,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: borderColor,
            width: widget.expanded ? 1.25 : 1,
          ),
          boxShadow: widget.expanded
              ? _depthFloat
              : const [
                  BoxShadow(
                    color: Color(0x120B1C30),
                    blurRadius: 14,
                    offset: Offset(0, -4),
                  ),
                ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onToggleExpand,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                14,
                12,
                14,
                widget.expanded ? 14 : 20,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        key: Key('logbook-day-badge-${_dateKey(day.date)}'),
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: dayBadgeColors.$1,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _shortWeekday(day.date.weekday).toUpperCase(),
                              style: TextStyle(
                                fontFamily: 'InstrumentSans',
                                color: dayBadgeColors.$2.withValues(alpha: 0.85),
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                                height: 1.0,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${day.date.day}',
                              style: TextStyle(
                                fontFamily: 'Jost',
                                color: dayBadgeColors.$2,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _formatCardDate(day.date),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Jost',
                                color: _ink,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            if (!widget.expanded)
                              Text(
                                summaryText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'InstrumentSans',
                                  color: _subtleText,
                                  fontSize: 12,
                                  height: 1.25,
                                ),
                              )
                            else
                              Text(
                                '${day.date.year}$openMetaSuffix',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'InstrumentSans',
                                  color: _subtleText,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: badge.bg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(badge.icon, size: 14, color: badge.fg),
                                const SizedBox(width: 4),
                                Text(
                                  badge.label,
                                  style: TextStyle(
                                    fontFamily: 'InstrumentSans',
                                    color: badge.fg,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!widget.expanded && slideCount > 0) ...[
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: metaPillBg,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                metaPillText,
                                style: TextStyle(
                                  fontFamily: 'InstrumentSans',
                                  color: metaPillFg,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: widget.expanded
                        ? Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: state == 'upcoming' || state == 'dayoff'
                                ? Text(
                                    summaryText,
                                    style: const TextStyle(
                                      fontFamily: 'InstrumentSans',
                                      color: _subtleText,
                                      fontSize: 14,
                                      height: 1.45,
                                    ),
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        summaryText,
                                        textAlign: entries.isNotEmpty
                                            ? TextAlign.justify
                                            : TextAlign.start,
                                        style: const TextStyle(
                                          fontFamily: 'InstrumentSans',
                                          color: _ink,
                                          fontSize: 14,
                                          height: 1.45,
                                        ),
                                      ),
                                      if (allAttachments.isNotEmpty) ...[
                                        const SizedBox(height: 12),
                                        _ContextAttachmentCarousel(
                                          attachments: allAttachments,
                                          bytesLoader: widget.bytesLoader,
                                          activeIndex: _slideIndex,
                                          onIndexChanged: (nextIdx) => setState(
                                            () => _slideIndex = nextIdx,
                                          ),
                                          onOpenLightbox: (idx) =>
                                              widget.onOpenLightbox(
                                                allAttachments,
                                                idx,
                                              ),
                                        ),
                                      ],
                                      if (feedbackComments.isNotEmpty) ...[
                                        const SizedBox(height: 12),
                                        for (final fb in feedbackComments)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            child: _SupervisorFeedbackBox(
                                              feedback: fb,
                                            ),
                                          ),
                                      ],
                                      const SizedBox(height: 12),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: FilledButton(
                                              onPressed: state == 'done'
                                                  ? widget.onOpenPass
                                                  : widget.onWriteOrEdit,
                                              style: FilledButton.styleFrom(
                                                backgroundColor:
                                                    _surfaceMutedBtn,
                                                foregroundColor: _ink,
                                                elevation: 0,
                                                minimumSize: const Size(0, 40),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                                textStyle: const TextStyle(
                                                  fontFamily: 'InstrumentSans',
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              child: Text(
                                                state == 'done'
                                                    ? 'View details'
                                                    : state == 'missing'
                                                    ? 'Add late entry'
                                                    : 'Write entry',
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: FilledButton.icon(
                                              onPressed:
                                                  (firstEntry != null &&
                                                      !firstEntry.editable)
                                                  ? widget.onOpenPass
                                                  : widget.onAiHelp,
                                              icon: const Icon(
                                                Icons.auto_awesome_rounded,
                                                size: 16,
                                              ),
                                              label: const Text('AI help'),
                                              style: FilledButton.styleFrom(
                                                backgroundColor: _ctaBlue,
                                                foregroundColor: Colors.white,
                                                elevation: 0,
                                                minimumSize: const Size(0, 40),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(12),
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
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ContextAttachmentCarousel extends StatelessWidget {
  const _ContextAttachmentCarousel({
    required this.attachments,
    required this.bytesLoader,
    required this.activeIndex,
    required this.onIndexChanged,
    required this.onOpenLightbox,
  });

  final List<LogbookAttachment> attachments;
  final Future<Uint8List> Function(String url) bytesLoader;
  final int activeIndex;
  final ValueChanged<int> onIndexChanged;
  final ValueChanged<int> onOpenLightbox;

  @override
  Widget build(BuildContext context) {
    final total = attachments.length;
    final safeIdx = activeIndex.clamp(0, total - 1);
    final current = attachments[safeIdx];
    final hasMany = total > 1;
    final style = _attachmentStyle(current);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              InkWell(
                onTap: () => onOpenLightbox(safeIdx),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (style.isImage && current.url.isNotEmpty)
                      Container(
                        height: 112,
                        decoration: const BoxDecoration(
                          color: _bg,
                          border: Border(
                            bottom: BorderSide(color: _cardBorder),
                          ),
                        ),
                        child: FutureBuilder<Uint8List>(
                          future: bytesLoader(current.url),
                          builder: (context, snapshot) {
                            if (snapshot.hasData) {
                              return Image.memory(
                                snapshot.data!,
                                fit: BoxFit.cover,
                                alignment: Alignment.topCenter,
                                errorBuilder: (_, _, _) => _docCover(
                                  style,
                                  current.name,
                                ),
                              );
                            }
                            if (snapshot.hasError) {
                              return _docCover(style, current.name);
                            }
                            return const Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            );
                          },
                        ),
                      )
                    else
                      _docCover(style, current.name),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 40,
                            decoration: BoxDecoration(
                              color: style.tileBg,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(style.icon, size: 16, color: style.tileFg),
                                const SizedBox(height: 2),
                                Text(
                                  style.tag,
                                  style: TextStyle(
                                    color: style.tileFg,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _middleEllipsis(current.name, 26),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'InstrumentSans',
                                    color: _ink,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  style.typeLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'InstrumentSans',
                                    color: _subtleText,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.open_in_full_rounded,
                            size: 16,
                            color: Color(0xFF8E8E93),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (hasMany) ...[
                Positioned(
                  left: 8,
                  top: 22,
                  child: _SlideNavButton(
                    icon: Icons.chevron_left_rounded,
                    onTap: () => onIndexChanged((safeIdx - 1 + total) % total),
                  ),
                ),
                Positioned(
                  right: 8,
                  top: 22,
                  child: _SlideNavButton(
                    icon: Icons.chevron_right_rounded,
                    onTap: () => onIndexChanged((safeIdx + 1) % total),
                  ),
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${safeIdx + 1} / $total',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (hasMany)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFFFAFAFC),
                border: Border(top: BorderSide(color: _cardBorder)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _middleEllipsis(current.name, 28),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _subtleText,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < total; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Container(
                          width: i == safeIdx ? 8 : 6,
                          height: i == safeIdx ? 8 : 6,
                          decoration: BoxDecoration(
                            color: i == safeIdx ? _ink : _line,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _docCover(
    ({
      bool isImage,
      Color tileBg,
      Color tileFg,
      IconData icon,
      String tag,
      String typeLabel,
    })
    style,
    String fileName,
  ) {
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 40),
      decoration: const BoxDecoration(
        color: _surfaceLow,
        border: Border(bottom: BorderSide(color: _cardBorder)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: style.tileBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(style.icon, size: 18, color: style.tileFg),
          ),
          const SizedBox(height: 4),
          Text(
            _middleEllipsis(fileName, 28),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'InstrumentSans',
              color: _ink,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  static ({
    bool isImage,
    Color tileBg,
    Color tileFg,
    IconData icon,
    String tag,
    String typeLabel,
  })
  _attachmentStyle(LogbookAttachment att) {
    final lower = att.name.toLowerCase();
    final isPdf = att.kind == 'pdf' || lower.endsWith('.pdf');
    final isDoc =
        att.kind == 'doc' || lower.endsWith('.doc') || lower.endsWith('.docx');
    if (isPdf) {
      return (
        isImage: false,
        tileBg: _missingPillBg,
        tileFg: _missingPillFg,
        icon: Icons.picture_as_pdf_rounded,
        tag: 'PDF',
        typeLabel: 'PDF document · Tap to open',
      );
    }
    if (isDoc) {
      return (
        isImage: false,
        tileBg: _docBlueBg,
        tileFg: _docBlueFg,
        icon: Icons.description_rounded,
        tag: 'DOC',
        typeLabel: 'Word document · Tap to open',
      );
    }
    return (
      isImage: true,
      tileBg: _imgPurpleBg,
      tileFg: _imgPurpleFg,
      icon: Icons.image_rounded,
      tag: 'IMG',
      typeLabel: 'Image · Tap to open',
    );
  }
}

class _SupervisorFeedbackBox extends StatelessWidget {
  const _SupervisorFeedbackBox({required this.feedback});

  final LogbookFeedback feedback;

  @override
  Widget build(BuildContext context) {
    final reviewer = (feedback.reviewer ?? 'Supervisor').trim();
    final initial = reviewer.isEmpty ? 'S' : reviewer[0].toUpperCase();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _feedbackBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            margin: const EdgeInsets.only(top: 2),
            decoration: const BoxDecoration(
              color: _feedbackAccent,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initial,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Supervisor feedback',
                  style: TextStyle(
                    color: _feedbackAccent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  feedback.comment.trim(),
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SlideNavButton extends StatelessWidget {
  const _SlideNavButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.95),
      shape: const CircleBorder(side: BorderSide(color: _cardBorder)),
      elevation: 2,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon, size: 18, color: _ink),
        ),
      ),
    );
  }
}

class _AttachmentLightboxDialog extends StatefulWidget {
  const _AttachmentLightboxDialog({
    required this.api,
    required this.bytesLoader,
    required this.dayTitle,
    required this.supervisorStatus,
    required this.attachments,
    required this.initialIndex,
  });

  final MobileApi api;
  final Future<Uint8List> Function(String url) bytesLoader;
  final String dayTitle;
  final EntryStatus supervisorStatus;
  final List<LogbookAttachment> attachments;
  final int initialIndex;

  @override
  State<_AttachmentLightboxDialog> createState() =>
      _AttachmentLightboxDialogState();
}

class _AttachmentLightboxDialogState extends State<_AttachmentLightboxDialog> {
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.attachments[_index];
    final statusLabel = switch (widget.supervisorStatus) {
      EntryStatus.validated => 'Supervisor: Validated',
      EntryStatus.revision => 'Supervisor: Needs review',
      _ => 'Supervisor: Pending',
    };
    final style = _ContextAttachmentCarousel._attachmentStyle(current);

    return Dialog(
      key: const Key('logbook-lightbox-dialog'),
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 390),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _surfaceLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _line.withValues(alpha: 0.6)),
            boxShadow: _depthFloat,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.6,
                  minHeight: 220,
                ),
                width: double.infinity,
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(14),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    if (style.isImage && current.url.isNotEmpty)
                      Center(
                        child: FutureBuilder<Uint8List>(
                          future: widget.bytesLoader(current.url),
                          builder: (context, snapshot) {
                            if (snapshot.hasData) {
                              return Image.memory(
                                snapshot.data!,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) =>
                                    _docFallback(style, current),
                              );
                            }
                            if (snapshot.hasError) {
                              return _docFallback(style, current);
                            }
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          },
                        ),
                      )
                    else
                      _docFallback(style, current),
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _card,
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x14000000),
                                  blurRadius: 6,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Text(
                              statusLabel,
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Material(
                            color: _ink,
                            shape: const CircleBorder(),
                            child: InkWell(
                              onTap: () => Navigator.pop(context),
                              customBorder: const CircleBorder(),
                              child: const SizedBox(
                                width: 36,
                                height: 36,
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            current.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${_index + 1} of ${widget.attachments.length} · ${widget.dayTitle} · ${style.tag}',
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
                    if (widget.attachments.length > 1) ...[
                      const SizedBox(width: 8),
                      Material(
                        color: _card,
                        shape: const CircleBorder(
                          side: BorderSide(color: _line),
                        ),
                        child: InkWell(
                          onTap: () => setState(() {
                            _index =
                                (_index - 1 + widget.attachments.length) %
                                widget.attachments.length;
                          }),
                          customBorder: const CircleBorder(),
                          child: const SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.chevron_left_rounded,
                              size: 18,
                              color: _ink,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Material(
                        color: _card,
                        shape: const CircleBorder(
                          side: BorderSide(color: _line),
                        ),
                        child: InkWell(
                          onTap: () => setState(() {
                            _index = (_index + 1) % widget.attachments.length;
                          }),
                          customBorder: const CircleBorder(),
                          child: const SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: _ink,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _docFallback(
    ({
      bool isImage,
      Color tileBg,
      Color tileFg,
      IconData icon,
      String tag,
      String typeLabel,
    })
    style,
    LogbookAttachment att,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 62, 20, 20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: style.tileBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(style.icon, color: style.tileFg, size: 28),
          ),
          const SizedBox(height: 12),
          Text(
            att.name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _ink,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          if (att.url.isNotEmpty)
            FilledButton.icon(
              onPressed: () {
                final navigator = Navigator.of(context);
                navigator.pop();
                navigator.push(
                  MaterialPageRoute<void>(
                    builder: (_) => LogbookAttachmentViewer(
                      api: widget.api,
                      attachment: att,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Open full file'),
              style: FilledButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
            ),
        ],
      ),
    );
  }
}

class _LogbookPassPagerModal extends StatefulWidget {
  const _LogbookPassPagerModal({
    required this.api,
    required this.bytesLoader,
    required this.plan,
    required this.week,
    required this.initialDay,
    required this.entries,
    required this.onCreateForDay,
    required this.onEditEntry,
    required this.onOpenLightbox,
    this.onWeekChanged,
  });

  final MobileApi api;
  final Future<Uint8List> Function(String url) bytesLoader;
  final LogbookPlan plan;
  final LogbookWeek week;
  final LogbookDay initialDay;
  final List<LogbookEntry> entries;
  final ValueChanged<int>? onWeekChanged;
  final Future<LogbookEntry?> Function(
    DateTime date,
    int weekNo, {
    bool aiFocus,
  })
  onCreateForDay;
  final Future<LogbookEntry?> Function(LogbookEntry entry, {bool aiFocus})
  onEditEntry;
  final Future<void> Function(
    LogbookDay day,
    List<LogbookAttachment> atts,
    int index,
  )
  onOpenLightbox;

  @override
  State<_LogbookPassPagerModal> createState() => _LogbookPassPagerModalState();
}

class _LogbookPassPagerModalState extends State<_LogbookPassPagerModal> {
  late LogbookWeek _currentWeek;
  late PageController _pageController;
  final List<PageController> _retiredControllers = [];
  late int _dayIndex;
  int? _prevWeekNumber;
  int? _nextWeekNumber;
  int _weekTransitionDir = 0;
  bool _switchingWeek = false;
  bool _hapticFiredForEdge = false;

  int get _hasPrevOffset => _prevWeekNumber != null ? 1 : 0;

  @override
  void initState() {
    super.initState();
    _currentWeek = widget.week;
    _computeAdjacentWeeks();
    final idx = _currentWeek.days.indexWhere(
      (d) => _dateKey(d.date) == _dateKey(widget.initialDay.date),
    );
    _dayIndex = idx >= 0 ? idx : 0;
    _pageController = PageController(
      initialPage: _dayIndex + _hasPrevOffset,
      viewportFraction: 0.90,
    );
  }

  void _computeAdjacentWeeks() {
    final weekIdx = widget.plan.weeks.indexWhere(
      (w) => w.number == _currentWeek.number,
    );
    _prevWeekNumber = weekIdx > 0
        ? widget.plan.weeks[weekIdx - 1].number
        : null;
    _nextWeekNumber = weekIdx >= 0 && weekIdx < widget.plan.weeks.length - 1
        ? widget.plan.weeks[weekIdx + 1].number
        : null;
  }

  void _switchToWeek(int targetWeekNumber, {required int direction}) {
    if (_switchingWeek || !mounted) return;
    final targetWeek = widget.plan.weeks
        .where((w) => w.number == targetWeekNumber)
        .firstOrNull;
    if (targetWeek == null) return;

    _switchingWeek = true;
    _hapticFiredForEdge = false;
    HapticFeedback.mediumImpact();

    final oldController = _pageController;
    setState(() {
      _currentWeek = targetWeek;
      _weekTransitionDir = direction;
      _computeAdjacentWeeks();
      _dayIndex = direction < 0 && targetWeek.days.isNotEmpty
          ? targetWeek.days.length - 1
          : 0;
      _pageController = PageController(
        initialPage: _dayIndex + _hasPrevOffset,
        viewportFraction: 0.90,
      );
    });
    _retiredControllers.add(oldController);
    widget.onWeekChanged?.call(targetWeek.number);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _switchingWeek = false;
    });
  }

  @override
  void dispose() {
    for (final controller in _retiredControllers) {
      controller.dispose();
    }
    _retiredControllers.clear();
    _pageController.dispose();
    super.dispose();
  }

  List<LogbookEntry> _entriesForDay(LogbookDay day) {
    final byId = widget.entries.where(
      (entry) => entry.id != null && day.entryIds.contains(entry.id),
    );
    final byDate = widget.entries.where(
      (entry) =>
          entry.date.year == day.date.year &&
          entry.date.month == day.date.month &&
          entry.date.day == day.date.day &&
          !day.entryIds.contains(entry.id),
    );
    return [...byId, ...byDate];
  }

  Future<void> _deleteAttachment(
    LogbookEntry entry,
    LogbookAttachment attachment,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove attachment?'),
        content: Text('Remove ${attachment.name} from this entry?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || entry.id == null) return;
    try {
      await widget.api.deleteLogbookAttachment(
        entryId: entry.id!,
        attachmentId: attachment.id,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        showAppFeedbackSnackBar(
          context,
          message: friendlyErrorMessage(
            error,
            fallback: 'Could not remove attachment.',
          ),
          tone: AppFeedbackTone.error,
        );
      }
    }
  }

  double _currentPageOrInitial() {
    if (_pageController.hasClients &&
        _pageController.position.hasContentDimensions) {
      return _pageController.page ?? (_dayIndex + _hasPrevOffset).toDouble();
    }
    return (_dayIndex + _hasPrevOffset).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final days = _currentWeek.days;
    final totalPages =
        days.length + _hasPrevOffset + (_nextWeekNumber != null ? 1 : 0);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.92,
      decoration: const BoxDecoration(
        color: _surfaceLow,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: AnimatedSwitcher(
          duration: reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 300),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            if (_weekTransitionDir == 0 || reducedMotion) {
              return FadeTransition(opacity: animation, child: child);
            }
            final isIncoming =
                child.key == ValueKey('pass-week-${_currentWeek.number}');
            final offset = isIncoming
                ? Offset(0.18 * _weekTransitionDir, 0)
                : Offset(-0.14 * _weekTransitionDir, 0);
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: offset,
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: Column(
            key: ValueKey('pass-week-${_currentWeek.number}'),
            children: [
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Material(
                      color: _card,
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: _line.withValues(alpha: 0.6),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.chevron_left_rounded, size: 17),
                              SizedBox(width: 2),
                              Text(
                                'Back',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            'WEEK ${_currentWeek.number}',
                            style: const TextStyle(
                              color: _blue,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.8,
                            ),
                          ),
                          Text(
                            '${_formatShortDate(_currentWeek.start)} – ${_formatShortDate(_currentWeek.end)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 64),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    for (var i = 0; i < days.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: _WeekStripDayButton(
                          day: days[i],
                          selected: i == _dayIndex,
                          onTap: () {
                            setState(() => _dayIndex = i);
                            _pageController.animateToPage(
                              i + _hasPrevOffset,
                              duration: const Duration(milliseconds: 260),
                              curve: Curves.easeOutCubic,
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (notification.depth != 0 || _switchingWeek) {
                      return false;
                    }
                    final page = _currentPageOrInitial();
                    if (notification is ScrollUpdateNotification) {
                      final prevProgress = _prevWeekNumber != null
                          ? (1.0 - page).clamp(0.0, 1.0)
                          : 0.0;
                      final nextProgress = _nextWeekNumber != null
                          ? (page - (totalPages - 2)).clamp(0.0, 1.0)
                          : 0.0;
                      final edgeProgress = math.max(prevProgress, nextProgress);
                      if (edgeProgress >= 0.85 && !_hapticFiredForEdge) {
                        _hapticFiredForEdge = true;
                        HapticFeedback.selectionClick();
                      } else if (edgeProgress < 0.5) {
                        _hapticFiredForEdge = false;
                      }
                    } else if (notification is ScrollEndNotification) {
                      if (_prevWeekNumber != null && page <= 0.12) {
                        final target = _prevWeekNumber!;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _switchToWeek(target, direction: -1);
                        });
                      } else if (_nextWeekNumber != null &&
                          page >= totalPages - 1.12) {
                        final target = _nextWeekNumber!;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _switchToWeek(target, direction: 1);
                        });
                      }
                    }
                    return false;
                  },
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: totalPages,
                    onPageChanged: (pageIdx) {
                      final nextDayIdx = pageIdx - _hasPrevOffset;
                      if (nextDayIdx >= 0 &&
                          nextDayIdx < days.length &&
                          nextDayIdx != _dayIndex) {
                        setState(() => _dayIndex = nextDayIdx);
                        HapticFeedback.selectionClick();
                      }
                    },
                    itemBuilder: (context, pageIdx) {
                      if (_prevWeekNumber != null && pageIdx == 0) {
                        return AnimatedBuilder(
                          animation: _pageController,
                          builder: (context, _) {
                            final pull = (1.0 - _currentPageOrInitial())
                                .clamp(0.0, 1.0);
                            return _WeekJumpPassCard(
                              key: const Key('week-jump-prev'),
                              label: 'Previous week',
                              weekNumber: _prevWeekNumber!,
                              icon: Icons.arrow_back_rounded,
                              isPrevious: true,
                              pullProgress: pull,
                              onJump: () => _switchToWeek(
                                _prevWeekNumber!,
                                direction: -1,
                              ),
                            );
                          },
                        );
                      }
                      final dayIdx = pageIdx - _hasPrevOffset;
                      if (dayIdx >= days.length && _nextWeekNumber != null) {
                        return AnimatedBuilder(
                          animation: _pageController,
                          builder: (context, _) {
                            final pull =
                                (_currentPageOrInitial() - (totalPages - 2))
                                    .clamp(0.0, 1.0);
                            return _WeekJumpPassCard(
                              key: const Key('week-jump-next'),
                              label: 'Next week',
                              weekNumber: _nextWeekNumber!,
                              icon: Icons.arrow_forward_rounded,
                              isPrevious: false,
                              pullProgress: pull,
                              onJump: () => _switchToWeek(
                                _nextWeekNumber!,
                                direction: 1,
                              ),
                            );
                          },
                        );
                      }
                      final day = days[dayIdx];
                      final dayEntries = _entriesForDay(day);
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: _DayWalletPassPage(
                          api: widget.api,
                          bytesLoader: widget.bytesLoader,
                          day: day,
                          entries: dayEntries,
                          onCreate: (aiFocus) async {
                            final saved = await widget.onCreateForDay(
                              day.date,
                              _currentWeek.number,
                              aiFocus: aiFocus,
                            );
                            if (saved != null && context.mounted) {
                              Navigator.pop(context, saved);
                            }
                          },
                          onEdit: (entry, aiFocus) async {
                            final saved = await widget.onEditEntry(
                              entry,
                              aiFocus: aiFocus,
                            );
                            if (saved != null && context.mounted) {
                              Navigator.pop(context, saved);
                            }
                          },
                          onDeleteAttachment: _deleteAttachment,
                          onOpenLightbox: (atts, idx) =>
                              widget.onOpenLightbox(day, atts, idx),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeekStripDayButton extends StatelessWidget {
  const _WeekStripDayButton({
    required this.day,
    required this.selected,
    required this.onTap,
  });

  final LogbookDay day;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeColor = switch (day.state) {
      'done' => _ink,
      'today' => _amber,
      'missing' => _red,
      _ => _blue,
    };
    final dotColor = switch (day.state) {
      'done' => selected ? _greenContainer : _green,
      'today' => selected ? _amberContainer : _amber,
      'missing' => selected ? _redContainer : _red,
      _ => selected ? Colors.white70 : _line,
    };

    return Material(
      color: selected ? activeColor : _card,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: selected
                ? null
                : Border.all(color: _line.withValues(alpha: 0.65)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _shortWeekday(day.date.weekday).toUpperCase(),
                style: TextStyle(
                  color: selected ? Colors.white70 : _mute,
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${day.date.day}',
                style: TextStyle(
                  color: selected ? Colors.white : _ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeekJumpPassCard extends StatelessWidget {
  const _WeekJumpPassCard({
    required this.label,
    required this.weekNumber,
    required this.icon,
    required this.isPrevious,
    required this.pullProgress,
    required this.onJump,
    super.key,
  });

  final String label;
  final int weekNumber;
  final IconData icon;
  final bool isPrevious;
  final double pullProgress;
  final VoidCallback onJump;

  @override
  Widget build(BuildContext context) {
    final t = pullProgress.clamp(0.0, 1.0);
    final isReady = t >= 0.78;
    final dashColor = Color.lerp(_line, _blue, t) ?? _line;
    final bgColor =
        Color.lerp(
          _card.withValues(alpha: 0.72),
          const Color(0xFFEAF2FF),
          t,
        ) ??
        _card;
    final arrowShift = (isPrevious ? -1.0 : 1.0) * 8.0 * t;

    return Align(
      alignment: isPrevious ? Alignment.centerRight : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: 0.50,
        heightFactor: 1.0,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Transform.scale(
            scale: 0.95 + 0.05 * t,
            child: CustomPaint(
              painter: _DashedRRectPainter(
                color: dashColor,
                radius: 26,
                strokeWidth: 1.3 + 0.4 * t,
              ),
              child: Container(
                key: Key('week-jump-card-$weekNumber'),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(26),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 20,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Transform.translate(
                      offset: Offset(arrowShift, 0),
                      child: Transform.scale(
                        scale: 1.0 + 0.16 * t,
                        child: Icon(icon, size: 26, color: _blue),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: onJump,
                      style: FilledButton.styleFrom(
                        backgroundColor: isReady ? _blue : _surfaceContainer,
                        foregroundColor: isReady ? Colors.white : _blue,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      child: Text(
                        'Go to W$weekNumber',
                        style: const TextStyle(
                          fontSize: 12.5,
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
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter({
    required this.color,
    required this.radius,
    this.strokeWidth = 1.3,
  });

  final Color color;
  final double radius;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeWidth / 2),
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    const dashLength = 6.0;
    const dashGap = 5.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + dashGap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.radius != radius ||
      oldDelegate.strokeWidth != strokeWidth;
}

class _DayWalletPassPage extends StatelessWidget {
  const _DayWalletPassPage({
    required this.api,
    required this.bytesLoader,
    required this.day,
    required this.entries,
    required this.onCreate,
    required this.onEdit,
    required this.onDeleteAttachment,
    required this.onOpenLightbox,
  });

  final MobileApi api;
  final Future<Uint8List> Function(String url) bytesLoader;
  final LogbookDay day;
  final List<LogbookEntry> entries;
  final ValueChanged<bool> onCreate;
  final void Function(LogbookEntry entry, bool aiFocus) onEdit;
  final Future<void> Function(LogbookEntry entry, LogbookAttachment att)
  onDeleteAttachment;
  final Future<void> Function(List<LogbookAttachment> atts, int idx)
  onOpenLightbox;

  @override
  Widget build(BuildContext context) {
    final hasEntries = entries.isNotEmpty;
    final state = hasEntries && day.state != 'done' ? 'done' : day.state;
    final firstEntry = entries.isEmpty ? null : entries.first;
    final allAttachments = [
      for (final entry in entries)
        for (final att in entry.attachments) (entry, att),
    ];
    final flatAttachments = [for (final pair in allAttachments) pair.$2];

    final passTheme = switch (state) {
      'done' => (
        frameBorder: _line.withValues(alpha: 0.6),
        headerWash: _card,
        eyebrow: _mute,
        statusBg: _greenContainer.withValues(alpha: 0.45),
        statusFg: _onGreenContainer,
        statusIcon: Icons.check_rounded,
        statusLabel: 'Hours logged',
        hours: '8h 00m',
      ),
      'today' => (
        frameBorder: _amber.withValues(alpha: 0.5),
        headerWash: _amberContainer.withValues(alpha: 0.35),
        eyebrow: _amber,
        statusBg: _amberContainer,
        statusFg: _onAmberContainer,
        statusIcon: Icons.schedule_rounded,
        statusLabel: 'Pending entry',
        hours: '0h 00m',
      ),
      'missing' => (
        frameBorder: _red.withValues(alpha: 0.45),
        headerWash: _redContainer.withValues(alpha: 0.25),
        eyebrow: _red,
        statusBg: _redContainer,
        statusFg: _onRedContainer,
        statusIcon: Icons.error_outline_rounded,
        statusLabel: 'Late · Missing',
        hours: '0h 00m',
      ),
      _ => (
        frameBorder: _blue.withValues(alpha: 0.3),
        headerWash: _surfaceContainer.withValues(alpha: 0.65),
        eyebrow: _blue,
        statusBg: _surfaceContainer,
        statusFg: _blue,
        statusIcon: Icons.event_rounded,
        statusLabel: state == 'dayoff' ? 'Day off' : 'Upcoming',
        hours: '—',
      ),
    };

    return Container(
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: passTheme.frameBorder),
        boxShadow: _depthFloat,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            color: passTheme.headerWash,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _fullWeekday(day.date.weekday).toUpperCase(),
                        style: TextStyle(
                          color: passTheme.eyebrow,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatShortDate(day.date),
                        style: const TextStyle(
                          color: _ink,
                          fontFamily: 'Jost',
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'HOURS',
                      style: TextStyle(
                        color: passTheme.eyebrow,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      passTheme.hours,
                      style: const TextStyle(
                        color: _ink,
                        fontFamily: 'SourceCodePro',
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(height: 1, color: _line.withValues(alpha: 0.5)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: passTheme.statusBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            passTheme.statusIcon,
                            size: 14,
                            color: passTheme.statusFg,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            passTheme.statusLabel,
                            style: TextStyle(
                              color: passTheme.statusFg,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (firstEntry != null)
                      _SupervisorStatusPill(status: firstEntry.status),
                  ],
                ),
                const SizedBox(height: 14),
                if (state == 'today' && entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Column(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: _amberContainer,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.edit_note_rounded,
                            color: _onAmberContainer,
                            size: 24,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Nothing logged yet',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Add your tasks and reflections for today before submitting.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: _mute, fontSize: 13),
                        ),
                      ],
                    ),
                  )
                else ...[
                  Text(
                    'DAILY SUMMARY',
                    style: TextStyle(
                      color: passTheme.eyebrow,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (entries.isEmpty)
                    const Text(
                      'No logbook entry written yet.',
                      style: TextStyle(color: _mute, fontSize: 14),
                    )
                  else
                    for (final entry in entries) ...[
                      Text(
                        entry.description,
                        textAlign: TextAlign.justify,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),
                      if (entry.feedback.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        for (final fb in entry.feedback)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _surfaceLow,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: _line.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  fb.reviewer ?? 'Company supervisor',
                                  style: const TextStyle(
                                    color: _ink,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  fb.comment,
                                  style: const TextStyle(
                                    color: _mute,
                                    fontSize: 13,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  if (allAttachments.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${allAttachments.length} ${allAttachments.length == 1 ? 'attachment' : 'attachments'}',
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              onOpenLightbox(flatAttachments, 0),
                          style: TextButton.styleFrom(
                            foregroundColor: _ink,
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Inspect all',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    GridView.count(
                      padding: EdgeInsets.zero,
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.15,
                      children: [
                        for (var i = 0; i < allAttachments.length; i++)
                          _PassAttachmentTile(
                            bytesLoader: bytesLoader,
                            attachment: allAttachments[i].$2,
                            canDelete: allAttachments[i].$1.editable,
                            onOpen: () =>
                                onOpenLightbox(flatAttachments, i),
                            onDelete: () => onDeleteAttachment(
                              allAttachments[i].$1,
                              allAttachments[i].$2,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
          if (entries.isEmpty && state != 'upcoming' && state != 'dayoff')
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => onCreate(false),
                      icon: Icon(
                        state == 'missing'
                            ? Icons.edit_calendar_rounded
                            : Icons.add_circle_outline_rounded,
                        size: 18,
                      ),
                      label: Text(
                        state == 'missing' ? 'Submit late entry' : 'Add entry',
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: state == 'missing' ? _red : _amber,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => onCreate(true),
                    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: const Text('AI'),
                    style: FilledButton.styleFrom(
                      backgroundColor: state == 'missing'
                          ? _redContainer
                          : _amberContainer,
                      foregroundColor: state == 'missing'
                          ? _onRedContainer
                          : _onAmberContainer,
                      elevation: 0,
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (firstEntry != null && firstEntry.editable)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => onEdit(firstEntry, false),
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  label: const Text('Edit entry'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _ink,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SupervisorStatusPill extends StatelessWidget {
  const _SupervisorStatusPill({required this.status});

  final EntryStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, fg, bg) = switch (status) {
      EntryStatus.validated => (
        'Supervisor: Validated',
        _onGreenContainer,
        _greenContainer.withValues(alpha: 0.5),
      ),
      EntryStatus.revision => (
        'Supervisor: Needs review',
        _onAmberContainer,
        _amberContainer,
      ),
      _ => ('Supervisor: Pending', _blue, _surfaceContainer),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _PassAttachmentTile extends StatelessWidget {
  const _PassAttachmentTile({
    required this.bytesLoader,
    required this.attachment,
    required this.canDelete,
    required this.onOpen,
    required this.onDelete,
  });

  final Future<Uint8List> Function(String url) bytesLoader;
  final LogbookAttachment attachment;
  final bool canDelete;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _surfaceLow,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _line.withValues(alpha: 0.5)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (attachment.kind == 'image' && attachment.url.isNotEmpty)
                FutureBuilder<Uint8List>(
                  future: bytesLoader(attachment.url),
                  builder: (context, snapshot) {
                    if (snapshot.hasData) {
                      return Image.memory(
                        snapshot.data!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.broken_image_outlined,
                          color: _mute,
                        ),
                      );
                    }
                    if (snapshot.hasError) {
                      return const Icon(
                        Icons.broken_image_outlined,
                        color: _mute,
                      );
                    }
                    return const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    );
                  },
                )
              else
                Center(
                  child: Icon(
                    attachment.kind == 'pdf'
                        ? Icons.picture_as_pdf_outlined
                        : Icons.description_outlined,
                    color: _blue,
                    size: 30,
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  color: Colors.black.withValues(alpha: 0.65),
                  child: Text(
                    attachment.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
              if (canDelete)
                Positioned(
                  top: 4,
                  right: 4,
                  child: IconButton(
                    onPressed: onDelete,
                    tooltip: 'Remove attachment',
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.92),
                      foregroundColor: _red,
                    ),
                    icon: const Icon(Icons.close_rounded, size: 15),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry});

  final LogbookEntry entry;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final isToday =
        entry.date.year == today.year &&
        entry.date.month == today.month &&
        entry.date.day == today.day;
    final style = switch (entry.status) {
      EntryStatus.draft => (label: 'Draft', color: _mute, bg: _bg),
      EntryStatus.waiting => (
        label: 'Waiting review',
        color: _blue,
        bg: const Color(0xFFE8EDFF),
      ),
      EntryStatus.revision => (
        label: 'Needs revision',
        color: _red,
        bg: const Color(0xFFFFE4EA),
      ),
      EntryStatus.validated => (
        label: 'Validated',
        color: _green,
        bg: const Color(0xFFDFF6EE),
      ),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _cardBorder),
        boxShadow: _depthCard,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 62,
            height: 70,
            decoration: BoxDecoration(
              color: entry.attachmentCount == 0
                  ? _amberContainer
                  : const Color(0xFFE5F0FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: entry.attachmentCount == 0
                    ? const Color(0x339E4700)
                    : const Color(0x330058BC),
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  entry.attachmentCount == 0
                      ? Icons.add_photo_alternate_outlined
                      : Icons.attach_file_rounded,
                  color: entry.attachmentCount == 0 ? _amber : _blue,
                  size: 23,
                ),
                const SizedBox(height: 4),
                Text(
                  entry.attachmentCount == 0
                      ? 'No files'
                      : '${entry.attachmentCount} ${entry.attachmentCount == 1 ? 'file' : 'files'}',
                  maxLines: 1,
                  style: TextStyle(
                    color: entry.attachmentCount == 0
                        ? _onAmberContainer
                        : _blue,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (isToday)
                      const _StatusPill(
                        label: 'Today',
                        color: Colors.white,
                        background: _amber,
                      ),
                    Text(
                      '${_shortWeekday(entry.date.weekday).toUpperCase()} ${entry.date.day.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        color: _onAmberContainer,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    _StatusPill(
                      label: style.label,
                      color: style.color,
                      background: style.bg,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _formatCardDate(entry.date),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  entry.description.isEmpty
                      ? 'No entry description'
                      : entry.description,
                  textAlign: entry.description.isEmpty
                      ? TextAlign.start
                      : TextAlign.justify,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _mute,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Week ${entry.week}',
                  style: const TextStyle(
                    color: _mute,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.dotColor,
    super.key,
  });

  final String label;
  final int count;
  final Color? dotColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _blue : Colors.white,
      borderRadius: BorderRadius.circular(999),
      elevation: 0.5,
      shadowColor: const Color(0x140B1C30),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: selected
                ? null
                : Border.all(color: _line.withValues(alpha: 0.6)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dotColor != null) ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.9)
                        : dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : _ink,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.black.withValues(alpha: 0.2)
                      : _surfaceContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: selected ? Colors.white : _mute,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    height: 1.0,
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

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

Color _plannedDayBarColor(String state) => switch (state) {
  'done' => _green,
  'missing' => _red,
  'today' => _amber,
  'dayoff' => _purple,
  _ => _line.withValues(alpha: 0.6),
};

String _dateKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String _shortWeekday(int weekday) =>
    const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][weekday - 1];

String _fullWeekday(int weekday) => const [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
][weekday - 1];

String _shortMonth(int month) => const [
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
][month - 1];

String _formatShortDate(DateTime date) =>
    '${date.day} ${_shortMonth(date.month)} ${date.year}';

String _formatCardDate(DateTime date) =>
    '${_fullWeekday(date.weekday)}, ${date.day.toString().padLeft(2, '0')} ${_shortMonth(date.month)}';

String _middleEllipsis(String value, int maxLen) {
  if (value.length <= maxLen) return value;
  final keep = math.max(6, (maxLen - 3) ~/ 2);
  return '${value.substring(0, math.min(value.length, keep + 2))}...${value.substring(math.max(0, value.length - (keep + 4)))}';
}

class _LogbookDayPillBar extends StatelessWidget {
  const _LogbookDayPillBar({
    required this.days,
    required this.activeKey,
    required this.onSelectDay,
  });

  final List<LogbookDay> days;
  final String? activeKey;
  final ValueChanged<LogbookDay> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final compact = days.length >= 6;
    final pillWidth = compact ? 42.0 : 50.0;
    final fontSize = compact ? 11.0 : 12.5;
    const gap = 2.0;
    final foundIdx = activeKey == null
        ? 0
        : days.indexWhere((d) => _dateKey(d.date) == activeKey);
    final activeIdx = foundIdx < 0 ? 0 : foundIdx;
    final totalWidth =
        days.length * pillWidth + math.max(0, days.length - 1) * gap;

    void selectAtDx(double dx) {
      if (days.isEmpty) return;
      final idx = (dx / (pillWidth + gap)).floor().clamp(0, days.length - 1);
      if (idx != activeIdx) {
        onSelectDay(days[idx]);
      }
    }

    return ClipRRect(
      key: const Key('logbook-day-pill-bar'),
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _line.withValues(alpha: 0.6)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x180B1C30),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (details) =>
                  selectAtDx(details.localPosition.dx),
              onHorizontalDragUpdate: (details) =>
                  selectAtDx(details.localPosition.dx),
              child: SizedBox(
                width: totalWidth,
                height: 30,
                child: Stack(
                  children: [
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      left: activeIdx * (pillWidth + gap),
                      top: 0,
                      bottom: 0,
                      width: pillWidth,
                      child: Container(
                        decoration: BoxDecoration(
                          color: _surfaceContainer,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x14000000),
                              blurRadius: 4,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < days.length; i++) ...[
                          if (i > 0) const SizedBox(width: gap),
                          GestureDetector(
                            key: ValueKey(
                              'logbook-day-pill-${_dateKey(days[i].date)}',
                            ),
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onSelectDay(days[i]),
                            child: SizedBox(
                              width: pillWidth,
                              height: 30,
                              child: Center(
                                child: Text(
                                  _shortWeekday(days[i].date.weekday),
                                  style: TextStyle(
                                    fontFamily: 'InstrumentSans',
                                    color: i == activeIdx ? _ink : _mute,
                                    fontSize: fontSize,
                                    fontWeight: i == activeIdx
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    height: 1.0,
                                  ),
                                ),
                              ),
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
        ),
      ),
    );
  }
}
