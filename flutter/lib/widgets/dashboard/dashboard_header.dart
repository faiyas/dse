import 'package:flutter/material.dart';
import '../../core/app_theme.dart';

class DashboardHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? contextText;
  final Widget? leadingIcon;
  final List<Widget>? actions;
  final List<Color>? gradientColors;
  final Widget? bottomChild;
  final Color? accentBarColor;
  final String? statusBadgeText;
  final Color? statusBadgeColor;

  const DashboardHeader({
    super.key,
    required this.title,
    this.subtitle = 'DIRECTORATE OF SCHOOL EDUCATION • GOVERNMENT OF PUDUCHERRY',
    this.contextText,
    this.leadingIcon,
    this.actions,
    this.gradientColors,
    this.bottomChild,
    this.accentBarColor,
    this.statusBadgeText,
    this.statusBadgeColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = gradientColors ?? const [AppTheme.primaryDarkNavy, Color(0xFF1E3A5F)];
    final accent = accentBarColor ?? AppTheme.primaryGold;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF334E68), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 6,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final hasActions = actions != null && actions!.isNotEmpty;

                Widget buildTitleSection() {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (leadingIcon != null) ...[
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.2), width: 1),
                          ),
                          child: leadingIcon!,
                        ),
                        const SizedBox(width: 14),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                if (subtitle != null && subtitle!.isNotEmpty)
                                  Flexible(
                                    child: Text(
                                      subtitle!.toUpperCase(),
                                      style: const TextStyle(
                                        color: Color(0xFF94A3B8),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.8,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                if (statusBadgeText != null) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: (statusBadgeColor ?? AppTheme.successGreen).withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(
                                        color: (statusBadgeColor ?? AppTheme.successGreen).withValues(alpha: 0.6),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 5,
                                          height: 5,
                                          decoration: BoxDecoration(
                                            color: statusBadgeColor ?? AppTheme.successGreen,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          statusBadgeText!.toUpperCase(),
                                          style: TextStyle(
                                            color: statusBadgeColor ?? AppTheme.successGreen,
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.1,
                                height: 1.2,
                              ),
                            ),
                            if (contextText != null && contextText!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.info_outline, size: 12, color: Color(0xFF38BDF8)),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      contextText!,
                                      style: const TextStyle(
                                        color: Color(0xFFE2E8F0),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  );
                }

                // If wide and actions fit nicely, show title and actions side-by-side
                if (constraints.maxWidth > 1250) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: 4,
                        child: buildTitleSection(),
                      ),
                      if (hasActions) ...[
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 6,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Wrap(
                              alignment: WrapAlignment.end,
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: actions!,
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                } else {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      buildTitleSection(),
                      if (hasActions) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: actions!,
                        ),
                      ],
                    ],
                  );
                }
              },
            ),
          ),
          if (bottomChild != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.2),
                border: const Border(
                  top: BorderSide(color: Color(0xFF334E68), width: 1),
                ),
              ),
              child: bottomChild!,
            ),
          ],
          // Sharp bottom accent rule
          Container(
            height: 2.5,
            width: double.infinity,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(7),
                bottomRight: Radius.circular(7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
