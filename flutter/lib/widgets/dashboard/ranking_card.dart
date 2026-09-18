import 'package:flutter/material.dart';
import '../../core/app_theme.dart';

class RankingItem {
  final String label;
  final String value;
  final num rawValue;
  final String? subtitle;
  final Color? color;

  const RankingItem({
    required this.label,
    required this.value,
    required this.rawValue,
    this.subtitle,
    this.color,
  });
}

class RankingCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<RankingItem> items;
  final IconData? icon;
  final Color? accentColor;
  final Widget? action;

  const RankingCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.items,
    this.icon,
    this.accentColor,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final themeColor = accentColor ?? AppTheme.primaryNavy;
    final maxVal = items.fold<num>(0, (prev, element) => element.rawValue > prev ? element.rawValue : prev);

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
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 16, color: themeColor),
                      const SizedBox(width: 6),
                    ],
                    Column(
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
                  ],
                ),
                ?action,
              ],
            ),

            const SizedBox(height: 14),

            // Ranking List
            if (items.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('No rank data available', style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                ),
              )
            else
              ...List.generate(items.length, (index) {
                final item = items[index];
                final rank = index + 1;
                final pct = maxVal > 0 ? (item.rawValue / maxVal) : 0.0;
                final itemColor = item.color ?? (rank == 1 ? AppTheme.primaryGold : (rank == 2 ? themeColor : AppTheme.textMuted));

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: itemColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '$rank',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: itemColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.label,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textMain,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            item.value,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.textMain,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: pct.clamp(0.0, 1.0),
                          backgroundColor: itemColor.withValues(alpha: 0.1),
                          valueColor: AlwaysStoppedAnimation<Color>(itemColor),
                          minHeight: 4,
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
