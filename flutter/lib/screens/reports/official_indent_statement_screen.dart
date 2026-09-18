import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/data_mode_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../repositories/notebook_repository.dart';
import '../../repositories/textbook_repository.dart';
import '../../services/report_service.dart';
import '../../services/statistics_print_service.dart';
import '../../widgets/horizontal_table_nav_wrapper.dart';
import '../../widgets/print_share_statistics_button.dart';

enum IndentStatementType { ncert, samacheer, notebook }

class OfficialIndentStatementScreen extends StatefulWidget {
  final IndentStatementType type;
  final bool isModal;
  final int? initialAcademicYearId;
  final String? initialCommunity;
  final double? initialBufferPct;
  final double? initialBookDiscountPct;
  final String? initialStandardRange;
  final String? initialSchoolTypeFilter;
  final Set<int>? initialExcludedBookIds;
  final bool initialIsActual;

  const OfficialIndentStatementScreen({
    super.key,
    required this.type,
    this.isModal = false,
    this.initialAcademicYearId,
    this.initialCommunity,
    this.initialBufferPct,
    this.initialBookDiscountPct,
    this.initialStandardRange,
    this.initialSchoolTypeFilter,
    this.initialExcludedBookIds,
    this.initialIsActual = false,
  });

  @override
  State<OfficialIndentStatementScreen> createState() =>
      _OfficialIndentStatementScreenState();
}

