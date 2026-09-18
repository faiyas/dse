import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../database/database_helper.dart';
import '../../providers/data_mode_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../repositories/school_repository.dart';
import '../../services/excel_service.dart';
import '../../services/report_service.dart';
import '../../services/sanction_report_service.dart';
import '../../services/statistics_print_service.dart';
import '../../widgets/print_share_statistics_button.dart';
import '../uniforms/cloth_material_requirement_screen.dart';
import '../uniforms/stitching_cost_output_screen.dart';
import 'sanction_report_screen.dart';
import 'official_indent_statement_screen.dart';
import 'procurement_budget_screen.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/horizontal_table_nav_wrapper.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final ReportService _reportService = ReportService();
  final ExcelService _excelService = ExcelService();
  final SanctionReportService _sanctionService = SanctionReportService();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();

  int? _activeAyId;
  String _activeAyName = '';
  bool _isLoading = true;
  String? _lastSavedFilePath;

  String _searchQuery = '';
  String _regionFilter = 'All Regions';
  String _zoneFilter = 'All Zones';
  String _schoolFilter = 'All Schools';
  String _schoolTypeFilter = 'All School Types';
  int _categoryFilter = 0; // 0 = All Annexures

  // Interactive Report Calculation Controls & Input Field Controllers
  final TextEditingController _uniformSetController = TextEditingController(
    text: '2',
  );
  final TextEditingController _schemeBufferController = TextEditingController(
    text: '3.0',
  );
  final TextEditingController _bookDiscountController = TextEditingController(
    text: '0.0',
  );

  // Book Buffer Exclusions ("Except" feature)
  Set<int> _excludedTextbookIds = {};
  Set<int> _excludedNotebookIds = {};
  int get _totalExcludedBooksCount => _excludedTextbookIds.length + _excludedNotebookIds.length;

  Map<String, double> _regionBufferPcts = {
    'Puducherry': 3.0,
    'Karaikal': 3.0,
    'Mahe': 3.0,
    'Yanam': 3.0,
  };

  // Statutory Textbook Indent Report Controls
  String _tbCommunity = 'OEBC';
  String _tbStandardRange = 'All Classes';
  String _censusDemographicFormat = 'all_demographics'; // 'all_demographics', 'combined', 'sc', 'oebc'

  int get _uniformSetCount {
    final v = int.tryParse(_uniformSetController.text.trim()) ?? 2;
    return v < 2 ? 2 : v; // Statutory minimum 2 sets (2 pairs)
  }
  double get _schemeBufferPct =>
      double.tryParse(_schemeBufferController.text.trim()) ?? 3.0;
  double get _bookDiscountPct =>
      double.tryParse(_bookDiscountController.text.trim()) ?? 0.0;

  List<SchoolItem> _schools = [];

  List<String> get _regionOptions {
    final set = <String>{'All Regions'};
    for (var s in _schools) {
      if (s.regionName.isNotEmpty) set.add(s.regionName);
    }
    return set.toList();
  }

  List<String> get _zoneOptions {
    final set = <String>{'All Zones'};
    for (var s in _schools) {
      if (_regionFilter == 'All Regions' || s.regionName == _regionFilter) {
        if (s.zoneName.isNotEmpty) set.add(s.zoneName);
      }
    }
    return set.toList();
  }

  List<String> get _schoolOptions {
    final set = <String>{'All Schools'};
    for (var s in _schools) {
      if (_regionFilter == 'All Regions' || s.regionName == _regionFilter) {
        if (_zoneFilter == 'All Zones' || s.zoneName == _zoneFilter) {
          set.add(s.name);
        }
      }
    }
    return set.toList();
  }

  bool _isActualMode = false;

  @override
  void initState() {
    super.initState();
    _loadAy();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provActual = Provider.of<DataModeProvider>(context).isActual;
    if (_isActualMode != provActual) {
      setState(() {
        _isActualMode = provActual;
      });
    }
  }

  List<AcademicYear> _ayList = [];

  Future<void> _loadAy() async {
    setState(() => _isLoading = true);
    final ays = await _ayRepo.getAllAcademicYears();
    final ay = await _ayRepo.getActiveAcademicYear();
    final schs = await _schoolRepo.getSchools();
    if (ay != null) {
      _activeAyId = ay.id;
      _activeAyName = ay.name;
    }
    setState(() {
      _ayList = ays;
      _schools = schs;
      _isLoading = false;
    });
  }

  Future<AnnexureReportData> _generateReportData(int annexureNum) async {
    if (_activeAyId == null) {
      throw Exception('Active academic year session is not set.');
    }
    switch (annexureNum) {
      case 1:
        return await _reportService.generateAnnexureI(
          _activeAyId!,
          regionFilter: _regionFilter,
          zoneFilter: _zoneFilter,
          schoolFilter: _schoolFilter,
          schoolTypeFilter: _schoolTypeFilter,
          isActual: _isActualMode,
        );
      case 2:
        return await _reportService.generateAnnexureII(
          regionFilter: _regionFilter,
          zoneFilter: _zoneFilter,
          schoolFilter: _schoolFilter,
          schoolTypeFilter: _schoolTypeFilter,
        );
      case 3:
        return await _reportService.generateAnnexureIII(
          _activeAyId!,
          uniformSetCount: _uniformSetCount,
          bufferPct: _schemeBufferPct,
          regionFilter: _regionFilter,
          zoneFilter: _zoneFilter,
          schoolFilter: _schoolFilter,
          schoolTypeFilter: _schoolTypeFilter,
          isActual: _isActualMode,
        );
      case 4:
        return await _reportService.generateAnnexureIV(
          _activeAyId!,
          bookDiscountPct: _bookDiscountPct,
          bufferPct: _schemeBufferPct,
          regionFilter: _regionFilter,
          zoneFilter: _zoneFilter,
          schoolFilter: _schoolFilter,
          schoolTypeFilter: _schoolTypeFilter,
          excludedBookIds: _excludedTextbookIds,
          isActual: _isActualMode,
        );
      case 5:
        return await _reportService.generateAnnexureV(
          _activeAyId!,
          bufferPct: _schemeBufferPct,
          regionFilter: _regionFilter,
          zoneFilter: _zoneFilter,
          schoolFilter: _schoolFilter,
          schoolTypeFilter: _schoolTypeFilter,
          excludedNotebookIds: _excludedNotebookIds,
          isActual: _isActualMode,
        );
      case 6:
        return await _reportService.generateAnnexureVI(
          _activeAyId!,
          uniformSetCount: _uniformSetCount,
          bookDiscountPct: _bookDiscountPct,
          bufferPct: _schemeBufferPct,
          regionFilter: _regionFilter,
          zoneFilter: _zoneFilter,
          schoolFilter: _schoolFilter,
          schoolTypeFilter: _schoolTypeFilter,
          excludedBookIds: _excludedTextbookIds,
          excludedNotebookIds: _excludedNotebookIds,
          isActual: _isActualMode,
        );
      case 7:
        return await _reportService.generateRegionalTextbookRequirementReport(
          academicYearId: _activeAyId!,
          syllabus: 'NCERT',
          community: _tbCommunity,
          additionalBufferPct: _schemeBufferPct,
          bookDiscountPct: _bookDiscountPct,
          standardRange: _tbStandardRange,
          schoolTypeFilter: _schoolTypeFilter,
          excludedBookIds: _excludedTextbookIds,
          regionBufferPcts: _regionBufferPcts,
          isActual: _isActualMode,
        );
      case 8:
        return await _reportService.generateRegionalTextbookRequirementReport(
          academicYearId: _activeAyId!,
          syllabus: 'Samacheer',
          community: _tbCommunity,
          additionalBufferPct: _schemeBufferPct,
          bookDiscountPct: _bookDiscountPct,
          standardRange: _tbStandardRange,
          schoolTypeFilter: _schoolTypeFilter,
          excludedBookIds: _excludedTextbookIds,
          regionBufferPcts: _regionBufferPcts,
          isActual: _isActualMode,
        );
      case 9:
        return await _reportService.generateRegionalNotebookRequirementReport(
          academicYearId: _activeAyId!,
          notebookType: 'ALL',
          community: _tbCommunity,
          additionalBufferPct: _schemeBufferPct,
          standardRange: _tbStandardRange,
          schoolTypeFilter: _schoolTypeFilter,
          excludedNotebookIds: _excludedNotebookIds,
          regionBufferPcts: _regionBufferPcts,
          isActual: _isActualMode,
        );
      case 10:
        return await _reportService.generateStatutoryClothRequirementReportData(
          _activeAyId!,
          uniformSetCount: _uniformSetCount,
          regionFilter: _regionFilter,
          schoolTypeFilter: _schoolTypeFilter,
          isActual: _isActualMode,
        );
      case 11:
        return await _reportService.generateStatutoryStitchingChargesReportData(
          _activeAyId!,
          uniformSetCount: _uniformSetCount,
          regionFilter: _regionFilter,
          schoolTypeFilter: _schoolTypeFilter,
          isActual: _isActualMode,
        );
      case 12:
        return await _reportService.generateStatutoryClothCostReportData(
          _activeAyId!,
          uniformSetCount: _uniformSetCount,
          regionFilter: _regionFilter,
          schoolTypeFilter: _schoolTypeFilter,
          isActual: _isActualMode,
        );
      case 13:
        return await _reportService.generateOverallBeneficiariesReport(
          _activeAyId!,
          regionFilter: _regionFilter,
          zoneFilter: _zoneFilter,
          schoolFilter: _schoolFilter,
          schoolTypeFilter: _schoolTypeFilter,
          isActual: _isActualMode,
        );
      case 14:
        return await _reportService.generateOverallStudentCensusReport(
          _activeAyId!,
          format: _censusDemographicFormat,
          regionFilter: _regionFilter,
          zoneFilter: _zoneFilter,
          schoolFilter: _schoolFilter,
          schoolTypeFilter: _schoolTypeFilter,
          isActual: _isActualMode,
        );
      default:
        throw Exception('Invalid Annexure number');
    }
  }

  Future<void> _showReportPreview(int annexureNum) async {
    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => const Center(child: CircularProgressIndicator()),
      );

      AnnexureReportData report = await _generateReportData(annexureNum);
      if (mounted) Navigator.pop(context);

      if (!mounted) return;

      showDialog(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final filteredRows = report.rows.where((r) {
              if (_searchQuery.isNotEmpty) {
                final rowText = r.cells.join(' ').toLowerCase();
                return rowText.contains(_searchQuery.toLowerCase());
              }
              return true;
            }).toList();

            final filteredReport = AnnexureReportData(
              title: report.title,
              code: report.code,
              headers: report.headers,
              rows: filteredRows,
            );

            return Dialog(
              insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Container(
                width: MediaQuery.of(context).size.width * 0.94,
                height: MediaQuery.of(context).size.height * 0.90,
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                filteredReport.title,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryNavy,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Session: $_activeAyName • Region: $_regionFilter • Type: $_schoolTypeFilter • ${filteredRows.length} Rows',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(dialogCtx),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    if (annexureNum == 14) ...[
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            const Text(
                              'Format View: ',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryNavy,
                              ),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('Complete Matrix (SC + OEBC + Total)'),
                              selected: _censusDemographicFormat == 'all_demographics',
                              selectedColor: Colors.indigo.shade100,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _censusDemographicFormat == 'all_demographics'
                                    ? Colors.indigo.shade900
                                    : Colors.black87,
                              ),
                              onSelected: (val) async {
                                if (val) {
                                  _censusDemographicFormat = 'all_demographics';
                                  final newRep = await _generateReportData(14);
                                  setDialogState(() => report = newRep);
                                }
                              },
                            ),
                            const SizedBox(width: 6),
                            ChoiceChip(
                              label: const Text('Combined (Total All)'),
                              selected: _censusDemographicFormat == 'combined',
                              selectedColor: Colors.teal.shade100,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _censusDemographicFormat == 'combined'
                                    ? Colors.teal.shade900
                                    : Colors.black87,
                              ),
                              onSelected: (val) async {
                                if (val) {
                                  _censusDemographicFormat = 'combined';
                                  final newRep = await _generateReportData(14);
                                  setDialogState(() => report = newRep);
                                }
                              },
                            ),
                            const SizedBox(width: 6),
                            ChoiceChip(
                              label: const Text('SC Breakdown Only'),
                              selected: _censusDemographicFormat == 'sc',
                              selectedColor: Colors.purple.shade100,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _censusDemographicFormat == 'sc'
                                    ? Colors.purple.shade900
                                    : Colors.black87,
                              ),
                              onSelected: (val) async {
                                if (val) {
                                  _censusDemographicFormat = 'sc';
                                  final newRep = await _generateReportData(14);
                                  setDialogState(() => report = newRep);
                                }
                              },
                            ),
                            const SizedBox(width: 6),
                            ChoiceChip(
                              label: const Text('OEBC Breakdown Only'),
                              selected: _censusDemographicFormat == 'oebc',
                              selectedColor: Colors.orange.shade100,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _censusDemographicFormat == 'oebc'
                                    ? Colors.deepOrange.shade900
                                    : Colors.black87,
                              ),
                              onSelected: (val) async {
                                if (val) {
                                  _censusDemographicFormat = 'oebc';
                                  final newRep = await _generateReportData(14);
                                  setDialogState(() => report = newRep);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                    const Divider(height: 18),
                    Expanded(
                      child: filteredRows.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.search_off_rounded,
                                    size: 64,
                                    color: AppTheme.textMuted.withValues(alpha: 0.5),
                                  ),
                                  const SizedBox(height: 16),
                                  const Text(
                                    'No data available for the selected filter',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.primaryNavy,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Active Filters: Region: $_regionFilter • Type: $_schoolTypeFilter',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : SingleChildScrollView(
                              scrollDirection: Axis.vertical,
                              child: HorizontalTableNavWrapper(
                                title: 'Report Output Matrix',
                                child: DataTable(
                                  columnSpacing: 16,
                                  headingRowHeight: 44,
                                  dataRowMinHeight: 38,
                                  dataRowMaxHeight: 48,
                                  headingRowColor: WidgetStateProperty.all(
                                    AppTheme.primaryNavy.withValues(alpha: 0.08),
                                  ),
                                  columns: filteredReport.headers
                                      .map(
                                        (h) => DataColumn(
                                          label: Text(
                                            h,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                              color: AppTheme.primaryNavy,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  rows: filteredReport.rows.map((r) {
                                    final firstCell = r.cells.isNotEmpty ? r.cells.first : '';
                                    final isCategoryHeader = firstCell.startsWith('===');
                                    final isTotalRow = firstCell.toLowerCase().contains('total') || firstCell.toLowerCase().contains('grand');

                                    Color? rowColor;
                                    if (isCategoryHeader) {
                                      rowColor = Colors.indigo.shade50;
                                    } else if (isTotalRow) {
                                      rowColor = Colors.amber.shade50;
                                    }

                                    return DataRow(
                                      color: rowColor != null
                                          ? WidgetStateProperty.all(rowColor)
                                          : null,
                                      cells: r.cells
                                          .map(
                                            (c) => DataCell(
                                              Text(
                                                c,
                                                style: TextStyle(
                                                  fontSize: isCategoryHeader ? 13 : 12,
                                                  fontWeight: (isCategoryHeader || isTotalRow)
                                                      ? FontWeight.bold
                                                      : FontWeight.normal,
                                                  color: isCategoryHeader
                                                      ? Colors.indigo.shade900
                                                      : (isTotalRow ? AppTheme.primaryNavy : AppTheme.textMain),
                                                ),
                                              ),
                                            ),
                                          )
                                          .toList(),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        PrintShareStatisticsButton(
                          onGetPayload: () {
                            final isAct = Provider.of<DataModeProvider>(context, listen: false).isActual;
                            return StatisticsPrintPayload(
                              title: filteredReport.title,
                              subtitle: 'Directorate of School Education, Government of Puducherry',
                              academicYearName: _activeAyName,
                              modeName: isAct ? 'Actual Sanction Report' : 'Expected Estimation Report',
                              tableHeaders: filteredReport.headers,
                              tableRows: filteredReport.rows.map((r) => r.cells).toList(),
                            );
                          },
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton.icon(
                          onPressed: () async {
                            final path = await _reportService.exportReportToExcel(
                              filteredReport,
                            );
                            if (path.isNotEmpty && mounted) {
                              setState(() {
                                _lastSavedFilePath = path;
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Report saved to Excel:\n$path'),
                                  backgroundColor: AppTheme.successGreen,
                                  duration: const Duration(seconds: 5),
                                  action: SnackBarAction(
                                    label: 'OPEN FILE',
                                    textColor: Colors.white,
                                    onPressed: () => ReportService.openReportFile(path),
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.table_chart, size: 16),
                          label: const Text('Export Excel (.xlsx)'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.indigo,
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final path = await _reportService.exportReportToCsv(
                              filteredReport,
                            );
                            if (path.isNotEmpty && mounted) {
                              setState(() {
                                _lastSavedFilePath = path;
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Report saved to CSV:\n$path'),
                                  backgroundColor: AppTheme.successGreen,
                                  duration: const Duration(seconds: 5),
                                  action: SnackBarAction(
                                    label: 'OPEN FILE',
                                    textColor: Colors.white,
                                    onPressed: () => ReportService.openReportFile(path),
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.insert_drive_file, size: 16),
                          label: const Text('Export CSV (.csv)'),
                        ),
                        const SizedBox(width: 10),
                        if (_lastSavedFilePath != null)
                          ElevatedButton.icon(
                            onPressed: () =>
                                ReportService.openReportFile(_lastSavedFilePath!),
                            icon: const Icon(Icons.folder_open, size: 16),
                            label: const Text('Open Exported File'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.successGreen,
                            ),
                          ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => Navigator.pop(dialogCtx),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _openOfficialStatementView(int annexureNum) {
    final isActual = Provider.of<DataModeProvider>(context, listen: false).isActual;
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: MediaQuery.of(context).size.width * 0.95,
            height: MediaQuery.of(context).size.height * 0.92,
            child: annexureNum == 7
                ? OfficialIndentStatementScreen(
                    type: IndentStatementType.ncert,
                    isModal: true,
                    initialAcademicYearId: _activeAyId,
                    initialCommunity: _tbCommunity,
                    initialBufferPct: _schemeBufferPct,
                    initialBookDiscountPct: _bookDiscountPct,
                    initialStandardRange: _tbStandardRange,
                    initialSchoolTypeFilter: _schoolTypeFilter,
                    initialExcludedBookIds: _excludedTextbookIds,
                    initialIsActual: isActual,
                  )
                : annexureNum == 8
                    ? OfficialIndentStatementScreen(
                        type: IndentStatementType.samacheer,
                        isModal: true,
                        initialAcademicYearId: _activeAyId,
                        initialCommunity: _tbCommunity,
                        initialBufferPct: _schemeBufferPct,
                        initialBookDiscountPct: _bookDiscountPct,
                        initialStandardRange: _tbStandardRange,
                        initialSchoolTypeFilter: _schoolTypeFilter,
                        initialExcludedBookIds: _excludedTextbookIds,
                        initialIsActual: isActual,
                      )
                    : annexureNum == 9
                        ? OfficialIndentStatementScreen(
                            type: IndentStatementType.notebook,
                            isModal: true,
                            initialAcademicYearId: _activeAyId,
                            initialCommunity: _tbCommunity,
                            initialBufferPct: _schemeBufferPct,
                            initialBookDiscountPct: 0.0,
                            initialStandardRange: _tbStandardRange,
                            initialSchoolTypeFilter: _schoolTypeFilter,
                            initialExcludedBookIds: _excludedNotebookIds,
                            initialIsActual: isActual,
                          )
                        : annexureNum == 10
                            ? ClothMaterialRequirementScreen(
                                isModal: true,
                                initialAcademicYearId: _activeAyId,
                                initialUniformSetCount: _uniformSetCount,
                                initialSchoolTypeFilter: _schoolTypeFilter,
                                initialIsActual: isActual,
                              )
                            : annexureNum == 11
                                ? StitchingCostOutputScreen(
                                    isModal: true,
                                    initialAcademicYearId: _activeAyId,
                                    initialUniformSetCount: _uniformSetCount,
                                    initialSchoolTypeFilter: _schoolTypeFilter,
                                    initialIsActual: isActual,
                                  )
                                : annexureNum == 15
                                    ? ProcurementBudgetScreen(
                                        isModal: true,
                                        initialAcademicYearId: _activeAyId,
                                      )
                                    : SanctionReportScreen(
                                        isModal: true,
                                        initialAcademicYearId: _activeAyId,
                                        initialUniformSetCount: _uniformSetCount,
                                        initialIsActual: isActual,
                                      ),
          ),
        ),
      ),
    );
  }

  Future<void> _exportAnnexureExcel(int annexureNum) async {
    try {
      final isActual = Provider.of<DataModeProvider>(context, listen: false).isActual;
      String path = '';
      if (annexureNum == 10 && _activeAyId != null) {
        final rep = await _reportService.generateOfficialClothMaterialRequirementReport(
          _activeAyId!,
          uniformSetCount: _uniformSetCount,
          schoolTypeFilter: _schoolTypeFilter != 'All School Types' ? _schoolTypeFilter : null,
          isActual: isActual,
        );
        path = await _excelService.generateOfficialClothMaterialRequirementExcel(
          rep,
          regionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
        );
      } else if (annexureNum == 11 && _activeAyId != null) {
        final rep = await _reportService.generateOfficialStitchingCostReport(
          _activeAyId!,
          uniformSetCount: _uniformSetCount,
          schoolTypeFilter: _schoolTypeFilter != 'All School Types' ? _schoolTypeFilter : null,
          isActual: isActual,
        );
        path = await _excelService.generateOfficialStitchingCostExcel(
          rep,
          categoryTab: _tbCommunity != 'All Categories' ? _tbCommunity : null,
        );
      } else if (annexureNum == 12 && _activeAyId != null) {
        final rep = await _sanctionService.generateOfficialUniformSanctionReport(
          _activeAyId!,
          uniformSetCount: _uniformSetCount,
          isActual: isActual,
        );
        path = await _excelService.generateOfficialSanctionReportExcel(
          rep,
          categoryTab: _tbCommunity != 'All Categories' ? _tbCommunity : null,
        );
      } else {
        final report = await _generateReportData(annexureNum);
        path = await _reportService.exportReportToExcel(report);
      }

      if (path.isNotEmpty && mounted) {
        setState(() {
          _lastSavedFilePath = path;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Report saved to Excel:\n$path'),
            backgroundColor: AppTheme.successGreen,
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'OPEN FILE',
              textColor: Colors.white,
              onPressed: () => ReportService.openReportFile(path),
            ),
          ),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Export cancelled (file not saved).'),
            backgroundColor: Colors.blueGrey.shade800,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _exportAnnexureCsv(int annexureNum) async {
    try {
      final report = await _generateReportData(annexureNum);
      final path = await _reportService.exportReportToCsv(report);
      if (path.isNotEmpty && mounted) {
        setState(() {
          _lastSavedFilePath = path;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Report saved to CSV:\n$path'),
            backgroundColor: AppTheme.successGreen,
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'OPEN FILE',
              textColor: Colors.white,
              onPressed: () => ReportService.openReportFile(path),
            ),
          ),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Export cancelled (file not saved).'),
            backgroundColor: Colors.blueGrey.shade800,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DashboardHeader(
              title: 'Government Statutory Annexure Reports',
              subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • PUDUCHERRY STATUTORY REQUISITIONS',
              contextText: 'Session: $_activeAyName • Statutory Annexures I–VI Live Viewer & Multi-Format Exporter',
              statusBadgeText: _isActualMode ? 'ACTUAL SANCTIONS' : 'ESTIMATION PLANNING',
              statusBadgeColor: _isActualMode ? Colors.teal : AppTheme.successGreen,
              accentBarColor: _isActualMode ? Colors.teal : AppTheme.primaryNavy,
              leadingIcon: Icon(
                _isActualMode ? Icons.verified_user_outlined : Icons.description_outlined,
                color: Colors.white,
                size: 24,
              ),
            ),
            const SizedBox(height: 14),

            // Reports Filter Toolbar
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 240,
                    height: 40,
                    child: TextField(
                      onChanged: (val) => setState(() => _searchQuery = val),
                      decoration: InputDecoration(
                        hintText: 'Search report data, UDISE...',
                        prefixIcon: const Icon(Icons.search, size: 18),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                      ),
                    ),
                  ),
                  if (_ayList.isNotEmpty)
                    Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int?>(
                          value: _activeAyId,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryNavy,
                          ),
                          items: _ayList
                              .map(
                                (y) => DropdownMenuItem<int?>(
                                  value: y.id,
                                  child: Text('Session: ${y.name}'),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              final sel = _ayList.firstWhere((y) => y.id == val);
                              setState(() {
                                _activeAyId = sel.id;
                                _activeAyName = sel.name;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _regionOptions.contains(_regionFilter)
                            ? _regionFilter
                            : 'All Regions',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMain,
                        ),
                        items: _regionOptions
                            .map(
                              (r) =>
                                  DropdownMenuItem(value: r, child: Text(r)),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _regionFilter = val;
                              _zoneFilter = 'All Zones';
                              _schoolFilter = 'All Schools';
                            });
                          }
                        },
                      ),
                    ),
                  ),
                  Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _zoneOptions.contains(_zoneFilter)
                            ? _zoneFilter
                            : 'All Zones',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMain,
                        ),
                        items: _zoneOptions
                            .map(
                              (z) =>
                                  DropdownMenuItem(value: z, child: Text(z)),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _zoneFilter = val;
                              _schoolFilter = 'All Schools';
                            });
                          }
                        },
                      ),
                    ),
                  ),
                  Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _schoolOptions.contains(_schoolFilter)
                            ? _schoolFilter
                            : 'All Schools',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMain,
                        ),
                        items: _schoolOptions
                            .map(
                              (s) =>
                                  DropdownMenuItem(value: s, child: Text(s)),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null)
                            setState(() => _schoolFilter = val);
                        },
                      ),
                    ),
                  ),
                  Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _schoolTypeFilter,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMain,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'All School Types',
                            child: Text('All School Types'),
                          ),
                          DropdownMenuItem(
                            value: 'Primary',
                            child: Text('Primary'),
                          ),
                          DropdownMenuItem(
                            value: 'Middle',
                            child: Text('Middle'),
                          ),
                          DropdownMenuItem(
                            value: 'High',
                            child: Text('High'),
                          ),
                          DropdownMenuItem(
                            value: 'Higher Secondary',
                            child: Text('Higher Secondary'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null)
                            setState(() => _schoolTypeFilter = val);
                        },
                      ),
                    ),
                  ),
                  Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        value: _categoryFilter,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryNavy,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 0,
                            child: Text('🌟 All Annexure Reports (14)'),
                          ),
                          DropdownMenuItem(
                            value: 13,
                            child: Text('🌟 Overall Scheme Beneficiaries Matrix (7 Schemes)'),
                          ),
                          DropdownMenuItem(
                            value: 14,
                            child: Text('🏛️ Overall Student Census Matrix (SC / OEBC / Combined)'),
                          ),
                          DropdownMenuItem(
                            value: -1,
                            child: Text('🧵 All Uniform & Cloth Reports (4)'),
                          ),
                          DropdownMenuItem(
                            value: -2,
                            child: Text('📚 All Textbook Reports (3)'),
                          ),
                          DropdownMenuItem(
                            value: -3,
                            child: Text('📓 All Notebook Reports (2)'),
                          ),
                          DropdownMenuItem(
                            value: -4,
                            child: Text('🏛️ All Census & Beneficiary Reports (5)'),
                          ),
                          DropdownMenuItem(
                            value: 10,
                            child: Text('Statutory Cloth Material Requirement (Official G.O.)'),
                          ),
                          DropdownMenuItem(
                            value: 11,
                            child: Text('Statutory Stitching Charges Sanction (G.O.Rt Annexure)'),
                          ),
                          DropdownMenuItem(
                            value: 12,
                            child: Text('Statutory Cloth Cost Report (Regional Matrix)'),
                          ),
                          DropdownMenuItem(
                            value: 7,
                            child: Text('NCERT Regional Requirement (Puducherry/Karaikal/Mahe/Yanam)'),
                          ),
                          DropdownMenuItem(
                            value: 8,
                            child: Text('Samacheer Regional Requirement (Puducherry/Karaikal/Mahe/Yanam)'),
                          ),
                          DropdownMenuItem(
                            value: 9,
                            child: Text('Notebook Regional Requirement (Puducherry/Karaikal/Mahe/Yanam)'),
                          ),
                          DropdownMenuItem(
                            value: 1,
                            child: Text('Annexure I - Beneficiary Summary'),
                          ),
                          DropdownMenuItem(
                            value: 2,
                            child: Text('Annexure II - Student Matrix'),
                          ),
                          DropdownMenuItem(
                            value: 3,
                            child: Text('Annexure III - Uniform Distribution'),
                          ),
                          DropdownMenuItem(
                            value: 4,
                            child: Text('Annexure IV - Textbook Cost'),
                          ),
                          DropdownMenuItem(
                            value: 5,
                            child: Text('Annexure V - Notebook Demand'),
                          ),
                          DropdownMenuItem(
                            value: 6,
                            child: Text('Annexure VI - Global Budget Utilization'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null)
                            setState(() => _categoryFilter = val);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Multiplier & Scheme Calculation Controls Bar
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.indigo.shade100),
                boxShadow: [
                  BoxShadow(
                    color: Colors.indigo.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Wrap(
                spacing: 14,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Group 1: Statutory Textbook Parameters
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.indigo.shade50,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Icon(Icons.menu_book_rounded, color: Colors.indigo, size: 16),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Textbook Indent:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryNavy,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildDropdownContainer(
                        bgColor: Colors.indigo.shade50.withValues(alpha: 0.6),
                        borderColor: Colors.indigo.shade200,
                        child: DropdownButton<String>(
                          value: _tbCommunity,
                          icon: const Icon(Icons.arrow_drop_down, color: Colors.indigo, size: 20),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.indigo,
                          ),
                          items: const [
                            DropdownMenuItem(value: 'OEBC', child: Text('OEBC')),
                            DropdownMenuItem(value: 'SC', child: Text('SC')),
                            DropdownMenuItem(value: 'TOTAL', child: Text('TOTAL (All)')),
                          ],
                          onChanged: (val) {
                            if (val != null) setState(() => _tbCommunity = val);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildDropdownContainer(
                        bgColor: Colors.teal.shade50.withValues(alpha: 0.6),
                        borderColor: Colors.teal.shade200,
                        child: DropdownButton<String>(
                          value: _tbStandardRange,
                          icon: const Icon(Icons.arrow_drop_down, color: Colors.teal, size: 20),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.teal,
                          ),
                          items: const [
                            DropdownMenuItem(value: 'All Classes', child: Text('All Classes (LKG to XII)')),
                            DropdownMenuItem(value: 'All Standards', child: Text('All Standards (I-XII)')),
                            DropdownMenuItem(value: 'Pre-Primary', child: Text('Pre-Primary (LKG & UKG)')),
                            DropdownMenuItem(value: 'Primary', child: Text('Primary (I to V)')),
                            DropdownMenuItem(value: 'Middle', child: Text('Middle (VI to VIII)')),
                            DropdownMenuItem(value: 'Elementary', child: Text('Elementary (I to VIII)')),
                            DropdownMenuItem(value: 'Secondary', child: Text('Secondary (IX & X)')),
                            DropdownMenuItem(value: 'Higher Sec', child: Text('Higher Sec (XI & XII)')),
                            DropdownMenuItem(value: 'Secondary & Higher Sec', child: Text('Secondary & Higher Sec (IX to XII)')),
                          ],
                          onChanged: (val) {
                            if (val != null) setState(() => _tbStandardRange = val);
                          },
                        ),
                      ),
                    ],
                  ),

                  // Divider between groups on wide screens
                  Container(
                    width: 1.5,
                    height: 24,
                    color: Colors.grey.shade200,
                  ),

                  // Group 2: Scheme Calculation Parameters
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.purple.shade50,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Icon(Icons.calculate_rounded, color: Colors.purple, size: 16),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Scheme Rates:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryNavy,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildParamPill(
                        label: 'Uniforms',
                        icon: Icons.checkroom_rounded,
                        controller: _uniformSetController,
                        suffix: 'Sets',
                        primaryColor: Colors.indigo.shade800,
                        bgColor: Colors.indigo.shade50.withValues(alpha: 0.6),
                        borderColor: Colors.indigo.shade200,
                        inputWidth: 30,
                      ),
                      const SizedBox(width: 8),
                      _buildBufferWithExceptPill(),
                      const SizedBox(width: 8),
                      _buildParamPill(
                        label: 'Book Disc',
                        icon: Icons.local_offer_outlined,
                        controller: _bookDiscountController,
                        suffix: '%',
                        primaryColor: Colors.teal.shade800,
                        bgColor: Colors.teal.shade50.withValues(alpha: 0.6),
                        borderColor: Colors.teal.shade200,
                        inputWidth: 36,
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Category Quick Tabs
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildCategoryChip('🌟 All Reports (14)', 0),
                  const SizedBox(width: 8),
                  _buildCategoryChip('🏛️ Census & Beneficiaries (5)', -4),
                  const SizedBox(width: 8),
                  _buildCategoryChip('🧵 Uniform & Cloth (4)', -1),
                  const SizedBox(width: 8),
                  _buildCategoryChip('📚 Textbooks (3)', -2),
                  const SizedBox(width: 8),
                  _buildCategoryChip('📓 Notebooks (2)', -3),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Grid of Annexures
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 1.8,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                if (_shouldShowAnnexure(13, title: 'Overall Scheme Beneficiaries Matrix', subtitle: 'School-by-School Beneficiary Count (7 Schemes)', desc: 'Exact eligible student beneficiaries per school'))
                  _buildReportCard(
                    title: 'Overall Scheme Beneficiaries Matrix',
                    subtitle: 'School-by-School Beneficiary Count (7 Schemes)',
                    desc:
                        'Exact eligible student beneficiaries per school for Uniforms, Bags, Shoes, NCERT Textbooks, Samacheer Textbooks, Exercise Notebooks, and Cursive Notebooks.',
                    icon: Icons.assignment_turned_in_outlined,
                    annexureNum: 13,
                  ),
                if (_shouldShowAnnexure(14, title: 'Overall Student Census & Demographics', subtitle: 'School Census Matrix (SC, OEBC & Combined)', desc: 'Comprehensive school-by-school student census and gender breakdown'))
                  _buildReportCard(
                    title: 'Overall Student Census & Demographics',
                    subtitle: 'School Census Matrix (SC, OEBC & Combined)',
                    desc:
                        'Comprehensive school-by-school student census and gender breakdown across SC, OEBC, and Combined Total formats with interactive format toggling.',
                    icon: Icons.people_alt_outlined,
                    annexureNum: 14,
                  ),
                if (_shouldShowAnnexure(10, title: 'Statutory Cloth Material Requirement', subtitle: 'Official G.O. Regional Cloth Matrix', desc: 'Region-wise requirement of cloth in meters'))
                  _buildReportCard(
                    title: 'Statutory Cloth Material Requirement',
                    subtitle: 'Official G.O. Regional Cloth Matrix',
                    desc:
                        'Region-wise (Puducherry, Karaikal, Mahe, Yanam) requirement of cloth in meters and expenditure by garment material (Shirt, Pant, Chudi, Overcoat).',
                    icon: Icons.texture,
                    annexureNum: 10,
                  ),
                if (_shouldShowAnnexure(11, title: 'Statutory Stitching Charges Sanction', subtitle: 'G.O.Rt Annexure Statement', desc: 'Details of expenditure towards Stitching charges'))
                  _buildReportCard(
                    title: 'Statutory Stitching Charges Sanction',
                    subtitle: 'G.O.Rt Annexure Statement',
                    desc:
                        'Details of expenditure towards Stitching charges to OEBC & SC students across 4 regions with summary grouped by Inspecting Officers.',
                    icon: Icons.content_cut,
                    annexureNum: 11,
                  ),
                if (_shouldShowAnnexure(12, title: 'Statutory Cloth Cost Report', subtitle: 'Region-Wise Expenditure Sanction Matrix', desc: 'Consolidated statement of cloth material expenditure'))
                  _buildReportCard(
                    title: 'Statutory Cloth Cost Report',
                    subtitle: 'Region-Wise Expenditure Sanction Matrix',
                    desc:
                        'Consolidated statement of cloth material expenditure for Standards I to XII across Puducherry, Karaikal, Mahe, and Yanam.',
                    icon: Icons.monetization_on_outlined,
                    annexureNum: 12,
                  ),
                if (_shouldShowAnnexure(15, title: 'Procurement Budget Booked Details', subtitle: 'Multi-Region & Caste-wise Budget Ledger', desc: 'Sequential budget booking and running balance matrix'))
                  _buildReportCard(
                    title: 'Procurement Budget Booked Details',
                    subtitle: 'Multi-Region & Caste-wise Budget Ledger',
                    desc:
                        'State budget ceilings vs booked expenditures for NCERT, Samacheer, Shoes, Expost Facto, Uniforms, Stitching, and Notebooks across OEBC & SC.',
                    icon: Icons.table_chart_outlined,
                    annexureNum: 15,
                  ),
                if (_shouldShowAnnexure(7, title: 'NCERT Indent Statement', subtitle: 'Regional Requirement & Financial Cost Matrix', desc: 'Statutory 4-region breakdown'))
                  _buildReportCard(
                    title: 'NCERT Indent Statement',
                    subtitle: 'Regional Requirement & Financial Cost Matrix',
                    desc:
                        'Statutory 4-region breakdown (Puducherry, Karaikal, Mahe, Yanam) with actual census, ${_schemeBufferPct.toStringAsFixed(1)}% buffer, copies & cost for $_tbCommunity ($_tbStandardRange).',
                    icon: Icons.menu_book,
                    annexureNum: 7,
                  ),
                if (_shouldShowAnnexure(8, title: 'Samacheer Indent Statement', subtitle: 'Regional Requirement & Financial Cost Matrix', desc: 'Statutory 4-region breakdown'))
                  _buildReportCard(
                    title: 'Samacheer Indent Statement',
                    subtitle: 'Regional Requirement & Financial Cost Matrix',
                    desc:
                        'Statutory 4-region breakdown (Puducherry, Karaikal, Mahe, Yanam) with cross-distribution language primers, ${_schemeBufferPct.toStringAsFixed(1)}% buffer, copies & cost for $_tbCommunity ($_tbStandardRange).',
                    icon: Icons.auto_stories,
                    annexureNum: 8,
                  ),
                if (_shouldShowAnnexure(9, title: 'Notebook Indent Statement', subtitle: 'Regional Requirement & Financial Cost Matrix', desc: 'Statutory 4-region breakdown'))
                  _buildReportCard(
                    title: 'Notebook Indent Statement',
                    subtitle: 'Regional Requirement & Financial Cost Matrix',
                    desc:
                        'Statutory 4-region breakdown (Puducherry, Karaikal, Mahe, Yanam) with actual census, ${_schemeBufferPct.toStringAsFixed(1)}% buffer, copies & cost for $_tbCommunity ($_tbStandardRange).',
                    icon: Icons.edit_note,
                    annexureNum: 9,
                  ),
                if (_shouldShowAnnexure(1, title: 'Annexure I', subtitle: 'State/Region-wise Beneficiary Summary', desc: 'Comprehensive student census aggregated'))
                  _buildReportCard(
                    title: 'Annexure I',
                    subtitle: 'State/Region-wise Beneficiary Summary',
                    desc:
                        'Comprehensive student census aggregated across regions, zones, and schools.',
                    icon: Icons.groups,
                    annexureNum: 1,
                  ),
                if (_shouldShowAnnexure(2, title: 'Annexure II', subtitle: 'School Scheme Benefit Eligibility Matrix', desc: 'UDISE directory mapping active scheme toggles'))
                  _buildReportCard(
                    title: 'Annexure II',
                    subtitle: 'School Scheme Benefit Eligibility Matrix',
                    desc:
                        'UDISE directory mapping active scheme toggles (Uniform, NCERT, Samacheer, Notebooks).',
                    icon: Icons.checklist,
                    annexureNum: 2,
                  ),
                if (_shouldShowAnnexure(3, title: 'Annexure III', subtitle: 'Uniform Fabric & Tailoring Budget Matrix', desc: 'Fabric meters and stitching cost requirements'))
                  _buildReportCard(
                    title: 'Annexure III',
                    subtitle: 'Uniform Fabric & Tailoring Budget Matrix',
                    desc:
                        'Fabric meters and stitching cost requirements with statutory 2-set multiplier.',
                    icon: Icons.dry_cleaning,
                    annexureNum: 3,
                  ),
                if (_shouldShowAnnexure(4, title: 'Annexure IV', subtitle: 'Textbook Net Procurement Statement', desc: 'NCERT & Samacheer Kalvi target demand'))
                  _buildReportCard(
                    title: 'Annexure IV',
                    subtitle: 'Textbook Net Procurement Statement',
                    desc:
                        'NCERT & Samacheer Kalvi target demand, old stock deduction, and financial cost.',
                    icon: Icons.book_online,
                    annexureNum: 4,
                  ),
                if (_shouldShowAnnexure(5, title: 'Annexure V', subtitle: 'Notebook Requirement Statement', desc: 'Cursive & Exercise notebook demand'))
                  _buildReportCard(
                    title: 'Annexure V',
                    subtitle: 'Notebook Requirement Statement',
                    desc:
                        'Cursive & Exercise notebook demand, student multipliers, and net procurement cost.',
                    icon: Icons.book,
                    annexureNum: 5,
                  ),
                if (_shouldShowAnnexure(6, title: 'Annexure VI', subtitle: 'Global Scheme Budget Utilization Statement', desc: 'Allocated budget vs computed scheme financial requirement'))
                  _buildReportCard(
                    title: 'Annexure VI',
                    subtitle: 'Global Scheme Budget Utilization Statement',
                    desc:
                        'Allocated budget vs computed scheme financial requirement and utilization rate %.',
                    icon: Icons.account_balance,
                    annexureNum: 6,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportCard({
    required String title,
    required String subtitle,
    required String desc,
    required IconData icon,
    required int annexureNum,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppTheme.primaryNavy.withValues(alpha: 0.1),
                  child: Icon(icon, color: AppTheme.primaryNavy),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryNavy,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Text(
              desc,
              style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (annexureNum == 7 || annexureNum == 8 || annexureNum == 9 || annexureNum == 10 || annexureNum == 11 || annexureNum == 12)
                  ElevatedButton.icon(
                    onPressed: () => _openOfficialStatementView(annexureNum),
                    icon: const Icon(Icons.account_balance, size: 16),
                    label: const Text('Official Statement View'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E3A8A),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ElevatedButton.icon(
                  onPressed: () => _showReportPreview(annexureNum),
                  icon: const Icon(Icons.visibility, size: 16),
                  label: Text((annexureNum >= 7 && annexureNum <= 12)
                      ? 'Preview Table'
                      : 'View Report'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: (annexureNum >= 7 && annexureNum <= 12)
                        ? Colors.indigo.shade700
                        : AppTheme.primaryNavy,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _exportAnnexureExcel(annexureNum),
                  icon: const Icon(Icons.table_chart, size: 16),
                  label: const Text('Excel (.xlsx)'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _exportAnnexureCsv(annexureNum),
                  icon: const Icon(Icons.download, size: 16),
                  label: const Text('CSV'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  bool _shouldShowAnnexure(
    int num, {
    String? title,
    String? subtitle,
    String? desc,
  }) {
    if (_categoryFilter != 0) {
      if (_categoryFilter > 0 && _categoryFilter != num) return false;
      if (_categoryFilter == -1 && !(num == 3 || num == 10 || num == 11 || num == 12)) return false;
      if (_categoryFilter == -2 && !(num == 4 || num == 7 || num == 8)) return false;
      if (_categoryFilter == -3 && !(num == 5 || num == 9)) return false;
      if (_categoryFilter == -4 && !(num == 1 || num == 2 || num == 6 || num == 13 || num == 14)) return false;
    }

    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase().trim();
      final t = (title ?? '').toLowerCase();
      final s = (subtitle ?? '').toLowerCase();
      final d = (desc ?? '').toLowerCase();
      final n = 'annexure $num annexure-$num'.toLowerCase();
      if (!t.contains(q) && !s.contains(q) && !d.contains(q) && !n.contains(q)) {
        return false;
      }
    }
    return true;
  }

  Widget _buildDropdownContainer({
    required Widget child,
    required Color bgColor,
    required Color borderColor,
  }) {
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: DropdownButtonHideUnderline(
        child: child,
      ),
    );
  }

  Widget _buildParamPill({
    required String label,
    required IconData icon,
    required TextEditingController controller,
    required String suffix,
    required Color primaryColor,
    required Color bgColor,
    required Color borderColor,
    double inputWidth = 36,
  }) {
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 15, color: primaryColor),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: primaryColor,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            width: inputWidth,
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: borderColor),
            ),
            child: TextField(
              controller: controller,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: primaryColor,
              ),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 4),
              ),
            ),
          ),
          if (suffix.isNotEmpty) ...[
            const SizedBox(width: 5),
            Text(
              suffix,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: primaryColor,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBufferWithExceptPill() {
    final hasExclusions = _totalExcludedBooksCount > 0;
    final primaryColor = hasExclusions ? Colors.amber.shade900 : Colors.deepOrange.shade800;
    final bgColor = hasExclusions ? Colors.amber.shade50 : Colors.deepOrange.shade50;
    final borderColor = hasExclusions ? Colors.amber.shade300 : Colors.deepOrange.shade200;

    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.inventory_2_outlined, size: 15, color: primaryColor),
                const SizedBox(width: 6),
                Text(
                  'Buffer',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: primaryColor,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 38,
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: borderColor),
                  ),
                  child: TextField(
                    controller: _schemeBufferController,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 4),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '%',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: primaryColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 1,
            height: 22,
            color: borderColor,
          ),
          InkWell(
            onTap: _showBookBufferExclusionDialog,
            borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: hasExclusions
                    ? Colors.amber.shade200.withValues(alpha: 0.7)
                    : Colors.deepOrange.shade100.withValues(alpha: 0.5),
                borderRadius: const BorderRadius.horizontal(right: Radius.circular(7)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    hasExclusions ? Icons.filter_alt_off : Icons.tune,
                    size: 14,
                    color: primaryColor,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    hasExclusions
                        ? 'Except (${_totalExcludedBooksCount})'
                        : 'Except...',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChip(String label, int filterVal) {
    final isSelected = _categoryFilter == filterVal;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) setState(() => _categoryFilter = filterVal);
      },
      selectedColor: AppTheme.primaryNavy,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: isSelected ? Colors.white : AppTheme.primaryNavy,
      ),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isSelected ? AppTheme.primaryNavy : Colors.grey.shade300,
        ),
      ),
    );
  }

  Future<void> _showBookBufferExclusionDialog() async {
    final dbHelper = DatabaseHelper.instance;
    final db = await dbHelper.database;

    // Fetch all textbooks
    final tbRows = await db.rawQuery('''
      SELECT t.*, cl.name as class_name, cl.display_order
      FROM textbooks t
      JOIN class_levels cl ON t.class_level_id = cl.id
      ORDER BY cl.display_order ASC, t.syllabus ASC, t.code ASC
    ''');

    // Fetch all notebook items
    final nbRows = await db.rawQuery('''
      SELECT ni.*, cl.name as class_name, cl.display_order
      FROM notebook_items ni
      JOIN class_levels cl ON ni.class_level_id = cl.id
      ORDER BY cl.display_order ASC, ni.type ASC, ni.code ASC
    ''');

    final Set<int> tempTbIds = Set<int>.from(_excludedTextbookIds);
    final Set<int> tempNbIds = Set<int>.from(_excludedNotebookIds);
    String searchQuery = '';
    int activeTab = 0; // 0: All, 1: NCERT, 2: Samacheer, 3: Notebooks

    if (!mounted) return;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final query = searchQuery.toLowerCase().trim();

            final filteredTb = tbRows.where((tb) {
              final syllabus = (tb['syllabus'] as String? ?? '').toUpperCase();
              if (activeTab == 1 && syllabus != 'NCERT') return false;
              if (activeTab == 2 && syllabus != 'SAMACHEER') return false;
              if (activeTab == 3) return false;

              if (query.isEmpty) return true;
              final code = (tb['code'] as String? ?? '').toLowerCase();
              final name = (tb['name'] as String? ?? '').toLowerCase();
              final cName = (tb['class_name'] as String? ?? '').toLowerCase();
              final subj = (tb['subject'] as String? ?? '').toLowerCase();
              return code.contains(query) || name.contains(query) || cName.contains(query) || subj.contains(query);
            }).toList();

            final filteredNb = nbRows.where((nb) {
              if (activeTab == 1 || activeTab == 2) return false;

              if (query.isEmpty) return true;
              final code = (nb['code'] as String? ?? '').toLowerCase();
              final name = (nb['name'] as String? ?? '').toLowerCase();
              final cName = (nb['class_name'] as String? ?? '').toLowerCase();
              final type = (nb['type'] as String? ?? '').toLowerCase();
              return code.contains(query) || name.contains(query) || cName.contains(query) || type.contains(query);
            }).toList();

            final totalSelected = tempTbIds.length + tempNbIds.length;

            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Container(
                width: 780,
                height: 650,
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.deepOrange.shade50,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.tune, color: Colors.deepOrange, size: 24),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Scheme Buffer Exclusion Matrix',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryNavy,
                                ),
                              ),
                              Text(
                                'Select books/items to EXCLUDE from the ${_schemeBufferPct.toStringAsFixed(1)}% buffer calculation (Excluded = 0% Buffer).',
                                style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Search & Actions Bar
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 38,
                            child: TextField(
                              onChanged: (v) => setDialogState(() => searchQuery = v),
                              decoration: InputDecoration(
                                hintText: 'Search by book code, title, standard, subject...',
                                hintStyle: const TextStyle(fontSize: 12),
                                prefixIcon: const Icon(Icons.search, size: 18),
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: () {
                            setDialogState(() {
                              for (var tb in filteredTb) {
                                tempTbIds.add(tb['id'] as int);
                              }
                              for (var nb in filteredNb) {
                                tempNbIds.add(nb['id'] as int);
                              }
                            });
                          },
                          icon: const Icon(Icons.select_all, size: 16),
                          label: const Text('Exclude Filtered', style: TextStyle(fontSize: 12)),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: () {
                            setDialogState(() {
                              tempTbIds.clear();
                              tempNbIds.clear();
                            });
                          },
                          icon: const Icon(Icons.clear_all, size: 16),
                          label: const Text('Clear All', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Filter Tabs
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: Text('All Items (${tbRows.length + nbRows.length})'),
                            selected: activeTab == 0,
                            onSelected: (_) => setDialogState(() => activeTab = 0),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            label: Text(
                              'NCERT (${tbRows.where((t) => (t['syllabus'] as String? ?? '').toUpperCase() == 'NCERT').length})',
                            ),
                            selected: activeTab == 1,
                            onSelected: (_) => setDialogState(() => activeTab = 1),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            label: Text(
                              'Samacheer (${tbRows.where((t) => (t['syllabus'] as String? ?? '').toUpperCase() == 'SAMACHEER').length})',
                            ),
                            selected: activeTab == 2,
                            onSelected: (_) => setDialogState(() => activeTab = 2),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            label: Text('Notebooks (${nbRows.length})'),
                            selected: activeTab == 3,
                            onSelected: (_) => setDialogState(() => activeTab = 3),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // List of items
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: ListView(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          children: [
                            if (filteredTb.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                                child: Text(
                                  'TEXTBOOKS (${filteredTb.length})',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.blueGrey.shade700,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              ...filteredTb.map((tb) {
                                final id = tb['id'] as int;
                                final isExcluded = tempTbIds.contains(id);
                                final code = tb['code'] as String? ?? '';
                                final name = tb['name'] as String? ?? '';
                                final cName = tb['class_name'] as String? ?? '';
                                final syllabus = tb['syllabus'] as String? ?? '';
                                final rate = (tb['rate'] as num?)?.toDouble() ?? 0.0;

                                return CheckboxListTile(
                                  dense: true,
                                  value: isExcluded,
                                  onChanged: (v) {
                                    setDialogState(() {
                                      if (v == true) {
                                        tempTbIds.add(id);
                                      } else {
                                        tempTbIds.remove(id);
                                      }
                                    });
                                  },
                                  activeColor: Colors.deepOrange,
                                  title: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: syllabus.toUpperCase() == 'NCERT' ? Colors.indigo.shade50 : Colors.teal.shade50,
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(
                                            color: syllabus.toUpperCase() == 'NCERT' ? Colors.indigo.shade200 : Colors.teal.shade200,
                                          ),
                                        ),
                                        child: Text(
                                          syllabus.toUpperCase(),
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold,
                                            color: syllabus.toUpperCase() == 'NCERT' ? Colors.indigo.shade800 : Colors.teal.shade800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.grey.shade200,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          cName,
                                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '$code - $name',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: isExcluded ? FontWeight.bold : FontWeight.normal,
                                            color: isExcluded ? Colors.deepOrange.shade900 : Colors.black87,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '₹${rate.toStringAsFixed(2)}',
                                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                                      ),
                                      if (isExcluded) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.deepOrange.shade100,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: const Text(
                                            '0% Buffer',
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.deepOrange,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }),
                            ],
                            if (filteredNb.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                                child: Text(
                                  'NOTEBOOK ITEMS (${filteredNb.length})',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.blueGrey.shade700,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              ...filteredNb.map((nb) {
                                final id = nb['id'] as int;
                                final isExcluded = tempNbIds.contains(id);
                                final code = nb['code'] as String? ?? '';
                                final name = nb['name'] as String? ?? '';
                                final cName = nb['class_name'] as String? ?? '';
                                final type = nb['type'] as String? ?? 'Notebook';
                                final rate = (nb['rate'] as num?)?.toDouble() ?? 0.0;

                                return CheckboxListTile(
                                  dense: true,
                                  value: isExcluded,
                                  onChanged: (v) {
                                    setDialogState(() {
                                      if (v == true) {
                                        tempNbIds.add(id);
                                      } else {
                                        tempNbIds.remove(id);
                                      }
                                    });
                                  },
                                  activeColor: Colors.deepOrange,
                                  title: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.purple.shade50,
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: Colors.purple.shade200),
                                        ),
                                        child: Text(
                                          type.toUpperCase(),
                                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.purple.shade800),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.grey.shade200,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          cName,
                                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '$code - $name',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: isExcluded ? FontWeight.bold : FontWeight.normal,
                                            color: isExcluded ? Colors.deepOrange.shade900 : Colors.black87,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '₹${rate.toStringAsFixed(2)}',
                                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                                      ),
                                      if (isExcluded) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.deepOrange.shade100,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: const Text(
                                            '0% Buffer',
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.deepOrange,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }),
                            ],
                            if (filteredTb.isEmpty && filteredNb.isEmpty)
                              const Padding(
                                padding: EdgeInsets.all(32),
                                child: Center(
                                  child: Text('No books or notebook items match your search.'),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Bottom Summary & Actions
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: totalSelected > 0 ? Colors.amber.shade50 : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: totalSelected > 0 ? Colors.amber.shade400 : Colors.grey.shade300,
                            ),
                          ),
                          child: Text(
                            '$totalSelected item(s) excluded from buffer',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: totalSelected > 0 ? Colors.amber.shade900 : Colors.grey.shade700,
                            ),
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: () {
                            setState(() {
                              _excludedTextbookIds = tempTbIds;
                              _excludedNotebookIds = tempNbIds;
                            });
                            Navigator.pop(ctx);
                          },
                          icon: const Icon(Icons.check),
                          label: Text('Apply Exclusions ($totalSelected)'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.deepOrange,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
