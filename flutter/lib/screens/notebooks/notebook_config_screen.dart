import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/notebook_repository.dart';
import '../../repositories/student_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/notebook_section_stepper_header.dart';

class NotebookConfigScreen extends StatefulWidget {
  const NotebookConfigScreen({super.key});

  @override
  State<NotebookConfigScreen> createState() => _NotebookConfigScreenState();
}

class _NotebookConfigScreenState extends State<NotebookConfigScreen> {
  final NotebookRepository _repo = NotebookRepository();
  final StudentRepository _studentRepo = StudentRepository();
  final ExcelService _excelService = ExcelService();

  List<NotebookConfigModel> _configs = [];
  List<NotebookConfigModel> _allConfigs = [];
  List<ClassLevelItem> _classLevels = [];
  List<NotebookItemModel> _items = [];
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final cfgs = await _repo.getNotebookConfigurations();
    final cls = await _studentRepo.getClassLevels();
    final items = await _repo.getNotebookItems();
    setState(() {
      _allConfigs = cfgs;
      _configs = _applySearch(cfgs);
      _classLevels = cls;
      _items = items;
      _isLoading = false;
    });
  }

  String _configTypeFilter = 'All'; // 'All', 'Exercise', 'Cursive'

  List<NotebookConfigModel> _applySearch(List<NotebookConfigModel> source) {
    var result = source;
    if (_configTypeFilter != 'All') {
      final tf = _configTypeFilter.toLowerCase();
      result = result.where((c) => c.notebookType.toLowerCase().contains(tf)).toList();
    }
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      result = result.where((c) {
        if (c.className.toLowerCase().contains(q)) return true;
        if (c.notebookName.toLowerCase().contains(q)) return true;
        if (c.notebookType.toLowerCase().contains(q)) return true;
        return false;
      }).toList();
    }
    return result;
  }

  void _showAddConfigDialog([NotebookConfigModel? existing]) {
    int? selectedClassId =
        existing?.classLevelId ??
        (_classLevels.isNotEmpty ? _classLevels.first.id : null);
    int? selectedItemId =
        existing?.notebookItemId ??
        (_items.isNotEmpty ? _items.first.id : null);
    final qtyController = TextEditingController(
      text: existing != null ? existing.quantityPerStudent.toString() : '2',
    );

    if (_classLevels.isEmpty || _items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Class levels and notebook items must be configured first.',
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
                ? 'Add Notebook Multiplier Rule'
                : 'Edit Notebook Multiplier Rule',
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  value: (_classLevels.any((c) => c.id == selectedClassId))
                      ? selectedClassId
                      : (_classLevels.isNotEmpty ? _classLevels.first.id : null),
                  decoration: const InputDecoration(labelText: 'Class Level*'),
                  items: _classLevels
                      .map(
                        (c) =>
                            DropdownMenuItem(value: c.id, child: Text(c.name)),
                      )
                      .toList(),
                  onChanged: (val) =>
                      setDialogState(() => selectedClassId = val),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  value: (_items.any((i) => i.id == selectedItemId))
                      ? selectedItemId
                      : (_items.isNotEmpty ? _items.first.id : null),
                  decoration: const InputDecoration(
                    labelText: 'Notebook Item*',
                  ),
                  items: _items
                      .map(
                        (i) => DropdownMenuItem(
                          value: i.id,
                          child: Text('${i.name} (${i.type})'),
                        ),
                      )
                      .toList(),
                  onChanged: (val) =>
                      setDialogState(() => selectedItemId = val),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: qtyController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Quantity Per Student*',
                    helperText:
                        'Multiplier for number of copies per student in this class.',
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
                final qty = int.tryParse(qtyController.text.trim()) ?? 0;
                if (selectedClassId != null &&
                    selectedItemId != null &&
                    qty > 0) {
                  await _repo.saveNotebookConfiguration(
                    classLevelId: selectedClassId!,
                    notebookItemId: selectedItemId!,
                    quantityPerStudent: qty,
                  );
                  if (mounted) Navigator.pop(ctx);
                  _loadData();
                }
              },
              child: Text(existing == null ? 'Save Rule' : 'Update Rule'),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteDialog(NotebookConfigModel item) {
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
          'Delete notebook rule for ${item.className} (${item.notebookName})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _repo.deleteNotebookConfiguration(item.id);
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
            const NotebookSectionStepperHeader(
              activeTab: AppTab.notebookConfigs,
            ),
            const SizedBox(height: 12),
            ExcelActionToolbar(
              title: 'Notebook Multiplier Rules Excel Operations',
              onGenerateTemplate: () =>
                  _excelService.generateNotebookConfigsTemplate(),
              onImportExcel: (path) =>
                  _excelService.importNotebookConfigsFromExcel(path),
              onExportData: () =>
                  _excelService.exportNotebookConfigsToExcel(),
              onRefresh: _loadData,
            ),
            const SizedBox(height: 12),
            // Scheme Type filter chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  const Icon(Icons.collections_bookmark_outlined, size: 14, color: AppTheme.primaryNavy),
                  const SizedBox(width: 6),
                  const Text('Scheme:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy)),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: Text('All Rules', style: TextStyle(fontSize: 11, color: _configTypeFilter == 'All' ? Colors.white : null)),
                    selected: _configTypeFilter == 'All',
                    onSelected: (_) => setState(() {
                      _configTypeFilter = 'All';
                      _configs = _applySearch(_allConfigs);
                    }),
                    selectedColor: AppTheme.primaryNavy,
                    checkmarkColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: Text('📘 Exercise Rules', style: TextStyle(fontSize: 11, color: _configTypeFilter == 'Exercise' ? Colors.white : null)),
                    selected: _configTypeFilter == 'Exercise',
                    onSelected: (_) => setState(() {
                      _configTypeFilter = 'Exercise';
                      _configs = _applySearch(_allConfigs);
                    }),
                    selectedColor: const Color(0xFF0284C7),
                    checkmarkColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: Text('✍️ Cursive Rules', style: TextStyle(fontSize: 11, color: _configTypeFilter == 'Cursive' ? Colors.white : null)),
                    selected: _configTypeFilter == 'Cursive',
                    onSelected: (_) => setState(() {
                      _configTypeFilter = 'Cursive';
                      _configs = _applySearch(_allConfigs);
                    }),
                    selectedColor: const Color(0xFF0D9488),
                    checkmarkColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: AppDataTable<NotebookConfigModel>(
                isLoading: _isLoading,
                data: _configs,
                searchHint: 'Search notebook configuration rules...',
                onSearchChanged: (q) => setState(() {
                  _searchQuery = q;
                  _configs = _applySearch(_allConfigs);
                }),
                itemType: 'Notebook Multiplier Rule',
                onBulkDelete: (items) async {
                  await _repo.bulkDeleteNotebookConfigurations(items.map((i) => i.id).toList());
                  await _loadData();
                },
                headerAction: ElevatedButton.icon(
                  onPressed: () => _showAddConfigDialog(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Rule'),
                ),
                columns: [
                  AppDataTableColumn<NotebookConfigModel>(
                    label: 'S.No',
                    builder: (item) => Text(
                      '${_configs.indexOf(item) + 1}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ),
                  AppDataTableColumn<NotebookConfigModel>(
                    label: 'Scheme / Type',
                    builder: (item) {
                      final isCur = item.notebookType.toLowerCase().contains('cursive');
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: isCur ? const Color(0xFFDCFCE7) : const Color(0xFFE0F2FE),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: isCur ? const Color(0xFF86EFAC) : const Color(0xFFBAE6FD)),
                        ),
                        child: Text(
                          isCur ? '✍️ CURSIVE' : '📘 EXERCISE',
                          style: TextStyle(
                            color: isCur ? const Color(0xFF166534) : const Color(0xFF0369A1),
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      );
                    },
                  ),
                  AppDataTableColumn<NotebookConfigModel>(
                    label: 'Class Level',
                    builder: (item) => Text(
                      item.className,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  AppDataTableColumn<NotebookConfigModel>(
                    label: 'Notebook Item',
                    builder: (item) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          item.notebookName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryNavy,
                          ),
                        ),
                        Text(
                          item.notebookType,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppDataTableColumn<NotebookConfigModel>(
                    label: 'Multiplier Per Student',
                    isNumeric: true,
                    builder: (item) => Text(
                      '${item.quantityPerStudent} notebooks / student',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.successGreen,
                      ),
                    ),
                  ),
                  AppDataTableColumn<NotebookConfigModel>(
                    label: 'Actions',
                    builder: (item) => Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.edit,
                            color: Colors.indigo,
                            size: 18,
                          ),
                          tooltip: 'Edit Rule',
                          onPressed: () => _showAddConfigDialog(item),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete,
                            color: Colors.red,
                            size: 18,
                          ),
                          tooltip: 'Delete Rule',
                          onPressed: () => _showDeleteDialog(item),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const NotebookSectionFooterNav(
              currentTab: AppTab.notebookConfigs,
            ),
          ],
        ),
      ),
    );
  }
}
