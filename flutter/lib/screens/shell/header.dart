import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/academic_year_provider.dart';
import '../../providers/data_mode_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/security_provider.dart';
import '../../widgets/keyboard_shortcuts_dialog.dart';

class DesktopHeader extends StatelessWidget {
  const DesktopHeader({super.key});

  void _showAddSessionDialog(
    BuildContext context,
    AcademicYearProvider ayProvider,
  ) async {
    final nameCtrl = TextEditingController(text: '2026-2027');
    DateTime startDate = DateTime(2026, 6, 1);
    DateTime endDate = DateTime(2027, 5, 31);

    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> pickStart() async {
            final picked = await showDatePicker(
              context: ctx,
              initialDate: startDate,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
              helpText: 'Select Session Start Date',
            );
            if (picked != null) {
              setDialogState(() {
                startDate = picked;
                if (endDate.isBefore(startDate)) {
                  endDate = DateTime(startDate.year + 1, startDate.month, startDate.day - 1);
                }
              });
            }
          }

          Future<void> pickEnd() async {
            final picked = await showDatePicker(
              context: ctx,
              initialDate: endDate,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
              helpText: 'Select Session End Date',
            );
            if (picked != null) {
              setDialogState(() => endDate = picked);
            }
          }

          return AlertDialog(
            title: const Text('Add & Switch to New Academic Session'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Session Name',
                      hintText: '2026-2027',
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Start Date Picker Field
                  InkWell(
                    onTap: pickStart,
                    borderRadius: BorderRadius.circular(8),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Start Date (YYYY-MM-DD)',
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.calendar_month, color: AppTheme.primaryNavy),
                          tooltip: 'Pick Start Date',
                          onPressed: pickStart,
                        ),
                      ),
                      child: Text(
                        fmt(startDate),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  // End Date Picker Field
                  InkWell(
                    onTap: pickEnd,
                    borderRadius: BorderRadius.circular(8),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'End Date (YYYY-MM-DD)',
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.calendar_month, color: AppTheme.primaryNavy),
                          tooltip: 'Pick End Date',
                          onPressed: pickEnd,
                        ),
                      ),
                      child: Text(
                        fmt(endDate),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  if (name.isNotEmpty) {
                    try {
                      await ayProvider.createAndSelectAcademicYear(
                        name,
                        fmt(startDate),
                        fmt(endDate),
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    } catch (e) {
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Error: ${e.toString().replaceAll('ArgumentError: ', '')}'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    }
                  }
                },
                child: const Text('Create & Switch Session'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nav = Provider.of<NavigationProvider>(context);
    final sec = Provider.of<SecurityProvider>(context, listen: false);

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: AppTheme.borderLight, width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              nav.tabTitle,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.textMain,
              ),
            ),
          ),
          Consumer<AcademicYearProvider>(
            builder: (context, ayProvider, child) {
              final activeAy = ayProvider.activeYear;
              final years = ayProvider.years;

              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.bgSlate,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppTheme.borderLight),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 14,
                      color: AppTheme.primaryNavy,
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'Session: ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textMain,
                      ),
                    ),
                    DropdownButtonHideUnderline(
                      child: DropdownButton<int?>(
                        value: activeAy?.id,
                        isDense: true,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryNavy,
                        ),
                        items: [
                          ...years.map(
                            (y) => DropdownMenuItem<int?>(
                              value: y.id,
                              child: Text(
                                y.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryNavy,
                                ),
                              ),
                            ),
                          ),
                          const DropdownMenuItem<int?>(
                            value: -1,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.add,
                                  size: 14,
                                  color: AppTheme.primaryNavy,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  '+ Add New Academic Session',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primaryNavy,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        onChanged: (val) async {
                          if (val == -1) {
                            _showAddSessionDialog(context, ayProvider);
                          } else if (val != null) {
                            await ayProvider.selectAcademicYear(val);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 12),
          Consumer<DataModeProvider>(
            builder: (context, dataModeProvider, child) {
              final mode = dataModeProvider.currentMode;
              Color modeColor;
              IconData modeIcon;

              switch (mode) {
                case DataMode.estimation:
                  modeColor = AppTheme.primaryNavy;
                  modeIcon = Icons.auto_graph_outlined;
                  break;
                case DataMode.actual:
                  modeColor = Colors.teal.shade700;
                  modeIcon = Icons.verified_outlined;
                  break;
                case DataMode.comparison:
                  modeColor = Colors.deepPurple.shade700;
                  modeIcon = Icons.compare_arrows_outlined;
                  break;
              }

              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: modeColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: modeColor.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    Icon(
                      modeIcon,
                      size: 14,
                      color: modeColor,
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'Mode: ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textMain,
                      ),
                    ),
                    DropdownButtonHideUnderline(
                      child: DropdownButton<DataMode>(
                        value: mode,
                        isDense: true,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: modeColor,
                        ),
                        items: DataMode.values.map((m) {
                          Color itemColor = AppTheme.primaryNavy;
                          if (m == DataMode.actual) itemColor = Colors.teal.shade700;
                          if (m == DataMode.comparison) itemColor = Colors.deepPurple.shade700;

                          return DropdownMenuItem<DataMode>(
                            value: m,
                            child: Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: itemColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  m.label,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: itemColor,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            dataModeProvider.setDataMode(val);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 12),
          Tooltip(
            message: 'Keyboard Shortcuts (F1 or Ctrl+/)',
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => showKeyboardShortcutsDialog(context),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.bgSlate,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppTheme.borderLight),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.keyboard_outlined,
                      size: 16,
                      color: AppTheme.primaryNavy,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Shortcuts',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          ElevatedButton.icon(
            onPressed: () => sec.lockApplication(),
            icon: const Icon(Icons.lock_outline, size: 16),
            label: const Text('Lock Application'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
        ],
      ),
    );
  }
}
