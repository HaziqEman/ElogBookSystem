import 'package:flutter/material.dart';

class DashboardSkeletonLoader extends StatefulWidget {
  const DashboardSkeletonLoader({super.key});

  @override
  State<DashboardSkeletonLoader> createState() =>
      _DashboardSkeletonLoaderState();
}

class _DashboardSkeletonLoaderState extends State<DashboardSkeletonLoader>
    with SingleTickerProviderStateMixin {
  static const _surface = Color(0xFFF2F2F7);
  static const _outline = Color(0xFFC6C6C8);

  late final AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
    )..repeat();
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _shimmerController,
          builder: (context, _) {
            final progress = _shimmerController.value;
            return Stack(
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _ShimmerBox(
                                progress: progress,
                                width: 132,
                                height: 12,
                                radius: 99,
                              ),
                              const SizedBox(height: 8),
                              _ShimmerBox(
                                progress: progress,
                                width: 164,
                                height: 28,
                                radius: 8,
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              _ShimmerBox(
                                progress: progress,
                                width: 40,
                                height: 40,
                                radius: 99,
                              ),
                              const SizedBox(width: 8),
                              _ShimmerBox(
                                progress: progress,
                                width: 40,
                                height: 40,
                                radius: 99,
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: _outline.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _ShimmerBox(
                                  progress: progress,
                                  width: 96,
                                  height: 20,
                                  radius: 99,
                                ),
                                _ShimmerBox(
                                  progress: progress,
                                  width: 64,
                                  height: 14,
                                  radius: 99,
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            _ShimmerBox(
                              progress: progress,
                              width: 210,
                              height: 22,
                              radius: 8,
                            ),
                            const SizedBox(height: 8),
                            _ShimmerBox(
                              progress: progress,
                              width: 250,
                              height: 14,
                              radius: 99,
                            ),
                            const SizedBox(height: 16),
                            _ShimmerBox(
                              progress: progress,
                              width: double.infinity,
                              height: 44,
                              radius: 12,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _StatSkeletonCard(progress: progress),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatSkeletonCard(progress: progress),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _ShimmerBox(
                            progress: progress,
                            width: 140,
                            height: 16,
                            radius: 99,
                          ),
                          _ShimmerBox(
                            progress: progress,
                            width: 52,
                            height: 14,
                            radius: 99,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _EntrySkeletonRow(progress: progress),
                      const SizedBox(height: 10),
                      _EntrySkeletonRow(progress: progress),
                    ],
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 12,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 396),
                      child: Container(
                        height: 56,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: _outline.withValues(alpha: 0.45),
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x140B1C30),
                              blurRadius: 18,
                              offset: Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _ShimmerBox(
                              progress: progress,
                              width: 28,
                              height: 28,
                              radius: 99,
                            ),
                            _ShimmerBox(
                              progress: progress,
                              width: 28,
                              height: 28,
                              radius: 99,
                            ),
                            _ShimmerBox(
                              progress: progress,
                              width: 46,
                              height: 34,
                              radius: 99,
                            ),
                            _ShimmerBox(
                              progress: progress,
                              width: 28,
                              height: 28,
                              radius: 99,
                            ),
                            _ShimmerBox(
                              progress: progress,
                              width: 28,
                              height: 28,
                              radius: 99,
                            ),
                          ],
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
    );
  }
}

class _StatSkeletonCard extends StatelessWidget {
  const _StatSkeletonCard({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFC6C6C8).withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ShimmerBox(progress: progress, width: 32, height: 32, radius: 10),
          const SizedBox(height: 10),
          _ShimmerBox(progress: progress, width: 56, height: 22, radius: 8),
          const SizedBox(height: 6),
          _ShimmerBox(progress: progress, width: 92, height: 12, radius: 99),
        ],
      ),
    );
  }
}

