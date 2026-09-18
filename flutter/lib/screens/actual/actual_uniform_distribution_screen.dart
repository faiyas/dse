import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_theme.dart';
import '../../../providers/academic_year_provider.dart';
import '../../../providers/navigation_provider.dart';
import '../../../repositories/school_repository.dart';
import '../../../repositories/uniform_repository.dart';
import '../../../repositories/actual_uniform_repository.dart';
import '../../../services/actual_import_service.dart';
import '../../../services/actual_report_service.dart';
import '../../../services/excel_service.dart';
import '../../../widgets/app_data_table.dart';
import '../../../widgets/excel_action_toolbar.dart';
import '../../../widgets/uniform_section_stepper_header.dart';

class ActualUniformDistributionScreen extends StatefulWidget {
  const ActualUniformDistributionScreen({super.key});

  @override
  State<ActualUniformDistributionScreen> createState() =>
      _ActualUniformDistributionScreenState();
}

class _ActualUniformDistributionScreenState
    extends State<ActualUniformDistributionScreen> {
  final ActualUniformRepository _actRepo = ActualUniformRepository();
  final UniformRepository _estRepo = UniformRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();
  final ActualImportService _importService = ActualImportService();
  final ActualReportService _reportService = ActualReportService();

  List<ActualUniformDistributionModel> _distributions = [];
  List<ActualUniformDistributionModel> _allDistributions = [];
  List<SchoolItem> _schools = [];
  List<UniformItemModel> _items = [];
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
    final items = await _estRepo.getUniformItems();

    if (ayId != null) {
      _activeAyId = ayId;
      _activeAyName = ayProvider.activeYearName;
      final dists = await _actRepo.getActualDistributions(academicYearId: ayId);
      if (mounted) {
        setState(() {
          _allDistributions = dists;
          _distributions = _applySearch(dists);
          _schools = schools.where((s) => s.uniformEnabled).toList();
          _items = items;
          _isLoading = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<ActualUniformDistributionModel> _applySearch(List<ActualUniformDistributionModel> source) {
    if (_searchQuery.isEmpty) return source;
    final q = _searchQuery.toLowerCase();
    return source.where((d) {
      if (d.schoolName.toLowerCase().contains(q)) return true;
      if (d.itemName.toLowerCase().contains(q)) return true;
      return false;
    }).toList();
  }

  void _showAddDistributionDialog([ActualUniformDistributionModel? existing]) {
    int? selectedSchoolId =
        existing?.schoolId ?? (_schools.isNotEmpty ? _schools.first.id : null);
    int? selectedItemId =
        existing?.uniformItemId ?? (_items.isNotEmpty ? _items.first.id : null);

    final targetController = TextEditingController(
      text: existing != null ? existing.targetQty.toString() : '200',
    );
    final oldStockController = TextEditingController(
      text: existing != null ? existing.oldStock.toString() : '0',
    );
    final recvController = TextEditingController(
      text: existing != null ? existing.receivedQty.toString() : '200',
    );
    final distController = TextEditingController(
      text: existing != null ? existing.distributedQty.toString() : '200',
    );
    final clothCostController = TextEditingController(
      text: existing != null ? existing.actualClothCost.toStringAsFixed(0) : '20000',
    );
    final stitchCostController = TextEditingController(
      text: existing != null ? existing.actualStitchingCost.toStringAsFixed(0) : '15000',
    );

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text(existing != null ? 'Edit Actual Uniform Distribution' : 'Record School Actual Uniform Distribution'),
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
                      decoration: const InputDecoration(labelText: 'Select Uniform Apparel Item'),
                      items: _items.map((i) {
                        return DropdownMenuItem<int>(
                          value: i.id,
                          child: Text('${i.name} (${i.code})'),
                        );
                      }).toList(),
                      onChanged: existing != null ? null : (val) => setDialogState(() => selectedItemId = val),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: targetController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Target Sets Required'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: oldStockController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'School Old Stock'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: recvController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Received Sets'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: distController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Distributed Sets'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: clothCostController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'Actual Cloth Cost (₹)'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: stitchCostController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'Actual Tailoring Cost (₹)'),
                          ),
                        ),
                      ],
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
                    final target = int.tryParse(targetController.text.trim()) ?? 0;
                    final oldS = int.tryParse(oldStockController.text.trim()) ?? 0;
                    final recv = int.tryParse(recvController.text.trim()) ?? 0;
                    final dist = int.tryParse(distController.text.trim()) ?? 0;
                    final cloth = double.tryParse(clothCostController.text.trim()) ?? 0.0;
                    final stitch = double.tryParse(stitchCostController.text.trim()) ?? 0.0;

                    await _actRepo.saveActualDistribution(
                      academicYearId: _activeAyId!,
                      schoolId: selectedSchoolId!,
                      uniformItemId: selectedItemId!,
                      targetQty: target,
                      oldStock: oldS,
                      receivedQty: recv,
                      distributedQty: dist,
                      actualClothCost: cloth,
                      actualStitchingCost: stitch,
                    );

                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadData();
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal.shade800, foregroundColor: Colors.white),
                child: const Text('Save Actual Uniform'),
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
                  const UniformSectionStepperHeader(activeTab: AppTab.uniformDistribution),
                  const SizedBox(height: 12),
                  ExcelActionToolbar(
                    title: 'Actual Uniforms & Tailoring',
                    onGenerateTemplate: () async {
                      return await _reportService.generateTemplate(
                        title: 'Actual_Uniform_Distribution',
                        headers: ['School UDISE', 'Uniform Item Code', 'Target Sets', 'Old Stock', 'Received Sets', 'Distributed Sets', 'Actual Cloth Cost', 'Actual Tailoring Cost'],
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
                      final res = await _importService.importActualUniformDistributions(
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
                      return await _reportService.exportActualUniformDistributions(
                        academicYearId: _activeAyId ?? 1,
                        academicYearName: _activeAyName,
                      );
                    },
                    onRefresh: _loadData,
                  ),
                  const SizedBox(height: 12),
                  AppDataTable<ActualUniformDistributionModel>(
                    searchHint: 'Search actual uniform distributions...',
                    onSearchChanged: (q) => setState(() {
                      _searchQuery = q;
                      _distributions = _applySearch(_allDistributions);
                    }),
                    shrinkWrap: true,
                    minTableHeight: 480,
                    dataRowMinHeight: 58,
                    dataRowMaxHeight: 76,
                    headingRowHeight: 50,
                    emptyMessage: 'No actual uniform distribution records found.',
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
                        label: 'Uniform Item',
                        builder: (dist) => Text(dist.itemName),
                      ),
                      AppDataTableColumn(
                        label: 'Target Sets',
                        isNumeric: true,
                        builder: (dist) => Text('${dist.targetQty}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      AppDataTableColumn(
                        label: 'Old Stock',
                        isNumeric: true,
                        builder: (dist) => Text('${dist.oldStock}'),
                      ),
                      AppDataTableColumn(
                        label: 'Received',
                        isNumeric: true,
                        builder: (dist) => Text('${dist.receivedQty}'),
                      ),
                      AppDataTableColumn(
                        label: 'Distributed',
                        isNumeric: true,
                        builder: (dist) => Text('${dist.distributedQty}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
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