class _OfficialIndentStatementScreenState
    extends State<OfficialIndentStatementScreen> {
  final ReportService _reportService = ReportService();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();
  final TextbookRepository _tbRepo = TextbookRepository();
  final NotebookRepository _nbRepo = NotebookRepository();

  final NumberFormat _currencyFmt = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹ ',
    decimalDigits: 0,
  );
  final NumberFormat _numFmt = NumberFormat('#,##,###');

  bool _isLoading = true;
  int? _selectedAyId;
  String _selectedAyName = '';
  List<AcademicYear> _ayList = [];
  bool _isActualMode = false;

  // Filter state
  late String _community;
  late double _bufferPct;
  late double _discountPct;
  late String _standardRange;
  late String _schoolTypeFilter;
  late Set<int> _excludedBookIds;
  String _selectedRegionTab = 'All 4 Regions (Consolidated)';
  Map<String, double> _regionBufferPcts = {
    'Puducherry': 3.0,
    'Karaikal': 3.0,
    'Mahe': 3.0,
    'Yanam': 3.0,
  };

  // Report Data
  AnnexureReportData? _reportData;
  List<dynamic> _allCatalogItems = [];

  // Computed KPIs
  int _totalCopies = 0;
  double _totalBudget = 0.0;
  int _totalBufferCopies = 0;
  int _activeTitlesCount = 0;

  late final TextEditingController _bufferController;
  late final TextEditingController _discountController;

  @override
  void initState() {
    super.initState();
    _selectedAyId = widget.initialAcademicYearId;
    _isActualMode = widget.initialIsActual;
    _community = widget.initialCommunity ?? 'TOTAL';
    _bufferPct = widget.initialBufferPct ?? 3.0;
    _discountPct = widget.type == IndentStatementType.notebook ? 0.0 : (widget.initialBookDiscountPct ?? 0.0);
    _standardRange = widget.initialStandardRange ?? 'All Standards';
    _schoolTypeFilter = widget.initialSchoolTypeFilter ?? 'All School Types';
    _excludedBookIds = widget.initialExcludedBookIds != null
        ? Set.from(widget.initialExcludedBookIds!)
        : {};
    _regionBufferPcts = {
      'Puducherry': _bufferPct,
      'Karaikal': _bufferPct,
      'Mahe': _bufferPct,
      'Yanam': _bufferPct,
    };

    _bufferController = TextEditingController(
      text: _bufferPct % 1 == 0 ? _bufferPct.toInt().toString() : _bufferPct.toString(),
    );
    _discountController = TextEditingController(
      text: _discountPct % 1 == 0 ? _discountPct.toInt().toString() : _discountPct.toString(),
    );

    _loadData();
  }

  @override
  void dispose() {
    _bufferController.dispose();
    _discountController.dispose();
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

  String get _screenTitle {
    switch (widget.type) {
      case IndentStatementType.ncert:
        return 'NCERT TEXTBOOK REGIONAL INDENT STATEMENT';
      case IndentStatementType.samacheer:
        return 'SAMACHEER KALVI TEXTBOOK REGIONAL INDENT STATEMENT';
      case IndentStatementType.notebook:
        return 'STATUTORY NOTEBOOK REQUIREMENT & INDENT STATEMENT';
    }
  }

  String get _schemeSubheading {
    switch (widget.type) {
      case IndentStatementType.ncert:
        return 'SCHEME OF FREE SUPPLY OF NCERT TEXTBOOKS TO STUDENTS';
      case IndentStatementType.samacheer:
        return 'SCHEME OF FREE SUPPLY OF SAMACHEER KALVI TEXTBOOKS TO STUDENTS';
      case IndentStatementType.notebook:
        return 'SCHEME OF FREE SUPPLY OF EXERCISE & CURSIVE NOTEBOOKS TO STUDENTS';
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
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

        AnnexureReportData data;
        if (widget.type == IndentStatementType.ncert) {
          data = await _reportService.generateRegionalTextbookRequirementReport(
            academicYearId: targetAy.id,
            syllabus: 'NCERT',
            community: _community,
            additionalBufferPct: _bufferPct,
            bookDiscountPct: _discountPct,
            standardRange: _standardRange,
            schoolTypeFilter: _schoolTypeFilter,
            excludedBookIds: _excludedBookIds,
            regionBufferPcts: _regionBufferPcts,
            isActual: _isActualMode,
          );
          _allCatalogItems = await _tbRepo.getTextbooks(syllabusFilter: 'NCERT');
        } else if (widget.type == IndentStatementType.samacheer) {
          data = await _reportService.generateRegionalTextbookRequirementReport(
            academicYearId: targetAy.id,
            syllabus: 'Samacheer',
            community: _community,
            additionalBufferPct: _bufferPct,
            bookDiscountPct: _discountPct,
            standardRange: _standardRange,
            schoolTypeFilter: _schoolTypeFilter,
            excludedBookIds: _excludedBookIds,
            regionBufferPcts: _regionBufferPcts,
            isActual: _isActualMode,
          );
          _allCatalogItems = await _tbRepo.getTextbooks(syllabusFilter: 'Samacheer');
        } else {
          data = await _reportService.generateRegionalNotebookRequirementReport(
            academicYearId: targetAy.id,
            notebookType: 'ALL',
            community: _community,
            additionalBufferPct: _bufferPct,
            standardRange: _standardRange,
            schoolTypeFilter: _schoolTypeFilter,
            excludedNotebookIds: _excludedBookIds,
            regionBufferPcts: _regionBufferPcts,
            isActual: _isActualMode,
          );
          _allCatalogItems = await _nbRepo.getNotebookItems();
        }

        _calculateKPIs(data);

        setState(() {
          _reportData = data;
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  void _calculateKPIs(AnnexureReportData data) {
    int totalCopies = 0;
    double totalBudget = 0.0;
    int totalBufferCopies = 0;
    int activeTitles = 0;

    for (var r in data.rows) {
      final firstCell = r.cells.isNotEmpty ? r.cells.first : '';
      if (firstCell.toLowerCase().contains('total') || firstCell.toLowerCase().contains('grand')) {
        // Consolidated total copies at index 28, cost at index 29
        if (r.cells.length >= 30) {
          totalCopies = int.tryParse(r.cells[28].replaceAll(',', '')) ?? totalCopies;
          totalBudget = double.tryParse(r.cells[29].replaceAll(',', '')) ?? totalBudget;
        }
      } else {
        activeTitles++;
        // Sum additional buffer copies for Puducherry (7), Karaikal (13), Mahe (19), Yanam (25)
        if (r.cells.length >= 30) {
          final pBuf = int.tryParse(r.cells[7].replaceAll(',', '')) ?? 0;
          final kBuf = int.tryParse(r.cells[13].replaceAll(',', '')) ?? 0;
          final mBuf = int.tryParse(r.cells[19].replaceAll(',', '')) ?? 0;
          final yBuf = int.tryParse(r.cells[25].replaceAll(',', '')) ?? 0;
          totalBufferCopies += (pBuf + kBuf + mBuf + yBuf);
        }
      }
    }

    _totalCopies = totalCopies;
    _totalBudget = totalBudget;
    _totalBufferCopies = totalBufferCopies;
    _activeTitlesCount = activeTitles;
  }

  Future<void> _exportExcel() async {
    if (_reportData == null) return;
    final path = await _reportService.exportReportToExcel(_getScopedReportData());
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
    }
  }

  void _showBufferExclusionDialog() {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.rule, color: AppTheme.primaryNavy),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Book-Level Buffer Exclusions ("Except...")',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
              if (_excludedBookIds.isNotEmpty)
                TextButton(
                  onPressed: () {
                    setModalState(() => _excludedBookIds.clear());
                  },
                  child: const Text('Reset All'),
                ),
            ],
          ),
          content: SizedBox(
            width: 540,
            height: 400,
            child: _allCatalogItems.isEmpty
                ? const Center(child: Text('No catalog items available.'))
                : ListView.separated(
                    itemCount: _allCatalogItems.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                      final item = _allCatalogItems[idx];
                      final id = item.id as int;
                      final name = item.name as String;
                      final code = item.code as String;
                      final isSelected = _excludedBookIds.contains(id);

                      return CheckboxListTile(
                        value: isSelected,
                        dense: true,
                        title: Text(
                          '$name ($code)',
                          style: TextStyle(
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            color: isSelected ? Colors.red.shade800 : Colors.black87,
                          ),
                        ),
                        subtitle: Text(
                          isSelected ? 'Excluded from additional buffer %' : 'Buffer % applied normally',
                          style: TextStyle(
                            fontSize: 11,
                            color: isSelected ? Colors.red.shade600 : AppTheme.textMuted,
                          ),
                        ),
                        onChanged: (val) {
                          setModalState(() {
                            if (val == true) {
                              _excludedBookIds.add(id);
                            } else {
                              _excludedBookIds.remove(id);
                            }
                          });
                        },
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _loadData();
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryNavy),
              child: const Text('Apply & Recalculate'),
            ),
          ],
        ),
      ),
    );
  }

  void _showRegionBufferDialog() {
    final pCtrl = TextEditingController(text: _regionBufferPcts['Puducherry']?.toString() ?? '3.0');
    final kCtrl = TextEditingController(text: _regionBufferPcts['Karaikal']?.toString() ?? '3.0');
    final mCtrl = TextEditingController(text: _regionBufferPcts['Mahe']?.toString() ?? '3.0');
    final yCtrl = TextEditingController(text: _regionBufferPcts['Yanam']?.toString() ?? '3.0');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.tune, color: AppTheme.primaryNavy),
            SizedBox(width: 8),
            Text('Region-Wise Buffer Percentage (%)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Configure specific buffer addition percentages for each region independently:',
                style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: pCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Puducherry %', suffixText: '%'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: kCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Karaikal %', suffixText: '%'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: mCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Mahe %', suffixText: '%'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: yCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Yanam %', suffixText: '%'),
                    ),
                  ),
                ],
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
            onPressed: () {
              final p = double.tryParse(pCtrl.text.trim()) ?? 3.0;
              final k = double.tryParse(kCtrl.text.trim()) ?? 3.0;
              final m = double.tryParse(mCtrl.text.trim()) ?? 3.0;
              final y = double.tryParse(yCtrl.text.trim()) ?? 3.0;
              setState(() {
                _regionBufferPcts = {
                  'Puducherry': p,
                  'Karaikal': k,
                  'Mahe': m,
                  'Yanam': y,
                };
              });
              Navigator.pop(ctx);
              _loadData();
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryNavy),
            child: const Text('Apply Region Buffers'),
          ),
        ],
      ),
    );
  }

  AnnexureReportData _getScopedReportData() {
    if (_reportData == null) {
      return AnnexureReportData(
        title: _screenTitle,
        code: 'STATUTORY_INDENT',
        headers: [],
        rows: [],
      );
    }

    if (_selectedRegionTab == 'All 4 Regions (Consolidated)') {
      return _reportData!;
    }

    // Filter columns for specific region
    // Indices in full 30-col table:
    // Base: 0: Std, 1: Code, 2: Title, 3: Rate
    // Puducherry: 4: Actual, 5: Stock, 6: Net, 7: Addl, 8: Total, 9: Cost
    // Karaikal: 10: Actual, 11: Stock, 12: Net, 13: Addl, 14: Total, 15: Cost
    // Mahe: 16: Actual, 17: Stock, 18: Net, 19: Addl, 20: Total, 21: Cost
    // Yanam: 22: Actual, 23: Stock, 24: Net, 25: Addl, 26: Total, 27: Cost
    int startIndex = 4;
    if (_selectedRegionTab == 'Karaikal') startIndex = 10;
    if (_selectedRegionTab == 'Mahe') startIndex = 16;
    if (_selectedRegionTab == 'Yanam') startIndex = 22;

    final scopedHeaders = [
      _reportData!.headers[0],
      _reportData!.headers[1],
      _reportData!.headers[2],
      _reportData!.headers[3],
      '$_selectedRegionTab Actual Req.',
      '$_selectedRegionTab Stock',
      '$_selectedRegionTab Net Req.',
      '$_selectedRegionTab Addl. Buffer (${_bufferPct.toStringAsFixed(1)}%)',
      '$_selectedRegionTab Total Copies',
      '$_selectedRegionTab Total Cost (₹)',
    ];

    final scopedRows = _reportData!.rows.map((r) {
      if (r.cells.length < 30) return r;
      return AnnexureRowData([
        r.cells[0],
        r.cells[1],
        r.cells[2],
        r.cells[3],
        r.cells[startIndex],
        r.cells[startIndex + 1],
        r.cells[startIndex + 2],
        r.cells[startIndex + 3],
        r.cells[startIndex + 4],
        r.cells[startIndex + 5],
      ]);
    }).toList();

    return AnnexureReportData(
      title: '${_reportData!.title} - $_selectedRegionTab',
      code: _reportData!.code,
      headers: scopedHeaders,
      rows: scopedRows,
    );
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
                  _buildHeader(),
                  const SizedBox(height: 16),
                  _buildControlBar(),
                  const SizedBox(height: 16),
                  _buildRegionTabs(),
                  const SizedBox(height: 12),
                  _buildStatementTable(),
                ],
              ),
            ),
    );
  }

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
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
                'DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.1,
                  color: AppTheme.primaryNavy,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _schemeSubheading,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: Colors.black87,
                ),
              ),
              Text(
                '$_screenTitle • ACADEMIC SESSION: $_selectedAyName • MODE: ${_isActualMode ? "ACTUAL SANCTION" : "EXPECTED ESTIMATION"}',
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          // Left Controls: Academic Year, Community, Buffer %, Standards
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Academic Year
              _buildDropdownPill<int>(
                label: 'Session',
                value: _selectedAyId,
                items: _ayList.map((ay) => DropdownMenuItem(value: ay.id, child: Text(ay.name))).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedAyId = val);
                    _loadData();
                  }
                },
              ),

              // Community Filter
              _buildDropdownPill<String>(
                label: 'Community',
                value: _community,
                items: const [
                  DropdownMenuItem(value: 'TOTAL', child: Text('All Categories (TOTAL)')),
                  DropdownMenuItem(value: 'OEBC', child: Text('OEBC Students')),
                  DropdownMenuItem(value: 'SC', child: Text('SC Students')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _community = val);
                    _loadData();
                  }
                },
              ),

              // Buffer % Type Box (Applicable to Textbooks & Notebooks)
              _buildNumberInputPill(
                label: 'Buffer %',
                controller: _bufferController,
                onSubmitted: (val) {
                  setState(() => _bufferPct = val);
                  _loadData();
                },
              ),

              // Discount % Type Box (Applicable ONLY to Textbooks, hidden for Notebooks)
              if (widget.type != IndentStatementType.notebook)
                _buildNumberInputPill(
                  label: 'Discount %',
                  controller: _discountController,
                  onSubmitted: (val) {
                    setState(() => _discountPct = val);
                    _loadData();
                  },
                ),

              // Standard Range Filter
              _buildDropdownPill<String>(
                label: 'Standards',
                value: _standardRange,
                items: const [
                  DropdownMenuItem(value: 'All Classes', child: Text('All Classes (LKG to XII)')),
                  DropdownMenuItem(value: 'All Standards', child: Text('All Standards (I to XII)')),
                  DropdownMenuItem(value: 'Pre-Primary', child: Text('Pre-Primary (LKG & UKG)')),
                  DropdownMenuItem(value: 'Primary', child: Text('Classes I to V (Primary)')),
                  DropdownMenuItem(value: 'Middle', child: Text('Classes VI to VIII (Middle)')),
                  DropdownMenuItem(value: 'Elementary', child: Text('Classes I to VIII (Elementary)')),
                  DropdownMenuItem(value: 'Secondary', child: Text('Classes IX & X (High School)')),
                  DropdownMenuItem(value: 'Higher Sec', child: Text('Classes XI & XII (Higher Sec)')),
                  DropdownMenuItem(value: 'Secondary & Higher Sec', child: Text('Classes IX to XII (Sec & Hr Sec)')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _standardRange = val);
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
                  DropdownMenuItem(value: 'Private', child: Text('Private Only')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _schoolTypeFilter = val);
                    _loadData();
                  }
                },
              ),

              // Region Buffer Config Button
              OutlinedButton.icon(
                onPressed: _showRegionBufferDialog,
                icon: const Icon(
                  Icons.tune,
                  size: 14,
                  color: AppTheme.primaryNavy,
                ),
                label: const Text(
                  'Region Buffers %',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryNavy,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  side: BorderSide(color: Colors.grey.shade400),
                  backgroundColor: Colors.white,
                ),
              ),

              // Buffer Exclusion Button
              OutlinedButton.icon(
                onPressed: _showBufferExclusionDialog,
                icon: Icon(
                  _excludedBookIds.isNotEmpty ? Icons.rule_folder : Icons.rule,
                  size: 14,
                  color: _excludedBookIds.isNotEmpty ? Colors.red.shade700 : AppTheme.primaryNavy,
                ),
                label: Text(
                  _excludedBookIds.isNotEmpty
                      ? 'Exclusions (${_excludedBookIds.length})'
                      : 'Buffer Exclusions...',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: _excludedBookIds.isNotEmpty ? Colors.red.shade700 : AppTheme.primaryNavy,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  side: BorderSide(
                    color: _excludedBookIds.isNotEmpty ? Colors.red.shade400 : Colors.grey.shade400,
                  ),
                  backgroundColor: _excludedBookIds.isNotEmpty ? Colors.red.shade50 : Colors.transparent,
                ),
              ),
            ],
          ),

          // Right Actions: Print/Share, Export Excel, Recalculate
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PrintShareStatisticsButton(
                label: 'Print Official Statement',
                onGetPayload: () {
                  final scoped = _getScopedReportData();
                  final isAct = Provider.of<DataModeProvider>(context, listen: false).isActual;
                  return StatisticsPrintPayload(
                    title: _screenTitle,
                    subtitle: 'Directorate of School Education, Government of Puducherry',
                    academicYearName: _selectedAyName,
                    modeName: isAct ? 'Actual Sanction Mode' : 'Expected Demand Mode',
                    kpis: const [],
                    tableHeaders: scoped.headers,
                    tableRows: scoped.rows.map((r) => r.cells).toList(),
                    notes: 'Statutory multi-column matrix generated by Directorate of School Education, Puducherry.',
                  );
                },
              ),
              ElevatedButton.icon(
                onPressed: _exportExcel,
                icon: const Icon(Icons.table_chart, size: 15),
                label: const Text('Export Excel (.xlsx)'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E3A8A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _loadData,
                icon: const Icon(Icons.refresh, size: 15),
                label: const Text('Recalculate'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primaryNavy,
                  side: BorderSide(color: Colors.grey.shade400),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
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
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.textMuted),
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

  Widget _buildNumberInputPill({
    required String label,
    required TextEditingController controller,
    required ValueChanged<double> onSubmitted,
  }) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.textMuted),
          ),
          SizedBox(
            width: 44,
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              onSubmitted: (text) {
                final parsed = double.tryParse(text) ?? 0.0;
                onSubmitted(parsed);
              },
            ),
          ),
        ],
      ),
    );
  }



  Widget _buildRegionTabs() {
    final tabs = [
      'All 4 Regions (Consolidated)',
      'Puducherry',
      'Karaikal',
      'Mahe',
      'Yanam',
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

  Widget _buildStatementTable() {
    final scoped = _getScopedReportData();

    if (scoped.rows.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: const Center(
          child: Text(
            'No requirement records found matching the specified filters.',
            style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey.shade300),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Table Title Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
            ),
            child: Row(
              children: [
                const Icon(Icons.table_view, size: 16, color: AppTheme.primaryNavy),
                const SizedBox(width: 8),
                Text(
                  scoped.title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primaryNavy,
                    letterSpacing: 0.5,
                  ),
                ),
                const Spacer(),
                Text(
                  '${scoped.rows.length - 1} Catalog Items • Statutory Official Format',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),

          // Horizontal scrolling matrix table
          HorizontalTableNavWrapper(
            title: scoped.title,
            child: DataTable(
              columnSpacing: 14,
              headingRowHeight: 44,
              dataRowMinHeight: 36,
              dataRowMaxHeight: 44,
              headingRowColor: WidgetStateProperty.all(
                AppTheme.primaryNavy.withValues(alpha: 0.08),
              ),
              columns: scoped.headers.map((h) {
                return DataColumn(
                  label: Text(
                    h,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                );
              }).toList(),
              rows: scoped.rows.asMap().entries.map((entry) {
                final idx = entry.key;
                final r = entry.value;
                final firstCell = r.cells.isNotEmpty ? r.cells.first : '';
                final isTotalRow = firstCell.toLowerCase().contains('total') || firstCell.toLowerCase().contains('grand');

                Color? rowColor;
                if (isTotalRow) {
                  rowColor = Colors.amber.shade100;
                } else if (idx.isEven) {
                  rowColor = Colors.grey.shade50;
                }

                return DataRow(
                  color: rowColor != null ? WidgetStateProperty.all(rowColor) : null,
                  cells: r.cells.map((c) {
                    return DataCell(
                      Text(
                        c,
                        style: TextStyle(
                          fontSize: isTotalRow ? 12 : 11.5,
                          fontWeight: isTotalRow ? FontWeight.w900 : FontWeight.normal,
                          color: isTotalRow ? AppTheme.primaryNavy : AppTheme.textMain,
                        ),
                      ),
                    );
                  }).toList(),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
