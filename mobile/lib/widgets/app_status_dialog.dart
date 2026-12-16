import 'dart:async' show unawaited;
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../data/mobile_api.dart';
import '../services/status_sound.dart';

enum AppStatusTone { success, error }

const _technicalPatterns = [
  'socketexception',
  'clientexception',
  'handshakeexception',
  'formatexception',
  'httpexception',
  'os error',
  'errno',
  'uri=',
  'http://',
  'https://',
  'sqlstate',
  'stack trace',
  'connection refused',
  'connection reset',
  'connection closed',
  'failed host lookup',
  'nodename nor servname',
  'network is unreachable',
  'timed out',
  'timeoutexception',
  'stateerror',
];

String _mapFriendlyText(String raw, String fallback) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return fallback;
  final lower = trimmed.toLowerCase();

  if (lower.contains('failed host lookup') ||
      lower.contains('nodename nor servname') ||
      lower.contains('socketexception') ||
      lower.contains('clientexception') ||
      lower.contains('connection refused') ||
      lower.contains('connection reset') ||
      lower.contains('connection closed') ||
      lower.contains('network is unreachable') ||
      lower.contains('handshakeexception')) {
    return 'No internet connection. Check your network and try again.';
  }
  if (lower.contains('timed out') || lower.contains('timeoutexception')) {
    return 'Request timed out. Please try again.';
  }
  if (lower.contains('permission') && lower.contains('denied')) {
    return 'Permission is needed for this action.';
  }
  if (_technicalPatterns.any(lower.contains) || lower.startsWith('exception:')) {
    return fallback;
  }
  if (trimmed.length > 160) {
    return fallback;
  }
  return trimmed;
}

/// Converts any caught error or exception into a concise user-facing message
/// without leaking sockets, URLs, hostnames, or exception class names.
String friendlyErrorMessage(
  Object error, {
  String fallback = 'Something went wrong. Please try again.',
}) {
  if (error is MobileApiException) {
    return _mapFriendlyText(error.message, fallback);
  }
  final text = error
      .toString()
      .replaceFirst(RegExp(r'^Exception:\s*'), '')
      .trim();
  return _mapFriendlyText(text, fallback);
}

/// Sanitizes an already-formatted banner/toast string so embedded technical
/// details never reach the UI.
String sanitizeErrorText(
  String message, {
  String fallback = 'Something went wrong. Please try again.',
}) {
  return _mapFriendlyText(message, fallback);
}

/// Animated circular badge modeled after Apple/macOS checkmark & cross alerts:
/// draws a circle ring, fills it cleanly, then strokes the checkmark or cross.
class AnimatedStatusIcon extends StatefulWidget {
  const AnimatedStatusIcon({
    required this.isSuccess,
    this.size = 62,
    super.key,
  });

  final bool isSuccess;
  final double size;

  @override
  State<AnimatedStatusIcon> createState() => _AnimatedStatusIconState();
}

