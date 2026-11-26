import 'dart:async';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import '../services/report_service.dart';

class AppSnackBar {
  /// Displays the green file-saved ribbon with 'OPEN FILE' action.
  /// GUARANTEED to auto-close after [duration] (default: 5 seconds) even on desktop
  /// where Flutter pauses snackbar timers during mouse hover or accessibility.
  static void showFileSaved(
    BuildContext context, {
    required String title,
    required String filePath,
    Duration duration = const Duration(seconds: 5),
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();

    Timer? autoDismissTimer;

    final snackBar = SnackBar(
      content: Text('$title\n$filePath'),
      backgroundColor: AppTheme.successGreen,
      duration: duration,
      action: SnackBarAction(
        label: 'OPEN FILE',
        textColor: Colors.white,
        onPressed: () {
          autoDismissTimer?.cancel();
          messenger.hideCurrentSnackBar();
          ReportService.openReportFile(filePath);
        },
      ),
    );

    messenger.showSnackBar(snackBar);

    // Explicit Dart Timer that forces dismissal after 5 seconds
    autoDismissTimer = Timer(duration, () {
      try {
        messenger.hideCurrentSnackBar();
      } catch (_) {}
    });
  }

  /// Displays a success message snackbar with guaranteed auto-dismiss after [duration].
  static void showSuccess(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 5),
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.successGreen,
        duration: duration,
      ),
    );
    Timer(duration, () {
      try {
        messenger.hideCurrentSnackBar();
      } catch (_) {}
    });
  }

  /// Displays an error message snackbar with guaranteed auto-dismiss after [duration].
  static void showError(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 5),
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.errorRed,
        duration: duration,
      ),
    );
    Timer(duration, () {
      try {
        messenger.hideCurrentSnackBar();
      } catch (_) {}
    });
  }

  /// Displays an info/warning snackbar with guaranteed auto-dismiss after [duration].
  static void showInfo(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.blueGrey.shade800,
        duration: duration,
      ),
    );
    Timer(duration, () {
      try {
        messenger.hideCurrentSnackBar();
      } catch (_) {}
    });
  }
}

