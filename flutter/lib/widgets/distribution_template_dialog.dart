import 'package:flutter/material.dart';
import '../core/app_theme.dart';

class DistributionTemplateDialog extends StatefulWidget {
  final String title;
  final String schemeName;

  const DistributionTemplateDialog({
    super.key,
    required this.title,
    required this.schemeName,
  });

  static Future<int?> show(
    BuildContext context, {
    required String title,
    required String schemeName,
  }) {
    return showDialog<int>(
      context: context,
      builder: (ctx) => DistributionTemplateDialog(
        title: title,
        schemeName: schemeName,
      ),
    );
  }

  @override
  State<DistributionTemplateDialog> createState() =>
      _DistributionTemplateDialogState();
}

class _DistributionTemplateDialogState
    extends State<DistributionTemplateDialog> {
  int _selectedMode = 1; // Default to Item-Specific

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.file_download, color: AppTheme.primaryNavy),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              widget.title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, color: Colors.grey, size: 20),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: 'Close',
            onPressed: () => Navigator.pop(context, null),
          ),
        ],
      ),
      content: SizedBox(
        width: 540,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: Colors.blue, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'The Excel template will be automatically pre-populated with active schools and live student census demand from the database. You only need to enter the distributed quantities!',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.blue.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Select Distribution Excel Format:',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: AppTheme.primaryNavy,
              ),
            ),
            const SizedBox(height: 10),

            _buildOptionCard(
              mode: 0,
              icon: Icons.all_inclusive,
              title: '1. All Items (Consolidated per School)',
              subtitle:
                  'One row per school with total student census pre-filled. Auto-allocates across all items upon import.',
            ),
            const SizedBox(height: 8),

            _buildOptionCard(
              mode: 1,
              icon: Icons.format_list_bulleted,
              title: '2. Item-Specific (Per Title / Item Breakdown)',
              subtitle:
                  'Rows for each school & item with class-specific student demand pre-calculated. Recommended for precise stock logs.',
              badge: 'Recommended',
            ),
            const SizedBox(height: 8),

            _buildOptionCard(
              mode: 2,
              icon: Icons.pie_chart_outline,
              title: '3. Caste-Wise (SC & OEBC / General Split)',
              subtitle:
                  'Granular columns for SC and OEBC / General student targets pre-populated for each item & school.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          icon: const Icon(Icons.download, size: 18),
          label: const Text('Download Template'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryNavy,
          ),
          onPressed: () {
            Navigator.pop(context, _selectedMode);
          },
        ),
      ],
    );
  }

  Widget _buildOptionCard({
    required int mode,
    required IconData icon,
    required String title,
    required String subtitle,
    String? badge,
  }) {
    final isSelected = _selectedMode == mode;
    return InkWell(
      onTap: () => setState(() => _selectedMode = mode),
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primaryNavy.withValues(alpha: 0.05)
              : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? AppTheme.primaryNavy : Colors.grey.shade300,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Radio<int>(
              value: mode,
              groupValue: _selectedMode,
              onChanged: (val) {
                if (val != null) setState(() => _selectedMode = val);
              },
              activeColor: AppTheme.primaryNavy,
            ),
            const SizedBox(width: 4),
            Icon(
              icon,
              color: isSelected ? AppTheme.primaryNavy : Colors.grey.shade600,
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: isSelected
                              ? AppTheme.primaryNavy
                              : AppTheme.textMain,
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.shade100,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: Colors.green.shade800,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 10,
                      color: isSelected
                          ? AppTheme.textMain
                          : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
