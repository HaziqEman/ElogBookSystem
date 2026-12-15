import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/logbook_plan.dart';

enum _DailyBriefFilter { all, overdue, logbook, history }

class DailyBriefOverlay extends StatefulWidget {
  const DailyBriefOverlay({
    required this.tasks,
    required this.missingDays,
    required this.todayEntryDone,
    required this.onToggleTask,
    required this.onMarkAllComplete,
    required this.onOpenLogbook,
    required this.onAddLateEntry,
    required this.bottomOffset,
    super.key,
  });

  final List<Map<String, dynamic>> tasks;
  final List<LogbookDay> missingDays;
  final bool? todayEntryDone;
  final Future<void> Function(int) onToggleTask;
  final Future<void> Function(List<int>) onMarkAllComplete;
  final VoidCallback onOpenLogbook;
  final VoidCallback onAddLateEntry;
  final double bottomOffset;

  @override
  State<DailyBriefOverlay> createState() => _DailyBriefOverlayState();
}

class _DailyBriefOverlayState extends State<DailyBriefOverlay> {
  bool _isOpen = false;
  bool _overdueExpanded = true;
  _DailyBriefFilter _filter = _DailyBriefFilter.all;
  Offset? _buttonPosition;

  int get _remaining =>
      widget.tasks.where((task) => task['done'] != true).length;

  int get _overdue => widget.tasks
      .where((task) => task['done'] != true && task['overdue'] == true)
      .length;

  int get _completed =>
      widget.tasks.where((task) => task['done'] == true).length;

