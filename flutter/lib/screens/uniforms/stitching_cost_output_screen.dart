import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../models/stitching_cost_model.dart';
import '../../providers/data_mode_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../services/excel_service.dart';
import '../../services/report_service.dart';
import '../../services/statistics_print_service.dart';
import '../../widgets/print_share_statistics_button.dart';
import '../../widgets/uniform_section_stepper_header.dart';

class StitchingCostOutputScreen extends StatefulWidget {
  final bool isModal;
  final int? initialAcademicYearId;
  final bool initialIsActual;
  final int? initialUniformSetCount;
  final String? initialSchoolTypeFilter;

  const StitchingCostOutputScreen({
    super.key,
    this.isModal = false,
    this.initialAcademicYearId,
    this.initialIsActual = false,
    this.initialUniformSetCount,
    this.initialSchoolTypeFilter,
  });

  @override
  State<StitchingCostOutputScreen> createState() =>
      _StitchingCostOutputScreenState();
}

class _StitchingCostOutputScreenState extends State<StitchingCostOutputScreen> {
  final ReportService _reportService = ReportService();
  final ExcelService _excelService = ExcelService();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();
  final NumberFormat _currencyFmt = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹ ',
    decimalDigits: 0,
  );

  bool _isLoading = true;
  int? _selectedAyId;
  String _selectedAyName = '';
  List<AcademicYear> _ayList = [];
  StitchingCostReportResult? _reportResult;
  bool _isActualMode = false;
  String _selectedCategoryTab = 'SC'; // 'SC', 'OEBC', 'ALL'
  late int _uniformSetCount;
  late String _schoolTypeFilter;

  @override
  void initState() {
    super.initState();
    _selectedAyId = widget.initialAcademicYearId;
    _isActualMode = widget.initialIsActual;
    _uniformSetCount = widget.initialUniformSetCount ?? 2;
    _schoolTypeFilter = widget.initialSchoolTypeFilter ?? 'All School Types';
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provActual = Provider.of<DataModeProvider>(context).isActual;
    if (_isActualMode != provActual) {
      _isActualMode = provActual;
      _loadData();
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final ays = await _ayRepo.getAllAcademicYears();
    _ayList = ays;

    AcademicYear? targetAy;
    if (_selectedAyId != null) {
      targetAy = ays.where((a) => a.id == _selectedAyId).firstOrNull;
    }
    targetAy ??= await _ayRepo.getActiveAcademicYear();
    targetAy ??= ays.isNotEmpty ? ays.first : null;

    if (targetAy != null) {
      _selectedAyId = targetAy.id;
      _selectedAyName = targetAy.name;

      final res = await _reportService.generateOfficialStitchingCostReport(
        targetAy.id,
        uniformSetCount: _uniformSetCount,
        schoolTypeFilter: _schoolTypeFilter != 'All School Types' ? _schoolTypeFilter : null,
        isActual: _isActualMode,
      );

      setState(() {
        _reportResult = res;
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _exportExcel() async {
    if (_reportResult == null) return;
    final path = await _excelService.generateOfficialStitchingCostExcel(
      _reportResult!,
      categoryTab: _selectedCategoryTab,
    );
    if (path.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Official Statement exported to Excel:\n$path'),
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
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!widget.isModal) ...[
                    const UniformSectionStepperHeader(activeTab: AppTab.tailoringCosts),
                    const SizedBox(height: 16),
                  ],

                  // Document Paper Card Container
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                      border: Border.all(color: Colors.grey.shade400),
                    ),
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Government Header & Emblem Row
                        _buildGovernmentHeader(),
                        const Divider(thickness: 1.5, color: Colors.black87),
                        const SizedBox(height: 12),

                        // Action Controls Bar
                        _buildControlBar(),
                        const SizedBox(height: 16),

                        // Category Tab Selector
                        _buildCategoryTabs(),
                        const SizedBox(height: 20),

                        if (_reportResult != null) ...[
                          if (_selectedCategoryTab == 'SC' || _selectedCategoryTab == 'ALL') ...[
                            _buildStatementTable(_reportResult!.scStatement),
                            const SizedBox(height: 32),
                          ],
                          if (_selectedCategoryTab == 'OEBC' || _selectedCategoryTab == 'ALL') ...[
                            _buildStatementTable(_reportResult!.oebcStatement),
                            const SizedBox(height: 32),
                          ],
                          if (_selectedCategoryTab == 'ALL')
                            _buildConsolidatedSanctionCard(),
                        ] else
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(32),
                              child: Text('No data available for selected session.'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildGovernmentHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: AppTheme.primaryNavy, width: 1.5),
          ),
          child: ClipOval(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Image.asset(
                'assets/images/puducherry_govt_logo.png',
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) =>
                    const Icon(Icons.account_balance, color: AppTheme.primaryNavy, size: 28),
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'DIRECTORATE OF SCHOOL EDUCATION, PUDUCHERRY',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.1,
                  color: AppTheme.primaryNavy,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'SCHEME OF FREE SUPPLY OF UNIFORMS & STITCHING CHARGES TO STUDENTS',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: Colors.black87,
                ),
              ),
              Text(
                'EXPENDITURE STATEMENT TOWARDS STITCHING CHARGES • ACADEMIC SESSION: $_selectedAyName • $_uniformSetCount SETS • MODE: ${_isActualMode ? "ACTUAL SANCTION" : "EXPECTED ESTIMATION"}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade700,
                ),
              ),
            ],
          ),
        ),
        if (widget.isModal || Navigator.canPop(context))
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close, color: Colors.black87, size: 24),
            tooltip: 'Close and Return',
          ),
      ],
    );
  }

  Widget _buildControlBar() {
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Left Filters: Session, Sets Multiplier, School Type
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // Session Dropdown
            _buildDropdownPill<int>(
              label: 'Session',
              value: _selectedAyId,
              items: _ayList.map((ay) {
                return DropdownMenuItem<int>(
                  value: ay.id,
                  child: Text(ay.name),
                );
              }).toList(),
              onChanged: (newAyId) {
                if (newAyId != null && newAyId != _selectedAyId) {
                  setState(() {
                    _selectedAyId = newAyId;
                    _selectedAyName = _ayList.firstWhere((a) => a.id == newAyId).name;
                  });
                  _loadData();
                }
              },
            ),

            // Uniform Sets Multiplier
            _buildDropdownPill<int>(
              label: 'Sets',
              value: _uniformSetCount,
              items: const [
                DropdownMenuItem(value: 2, child: Text('2 Uniform Sets')),
                DropdownMenuItem(value: 3, child: Text('3 Uniform Sets')),
                DropdownMenuItem(value: 4, child: Text('4 Uniform Sets')),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() => _uniformSetCount = val);
                  _loadData();
                }
              },
            ),

            // School Type Filter
            _buildDropdownPill<String>(
              label: 'School Type',
              value: _schoolTypeFilter,
              items: const [
                DropdownMenuItem(value: 'All School Types', child: Text('All School Types')),
                DropdownMenuItem(value: 'Government', child: Text('Government Only')),
                DropdownMenuItem(value: 'Aided', child: Text('Aided Only')),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() => _schoolTypeFilter = val);
                  _loadData();
                }
              },
            ),
          ],
        ),

        // Action Buttons
        Wrap(
          spacing: 8,
          children: [
            PrintShareStatisticsButton(
              onGetPayload: () {
                final isAll = _selectedCategoryTab == 'ALL';
                final isSc = _selectedCategoryTab == 'SC';

                final rows = <List<String>>[];
                if (_reportResult != null) {
                  if (isAll || !isSc) {
                    for (var r in _reportResult!.oebcStatement.rows) {
                      if (!r.isSectionHeader) {
                        rows.add([
                          'OEBC',
                          r.item,
                          StatisticsPrintService.formatCurrency(r.rateForTwoSets),
                          r.puducherryStudents.toString(),
                          StatisticsPrintService.formatCurrency(r.puducherryCost),
                          r.karaikalStudents.toString(),
                          StatisticsPrintService.formatCurrency(r.karaikalCost),
                          r.maheStudents.toString(),
                          StatisticsPrintService.formatCurrency(r.maheCost),
                          r.yanamStudents.toString(),
                          StatisticsPrintService.formatCurrency(r.yanamCost),
                          StatisticsPrintService.formatCurrency(r.grandTotalCost),
                        ]);
                      }
                    }
                  }
                  if (isAll || isSc) {
                    for (var r in _reportResult!.scStatement.rows) {
                      if (!r.isSectionHeader) {
                        rows.add([
                          'SC',
                          r.item,
                          StatisticsPrintService.formatCurrency(r.rateForTwoSets),
                          r.puducherryStudents.toString(),
                          StatisticsPrintService.formatCurrency(r.puducherryCost),
                          r.karaikalStudents.toString(),
                          StatisticsPrintService.formatCurrency(r.karaikalCost),
                          r.maheStudents.toString(),
                          StatisticsPrintService.formatCurrency(r.maheCost),
                          r.yanamStudents.toString(),
                          StatisticsPrintService.formatCurrency(r.yanamCost),
                          StatisticsPrintService.formatCurrency(r.grandTotalCost),
                        ]);
                      }
                    }
                  }
                }

                final totalCost = isAll
                    ? _reportResult?.combinedGrandTotal ?? 0.0
                    : (isSc
                        ? _reportResult?.scStatement.rows.where((r) => r.isGrandTotal).firstOrNull?.grandTotalCost ?? 0.0
                        : _reportResult?.oebcStatement.rows.where((r) => r.isGrandTotal).firstOrNull?.grandTotalCost ?? 0.0);

                return StatisticsPrintPayload(
                  title: 'Statutory Stitching Charges Expenditure Statement ($_selectedCategoryTab)',
                  subtitle: 'Directorate of School Education, Puducherry',
                  academicYearName: _selectedAyName,
                  modeName: _isActualMode ? 'Actual Sanction Mode' : 'Expected Estimation Mode',
                  kpis: [
                    StatisticMetricItem(
                      label: 'Total Stitching Expenditure',
                      value: StatisticsPrintService.formatCurrency(totalCost),
                      subtitle: '2 Pairs Statutory Multiplier',
                    ),
                    StatisticMetricItem(
                      label: 'Category Scope',
                      value: _selectedCategoryTab,
                      subtitle: 'Session: $_selectedAyName',
                    ),
                  ],
                  tableHeaders: [
                    'Category',
                    'Item Specification',
                    'Rate / 2 Sets',
                    'Pdy Stud',
                    'Pdy Cost',
                    'Kkl Stud',
                    'Kkl Cost',
                    'Mahe Stud',
                    'Mahe Cost',
                    'Ynm Stud',
                    'Ynm Cost',
                    'Total Cost',
                  ],
                  tableRows: rows,
                  notes: 'Statutory tailoring labor rates per 2 sets for category $_selectedCategoryTab in session $_selectedAyName.',
                );
              },
            ),
            ElevatedButton.icon(
              onPressed: _exportExcel,
              icon: const Icon(Icons.table_chart, size: 16),
              label: const Text('Export Excel (.xlsx)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryNavy,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Recalculate'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.primaryNavy,
                side: BorderSide(color: Colors.grey.shade400),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCategoryTabs() {
    return Row(
      children: [
        _buildTabChip('SC Students Statement', 'SC', Icons.people),
        const SizedBox(width: 8),
        _buildTabChip('OEBC Students Statement', 'OEBC', Icons.groups_outlined),
        const SizedBox(width: 8),
        _buildTabChip('All Categories (Consolidated)', 'ALL', Icons.account_balance),
      ],
    );
  }

  Widget _buildTabChip(String label, String key, IconData icon) {
    final isSelected = _selectedCategoryTab == key;
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 16,
        color: isSelected ? Colors.white : AppTheme.primaryNavy,
      ),
      label: Text(
        label,
        style: TextStyle(
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
          color: isSelected ? Colors.white : Colors.black87,
          fontSize: 12,
        ),
      ),
      selected: isSelected,
      selectedColor: AppTheme.primaryNavy,
      backgroundColor: Colors.white,
      side: BorderSide(
        color: isSelected ? AppTheme.primaryNavy : Colors.grey.shade400,
      ),
      onSelected: (val) {
        if (val) setState(() => _selectedCategoryTab = key);
      },
    );
  }

  Widget _buildStatementTable(StitchingCostStatementData stmt) {
    String fmtNum(num val) {
      if (val == 0) return '0';
      return val.toString();
    }

    String fmtCur(double val) {
      if (val == 0) return '0';
      return _currencyFmt.format(val);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Exact Statutory Statement Title Box
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.black87, width: 1.2),
          ),
          child: Text(
            stmt.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
              color: Colors.black,
            ),
          ),
        ),

        // Multi-level Grid Table using Flutter's native Table widget
        Table(
          border: TableBorder.all(color: Colors.black87, width: 1.0),
          columnWidths: const {
            0: FlexColumnWidth(3.0), // Item
            1: FlexColumnWidth(1.3), // Rate for two sets
            2: FlexColumnWidth(1.1), // Puducherry Students
            3: FlexColumnWidth(1.3), // Puducherry Cost
            4: FlexColumnWidth(1.1), // Karaikal Students
            5: FlexColumnWidth(1.3), // Karaikal Cost
            6: FlexColumnWidth(1.0), // Mahe Students
            7: FlexColumnWidth(1.2), // Mahe Cost
            8: FlexColumnWidth(1.0), // Yanam Students
            9: FlexColumnWidth(1.2), // Yanam Cost
            10: FlexColumnWidth(1.5), // Grand Total (Rs.)
          },
          children: [
            // Row 1: Primary Grouping Headers
            TableRow(
              decoration: BoxDecoration(color: Colors.grey.shade200),
              children: [
                _buildHeaderCell('Item'),
                _buildHeaderCell('Rate for two sets'),
                _buildHeaderCell('Puducherry Region'),
                const SizedBox(),
                _buildHeaderCell('Karaikal Region'),
                const SizedBox(),
                _buildHeaderCell('Mahe Region'),
                const SizedBox(),
                _buildHeaderCell('Yanam Region'),
                const SizedBox(),
                _buildHeaderCell('Grand Total (Rs.)'),
              ],
            ),

            // Row 2: Secondary Metric Headers
            TableRow(
              decoration: BoxDecoration(color: Colors.grey.shade200),
              children: [
                const SizedBox(),
                const SizedBox(),
                _buildSubHeaderCell('No. of Students'),
                _buildSubHeaderCell('Cost (Rs.)'),
                _buildSubHeaderCell('No. of Students'),
                _buildSubHeaderCell('Cost (Rs.)'),
                _buildSubHeaderCell('No. of Students'),
                _buildSubHeaderCell('Cost (Rs.)'),
                _buildSubHeaderCell('No. of Students'),
                _buildSubHeaderCell('Cost (Rs.)'),
                const SizedBox(),
              ],
            ),

            // Data Rows & Banners
            ...stmt.rows.map((r) {
              if (r.isSectionHeader) {
                return TableRow(
                  decoration: BoxDecoration(color: Colors.blueGrey.shade100),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      child: Text(
                        r.item,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: Colors.black87,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(),
                    const SizedBox(),
                    const SizedBox(),
                    const SizedBox(),
                    const SizedBox(),
                    const SizedBox(),
                    const SizedBox(),
                    const SizedBox(),
                    const SizedBox(),
                    const SizedBox(),
                  ],
                );
              } else if (r.isGrandTotal) {
                return TableRow(
                  decoration: const BoxDecoration(color: Color(0xFFFEF3C7)),
                  children: [
                    _buildCell(r.item, isBold: true, align: TextAlign.left),
                    _buildCell('—', align: TextAlign.center, isBold: true),
                    _buildCell(fmtNum(r.puducherryStudents), isBold: true),
                    _buildCell(fmtCur(r.puducherryCost), isBold: true),
                    _buildCell(fmtNum(r.karaikalStudents), isBold: true),
                    _buildCell(fmtCur(r.karaikalCost), isBold: true),
                    _buildCell(fmtNum(r.maheStudents), isBold: true),
                    _buildCell(fmtCur(r.maheCost), isBold: true),
                    _buildCell(fmtNum(r.yanamStudents), isBold: true),
                    _buildCell(fmtCur(r.yanamCost), isBold: true),
                    _buildCell(fmtCur(r.grandTotalCost), isBold: true, isHighlight: true),
                  ],
                );
              } else if (r.isSubtotal) {
                return TableRow(
                  decoration: BoxDecoration(color: Colors.grey.shade100),
                  children: [
                    _buildCell(r.item, isBold: true, align: TextAlign.left),
                    _buildCell('—', align: TextAlign.center, isBold: true),
                    _buildCell(fmtNum(r.puducherryStudents), isBold: true),
                    _buildCell(fmtCur(r.puducherryCost), isBold: true),
                    _buildCell(fmtNum(r.karaikalStudents), isBold: true),
                    _buildCell(fmtCur(r.karaikalCost), isBold: true),
                    _buildCell(fmtNum(r.maheStudents), isBold: true),
                    _buildCell(fmtCur(r.maheCost), isBold: true),
                    _buildCell(fmtNum(r.yanamStudents), isBold: true),
                    _buildCell(fmtCur(r.yanamCost), isBold: true),
                    _buildCell(fmtCur(r.grandTotalCost), isBold: true),
                  ],
                );
              } else {
                return TableRow(
                  children: [
                    _buildCell(r.item, align: TextAlign.left, isBold: false),
                    _buildCell(
                      r.rateForTwoSets > 0 ? r.rateForTwoSets.toStringAsFixed(0) : '—',
                      align: TextAlign.center,
                    ),
                    _buildCell(fmtNum(r.puducherryStudents)),
                    _buildCell(fmtCur(r.puducherryCost)),
                    _buildCell(fmtNum(r.karaikalStudents)),
                    _buildCell(fmtCur(r.karaikalCost)),
                    _buildCell(fmtNum(r.maheStudents)),
                    _buildCell(fmtCur(r.maheCost)),
                    _buildCell(fmtNum(r.yanamStudents)),
                    _buildCell(fmtCur(r.yanamCost)),
                    _buildCell(fmtCur(r.grandTotalCost), isBold: true),
                  ],
                );
              }
            }),
          ],
        ),
      ],
    );
  }

  Widget _buildHeaderCell(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 11.5,
          color: Colors.black87,
        ),
      ),
    );
  }

  Widget _buildSubHeaderCell(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 10.5,
          color: Colors.black87,
        ),
      ),
    );
  }

  Widget _buildCell(
    String text, {
    bool isBold = false,
    bool isHighlight = false,
    TextAlign align = TextAlign.right,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      child: Text(
        text,
        textAlign: align,
        style: TextStyle(
          fontSize: 11,
          fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          color: isHighlight ? const Color(0xFF1E3A8A) : Colors.black87,
        ),
      ),
    );
  }

  Widget _buildConsolidatedSanctionCard() {
    if (_reportResult == null) return const SizedBox();

    final oebcGrandTotal = _reportResult!.oebcStatement.rows
        .where((r) => r.isGrandTotal)
        .fold<double>(0.0, (s, r) => s + r.grandTotalCost);

    final scGrandTotal = _reportResult!.scStatement.rows
        .where((r) => r.isGrandTotal)
        .fold<double>(0.0, (s, r) => s + r.grandTotalCost);

    final combinedTotal = oebcGrandTotal + scGrandTotal;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.black87, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'CONSOLIDATED GOVERNMENT SANCTION SUMMARY (OEBC & SC)',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
              color: AppTheme.primaryNavy,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Total OEBC Stitching Expenditure: ${_currencyFmt.format(oebcGrandTotal)}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              Text(
                'Total SC Stitching Expenditure: ${_currencyFmt.format(scGrandTotal)}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              Text(
                'Combined Grand Total: ${_currencyFmt.format(combinedTotal)}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF1E3A8A),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDropdownPill<T>({
    required String label,
    required T? value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    final effectiveValue = items.any((i) => i.value == value)
        ? value
        : (items.isNotEmpty ? items.first.value : null);

    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.grey.shade400),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Colors.black54,
            ),
          ),
          DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: effectiveValue,
              isDense: true,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryNavy,
              ),
              items: items,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}
