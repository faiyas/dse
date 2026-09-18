import 'package:flutter/material.dart';
import 'section_header.dart';

class DashboardSection extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final Widget? headerTrailing;
  final Widget child;
  final EdgeInsetsGeometry? margin;

  const DashboardSection({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.headerTrailing,
    required this.child,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin ?? const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: title,
            subtitle: subtitle,
            icon: icon,
            iconColor: iconColor,
            trailing: headerTrailing,
          ),
          child,
        ],
      ),
    );
  }
}
