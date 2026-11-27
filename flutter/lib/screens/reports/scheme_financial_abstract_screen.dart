import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/scheme_financial_abstract_model.dart';
import '../../providers/data_mode_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../services/excel_service.dart';
import '../../services/report_service.dart';
import '../../services/statistics_print_service.dart';
import '../../core/app_theme.dart';
import '../../core/app_snackbar.dart';
import '../../widgets/print_share_statistics_button.dart';

class SchemeFinancialAbstractScreen extends StatefulWidget {
  final bool isModal;
  final bool embedded;
  final SchemeAbstractCategory initialCategory;

  const SchemeFinancialAbstractScreen({
    super.key,
    this.isModal = false,
    this.embedded = false,
    this.initialCategory = SchemeAbstractCategory.samacheerTextbooks,
  });

  @override
  State<SchemeFinancialAbstractScreen> createState() =>
      _SchemeFinancialAbstractScreenState();
}

class _SchemeFinancialAbstractScreenState
    extends State<SchemeFinancialAbstractScreen> {
  final AcademicYearRepository _ayRepo = AcademicYearRepository();
  final ReportService _reportService = ReportService();
  final ExcelService _excelService = ExcelService();

  bool _isLoading = true;
  List<AcademicYear> _ayList = [];
  int? _selectedAyId;
  String _selectedAyName = '';
  late SchemeAbstractCategory _selectedCategory;

  double _discountPct = 20.0;
  final TextEditingController _discountController =
      TextEditingController(text: '20');

  int _roundingUnit = 10000;
  String _schoolTypeFilter = 'All School Types';
  bool _isActualMode = false;

  SchemeFinancialAbstractStatement? _statement;

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
    if (_selectedCategory == SchemeAbstractCategory.exerciseNotebooks ||
        _selectedCategory == SchemeAbstractCategory.cursiveNotebooks) {
      _discountPct = 0.0;
      _discountController.text = '0';
    }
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

  @override
  void dispose() {
    _discountController.dispose();
    super.dispose();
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

      final res = await _reportService.generateSchemeFinancialAbstractReport(
        academicYearId: targetAy.id,
        category: _selectedCategory,
        discountPct: _discountPct,
        roundingUnit: _roundingUnit,
        schoolTypeFilter:
            _schoolTypeFilter != 'All School Types' ? _schoolTypeFilter : '',
        isActual: _isActualMode,
      );

      setState(() {
        _statement = res;
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _exportExcelActive() async {
    if (_statement == null) return;
    try {
      final path = await _excelService.generateSchemeFinancialAbstractExcel(_statement!);
      if (mounted) {
        if (path.isNotEmpty) {
          AppSnackBar.showFileSaved(
            context,
            title: 'Financial Abstract exported to Excel:',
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

  Future<void> _exportExcelAll() async {
    if (_selectedAyId == null) return;
    setState(() => _isLoading = true);

    try {
      final Map<SchemeAbstractCategory, SchemeFinancialAbstractStatement> allStmts = {};
      for (var cat in SchemeAbstractCategory.values) {
        final s = await _reportService.generateSchemeFinancialAbstractReport(
          academicYearId: _selectedAyId!,
          category: cat,
          discountPct: (cat == SchemeAbstractCategory.samacheerTextbooks ||
                  cat == SchemeAbstractCategory.ncertTextbooks)
              ? _discountPct
              : 0.0,
          roundingUnit: _roundingUnit,
          schoolTypeFilter:
              _schoolTypeFilter != 'All School Types' ? _schoolTypeFilter : '',
          isActual: _isActualMode,
        );
        allStmts[cat] = s;
      }

      final path = await _excelService.generateAllSchemeFinancialAbstractsExcel(
        allStmts,
        _selectedAyName,
      );

      setState(() => _isLoading = false);

      if (mounted) {
        if (path.isNotEmpty) {
          AppSnackBar.showFileSaved(
            context,
            title: 'All Categories Master Abstract exported to Excel:',
            filePath: path,
          );
        } else {
          AppSnackBar.showCancelled(context);
        }
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        AppSnackBar.showError(context, 'Export failed: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      if (_isLoading) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: CircularProgressIndicator(),
          ),
        );
      }
      return Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: Colors.grey.shade400),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildGovernmentHeader(),
            const Divider(thickness: 1.5, color: Colors.black87),
            const SizedBox(height: 12),
            _buildControlBar(),
            const SizedBox(height: 16),
            _buildCategoryTabs(),
            const SizedBox(height: 20),
            if (_statement != null)
              _buildStatementsView()
            else
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('No data found for selected session.'),
                ),
              ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                        _buildGovernmentHeader(),
                        const Divider(thickness: 1.5, color: Colors.black87),
                        const SizedBox(height: 12),

                        _buildControlBar(),
                        const SizedBox(height: 16),

                        _buildCategoryTabs(),
                        const SizedBox(height: 20),

                        if (_statement != null)
                          _buildStatementsView()
                        else
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(32),
                              child: Text('No data found for selected session.'),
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
                'SCHEME REGIONAL FINANCIAL ABSTRACT STATEMENT • ${_selectedCategory.title.toUpperCase()}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: Colors.black87,
                ),
              ),
              Text(
                'ACADEMIC SESSION: $_selectedAyName • ${_isActualMode ? "ACTUAL SANCTIONS" : "ESTIMATION PLANNING"}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade700,
                ),
              ),
            ],
          ),
        ),
        if (!widget.embedded && (widget.isModal || Navigator.canPop(context)))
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
        // Left Filters
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // Session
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
                if (val != null) {
                  setState(() => _selectedAyId = val);
                  _loadData();
                }
              },
            ),

            // Discount Input Pill
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.grey.shade400),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.percent, size: 16, color: Color(0xFF2563EB)),
                  const SizedBox(width: 6),
                  const Text('Discount:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87)),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 44,
                    height: 28,
                    child: TextField(
                      controller: _discountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87),
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(vertical: 4),
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFFEFF6FF),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: Color(0xFF3B82F6))),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: Color(0xFF1D4ED8), width: 1.5)),
                      ),
                      onSubmitted: (val) {
                        final parsed = double.tryParse(val.trim()) ?? 0.0;
                        setState(() => _discountPct = parsed);
                        _loadData();
                      },
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Text('%', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black54)),
                ],
              ),
            ),

            // Rounding Unit Selector
            _buildDropdownPill<int>(
              label: 'Rounding Slabs',
              value: _roundingUnit,
              items: const [
                DropdownMenuItem(value: 10000, child: Text('Nearest ₹10,000 (Recommended)')),
                DropdownMenuItem(value: 50000, child: Text('Nearest ₹50,000')),
                DropdownMenuItem(value: 100000, child: Text('Nearest ₹1,00,000 (Lakh)')),
                DropdownMenuItem(value: 1, child: Text('Exact (No Rounding)')),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() => _roundingUnit = val);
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
                final s = _statement;
                final rows = <List<String>>[];
                if (s != null) {
                  for (var r in s.tierRows) {
                    rows.add([
                      r.label,
                      _fmt(r.regionalCosts['Puducherry']?.oebcCost ?? 0),
                      _fmt(r.regionalCosts['Puducherry']?.scCost ?? 0),
                      _fmt(r.regionalCosts['Puducherry']?.total ?? 0),
                      _fmt(r.regionalCosts['Karaikal']?.oebcCost ?? 0),
                      _fmt(r.regionalCosts['Karaikal']?.scCost ?? 0),
                      _fmt(r.regionalCosts['Karaikal']?.total ?? 0),
                      _fmt(r.regionalCosts['Mahe']?.oebcCost ?? 0),
                      _fmt(r.regionalCosts['Mahe']?.scCost ?? 0),
                      _fmt(r.regionalCosts['Mahe']?.total ?? 0),
                      _fmt(r.regionalCosts['Yanam']?.oebcCost ?? 0),
                      _fmt(r.regionalCosts['Yanam']?.scCost ?? 0),
                      _fmt(r.regionalCosts['Yanam']?.total ?? 0),
                      _fmt(r.grandTotal),
                    ]);
                  }
                  // Grand total row
                  final g = s.grandTotalRow;
                  rows.add([
                    g.label,
                    _fmt(g.regionalCosts['Puducherry']?.oebcCost ?? 0),
                    _fmt(g.regionalCosts['Puducherry']?.scCost ?? 0),
                    _fmt(g.regionalCosts['Puducherry']?.total ?? 0),
                    _fmt(g.regionalCosts['Karaikal']?.oebcCost ?? 0),
                    _fmt(g.regionalCosts['Karaikal']?.scCost ?? 0),
                    _fmt(g.regionalCosts['Karaikal']?.total ?? 0),
                    _fmt(g.regionalCosts['Mahe']?.oebcCost ?? 0),
                    _fmt(g.regionalCosts['Mahe']?.scCost ?? 0),
                    _fmt(g.regionalCosts['Mahe']?.total ?? 0),
                    _fmt(g.regionalCosts['Yanam']?.oebcCost ?? 0),
                    _fmt(g.regionalCosts['Yanam']?.scCost ?? 0),
                    _fmt(g.regionalCosts['Yanam']?.total ?? 0),
                    _fmt(g.grandTotal),
                  ]);
                }

                return StatisticsPrintPayload(
                  title: 'Scheme Financial Abstract Statement (${_selectedCategory.title})',
                  subtitle: 'Directorate of School Education, Puducherry',
                  academicYearName: _selectedAyName,
                  modeName: _isActualMode ? 'Actual Sanction Mode' : 'Expected Estimation Mode',
                  kpis: [
                    StatisticMetricItem(
                      label: 'Category',
                      value: _selectedCategory.title,
                      subtitle: 'Academic Year: $_selectedAyName',
                    ),
                    StatisticMetricItem(
                      label: 'Total Net Outlay',
                      value: '₹ ${_fmt(_statement?.grandTotalRow.grandTotal ?? 0)}',
                      subtitle: 'Puducherry, Karaikal, Mahe, Yanam',
                    ),
                  ],
                  tableHeaders: const [
                    'Description',
                    'Puducherry OEBC', 'SC', 'Total',
                    'Karaikal OEBC', 'SC', 'Total',
                    'Mahe OEBC', 'SC', 'Total',
                    'Yanam OEBC', 'SC', 'Total',
                    'Grand Total',
                  ],
                  tableRows: rows,
                  notes: 'Official Directorate financial abstract sanction statement for ${_selectedCategory.title}.',
                );
              },
            ),

            // Export Excel Split Menu
            PopupMenuButton<String>(
              onSelected: (val) {
                if (val == 'active') {
                  _exportExcelActive();
                } else if (val == 'all') {
                  _exportExcelAll();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'active',
                  child: Row(
                    children: [
                      const Icon(Icons.table_chart, size: 16, color: Color(0xFF1E3A8A)),
                      const SizedBox(width: 8),
                      Text('Export ${_selectedCategory.title} (.xlsx)'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'all',
                  child: Row(
                    children: [
                      Icon(Icons.folder_zip, size: 16, color: Color(0xFF047857)),
                      SizedBox(width: 8),
                      Text('Export All 4 Categories (Combined Workbook)'),
                    ],
                  ),
                ),
              ],
              child: ElevatedButton.icon(
                onPressed: null, // PopupMenuButton handles tap
                icon: const Icon(Icons.download, size: 16),
                label: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Export Excel (.xlsx)'),
                    SizedBox(width: 4),
                    Icon(Icons.arrow_drop_down, size: 16),
                  ],
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E3A8A),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFF1E3A8A),
                  disabledForegroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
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
    final categories = SchemeAbstractCategory.values;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: categories.map((c) {
          final isSelected = _selectedCategory == c;
          String iconStr = '📘';
          if (c == SchemeAbstractCategory.ncertTextbooks) iconStr = '📙';
          if (c == SchemeAbstractCategory.vocationalTextbooks) iconStr = '💼';
          if (c == SchemeAbstractCategory.exerciseNotebooks) iconStr = '📓';
          if (c == SchemeAbstractCategory.cursiveNotebooks) iconStr = '✍️';

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              avatar: Text(iconStr, style: const TextStyle(fontSize: 14)),
              label: Text(c.title),
              selected: isSelected,
              onSelected: (val) {
                if (val) {
                  setState(() {
                    _selectedCategory = c;
                    if (c == SchemeAbstractCategory.exerciseNotebooks ||
                        c == SchemeAbstractCategory.cursiveNotebooks ||
                        c == SchemeAbstractCategory.vocationalTextbooks) {
                      _discountPct = 0.0;
                      _discountController.text = '0';
                    } else {
                      _discountPct = 20.0;
                      _discountController.text = '20';
                    }
                  });
                  _loadData();
                }
              },
              selectedColor: AppTheme.primaryNavy,
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : AppTheme.primaryNavy,
              ),
              backgroundColor: Colors.grey.shade100,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
                side: BorderSide(
                  color: isSelected ? AppTheme.primaryNavy : Colors.grey.shade300,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildStatementsView() {
    final s = _statement;
    if (s == null) return const SizedBox();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Table 1 Section Header
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            'TABLE 1: Category & Standard-wise Regional Financial Breakdown (${s.category.title})',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryNavy,
            ),
          ),
        ),
        const SizedBox(height: 8),

        // Table 1 Matrix
        _buildTable1(s),
        const SizedBox(height: 32),

        // Table 2 Section Header
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            'TABLE 2: Inspecting Officer Abstract & Budget Round-off (Rounded to: ${_fmtRoundingLabel(s.roundingUnit)})',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryNavy,
            ),
          ),
        ),
        const SizedBox(height: 8),

        // Table 2 Matrix
        _buildTable2(s),
      ],
    );
  }

  Widget _buildTable1(SchemeFinancialAbstractStatement s) {
    const descWidth = 240.0;
    const numWidth = 100.0;
    const totalNumWidth = 110.0;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: Colors.black87)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Super-headers Row
            Container(
              color: const Color(0xFF0F172A),
              child: Row(
                children: [
                  _headerCell('Description', width: descWidth, isDark: true),
                  _headerCell('Puducherry', width: numWidth * 2 + totalNumWidth, isDark: true),
                  _headerCell('Karaikal', width: numWidth * 2 + totalNumWidth, isDark: true),
                  _headerCell('Mahe', width: numWidth * 2 + totalNumWidth, isDark: true),
                  _headerCell('Yanam', width: numWidth * 2 + totalNumWidth, isDark: true),
                  _headerCell('Grand Total', width: totalNumWidth + 10, isDark: true),
                ],
              ),
            ),

            // Sub-headers Row
            Container(
              color: const Color(0xFFE2E8F0),
              child: Row(
                children: [
                  _subHeaderCell('', width: descWidth),
                  _subHeaderCell('OEBC', width: numWidth),
                  _subHeaderCell('SC', width: numWidth),
                  _subHeaderCell('Total', width: totalNumWidth, isTotal: true),
                  _subHeaderCell('OEBC', width: numWidth),
                  _subHeaderCell('SC', width: numWidth),
                  _subHeaderCell('Total', width: totalNumWidth, isTotal: true),
                  _subHeaderCell('OEBC', width: numWidth),
                  _subHeaderCell('SC', width: numWidth),
                  _subHeaderCell('Total', width: totalNumWidth, isTotal: true),
                  _subHeaderCell('OEBC', width: numWidth),
                  _subHeaderCell('SC', width: numWidth),
                  _subHeaderCell('Total', width: totalNumWidth, isTotal: true),
                  _subHeaderCell('State Total (₹)', width: totalNumWidth + 10, isTotal: true),
                ],
              ),
            ),

            // Tier Rows
            ...s.tierRows.map((r) => _buildTierDataRow(r, descWidth, numWidth, totalNumWidth)),

            // Discount Row
            _buildTierDataRow(s.discountRow, descWidth, numWidth, totalNumWidth, isDiscount: true),

            // Grand Total Row
            _buildTierDataRow(s.grandTotalRow, descWidth, numWidth, totalNumWidth, isGrandTotal: true),
          ],
        ),
      ),
    );
  }

  Widget _buildTierDataRow(
    AbstractCostTierRow r,
    double descWidth,
    double numWidth,
    double totalNumWidth, {
    bool isDiscount = false,
    bool isGrandTotal = false,
  }) {
    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    Color bgColor = Colors.white;
    if (isGrandTotal) bgColor = const Color(0xFFFEF3C7);
    else if (isDiscount) bgColor = const Color(0xFFF1F5F9);

    final textStyle = TextStyle(
      fontSize: 11,
      fontWeight: (isGrandTotal || isDiscount) ? FontWeight.bold : FontWeight.normal,
      color: isDiscount ? Colors.grey.shade800 : Colors.black87,
      fontStyle: isDiscount ? FontStyle.italic : FontStyle.normal,
    );

    return Container(
      color: bgColor,
      child: Row(
        children: [
          Container(
            width: descWidth,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            decoration: const BoxDecoration(border: Border(right: BorderSide(color: Colors.black87, width: 1.2), bottom: BorderSide(color: Colors.black87, width: 0.8))),
            child: Text(r.label, style: textStyle),
          ),
          ...regions.expand((reg) {
            final c = r.regionalCosts[reg] ?? const RegionalCasteCost();
            return [
              _dataCell(_fmt(c.oebcCost), width: numWidth, isBold: isGrandTotal),
              _dataCell(_fmt(c.scCost), width: numWidth, isBold: isGrandTotal),
              _dataCell(_fmt(c.total), width: totalNumWidth, isBold: true, isTotalCol: true),
            ];
          }),
          _dataCell(_fmt(r.grandTotal), width: totalNumWidth + 10, isBold: true, isTotalCol: true),
        ],
      ),
    );
  }

  Widget _buildTable2(SchemeFinancialAbstractStatement s) {
    const slWidth = 50.0;
    const officerWidth = 320.0;
    const numWidth = 110.0;
    const totalNumWidth = 120.0;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: Colors.black87)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Super-headers Row
            Container(
              color: const Color(0xFF1E293B),
              child: Row(
                children: [
                  _headerCell('Sl.No', width: slWidth, isDark: true),
                  _headerCell('Inspecting Officer (Regional Jurisdiction)', width: officerWidth, isDark: true),
                  _headerCell('Actual Computed Cost (₹)', width: numWidth * 2 + totalNumWidth, isDark: true),
                  _headerCell('Rounded to (₹)', width: numWidth * 2 + totalNumWidth, isDark: true),
                ],
              ),
            ),

            // Sub-headers Row
            Container(
              color: const Color(0xFFE2E8F0),
              child: Row(
                children: [
                  _subHeaderCell('', width: slWidth),
                  _subHeaderCell('', width: officerWidth),
                  _subHeaderCell('OEBC', width: numWidth),
                  _subHeaderCell('SC', width: numWidth),
                  _subHeaderCell('Total', width: totalNumWidth, isTotal: true),
                  _subHeaderCell('OEBC', width: numWidth),
                  _subHeaderCell('SC', width: numWidth),
                  _subHeaderCell('Total', width: totalNumWidth, isTotal: true),
                ],
              ),
            ),

            // 4 Inspecting Officer Rows
            ...s.officerRows.map((off) {
              return Container(
                color: Colors.white,
                child: Row(
                  children: [
                    _dataCell('${off.slNo}', width: slWidth, isCenter: true),
                    Container(
                      width: officerWidth,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                      decoration: const BoxDecoration(border: Border(right: BorderSide(color: Colors.black87, width: 1.2), bottom: BorderSide(color: Colors.black87, width: 0.8))),
                      child: Text(off.designation, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.black87)),
                    ),
                    _dataCell(_fmt(off.actualOebc), width: numWidth),
                    _dataCell(_fmt(off.actualSc), width: numWidth),
                    _dataCell(_fmt(off.actualTotal), width: totalNumWidth, isBold: true, isTotalCol: true),
                    _dataCell(_fmt(off.roundedOebc), width: numWidth, isBold: true),
                    _dataCell(_fmt(off.roundedSc), width: numWidth, isBold: true),
                    _dataCell(_fmt(off.roundedTotal), width: totalNumWidth, isBold: true, isTotalCol: true),
                  ],
                ),
              );
            }),

            // Grand Total Row
            Container(
              color: const Color(0xFFFEF3C7),
              child: Row(
                children: [
                  _dataCell('', width: slWidth),
                  Container(
                    width: officerWidth,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                    decoration: const BoxDecoration(border: Border(right: BorderSide(color: Colors.black87, width: 1.2), bottom: BorderSide(color: Colors.black87, width: 1.2))),
                    child: Text(s.officerGrandTotalRow.designation, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF78350F))),
                  ),
                  _dataCell(_fmt(s.officerGrandTotalRow.actualOebc), width: numWidth, isBold: true),
                  _dataCell(_fmt(s.officerGrandTotalRow.actualSc), width: numWidth, isBold: true),
                  _dataCell(_fmt(s.officerGrandTotalRow.actualTotal), width: totalNumWidth, isBold: true, isTotalCol: true),
                  _dataCell(_fmt(s.officerGrandTotalRow.roundedOebc), width: numWidth, isBold: true),
                  _dataCell(_fmt(s.officerGrandTotalRow.roundedSc), width: numWidth, isBold: true),
                  _dataCell(_fmt(s.officerGrandTotalRow.roundedTotal), width: totalNumWidth, isBold: true, isTotalCol: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _headerCell(String text, {required double width, bool isDark = false}) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: const BoxDecoration(border: Border(right: BorderSide(color: Colors.black87, width: 1.2), bottom: BorderSide(color: Colors.black87, width: 1.2))),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87),
      ),
    );
  }

  Widget _subHeaderCell(String text, {required double width, bool isTotal = false}) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      decoration: BoxDecoration(
        color: isTotal ? const Color(0xFFCBD5E1) : const Color(0xFFE2E8F0),
        border: const Border(right: BorderSide(color: Colors.black87, width: 1.0), bottom: BorderSide(color: Colors.black87, width: 1.2)),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey.shade900),
      ),
    );
  }

  Widget _dataCell(
    String text, {
    required double width,
    bool isBold = false,
    bool isTotalCol = false,
    bool isCenter = false,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      decoration: BoxDecoration(
        color: isTotalCol ? const Color(0xFFF8FAFC) : null,
        border: const Border(right: BorderSide(color: Colors.black87, width: 1.0), bottom: BorderSide(color: Colors.black87, width: 0.8)),
      ),
      child: Text(
        text,
        textAlign: isCenter ? TextAlign.center : TextAlign.right,
        style: TextStyle(fontSize: 11, fontWeight: isBold ? FontWeight.bold : FontWeight.normal, color: Colors.black87),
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
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey.shade400),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black54),
          ),
          DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: effectiveValue,
              isDense: true,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
              items: items,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  String _fmt(double n) {
    if (n == 0) return '0.00';
    final parts = n.toStringAsFixed(2).split('.');
    final reg = RegExp(r'(\d+?)(?=(\d\d)+(\d)(?!\d))(\.\d+)?');
    final whole = parts[0].replaceAllMapped(reg, (Match m) => '${m[1]},');
    return '$whole.${parts[1]}';
  }

  String _fmtRoundingLabel(int unit) {
    if (unit == 10000) return 'Nearest ₹10,000';
    if (unit == 50000) return 'Nearest ₹50,000';
    if (unit == 100000) return 'Nearest ₹1,00,000 (Lakh)';
    return 'Exact';
  }
}

