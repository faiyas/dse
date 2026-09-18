import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_theme.dart';
import '../../../providers/academic_year_provider.dart';
import '../../../providers/navigation_provider.dart';
import '../../../repositories/school_repository.dart';
import '../../../repositories/textbook_repository.dart';
import '../../../repositories/actual_textbook_repository.dart';
import '../../../services/actual_import_service.dart';
import '../../../services/actual_report_service.dart';
import '../../../services/excel_service.dart';
import '../../../widgets/app_data_table.dart';
import '../../../widgets/excel_action_toolbar.dart';
import '../../../widgets/samacheer_section_stepper_header.dart';

class ActualSamacheerDistributionScreen extends StatefulWidget {
  const ActualSamacheerDistributionScreen({super.key});

  @override
  State<ActualSamacheerDistributionScreen> createState() =>
      _ActualSamacheerDistributionScreenState();
}

class _ActualSamacheerDistributionScreenState
    extends State<ActualSamacheerDistributionScreen> {
  final ActualTextbookRepository _actRepo = ActualTextbookRepository();
  final TextbookRepository _estRepo = TextbookRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();
  final ActualImportService _importService = ActualImportService();
  final ActualReportService _reportService = ActualReportService();

  List<ActualTextbookDistributionModel> _distributions = [];
  List<ActualTextbookDistributionModel> _allDistributions = [];
  List<SchoolItem> _schools = [];
  List<TextbookItemModel> _books = [];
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
    final books = await _estRepo.getTextbooks(
      syllabusFilter: 'Samacheer',
      excludeCrossSyllabusForSamacheer: true,
    );

    if (ayId != null) {
      _activeAyId = ayId;
      _activeAyName = ayProvider.activeYearName;
      final dists = await _actRepo.getActualDistributions(
        academicYearId: ayId,
        syllabus: 'Samacheer',
      );
      if (mounted) {
        setState(() {
          _allDistributions = dists;
          _distributions = _applySearch(dists);
          _schools = schools.where((s) => s.samacheerEnabled).toList();
          _books = books;
          _isLoading = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<ActualTextbookDistributionModel> _applySearch(List<ActualTextbookDistributionModel> source) {
    if (_searchQuery.isEmpty) return source;
    final q = _searchQuery.toLowerCase();
    return source.where((d) {
      if (d.schoolName.toLowerCase().contains(q)) return true;
      if (d.textbookName.toLowerCase().contains(q)) return true;
      return false;
    }).toList();
  }

  void _showAddDistributionDialog([ActualTextbookDistributionModel? existing]) {
    int? selectedSchoolId =
        existing?.schoolId ?? (_schools.isNotEmpty ? _schools.first.id : null);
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
      text: existing != null ? existing.actualRate.toStringAsFixed(2) : '50.00',
    );

    int? selectedBookId = existing?.textbookId ?? (_books.isNotEmpty ? _books.first.id : null);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text(existing != null ? 'Edit Actual Samacheer Distribution' : 'Record Actual Samacheer School Distribution'),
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
                      value: selectedBookId,
                      decoration: const InputDecoration(labelText: 'Select Samacheer Title'),
                      items: _books.map((b) {
                        return DropdownMenuItem<int>(
                          value: b.id,
                          child: Text('${b.name} (${b.code}) - ₹${b.rate.toStringAsFixed(0)}'),
                        );
                      }).toList(),
                      onChanged: existing != null ? null : (val) {
                        if (val != null) {
                          final match = _books.where((b) => b.id == val).firstOrNull;
                          setDialogState(() {
                            selectedBookId = val;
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
                            decoration: const InputDecoration(labelText: 'Received Quantity'),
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
                  if (selectedSchoolId != null && selectedBookId != null && _activeAyId != null) {
                    final sc = int.tryParse(scController.text.trim()) ?? 0;
                    final oebc = int.tryParse(oebcController.text.trim()) ?? 0;
                    final oldS = int.tryParse(oldStockController.text.trim()) ?? 0;
                    final recv = int.tryParse(recvController.text.trim()) ?? 0;
                    final dist = int.tryParse(distController.text.trim()) ?? 0;
                    final rate = double.tryParse(rateController.text.trim()) ?? 0.0;

                    await _actRepo.saveActualDistribution(
                      academicYearId: _activeAyId!,
                      schoolId: selectedSchoolId!,
                      textbookId: selectedBookId!,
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
                child: const Text('Save Actual Distribution'),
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
                  const SamacheerSectionStepperHeader(activeTab: AppTab.samacheerDistribution),
                  const SizedBox(height: 12),
                  ExcelActionToolbar(
                    title: 'Actual Samacheer Textbooks',
                    onGenerateTemplate: () async {
                      return await _reportService.generateTemplate(
                        title: 'Actual_Samacheer_Distribution',
                        headers: ['School UDISE', 'Book Code', 'SC Beneficiaries', 'OEBC Beneficiaries', 'Old Stock', 'Received Qty', 'Distributed Qty', 'Actual Rate'],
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
                      final res = await _importService.importActualTextbookDistributions(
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
                      return await _reportService.exportActualTextbookDistributions(
                        academicYearId: _activeAyId ?? 1,
                        academicYearName: _activeAyName,
                        syllabus: 'Samacheer',
                      );
                    },
                    onRefresh: _loadData,
                  ),
                  const SizedBox(height: 12),
                  AppDataTable<ActualTextbookDistributionModel>(
                    searchHint: 'Search actual Samacheer distribution...',
                    onSearchChanged: (q) => setState(() {
                      _searchQuery = q;
                      _distributions = _applySearch(_allDistributions);
                    }),
                    shrinkWrap: true,
                    minTableHeight: 480,
                    dataRowMinHeight: 58,
                    dataRowMaxHeight: 76,
                    headingRowHeight: 50,
                    emptyMessage: 'No actual Samacheer distribution records found.',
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
                        label: 'Samacheer Title',
                        builder: (dist) => Text(dist.textbookName),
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
