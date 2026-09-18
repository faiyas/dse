import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/academic_year_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/dashboard/dashboard_header.dart';

class AcademicYearsScreen extends StatefulWidget {
  const AcademicYearsScreen({super.key});

  @override
  State<AcademicYearsScreen> createState() => _AcademicYearsScreenState();
}

class _AcademicYearsScreenState extends State<AcademicYearsScreen> {
  final AcademicYearRepository _repo = AcademicYearRepository();
  List<AcademicYear> _years = [];
  List<AcademicYear> _allYears = [];
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadYears();
  }

  Future<void> _loadYears() async {
    setState(() => _isLoading = true);
    final data = await _repo.getAllAcademicYears();
    setState(() {
      _allYears = data;
      _years = _applySearch(data);
      _isLoading = false;
    });
  }

  List<AcademicYear> _applySearch(List<AcademicYear> source) {
    if (_searchQuery.isEmpty) return source;
    final q = _searchQuery.toLowerCase();
    return source.where((y) {
      if (y.name.toLowerCase().contains(q)) return true;
      if ((y.startDate ?? '').toLowerCase().contains(q)) return true;
      if ((y.endDate ?? '').toLowerCase().contains(q)) return true;
      final status = y.isActive ? 'active' : (y.isArchived ? 'archived' : 'inactive');
      if (status.contains(q)) return true;
      return false;
    }).toList();
  }

  String _formatDisplayDate(String? rawDate) {
    if (rawDate == null || rawDate.isEmpty) return 'N/A';
    try {
      if (rawDate.contains('T')) {
        final parsed = DateTime.parse(rawDate);
        return '${parsed.year.toString().padLeft(4, '0')}-${parsed.month.toString().padLeft(2, '0')}-${parsed.day.toString().padLeft(2, '0')}';
      }
      return rawDate;
    } catch (_) {
      return rawDate;
    }
  }

  void _showAddYearDialog([AcademicYear? editItem]) {
    final isEditing = editItem != null;
    final nameController = TextEditingController(text: isEditing ? editItem.name : '2026-2027');
    DateTime startDate = DateTime(2026, 6, 1);
    DateTime endDate = DateTime(2027, 5, 31);

    if (isEditing) {
      if (editItem.startDate != null) {
        try {
          startDate = DateTime.parse(editItem.startDate!);
        } catch (_) {}
      }
      if (editItem.endDate != null) {
        try {
          endDate = DateTime.parse(editItem.endDate!);
        } catch (_) {}
      }
    }

    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> pickStart() async {
            final picked = await showDatePicker(
              context: ctx,
              initialDate: startDate,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
              helpText: 'Select Start Date',
            );
            if (picked != null) setDialogState(() => startDate = picked);
          }

          Future<void> pickEnd() async {
            final picked = await showDatePicker(
              context: ctx,
              initialDate: endDate,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
              helpText: 'Select End Date',
            );
            if (picked != null) setDialogState(() => endDate = picked);
          }

          return AlertDialog(
            title: Text(isEditing ? 'Edit Academic Session' : 'Add Academic Session'),
            content: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Session Name (e.g., 2026-2027)',
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Start Date Picker
                  InkWell(
                    onTap: pickStart,
                    borderRadius: BorderRadius.circular(8),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Start Date',
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.calendar_today, size: 18),
                          onPressed: pickStart,
                        ),
                      ),
                      child: Text(
                        fmt(startDate),
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // End Date Picker
                  InkWell(
                    onTap: pickEnd,
                    borderRadius: BorderRadius.circular(8),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'End Date',
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.calendar_today, size: 18),
                          onPressed: pickEnd,
                        ),
                      ),
                      child: Text(
                        fmt(endDate),
                        style: const TextStyle(fontSize: 15),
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
                  if (nameController.text.trim().isNotEmpty) {
                    try {
                      final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
                      if (isEditing) {
                        await ayProvider.updateAcademicYear(
                          editItem.id,
                          nameController.text.trim(),
                          fmt(startDate),
                          fmt(endDate),
                        );
                      } else {
                        await ayProvider.createAndSelectAcademicYear(
                          nameController.text.trim(),
                          fmt(startDate),
                          fmt(endDate),
                        );
                      }
                      if (mounted) Navigator.pop(ctx);
                      _loadYears();
                    } catch (e) {
                      if (mounted) {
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
                child: Text(isEditing ? 'Update Session' : 'Add Session'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeSession = _allYears.where((y) => y.isActive).firstOrNull;

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DashboardHeader(
              title: 'Academic Sessions Management',
              subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • STATUTORY PROCUREMENT CYCLES',
              contextText: activeSession != null ? 'Active Working Session: ${activeSession.name}' : 'No Active Session Configured',
              statusBadgeText: activeSession != null ? 'ACTIVE: ${activeSession.name}' : 'NO ACTIVE SESSION',
              statusBadgeColor: activeSession != null ? AppTheme.successGreen : AppTheme.accentAmber,
              leadingIcon: const Icon(Icons.calendar_month_outlined, color: Colors.white, size: 24),
              actions: [
                ElevatedButton.icon(
                  onPressed: () => _showAddYearDialog(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add Session'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryGold,
                    foregroundColor: AppTheme.primaryDarkNavy,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            AppDataTable<AcademicYear>(
              isLoading: _isLoading,
              data: _years,
              shrinkWrap: true,
              minTableHeight: 480,
              dataRowMinHeight: 58,
              dataRowMaxHeight: 76,
              headingRowHeight: 50,
              searchHint: 'Search sessions...',
              onSearchChanged: (q) => setState(() {
                _searchQuery = q;
                _years = _applySearch(_allYears);
              }),
              columns: [
                AppDataTableColumn<AcademicYear>(
                  label: 'S.No',
                  builder: (item) => Text(
                    '${_years.indexOf(item) + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ),
                AppDataTableColumn<AcademicYear>(
                  label: 'Session Name',
                  builder: (item) => Text(
                    item.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn<AcademicYear>(
                  label: 'Start Date',
                  builder: (item) => Text(_formatDisplayDate(item.startDate)),
                ),
                AppDataTableColumn<AcademicYear>(
                  label: 'End Date',
                  builder: (item) => Text(_formatDisplayDate(item.endDate)),
                ),
                AppDataTableColumn<AcademicYear>(
                  label: 'Status',
                  builder: (item) {
                    if (item.isActive) {
                      return const Chip(
                        label: Text(
                          'ACTIVE SESSION',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        backgroundColor: AppTheme.successGreen,
                      );
                    }
                    if (item.isArchived) {
                      return const Chip(
                        label: Text(
                          'ARCHIVED',
                          style: TextStyle(fontSize: 11),
                        ),
                        backgroundColor: Colors.grey,
                      );
                    }
                    return const Chip(
                      label: Text('INACTIVE', style: TextStyle(fontSize: 11)),
                    );
                  },
                ),
                AppDataTableColumn<AcademicYear>(
                  label: 'Actions',
                  builder: (item) {
                    return Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.edit_outlined,
                            color: Colors.indigo,
                            size: 18,
                          ),
                          tooltip: 'Edit Session',
                          onPressed: () => _showAddYearDialog(item),
                        ),
                        const SizedBox(width: 4),
                        if (!item.isActive)
                          OutlinedButton.icon(
                            onPressed: () async {
                              final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
                              await ayProvider.selectAcademicYear(item.id);
                              _loadYears();
                            },
                            icon: const Icon(
                              Icons.check_circle_outline,
                              size: 14,
                            ),
                            label: const Text(
                              'Set Active',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        const SizedBox(width: 4),
                        IconButton(
                          icon: const Icon(
                            Icons.restart_alt,
                            color: Colors.orange,
                            size: 18,
                          ),
                          tooltip: 'Reset Session Data (Start from 0)',
                          onPressed: () => _confirmResetSessionData(item),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          icon: Icon(
                            item.isArchived ? Icons.unarchive : Icons.archive,
                            color: Colors.blueGrey,
                            size: 18,
                          ),
                          tooltip: item.isArchived ? 'Unarchive' : 'Archive',
                          onPressed: () async {
                            await _repo.toggleArchive(
                              item.id,
                              !item.isArchived,
                            );
                            _loadYears();
                          },
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _confirmResetSessionData(AcademicYear ay) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.orange),
            const SizedBox(width: 10),
            Text('Reset Session ${ay.name} Data'),
          ],
        ),
        content: Text(
          'Reset all student census counts and distribution records to ZERO for session "${ay.name}"?\n\n'
          'Note: All master infrastructure (Regions, Zones, Schools, Uniform Catalog, Textbook Catalog, Notebook Catalog) will remain completely safe.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange.shade800),
            onPressed: () async {
              await _repo.resetAcademicYearSessionDataToZero(academicYearId: ay.id);
              if (mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Session ${ay.name} distribution & census data reset to 0.'),
                    backgroundColor: AppTheme.successGreen,
                  ),
                );
              }
              _loadYears();
            },
            child: const Text('Reset Session to 0'),
          ),
        ],
      ),
    );
  }
}
