import 'package:flutter/material.dart';
import '../../core/app_theme.dart';

enum InsightType { info, warning, success, alert }

class InsightCard extends StatelessWidget {
  final String title;
  final String message;
  final InsightType type;
  final List<String>? metrics;
  final IconData? customIcon;
  final VoidCallback? onAction;
  final String? actionLabel;

  const InsightCard({
    super.key,
    required this.title,
    required this.message,
    this.type = InsightType.info,
    this.metrics,
    this.customIcon,
    this.onAction,
    this.actionLabel,
  });

  Color _getColor() {
    switch (type) {
      case InsightType.warning:
        return AppTheme.accentAmber;
      case InsightType.alert:
        return AppTheme.errorRed;
      case InsightType.success:
        return AppTheme.successGreen;
      case InsightType.info:
        return AppTheme.primaryNavy;
    }
  }

  IconData _getIcon() {
    if (customIcon != null) return customIcon!;
    switch (type) {
      case InsightType.warning:
        return Icons.warning_amber_rounded;
      case InsightType.alert:
        return Icons.error_outline_rounded;
      case InsightType.success:
        return Icons.check_circle_outline_rounded;
      case InsightType.info:
        return Icons.lightbulb_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (message.trim().isEmpty && (metrics == null || metrics!.isEmpty)) {
      return const SizedBox.shrink();
    }

    final color = _getColor();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border(
          left: BorderSide(color: color, width: 3.5),
          top: const BorderSide(color: AppTheme.borderLight, width: 1),
          right: const BorderSide(color: AppTheme.borderLight, width: 1),
          bottom: const BorderSide(color: AppTheme.borderLight, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(_getIcon(), size: 16, color: color),
              const SizedBox(width: 8),
              Text(
                title.toUpperCase(),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: color,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              if (onAction != null && actionLabel != null)
                TextButton(
                  onPressed: onAction,
                  style: TextButton.styleFrom(
                    foregroundColor: color,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    minimumSize: const Size(0, 24),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(actionLabel!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            message,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppTheme.textMain,
              height: 1.3,
            ),
          ),
          if (metrics != null && metrics!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: metrics!.map((m) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: color.withValues(alpha: 0.25)),
                  ),
                  child: Text(
                    m,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}
