import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/student_repository.dart';
import '../../repositories/uniform_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/uniform_section_stepper_header.dart';

class UniformConfigScreen extends StatefulWidget {
  const UniformConfigScreen({super.key});

  @override
  State<UniformConfigScreen> createState() => _UniformConfigScreenState();
}

class _UniformConfigScreenState extends State<UniformConfigScreen> {
  final UniformRepository _repo = UniformRepository();
  final StudentRepository _studentRepo = StudentRepository();
  final ExcelService _excelService = ExcelService();

  List<UniformConfigModel> _configs = [];
  List<UniformConfigModel> _allConfigs = [];
  List<ClassLevelItem> _classLevels = [];
  List<UniformItemModel> _items = [];
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final cfgs = await _repo.getUniformConfigurations();
    final cls = await _studentRepo.getClassLevels();
    final items = await _repo.getUniformItems();
    setState(() {
      _allConfigs = cfgs;
      _configs = _applySearch(cfgs);
      _classLevels = cls;
      _items = items;
      _isLoading = false;
    });
  }

  List<UniformConfigModel> _applySearch(List<UniformConfigModel> source) {
    if (_searchQuery.isEmpty) return source;
    final q = _searchQuery.toLowerCase();
    return source.where((c) {
      if (c.className.toLowerCase().contains(q)) return true;
      if (c.gender.toLowerCase().contains(q)) return true;
      if (c.uniformItemName.toLowerCase().contains(q)) return true;
      return false;
    }).toList();
  }

  void _showConfigDialog([UniformConfigModel? existing]) {
    final allAvailableClasses = _classLevels;
    List<int> selectedClassIds = existing != null
        ? [existing.classLevelId]
        : _classLevels.map((c) => c.id).toList();
    String gender = existing?.gender ?? 'Boys';
    int? selectedItemId =
        existing?.uniformItemId ?? (_items.isNotEmpty ? _items.first.id : null);
    final meterController = TextEditingController(
      text: existing != null ? existing.meter.toStringAsFixed(2) : '1.00',
    );

    if (_classLevels.isEmpty || _items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Class levels and uniform items must be configured first.',
          ),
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
                ? 'Add / Batch Configure Fabric Requirement'
                : 'Edit Fabric Rule',
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Class Levels Selection:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: AppTheme.primaryNavy,
                        ),
                      ),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () => setDialogState(
                              () => selectedClassIds = _classLevels
                                  .map((c) => c.id)
                                  .toList(),
                            ),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            child: const Text(
                              'Choose All Classes',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                setDialogState(() => selectedClassIds = []),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            child: const Text(
                              'Clear',
                              style: TextStyle(fontSize: 11, color: Colors.red),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: allAvailableClasses.map((c) {
                      final isSelected = selectedClassIds.contains(c.id);
                      return FilterChip(
                        label: Text(
                          c.name,
                          style: TextStyle(
                            fontSize: 11,
                            color: isSelected ? Colors.white : Colors.black87,
                          ),
                        ),
                        selected: isSelected,
                        selectedColor: AppTheme.primaryNavy,
                        checkmarkColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                        onSelected: (val) {
                          setDialogState(() {
                            if (val) {
                              selectedClassIds.add(c.id);
                            } else {
                              selectedClassIds.remove(c.id);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: (['Boys', 'Girls', 'Both'].contains(gender)) ? gender : 'Both',
                    decoration: const InputDecoration(
                      labelText: 'Target Gender*',
                    ),
                    items: ['Boys', 'Girls', 'Both']
                        .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                        .toList(),
                    onChanged: (val) => setDialogState(() => gender = val!),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: (_items.any((i) => i.id == selectedItemId))
                        ? selectedItemId
                        : (_items.isNotEmpty ? _items.first.id : null),
                    decoration: const InputDecoration(
                      labelText: 'Uniform Garment Item*',
                    ),
                    items: _items
                        .map(
                          (i) => DropdownMenuItem(
                            value: i.id,
                            child: Text('${i.name} (${i.code})'),
                          ),
                        )
                        .toList(),
                    onChanged: (val) =>
                        setDialogState(() => selectedItemId = val),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: meterController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Fabric Required Per Set (Meters)*',
                      helperText:
                          'Statutory 2-Set Multiplier will automatically double total fabric requirements.',
                    ),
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
                final meter = double.tryParse(meterController.text.trim());
                if (meter != null &&
                    selectedItemId != null &&
                    selectedClassIds.isNotEmpty) {
                  final gendersToApply = gender == 'Both'
                      ? ['Boys', 'Girls']
                      : [gender];

                  for (var classId in selectedClassIds) {
                    for (var g in gendersToApply) {
                      await _repo.saveUniformConfiguration(
                        classLevelId: classId,
                        gender: g,
                        uniformItemId: selectedItemId!,
                        meter: meter,
                      );
                    }
                  }
                  if (mounted) Navigator.pop(ctx);
                  _loadData();
                }
              },
              child: Text(
                existing == null ? 'Save Fabric Rules' : 'Update Rule',
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteDialog(UniformConfigModel cfg) {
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
        content: Text(
          'Delete cloth configuration rule for "${cfg.className}" - ${cfg.gender} (${cfg.uniformItemName})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _repo.deleteUniformConfiguration(cfg.id);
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
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const UniformSectionStepperHeader(activeTab: AppTab.uniformConfigs),
            const SizedBox(height: 12),
            ExcelActionToolbar(
              title: 'Cloth Configuration Excel Operations',
              onGenerateTemplate: () =>
                  _excelService.generateUniformConfigsTemplate(),
              onImportExcel: (path) =>
                  _excelService.importUniformConfigsFromExcel(path),
              onExportData: () => _excelService.exportUniformConfigsToExcel(),
              onRefresh: _loadData,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: AppDataTable<UniformConfigModel>(
                isLoading: _isLoading,
                data: _configs,
                searchHint: 'Search class, gender, garment...',
                onSearchChanged: (q) => setState(() {
                  _searchQuery = q;
                  _configs = _applySearch(_allConfigs);
                }),
                itemType: 'Cloth Requirement Rule',
                onBulkDelete: (items) async {
                  await _repo.bulkDeleteUniformConfigurations(items.map((i) => i.id).toList());
                  await _loadData();
                },
                headerAction: ElevatedButton.icon(
                  onPressed: () => _showConfigDialog(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add / Batch Configure Rule'),
                ),
                columns: [
                  AppDataTableColumn<UniformConfigModel>(
                    label: 'S.No',
                    builder: (cfg) => Text(
                      '${_configs.indexOf(cfg) + 1}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ),
                  AppDataTableColumn<UniformConfigModel>(
                    label: 'Class Level',
                    builder: (cfg) => Text(
                      cfg.className,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                  ),
                  AppDataTableColumn<UniformConfigModel>(
                    label: 'Gender',
                    builder: (cfg) => Chip(
                      label: Text(
                        cfg.gender,
                        style: const TextStyle(fontSize: 11),
                      ),
                      backgroundColor: cfg.gender == 'Boys'
                          ? Colors.blue.withValues(alpha: 0.1)
                          : Colors.pink.withValues(alpha: 0.1),
                    ),
                  ),
                  AppDataTableColumn<UniformConfigModel>(
                    label: 'Garment Item',
                    builder: (cfg) => Text(
                      cfg.uniformItemName,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  AppDataTableColumn<UniformConfigModel>(
                    label: 'Fabric Required Per Set',
                    builder: (cfg) => Text(
                      '${cfg.meter.toStringAsFixed(2)} meters / set',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.indigo,
                      ),
                    ),
                  ),
                  AppDataTableColumn<UniformConfigModel>(
                    label: 'Actions',
                    builder: (cfg) => Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.edit,
                            color: Colors.indigo,
                            size: 18,
                          ),
                          tooltip: 'Edit Rule',
                          onPressed: () => _showConfigDialog(cfg),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete,
                            color: Colors.red,
                            size: 18,
                          ),
                          tooltip: 'Delete Rule',
                          onPressed: () => _showDeleteDialog(cfg),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const UniformSectionFooterNav(currentTab: AppTab.uniformConfigs),
          ],
        ),
      ),
    );
  }
}
