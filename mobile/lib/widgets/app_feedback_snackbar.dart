import 'dart:async' show unawaited;

import 'package:flutter/material.dart';

import 'app_status_dialog.dart';

export 'app_status_dialog.dart';

enum AppFeedbackTone { error, warning, info, success }

/// Displays a floating, Apple/Stitch-styled notification banner integrated
/// with the app's light card language (replacing raw dark Material snackbars).
void showAppFeedbackSnackBar(
  BuildContext context, {
  required String message,
  AppFeedbackTone tone = AppFeedbackTone.error,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
}) {
  final safeMessage = sanitizeErrorText(message);
  if (tone == AppFeedbackTone.error) {
    unawaited(
      showAppStatusDialog(
        context,
        tone: AppStatusTone.error,
        title: 'Something went wrong',
        message: safeMessage,
        onRetry: onAction,
      ),
    );
    return;
  }
  if (tone == AppFeedbackTone.success) {
    unawaited(
      showAppStatusDialog(
        context,
        tone: AppStatusTone.success,
        title: 'Done',
        message: safeMessage,
        autoDismiss: true,
      ),
    );
    return;
  }

  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final (
    IconData icon,
    Color iconFg,
    Color iconBg,
    Color borderColor,
    Color cardColor,
  ) = switch (tone) {
    AppFeedbackTone.error => (
      Icons.error_outline_rounded,
      const Color(0xFFBA1A1A),
      const Color(0xFFFDE8E6),
      const Color(0xFFF3C4C4),
      const Color(0xFFFFF5F5),
    ),
    AppFeedbackTone.warning => (
      Icons.warning_amber_rounded,
      const Color(0xFF9E4700),
      const Color(0xFFFFE5CC),
      const Color(0xFFF5D3A8),
      Colors.white,
    ),
    AppFeedbackTone.success => (
      Icons.check_circle_outline_rounded,
      const Color(0xFF006E28),
      const Color(0xFFE0F5E6),
      const Color(0xFFBBE7C9),
      const Color(0xFFF0FBF4),
    ),
    AppFeedbackTone.info => (
      Icons.info_outline_rounded,
      const Color(0xFF0058BC),
      const Color(0xFFE3EFFD),
      const Color(0xFFC5DCFA),
      Colors.white,
    ),
  };

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        padding: EdgeInsets.zero,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        dismissDirection: DismissDirection.horizontal,
        duration: duration ?? const Duration(seconds: 4),
        content: Container(
          key: const Key('app-feedback-toast'),
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderColor, width: 1.1),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1F0B1C30),
                blurRadius: 20,
                offset: Offset(0, 8),
              ),
              BoxShadow(
                color: Color(0x0D0B1C30),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 18, color: iconFg),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  safeMessage,
                  style: const TextStyle(
                    fontFamily: 'InstrumentSans',
                    color: Color(0xFF1C1C1E),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    height: 1.35,
                  ),
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () {
                    messenger.hideCurrentSnackBar();
                    onAction();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFE3EFFD),
                    foregroundColor: const Color(0xFF0058BC),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    textStyle: const TextStyle(
                      fontFamily: 'InstrumentSans',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(actionLabel),
                ),
              ] else ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Dismiss',
                  onPressed: messenger.hideCurrentSnackBar,
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 17,
                    color: Color(0xFF8E8E93),
                  ),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                ),
              ],
            ],
          ),
        ),
      ),
    );
}