class _AnimatedStatusIconState extends State<AnimatedStatusIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 820),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isDismissed && !_controller.isAnimating) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1.0;
      } else {
        _controller.forward();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final semanticKey = Key(
      widget.isSuccess ? 'app-status-icon-success' : 'app-status-icon-error',
    );
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        final pop = t < 0.42
            ? 1.0
            : t < 0.62
            ? 0.94 + 0.10 * ((t - 0.42) / 0.20)
            : t < 0.78
            ? 1.04 - 0.04 * ((t - 0.62) / 0.16)
            : 1.0;
        return Transform.scale(
          scale: pop,
          child: SizedBox(
            key: semanticKey,
            width: widget.size,
            height: widget.size,
            child: CustomPaint(
              painter: _StatusBadgePainter(
                progress: t,
                isSuccess: widget.isSuccess,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StatusBadgePainter extends CustomPainter {
  const _StatusBadgePainter({
    required this.progress,
    required this.isSuccess,
  });

  final double progress;
  final bool isSuccess;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 3;
    final accent = isSuccess
        ? const Color(0xFF28CD72)
        : const Color(0xFFFF453A);

    final ringT = (progress / 0.42).clamp(0.0, 1.0);
    final fillT = ((progress - 0.40) / 0.22).clamp(0.0, 1.0);
    final glyphT = ((progress - 0.60) / 0.40).clamp(0.0, 1.0);

    if (ringT > 0) {
      final ringPaint = Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.6
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * ringT,
        false,
        ringPaint,
      );
    }

    if (fillT > 0) {
      final fillPaint = Paint()
        ..color = accent.withValues(alpha: fillT)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(center, radius * (0.85 + 0.15 * fillT), fillPaint);
    }

    if (glyphT > 0) {
      final glyphPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.095
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      if (isSuccess) {
        final p1 = Offset(
          center.dx - radius * 0.40,
          center.dy + radius * 0.04,
        );
        final p2 = Offset(
          center.dx - radius * 0.09,
          center.dy + radius * 0.34,
        );
        final p3 = Offset(
          center.dx + radius * 0.44,
          center.dy - radius * 0.28,
        );
        final path = Path()..moveTo(p1.dx, p1.dy);
        if (glyphT < 0.45) {
          final seg = glyphT / 0.45;
          path.lineTo(
            p1.dx + (p2.dx - p1.dx) * seg,
            p1.dy + (p2.dy - p1.dy) * seg,
          );
        } else {
          final seg = (glyphT - 0.45) / 0.55;
          path.lineTo(p2.dx, p2.dy);
          path.lineTo(
            p2.dx + (p3.dx - p2.dx) * seg,
            p2.dy + (p3.dy - p2.dy) * seg,
          );
        }
        canvas.drawPath(path, glyphPaint);
      } else {
        final d = radius * 0.34;
        final a1 = Offset(center.dx - d, center.dy - d);
        final a2 = Offset(center.dx + d, center.dy + d);
        final b1 = Offset(center.dx + d, center.dy - d);
        final b2 = Offset(center.dx - d, center.dy + d);

        final firstSeg = (glyphT / 0.5).clamp(0.0, 1.0);
        canvas.drawLine(
          a1,
          Offset(a1.dx + (a2.dx - a1.dx) * firstSeg, a1.dy + (a2.dy - a1.dy) * firstSeg),
          glyphPaint,
        );
        if (glyphT > 0.5) {
          final secondSeg = ((glyphT - 0.5) / 0.5).clamp(0.0, 1.0);
          canvas.drawLine(
            b1,
            Offset(b1.dx + (b2.dx - b1.dx) * secondSeg, b1.dy + (b2.dy - b1.dy) * secondSeg),
            glyphPaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StatusBadgePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.isSuccess != isSuccess;
}

NavigatorState? _activeStatusNavigator;
Object? _activeStatusToken;

/// Shows an Apple-style iOS Liquid Glass frosted card for success or error states.
/// Success defaults to a light green frosted card that animates for ~2s + chime;
/// Error uses a dark frosted card with an animated X and simple message.
Future<void> showAppStatusDialog(
  BuildContext context, {
  required AppStatusTone tone,
  required String title,
  required String message,
  bool? autoDismiss,
  VoidCallback? onRetry,
}) async {
  if (!context.mounted) return;
  final nav = Navigator.maybeOf(context, rootNavigator: true) ??
      Navigator.maybeOf(context);
  if (_activeStatusToken != null && (_activeStatusNavigator?.mounted ?? false)) {
    return;
  }
  final token = Object();
  _activeStatusToken = token;
  _activeStatusNavigator = nav;

  void releaseToken() {
    if (_activeStatusToken == token) {
      _activeStatusToken = null;
      _activeStatusNavigator = null;
    }
  }

  final isSuccess = tone == AppStatusTone.success;
  final shouldAutoDismiss = autoDismiss ?? isSuccess;
  unawaited(playStatusSound(isSuccess: isSuccess));

  try {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: title,
      barrierColor: Colors.black.withValues(alpha: 0.24),
      transitionDuration: const Duration(milliseconds: 220),
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
      pageBuilder: (dialogContext, _, _) => _AppStatusCard(
        tone: tone,
        title: title,
        message: tone == AppStatusTone.error ? sanitizeErrorText(message) : message,
        autoDismiss: shouldAutoDismiss,
        onRetry: onRetry,
        onDispose: releaseToken,
      ),
    );
  } finally {
    releaseToken();
  }
}

class _AppStatusCard extends StatefulWidget {
  const _AppStatusCard({
    required this.tone,
    required this.title,
    required this.message,
    required this.autoDismiss,
    required this.onDispose,
    this.onRetry,
  });

  final AppStatusTone tone;
  final String title;
  final String message;
  final bool autoDismiss;
  final VoidCallback onDispose;
  final VoidCallback? onRetry;

  @override
  State<_AppStatusCard> createState() => _AppStatusCardState();
}

class _AppStatusCardState extends State<_AppStatusCard>
    with SingleTickerProviderStateMixin {
  AnimationController? _autoController;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoDismiss) {
      _autoController = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2000),
        animationBehavior: AnimationBehavior.preserve,
      )
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            _closeDialog();
          }
        })
        ..forward();
    }
  }

  void _closeDialog() {
    if (_dismissed || !mounted) return;
    _dismissed = true;
    Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    _autoController?.dispose();
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSuccess = widget.tone == AppStatusTone.success;
    final gradientColors = isSuccess
        ? const [Color(0xC6DCFCE7), Color(0xB8BBF7D0)]
        : const [Color(0xCC2A2A2E), Color(0xC21E1E22)];
    final borderColor = isSuccess
        ? Colors.white.withValues(alpha: 0.70)
        : Colors.white.withValues(alpha: 0.18);
    final titleColor = isSuccess ? const Color(0xFF0D3B22) : Colors.white;
    final bodyColor = isSuccess
        ? const Color(0xFF1E5235)
        : const Color(0xFFE5E5EA);
    final maxWidth = math.min(296.0, MediaQuery.sizeOf(context).width - 56);
    final hasButtons = !isSuccess || !widget.autoDismiss;

    Widget card = Center(
      child: Material(
        color: Colors.transparent,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: isSuccess && widget.autoDismiss ? _closeDialog : null,
          child: SizedBox(
            width: maxWidth,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                child: Container(
                  key: const Key('app-status-dialog'),
                  padding: EdgeInsets.fromLTRB(
                    22,
                    24,
                    22,
                    hasButtons ? 20 : 24,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: gradientColors,
                    ),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: borderColor, width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isSuccess ? 0.14 : 0.30,
                        ),
                        blurRadius: 32,
                        offset: const Offset(0, 16),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedStatusIcon(isSuccess: isSuccess, size: 64),
                      const SizedBox(height: 16),
                      Text(
                        widget.title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Jost',
                          color: titleColor,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.message,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'InstrumentSans',
                          color: bodyColor,
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                      if (hasButtons) ...[
                        const SizedBox(height: 18),
                        if (isSuccess)
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              key: const Key('app-status-ok'),
                              onPressed: _closeDialog,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF1F9D55),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                minimumSize: const Size.fromHeight(44),
                                shape: const StadiumBorder(),
                                textStyle: const TextStyle(
                                  fontFamily: 'InstrumentSans',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              child: const Text('Done'),
                            ),
                          )
                        else if (widget.onRetry != null)
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton(
                                  key: const Key('app-status-close'),
                                  onPressed: _closeDialog,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0x3DFFFFFF),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    minimumSize: const Size.fromHeight(44),
                                    shape: const StadiumBorder(),
                                    textStyle: const TextStyle(
                                      fontFamily: 'InstrumentSans',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  child: const Text('Close'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: FilledButton(
                                  key: const Key('app-status-retry'),
                                  onPressed: () {
                                    _closeDialog();
                                    widget.onRetry?.call();
                                  },
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF0A84FF),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    minimumSize: const Size.fromHeight(44),
                                    shape: const StadiumBorder(),
                                    textStyle: const TextStyle(
                                      fontFamily: 'InstrumentSans',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  child: const Text('Retry'),
                                ),
                              ),
                            ],
                          )
                        else
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              key: const Key('app-status-ok'),
                              onPressed: _closeDialog,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF0A84FF),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                minimumSize: const Size.fromHeight(44),
                                shape: const StadiumBorder(),
                                textStyle: const TextStyle(
                                  fontFamily: 'InstrumentSans',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              child: const Text('OK'),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (_autoController != null) {
      card = AnimatedBuilder(
        animation: _autoController!,
        builder: (context, child) {
          final v = _autoController!.value;
          final opacity = v <= 0.87 ? 1.0 : ((1.0 - v) / 0.13).clamp(0.0, 1.0);
          return Opacity(opacity: opacity, child: child);
        },
        child: card,
      );
    }

    return card;
  }
}
