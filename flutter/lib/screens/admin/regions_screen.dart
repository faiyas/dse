import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../repositories/region_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/excel_action_toolbar.dart';

class RegionsScreen extends StatefulWidget {
  const RegionsScreen({super.key});

  @override
  State<RegionsScreen> createState() => _RegionsScreenState();
}

class _RegionsScreenState extends State<RegionsScreen> {
  final RegionRepository _repo = RegionRepository();
  final ExcelService _excelService = ExcelService();

  List<RegionItem> _regions = [];
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadRegions();
  }

  Future<void> _loadRegions() async {
    setState(() => _isLoading = true);
    final data = await _repo.getRegions(searchQuery: _searchQuery);
    setState(() {
      _regions = data;
      _isLoading = false;
    });
  }

  void _showRegionDialog([RegionItem? existing]) {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final codeController = TextEditingController(text: existing?.code ?? '');
    final descController = TextEditingController(
      text: existing?.description ?? '',
    );
    String status = existing?.status ?? 'Active';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add New Region' : 'Edit Region'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Region Name* (e.g. Northern Division)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: codeController,
                  decoration: const InputDecoration(
                    labelText: 'Region Code* (e.g. REG_NORTH)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descController,
                  decoration: const InputDecoration(
                    labelText: 'Description (Optional)',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: ['Active', 'Inactive']
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (val) => setDialogState(() => status = val!),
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
                final name = nameController.text.trim();
                final code = codeController.text.trim();
                if (name.isNotEmpty && code.isNotEmpty) {
                  if (existing == null) {
                    await _repo.addRegion(
                      name: name,
                      code: code,
                      description: descController.text.trim().isEmpty
                          ? null
                          : descController.text.trim(),
                      status: status,
                    );
                  } else {
                    await _repo.updateRegion(
                      id: existing.id,
                      name: name,
                      code: code,
                      description: descController.text.trim().isEmpty
                          ? null
                          : descController.text.trim(),
                      status: status,
                    );
                  }
                  if (mounted) Navigator.pop(ctx);
                  _loadRegions();
                }
              },
              child: Text(existing == null ? 'Save Region' : 'Update Region'),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteDialog(RegionItem item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning, color: Colors.red),
            SizedBox(width: 10),
            Text('Confirm Delete'),
          ],
        ),
        content: Text('Delete region "${item.name}" (${item.code})?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _repo.deleteRegion(item.id);
              if (mounted) Navigator.pop(ctx);
              _loadRegions();
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DashboardHeader(
              title: 'Region Territories Master',
              subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • PUDUCHERRY ADMINISTRATIVE DIVISIONS',
              statusBadgeText: '${_regions.length} REGIONS REGISTERED',
              statusBadgeColor: AppTheme.successGreen,
              leadingIcon: const Icon(Icons.map_outlined, color: Colors.white, size: 24),
              actions: [
                ElevatedButton.icon(
                  onPressed: () => _showRegionDialog(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add Region'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryGold,
                    foregroundColor: AppTheme.primaryDarkNavy,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ExcelActionToolbar(
              title: 'Region Administration Excel Operations',
              onGenerateTemplate: () => _excelService.generateRegionsTemplate(),
              onImportExcel: (path) =>
                  _excelService.importRegionsFromExcel(path),
              onExportData: () => _excelService.exportRegionsToExcel(),
              onRefresh: _loadRegions,
            ),
            const SizedBox(height: 12),
            AppDataTable<RegionItem>(
              isLoading: _isLoading,
              data: _regions,
              shrinkWrap: true,
              minTableHeight: 480,
              dataRowMinHeight: 58,
              dataRowMaxHeight: 76,
              headingRowHeight: 50,
              searchHint: 'Search region name or code...',
              onSearchChanged: (query) {
                _searchQuery = query;
                _loadRegions();
              },
              itemType: 'Region',
              onBulkDelete: (items) async {
                await _repo.bulkDeleteRegions(items.map((i) => i.id).toList());
                await _loadRegions();
              },
              columns: [
                AppDataTableColumn<RegionItem>(
                  label: 'S.No',
                  builder: (item) => Text(
                    '${_regions.indexOf(item) + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ),
                AppDataTableColumn<RegionItem>(
                  label: 'Code',
                  builder: (item) => Text(
                    item.code,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
                AppDataTableColumn<RegionItem>(
                  label: 'Region Name',
                  builder: (item) => Text(
                    item.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn<RegionItem>(
                  label: 'Description',
                  builder: (item) => Text(item.description ?? '—'),
                ),
                AppDataTableColumn<RegionItem>(
                  label: 'Status',
                  builder: (item) => Chip(
                    label: Text(
                      item.status,
                      style: TextStyle(
                        fontSize: 11,
                        color: item.status == 'Active'
                            ? Colors.green.shade800
                            : Colors.red.shade800,
                      ),
                    ),
                    backgroundColor: item.status == 'Active'
                        ? Colors.green.withValues(alpha: 0.1)
                        : Colors.red.withValues(alpha: 0.1),
                  ),
                ),
                AppDataTableColumn<RegionItem>(
                  label: 'Actions',
                  builder: (item) => Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.edit,
                          color: Colors.indigo,
                          size: 18,
                        ),
                        tooltip: 'Edit Region',
                        onPressed: () => _showRegionDialog(item),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete,
                          color: Colors.red,
                          size: 18,
                        ),
                        tooltip: 'Delete Region',
                        onPressed: () => _showDeleteDialog(item),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
