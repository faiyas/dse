import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/app_snackbar.dart';
import '../../core/app_theme.dart';
import '../../models/sanction_report_model.dart';
import '../../providers/data_mode_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../services/excel_service.dart';
import '../../services/report_service.dart';
import '../../services/sanction_report_service.dart';
import '../../services/statistics_print_service.dart';
import '../../widgets/print_share_statistics_button.dart';

class SanctionReportScreen extends StatefulWidget {
  final bool isModal;
  final int? initialAcademicYearId;
  final bool initialIsActual;
  final int? initialUniformSetCount;
  final SanctionSchemeType schemeType;

  const SanctionReportScreen({
    super.key,
    this.isModal = false,
    this.initialAcademicYearId,
    this.initialIsActual = true,
    this.initialUniformSetCount,
    this.schemeType = SanctionSchemeType.uniform,
  });

  @override
  State<SanctionReportScreen> createState() => _SanctionReportScreenState();
}

class _SanctionReportScreenState extends State<SanctionReportScreen> {
  final SanctionReportService _sanctionService = SanctionReportService();
  final ExcelService _excelService = ExcelService();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();

  final NumberFormat _currencyFmt = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹ ',
    decimalDigits: 2,
  );
  final NumberFormat _qtyFmt = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '',
    decimalDigits: 1,
  );

  bool _isLoading = true;
  int? _selectedAyId;
  String _selectedAyName = '';
  List<AcademicYear> _ayList = [];
  SanctionReportResult? _reportResult;

  late int _uniformSetCount;
  bool _isActualMode = true;
  String _selectedCategoryTab = 'OEBC'; // 'OEBC', 'SC', 'ALL'

  @override
  void initState() {
    super.initState();
    _selectedAyId = widget.initialAcademicYearId;
    _isActualMode = widget.initialIsActual;
    _uniformSetCount = widget.initialUniformSetCount ?? 2;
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

      final res = widget.schemeType == SanctionSchemeType.shoesAndBags
          ? await _sanctionService.generateOfficialShoeBagSanctionReport(
              targetAy.id,
              isActual: _isActualMode,
            )
          : await _sanctionService.generateOfficialUniformSanctionReport(
              targetAy.id,
              uniformSetCount: _uniformSetCount,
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
    try {
      final path = await _excelService.generateOfficialSanctionReportExcel(
        _reportResult!,
        categoryTab: _selectedCategoryTab,
      );
      if (mounted) {
        if (path.isNotEmpty) {
          AppSnackBar.showFileSaved(
            context,
            title: 'Official Statement exported to Excel:',
            filePath: path,
          );
        } else {
          AppSnackBar.showCancelled(context);
        }
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, 'Export failed: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9), // Formal slate background
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Official Government Document Container
                  Container(
                    width: double.infinity,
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

                        // Category Switcher Tabs
                        _buildCategoryTabs(),
                        const SizedBox(height: 20),

                        if (_reportResult != null) ...[
                          if (_selectedCategoryTab == 'OEBC' || _selectedCategoryTab == 'ALL') ...[
                            // Statement 1: OEBC Students
                            _buildStatementTable(_reportResult!.oebcStatement1),
                            if (_reportResult!.oebcStatement2.rows.isNotEmpty) ...[
                              const SizedBox(height: 36),
                              // Statement 2: LKG & UKG, IX to XII OEBC Students
                              _buildStatementTable(_reportResult!.oebcStatement2),
                            ],
                            const SizedBox(height: 24),

                            // OEBC Subtotal
                            _buildSubtotalCard(
                              'TOTAL EXPENDITURE SANCTION (OEBC STUDENTS)',
                              _reportResult!.oebcCombinedGrandTotalRow,
                            ),
                            const SizedBox(height: 36),
                          ],

                          if (_selectedCategoryTab == 'SC' || _selectedCategoryTab == 'ALL') ...[
                            // Statement 1: SC Students
                            _buildStatementTable(_reportResult!.statement1),
                            if (_reportResult!.statement2.rows.isNotEmpty) ...[
                              const SizedBox(height: 36),
                              // Statement 2: LKG & UKG, IX to XII std SC Students
                              _buildStatementTable(_reportResult!.statement2),
                            ],
                            const SizedBox(height: 24),

                            // SC Subtotal
                            _buildSubtotalCard(
                              'TOTAL EXPENDITURE SANCTION (SC STUDENTS)',
                              _reportResult!.scCombinedGrandTotalRow,
                            ),
                            const SizedBox(height: 36),
                          ],

                          // Consolidated Grand Total Card
                          _buildConsolidatedGrandTotalCard(),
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
              Text(
                widget.schemeType == SanctionSchemeType.shoesAndBags
                    ? 'SCHEME OF FREE SUPPLY OF SCHOOL SHOES & BAGS • STATUTORY ${_isActualMode ? "EXPENDITURE SANCTION" : "ESTIMATED REQUIREMENT"}'
                    : 'SCHEME OF FREE SUPPLY OF UNIFORMS • STATUTORY ${_isActualMode ? "EXPENDITURE SANCTION" : "ESTIMATED REQUIREMENT"}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: Colors.black87,
                ),
              ),
              Text(
                widget.schemeType == SanctionSchemeType.shoesAndBags
                    ? 'EXPENDITURE SANCTION TOWARDS SUPPLY OF SCHOOL SHOES & BAGS • ACADEMIC SESSION: $_selectedAyName • MODE: ${_isActualMode ? "ACTUAL SANCTION" : "EXPECTED ESTIMATION"}'
                    : 'EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS • ACADEMIC SESSION: $_selectedAyName • $_uniformSetCount SETS • MODE: ${_isActualMode ? "ACTUAL SANCTION" : "EXPECTED ESTIMATION"}',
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
        // Left Filters: Session, Sets Multiplier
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
              onChanged: (val) {
                if (val != null && val != _selectedAyId) {
                  setState(() {
                    _selectedAyId = val;
                    _selectedAyName = _ayList.firstWhere((a) => a.id == val).name;
                  });
                  _loadData();
                }
              },
            ),

            // Uniform Sets Multiplier (Cloth only)
            if (widget.schemeType != SanctionSchemeType.shoesAndBags)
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
          ],
        ),

        // Action Buttons
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PrintShareStatisticsButton(
              onGetPayload: () {
                final activeTab = _selectedCategoryTab;
                final isAll = activeTab == 'ALL';
                final isSc = activeTab == 'SC';
                final titleSuffix = isAll
                    ? 'Consolidated OEBC & SC Statements'
                    : (isSc ? 'SC Category Statements (Statements 1 & 2)' : 'OEBC Category Statement');

                final rows = <List<String>>[];
                if (_reportResult != null) {
                  if (isAll || !isSc) {
                    for (var r in _reportResult!.oebcStatement1.rows) {
                      rows.add([
                        'OEBC (I-VIII)',
                        r.item,
                        StatisticsPrintService.formatCurrency(r.ratePerUnit),
                        r.puducherryReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.puducherryCost),
                        r.karaikalReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.karaikalCost),
                        r.maheReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.maheCost),
                        r.yanamReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.yanamCost),
                        r.totalRequirement.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.totalCost),
                      ]);
                    }
                    for (var r in _reportResult!.oebcStatement2.rows) {
                      rows.add([
                        'OEBC (LKG/UKG/IX-XII)',
                        r.item,
                        StatisticsPrintService.formatCurrency(r.ratePerUnit),
                        r.puducherryReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.puducherryCost),
                        r.karaikalReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.karaikalCost),
                        r.maheReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.maheCost),
                        r.yanamReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.yanamCost),
                        r.totalRequirement.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.totalCost),
                      ]);
                    }
                  }
                  if (isAll || isSc) {
                    for (var r in _reportResult!.statement1.rows) {
                      rows.add([
                        'SC (I-VIII)',
                        r.item,
                        StatisticsPrintService.formatCurrency(r.ratePerUnit),
                        r.puducherryReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.puducherryCost),
                        r.karaikalReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.karaikalCost),
                        r.maheReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.maheCost),
                        r.yanamReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.yanamCost),
                        r.totalRequirement.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.totalCost),
                      ]);
                    }
                    for (var r in _reportResult!.statement2.rows) {
                      rows.add([
                        'SC (LKG/UKG/IX-XII)',
                        r.item,
                        StatisticsPrintService.formatCurrency(r.ratePerUnit),
                        r.puducherryReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.puducherryCost),
                        r.karaikalReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.karaikalCost),
                        r.maheReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.maheCost),
                        r.yanamReq.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.yanamCost),
                        r.totalRequirement.toStringAsFixed(1),
                        StatisticsPrintService.formatCurrency(r.totalCost),
                      ]);
                    }
                  }
                }

                final grandTotRow = isAll
                    ? _reportResult?.allCategoriesCombinedGrandTotalRow
                    : (isSc ? _reportResult?.scCombinedGrandTotalRow : _reportResult?.oebcCombinedGrandTotalRow);

                return StatisticsPrintPayload(
                  title: 'Official Statutory Uniform Sanction Statement ($titleSuffix)',
                  subtitle: 'Directorate of School Education, Puducherry',
                  academicYearName: _selectedAyName,
                  modeName: _isActualMode ? 'Actual Sanction Mode' : 'Expected Estimation Mode',
                  kpis: [
                    StatisticMetricItem(
                      label: 'Total Material Requirement',
                      value: '${(grandTotRow?.totalRequirement ?? 0).toStringAsFixed(1)} Units',
                      subtitle: 'All 4 Regions Consolidated',
                    ),
                    StatisticMetricItem(
                      label: 'Total Sanction Outlay',
                      value: StatisticsPrintService.formatCurrency(grandTotRow?.totalCost ?? 0),
                      subtitle: 'Statutory Approved Rates',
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
                    'Rate / Unit',
                    'Pdy Req',
                    'Pdy Cost',
                    'Kkl Req',
                    'Kkl Cost',
                    'Mahe Req',
                    'Mahe Cost',
                    'Ynm Req',
                    'Ynm Cost',
                    'Total Req',
                    'Total Cost',
                  ],
                  tableRows: rows,
                  grandTotalRow: [
                    'GRAND TOTAL',
                    'All Items Consolidated',
                    '—',
                    (grandTotRow?.puducherryReq ?? 0).toStringAsFixed(1),
                    StatisticsPrintService.formatCurrency(grandTotRow?.puducherryCost ?? 0),
                    (grandTotRow?.karaikalReq ?? 0).toStringAsFixed(1),
                    StatisticsPrintService.formatCurrency(grandTotRow?.karaikalCost ?? 0),
                    (grandTotRow?.maheReq ?? 0).toStringAsFixed(1),
                    StatisticsPrintService.formatCurrency(grandTotRow?.maheCost ?? 0),
                    (grandTotRow?.yanamReq ?? 0).toStringAsFixed(1),
                    StatisticsPrintService.formatCurrency(grandTotRow?.yanamCost ?? 0),
                    (grandTotRow?.totalRequirement ?? 0).toStringAsFixed(1),
                    StatisticsPrintService.formatCurrency(grandTotRow?.totalCost ?? 0),
                  ],
                  notes: 'Calculated as per statutory government rates for uniform cloth and accessories for session $_selectedAyName.',
                );
              },
            ),
            const SizedBox(width: 10),
            ElevatedButton.icon(
              onPressed: _exportExcel,
              icon: const Icon(Icons.table_chart, size: 16),
              label: const Text('Export Excel (.xlsx)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryNavy,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Recalculate'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.black87,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
        _buildTabChip('OEBC Students Statement', 'OEBC', Icons.groups_outlined),
        const SizedBox(width: 8),
        _buildTabChip('SC Students Statements', 'SC', Icons.people),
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

  static const Map<int, TableColumnWidth> _sanctionTableColumnWidths = {
    0: FixedColumnWidth(230), // Item
    1: FixedColumnWidth(75),  // Rate per metre (Rs.)
    2: FixedColumnWidth(85),  // Puducherry Req
    3: FixedColumnWidth(85),  // Puducherry Stock
    4: FixedColumnWidth(85),  // Puducherry Net Req
    5: FixedColumnWidth(95),  // Puducherry Cost
    6: FixedColumnWidth(85),  // Karaikal Req
    7: FixedColumnWidth(85),  // Karaikal Stock
    8: FixedColumnWidth(85),  // Karaikal Net Req
    9: FixedColumnWidth(95),  // Karaikal Cost
    10: FixedColumnWidth(80), // Mahe Req
    11: FixedColumnWidth(80), // Mahe Stock
    12: FixedColumnWidth(80), // Mahe Net Req
    13: FixedColumnWidth(90), // Mahe Cost
    14: FixedColumnWidth(80), // Yanam Req
    15: FixedColumnWidth(80), // Yanam Stock
    16: FixedColumnWidth(80), // Yanam Net Req
    17: FixedColumnWidth(90), // Yanam Cost
    18: FixedColumnWidth(95), // Total Requirement
    19: FixedColumnWidth(85), // Total Stock
    20: FixedColumnWidth(95), // Total Net Requirement
    21: FixedColumnWidth(110),// Total cost (Rs.)
  };

  Widget _buildStatementTable(SanctionStatementData stmt) {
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
            stmt.heading,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
              color: Colors.black,
            ),
          ),
        ),

        // Multi-level Grid Table with Horizontal Scroll
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: 2050,
            child: Table(
              border: TableBorder.all(color: Colors.black87, width: 1.0),
              columnWidths: _sanctionTableColumnWidths,
              children: [
                // Row 1: Primary Grouping Headers
                TableRow(
                  decoration: BoxDecoration(color: Colors.grey.shade200),
                  children: [
                    _buildHeaderCell('Item'),
                    _buildHeaderCell(widget.schemeType == SanctionSchemeType.shoesAndBags ? 'Rate (Rs.)' : 'Rate per metre (Rs.)'),
                    _buildHeaderCell('Puducherry Region'),
                    const SizedBox(),
                    const SizedBox(),
                    const SizedBox(),
                    _buildHeaderCell('Karaikal Region'),
                    const SizedBox(),
                    const SizedBox(),
                    const SizedBox(),
                    _buildHeaderCell('Mahe Region'),
                    const SizedBox(),
                    const SizedBox(),
                    const SizedBox(),
                    _buildHeaderCell('Yanam Region'),
                    const SizedBox(),
                    const SizedBox(),
                    const SizedBox(),
                    _buildHeaderCell('Total Requirement'),
                    const SizedBox(),
                    const SizedBox(),
                    _buildHeaderCell('Total cost (Rs.)'),
                  ],
                ),

                // Row 2: Secondary Metric Headers (Actual, Stock on hand, Net, Cost)
                TableRow(
                  decoration: BoxDecoration(color: Colors.grey.shade200),
                  children: [
                    const SizedBox(), // Under Item
                    const SizedBox(), // Under Rate
                    _buildSubHeaderCell('Actual requirement'),
                    _buildSubHeaderCell('Stock on hand'),
                    _buildSubHeaderCell('Net requirement'),
                    _buildSubHeaderCell('Cost (Rs.)'),
                    _buildSubHeaderCell('Actual requirement'),
                    _buildSubHeaderCell('Stock on hand'),
                    _buildSubHeaderCell('Net requirement'),
                    _buildSubHeaderCell('Cost (Rs.)'),
                    _buildSubHeaderCell('Actual requirement'),
                    _buildSubHeaderCell('Stock on hand'),
                    _buildSubHeaderCell('Net requirement'),
                    _buildSubHeaderCell('Cost (Rs.)'),
                    _buildSubHeaderCell('Actual requirement'),
                    _buildSubHeaderCell('Stock on hand'),
                    _buildSubHeaderCell('Net requirement'),
                    _buildSubHeaderCell('Cost (Rs.)'),
                    _buildSubHeaderCell('Actual requirement'),
                    _buildSubHeaderCell('Stock on hand'),
                    _buildSubHeaderCell('Net requirement'),
                    const SizedBox(), // Under Total cost (Rs.)
                  ],
                ),

                // Data Rows
                ...stmt.rows.map((row) => _buildDataRow(row)),

                // Statement Total Row
                _buildTotalRow(stmt.totalRow),
              ],
            ),
          ),
        ),
      ],
    );
  }

  TableRow _buildDataRow(SanctionItemRow row) {
    return TableRow(
      children: [
        _buildCell(row.item, align: TextAlign.left, isBold: true),
        _buildCell(
          row.ratePerUnit > 0 ? row.ratePerUnit.toStringAsFixed(2) : '—',
          align: TextAlign.center,
        ),
        _buildCell(_formatQty(row.puducherryReq)),
        _buildCell(_formatQty(row.puducherryStock)),
        _buildCell(_formatQty(row.puducherryNetReq)),
        _buildCell(_formatCost(row.puducherryCost)),

        _buildCell(_formatQty(row.karaikalReq)),
        _buildCell(_formatQty(row.karaikalStock)),
        _buildCell(_formatQty(row.karaikalNetReq)),
        _buildCell(_formatCost(row.karaikalCost)),

        _buildCell(_formatQty(row.maheReq)),
        _buildCell(_formatQty(row.maheStock)),
        _buildCell(_formatQty(row.maheNetReq)),
        _buildCell(_formatCost(row.maheCost)),

        _buildCell(_formatQty(row.yanamReq)),
        _buildCell(_formatQty(row.yanamStock)),
        _buildCell(_formatQty(row.yanamNetReq)),
        _buildCell(_formatCost(row.yanamCost)),

        _buildCell(_formatQty(row.totalRequirement), isBold: true),
        _buildCell(_formatQty(row.totalStock), isBold: true),
        _buildCell(_formatQty(row.totalNetRequirement), isBold: true),
        _buildCell(_formatCost(row.totalCost), isBold: true),
      ],
    );
  }

  TableRow _buildTotalRow(SanctionItemRow row) {
    Color bg = Colors.grey.shade100;
    if (row.isBufferRow) {
      bg = const Color(0xFFFEF3C7);
    } else if (row.isGrossSanctionRow) {
      bg = const Color(0xFFD1FAE5);
    }

    return TableRow(
      decoration: BoxDecoration(color: bg),
      children: [
        _buildCell(row.item, align: TextAlign.left, isBold: true),
        _buildCell('—', align: TextAlign.center, isBold: true),
        _buildCell(_formatQty(row.puducherryReq), isBold: true),
        _buildCell(_formatQty(row.puducherryStock), isBold: true),
        _buildCell(_formatQty(row.puducherryNetReq), isBold: true),
        _buildCell(_formatCost(row.puducherryCost), isBold: true),

        _buildCell(_formatQty(row.karaikalReq), isBold: true),
        _buildCell(_formatQty(row.karaikalStock), isBold: true),
        _buildCell(_formatQty(row.karaikalNetReq), isBold: true),
        _buildCell(_formatCost(row.karaikalCost), isBold: true),

        _buildCell(_formatQty(row.maheReq), isBold: true),
        _buildCell(_formatQty(row.maheStock), isBold: true),
        _buildCell(_formatQty(row.maheNetReq), isBold: true),
        _buildCell(_formatCost(row.maheCost), isBold: true),

        _buildCell(_formatQty(row.yanamReq), isBold: true),
        _buildCell(_formatQty(row.yanamStock), isBold: true),
        _buildCell(_formatQty(row.yanamNetReq), isBold: true),
        _buildCell(_formatCost(row.yanamCost), isBold: true),

        _buildCell(_formatQty(row.totalRequirement), isBold: true),
        _buildCell(_formatQty(row.totalStock), isBold: true),
        _buildCell(_formatQty(row.totalNetRequirement), isBold: true),
        _buildCell(_formatCost(row.totalCost), isBold: true),
      ],
    );
  }

  Widget _buildSubtotalCard(String title, SanctionItemRow row) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.black87, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            color: Colors.blueGrey.shade800,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.6,
                color: Colors.white,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: 2050,
              child: Table(
                border: TableBorder.all(color: Colors.black87, width: 1.0),
                columnWidths: _sanctionTableColumnWidths,
                children: [
                  _buildTotalRow(row),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConsolidatedGrandTotalCard() {
    final cgt = _reportResult!.allCategoriesCombinedGrandTotalRow;
    final buf = _reportResult!.bufferRow;
    final gross = _reportResult!.grossSanctionRow;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.black87, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            color: Colors.black87,
            child: const Text(
              'COMBINED GRAND TOTAL OF ALL STANDARDS & CATEGORIES (OEBC + SC STUDENTS)',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.6,
                color: Colors.white,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: 2050,
              child: Table(
                border: TableBorder.all(color: Colors.black87, width: 1.0),
                columnWidths: _sanctionTableColumnWidths,
                children: [
                  _buildTotalRow(cgt),
                  if (buf != null) _buildTotalRow(buf),
                  if (gross != null) _buildTotalRow(gross),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Global Cloth Budget Allocation: ${_currencyFmt.format(_reportResult!.allocatedBudget)}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Head of Account: 2202-General Education-01-Elementary Education-106(02) Free Supply',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Total Sanction Requirement: ${_currencyFmt.format(_reportResult!.totalSanctionCost)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Budget Balance: ${_currencyFmt.format(_reportResult!.budgetBalance)}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: _reportResult!.budgetBalance >= 0
                            ? AppTheme.successGreen
                            : Colors.red.shade700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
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
          fontSize: 11,
          color: Colors.black87,
        ),
      ),
    );
  }

  Widget _buildSubHeaderCell(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 10,
          color: Colors.black87,
        ),
      ),
    );
  }

  Widget _buildCell(
    String text, {
    TextAlign align = TextAlign.right,
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Text(
        text,
        textAlign: align,
        style: TextStyle(
          fontSize: 11,
          fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          color: Colors.black87,
        ),
      ),
    );
  }

  String _formatQty(double val) {
    if (val == 0) return '0';
    return _qtyFmt.format(val).trim();
  }

  String _formatCost(double val) {
    if (val == 0) return '0.00';
    return _currencyFmt.format(val).replaceAll('₹ ', '').trim();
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
