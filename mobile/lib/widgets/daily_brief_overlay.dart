import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../models/logbook_plan.dart';
import 'apple_physics.dart';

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

class _DailyBriefOverlayState extends State<DailyBriefOverlay>
    with TickerProviderStateMixin {
  static const _fabSize = 58.0;
  static const _edgeInset = 12.0;
  static const _dragClampPadding = 8.0;
  static const _topSafeMargin = 76.0;
  static final SpringDescription _gentleSpring = appleSpring(
    response: 0.34,
    dampingRatio: 1.0,
  );
  static final SpringDescription _flickSpring = appleSpring(
    response: 0.36,
    dampingRatio: 0.82,
  );

  bool _isOpen = false;
  bool _dockedLeft = true;
  bool _overdueExpanded = true;
  bool _fabInitialized = false;
  bool _cardInitialized = false;
  bool _cardDragging = false;
  _DailyBriefFilter _filter = _DailyBriefFilter.all;
  final ValueNotifier<Offset> _fabPos = ValueNotifier<Offset>(Offset.zero);
  final ValueNotifier<Offset> _cardPos = ValueNotifier<Offset>(Offset.zero);
  final ValueNotifier<bool> _pressed = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _dragging = ValueNotifier<bool>(false);
  Offset _rawFabPos = Offset.zero;
  Offset _rawCardPos = Offset.zero;
  late final AnimationController _springXController;
  late final AnimationController _springYController;
  late final AnimationController _cardSpringX;
  late final AnimationController _cardSpringY;

  @override
  void initState() {
    super.initState();
    _springXController = AnimationController.unbounded(vsync: this)
      ..addListener(_syncFromSprings);
    _springYController = AnimationController.unbounded(vsync: this)
      ..addListener(_syncFromSprings);
    _cardSpringX = AnimationController.unbounded(vsync: this)
      ..addListener(_syncCardFromSprings);
    _cardSpringY = AnimationController.unbounded(vsync: this)
      ..addListener(_syncCardFromSprings);
  }

  void _syncFromSprings() {
    _fabPos.value = Offset(_springXController.value, _springYController.value);
  }

  void _syncCardFromSprings() {
    _cardPos.value = Offset(_cardSpringX.value, _cardSpringY.value);
  }

  @override
  void dispose() {
    _springXController.dispose();
    _springYController.dispose();
    _cardSpringX.dispose();
    _cardSpringY.dispose();
    _fabPos.dispose();
    _cardPos.dispose();
    _pressed.dispose();
    _dragging.dispose();
    super.dispose();
  }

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

  double _effectiveTopMargin(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return topInset > 0 ? topInset + 12.0 : _topSafeMargin;
  }

  void _open(Size screenSize, double cardHeight, double topSafeMargin) {
    HapticFeedback.lightImpact();
    _cardSpringX.stop();
    _cardSpringY.stop();
    final maxTop = (screenSize.height - cardHeight - widget.bottomOffset)
        .clamp(topSafeMargin, screenSize.height)
        .toDouble();
    final fabTop = _fabInitialized
        ? _fabPos.value.dy
        : screenSize.height - widget.bottomOffset - _fabSize - 24;
    final cardTop = (fabTop + _fabSize - cardHeight)
        .clamp(topSafeMargin, maxTop)
        .toDouble();

    _cardPos.value = Offset(14, cardTop);
    _rawCardPos = _cardPos.value;
    _cardInitialized = true;
    setState(() => _isOpen = true);
  }

  void _startCardDrag() {
    _cardSpringX.stop();
    _cardSpringY.stop();
    _cardDragging = true;
    _rawCardPos = _cardPos.value;
  }

  void _moveCard(
    Offset delta,
    Size screenSize,
    double cardWidth,
    double cardHeight,
    double topSafeMargin,
  ) {
    final maxLeft = (screenSize.width - cardWidth - _dragClampPadding)
        .clamp(_dragClampPadding, screenSize.width)
        .toDouble();
    final maxTop = (screenSize.height - cardHeight - widget.bottomOffset)
        .clamp(topSafeMargin, screenSize.height)
        .toDouble();

    _rawCardPos += delta;
    _cardPos.value = Offset(
      appleRubberbandClamp(
        _rawCardPos.dx,
        _dragClampPadding,
        maxLeft,
        math.min(screenSize.width * 0.25, 72.0),
      ),
      appleRubberbandClamp(
        _rawCardPos.dy,
        topSafeMargin,
        maxTop,
        math.min(screenSize.height * 0.06, 24.0),
      ),
    );
  }

  void _endCardDrag(
    Size screenSize,
    double cardWidth,
    double cardHeight,
    double topSafeMargin, {
    required bool reducedMotion,
    Velocity velocity = Velocity.zero,
  }) {
    _cardDragging = false;
    final maxLeft = (screenSize.width - cardWidth - _dragClampPadding)
        .clamp(_dragClampPadding, screenSize.width)
        .toDouble();
    final maxTop = (screenSize.height - cardHeight - widget.bottomOffset)
        .clamp(topSafeMargin, screenSize.height)
        .toDouble();

    final current = _cardPos.value;
    final vx = velocity.pixelsPerSecond.dx.clamp(-1400.0, 1400.0);
    final vy = velocity.pixelsPerSecond.dy.clamp(-1400.0, 1400.0);
    final speed = math.sqrt(vx * vx + vy * vy);
    final projectedX = speed > 450.0
        ? current.dx + appleProject(vx, decelerationRate: 0.990)
        : current.dx;
    final projectedY = speed > 450.0
        ? current.dy + appleProject(vy, decelerationRate: 0.990)
        : current.dy;
    final targetX = projectedX.clamp(_dragClampPadding, maxLeft).toDouble();
    final targetY = projectedY.clamp(topSafeMargin, maxTop).toDouble();

    if (reducedMotion ||
        ((current.dx - targetX).abs() < 0.5 &&
            (current.dy - targetY).abs() < 0.5 &&
            speed < 120.0)) {
      _cardSpringX.stop();
      _cardSpringY.stop();
      _cardPos.value = Offset(targetX, targetY);
      return;
    }

    final outwardX =
        (current.dx <= _dragClampPadding && vx < 0) ||
        (current.dx >= maxLeft && vx > 0);
    final outwardY =
        (current.dy <= topSafeMargin && vy < 0) ||
        (current.dy >= maxTop && vy > 0);
    final effectiveVx = outwardX
        ? 0.0
        : (speed > 450.0 ? vx.clamp(-600.0, 600.0) : 0.0);
    final effectiveVy = outwardY
        ? 0.0
        : (speed > 450.0 ? vy.clamp(-420.0, 420.0) : 0.0);

    _cardSpringX.value = current.dx;
    _cardSpringY.value = current.dy;
    _cardSpringX.animateWith(
      SpringSimulation(
        _gentleSpring,
        current.dx,
        targetX,
        effectiveVx,
        tolerance: appleSpringTolerance,
      ),
    );
    _cardSpringY.animateWith(
      SpringSimulation(
        _gentleSpring,
        current.dy,
        targetY,
        effectiveVy,
        tolerance: appleSpringTolerance,
      ),
    );
  }

  void _snapWithSpring({
    required double maxWidth,
    required double maxLeft,
    required double topMin,
    required double maxTop,
    required bool reducedMotion,
    Velocity velocity = Velocity.zero,
  }) {
    _dragging.value = false;
    final current = _fabPos.value;
    final vx = velocity.pixelsPerSecond.dx.clamp(-1600.0, 1600.0);
    final vy = velocity.pixelsPerSecond.dy.clamp(-1600.0, 1600.0);
    final projectedX =
        current.dx + appleProject(vx, decelerationRate: 0.992);
    final projectedY =
        current.dy + appleProject(vy, decelerationRate: 0.992);
    final dockLeft = (projectedX + _fabSize / 2) < maxWidth / 2;
    final targetX = (dockLeft ? _edgeInset : maxWidth - _fabSize - _edgeInset)
        .clamp(_dragClampPadding, maxLeft)
        .toDouble();
    final targetY = projectedY.clamp(topMin, maxTop).toDouble();

    if (_dockedLeft != dockLeft) {
      setState(() => _dockedLeft = dockLeft);
    }
    HapticFeedback.lightImpact();

    if (reducedMotion) {
      _springXController.stop();
      _springYController.stop();
      _fabPos.value = Offset(targetX, targetY);
      return;
    }

    final speed = math.sqrt(vx * vx + vy * vy);
    final hitEdgeX =
        current.dx <= _dragClampPadding ||
        current.dx >= maxLeft ||
        projectedX <= _dragClampPadding ||
        projectedX >= maxLeft;
    final hitEdgeY =
        current.dy <= topMin ||
        current.dy >= maxTop ||
        projectedY <= topMin ||
        projectedY >= maxTop;
    final outwardX =
        (current.dx <= _dragClampPadding && vx < 0) ||
        (current.dx >= maxLeft && vx > 0);
    final outwardY =
        (current.dy <= topMin && vy < 0) || (current.dy >= maxTop && vy > 0);

    final effectiveVx = outwardX
        ? 0.0
        : hitEdgeX
        ? vx.clamp(-320.0, 320.0)
        : vx;
    final effectiveVy = outwardY
        ? 0.0
        : hitEdgeY
        ? vy.clamp(-240.0, 240.0)
        : vy;

    final springX = (!hitEdgeX && speed >= 350.0) ? _flickSpring : _gentleSpring;
    final springY = (!hitEdgeY && speed >= 350.0) ? _flickSpring : _gentleSpring;

    _springXController.value = current.dx;
    _springYController.value = current.dy;
    _springXController.animateWith(
      SpringSimulation(
        springX,
        current.dx,
        targetX,
        effectiveVx,
        tolerance: appleSpringTolerance,
      ),
    );
    _springYController.animateWith(
      SpringSimulation(
        springY,
        current.dy,
        targetY,
        effectiveVy,
        tolerance: appleSpringTolerance,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final topSafeMargin = _effectiveTopMargin(context);
    final todayEntryPending = widget.todayEntryDone == false ? 1 : 0;
    final badgeCount =
        _remaining + widget.missingDays.length + todayEntryPending;
    final maxCardHeight = (media.height - widget.bottomOffset - 100).clamp(
      320.0,
      560.0,
    );
    final cardWidth = (media.width - 28).clamp(280.0, 390.0).toDouble();
    final fallbackCardTop = (media.height - maxCardHeight - widget.bottomOffset)
        .clamp(topSafeMargin, media.height)
        .toDouble();
    final cardOrigin = _dockedLeft
        ? Alignment.bottomLeft
        : Alignment.bottomRight;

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
        ValueListenableBuilder<Offset>(
          valueListenable: _cardPos,
          builder: (context, cardPos, child) {
            final maxLeft = (media.width - cardWidth - _dragClampPadding)
                .clamp(_dragClampPadding, media.width)
                .toDouble();
            final maxTop =
                (media.height - maxCardHeight - widget.bottomOffset)
                    .clamp(topSafeMargin, media.height)
                    .toDouble();
            final isCardMotion =
                _cardDragging ||
                _cardSpringX.isAnimating ||
                _cardSpringY.isAnimating;
            final offset = !_cardInitialized
                ? Offset(14.0, fallbackCardTop)
                : isCardMotion
                ? cardPos
                : Offset(
                    cardPos.dx.clamp(_dragClampPadding, maxLeft).toDouble(),
                    cardPos.dy.clamp(topSafeMargin, maxTop).toDouble(),
                  );
            return Positioned(
              left: 0,
              top: 0,
              width: cardWidth,
              child: Transform.translate(offset: offset, child: child),
            );
          },
          child: RepaintBoundary(
            child: Offstage(
              offstage: !_isOpen,
              child: IgnorePointer(
                ignoring: !_isOpen,
                child: AnimatedOpacity(
                  duration: Duration(milliseconds: reducedMotion ? 120 : 180),
                  curve: Curves.easeOutCubic,
                  opacity: _isOpen ? 1 : 0,
                  child: AnimatedScale(
                    duration: Duration(milliseconds: reducedMotion ? 120 : 240),
                    curve: reducedMotion
                        ? Curves.linear
                        : (_isOpen ? Curves.easeOutBack : Curves.easeInCubic),
                    alignment: cardOrigin,
                    scale: reducedMotion ? 1.0 : (_isOpen ? 1.0 : 0.9),
                    child: SizedBox(
                      width: cardWidth,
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
                          onDragCardStart: _startCardDrag,
                          onDragCardUpdate: (delta) => _moveCard(
                            delta,
                            media,
                            cardWidth,
                            maxCardHeight,
                            topSafeMargin,
                          ),
                          onDragCardEnd: (velocity) => _endCardDrag(
                            media,
                            cardWidth,
                            maxCardHeight,
                            topSafeMargin,
                            reducedMotion: reducedMotion,
                            velocity: velocity,
                          ),
                          onDragCardCancel: () => _endCardDrag(
                            media,
                            cardWidth,
                            maxCardHeight,
                            topSafeMargin,
                            reducedMotion: reducedMotion,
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
        if (!_isOpen)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxLeft =
                    (constraints.maxWidth - _fabSize - _dragClampPadding)
                        .clamp(_dragClampPadding, constraints.maxWidth)
                        .toDouble();
                final topMin = topSafeMargin
                    .clamp(0.0, constraints.maxHeight)
                    .toDouble();
                final maxTop =
                    (constraints.maxHeight - _fabSize - widget.bottomOffset)
                        .clamp(topMin, constraints.maxHeight)
                        .toDouble();
                if (!_fabInitialized) {
                  _fabInitialized = true;
                  _fabPos.value = Offset(
                    (_dockedLeft
                            ? _edgeInset
                            : constraints.maxWidth - _fabSize - _edgeInset)
                        .clamp(_dragClampPadding, maxLeft)
                        .toDouble(),
                    (constraints.maxHeight - widget.bottomOffset - _fabSize - 24)
                        .clamp(topMin, maxTop)
                        .toDouble(),
                  );
                } else if (!_dragging.value &&
                    !_springXController.isAnimating &&
                    !_springYController.isAnimating) {
                  final clamped = Offset(
                    _fabPos.value.dx.clamp(_dragClampPadding, maxLeft).toDouble(),
                    _fabPos.value.dy.clamp(topMin, maxTop).toDouble(),
                  );
                  if (clamped != _fabPos.value) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted ||
                          _dragging.value ||
                          _springXController.isAnimating ||
                          _springYController.isAnimating) {
                        return;
                      }
                      final next = Offset(
                        _fabPos.value.dx
                            .clamp(_dragClampPadding, maxLeft)
                            .toDouble(),
                        _fabPos.value.dy.clamp(topMin, maxTop).toDouble(),
                      );
                      if (next != _fabPos.value) _fabPos.value = next;
                    });
                  }
                }
                final outerRadius = _dockedLeft
                    ? const BorderRadius.horizontal(
                        left: Radius.circular(6),
                        right: Radius.circular(14),
                      )
                    : const BorderRadius.horizontal(
                        left: Radius.circular(14),
                        right: Radius.circular(6),
                      );

                return Stack(
                  children: [
                    ValueListenableBuilder<Offset>(
                      valueListenable: _fabPos,
                      builder: (context, pos, child) {
                        final isActiveMotion =
                            _dragging.value ||
                            _springXController.isAnimating ||
                            _springYController.isAnimating;
                        final rendered = isActiveMotion
                            ? pos
                            : Offset(
                                pos.dx
                                    .clamp(_dragClampPadding, maxLeft)
                                    .toDouble(),
                                pos.dy.clamp(topMin, maxTop).toDouble(),
                              );
                        return Positioned(
                          left: 0,
                          top: 0,
                          child: Transform.translate(
                            offset: rendered,
                            child: child,
                          ),
                        );
                      },
                      child: RepaintBoundary(
                        child: GestureDetector(
                          key: const Key('daily-brief-drag-handle'),
                          behavior: HitTestBehavior.opaque,
                          onPanDown: (_) => _pressed.value = true,
                          onPanStart: (_) {
                            _springXController.stop();
                            _springYController.stop();
                            _pressed.value = false;
                            _dragging.value = true;
                            _rawFabPos = _fabPos.value;
                            HapticFeedback.selectionClick();
                          },
                          onPanUpdate: (details) {
                            _rawFabPos += details.delta;
                            _fabPos.value = Offset(
                              appleRubberbandClamp(
                                _rawFabPos.dx,
                                _dragClampPadding,
                                maxLeft,
                                math.min(constraints.maxWidth * 0.25, 72.0),
                              ),
                              appleRubberbandClamp(
                                _rawFabPos.dy,
                                topMin,
                                maxTop,
                                math.min(constraints.maxHeight * 0.06, 24.0),
                              ),
                            );
                          },
                          onPanEnd: (details) {
                            _pressed.value = false;
                            _snapWithSpring(
                              maxWidth: constraints.maxWidth,
                              maxLeft: maxLeft,
                              topMin: topMin,
                              maxTop: maxTop,
                              reducedMotion: reducedMotion,
                              velocity: details.velocity,
                            );
                          },
                          onPanCancel: () {
                            _pressed.value = false;
                            if (!_dragging.value) return;
                            _snapWithSpring(
                              maxWidth: constraints.maxWidth,
                              maxLeft: maxLeft,
                              topMin: topMin,
                              maxTop: maxTop,
                              reducedMotion: reducedMotion,
                            );
                          },
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey('daily-brief-pulse-$badgeCount'),
                            tween: Tween<double>(
                              begin: badgeCount > 0 && !_isOpen && !reducedMotion
                                  ? 0.92
                                  : 1,
                              end: 1,
                            ),
                            duration: Duration(
                              milliseconds: reducedMotion ? 0 : 420,
                            ),
                            curve: Curves.easeOutBack,
                            builder: (context, scale, child) =>
                                Transform.scale(scale: scale, child: child),
                            child: _buildFloatingButton(
                              badgeCount: badgeCount,
                              outerRadius: outerRadius,
                              topSafeMargin: topSafeMargin,
                              reducedMotion: reducedMotion,
                            ),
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

  Widget _buildFloatingButton({
    required int badgeCount,
    required BorderRadius outerRadius,
    required double topSafeMargin,
    required bool reducedMotion,
  }) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ListenableBuilder(
          listenable: Listenable.merge([_pressed, _dragging]),
          builder: (context, child) {
            final isDragging = _dragging.value;
            final isPressed = _pressed.value;
            final targetScale = reducedMotion
                ? 1.0
                : (isDragging ? 1.06 : (isPressed ? 0.94 : 1.0));
            return AnimatedScale(
              scale: targetScale,
              duration: Duration(
                milliseconds: reducedMotion ? 0 : (isPressed ? 90 : 140),
              ),
              curve: Curves.easeOutCubic,
              child: AnimatedContainer(
                duration: Duration(milliseconds: reducedMotion ? 0 : 160),
                width: _fabSize,
                height: _fabSize,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: outerRadius,
                  border: Border.all(
                    color: const Color(0xFFC6C6C8).withValues(alpha: 0.6),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDragging
                            ? 0.22
                            : (isPressed ? 0.08 : 0.12),
                      ),
                      blurRadius: isDragging ? 20 : (isPressed ? 8 : 12),
                      offset: Offset(0, isDragging ? 8 : (isPressed ? 2 : 4)),
                    ),
                  ],
                ),
                child: child,
              ),
            );
          },
          child: Material(
            color: const Color(0xFF0058BC),
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              key: const Key('daily-brief'),
              customBorder: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              onTap: () {
                _pressed.value = false;
                _open(
                  MediaQuery.sizeOf(context),
                  (MediaQuery.sizeOf(context).height -
                          widget.bottomOffset -
                          100)
                      .clamp(320.0, 560.0)
                      .toDouble(),
                  topSafeMargin,
                );
              },
              child: const Center(
                child: Icon(
                  Icons.checklist_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            ),
          ),
        ),
        if (badgeCount > 0)
          Positioned(
            top: -5,
            right: _dockedLeft ? -5 : null,
            left: _dockedLeft ? null : -5,
            child: Container(
              constraints: const BoxConstraints(minWidth: 22),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFBA1A1A),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: Text(
                '$badgeCount',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                ),
              ),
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
    required this.onDragCardStart,
    required this.onDragCardUpdate,
    required this.onDragCardEnd,
    required this.onDragCardCancel,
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
  final VoidCallback onDragCardStart;
  final ValueChanged<Offset> onDragCardUpdate;
  final ValueChanged<Velocity> onDragCardEnd;
  final VoidCallback onDragCardCancel;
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
            onDragCardStart: onDragCardStart,
            onDragCardUpdate: onDragCardUpdate,
            onDragCardEnd: onDragCardEnd,
            onDragCardCancel: onDragCardCancel,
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
    required this.onDragCardStart,
    required this.onDragCardUpdate,
    required this.onDragCardEnd,
    required this.onDragCardCancel,
    required this.onClose,
  });

  final int remaining;
  final int overdue;
  final int completed;
  final int total;
  final VoidCallback onDragCardStart;
  final ValueChanged<Offset> onDragCardUpdate;
  final ValueChanged<Velocity> onDragCardEnd;
  final VoidCallback onDragCardCancel;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const Key('daily-brief-card-drag-handle'),
      onPanStart: (_) => onDragCardStart(),
      onPanUpdate: (details) => onDragCardUpdate(details.delta),
      onPanEnd: (details) => onDragCardEnd(details.velocity),
      onPanCancel: onDragCardCancel,
      child: Container(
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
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
