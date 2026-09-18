import 'package:flutter/material.dart';
import '../core/app_theme.dart';
import '../services/statistics_print_service.dart';

class PrintShareStatisticsButton extends StatelessWidget {
  final StatisticsPrintPayload Function() onGetPayload;
  final String label;
  final bool isCompact;

  const PrintShareStatisticsButton({
    super.key,
    required this.onGetPayload,
    this.label = 'Print & Share Statistics',
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    if (isCompact) {
      return IconButton(
        icon: const Icon(Icons.print_outlined, size: 20),
        tooltip: label,
        style: IconButton.styleFrom(
          backgroundColor: AppTheme.primaryNavy.withValues(alpha: 0.1),
          foregroundColor: AppTheme.primaryNavy,
        ),
        onPressed: () {
          final payload = onGetPayload();
          StatisticsPrintService.showPrintShareModal(context, payload);
        },
      );
    }

    return ElevatedButton.icon(
      onPressed: () {
        final payload = onGetPayload();
        StatisticsPrintService.showPrintShareModal(context, payload);
      },
      icon: const Icon(Icons.print_outlined, size: 17),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppTheme.primaryNavy,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }
}
