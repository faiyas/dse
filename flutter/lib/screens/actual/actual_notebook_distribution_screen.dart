import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_theme.dart';
import '../../../providers/academic_year_provider.dart';
import '../../../providers/navigation_provider.dart';
import '../../../repositories/school_repository.dart';
import '../../../repositories/notebook_repository.dart';
import '../../../repositories/actual_notebook_repository.dart';
import '../../../services/actual_import_service.dart';
import '../../../services/actual_report_service.dart';
import '../../../services/excel_service.dart';
import '../../../widgets/app_data_table.dart';
import '../../../widgets/excel_action_toolbar.dart';
import '../../../widgets/notebook_section_stepper_header.dart';

class ActualNotebookDistributionScreen extends StatefulWidget {
  const ActualNotebookDistributionScreen({super.key});

  @override
  State<ActualNotebookDistributionScreen> createState() =>
      _ActualNotebookDistributionScreenState();
}

class _ActualNotebookDistributionScreenState
    extends State<ActualNotebookDistributionScreen> {
  final ActualNotebookRepository _actRepo = ActualNotebookRepository();
  final NotebookRepository _estRepo = NotebookRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();
  final ActualImportService _importService = ActualImportService();
  final ActualReportService _reportService = ActualReportService();

  List<ActualNotebookDistributionModel> _distributions = [];
  List<ActualNotebookDistributionModel> _allDistributions = [];
  List<SchoolItem> _schools = [];
  List<NotebookItemModel> _items = [];
  int? _activeAyId;
  String _activeAyName = '';
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;
    final schools = await _schoolRepo.getSchools();
    final items = await _estRepo.getNotebookItems();

    if (ayId != null) {
      _activeAyId = ayId;
      _activeAyName = ayProvider.activeYearName;
      final dists = await _actRepo.getActualDistributions(academicYearId: ayId);
      if (mounted) {
        setState(() {
          _allDistributions = dists;
          _distributions = _applySearch(dists);
          _schools = schools.where((s) => s.cursiveNotebookEnabled || s.exerciseNotebookEnabled).toList();
          _items = items;
          _isLoading = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _typeFilter = 'All'; // 'All', 'Exercise', 'Cursive'

  List<ActualNotebookDistributionModel> _applySearch(List<ActualNotebookDistributionModel> source) {
    var result = source;
    if (_typeFilter != 'All') {
      final tf = _typeFilter.toLowerCase();
      result = result.where((d) => d.notebookType.toLowerCase().contains(tf) || d.notebookName.toLowerCase().contains(tf)).toList();
    }
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      result = result.where((d) {
        if (d.schoolName.toLowerCase().contains(q)) return true;
        if (d.notebookName.toLowerCase().contains(q)) return true;
        return false;
      }).toList();
    }
    return result;
  }

  void _showAddDistributionDialog([ActualNotebookDistributionModel? existing]) {
    int? selectedSchoolId =
        existing?.schoolId ?? (_schools.isNotEmpty ? _schools.first.id : null);
    int? selectedItemId =
        existing?.notebookItemId ?? (_items.isNotEmpty ? _items.first.id : null);

    final scController = TextEditingController(
      text: existing != null ? existing.scBeneficiaries.toString() : '50',
    );
    final oebcController = TextEditingController(
      text: existing != null ? existing.oebcBeneficiaries.toString() : '50',
    );
    final oldStockController = TextEditingController(
      text: existing != null ? existing.oldStock.toString() : '0',
    );
    final recvController = TextEditingController(
      text: existing != null ? existing.receivedQuantity.toString() : '100',
    );
    final distController = TextEditingController(
      text: existing != null ? existing.distributedQuantity.toString() : '100',
    );
    final rateController = TextEditingController(
      text: existing != null ? existing.actualRate.toStringAsFixed(2) : '20.00',
    );

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text(existing != null ? 'Edit Actual Notebook Distribution' : 'Record School Actual Notebook Distribution'),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<int>(
                      value: selectedSchoolId,
                      decoration: const InputDecoration(labelText: 'Select School'),
                      items: _schools.map((s) {
                        return DropdownMenuItem<int>(
                          value: s.id,
                          child: Text('${s.name} (${s.udiseCode})'),
                        );
                      }).toList(),
                      onChanged: existing != null ? null : (val) => setDialogState(() => selectedSchoolId = val),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: selectedItemId,
                      decoration: const InputDecoration(labelText: 'Select Notebook Spec'),
                      items: _items.map((i) {
                        return DropdownMenuItem<int>(
                          value: i.id,
                          child: Text('${i.name} (${i.code}) - ${i.rulingType}'),
                        );
                      }).toList(),
                      onChanged: existing != null ? null : (val) {
                        if (val != null) {
                          final match = _items.where((i) => i.id == val).firstOrNull;
                          setDialogState(() {
                            selectedItemId = val;
                            if (match != null) rateController.text = match.rate.toStringAsFixed(2);
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: scController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'SC Beneficiaries'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: oebcController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'OEBC Beneficiaries'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: oldStockController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'School Old Stock'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: recvController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Received Qty'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: distController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Distributed Qty'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: rateController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Actual Price per Copy (₹)'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () async {
                  if (selectedSchoolId != null && selectedItemId != null && _activeAyId != null) {
                    final sc = int.tryParse(scController.text.trim()) ?? 0;
                    final oebc = int.tryParse(oebcController.text.trim()) ?? 0;
                    final oldS = int.tryParse(oldStockController.text.trim()) ?? 0;
                    final recv = int.tryParse(recvController.text.trim()) ?? 0;
                    final dist = int.tryParse(distController.text.trim()) ?? 0;
                    final rate = double.tryParse(rateController.text.trim()) ?? 0.0;

                    await _actRepo.saveActualDistribution(
                      academicYearId: _activeAyId!,
                      schoolId: selectedSchoolId!,
                      notebookItemId: selectedItemId!,
                      scBeneficiaries: sc,
                      oebcBeneficiaries: oebc,
                      oldStock: oldS,
                      receivedQuantity: recv,
                      distributedQuantity: dist,
                      actualRate: rate,
                    );

                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadData();
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal.shade800, foregroundColor: Colors.white),
                child: const Text('Save Actual Notebook'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.teal))
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const NotebookSectionStepperHeader(activeTab: AppTab.notebookDistribution),
                  const SizedBox(height: 12),
                  ExcelActionToolbar(
                    title: 'Actual Notebooks',
                    onGenerateTemplate: () async {
                      return await _reportService.generateTemplate(
                        title: 'Actual_Notebook_Distribution',
                        headers: ['School UDISE', 'Notebook Code', 'SC Beneficiaries', 'OEBC Beneficiaries', 'Old Stock', 'Received Qty', 'Distributed Qty', 'Actual Rate'],
                      );
                    },
                    onImportExcel: (path) async {
                      if (_activeAyId == null) {
                        return ExcelImportResult(
                          totalRowsProcessed: 0,
                          rowsFailed: 1,
                          errorMessages: ['No active session selected.'],
                        );
                      }
                      final res = await _importService.importActualNotebookDistributions(
                        filePath: path,
                        academicYearId: _activeAyId!,
                      );
                      _loadData();
                      return ExcelImportResult(
                        totalRowsProcessed: res.totalRowsProcessed,
                        rowsInsertedOrUpdated: res.rowsInsertedOrUpdated,
                        rowsFailed: res.rowsFailed,
                        errorMessages: res.errorMessages,
                      );
                    },
                    onExportData: () async {
                      return await _reportService.exportActualNotebookDistributions(
                        academicYearId: _activeAyId ?? 1,
                        academicYearName: _activeAyName,
                      );
                    },
                    onRefresh: _loadData,
                  ),
                  const SizedBox(height: 12),
                  // Scheme Type filter chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      children: [
                        const Icon(Icons.collections_bookmark_outlined, size: 14, color: Colors.teal),
                        const SizedBox(width: 6),
                        const Text('Scheme:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.teal)),
                        const SizedBox(width: 6),
                        FilterChip(
                          label: Text('All Notebooks', style: TextStyle(fontSize: 11, color: _typeFilter == 'All' ? Colors.white : null)),
                          selected: _typeFilter == 'All',
                          onSelected: (_) => setState(() {
                            _typeFilter = 'All';
                            _distributions = _applySearch(_allDistributions);
                          }),
                          selectedColor: Colors.teal,
                          checkmarkColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        const SizedBox(width: 6),
                        FilterChip(
                          label: Text('📘 Exercise Notebooks', style: TextStyle(fontSize: 11, color: _typeFilter == 'Exercise' ? Colors.white : null)),
                          selected: _typeFilter == 'Exercise',
                          onSelected: (_) => setState(() {
                            _typeFilter = 'Exercise';
                            _distributions = _applySearch(_allDistributions);
                          }),
                          selectedColor: const Color(0xFF0284C7),
                          checkmarkColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        const SizedBox(width: 6),
                        FilterChip(
                          label: Text('✍️ Cursive Writing', style: TextStyle(fontSize: 11, color: _typeFilter == 'Cursive' ? Colors.white : null)),
                          selected: _typeFilter == 'Cursive',
                          onSelected: (_) => setState(() {
                            _typeFilter = 'Cursive';
                            _distributions = _applySearch(_allDistributions);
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
                  AppDataTable<ActualNotebookDistributionModel>(
                    searchHint: 'Search actual notebook distribution...',
                    onSearchChanged: (q) => setState(() {
                      _searchQuery = q;
                      _distributions = _applySearch(_allDistributions);
                    }),
                    shrinkWrap: true,
                    minTableHeight: 480,
                    dataRowMinHeight: 58,
                    dataRowMaxHeight: 76,
                    headingRowHeight: 50,
                    emptyMessage: 'No actual notebook distribution records found.',
                    headerAction: ElevatedButton.icon(
                      onPressed: () => _showAddDistributionDialog(),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Record School Actuals'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.teal.shade800,
                        foregroundColor: Colors.white,
                      ),
                    ),
                    data: _distributions,
                    columns: [
                      AppDataTableColumn(
                        label: 'School Name',
                        builder: (dist) => Text(dist.schoolName, style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      AppDataTableColumn(
                        label: 'Scheme',
                        builder: (dist) {
                          final isCur = dist.notebookName.toLowerCase().contains('cursive') || dist.notebookType.toLowerCase().contains('cursive');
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
                      AppDataTableColumn(
                        label: 'Notebook Title',
                        builder: (dist) => Text(dist.notebookName),
                      ),
                      AppDataTableColumn(
                        label: 'Actual Price',
                        isNumeric: true,
                        builder: (dist) => Text('₹${dist.effectiveRate.toStringAsFixed(2)}'),
                      ),
                      AppDataTableColumn(
                        label: 'SC',
                        isNumeric: true,
                        builder: (dist) => Text('${dist.scBeneficiaries}'),
                      ),
                      AppDataTableColumn(
                        label: 'OEBC',
                        isNumeric: true,
                        builder: (dist) => Text('${dist.oebcBeneficiaries}'),
                      ),
                      AppDataTableColumn(
                        label: 'Target Qty',
                        isNumeric: true,
                        builder: (dist) => Text('${dist.targetQuantity}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      AppDataTableColumn(
                        label: 'Received',
                        isNumeric: true,
                        builder: (dist) => Text('${dist.receivedQuantity}', style: const TextStyle(color: Colors.teal)),
                      ),
                      AppDataTableColumn(
                        label: 'Distributed',
                        isNumeric: true,
                        builder: (dist) => Text('${dist.distributedQuantity}', style: const TextStyle(color: Colors.orange)),
                      ),
                      AppDataTableColumn(
                        label: 'Closing Stock',
                        isNumeric: true,
                        builder: (dist) => Text('${dist.closingStock}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepPurple)),
                      ),
                      AppDataTableColumn(
                        label: 'Total Spend',
                        isNumeric: true,
                        builder: (dist) => Text('₹${dist.totalActualExpenditure.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      AppDataTableColumn(
                        label: 'Actions',
                        builder: (dist) => IconButton(
                          icon: const Icon(Icons.edit, size: 18, color: Colors.teal),
                          onPressed: () => _showAddDistributionDialog(dist),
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