class _EntrySkeletonRow extends StatelessWidget {
  const _EntrySkeletonRow({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFC6C6C8).withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          _ShimmerBox(progress: progress, width: 44, height: 44, radius: 12),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ShimmerBox(
                  progress: progress,
                  width: 160,
                  height: 14,
                  radius: 99,
                ),
                const SizedBox(height: 8),
                _ShimmerBox(
                  progress: progress,
                  width: 104,
                  height: 12,
                  radius: 99,
                ),
              ],
            ),
          ),
          _ShimmerBox(progress: progress, width: 56, height: 22, radius: 99),
        ],
      ),
    );
  }
}

class _ShimmerBox extends StatelessWidget {
  const _ShimmerBox({
    required this.progress,
    required this.width,
    required this.height,
    required this.radius,
  });

  final double progress;
  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final slide = (progress * 3) - 1;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment(slide - 1, 0),
          end: Alignment(slide + 1, 0),
          colors: const [
            Color(0xFFE4E4E9),
            Color(0xFFF4F4F8),
            Color(0xFFE4E4E9),
          ],
          stops: const [0.1, 0.5, 0.9],
        ),
      ),
    );
  }
}

class ShimmerScope extends StatefulWidget {
  const ShimmerScope({required this.builder, super.key});

  final Widget Function(BuildContext context, double progress) builder;

  @override
  State<ShimmerScope> createState() => _ShimmerScopeState();
}

class _ShimmerScopeState extends State<ShimmerScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
            child: widget.builder(context, _controller.value),
          ),
        ),
      ),
    );
  }
}

Widget _skeletonCard(Widget child) => Container(
  padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: const Color(0xFFC6C6C8).withValues(alpha: 0.45)),
  ),
  child: child,
);

class LogbookSkeletonLoader extends StatelessWidget {
  const LogbookSkeletonLoader({super.key});

