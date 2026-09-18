import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import 'dashboard_filter_chip.dart';

class FilterDropdownSpec {
  final String label;
  final String value;
  final List<String> items;
  final ValueChanged<String?> onChanged;
  final Widget? icon;

  const FilterDropdownSpec({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.icon,
  });
}

class DashboardFilterBar extends StatelessWidget {
  final List<FilterDropdownSpec> filters;
  final VoidCallback? onRefresh;
  final VoidCallback? onClear;
  final Color? backgroundColor;
  final Color? borderColor;
  final List<Widget>? extraActions;
  final Map<String, String>? activeFiltersSummary;

  const DashboardFilterBar({
    super.key,
    required this.filters,
    this.onRefresh,
    this.onClear,
    this.backgroundColor,
    this.borderColor,
    this.extraActions,
    this.activeFiltersSummary,
  });

  Widget _buildDropdown(FilterDropdownSpec spec) {
    final selectedVal = spec.items.contains(spec.value) ? spec.value : spec.items.first;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (spec.icon != null) ...[
            spec.icon!,
            const SizedBox(width: 4),
          ],
          Text(
            '${spec.label}: ',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: AppTheme.textMuted,
            ),
          ),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              dropdownColor: Colors.white,
              value: selectedVal,
              style: const TextStyle(
                color: AppTheme.textMain,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
              items: spec.items.map((it) {
                return DropdownMenuItem<String>(
                  value: it,
                  child: Text(it),
                );
              }).toList(),
              onChanged: spec.onChanged,
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = backgroundColor ?? Colors.white;
    final bdrColor = borderColor ?? AppTheme.borderLight;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: bdrColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...filters.map(_buildDropdown),
              ...?extraActions,
              if (onRefresh != null)
                ElevatedButton.icon(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh, size: 14),
                  label: const Text('Refresh'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryNavy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    minimumSize: const Size(0, 32),
                    textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              if (onClear != null)
                OutlinedButton.icon(
                  onPressed: onClear,
                  icon: const Icon(Icons.filter_alt_off, size: 14),
                  label: const Text('Clear Filters'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textMuted,
                    side: const BorderSide(color: AppTheme.borderLight),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    minimumSize: const Size(0, 32),
                    textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          if (activeFiltersSummary != null && activeFiltersSummary!.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(color: AppTheme.borderLight, height: 1),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Active Scope:',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textMuted,
                  ),
                ),
                ...activeFiltersSummary!.entries.map(
                  (e) => DashboardFilterChip(
                    label: e.key,
                    value: e.value,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
