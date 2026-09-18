import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/student_repository.dart';
import '../../repositories/uniform_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/uniform_section_stepper_header.dart';

class TailoringCostsScreen extends StatefulWidget {
  const TailoringCostsScreen({super.key});

  @override
  State<TailoringCostsScreen> createState() => _TailoringCostsScreenState();
}

class _TailoringCostsScreenState extends State<TailoringCostsScreen> {
  final UniformRepository _repo = UniformRepository();
  final StudentRepository _studentRepo = StudentRepository();
  final ExcelService _excelService = ExcelService();

  List<TailoringCostModel> _costs = [];
  List<TailoringCostModel> _allCosts = [];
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
    final data = await _repo.getTailoringCosts();
    final cls = await _studentRepo.getClassLevels();
    final items = await _repo.getUniformItems();
    setState(() {
      _allCosts = data;
      _costs = _applySearch(data);
      _classLevels = cls;
      _items = items;
      _isLoading = false;
    });
  }

  List<TailoringCostModel> _applySearch(List<TailoringCostModel> source) {
    if (_searchQuery.isEmpty) return source;
    final q = _searchQuery.toLowerCase();
    return source.where((c) {
      if (c.className.toLowerCase().contains(q)) return true;
      if (c.gender.toLowerCase().contains(q)) return true;
      if (c.uniformItemName.toLowerCase().contains(q)) return true;
      return false;
    }).toList();
  }

  void _showCostDialog([TailoringCostModel? existing]) {
    final allAvailableClasses = _classLevels;
    List<int> selectedClassIds = existing != null
        ? [existing.classLevelId]
        : _classLevels.map((c) => c.id).toList();
    String gender = existing?.gender ?? 'Boys';
    int? selectedItemId =
        existing?.uniformItemId ?? (_items.isNotEmpty ? _items.first.id : null);
    final costController = TextEditingController(
      text: existing != null ? existing.cost.toStringAsFixed(2) : '75.00',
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
                ? 'Add / Batch Configure Stitching Rate'
                : 'Edit Stitching Rate Entry',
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
                    initialValue: gender,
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
                    initialValue: selectedItemId,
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
                    controller: costController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Stitching Charge Rate Per Set (₹)*',
                      helperText: 'Stitching labor charge per garment set.',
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
                final cost = double.tryParse(costController.text.trim());
                if (cost != null &&
                    selectedItemId != null &&
                    selectedClassIds.isNotEmpty) {
                  final gendersToApply = gender == 'Both'
                      ? ['Boys', 'Girls']
                      : [gender];

                  for (var classId in selectedClassIds) {
                    for (var g in gendersToApply) {
                      await _repo.saveTailoringCost(
                        classLevelId: classId,
                        gender: g,
                        uniformItemId: selectedItemId!,
                        cost: cost,
                      );
                    }
                  }
                  if (mounted) Navigator.pop(ctx);
                  _loadData();
                }
              },
              child: Text(existing == null ? 'Save Rates' : 'Update Rate'),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteDialog(TailoringCostModel tc) {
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
          'Delete tailoring rate for "${tc.className}" (${tc.gender}) - ${tc.uniformItemName}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _repo.deleteTailoringCost(tc.id);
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
            const UniformSectionStepperHeader(activeTab: AppTab.tailoringCosts),
            const SizedBox(height: 12),
            ExcelActionToolbar(
              title: 'Stitching Charges Excel Operations',
              onGenerateTemplate: () =>
                  _excelService.generateTailoringCostsTemplate(),
              onImportExcel: (path) =>
                  _excelService.importTailoringCostsFromExcel(path),
              onExportData: () => _excelService.exportTailoringCostsToExcel(),
              onRefresh: _loadData,
            ),
            const SizedBox(height: 12),
            AppDataTable<TailoringCostModel>(
              isLoading: _isLoading,
              data: _costs,
              shrinkWrap: true,
              minTableHeight: 480,
              dataRowMinHeight: 58,
              dataRowMaxHeight: 76,
              headingRowHeight: 50,
              searchHint: 'Search class, gender, garment...',
              onSearchChanged: (q) => setState(() {
                _searchQuery = q;
                _costs = _applySearch(_allCosts);
              }),
              itemType: 'Tailoring Cost Rule',
              onBulkDelete: (items) async {
                await _repo.bulkDeleteTailoringCosts(items.map((i) => i.id).toList());
                await _loadData();
              },
              headerAction: ElevatedButton.icon(
                onPressed: () => _showCostDialog(),
                icon: const Icon(Icons.add),
                label: const Text('Add / Batch Configure Rate'),
              ),
              columns: [
                AppDataTableColumn<TailoringCostModel>(
                  label: 'S.No',
                  builder: (tc) => Text(
                    '${_costs.indexOf(tc) + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ),
                AppDataTableColumn<TailoringCostModel>(
                  label: 'Class Level',
                  builder: (tc) => Text(
                    tc.className,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
                AppDataTableColumn<TailoringCostModel>(
                  label: 'Gender',
                  builder: (tc) => Chip(
                    label: Text(
                      tc.gender,
                      style: const TextStyle(fontSize: 11),
                    ),
                    backgroundColor: tc.gender == 'Boys'
                        ? Colors.blue.withValues(alpha: 0.1)
                        : Colors.pink.withValues(alpha: 0.1),
                  ),
                ),
                AppDataTableColumn<TailoringCostModel>(
                  label: 'Garment Item',
                  builder: (tc) => Text(
                    tc.uniformItemName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn<TailoringCostModel>(
                  label: 'Stitching Rate Per Set',
                  builder: (tc) => Text(
                    '₹ ${tc.cost.toStringAsFixed(2)} / set',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.successGreen,
                    ),
                  ),
                ),
                AppDataTableColumn<TailoringCostModel>(
                  label: 'Actions',
                  builder: (tc) => Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.edit,
                          color: Colors.indigo,
                          size: 18,
                        ),
                        tooltip: 'Edit Rate',
                        onPressed: () => _showCostDialog(tc),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete,
                          color: Colors.red,
                          size: 18,
                        ),
                        tooltip: 'Delete Rate',
                        onPressed: () => _showDeleteDialog(tc),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const UniformSectionFooterNav(currentTab: AppTab.tailoringCosts),
          ],
        ),
      ),
    );
  }
}
