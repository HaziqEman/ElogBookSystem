import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({
    required this.nextScreenBuilder,
    this.duration = const Duration(milliseconds: 2200),
    super.key,
  });

  final Future<Widget> Function() nextScreenBuilder;
  final Duration duration;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  static const _primary = Color(0xFF0058BC);
  static const _primaryBright = Color(0xFF0070EB);
  static const _secondary = Color(0xFF006E28);
  static const _surface = Color(0xFFF2F2F7);
  static const _ink = Color(0xFF1C1C1E);
  static const _muted = Color(0xFF636366);
  static const _outline = Color(0xFFC6C6C8);

  late final AnimationController _introController;
  late final AnimationController _pulseController;
  late final AnimationController _progressController;
  late final Future<Widget> _nextScreen;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _titleOpacity;
  late final Animation<Offset> _titleSlide;
  late final Animation<double> _subtitleOpacity;
  late final Animation<Offset> _subtitleSlide;
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseOpacity;
  Timer? _navigationTimer;

  @override
  void initState() {
    super.initState();
    FlutterNativeSplash.remove();
    _nextScreen = widget.nextScreenBuilder();
    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    _logoScale = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.05, 0.72, curve: Curves.easeOutBack),
    );
    _logoOpacity = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.05, 0.45, curve: Curves.easeOut),
    );
    _titleOpacity = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.32, 0.78, curve: Curves.easeOut),
    );
    _titleSlide = Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _introController,
            curve: const Interval(0.32, 0.78, curve: Curves.easeOutCubic),
          ),
        );
    _subtitleOpacity = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.46, 0.92, curve: Curves.easeOut),
    );
    _subtitleSlide =
        Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _introController,
            curve: const Interval(0.46, 0.92, curve: Curves.easeOutCubic),
          ),
        );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    )..repeat();
    _pulseScale = Tween<double>(
      begin: 0.9,
      end: 1.45,
    ).animate(CurvedAnimation(parent: _pulseController, curve: Curves.easeOut));
    _pulseOpacity = Tween<double>(
      begin: 0.42,
      end: 0,
    ).animate(CurvedAnimation(parent: _pulseController, curve: Curves.easeOut));
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1850),
    );

    _introController.forward();
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _progressController.forward();
    });
    _navigationTimer = Timer(widget.duration, _goToNext);
  }

  Future<void> _goToNext() async {
    final nextScreen = await _nextScreen;
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 700),
        pageBuilder: (_, _, _) => nextScreen,
        transitionsBuilder: (_, animation, _, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    _introController.dispose();
    _pulseController.dispose();
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('splash-screen'),
      backgroundColor: _surface,
      body: Stack(
        children: [
          Positioned(
            top: -80,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _primary.withValues(alpha: 0.08),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -90,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _secondary.withValues(alpha: 0.06),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                const Spacer(),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 132,
                        height: 132,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            AnimatedBuilder(
                              animation: _pulseController,
                              builder: (context, _) => Opacity(
                                opacity: _pulseOpacity.value,
                                child: Transform.scale(
                                  scale: _pulseScale.value,
                                  child: Container(
                                    width: 96,
                                    height: 96,
                                    decoration: ShapeDecoration(
                                      color: _primary.withValues(alpha: 0.28),
                                      shape: ContinuousRectangleBorder(
                                        borderRadius: BorderRadius.circular(56),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            FadeTransition(
                              opacity: _logoOpacity,
                              child: ScaleTransition(
                                scale: _logoScale,
                                child: Hero(
                                  tag: 'elogbook_logo',
                                  child: Container(
                                    width: 96,
                                    height: 96,
                                    decoration: ShapeDecoration(
                                      gradient: const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [_primaryBright, _primary],
                                      ),
                                      shape: ContinuousRectangleBorder(
                                        borderRadius: BorderRadius.circular(56),
                                      ),
                                      shadows: [
                                        BoxShadow(
                                          color: _primary.withValues(
                                            alpha: 0.28,
                                          ),
                                          blurRadius: 24,
                                          offset: const Offset(0, 12),
                                        ),
                                      ],
                                    ),
                                    child: const Icon(
                                      Icons.auto_stories_rounded,
                                      size: 44,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      FadeTransition(
                        opacity: _titleOpacity,
                        child: SlideTransition(
                          position: _titleSlide,
                          child: const Text(
                            'Smart eLogBook',
                            style: TextStyle(
                              fontFamily: 'Jost',
                              fontSize: 28,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      FadeTransition(
                        opacity: _subtitleOpacity,
                        child: SlideTransition(
                          position: _subtitleSlide,
                          child: const Text(
                            'Internship Logbook & Attendance',
                            style: TextStyle(
                              fontFamily: 'InstrumentSans',
                              fontSize: 14,
                              color: _muted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.only(bottom: 40),
                  child: Column(
                    children: [
                      Container(
                        width: 160,
                        height: 6,
                        decoration: BoxDecoration(
                          color: _outline.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        alignment: Alignment.centerLeft,
                        child: AnimatedBuilder(
                          animation: _progressController,
                          builder: (context, _) {
                            final progress = Curves.easeInOutCubic.transform(
                              _progressController.value,
                            );
                            return Container(
                              width: 160 * progress,
                              height: 6,
                              decoration: BoxDecoration(
                                color: _primary,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Preparing your workspace...',
                        style: TextStyle(
                          fontFamily: 'InstrumentSans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: _muted,
                        ),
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
