import 'package:flutter/material.dart';
import '../../../core/app_theme.dart';
import '../../../providers/navigation_provider.dart';
import '../../../repositories/student_repository.dart';
import '../../../repositories/textbook_repository.dart';
import '../../../services/excel_service.dart';
import '../../../widgets/app_data_table.dart';
import '../../../widgets/excel_action_toolbar.dart';
import '../../../widgets/samacheer_section_stepper_header.dart';

class SamacheerConfigScreen extends StatefulWidget {
  const SamacheerConfigScreen({super.key});

  @override
  State<SamacheerConfigScreen> createState() => _SamacheerConfigScreenState();
}

class _SamacheerConfigScreenState extends State<SamacheerConfigScreen> {
  final TextbookRepository _repo = TextbookRepository();
  final StudentRepository _studentRepo = StudentRepository();
  final ExcelService _excelService = ExcelService();

  List<TextbookConfigModel> _configs = [];
  List<TextbookConfigModel> _allConfigs = [];
  List<ClassLevelItem> _classLevels = [];
  List<TextbookItemModel> _books = [];
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final cfgs = await _repo.getTextbookConfigurations(
      syllabusFilter: 'Samacheer',
    );
    final cls = await _studentRepo.getClassLevels();
    final books = await _repo.getTextbooks(syllabusFilter: 'Samacheer');
    setState(() {
      _allConfigs = cfgs;
      _configs = _applySearch(cfgs);
      _classLevels = cls;
      _books = books;
      _isLoading = false;
    });
  }

  List<TextbookConfigModel> _applySearch(List<TextbookConfigModel> source) {
    if (_searchQuery.isEmpty) return source;
    final q = _searchQuery.toLowerCase();
    return source.where((c) {
      if (c.className.toLowerCase().contains(q)) return true;
      if (c.textbookName.toLowerCase().contains(q)) return true;
      return false;
    }).toList();
  }

  void _showConfigDialog([TextbookConfigModel? existing]) {
    final allAvailableClasses = _classLevels;
    List<int> selectedClassIds = existing != null
        ? [existing.classLevelId]
        : _classLevels.map((c) => c.id).toList();
    int? selectedBookId =
        existing?.textbookId ?? (_books.isNotEmpty ? _books.first.id : null);
    final qtyController = TextEditingController(
      text: existing != null ? existing.quantityPerStudent.toString() : '1',
    );

    if (_classLevels.isEmpty || _books.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Samacheer Books and Class levels must be configured first.',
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
                ? 'Add / Batch Configure Samacheer Rule'
                : 'Edit Samacheer Rule',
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
                          color: Colors.teal,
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
                                color: Colors.teal,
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
                        selectedColor: Colors.teal,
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
                  DropdownButtonFormField<int>(
                    value: (_books.any((b) => b.id == selectedBookId))
                        ? selectedBookId
                        : (_books.isNotEmpty ? _books.first.id : null),
                    decoration: const InputDecoration(
                      labelText: 'Samacheer Textbook Title*',
                    ),
                    items: _books
                        .map(
                          (b) => DropdownMenuItem(
                            value: b.id,
                            child: Text('${b.name} (${b.subject} - ${b.code})'),
                          ),
                        )
                        .toList(),
                    onChanged: (val) =>
                        setDialogState(() => selectedBookId = val),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: qtyController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Copies Required Per Student*',
                      helperText:
                          'Number of copies allocated to each enrolled student.',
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
                final qty = int.tryParse(qtyController.text.trim());
                if (qty != null &&
                    selectedBookId != null &&
                    selectedClassIds.isNotEmpty) {
                  for (var classId in selectedClassIds) {
                    await _repo.saveTextbookConfiguration(
                      classLevelId: classId,
                      textbookId: selectedBookId!,
                      quantityPerStudent: qty,
                    );
                  }
                  if (mounted) Navigator.pop(ctx);
                  _loadData();
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
              child: Text(existing == null ? 'Save Rules' : 'Update Rule'),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteDialog(TextbookConfigModel cfg) {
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
          'Delete Samacheer allocation rule for "${cfg.className}" - ${cfg.textbookName}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _repo.deleteTextbookConfiguration(cfg.id);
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
            const SamacheerSectionStepperHeader(
              activeTab: AppTab.samacheerConfigs,
            ),
            const SizedBox(height: 12),
            ExcelActionToolbar(
              title: 'Samacheer Allocation Rules Excel Operations',
              onGenerateTemplate: () =>
                  _excelService.generateTextbookConfigsTemplate(
                    syllabusFilter: 'Samacheer',
                  ),
              onImportExcel: (path) =>
                  _excelService.importTextbookConfigsFromExcel(path),
              onExportData: () => _excelService.exportTextbookConfigsToExcel(
                syllabusFilter: 'Samacheer',
              ),
              onRefresh: _loadData,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: AppDataTable<TextbookConfigModel>(
                isLoading: _isLoading,
                data: _configs,
                searchHint: 'Search class, Samacheer book title...',
                onSearchChanged: (q) => setState(() {
                  _searchQuery = q;
                  _configs = _applySearch(_allConfigs);
                }),
                itemType: 'Samacheer Allocation Rule',
                onBulkDelete: (items) async {
                  await _repo.bulkDeleteTextbookConfigurations(items.map((i) => i.id).toList());
                  await _loadData();
                },
                headerAction: ElevatedButton.icon(
                  onPressed: () => _showConfigDialog(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add / Batch Configure Rule'),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                ),
                columns: [
                  AppDataTableColumn<TextbookConfigModel>(
                    label: 'S.No',
                    builder: (cfg) => Text(
                      '${_configs.indexOf(cfg) + 1}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ),
                  AppDataTableColumn<TextbookConfigModel>(
                    label: 'Class Level',
                    builder: (cfg) => Text(
                      cfg.className,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                  ),
                  AppDataTableColumn<TextbookConfigModel>(
                    label: 'Samacheer Book Title',
                    builder: (cfg) => Text(
                      cfg.textbookName,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  AppDataTableColumn<TextbookConfigModel>(
                    label: 'Book Code',
                    builder: (cfg) => Chip(
                      label: Text(
                        cfg.textbookCode,
                        style: const TextStyle(fontSize: 11),
                      ),
                      backgroundColor: Colors.teal.withValues(alpha: 0.08),
                    ),
                  ),
                  AppDataTableColumn<TextbookConfigModel>(
                    label: 'Copies Per Enrolled Student',
                    builder: (cfg) => Text(
                      '${cfg.quantityPerStudent} copy / student',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),
                  ),
                  AppDataTableColumn<TextbookConfigModel>(
                    label: 'Actions',
                    builder: (cfg) => Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.edit,
                            color: Colors.teal,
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
            const SamacheerSectionFooterNav(
              currentTab: AppTab.samacheerConfigs,
            ),
          ],
        ),
      ),
    );
  }
}
