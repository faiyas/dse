import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../repositories/master_dropdown_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/excel_action_toolbar.dart';

class MasterDropdownsScreen extends StatefulWidget {
  const MasterDropdownsScreen({super.key});

  @override
  State<MasterDropdownsScreen> createState() => _MasterDropdownsScreenState();
}

class _MasterDropdownsScreenState extends State<MasterDropdownsScreen>
    with SingleTickerProviderStateMixin {
  final MasterDropdownRepository _repo = MasterDropdownRepository();
  final ExcelService _excelService = ExcelService();
  late TabController _tabController;

  final List<Map<String, String>> _categories = [
    {
      'key': 'Subject',
      'title': '📚 Textbook Subjects',
      'desc': 'Subjects for NCERT & Samacheer Kalvi books',
    },
    {
      'key': 'Medium',
      'title': '🗣️ Medium of Instruction',
      'desc': 'Instruction mediums (English, Tamil, Hindi, etc.)',
    },
    {
      'key': 'MeasurementUnit',
      'title': '📏 Garment Measurement Units',
      'desc': 'Units for uniform items (Meters, Sets, Pieces, etc.)',
    },
    {
      'key': 'RulingType',
      'title': '📝 Notebook Ruling Types',
      'desc': 'Notebook styles (Four Line, Single Line, Unruled, etc.)',
    },
    {
      'key': 'Gender',
      'title': '👔 Target Genders',
      'desc': 'Gender options for uniform & tailoring allocation rules',
    },
    {
      'key': 'ClassLevel',
      'title': '🏫 Class Levels',
      'desc': 'School grade class levels (Class 1 to Class 12)',
    },
  ];

  Map<String, List<MasterDropdownOption>> _data = {};
  Map<String, String> _searchQueries = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _categories.length, vsync: this);
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);
    final Map<String, List<MasterDropdownOption>> map = {};
    for (var cat in _categories) {
      final key = cat['key']!;
      map[key] = await _repo.getOptions(key);
    }
    setState(() {
      _data = map;
      _isLoading = false;
    });
  }

  void _showAddEditDialog(String category, [MasterDropdownOption? existing]) {
    final controller = TextEditingController(text: existing?.value ?? '');
    final catInfo = _categories.firstWhere((c) => c['key'] == category);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          existing == null
              ? 'Add New Option: ${catInfo['key']}'
              : 'Edit Master Value',
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Option Value*',
                  hintText: 'e.g. Environmental Studies',
                  border: const OutlineInputBorder(),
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
              final val = controller.text.trim();
              if (val.isNotEmpty) {
                if (existing == null) {
                  await _repo.addOption(category, val);
                } else {
                  await _repo.updateOption(existing.id, val);
                }
                if (mounted) Navigator.pop(ctx);
                _loadAll();
              }
            },
            child: Text(existing == null ? 'Save Option' : 'Update Option'),
          ),
        ],
      ),
    );
  }

  void _showDeleteDialog(MasterDropdownOption item) async {
    final usageCount = await _repo.checkUsageCount(item.category, item.value);

    if (!mounted) return;

    if (usageCount > 0) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange),
              SizedBox(width: 10),
              Text('Delete Master Option'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Option "${item.value}" is currently referenced in $usageCount database record(s).',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              const Text(
                'You can choose to DEACTIVATE it (hides from new dropdowns while preserving history) or PERMANENTLY DELETE it.',
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.amber.shade900),
              icon: const Icon(Icons.archive_outlined, size: 16),
              label: const Text('Deactivate / Archive'),
              onPressed: () async {
                await _repo.toggleActive(item.id, false);
                if (mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Option "${item.value}" has been deactivated.'),
                      backgroundColor: Colors.orange,
                    ),
                  );
                }
                _loadAll();
              },
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              icon: const Icon(Icons.delete_forever, size: 16),
              label: const Text('Permanently Delete'),
              onPressed: () async {
                await _repo.deleteOption(item.id);
                if (mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Option "${item.value}" permanently deleted.'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                _loadAll();
              },
            ),
          ],
        ),
      );
    } else {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.delete_forever, color: Colors.red),
              SizedBox(width: 10),
              Text('Confirm Master Option Deletion'),
            ],
          ),
          content: Text(
            'Are you sure you want to permanently delete option "${item.value}"?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            OutlinedButton(
              onPressed: () async {
                await _repo.toggleActive(item.id, false);
                if (mounted) Navigator.pop(ctx);
                _loadAll();
              },
              child: const Text('Deactivate Only'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                await _repo.deleteOption(item.id);
                if (mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Option "${item.value}" permanently deleted.'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                _loadAll();
              },
              child: const Text('Permanently Delete'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DashboardHeader(
              title: 'Master Dropdown Entities & Values',
              subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • SYSTEM NOMINAL LOOKUPS & OPTIONS',
              statusBadgeText: '${_categories.length} MASTER CATEGORIES',
              statusBadgeColor: AppTheme.successGreen,
              leadingIcon: const Icon(Icons.tune_outlined, color: Colors.white, size: 24),
              actions: [
                ElevatedButton.icon(
                  onPressed: _loadAll,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Refresh Masters'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryGold,
                    foregroundColor: AppTheme.primaryDarkNavy,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Category Tab Bar
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: TabBar(
                controller: _tabController,
                isScrollable: true,
                labelColor: AppTheme.primaryNavy,
                unselectedLabelColor: AppTheme.textMuted,
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
                indicatorColor: AppTheme.primaryNavy,
                indicatorWeight: 3,
                tabs: _categories.map((c) => Tab(text: c['title'])).toList(),
              ),
            ),
            const SizedBox(height: 12),

            // Tab Views Content with Flex Layout (Expanded) - NO OVERFLOW!
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: _categories.map((cat) {
                  final key = cat['key']!;
                  final all = _data[key] ?? [];
                  final q = (_searchQueries[key] ?? '').toLowerCase();
                  final list = q.isEmpty
                      ? all
                      : all.where((o) => o.value.toLowerCase().contains(q)).toList();

                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.info_outline,
                                color: Colors.indigo,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  cat['desc']!,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.textMain,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        ExcelActionToolbar(
                          title: '${cat['key']} Master Excel Operations',
                          onGenerateTemplate: () =>
                              _excelService.generateMasterDropdownsTemplate(
                            category: key,
                          ),
                          onImportExcel: (path) =>
                              _excelService.importMasterDropdownsFromExcel(path),
                          onExportData: () =>
                              _excelService.exportMasterDropdownsToExcel(
                            category: key,
                          ),
                          onRefresh: _loadAll,
                        ),
                        const SizedBox(height: 8),
                        AppDataTable<MasterDropdownOption>(
                          isLoading: _isLoading,
                          data: list,
                          shrinkWrap: true,
                          minTableHeight: 480,
                          dataRowMinHeight: 58,
                          dataRowMaxHeight: 76,
                          headingRowHeight: 50,
                          searchHint: 'Search ${cat['key']} options...',
                          onSearchChanged: (q) => setState(() =>
                              _searchQueries[key] = q),
                          headerAction: ElevatedButton.icon(
                            onPressed: () => _showAddEditDialog(key),
                            icon: const Icon(Icons.add),
                            label: Text('Add New ${cat['key']}'),
                          ),
                          columns: [
                            AppDataTableColumn<MasterDropdownOption>(
                              label: 'S.No',
                              builder: (item) => Text(
                                '${list.indexOf(item) + 1}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            ),
                            AppDataTableColumn<MasterDropdownOption>(
                              label: 'Master Dropdown Value',
                              builder: (item) => Text(
                                item.value,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: AppTheme.primaryNavy,
                                ),
                              ),
                            ),
                            AppDataTableColumn<MasterDropdownOption>(
                              label: 'Category',
                              builder: (item) => Chip(
                                label: Text(
                                  item.category,
                                  style: const TextStyle(fontSize: 10),
                                ),
                                backgroundColor: Colors.indigo.withValues(
                                  alpha: 0.08,
                                ),
                              ),
                            ),
                            AppDataTableColumn<MasterDropdownOption>(
                              label: 'Status',
                              builder: (item) => Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: item.isActive
                                      ? AppTheme.successGreen.withOpacity(0.12)
                                      : Colors.grey.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: item.isActive
                                        ? AppTheme.successGreen
                                        : Colors.grey,
                                  ),
                                ),
                                child: Text(
                                  item.isActive ? 'ACTIVE' : 'INACTIVE',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: item.isActive
                                        ? AppTheme.successGreen
                                        : Colors.grey.shade700,
                                  ),
                                ),
                              ),
                            ),
                            AppDataTableColumn<MasterDropdownOption>(
                              label: 'Actions',
                              builder: (item) => Row(
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      item.isActive
                                          ? Icons.toggle_on
                                          : Icons.toggle_off,
                                      color: item.isActive
                                          ? AppTheme.successGreen
                                          : Colors.grey,
                                      size: 26,
                                    ),
                                    tooltip: item.isActive
                                        ? 'Deactivate Option'
                                        : 'Activate Option',
                                    onPressed: () async {
                                      await _repo.toggleActive(
                                        item.id,
                                        !item.isActive,
                                      );
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              item.isActive
                                                  ? 'Deactivated "${item.value}"'
                                                  : 'Restored "${item.value}"',
                                            ),
                                          ),
                                        );
                                      }
                                      _loadAll();
                                    },
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit,
                                      color: Colors.indigo,
                                      size: 18,
                                    ),
                                    tooltip: 'Edit Option Value',
                                    onPressed: () =>
                                        _showAddEditDialog(key, item),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete,
                                      color: Colors.red,
                                      size: 18,
                                    ),
                                    tooltip: 'Delete / Archive Option',
                                    onPressed: () => _showDeleteDialog(item),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
