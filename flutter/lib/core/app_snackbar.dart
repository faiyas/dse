import 'dart:async';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import '../services/report_service.dart';

class AppSnackBar {
  static Timer? _activeTimer;

  static void _cancelTimer() {
    _activeTimer?.cancel();
    _activeTimer = null;
  }

  /// Displays the single, sleek green file-saved ribbon with 'OPEN FILE' action.
  /// Guarantees that any previous ribbon is instantly cleared and auto-hides reliably.
  static void showFileSaved(
    BuildContext context, {
    required String title,
    required String filePath,
    Duration duration = const Duration(seconds: 4),
  }) {
    _cancelTimer();
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();

    final snackBar = SnackBar(
      elevation: 6,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      backgroundColor: AppTheme.successGreen,
      duration: duration,
      content: Row(
        children: [
          const Icon(Icons.check_circle_rounded, color: Colors.white, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Colors.white,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  filePath,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.white.withOpacity(0.9),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
      action: SnackBarAction(
        label: 'OPEN FILE',
        textColor: const Color(0xFFFEF08A), // Soft yellow for maximum readability
        onPressed: () {
          _cancelTimer();
          messenger.hideCurrentSnackBar();
          ReportService.openReportFile(filePath);
        },
      ),
    );

    messenger.showSnackBar(snackBar);

    // Guaranteed desktop timer that force-dismisses even if hover occurs
    _activeTimer = Timer(duration, () {
      try {
        messenger.hideCurrentSnackBar();
      } catch (_) {}
    });
  }

  /// Displays an Amber ribbon when the user cancels the save dialog or download.
  static void showCancelled(
    BuildContext context, {
    String message = 'Download cancelled: File was not saved.',
    Duration duration = const Duration(seconds: 3),
  }) {
    _showUniversalRibbon(
      context,
      icon: Icons.info_outline_rounded,
      message: message,
      backgroundColor: const Color(0xFFD97706), // Amber 600
      duration: duration,
    );
  }

  /// Displays an Error / Failure ribbon (Red) when export or download fails.
  static void showError(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 4),
    VoidCallback? onRetry,
  }) {
    final displayMsg = message.toLowerCase().contains('failed') || message.toLowerCase().contains('error')
        ? message
        : 'Download failed: $message';

    _showUniversalRibbon(
      context,
      icon: Icons.error_outline_rounded,
      message: displayMsg,
      backgroundColor: const Color(0xFFDC2626), // Red 600
      duration: duration,
      actionLabel: onRetry != null ? 'RETRY' : null,
      onAction: onRetry,
    );
  }

  /// Displays a single Success message ribbon (Green).
  static void showSuccess(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
  }) {
    _showUniversalRibbon(
      context,
      icon: Icons.check_circle_rounded,
      message: message,
      backgroundColor: AppTheme.successGreen,
      duration: duration,
    );
  }

  /// Displays a single Info / Neutral ribbon (Blue-Grey).
  static void showInfo(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
  }) {
    _showUniversalRibbon(
      context,
      icon: Icons.info_outline_rounded,
      message: message,
      backgroundColor: const Color(0xFF1E293B), // Slate 800
      duration: duration,
    );
  }

  static void _showUniversalRibbon(
    BuildContext context, {
    required IconData icon,
    required String message,
    required Color backgroundColor,
    required Duration duration,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _cancelTimer();
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();

    final snackBar = SnackBar(
      elevation: 6,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      backgroundColor: backgroundColor,
      duration: duration,
      content: Row(
        children: [
          Icon(icon, color: Colors.white, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 12.5,
                color: Colors.white,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      action: actionLabel != null
          ? SnackBarAction(
              label: actionLabel,
              textColor: Colors.white,
              onPressed: () {
                _cancelTimer();
                messenger.hideCurrentSnackBar();
                onAction?.call();
              },
            )
          : null,
    );

    messenger.showSnackBar(snackBar);

    _activeTimer = Timer(duration, () {
      try {
        messenger.hideCurrentSnackBar();
      } catch (_) {}
    });
  }
}
