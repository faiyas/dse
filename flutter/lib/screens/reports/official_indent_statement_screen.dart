import 'scheme_financial_abstract_screen.dart';
import '../../models/scheme_financial_abstract_model.dart';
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

enum IndentStatementType { ncert, samacheer, vocational, notebook, cursiveNotebook, exerciseNotebook, shoes, bags, shoesAndBags }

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

  SchemeAbstractCategory get _mappedAbstractCategory {
    switch (widget.type) {
      case IndentStatementType.samacheer:
        return SchemeAbstractCategory.samacheerTextbooks;
      case IndentStatementType.ncert:
        return SchemeAbstractCategory.ncertTextbooks;
      case IndentStatementType.vocational:
        return SchemeAbstractCategory.vocationalTextbooks;
      case IndentStatementType.cursiveNotebook:
        return SchemeAbstractCategory.cursiveNotebooks;
      case IndentStatementType.exerciseNotebook:
      case IndentStatementType.notebook:
      case IndentStatementType.shoes:
      case IndentStatementType.bags:
      case IndentStatementType.shoesAndBags:
        return SchemeAbstractCategory.exerciseNotebooks;
    }
  }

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
  String _selectedRegionTab = 'All 4 Regions (Combined Sum)';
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
  int _totalActualCopies = 0;
  int _totalStockCopies = 0;
  int _totalCopies = 0;
  double _totalBudget = 0.0;
  double _grossCatalogueBudget = 0.0;
  int _totalBufferCopies = 0;
  int _activeTitlesCount = 0;
  double _oebcBudget = 0.0;
  double _scBudget = 0.0;

  TextEditingController? _bufferController;
  TextEditingController? _discountController;

  TextEditingController get _effectiveBufferController {
    return _bufferController ??= TextEditingController(
      text: _bufferPct % 1 == 0 ? _bufferPct.toInt().toString() : _bufferPct.toString(),
    );
  }

  TextEditingController get _effectiveDiscountController {
    return _discountController ??= TextEditingController(
      text: _discountPct % 1 == 0 ? _discountPct.toInt().toString() : _discountPct.toString(),
    );
  }

  @override
  void initState() {
    super.initState();
    _selectedAyId = widget.initialAcademicYearId;
    _isActualMode = widget.initialIsActual;
    _community = widget.initialCommunity ?? 'TOTAL';
    _bufferPct = widget.initialBufferPct ?? 3.0;
    _discountPct = widget.initialBookDiscountPct ?? 0.0;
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
    _bufferController?.dispose();
    _discountController?.dispose();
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
      case IndentStatementType.vocational:
        return 'VOCATIONAL TEXTBOOK REGIONAL INDENT STATEMENT';
      case IndentStatementType.cursiveNotebook:
        return 'STATUTORY CURSIVE NOTEBOOK REQUIREMENT & INDENT STATEMENT';
      case IndentStatementType.exerciseNotebook:
        return 'STATUTORY EXERCISE NOTEBOOK REQUIREMENT & INDENT STATEMENT';
      case IndentStatementType.notebook:
        return 'STATUTORY NOTEBOOK REQUIREMENT & INDENT STATEMENT';
      case IndentStatementType.shoes:
        return 'STATUTORY SCHOOL SHOES REQUIREMENT & INDENT STATEMENT';
      case IndentStatementType.bags:
        return 'STATUTORY SCHOOL BAGS REQUIREMENT & INDENT STATEMENT';
      case IndentStatementType.shoesAndBags:
        return 'STATUTORY SCHOOL SHOES & BAGS REQUIREMENT & INDENT STATEMENT';
    }
  }

  double _extractCostFromReport(AnnexureReportData d) {
    for (var r in d.rows) {
      final f = r.cells.isNotEmpty ? r.cells.first : '';
      if (f.toLowerCase().contains('total') || f.toLowerCase().contains('grand')) {
        if (r.cells.isNotEmpty) {
          return double.tryParse(r.cells.last.replaceAll(',', '')) ?? 0.0;
        }
      }
    }
    return 0.0;
  }

  String get _schemeSubheading {
    switch (widget.type) {
      case IndentStatementType.ncert:
        return 'SCHEME OF FREE SUPPLY OF NCERT TEXTBOOKS TO STUDENTS';
      case IndentStatementType.samacheer:
        return 'SCHEME OF FREE SUPPLY OF SAMACHEER KALVI TEXTBOOKS TO STUDENTS';
      case IndentStatementType.vocational:
        return 'SCHEME OF FREE SUPPLY OF VOCATIONAL TEXTBOOKS TO STUDENTS';
      case IndentStatementType.cursiveNotebook:
        return 'SCHEME OF FREE SUPPLY OF CURSIVE NOTEBOOKS TO STUDENTS';
      case IndentStatementType.exerciseNotebook:
        return 'SCHEME OF FREE SUPPLY OF EXERCISE NOTEBOOKS TO STUDENTS';
      case IndentStatementType.notebook:
        return 'SCHEME OF FREE SUPPLY OF EXERCISE & CURSIVE NOTEBOOKS TO STUDENTS';
      case IndentStatementType.shoes:
        return 'SCHEME OF FREE SUPPLY OF SCHOOL SHOES TO STUDENTS';
      case IndentStatementType.bags:
        return 'SCHEME OF FREE SUPPLY OF SCHOOL BAGS TO STUDENTS';
      case IndentStatementType.shoesAndBags:
        return 'SCHEME OF FREE SUPPLY OF SCHOOL SHOES & BAGS TO STUDENTS';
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
        if (widget.type == IndentStatementType.shoes ||
            widget.type == IndentStatementType.bags ||
            widget.type == IndentStatementType.shoesAndBags) {
          final cat = widget.type == IndentStatementType.shoes
              ? 'SHOES'
              : (widget.type == IndentStatementType.bags ? 'BAGS' : 'ALL');
          data = await _reportService.generateRegionalShoeBagRequirementReport(
            academicYearId: targetAy.id,
            itemCategory: cat,
            community: _community,
            additionalBufferPct: _bufferPct,
            isActual: _isActualMode,
          );
          _allCatalogItems = [];
        } else if (widget.type == IndentStatementType.ncert) {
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
        } else if (widget.type == IndentStatementType.vocational) {
          data = await _reportService.generateRegionalTextbookRequirementReport(
            academicYearId: targetAy.id,
            syllabus: 'VOCATIONAL',
            community: _community,
            additionalBufferPct: _bufferPct,
            bookDiscountPct: _discountPct,
            standardRange: _standardRange,
            schoolTypeFilter: _schoolTypeFilter,
            excludedBookIds: _excludedBookIds,
            regionBufferPcts: _regionBufferPcts,
            isActual: _isActualMode,
          );
          _allCatalogItems = await _tbRepo.getTextbooks(syllabusFilter: 'VOCATIONAL');
        } else {
          final nbType = widget.type == IndentStatementType.cursiveNotebook
              ? 'Cursive'
              : (widget.type == IndentStatementType.exerciseNotebook ? 'Exercise' : 'ALL');
          data = await _reportService.generateRegionalNotebookRequirementReport(
            academicYearId: targetAy.id,
            notebookType: nbType,
            community: _community,
            additionalBufferPct: _bufferPct,
            bookDiscountPct: _discountPct,
            standardRange: _standardRange,
            schoolTypeFilter: _schoolTypeFilter,
            excludedNotebookIds: _excludedBookIds,
            regionBufferPcts: _regionBufferPcts,
            isActual: _isActualMode,
          );
          _allCatalogItems = await _nbRepo.getNotebookItems(typeFilter: nbType == 'ALL' ? null : nbType);
        }

        _calculateKPIs(data);

        // Calculate OEBC and SC totals for the statutory G.O. Consolidated Sanction Box
        double oebcVal = 0.0;
        double scVal = 0.0;
        try {
          final isNb = widget.type == IndentStatementType.notebook ||
              widget.type == IndentStatementType.cursiveNotebook ||
              widget.type == IndentStatementType.exerciseNotebook;

          if (widget.type == IndentStatementType.shoes ||
              widget.type == IndentStatementType.bags ||
              widget.type == IndentStatementType.shoesAndBags) {
            final cat = widget.type == IndentStatementType.shoes
                ? 'SHOES'
                : (widget.type == IndentStatementType.bags ? 'BAGS' : 'ALL');
            if (_community == 'OEBC') {
              oebcVal = _totalBudget;
              final sData = await _reportService.generateRegionalShoeBagRequirementReport(
                academicYearId: targetAy.id,
                itemCategory: cat,
                community: 'SC',
                additionalBufferPct: _bufferPct,
                isActual: _isActualMode,
              );
              scVal = _extractCostFromReport(sData);
            } else if (_community == 'SC') {
              scVal = _totalBudget;
              final oData = await _reportService.generateRegionalShoeBagRequirementReport(
                academicYearId: targetAy.id,
                itemCategory: cat,
                community: 'OEBC',
                additionalBufferPct: _bufferPct,
                isActual: _isActualMode,
              );
              oebcVal = _extractCostFromReport(oData);
            } else {
              final oData = await _reportService.generateRegionalShoeBagRequirementReport(
                academicYearId: targetAy.id,
                itemCategory: cat,
                community: 'OEBC',
                additionalBufferPct: _bufferPct,
                isActual: _isActualMode,
              );
              final sData = await _reportService.generateRegionalShoeBagRequirementReport(
                academicYearId: targetAy.id,
                itemCategory: cat,
                community: 'SC',
                additionalBufferPct: _bufferPct,
                isActual: _isActualMode,
              );
              oebcVal = _extractCostFromReport(oData);
              scVal = _extractCostFromReport(sData);
            }
          } else if (isNb) {
            final nbType = widget.type == IndentStatementType.cursiveNotebook
                ? 'Cursive'
                : (widget.type == IndentStatementType.exerciseNotebook ? 'Exercise' : 'ALL');
            if (_community == 'OEBC') {
              oebcVal = _totalBudget;
              final sData = await _reportService.generateRegionalNotebookRequirementReport(
                academicYearId: targetAy.id,
                notebookType: nbType,
                community: 'SC',
                additionalBufferPct: _bufferPct,
                bookDiscountPct: _discountPct,
                standardRange: _standardRange,
                schoolTypeFilter: _schoolTypeFilter,
                excludedNotebookIds: _excludedBookIds,
                regionBufferPcts: _regionBufferPcts,
                isActual: _isActualMode,
              );
              scVal = _extractCostFromReport(sData);
            } else if (_community == 'SC') {
              scVal = _totalBudget;
              final oData = await _reportService.generateRegionalNotebookRequirementReport(
                academicYearId: targetAy.id,
                notebookType: nbType,
                community: 'OEBC',
                additionalBufferPct: _bufferPct,
                bookDiscountPct: _discountPct,
                standardRange: _standardRange,
                schoolTypeFilter: _schoolTypeFilter,
                excludedNotebookIds: _excludedBookIds,
                regionBufferPcts: _regionBufferPcts,
                isActual: _isActualMode,
              );
              oebcVal = _extractCostFromReport(oData);
            } else {
              final oData = await _reportService.generateRegionalNotebookRequirementReport(
                academicYearId: targetAy.id,
                notebookType: nbType,
                community: 'OEBC',
                additionalBufferPct: _bufferPct,
                bookDiscountPct: _discountPct,
                standardRange: _standardRange,
                schoolTypeFilter: _schoolTypeFilter,
                excludedNotebookIds: _excludedBookIds,
                regionBufferPcts: _regionBufferPcts,
                isActual: _isActualMode,
              );
              final sData = await _reportService.generateRegionalNotebookRequirementReport(
                academicYearId: targetAy.id,
                notebookType: nbType,
                community: 'SC',
                additionalBufferPct: _bufferPct,
                bookDiscountPct: _discountPct,
                standardRange: _standardRange,
                schoolTypeFilter: _schoolTypeFilter,
                excludedNotebookIds: _excludedBookIds,
                regionBufferPcts: _regionBufferPcts,
                isActual: _isActualMode,
              );
              oebcVal = _extractCostFromReport(oData);
              scVal = _extractCostFromReport(sData);
            }
          } else {
            final syl = widget.type == IndentStatementType.ncert
                ? 'NCERT'
                : (widget.type == IndentStatementType.samacheer ? 'Samacheer' : 'VOCATIONAL');
            if (_community == 'OEBC') {
              oebcVal = _totalBudget;
              final sData = await _reportService.generateRegionalTextbookRequirementReport(
                academicYearId: targetAy.id,
                syllabus: syl,
                community: 'SC',
                additionalBufferPct: _bufferPct,
                bookDiscountPct: _discountPct,
                standardRange: _standardRange,
                schoolTypeFilter: _schoolTypeFilter,
                excludedBookIds: _excludedBookIds,
                regionBufferPcts: _regionBufferPcts,
                isActual: _isActualMode,
              );
              scVal = _extractCostFromReport(sData);
            } else if (_community == 'SC') {
              scVal = _totalBudget;
              final oData = await _reportService.generateRegionalTextbookRequirementReport(
                academicYearId: targetAy.id,
                syllabus: syl,
                community: 'OEBC',
                additionalBufferPct: _bufferPct,
                bookDiscountPct: _discountPct,
                standardRange: _standardRange,
                schoolTypeFilter: _schoolTypeFilter,
                excludedBookIds: _excludedBookIds,
                regionBufferPcts: _regionBufferPcts,
                isActual: _isActualMode,
              );
              oebcVal = _extractCostFromReport(oData);
            } else {
              final oData = await _reportService.generateRegionalTextbookRequirementReport(
                academicYearId: targetAy.id,
                syllabus: syl,
                community: 'OEBC',
                additionalBufferPct: _bufferPct,
                bookDiscountPct: _discountPct,
                standardRange: _standardRange,
                schoolTypeFilter: _schoolTypeFilter,
                excludedBookIds: _excludedBookIds,
                regionBufferPcts: _regionBufferPcts,
                isActual: _isActualMode,
              );
              final sData = await _reportService.generateRegionalTextbookRequirementReport(
                academicYearId: targetAy.id,
                syllabus: syl,
                community: 'SC',
                additionalBufferPct: _bufferPct,
                bookDiscountPct: _discountPct,
                standardRange: _standardRange,
                schoolTypeFilter: _schoolTypeFilter,
                excludedBookIds: _excludedBookIds,
                regionBufferPcts: _regionBufferPcts,
                isActual: _isActualMode,
              );
              oebcVal = _extractCostFromReport(oData);
              scVal = _extractCostFromReport(sData);
            }
          }
        } catch (_) {}
        _oebcBudget = oebcVal;
        _scBudget = scVal;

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
    int totalActual = 0;
    int totalStock = 0;
    int totalCopies = 0;
    double totalBudget = 0.0;
    double grossBudget = 0.0;
    int totalBufferCopies = 0;
    int activeTitles = 0;

    final bool hasStdCol = data.headers.isNotEmpty && data.headers[0].toLowerCase() == 'std';
    final int baseOffset = hasStdCol ? 1 : 0;
    final int minLen = 29 + baseOffset;
    final pIdx = 3 + baseOffset;
    final kIdx = pIdx + 6;
    final mIdx = kIdx + 6;
    final yIdx = mIdx + 6;
    final copiesIdx = yIdx + 6;
    final costIdx = copiesIdx + 1;

    for (var r in data.rows) {
      final firstCell = r.cells.isNotEmpty ? r.cells.first : '';
      if (firstCell.toLowerCase().contains('total') || firstCell.toLowerCase().contains('grand')) {
        if (r.cells.length >= minLen) {
          totalActual = (int.tryParse(r.cells[pIdx].replaceAll(',', '')) ?? 0) +
              (int.tryParse(r.cells[kIdx].replaceAll(',', '')) ?? 0) +
              (int.tryParse(r.cells[mIdx].replaceAll(',', '')) ?? 0) +
              (int.tryParse(r.cells[yIdx].replaceAll(',', '')) ?? 0);
          totalStock = (int.tryParse(r.cells[pIdx + 1].replaceAll(',', '')) ?? 0) +
              (int.tryParse(r.cells[kIdx + 1].replaceAll(',', '')) ?? 0) +
              (int.tryParse(r.cells[mIdx + 1].replaceAll(',', '')) ?? 0) +
              (int.tryParse(r.cells[yIdx + 1].replaceAll(',', '')) ?? 0);
          totalCopies = int.tryParse(r.cells[copiesIdx].replaceAll(',', '')) ?? totalCopies;
          totalBudget = double.tryParse(r.cells[costIdx].replaceAll(',', '')) ?? totalBudget;
        }
      } else {
        activeTitles++;
        if (r.cells.length >= minLen) {
          final rate = double.tryParse(r.cells[2 + baseOffset].replaceAll(',', '')) ?? 0.0;
          final pBuf = int.tryParse(r.cells[pIdx + 3].replaceAll(',', '')) ?? 0;
          final kBuf = int.tryParse(r.cells[kIdx + 3].replaceAll(',', '')) ?? 0;
          final mBuf = int.tryParse(r.cells[mIdx + 3].replaceAll(',', '')) ?? 0;
          final yBuf = int.tryParse(r.cells[yIdx + 3].replaceAll(',', '')) ?? 0;
          totalBufferCopies += (pBuf + kBuf + mBuf + yBuf);

          final rowCopies = int.tryParse(r.cells[copiesIdx].replaceAll(',', '')) ?? 0;
          grossBudget += (rowCopies * rate);
        }
      }
    }

    _totalActualCopies = totalActual;
    _totalStockCopies = totalStock;
    _totalCopies = totalCopies;
    _totalBudget = totalBudget;
    _grossCatalogueBudget = grossBudget > 0 ? grossBudget : totalBudget;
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

    final hasAnyBuffer = _bufferPct > 0 || _regionBufferPcts.values.any((p) => p > 0);
    final bool hasStdCol = _reportData!.headers.isNotEmpty && _reportData!.headers[0].toLowerCase() == 'std';
    final int baseOffset = hasStdCol ? 1 : 0;
    final int minLen = 29 + baseOffset;

    if (_selectedRegionTab == 'All 4 Regions (Combined Sum)') {
      final scopedHeaders = [
        ..._reportData!.headers.sublist(0, 3 + baseOffset),
        'Combined Actual Req.',
        'Combined Stock',
        'Combined Net Req.',
        if (hasAnyBuffer) 'Combined Addl. Buffer',
        'Combined Sanction Copies',
        'Combined Total Cost (₹)',
      ];

      int parseNum(String s) => int.tryParse(s.replaceAll(',', '').trim()) ?? 0;

      final pIdx = 3 + baseOffset;
      final kIdx = pIdx + 6;
      final mIdx = kIdx + 6;
      final yIdx = mIdx + 6;
      final copiesIdx = yIdx + 6;
      final costIdx = copiesIdx + 1;

      int grandActual = 0;
      int grandStock = 0;
      int grandNet = 0;
      int grandBuffer = 0;
      int grandCopies = 0;
      double grandCost = 0.0;

      final List<AnnexureRowData> scopedRows = [];

      for (var r in _reportData!.rows) {
        if (r.cells.length < minLen) {
          final padRow = List<String>.from(r.cells);
          if (padRow.length < scopedHeaders.length) {
            padRow.addAll(List.filled(scopedHeaders.length - padRow.length, ''));
          } else if (padRow.length > scopedHeaders.length) {
            padRow.length = scopedHeaders.length;
          }
          scopedRows.add(AnnexureRowData(padRow));
          continue;
        }

        final firstCell = r.cells.isNotEmpty ? r.cells.first.trim().toLowerCase() : '';
        final isTotalRow = firstCell.contains('total') || firstCell.contains('grand');

        if (isTotalRow) {
          continue;
        }

        final actualReq = parseNum(r.cells[pIdx]) + parseNum(r.cells[kIdx]) + parseNum(r.cells[mIdx]) + parseNum(r.cells[yIdx]);
        final stock = parseNum(r.cells[pIdx + 1]) + parseNum(r.cells[kIdx + 1]) + parseNum(r.cells[mIdx + 1]) + parseNum(r.cells[yIdx + 1]);
        final netReq = (actualReq - stock) > 0 ? (actualReq - stock) : 0;
        final addlBuffer = parseNum(r.cells[pIdx + 3]) + parseNum(r.cells[kIdx + 3]) + parseNum(r.cells[mIdx + 3]) + parseNum(r.cells[yIdx + 3]);
        final finalCopies = parseNum(r.cells[pIdx + 4]) + parseNum(r.cells[kIdx + 4]) + parseNum(r.cells[mIdx + 4]) + parseNum(r.cells[yIdx + 4]);
        final rate = double.tryParse(r.cells[2 + baseOffset].replaceAll(',', '').trim()) ?? 0.0;
        final effectiveRate = _discountPct > 0
            ? (rate * (1.0 - (_discountPct / 100.0))).clamp(0.0, double.infinity)
            : rate;
        final cost = (finalCopies * effectiveRate).roundToDouble();

        grandActual += actualReq;
        grandStock += stock;
        grandNet += netReq;
        grandBuffer += addlBuffer;
        grandCopies += finalCopies;
        grandCost += cost;

        scopedRows.add(AnnexureRowData([
          ...r.cells.sublist(0, 3 + baseOffset),
          _fmtNum(actualReq),
          _fmtNum(stock),
          _fmtNum(netReq),
          if (hasAnyBuffer) _fmtNum(addlBuffer),
          _fmtNum(finalCopies),
          cost > 0 ? cost.toStringAsFixed(2) : '',
        ]));
      }

      final List<String> totalPrefix = List.filled(3 + baseOffset, '');
      totalPrefix[0] = 'TOTAL';

      scopedRows.add(AnnexureRowData([
        ...totalPrefix,
        _fmtNum(grandActual),
        _fmtNum(grandStock),
        _fmtNum(grandNet),
        if (hasAnyBuffer) _fmtNum(grandBuffer),
        _fmtNum(grandCopies),
        grandCost > 0 ? grandCost.toStringAsFixed(2) : '0.00',
      ]));

      return AnnexureReportData(
        title: '${_reportData!.title} - All 4 Regions (Combined Sum)',
        code: _reportData!.code,
        headers: scopedHeaders,
        rows: scopedRows,
      );
    }

    if (_selectedRegionTab == 'All 4 Regions (Consolidated)') {
      if (hasAnyBuffer) {
        return _reportData!;
      }
      // Zero-Clutter: When Buffer is 0, completely omit the 4 regional buffer columns
      final excludedIndices = {
        (3 + baseOffset) + 3,
        (3 + baseOffset) + 9,
        (3 + baseOffset) + 15,
        (3 + baseOffset) + 21,
      };
      final scopedHeaders = [
        for (int i = 0; i < _reportData!.headers.length; i++)
          if (!excludedIndices.contains(i)) _reportData!.headers[i]
      ];
      final scopedRows = _reportData!.rows.map((r) {
        if (r.cells.length < minLen) return r;
        return AnnexureRowData([
          for (int i = 0; i < r.cells.length; i++)
            if (!excludedIndices.contains(i)) r.cells[i]
        ]);
      }).toList();

      return AnnexureReportData(
        title: _reportData!.title,
        code: _reportData!.code,
        headers: scopedHeaders,
        rows: scopedRows,
      );
    }

    // Filter columns for specific region
    int startIndex = 3 + baseOffset;
    if (_selectedRegionTab == 'Karaikal') startIndex = (3 + baseOffset) + 6;
    if (_selectedRegionTab == 'Mahe') startIndex = (3 + baseOffset) + 12;
    if (_selectedRegionTab == 'Yanam') startIndex = (3 + baseOffset) + 18;

    final regBuffer = _regionBufferPcts[_selectedRegionTab] ?? _bufferPct;
    final regHasBuffer = regBuffer > 0;

    final scopedHeaders = [
      ..._reportData!.headers.sublist(0, 3 + baseOffset),
      '$_selectedRegionTab Actual Req.',
      '$_selectedRegionTab Stock',
      '$_selectedRegionTab Net Req.',
      if (regHasBuffer) '$_selectedRegionTab Addl. Buffer (${regBuffer.toStringAsFixed(1)}%)',
      '$_selectedRegionTab Total Copies',
      '$_selectedRegionTab Total Cost (₹)',
    ];

    final scopedRows = _reportData!.rows.map((r) {
      if (r.cells.length < minLen) {
        final padRow = List<String>.from(r.cells);
        if (padRow.length < scopedHeaders.length) {
          padRow.addAll(List.filled(scopedHeaders.length - padRow.length, ''));
        } else if (padRow.length > scopedHeaders.length) {
          padRow.length = scopedHeaders.length;
        }
        return AnnexureRowData(padRow);
      }
      final rawStock = r.cells[startIndex + 1].trim();
      final stockVal = rawStock.isEmpty ? '0' : rawStock;

      return AnnexureRowData([
        ...r.cells.sublist(0, 3 + baseOffset),
        r.cells[startIndex],
        stockVal,
        r.cells[startIndex + 2],
        if (regHasBuffer) r.cells[startIndex + 3],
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
                  const SizedBox(height: 14),
                  if (_selectedRegionTab != 'Finance Abstract') ...[
                    _buildControlBar(),
                    const SizedBox(height: 14),
                    _buildKpiCards(),
                    const SizedBox(height: 14),
                  ],
                  _buildRegionTabs(),
                  const SizedBox(height: 12),
                  if (_selectedRegionTab == 'Finance Abstract')
                    SchemeFinancialAbstractScreen(
                      embedded: true,
                      initialCategory: _mappedAbstractCategory,
                    )
                  else ...[
                    _buildStatementTable(),
                    const SizedBox(height: 24),
                    _buildOfficialEndorsementSection(),
                  ],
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
                controller: _effectiveBufferController,
                onSubmitted: (val) {
                  setState(() => _bufferPct = val);
                  _loadData();
                },
              ),

              // Discount % Type Box (Applicable to Textbooks & Notebooks)
              _buildNumberInputPill(
                label: 'Discount %',
                controller: _effectiveDiscountController,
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
                    kpis: [
                      StatisticMetricItem(label: 'Total Copies', value: _fmtNum(_totalCopies)),
                      if (_totalBufferCopies > 0)
                        StatisticMetricItem(label: 'Buffer Copies', value: '+${_fmtNum(_totalBufferCopies)}'),
                      if (_discountPct > 0)
                        StatisticMetricItem(label: 'Discount', value: '${_discountPct.toStringAsFixed(1)}%'),
                      StatisticMetricItem(label: 'Net Sanction', value: '₹ ${_fmtCurrency(_totalBudget)}'),
                    ],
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
      'All 4 Regions (Combined Sum)',
      'All 4 Regions (Consolidated)',
      'Puducherry',
      'Karaikal',
      'Mahe',
      'Yanam',
      'Finance Abstract',
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: tabs.map((t) {
          final isSelected = _selectedRegionTab == t;
          final isFinanceAbstract = t == 'Finance Abstract';
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              avatar: isFinanceAbstract
                  ? Icon(
                      Icons.account_balance,
                      size: 14,
                      color: isSelected ? Colors.white : AppTheme.primaryNavy,
                    )
                  : null,
              label: Text(t),
              selected: isSelected,
              onSelected: (val) {
                if (val) setState(() => _selectedRegionTab = t);
              },
              selectedColor: isFinanceAbstract ? const Color(0xFF1B365D) : AppTheme.primaryNavy,
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : AppTheme.primaryNavy,
              ),
              backgroundColor: isFinanceAbstract ? const Color(0xFFE8EEF5) : Colors.grey.shade100,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
                side: BorderSide(
                  color: isSelected ? AppTheme.primaryNavy : (isFinanceAbstract ? const Color(0xFF1B365D) : Colors.grey.shade300),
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

                final targetLen = scoped.headers.length;
                List<String> cells = List<String>.from(r.cells);
                if (cells.length < targetLen) {
                  cells.addAll(List.filled(targetLen - cells.length, ''));
                } else if (cells.length > targetLen) {
                  cells = cells.sublist(0, targetLen);
                }

                return DataRow(
                  color: rowColor != null ? WidgetStateProperty.all(rowColor) : null,
                  cells: cells.map((c) {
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

  Widget _buildKpiCards() {
    final discountSavings = (_grossCatalogueBudget - _totalBudget).clamp(0.0, double.infinity);
    final hasBuffer = _totalBufferCopies > 0 || _bufferPct > 0;
    final hasDiscount = _discountPct > 0 && discountSavings > 0;

    return Wrap(
      spacing: 12,
      runSpacing: 10,
      children: [
        _buildKpiCard(
          title: 'ACTIVE CATALOG ITEMS',
          value: '$_activeTitlesCount Titles',
          icon: Icons.menu_book,
          iconColor: const Color(0xFF1E3A8A),
          subtitle: 'Statutory Prescribed',
        ),
        _buildKpiCard(
          title: 'ACTUAL ENROLLED DEMAND',
          value: _fmtNum(_totalActualCopies > 0 ? _totalActualCopies : _totalCopies),
          icon: Icons.people_outline,
          iconColor: Colors.teal.shade700,
          subtitle: 'Gross Census Requirement',
        ),
        _buildKpiCard(
          title: 'WAREHOUSE STOCK ON HAND',
          value: _totalStockCopies > 0 ? '- ${_fmtNum(_totalStockCopies)}' : '0 (Available)',
          icon: Icons.inventory_2_outlined,
          iconColor: Colors.deepOrange.shade700,
          subtitle: _totalStockCopies > 0 ? 'Deducted from Gross Indent' : 'Central Warehouse Stock',
        ),
        if (hasBuffer)
          _buildKpiCard(
            title: 'ADDITIONAL BUFFER (+${_bufferPct.toStringAsFixed(1)}%)',
            value: '+ ${_fmtNum(_totalBufferCopies)}',
            icon: Icons.add_circle_outline,
            iconColor: Colors.indigo.shade700,
            subtitle: 'Contingency Allowance',
          ),
        _buildKpiCard(
          title: 'NET INDENT COPIES',
          value: _fmtNum(_totalCopies),
          icon: Icons.assignment_turned_in,
          iconColor: AppTheme.primaryNavy,
          subtitle: 'Final Purchase Sanction',
        ),
        if (hasDiscount) ...[
          _buildKpiCard(
            title: 'CATALOGUE GROSS VALUE',
            value: '₹ ${_fmtCurrency(_grossCatalogueBudget)}',
            icon: Icons.receipt_long,
            iconColor: Colors.blueGrey.shade700,
            subtitle: 'Base Catalogue Price',
          ),
          _buildKpiCard(
            title: 'BOOK DISCOUNT SAVINGS (${_discountPct.toStringAsFixed(1)}%)',
            value: '- ₹ ${_fmtCurrency(discountSavings)}',
            icon: Icons.savings_outlined,
            iconColor: Colors.green.shade800,
            subtitle: 'Department Savings',
          ),
        ],
        _buildKpiCard(
          title: 'TOTAL EXPENDITURE SANCTION',
          value: '₹ ${_fmtCurrency(_totalBudget)}',
          icon: Icons.account_balance_wallet,
          iconColor: const Color(0xFF0F766E),
          isHighlighted: true,
          subtitle: hasDiscount ? 'Net of ${_discountPct.toStringAsFixed(1)}% Discount' : 'Official Outlay',
        ),
      ],
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required IconData icon,
    required Color iconColor,
    String? subtitle,
    bool isHighlighted = false,
  }) {
    return Container(
      width: 210,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isHighlighted ? const Color(0xFFF0FDF4) : Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isHighlighted ? const Color(0xFF86EFAC) : Colors.grey.shade300,
          width: isHighlighted ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                    color: Colors.grey.shade700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: isHighlighted ? const Color(0xFF0F766E) : AppTheme.primaryNavy,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOfficialEndorsementSection() {
    final isNotebook = widget.type == IndentStatementType.notebook ||
        widget.type == IndentStatementType.cursiveNotebook ||
        widget.type == IndentStatementType.exerciseNotebook;
    final effOebc = _oebcBudget > 0 ? _oebcBudget : (_community == "OEBC" ? _totalBudget : 0.0);
    final effSc = _scBudget > 0 ? _scBudget : (_community == "SC" ? _totalBudget : 0.0);
    final totalSanction = (effOebc + effSc) > 0 ? (effOebc + effSc) : _totalBudget;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left: Consolidated Sanction Summary Box (Annexure-I + Annexure-II)
              Expanded(
                flex: 5,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.black87, width: 1.2),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
                        color: Colors.blueGrey.shade900,
                        child: Text(
                          widget.type == IndentStatementType.shoesAndBags
                              ? 'STATUTORY SCHOOL SHOES & BAGS EXPENDITURE SANCTION SUMMARY (G.O.)'
                              : (widget.type == IndentStatementType.shoes
                                  ? 'STATUTORY SCHOOL SHOES EXPENDITURE SANCTION SUMMARY (G.O.)'
                                  : (widget.type == IndentStatementType.bags
                                      ? 'STATUTORY SCHOOL BAGS EXPENDITURE SANCTION SUMMARY (G.O.)'
                                      : (isNotebook
                                          ? 'STATUTORY NOTEBOOK EXPENDITURE SANCTION SUMMARY (G.O.)'
                                          : 'STATUTORY TEXTBOOK EXPENDITURE SANCTION SUMMARY (G.O.)'))),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.6,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      Table(
                        border: TableBorder.all(color: Colors.black87, width: 1.0),
                        columnWidths: const {
                          0: FlexColumnWidth(1.4),
                          1: FlexColumnWidth(1.2),
                        },
                        children: [
                          TableRow(
                            children: [
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                child: Text(
                                  'Annexure - I (OEBC Students)',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                child: Text(
                                  '₹ ${_fmtCurrency(_oebcBudget > 0 ? _oebcBudget : (_community == "OEBC" ? _totalBudget : 0.0))}',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                          TableRow(
                            children: [
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                child: Text(
                                  'Annexure - II (SC Students)',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                child: Text(
                                  '₹ ${_fmtCurrency(_scBudget > 0 ? _scBudget : (_community == "SC" ? _totalBudget : 0.0))}',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                          TableRow(
                            decoration: BoxDecoration(color: Colors.amber.shade100),
                            children: [
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                child: Text(
                                  'Total Sanction Outlay',
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: AppTheme.primaryNavy),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                child: Text(
                                  '₹ ${_fmtCurrency(totalSanction)}',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: AppTheme.primaryNavy),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 48),

              // Right: Official Under Secretary Endorsement
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const SizedBox(height: 36),
                    const Text(
                      'UNDER SECRETARY TO GOVT. (SCHOOL EDUCATION)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Directorate of School Education, Puducherry',
                      style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _fmtNum(num val) {
    return val.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );
  }

  String _fmtCurrency(double val) {
    final parts = val.toStringAsFixed(2).split('.');
    final integerPart = parts[0].replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );
    return '$integerPart.${parts[1]}';
  }
}