  @override
  Widget build(BuildContext context) {
    return ShimmerScope(
      builder: (context, progress) => Column(
        key: const Key('logbook-skeleton'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ShimmerBox(
                    progress: progress,
                    width: 96,
                    height: 12,
                    radius: 99,
                  ),
                  const SizedBox(height: 8),
                  _ShimmerBox(
                    progress: progress,
                    width: 176,
                    height: 28,
                    radius: 8,
                  ),
                ],
              ),
              _ShimmerBox(
                progress: progress,
                width: 96,
                height: 36,
                radius: 99,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _ShimmerBox(
                progress: progress,
                width: 64,
                height: 32,
                radius: 99,
              ),
              const SizedBox(width: 8),
              _ShimmerBox(
                progress: progress,
                width: 96,
                height: 32,
                radius: 99,
              ),
              const SizedBox(width: 8),
              _ShimmerBox(
                progress: progress,
                width: 80,
                height: 32,
                radius: 99,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _skeletonCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ShimmerBox(
                  progress: progress,
                  width: double.infinity,
                  height: 112,
                  radius: 12,
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _ShimmerBox(
                      progress: progress,
                      width: 176,
                      height: 18,
                      radius: 8,
                    ),
                    _ShimmerBox(
                      progress: progress,
                      width: 64,
                      height: 20,
                      radius: 99,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _ShimmerBox(
                  progress: progress,
                  width: double.infinity,
                  height: 13,
                  radius: 99,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CalendarSkeletonLoader extends StatelessWidget {
  const CalendarSkeletonLoader({super.key});

  @override
  Widget build(BuildContext context) {
    return ShimmerScope(
      builder: (context, progress) => Column(
        key: const Key('calendar-skeleton'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _ShimmerBox(
                progress: progress,
                width: 160,
                height: 28,
                radius: 8,
              ),
              Row(
                children: [
                  _ShimmerBox(
                    progress: progress,
                    width: 36,
                    height: 36,
                    radius: 99,
                  ),
                  const SizedBox(width: 8),
                  _ShimmerBox(
                    progress: progress,
                    width: 36,
                    height: 36,
                    radius: 99,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          _skeletonCard(
            Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(
                    7,
                    (_) => _ShimmerBox(
                      progress: progress,
                      width: 28,
                      height: 12,
                      radius: 99,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                for (var row = 0; row < 5; row++) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(
                      7,
                      (_) => _ShimmerBox(
                        progress: progress,
                        width: 32,
                        height: 32,
                        radius: 99,
                      ),
                    ),
                  ),
                  if (row < 4) const SizedBox(height: 10),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          _ShimmerBox(progress: progress, width: 144, height: 16, radius: 99),
          const SizedBox(height: 12),
          _skeletonCard(
            Row(
              children: [
                _ShimmerBox(
                  progress: progress,
                  width: 44,
                  height: 44,
                  radius: 12,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ShimmerBox(
                        progress: progress,
                        width: 160,
                        height: 14,
                        radius: 99,
                      ),
                      const SizedBox(height: 8),
                      _ShimmerBox(
                        progress: progress,
                        width: 104,
                        height: 12,
                        radius: 99,
                      ),
                    ],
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

class AttendanceSkeletonLoader extends StatelessWidget {
  const AttendanceSkeletonLoader({super.key});

  @override
  Widget build(BuildContext context) {
    return ShimmerScope(
      builder: (context, progress) => Column(
        key: const Key('attendance-skeleton'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ShimmerBox(progress: progress, width: 160, height: 28, radius: 8),
          const SizedBox(height: 16),
          _skeletonCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ShimmerBox(
                  progress: progress,
                  width: 112,
                  height: 20,
                  radius: 99,
                ),
                const SizedBox(height: 14),
                _ShimmerBox(
                  progress: progress,
                  width: 144,
                  height: 32,
                  radius: 8,
                ),
                const SizedBox(height: 8),
                _ShimmerBox(
                  progress: progress,
                  width: 224,
                  height: 14,
                  radius: 99,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _ShimmerBox(
                        progress: progress,
                        width: double.infinity,
                        height: 44,
                        radius: 12,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ShimmerBox(
                        progress: progress,
                        width: double.infinity,
                        height: 44,
                        radius: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _skeletonCard(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ShimmerBox(
                        progress: progress,
                        width: 40,
                        height: 20,
                        radius: 8,
                      ),
                      const SizedBox(height: 8),
                      _ShimmerBox(
                        progress: progress,
                        width: 56,
                        height: 12,
                        radius: 99,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _skeletonCard(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ShimmerBox(
                        progress: progress,
                        width: 40,
                        height: 20,
                        radius: 8,
                      ),
                      const SizedBox(height: 8),
                      _ShimmerBox(
                        progress: progress,
                        width: 56,
                        height: 12,
                        radius: 99,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _skeletonCard(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ShimmerBox(
                        progress: progress,
                        width: 40,
                        height: 20,
                        radius: 8,
                      ),
                      const SizedBox(height: 8),
                      _ShimmerBox(
                        progress: progress,
                        width: 56,
                        height: 12,
                        radius: 99,
                      ),
                    ],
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

class MessagesSkeletonLoader extends StatelessWidget {
  const MessagesSkeletonLoader({super.key});

  @override
  Widget build(BuildContext context) {
    return ShimmerScope(
      builder: (context, progress) => Column(
        key: const Key('messages-skeleton'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ShimmerBox(
            progress: progress,
            width: double.infinity,
            height: 42,
            radius: 16,
          ),
          const SizedBox(height: 10),
          _ShimmerBox(
            progress: progress,
            width: double.infinity,
            height: 64,
            radius: 18,
          ),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.center,
            child: _ShimmerBox(
              progress: progress,
              width: 80,
              height: 20,
              radius: 99,
            ),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: _ShimmerBox(
              progress: progress,
              width: 240,
              height: 64,
              radius: 18,
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: _ShimmerBox(
              progress: progress,
              width: 220,
              height: 64,
              radius: 18,
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: _ShimmerBox(
              progress: progress,
              width: 180,
              height: 64,
              radius: 18,
            ),
          ),
        ],
      ),
    );
  }
}
