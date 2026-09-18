import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../repositories/region_repository.dart';
import '../../repositories/zone_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/excel_action_toolbar.dart';

class ZonesScreen extends StatefulWidget {
  const ZonesScreen({super.key});

  @override
  State<ZonesScreen> createState() => _ZonesScreenState();
}

class _ZonesScreenState extends State<ZonesScreen> {
  final ZoneRepository _repo = ZoneRepository();
  final RegionRepository _regionRepo = RegionRepository();
  final ExcelService _excelService = ExcelService();

  List<ZoneItem> _zones = [];
  List<RegionItem> _regions = [];
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final zData = await _repo.getZones(searchQuery: _searchQuery);
    final rData = await _regionRepo.getRegions();
    setState(() {
      _zones = zData;
      _regions = rData;
      _isLoading = false;
    });
  }

  void _showZoneDialog([ZoneItem? existing]) {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final codeController = TextEditingController(text: existing?.code ?? '');
    final headController = TextEditingController(
      text: existing?.headName ?? '',
    );
    final desigController = TextEditingController(
      text: existing?.headDesignation ?? '',
    );
    final phoneController = TextEditingController(text: existing?.phone ?? '');
    int? selectedRegionId =
        existing?.regionId ?? (_regions.isNotEmpty ? _regions.first.id : null);
    String status = existing?.status ?? 'Active';

    if (_regions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('At least one Region must exist before adding a Zone.'),
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            existing == null
                ? 'Add Sub-District Zone'
                : 'Edit Sub-District Zone',
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 460,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: selectedRegionId,
                    decoration: const InputDecoration(
                      labelText: 'Parent Region*',
                    ),
                    items: _regions
                        .map(
                          (r) => DropdownMenuItem(
                            value: r.id,
                            child: Text(r.name),
                          ),
                        )
                        .toList(),
                    onChanged: (val) =>
                        setDialogState(() => selectedRegionId = val),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Zone Name* (e.g. Zone North 1)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: codeController,
                    decoration: const InputDecoration(
                      labelText: 'Zone Code* (e.g. ZONE_NORTH_1)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: headController,
                    decoration: const InputDecoration(
                      labelText: 'Officer / Head Name (Optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: desigController,
                          decoration: const InputDecoration(
                            labelText: 'Designation (Optional)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: phoneController,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Phone No. (Optional)',
                          ),
                        ),
                      ),
                    ],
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
                if (name.isNotEmpty &&
                    code.isNotEmpty &&
                    selectedRegionId != null) {
                  if (existing == null) {
                    await _repo.addZone(
                      regionId: selectedRegionId!,
                      name: name,
                      code: code,
                      headName: headController.text.trim().isEmpty
                          ? null
                          : headController.text.trim(),
                      headDesignation: desigController.text.trim().isEmpty
                          ? null
                          : desigController.text.trim(),
                      phone: phoneController.text.trim().isEmpty
                          ? null
                          : phoneController.text.trim(),
                      status: status,
                    );
                  } else {
                    await _repo.updateZone(
                      id: existing.id,
                      regionId: selectedRegionId!,
                      name: name,
                      code: code,
                      headName: headController.text.trim().isEmpty
                          ? null
                          : headController.text.trim(),
                      headDesignation: desigController.text.trim().isEmpty
                          ? null
                          : desigController.text.trim(),
                      phone: phoneController.text.trim().isEmpty
                          ? null
                          : phoneController.text.trim(),
                      status: status,
                    );
                  }
                  if (mounted) Navigator.pop(ctx);
                  _loadData();
                }
              },
              child: Text(existing == null ? 'Save Zone' : 'Update Zone'),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteDialog(ZoneItem item) {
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
        content: Text('Delete zone "${item.name}" (${item.code})?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _repo.deleteZone(item.id);
              if (mounted) Navigator.pop(ctx);
              _loadData();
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
              title: 'Sub-District Zones Master',
              subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • PUDUCHERRY ZONAL JURISDICTIONS',
              statusBadgeText: '${_zones.length} ZONES REGISTERED',
              statusBadgeColor: AppTheme.successGreen,
              leadingIcon: const Icon(Icons.location_city_outlined, color: Colors.white, size: 24),
              actions: [
                ElevatedButton.icon(
                  onPressed: () => _showZoneDialog(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add Zone'),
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
              title: 'Sub-District Zone Excel Operations',
              onGenerateTemplate: () => _excelService.generateZonesTemplate(),
              onImportExcel: (path) => _excelService.importZonesFromExcel(path),
              onExportData: () => _excelService.exportZonesToExcel(),
              onRefresh: _loadData,
            ),
            const SizedBox(height: 12),
            AppDataTable<ZoneItem>(
              isLoading: _isLoading,
              data: _zones,
              shrinkWrap: true,
              minTableHeight: 480,
              dataRowMinHeight: 58,
              dataRowMaxHeight: 76,
              headingRowHeight: 50,
              searchHint: 'Search zone name, code, officer name...',
              onSearchChanged: (query) {
                _searchQuery = query;
                _loadData();
              },
              itemType: 'Zone',
              onBulkDelete: (items) async {
                await _repo.bulkDeleteZones(items.map((i) => i.id).toList());
                await _loadData();
              },
              columns: [
                AppDataTableColumn<ZoneItem>(
                  label: 'S.No',
                  builder: (item) => Text(
                    '${_zones.indexOf(item) + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ),
                AppDataTableColumn<ZoneItem>(
                  label: 'Zone Code',
                  builder: (item) => Text(
                    item.code,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
                AppDataTableColumn<ZoneItem>(
                  label: 'Zone Name',
                  builder: (item) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (item.headName != null && item.headName!.isNotEmpty)
                        Text(
                          'Head: ${item.headName} ${item.headDesignation != null ? "(${item.headDesignation})" : ""}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                AppDataTableColumn<ZoneItem>(
                  label: 'Region',
                  builder: (item) => Text(
                    item.regionName.isEmpty ? '—' : item.regionName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                AppDataTableColumn<ZoneItem>(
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
                AppDataTableColumn<ZoneItem>(
                  label: 'Actions',
                  builder: (item) => Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.edit,
                          color: Colors.indigo,
                          size: 18,
                        ),
                        tooltip: 'Edit Zone',
                        onPressed: () => _showZoneDialog(item),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete,
                          color: Colors.red,
                          size: 18,
                        ),
                        tooltip: 'Delete Zone',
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
