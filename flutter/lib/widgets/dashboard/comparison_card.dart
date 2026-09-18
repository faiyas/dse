import 'package:flutter/material.dart';
import '../../core/app_theme.dart';

class ComparisonCardItem {
  final String label;
  final String value;
  final num rawValue;
  final Color color;
  final IconData? icon;

  const ComparisonCardItem({
    required this.label,
    required this.value,
    required this.rawValue,
    required this.color,
    this.icon,
  });
}

class ComparisonCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final ComparisonCardItem leftItem;
  final ComparisonCardItem rightItem;
  final String? centerBadge;
  final Widget? trailing;

  const ComparisonCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.leftItem,
    required this.rightItem,
    this.centerBadge,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final total = leftItem.rawValue + rightItem.rawValue;
    final leftPct = total > 0 ? (leftItem.rawValue / total) : 0.5;
    final rightPct = total > 0 ? (rightItem.rawValue / total) : 0.5;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppTheme.borderLight, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textMuted,
                          letterSpacing: 0.5,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
                        ),
                      ],
                    ],
                  ),
                ),
                if (centerBadge != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryNavy.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      centerBadge!,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                  ),
                ?trailing,
              ],
            ),

            const SizedBox(height: 14),

            // Side by Side Stats
            Row(
              children: [
                // Left Stat
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (leftItem.icon != null) ...[
                            Icon(leftItem.icon, size: 14, color: leftItem.color),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            leftItem.label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: leftItem.color,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        leftItem.value,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textMain,
                        ),
                      ),
                      Text(
                        '${(leftPct * 100).toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: leftItem.color,
                        ),
                      ),
                    ],
                  ),
                ),

                // Right Stat
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            rightItem.label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: rightItem.color,
                            ),
                          ),
                          if (rightItem.icon != null) ...[
                            const SizedBox(width: 4),
                            Icon(rightItem.icon, size: 14, color: rightItem.color),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        rightItem.value,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textMain,
                        ),
                      ),
                      Text(
                        '${(rightPct * 100).toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: rightItem.color,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Proportional Progress Split
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 6,
                child: Row(
                  children: [
                    Expanded(
                      flex: ((leftPct * 1000).toInt()).clamp(1, 1000),
                      child: Container(color: leftItem.color),
                    ),
                    const SizedBox(width: 2),
                    Expanded(
                      flex: ((rightPct * 1000).toInt()).clamp(1, 1000),
                      child: Container(color: rightItem.color),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