  void _close() {
    if (_isOpen) setState(() => _isOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    final todayEntryPending = widget.todayEntryDone == false ? 1 : 0;
    final badgeCount =
        _remaining + widget.missingDays.length + todayEntryPending;
    final maxCardHeight = (media.height - widget.bottomOffset - 100).clamp(
      320.0,
      560.0,
    );

    return Stack(
      children: [
        if (_isOpen)
          Positioned.fill(
            child: GestureDetector(
              key: const Key('daily-brief-scrim'),
              behavior: HitTestBehavior.opaque,
              onTap: _close,
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.22)),
            ),
          ),
        Positioned(
          left: 16,
          right: 16,
          bottom: widget.bottomOffset + 68,
          child: Align(
            alignment: Alignment.bottomRight,
            child: Offstage(
              offstage: !_isOpen,
              child: IgnorePointer(
                ignoring: !_isOpen,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  opacity: _isOpen ? 1 : 0,
                  child: AnimatedScale(
                    duration: const Duration(milliseconds: 240),
                    curve: _isOpen ? Curves.easeOutBack : Curves.easeInCubic,
                    alignment: Alignment.bottomRight,
                    scale: _isOpen ? 1 : 0.9,
                    child: SizedBox(
                      width: (media.width - 32).clamp(0.0, 372.0),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: maxCardHeight),
                        child: _DailyBriefCard(
                          tasks: widget.tasks,
                          missingDays: widget.missingDays,
                          todayEntryDone: widget.todayEntryDone,
                          remaining: _remaining,
                          overdue: _overdue,
                          completed: _completed,
                          filter: _filter,
                          overdueExpanded: _overdueExpanded,
                          onSelectFilter: (filter) =>
                              setState(() => _filter = filter),
                          onToggleOverdue: () => setState(
                            () => _overdueExpanded = !_overdueExpanded,
                          ),
                          onClose: _close,
                          onToggleTask: widget.onToggleTask,
                          onMarkAllComplete: widget.onMarkAllComplete,
                          onOpenLogbook: () {
                            _close();
                            widget.onOpenLogbook();
                          },
                          onAddLateEntry: () {
                            _close();
                            widget.onAddLateEntry();
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const minPosition = 8.0;
              final maxLeft = (constraints.maxWidth - 64)
                  .clamp(minPosition, double.infinity)
                  .toDouble();
              final maxTop =
                  (constraints.maxHeight -
                          MediaQuery.paddingOf(context).bottom -
                          64)
                      .clamp(minPosition, double.infinity)
                      .toDouble();
              final initialPosition = Offset(
                (constraints.maxWidth - 72)
                    .clamp(minPosition, maxLeft)
                    .toDouble(),
                (constraints.maxHeight - widget.bottomOffset - 56)
                    .clamp(minPosition, maxTop)
                    .toDouble(),
              );
              final buttonPosition = Offset(
                (_buttonPosition?.dx ?? initialPosition.dx)
                    .clamp(minPosition, maxLeft)
                    .toDouble(),
                (_buttonPosition?.dy ?? initialPosition.dy)
                    .clamp(minPosition, maxTop)
                    .toDouble(),
              );

              return Stack(
                children: [
                  Positioned(
                    left: buttonPosition.dx,
                    top: buttonPosition.dy,
                    child: GestureDetector(
                      key: const Key('daily-brief-drag-handle'),
                      onPanUpdate: (details) {
                        setState(() {
                          _buttonPosition = Offset(
                            (buttonPosition.dx + details.delta.dx)
                                .clamp(minPosition, maxLeft)
                                .toDouble(),
                            (buttonPosition.dy + details.delta.dy)
                                .clamp(minPosition, maxTop)
                                .toDouble(),
                          );
                        });
                      },
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey('daily-brief-pulse-$badgeCount'),
                        tween: Tween<double>(
                          begin: badgeCount > 0 && !_isOpen ? 0.92 : 1,
                          end: 1,
                        ),
                        duration: const Duration(milliseconds: 420),
                        curve: Curves.easeOutBack,
                        builder: (context, scale, child) =>
                            Transform.scale(scale: scale, child: child),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Material(
                              color: const Color(0xFF0058BC),
                              elevation: 8,
                              shadowColor: const Color(0xFF0058BC)
                                  .withValues(alpha: 0.35),
                              shape: ContinuousRectangleBorder(
                                borderRadius: BorderRadius.circular(30),
                              ),
                              child: InkWell(
                                key: const Key('daily-brief'),
                                customBorder: ContinuousRectangleBorder(
                                  borderRadius: BorderRadius.circular(30),
                                ),
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  setState(() => _isOpen = !_isOpen);
                                },
                                child: SizedBox(
                                  width: 56,
                                  height: 56,
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 200),
                                    child: Icon(
                                      _isOpen
                                          ? Icons.close_rounded
                                          : Icons.checklist_rounded,
                                      key: ValueKey(_isOpen),
                                      color: Colors.white,
                                      size: 26,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (badgeCount > 0 && !_isOpen)
                              Positioned(
                                top: -5,
                                left: -5,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minWidth: 22,
                                    minHeight: 22,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFBA1A1A),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    '$badgeCount',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DailyBriefCard extends StatelessWidget {
  const _DailyBriefCard({
    required this.tasks,
    required this.missingDays,
    required this.todayEntryDone,
    required this.remaining,
    required this.overdue,
    required this.completed,
    required this.filter,
    required this.overdueExpanded,
    required this.onSelectFilter,
    required this.onToggleOverdue,
    required this.onClose,
    required this.onToggleTask,
    required this.onMarkAllComplete,
    required this.onOpenLogbook,
    required this.onAddLateEntry,
  });

  final List<Map<String, dynamic>> tasks;
  final List<LogbookDay> missingDays;
  final bool? todayEntryDone;
  final int remaining;
  final int overdue;
  final int completed;
  final _DailyBriefFilter filter;
  final bool overdueExpanded;
  final ValueChanged<_DailyBriefFilter> onSelectFilter;
  final VoidCallback onToggleOverdue;
  final VoidCallback onClose;
  final Future<void> Function(int) onToggleTask;
  final Future<void> Function(List<int>) onMarkAllComplete;
  final VoidCallback onOpenLogbook;
  final VoidCallback onAddLateEntry;

  @override
  Widget build(BuildContext context) {
    final total = tasks.length;
    final progress = total == 0 ? 1.0 : completed / total;
    final openTasks = tasks.where((task) => task['done'] != true).toList();
    final overdueTasks = openTasks
        .where((task) => task['overdue'] == true)
        .toList();
    final upcomingTasks = openTasks
        .where((task) => task['overdue'] != true)
        .toList();
    final historyTasks = tasks.where((task) => task['done'] == true).toList();
    final todayEntryPending = todayEntryDone == false;
    final showMissing =
        missingDays.isNotEmpty &&
        (filter == _DailyBriefFilter.all ||
            filter == _DailyBriefFilter.logbook);
    final showOverdue =
        overdueTasks.isNotEmpty &&
        (filter == _DailyBriefFilter.all ||
            filter == _DailyBriefFilter.overdue);
    final showUpcoming =
        upcomingTasks.isNotEmpty && filter == _DailyBriefFilter.all;
    final showTodayEntry =
        todayEntryPending &&
        (filter == _DailyBriefFilter.all ||
            filter == _DailyBriefFilter.logbook);
    final showHistory = filter == _DailyBriefFilter.history;
    final allSectionCount =
        (missingDays.isNotEmpty ? 1 : 0) +
        (overdueTasks.isNotEmpty ? 1 : 0) +
        (upcomingTasks.isNotEmpty ? 1 : 0) +
        (todayEntryPending ? 1 : 0);
    final logbookSectionCount = missingDays.isNotEmpty || todayEntryPending
        ? 1
        : 0;
    final totalRemaining =
        remaining + missingDays.length + (todayEntryPending ? 1 : 0);
    final taskIds = openTasks
        .map((task) => task['id'])
        .whereType<int>()
        .toList();
    final hasVisibleContent =
        showMissing ||
        showOverdue ||
        showUpcoming ||
        showTodayEntry ||
        showHistory;

    return Material(
      color: Colors.white,
      elevation: 18,
      shadowColor: Colors.black.withValues(alpha: 0.22),
      shape: ContinuousRectangleBorder(borderRadius: BorderRadius.circular(32)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _DailyBriefHeader(
            remaining: totalRemaining,
            overdue: overdue,
            completed: completed,
            total: total,
            onClose: onClose,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 5,
                    backgroundColor: const Color(0xFFE5E5EA),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFF006E28),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  key: const Key('daily-brief-tabs'),
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _BriefTab(
                        label: 'All ($allSectionCount)',
                        selected: filter == _DailyBriefFilter.all,
                        onTap: () => onSelectFilter(_DailyBriefFilter.all),
                      ),
                      const SizedBox(width: 6),
                      _BriefTab(
                        label: 'Overdue ($overdue)',
                        selected: filter == _DailyBriefFilter.overdue,
                        onTap: () => onSelectFilter(_DailyBriefFilter.overdue),
                      ),
                      const SizedBox(width: 6),
                      _BriefTab(
                        label: 'Logbook ($logbookSectionCount)',
                        selected: filter == _DailyBriefFilter.logbook,
                        onTap: () => onSelectFilter(_DailyBriefFilter.logbook),
                      ),
                      const SizedBox(width: 6),
                      _BriefTab(
                        label: 'History ($completed)',
                        selected: filter == _DailyBriefFilter.history,
                        onTap: () => onSelectFilter(_DailyBriefFilter.history),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              key: const Key('daily-brief-content'),
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showMissing) ...[
                    _MissingDaysCard(
                      days: missingDays,
                      onAddLateEntry: onAddLateEntry,
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (showOverdue) ...[
                    _OverdueTasksCard(
                      tasks: overdueTasks,
                      expanded: overdueExpanded,
                      onToggleExpanded: onToggleOverdue,
                      onToggleTask: onToggleTask,
                      onViewTasks: onOpenLogbook,
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (showTodayEntry) ...[
                    _TodayLogbookCard(
                      dateLabel: _briefDate(DateTime.now()),
                      onWrite: onOpenLogbook,
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (showUpcoming) ...[
                    const _SectionLabel(
                      title: 'Upcoming tasks',
                      color: Color(0xFF0058BC),
                    ),
                    ...upcomingTasks.map(
                      (task) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _BriefTaskTile(
                          task: task,
                          onToggle: () {
                            final id = task['id'];
                            if (id is int) onToggleTask(id);
                          },
                        ),
                      ),
                    ),
                  ],
                  if (showHistory)
                    _HistoryListCard(tasks: historyTasks)
                  else if (!hasVisibleContent)
                    _DailyBriefEmptyState(
                      history: filter == _DailyBriefFilter.history,
                    ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: const BoxDecoration(
              color: Color(0xFFFAFAFC),
              border: Border(top: BorderSide(color: Color(0xFFE5E5EA))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: taskIds.isEmpty
                          ? null
                          : () => onMarkAllComplete(taskIds),
                      child: const Text(
                        'Mark all complete',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: onOpenLogbook,
                      icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                      label: const Text(
                        'Open Logbook & Tasks',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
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

class _DailyBriefHeader extends StatelessWidget {
  const _DailyBriefHeader({
    required this.remaining,
    required this.overdue,
    required this.completed,
    required this.total,
    required this.onClose,
  });

  final int remaining;
  final int overdue;
  final int completed;
  final int total;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0A6AD8), Color(0xFF0058BC)],
        ),
      ),
      child: Row(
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
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'YOUR DAILY BRIEF',
                  style: TextStyle(
                    color: Color(0xFFD6E6FF),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Tasks to complete',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  remaining == 0
                      ? 'All caught up · 0 remaining'
                      : '$remaining remaining · $overdue overdue',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$completed / $total tasks done',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 5),
              SizedBox(
                width: 28,
                height: 28,
                child: IconButton(
                  tooltip: 'Minimize daily brief',
                  padding: EdgeInsets.zero,
                  onPressed: onClose,
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.remove_rounded, size: 17),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BriefTab extends StatelessWidget {
  const _BriefTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? const Color(0xFF0058BC) : Colors.white,
    borderRadius: BorderRadius.circular(999),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: selected ? null : Border.all(color: const Color(0xFFD1D1D6)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : const Color(0xFF3A3A3C),
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}

class _MissingDaysCard extends StatelessWidget {
  const _MissingDaysCard({required this.days, required this.onAddLateEntry});

  final List<LogbookDay> days;
  final VoidCallback onAddLateEntry;

  @override
  Widget build(BuildContext context) {
    final orderedDays = days.toList()
      ..sort((first, second) => first.date.compareTo(second.date));
    final oldest = _briefDate(orderedDays.first.date);
    final labels = orderedDays
        .take(3)
        .map((day) => _briefDate(day.date))
        .join(', ');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E5EA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${days.length} past ${days.length == 1 ? 'day has' : 'days have'} no logbook entry',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1C1C1E),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFE5CC),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Missing',
                  style: TextStyle(
                    color: Color(0xFF9E4700),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  'Logbook · Oldest missing: $oldest${days.length > 1 ? ' · $labels' : ''}',
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: Color(0xFF636366),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: onAddLateEntry,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Add late entry'),
                    SizedBox(width: 3),
                    Icon(Icons.arrow_forward_rounded, size: 14),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TodayLogbookCard extends StatelessWidget {
  const _TodayLogbookCard({required this.dateLabel, required this.onWrite});

  final String dateLabel;
  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE5E5EA)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                "Write today's logbook entry",
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1C1C1E),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFD6E6FF),
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Text(
                'Today',
                style: TextStyle(
                  color: Color(0xFF0058BC),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                'Logbook · Due today, $dateLabel',
                style: const TextStyle(fontSize: 12, color: Color(0xFF636366)),
              ),
            ),
            TextButton.icon(
              onPressed: onWrite,
              icon: const Icon(Icons.arrow_forward_rounded, size: 14),
              label: const Text('Write'),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _OverdueTasksCard extends StatelessWidget {
  const _OverdueTasksCard({
    required this.tasks,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onToggleTask,
    required this.onViewTasks,
  });

  final List<Map<String, dynamic>> tasks;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final Future<void> Function(int) onToggleTask;
  final VoidCallback onViewTasks;

  @override
  Widget build(BuildContext context) {
    final previewTasks = tasks.take(5).toList();
    final summary = tasks
        .take(2)
        .map((task) {
          final title = task['title'] as String? ?? 'Task';
          return '$title (due ${_briefTaskDueDate(task)})';
        })
        .join(', ');
    final moreCount = tasks.length - 2;
    final details = moreCount > 0
        ? '$summary and $moreCount more.'
        : '$summary.';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFBA1A1A).withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: const Key('daily-brief-overdue-toggle'),
            onTap: onToggleExpanded,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: const Color(0xFF636366),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${tasks.length} ${tasks.length == 1 ? 'task is' : 'tasks are'} overdue',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1C1C1E),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFDAD6),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Overdue',
                      style: TextStyle(
                        color: Color(0xFF93000A),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    'Tasks · $details',
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: Color(0xFF636366),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: onViewTasks,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 14),
                  label: const Text('View tasks'),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: expanded
                ? Column(
                    children: [
                      const Divider(height: 18, color: Color(0xFFE5E5EA)),
                      ...previewTasks.map(
                        (task) => Padding(
                          key: ValueKey(
                            'daily-brief-overdue-task-${task['id']}',
                          ),
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _BriefTaskTile(
                            task: task,
                            onToggle: () {
                              final id = task['id'];
                              if (id is int) onToggleTask(id);
                            },
                          ),
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title, required this.color});

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      title,
      style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700),
    ),
  );
}

class _BriefTaskTile extends StatelessWidget {
  const _BriefTaskTile({required this.task, required this.onToggle});

  final Map<String, dynamic> task;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final done = task['done'] == true;
    final isOverdue = task['overdue'] == true && !done;
    final dateLabel = _briefTaskDueDate(task);

    return Material(
      color: done ? const Color(0xFFFAFAFC) : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isOverdue
                  ? const Color(0xFFBA1A1A).withValues(alpha: 0.3)
                  : const Color(0xFFE5E5EA),
            ),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: done ? const Color(0xFF006E28) : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: done
                        ? const Color(0xFF006E28)
                        : const Color(0xFFC6C6C8),
                    width: 1.6,
                  ),
                ),
                child: done
                    ? const Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: Colors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task['title'] as String? ?? 'Task',
                      style: TextStyle(
                        color: done
                            ? const Color(0xFF636366)
                            : const Color(0xFF1C1C1E),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        decoration: done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateLabel,
                      style: TextStyle(
                        color: isOverdue
                            ? const Color(0xFFBA1A1A)
                            : const Color(0xFF636366),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (isOverdue)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFDAD6),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Overdue',
                    style: TextStyle(
                      color: Color(0xFF93000A),
                      fontSize: 10.5,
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

class _DailyBriefEmptyState extends StatelessWidget {
  const _DailyBriefEmptyState({required this.history});

  final bool history;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE5E5EA)),
    ),
    child: Text(
      history ? 'No completed tasks yet.' : 'No tasks to show.',
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 12.5, color: Color(0xFF636366)),
    ),
  );
}

class _HistoryListCard extends StatelessWidget {
  const _HistoryListCard({required this.tasks});

  final List<Map<String, dynamic>> tasks;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return const _DailyBriefEmptyState(history: true);
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E5EA)),
      ),
      child: Column(
        children: tasks
            .map(
              (task) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 17,
                      color: Color(0xFF006E28),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        task['title'] as String? ?? 'Task',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF636366),
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _briefTaskDueDate(task),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF636366),
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

String _briefTaskDueDate(Map<String, dynamic> task) {
  final dueDate = task['due_date']?.toString() ?? '';
  if (dueDate.isEmpty) return 'No due date';
  final parsedDueDate = DateTime.tryParse(dueDate);
  return parsedDueDate == null ? dueDate : _briefDate(parsedDueDate);
}

String _briefDate(DateTime date) {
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
