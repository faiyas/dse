import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_snackbar.dart';
import '../../core/app_theme.dart';
import '../../models/cloth_material_requirement_model.dart';
import '../../providers/data_mode_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../services/excel_service.dart';
import '../../services/report_service.dart';
import '../../services/statistics_print_service.dart';
import '../../widgets/print_share_statistics_button.dart';
import '../../widgets/horizontal_table_nav_wrapper.dart';

class ClothMaterialRequirementScreen extends StatefulWidget {
  final bool isModal;
  final int? initialAcademicYearId;
  final bool initialIsActual;
  final int? initialUniformSetCount;
  final String? initialSchoolTypeFilter;

  final double? initialBufferPct;

  const ClothMaterialRequirementScreen({
    super.key,
    this.isModal = false,
    this.initialAcademicYearId,
    this.initialIsActual = false,
    this.initialUniformSetCount,
    this.initialBufferPct,
    this.initialSchoolTypeFilter,
  });

  @override
  State<ClothMaterialRequirementScreen> createState() =>
      _ClothMaterialRequirementScreenState();
}

class _ClothMaterialRequirementScreenState
    extends State<ClothMaterialRequirementScreen> {
  final ReportService _reportService = ReportService();
  final ExcelService _excelService = ExcelService();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();

  bool _isLoading = true;
  int? _selectedAyId;
  String _selectedAyName = '';
  List<AcademicYear> _ayList = [];
  ClothMaterialRequirementReportResult? _reportResult;
  String _selectedRegionTab = 'All 4 Regions (Combined)'; // 'Puducherry', 'Karaikal', 'Mahe', 'Yanam', 'All Regions'
  bool _isActualMode = false;
  late int _uniformSetCount;
  double _bufferPct = 3.0;
  TextEditingController? _bufferController;
  late String _schoolTypeFilter;

  TextEditingController get _effectiveBufferController {
    if (_bufferController == null) {
      _bufferPct = widget.initialBufferPct ?? 3.0;
      _bufferController = TextEditingController(
        text: _bufferPct % 1 == 0 ? _bufferPct.toInt().toString() : _bufferPct.toString(),
      );
    }
    return _bufferController!;
  }

  @override
  void initState() {
    super.initState();
    _selectedAyId = widget.initialAcademicYearId;
    _isActualMode = widget.initialIsActual;
    _uniformSetCount = widget.initialUniformSetCount ?? 2;
    _bufferPct = widget.initialBufferPct ?? 3.0;
    _bufferController = TextEditingController(
      text: _bufferPct % 1 == 0 ? _bufferPct.toInt().toString() : _bufferPct.toString(),
    );
    _schoolTypeFilter = widget.initialSchoolTypeFilter ?? 'All School Types';
    _loadData();
  }

  @override
  void dispose() {
    _bufferController?.dispose();
    super.dispose();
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

      final res = await _reportService.generateOfficialClothMaterialRequirementReport(
        targetAy.id,
        uniformSetCount: _uniformSetCount,
        bufferPct: _bufferPct,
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
    try {
      final path = await _excelService.generateOfficialClothMaterialRequirementExcel(
        _reportResult!,
        regionFilter: _selectedRegionTab,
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
      backgroundColor: const Color(0xFFF1F5F9),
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

                        // Regional Switcher Tabs
                        _buildRegionTabs(),
                        const SizedBox(height: 20),

                        // Render Selected Statement or All Statements
                        if (_reportResult != null)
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
              const Text(
                'SCHEME OF FREE SUPPLY OF UNIFORM CLOTH MATERIALS TO STUDENTS',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: Colors.black87,
                ),
              ),
              Text(
                'STATUTORY REGIONAL CLOTH MATERIAL REQUIREMENT STATEMENT • ACADEMIC SESSION: $_selectedAyName • $_uniformSetCount SETS • ${_isActualMode ? "ACTUAL SANCTIONS" : "ESTIMATION PLANNING"}',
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
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedAyId = val);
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

            // Buffer % Input Pill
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
                  const Icon(Icons.archive_outlined, size: 16, color: Color(0xFFD97706)),
                  const SizedBox(width: 6),
                  const Text('Buffer:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87)),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 44,
                    height: 28,
                    child: TextField(
                      controller: _effectiveBufferController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87),
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(vertical: 4),
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFFFFFBEB),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: Color(0xFFF59E0B))),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: Color(0xFFD97706), width: 1.5)),
                      ),
                      onSubmitted: (val) {
                        final parsed = double.tryParse(val.trim()) ?? 0.0;
                        setState(() => _bufferPct = parsed);
                        _loadData();
                      },
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Text('%', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black54)),
                ],
              ),
            ),
          ],
        ),

        // Action Buttons
        Wrap(
          spacing: 8,
          children: [
            PrintShareStatisticsButton(
              onGetPayload: () {
                final stmt = _reportResult != null
                    ? (_reportResult!.getStatement(_selectedRegionTab) ??
                        _reportResult!.regionalStatements.values.first)
                    : null;

                final rows = <List<String>>[];
                if (stmt != null) {
                  for (var r in stmt.allRows) {
                    if (!r.isSectionHeader) {
                      rows.add(r.toFormattedCells(isMeters: true));
                    }
                  }
                }

                return StatisticsPrintPayload(
                  title: 'Statutory Regional Cloth Material Requirement Statement ($_selectedRegionTab)',
                  subtitle: 'Directorate of School Education, Puducherry',
                  academicYearName: _selectedAyName,
                  modeName: _isActualMode ? 'Actual Sanction Mode' : 'Expected Estimation Mode',
                  kpis: [
                    StatisticMetricItem(
                      label: 'Region Scope',
                      value: _selectedRegionTab,
                      subtitle: 'Session: $_selectedAyName',
                    ),
                    const StatisticMetricItem(
                      label: 'Statement Type',
                      value: '17-Column Matrix',
                      subtitle: 'Boys & Girls OEBC / SC Requirements',
                    ),
                  ],
                  tableHeaders: const [
                    'Category / Standard', 'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII',
                    'Total I to VIII', 'LKG', 'UKG', 'Total LKG & UKG', 'IX', 'X', 'XI', 'XII', 'Total IX to XII', 'Grand Total'
                  ],
                  tableRows: rows,
                  notes: 'Official fabric requirement calculations based on statutory meter per student criteria for $_selectedRegionTab.',
                );
              },
            ),
            ElevatedButton.icon(
              onPressed: _exportExcel,
              icon: const Icon(Icons.table_chart, size: 16),
              label: const Text('Export Excel (.xlsx)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E3A8A), // Navy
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

  Widget _buildRegionTabs() {
    final tabs = [
      'All 4 Regions (Combined)',
      'Puducherry',
      'Karaikal',
      'Mahe',
      'Yanam',
      'All 4 Regions (Separate Sheets)',
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: tabs.map((t) {
          final isSelected = _selectedRegionTab == t;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(t),
              selected: isSelected,
              onSelected: (val) {
                if (val) setState(() => _selectedRegionTab = t);
              },
              selectedColor: AppTheme.primaryNavy,
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : AppTheme.primaryNavy,
              ),
              backgroundColor: Colors.grey.shade100,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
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
    if (_reportResult == null) return const SizedBox();

    if (_selectedRegionTab == 'All 4 Regions (Separate Sheets)' ||
        _selectedRegionTab == 'All 4 Regions (Consolidated)') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: _reportResult!.regionalStatements.values.map((stmt) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 36),
            child: _buildSingleRegionalStatement(stmt),
          );
        }).toList(),
      );
    } else if (_selectedRegionTab == 'All 4 Regions (Combined)') {
      return _buildSingleRegionalStatement(_reportResult!.combinedStatement);
    } else {
      final stmt = _reportResult!.getStatement(_selectedRegionTab) ??
          _reportResult!.combinedStatement;
      return _buildSingleRegionalStatement(stmt);
    }
  }

  Widget _buildSingleRegionalStatement(RegionalClothRequirementStatement stmt) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Exact Statement Heading pattern:
        // Requirement of cloth materials in respect of [REGION] region for the year [ACADEMIC YEAR]
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            border: Border.all(color: Colors.black87),
          ),
          child: Text(
            stmt.heading,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
              color: Colors.black,
            ),
          ),
        ),

        // Exact 17-Column Table
        _buildExact17ColumnTable(stmt),
      ],
    );
  }

  Widget _buildExact17ColumnTable(RegionalClothRequirementStatement stmt) {
    const headers = [
      'Standard',
      'I',
      'II',
      'III',
      'IV',
      'V',
      'VI',
      'VII',
      'VIII',
      'Total I to VIII',
      'LKG',
      'UKG',
      'Total LKG & UKG',
      'IX',
      'X',
      'XI',
      'XII',
      'Total',
      'Grand Total',
    ];

    return HorizontalTableNavWrapper(
      title: '19-Column Statement Breakdown (${stmt.regionName})',
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.black87),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Table Header Row
            Container(
              color: const Color(0xFFE2E8F0),
              child: Row(
                children: headers.map((h) {
                  final isLabelCol = h == 'Standard';
                  final isSummaryCol = h == 'Total I to VIII' ||
                      h == 'Total LKG & UKG' ||
                      h == 'Total' ||
                      h == 'Grand Total';

                  return Container(
                    width: isLabelCol ? 220 : (isSummaryCol ? 96 : 72),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    decoration: BoxDecoration(
                      border: Border(
                        right: BorderSide(
                          color: Colors.black87,
                          width: (isSummaryCol || isLabelCol) ? 1.5 : 0.8,
                        ),
                        bottom: const BorderSide(color: Colors.black87, width: 1.5),
                      ),
                    ),
                    child: Text(
                      h,
                      textAlign: isLabelCol ? TextAlign.left : TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),

            // Section 1: BOYS (OEBC)
            _buildSectionBannerRow('BOYS (OEBC)'),
            ...stmt.boysOebcRows.map((r) => _buildDataRow(r)),

            // Section 2: GIRLS (OEBC)
            _buildSectionBannerRow('GIRLS (OEBC)'),
            ...stmt.girlsOebcRows.map((r) => _buildDataRow(r)),

            // Section 3: BOYS (SC)
            _buildSectionBannerRow('BOYS (SC)'),
            ...stmt.boysScRows.map((r) => _buildDataRow(r)),

            // Section 4: Girls (SC)
            _buildSectionBannerRow('Girls (SC)'),
            ...stmt.girlsScRows.map((r) => _buildDataRow(r)),

            // Section 5: Standard wise Student Strength
            _buildSectionBannerRow('Standard wise Student Strength'),
            ...stmt.studentStrengthRows.map((r) => _buildDataRow(r)),

            // Section 6: Stock on Hand Reconciliation & Net Requirement
            if (stmt.stockReconciliationRows.isNotEmpty) ...[
              _buildSectionBannerRow('Stock on Hand Reconciliation & Net Requirement'),
              ...stmt.stockReconciliationRows.map((r) => _buildDataRow(r)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSectionBannerRow(String title) {
    return Container(
      width: 220 + (8 * 75) + 100 + 75 + (4 * 75) + 100 + 100, // Total table width
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFE2E8F0),
        border: Border(
          bottom: const BorderSide(color: Colors.black87, width: 1.0),
          top: const BorderSide(color: Colors.black87, width: 1.0),
        ),
      ),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w900,
          color: Colors.black87,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildDataRow(ClothMaterialRequirementRow r) {
    final isCurrency = r.label.contains('Cost');
    final isMeter = !isCurrency && (
        r.label.contains('material') ||
        r.label.contains('Skirt') ||
        r.label.contains('Chudi') ||
        r.label.contains('Overcoat') ||
        r.label.contains('Mtrs') ||
        r.label.contains('Stock') ||
        r.label.contains('Procurement') ||
        (r.label.contains('Buffer') && r.label.contains('Mtrs'))
    );

    final cells = r.toFormattedCells(isMeters: isMeter, isCurrency: isCurrency);
    final isBeneficiariesOrTotal = r.isSubtotal || r.isGrandTotal || r.label.contains('Buffer Allowance');

    Color? rowBgColor;
    if (r.label.contains('Net Fresh Procurement')) {
      rowBgColor = const Color(0xFFD1FAE5); // Soft emerald highlight
    } else if (r.label.contains('Buffer Allowance')) {
      rowBgColor = const Color(0xFFFFFBEB); // Warm amber tint for buffer
    } else if (r.label.contains('Total Gross Requirement (With Buffer)')) {
      rowBgColor = const Color(0xFFF3E8FF); // Soft lavender for gross with buffer
    } else if (r.label.contains('Stock on Hand')) {
      rowBgColor = const Color(0xFFEFF6FF); // Light blue tint
    } else if (r.isGrandTotal) {
      rowBgColor = const Color(0xFFFEF3C7); // Gold highlight
    } else if (r.isSubtotal) {
      rowBgColor = const Color(0xFFF1F5F9); // Subtle subtotal
    }

    return Container(
      color: rowBgColor ?? Colors.white,
      child: Row(
        children: List.generate(cells.length, (idx) {
          final isLabelCol = idx == 0;
          final isSummaryCol = idx == 9 || idx == 12 || idx == 17 || idx == 18;
          final cellText = cells[idx];

          return Container(
            width: isLabelCol ? 220 : (isSummaryCol ? 96 : 72),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(
                  color: Colors.black87,
                  width: (isSummaryCol || isLabelCol) ? 1.5 : 0.8,
                ),
                bottom: BorderSide(
                  color: Colors.black87,
                  width: r.isGrandTotal ? 1.5 : 0.8,
                ),
              ),
            ),
            child: Text(
              cellText,
              textAlign: isLabelCol ? TextAlign.left : TextAlign.right,
              style: TextStyle(
                fontSize: 11,
                fontWeight: (isBeneficiariesOrTotal || isSummaryCol)
                    ? FontWeight.bold
                    : FontWeight.normal,
                color: Colors.black87,
              ),
            ),
          );
        }),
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
