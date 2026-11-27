import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/app_snackbar.dart';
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
import '../../models/sanction_report_model.dart';
import 'official_indent_statement_screen.dart';
import 'procurement_budget_screen.dart';
import 'school_wise_cloth_report_screen.dart';
import 'school_wise_pieces_report_screen.dart';
import 'scheme_financial_abstract_screen.dart';
import 'item_wise_indent_screen.dart';
import '../../models/item_wise_indent_model.dart';
import '../../models/scheme_financial_abstract_model.dart';
import '../../models/school_wise_pieces_requirement_model.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/horizontal_table_nav_wrapper.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportMetadata {
  final int annexureNum;
  final int categoryFilter;
  final String title;
  final String subtitle;
  final String desc;
  final IconData icon;

  const _ReportMetadata({
    required this.annexureNum,
    required this.categoryFilter,
    required this.title,
    required this.subtitle,
    required this.desc,
    required this.icon,
  });

  bool matchesSearch(String query) {
    if (query.trim().isEmpty) return true;
    final q = query.toLowerCase().trim();
    final t = title.toLowerCase();
    final s = subtitle.toLowerCase();
    final d = desc.toLowerCase();
    final n = 'annexure $annexureNum annexure-$annexureNum'.toLowerCase();
    return t.contains(q) || s.contains(q) || d.contains(q) || n.contains(q);
  }

  bool matchesCategory(int filter) {
    if (filter == 0) return true;
    if (filter > 0) return annexureNum == filter;
    return categoryFilter == filter;
  }
}

class _ReportKPICardData {
  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final Color bgColor;

  const _ReportKPICardData({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.bgColor,
  });
}

class _ReportsScreenState extends State<ReportsScreen> {
  static const List<_ReportMetadata> _allReportMetadata = [
    // 1. STATUTORY ANNEXURES (I to VI)
    _ReportMetadata(
      annexureNum: 1,
      categoryFilter: -6,
      title: 'Annexure I',
      subtitle: 'State/Region-wise Beneficiary Summary',
      desc: 'Comprehensive student census aggregated across regions, zones, and schools.',
      icon: Icons.groups,
    ),
    _ReportMetadata(
      annexureNum: 2,
      categoryFilter: -6,
      title: 'Annexure II',
      subtitle: 'School Scheme Benefit Eligibility Matrix',
      desc: 'UDISE directory mapping active scheme toggles (Uniform, NCERT, Samacheer, Notebooks).',
      icon: Icons.checklist,
    ),
    _ReportMetadata(
      annexureNum: 3,
      categoryFilter: -6,
      title: 'Annexure III',
      subtitle: 'Uniform Fabric & Tailoring Budget Matrix',
      desc: 'Fabric meters and stitching cost requirements with statutory 2-set multiplier.',
      icon: Icons.dry_cleaning,
    ),
    _ReportMetadata(
      annexureNum: 4,
      categoryFilter: -6,
      title: 'Annexure IV',
      subtitle: 'Textbook Net Procurement Statement',
      desc: 'NCERT & Samacheer Kalvi target demand, old stock deduction, and financial cost.',
      icon: Icons.book_online,
    ),
    _ReportMetadata(
      annexureNum: 5,
      categoryFilter: -6,
      title: 'Annexure V',
      subtitle: 'Notebook Requirement Statement',
      desc: 'Cursive & Exercise notebook demand, student multipliers, and net procurement cost.',
      icon: Icons.book,
    ),
    _ReportMetadata(
      annexureNum: 6,
      categoryFilter: -6,
      title: 'Annexure VI',
      subtitle: 'Global Scheme Budget Utilization Statement',
      desc: 'Allocated budget vs computed scheme financial requirement and utilization rate %.',
      icon: Icons.account_balance,
    ),

    // 2. UNIFORM & STITCHING
    _ReportMetadata(
      annexureNum: 10,
      categoryFilter: -1,
      title: 'Statutory Cloth Material Requirement',
      subtitle: 'Official G.O. Regional Cloth Matrix',
      desc: 'Region-wise (Puducherry, Karaikal, Mahe, Yanam) requirement of cloth in meters and expenditure by garment material (Shirt, Pant, Chudi, Overcoat).',
      icon: Icons.texture,
    ),
    _ReportMetadata(
      annexureNum: 11,
      categoryFilter: -1,
      title: 'Statutory Stitching Charges Sanction',
      subtitle: 'G.O.Rt Annexure Statement',
      desc: 'Details of expenditure towards Stitching charges to OEBC & SC students across 4 regions with summary grouped by Inspecting Officers.',
      icon: Icons.content_cut,
    ),
    _ReportMetadata(
      annexureNum: 12,
      categoryFilter: -1,
      title: 'Statutory Cloth Cost Report',
      subtitle: 'Region-Wise Expenditure Sanction Matrix',
      desc: 'Consolidated statement of cloth material expenditure for Standards I to XII across Puducherry, Karaikal, Mahe, and Yanam.',
      icon: Icons.monetization_on_outlined,
    ),
    _ReportMetadata(
      annexureNum: 16,
      categoryFilter: -1,
      title: 'School-wise Cloth Material Requirement',
      subtitle: 'Standard-wise & Caste-wise Mixed Statement',
      desc: 'Detailed school-by-school cloth requirement in meters for Standards LKG to XII across OEBC and SC demographics, grouped by Inspection Zones with Zone Head Names.',
      icon: Icons.view_comfortable,
    ),

    // 3. TEXTBOOKS & VOCATIONAL
    _ReportMetadata(
      annexureNum: 7,
      categoryFilter: -2,
      title: 'NCERT Indent Statement',
      subtitle: 'Regional Requirement & Financial Cost Matrix',
      desc: 'Statutory 4-region breakdown (Puducherry, Karaikal, Mahe, Yanam) with actual census, buffer, copies & cost for NCERT Textbooks.',
      icon: Icons.menu_book,
    ),
    _ReportMetadata(
      annexureNum: 8,
      categoryFilter: -2,
      title: 'Samacheer Indent Statement',
      subtitle: 'Regional Requirement & Financial Cost Matrix',
      desc: 'Statutory 4-region breakdown (Puducherry, Karaikal, Mahe, Yanam) with cross-distribution language primers, buffer, copies & cost for Samacheer Textbooks.',
      icon: Icons.auto_stories,
    ),
    _ReportMetadata(
      annexureNum: 28,
      categoryFilter: -2,
      title: 'Vocational Textbook Indent Statement',
      subtitle: 'Regional Requirement & Financial Outlay Matrix',
      desc: 'Statutory 4-region breakdown (Puducherry, Karaikal, Mahe, Yanam) with actual requirement, buffer, copies & financial outlay for Vocational Textbooks.',
      icon: Icons.menu_book,
    ),
    _ReportMetadata(
      annexureNum: 18,
      categoryFilter: -2,
      title: 'School-wise NCERT Textbook Requirement',
      subtitle: 'Standard-wise & Caste-wise Pieces Statement',
      desc: 'Detailed school-by-school pieces requirement for NCERT Textbooks across LKG to Class 12 (Acc) for OEBC and SC, grouped by Inspection Zones.',
      icon: Icons.auto_stories,
    ),
    _ReportMetadata(
      annexureNum: 17,
      categoryFilter: -2,
      title: 'School-wise Samacheer Textbook Requirement',
      subtitle: 'Standard-wise & Caste-wise Pieces Statement',
      desc: 'Detailed school-by-school pieces requirement for Samacheer Textbooks across LKG to Class 12 (Acc) for OEBC and SC, grouped by Inspection Zones.',
      icon: Icons.menu_book,
    ),
    _ReportMetadata(
      annexureNum: 27,
      categoryFilter: -2,
      title: 'School-wise Vocational Textbook Requirement',
      subtitle: 'Standard-wise & Trade-wise Pieces Statement',
      desc: 'Detailed school-by-school requirement for Vocational Textbooks across secondary and higher secondary standards for OEBC and SC demographics, grouped by Inspection Zones.',
      icon: Icons.work_outline,
    ),

    // 4. NOTEBOOKS
    _ReportMetadata(
      annexureNum: 21,
      categoryFilter: -3,
      title: 'Exercise Notebook Indent Statement',
      subtitle: 'Regional Requirement & Financial Cost Matrix',
      desc: 'Statutory 4-region breakdown (Puducherry, Karaikal, Mahe, Yanam) with actual census, buffer, copies & cost for Exercise Notebooks.',
      icon: Icons.edit_note,
    ),
    _ReportMetadata(
      annexureNum: 9,
      categoryFilter: -3,
      title: 'Cursive Notebook Indent Statement',
      subtitle: 'Regional Requirement & Financial Cost Matrix',
      desc: 'Statutory 4-region breakdown (Puducherry, Karaikal, Mahe, Yanam) with actual census, buffer, copies & cost for Cursive Notebooks.',
      icon: Icons.history_edu,
    ),
    _ReportMetadata(
      annexureNum: 20,
      categoryFilter: -3,
      title: 'School-wise Exercise Notebook Requirement',
      subtitle: 'Standard-wise & Caste-wise Pieces Statement',
      desc: 'Detailed school-by-school pieces requirement for Exercise Notebooks across Class 1 to Class 12 (Acc) for OEBC and SC, grouped by Inspection Zones.',
      icon: Icons.edit_note,
    ),
    _ReportMetadata(
      annexureNum: 19,
      categoryFilter: -3,
      title: 'School-wise Cursive Notebook Requirement',
      subtitle: 'Standard-wise & Caste-wise Pieces Statement',
      desc: 'Detailed school-by-school pieces requirement for Cursive Notebooks across LKG to Class 5 for OEBC and SC, grouped by Inspection Zones.',
      icon: Icons.history_edu,
    ),

    // 5. SHOES & BAGS
    _ReportMetadata(
      annexureNum: 25,
      categoryFilter: -5,
      title: 'Statutory Shoes & Bags Indent Statement',
      subtitle: 'Regional Requirement & Financial Outlay Matrix',
      desc: 'Statutory 4-region breakdown (Puducherry, Karaikal, Mahe, Yanam) with actual census across all uniform-eligible classes, warehouse stock deduction, buffer, pairs/pieces & financial outlay for Shoes and Bags.',
      icon: Icons.backpack_outlined,
    ),
    _ReportMetadata(
      annexureNum: 26,
      categoryFilter: -5,
      title: 'Statutory Shoes & Bags Cost Report',
      subtitle: 'Region-Wise Expenditure Sanction Matrix',
      desc: 'Consolidated statement of school shoes and bags expenditure for all uniform-eligible classes across Puducherry, Karaikal, Mahe, and Yanam with actual census, stock subtraction, net requirement, and financial outlay.',
      icon: Icons.monetization_on_outlined,
    ),
    _ReportMetadata(
      annexureNum: 24,
      categoryFilter: -5,
      title: 'School-wise Shoes & Bags Requirement',
      subtitle: 'Standard-wise & Caste-wise Pieces Statement',
      desc: 'Detailed school-by-school requirement for School Shoes (Pairs) and School Bags across all uniform-eligible classes for OEBC and SC demographics, grouped by Inspection Zones.',
      icon: Icons.snowshoeing_outlined,
    ),

    // 6. FINANCIAL & MASTER ABSTRACTS
    _ReportMetadata(
      annexureNum: 23,
      categoryFilter: -4,
      title: 'Item-Wise Indent Statement',
      subtitle: '32-Row Matrix & Procurement Ledger (Option 3 Dual View)',
      desc: 'Official item-wise statutory indent statement for Notebooks, Samacheer Textbooks, NCERT Textbooks, and Uniforms across Govt & Aided Boys/Girls OEBC & SC with 32-row demographic matrix and ledger.',
      icon: Icons.view_column,
    ),
    _ReportMetadata(
      annexureNum: 22,
      categoryFilter: -4,
      title: 'Regional Scheme Financial Abstract Statement',
      subtitle: 'Table 1 Outlays & Table 2 Inspecting Officer Budget Round-off',
      desc: 'Official 2-table financial abstract statements separated for Samacheer Textbooks, NCERT Textbooks, Exercise Notebooks, and Cursive Notebooks with inspecting officer budget round-off.',
      icon: Icons.account_balance,
    ),
    _ReportMetadata(
      annexureNum: 15,
      categoryFilter: -4,
      title: 'Procurement Budget Booked Details',
      subtitle: 'Multi-Region & Caste-wise Budget Ledger',
      desc: 'State budget ceilings vs booked expenditures for NCERT, Samacheer, Shoes, Expost Facto, Uniforms, Stitching, and Notebooks across OEBC & SC.',
      icon: Icons.table_chart_outlined,
    ),
    _ReportMetadata(
      annexureNum: 13,
      categoryFilter: -4,
      title: 'Overall Scheme Beneficiaries Matrix',
      subtitle: 'School-by-School Beneficiary Count (7 Schemes)',
      desc: 'Exact eligible student beneficiaries per school for Uniforms, Bags, Shoes, NCERT Textbooks, Samacheer Textbooks, Exercise Notebooks, and Cursive Notebooks.',
      icon: Icons.assignment_turned_in_outlined,
    ),
    _ReportMetadata(
      annexureNum: 14,
      categoryFilter: -4,
      title: 'Overall Student Census & Demographics',
      subtitle: 'School Census Matrix (SC, OEBC & Combined)',
      desc: 'Comprehensive school-by-school student census and gender breakdown across SC, OEBC, and Combined Total formats with interactive format toggling.',
      icon: Icons.people_alt_outlined,
    ),
  ];

  int _getCategoryCount(int catFilter) {
    return _allReportMetadata.where((r) =>
      (catFilter == 0 || r.categoryFilter == catFilter) &&
      r.matchesSearch(_searchQuery)
    ).length;
  }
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
  String _annexureVCasteFilter = 'Combined'; // 'Combined', 'OEBC', 'SC', 'Split'
  String _annexureVNotebookType = 'Exercise'; // 'Exercise', 'Cursive', 'Combined'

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
          casteFilter: _annexureVCasteFilter,
          notebookTypeFilter: _annexureVNotebookType,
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
          casteFilter: _annexureVCasteFilter != 'All' ? _annexureVCasteFilter : null,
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
          notebookType: 'Cursive',
          community: _tbCommunity,
          additionalBufferPct: _schemeBufferPct,
          bookDiscountPct: _bookDiscountPct,
          standardRange: _tbStandardRange,
          schoolTypeFilter: _schoolTypeFilter,
          excludedNotebookIds: _excludedNotebookIds,
          regionBufferPcts: _regionBufferPcts,
          isActual: _isActualMode,
        );
      case 21:
        return await _reportService.generateRegionalNotebookRequirementReport(
          academicYearId: _activeAyId!,
          notebookType: 'Exercise',
          community: _tbCommunity,
          additionalBufferPct: _schemeBufferPct,
          bookDiscountPct: _bookDiscountPct,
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
          bufferPct: _schemeBufferPct,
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
      case 25:
        return await _reportService.generateRegionalShoeBagRequirementReport(
          academicYearId: _activeAyId!,
          itemCategory: 'ALL',
          community: _tbCommunity,
          additionalBufferPct: _schemeBufferPct,
          isActual: _isActualMode,
        );
      case 27:
        final rep27 = await _reportService.generateSchoolWisePiecesRequirementReport(
          academicYearId: _activeAyId!,
          reportType: SchoolWisePiecesType.vocationalTextbook,
          schoolTypeFilter: _schoolTypeFilter != 'All School Types' ? _schoolTypeFilter : null,
          isActual: _isActualMode,
          regionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
          zoneFilter: _zoneFilter != 'All Zones' ? _zoneFilter : null,
        );
        final List<AnnexureRowData> rows = [];
        int idx = 1;
        for (var zg in rep27.zoneGroups) {
          for (var r in zg.schools) {
            rows.add(AnnexureRowData([
              (idx++).toString(),
              zg.regionName,
              zg.zoneName,
              r.udiseCode,
              r.schoolName,
              r.managementType,
            ]));
          }
        }
        return AnnexureReportData(
          title: rep27.title,
          code: 'VOCATIONAL_PIECES',
          headers: [
            'Sl.No',
            'Region',
            'Inspection Zone',
            'UDISE Code',
            'School Name',
            'Management',
          ],
          rows: rows,
        );
      case 28:
        return await _reportService.generateRegionalTextbookRequirementReport(
          academicYearId: _activeAyId!,
          syllabus: 'VOCATIONAL',
          community: _tbCommunity,
          additionalBufferPct: _schemeBufferPct,
          bookDiscountPct: _bookDiscountPct,
          standardRange: _tbStandardRange,
          schoolTypeFilter: _schoolTypeFilter,
          excludedBookIds: _excludedTextbookIds,
          regionBufferPcts: _regionBufferPcts,
          isActual: _isActualMode,
        );
      default:
        throw Exception('Invalid Annexure number');
    }
  }

  List<_ReportKPICardData> _extractReportKPIs(AnnexureReportData report) {
    int summaryColIdx = report.headers.indexWhere((h) {
      final u = h.toUpperCase();
      return u == 'GRAND TOTAL' || u == 'TOTAL' || u.startsWith('TOTAL') || u.contains('TOTAL (ALL)');
    });
    if (summaryColIdx == -1) {
      summaryColIdx = report.headers.isNotEmpty ? report.headers.length - 1 : 0;
    }

    double? parseCellNum(String? str) {
      if (str == null) return null;
      final clean = str.replaceAll('₹', '').replaceAll(',', '').replaceAll('Rs.', '').trim();
      return double.tryParse(clean);
    }

    double totalBeneficiaries = 0;
    bool foundBeneficiaries = false;

    // Check for explicit Grand Total beneficiaries row first
    for (var r in report.rows) {
      final l = r.cells.first.toLowerCase();
      if (l.contains('grand total') && (l.contains('beneficiar') || l.contains('student') || l.contains('strength'))) {
        final v = parseCellNum(r.cells.length > summaryColIdx ? r.cells[summaryColIdx] : r.cells.last);
        if (v != null && v > 0) {
          totalBeneficiaries = v;
          foundBeneficiaries = true;
          break;
        }
      }
    }
    if (!foundBeneficiaries) {
      for (var r in report.rows) {
        final l = r.cells.first.toLowerCase();
        if (l == 'total beneficiaries' || l.contains('total beneficiaries') || l.contains('total students')) {
          final v = parseCellNum(r.cells.length > summaryColIdx ? r.cells[summaryColIdx] : r.cells.last);
          if (v != null && v > 0) {
            totalBeneficiaries += v;
            foundBeneficiaries = true;
          }
        }
      }
    }

    double totalNetDemand = 0;
    String demandUnit = 'Copies';
    bool foundDemand = false;

    for (var r in report.rows) {
      final l = r.cells.first.toLowerCase();
      if ((l.contains('net demand') && l.contains('copies')) || l.contains('total no. of copies')) {
        final v = parseCellNum(r.cells.length > summaryColIdx ? r.cells[summaryColIdx] : r.cells.last);
        if (v != null && v > 0) {
          totalNetDemand = v;
          demandUnit = 'Copies';
          foundDemand = true;
          if (r.cells.first.toUpperCase().contains('GRAND')) break;
        }
      } else if (l.contains('shirt material') || l.contains('total cloth') || (l.contains('requirement') && l.contains('(m)'))) {
        final v = parseCellNum(r.cells.length > summaryColIdx ? r.cells[summaryColIdx] : r.cells.last);
        if (v != null && v > 0) {
          totalNetDemand += v;
          demandUnit = 'Mtrs';
          foundDemand = true;
        }
      }
    }

    double totalGrossDemand = 0;
    bool foundGross = false;

    for (var r in report.rows) {
      final l = r.cells.first.toLowerCase();
      if (l.contains('gross') && (l.contains('copies') || l.contains('buffer') || l.contains('(m)'))) {
        final v = parseCellNum(r.cells.length > summaryColIdx ? r.cells[summaryColIdx] : r.cells.last);
        if (v != null && v > 0) {
          totalGrossDemand = v;
          foundGross = true;
          if (r.cells.first.toUpperCase().contains('GRAND')) break;
        }
      }
    }

    double totalCost = 0;
    bool foundCost = false;

    for (var r in report.rows) {
      final l = r.cells.first.toLowerCase();
      if (l.contains('gross demand (₹)') ||
          l.contains('financial demand') ||
          l.contains('total cost') ||
          l.contains('grand total (rs.)') ||
          l.contains('grand total cost') ||
          l.contains('total uniform stitching charges') ||
          l.contains('state grand total cost') ||
          l.contains('expenditure')) {
        final v = parseCellNum(r.cells.length > summaryColIdx ? r.cells[summaryColIdx] : r.cells.last);
        if (v != null && v > 0) {
          totalCost = v;
          foundCost = true;
          if (r.cells.first.toUpperCase().contains('GRAND')) break;
        }
      }
    }

    final kpis = <_ReportKPICardData>[];
    if (foundBeneficiaries && totalBeneficiaries > 0) {
      kpis.add(_ReportKPICardData(
        label: 'Total Beneficiaries',
        value: NumberFormat('#,##,###', 'en_IN').format(totalBeneficiaries.toInt()),
        subtitle: 'Eligible Students',
        icon: Icons.groups_rounded,
        accentColor: const Color(0xFF2563EB),
        bgColor: const Color(0xFFEFF6FF),
      ));
    }
    if (foundDemand && totalNetDemand > 0) {
      kpis.add(_ReportKPICardData(
        label: 'Net Entitlement',
        value: '${NumberFormat('#,##,###', 'en_IN').format(totalNetDemand.toInt())} $demandUnit',
        subtitle: 'Base Allocation',
        icon: demandUnit == 'Mtrs' ? Icons.straighten_rounded : Icons.menu_book_rounded,
        accentColor: const Color(0xFF0D9488),
        bgColor: const Color(0xFFF0FDFA),
      ));
    }
    if (foundGross && totalGrossDemand > 0) {
      kpis.add(_ReportKPICardData(
        label: 'Gross with Buffer',
        value: '${NumberFormat('#,##,###', 'en_IN').format(totalGrossDemand.toInt())} $demandUnit',
        subtitle: 'Statutory Safety Stock',
        icon: Icons.shield_outlined,
        accentColor: const Color(0xFFD97706),
        bgColor: const Color(0xFFFFFBEB),
      ));
    }
    if (foundCost && totalCost > 0) {
      kpis.add(_ReportKPICardData(
        label: 'Financial Outlay',
        value: '₹ ${NumberFormat('#,##,###', 'en_IN').format(totalCost.round())}',
        subtitle: 'Sanctioned Budget',
        icon: Icons.currency_rupee_rounded,
        accentColor: const Color(0xFF059669),
        bgColor: const Color(0xFFECFDF5),
      ));
    }

    if (kpis.length < 2) {
      kpis.clear();
      kpis.add(_ReportKPICardData(
        label: 'Total Line Items',
        value: '${report.rows.length} Rows',
        subtitle: 'Active Data Records',
        icon: Icons.table_chart_rounded,
        accentColor: const Color(0xFF2563EB),
        bgColor: const Color(0xFFEFF6FF),
      ));
      kpis.add(_ReportKPICardData(
        label: 'Coverage Metrics',
        value: '${report.headers.length} Columns',
        subtitle: 'Standard Parameters',
        icon: Icons.view_column_rounded,
        accentColor: const Color(0xFF0D9488),
        bgColor: const Color(0xFFF0FDFA),
      ));
      kpis.add(_ReportKPICardData(
        label: 'Academic Session',
        value: _activeAyName,
        subtitle: 'Target Session',
        icon: Icons.calendar_today_rounded,
        accentColor: const Color(0xFFD97706),
        bgColor: const Color(0xFFFFFBEB),
      ));
      kpis.add(_ReportKPICardData(
        label: 'Calculation Mode',
        value: _isActualMode ? 'Actual Sanction' : 'Estimation',
        subtitle: 'Directorate Scope',
        icon: Icons.tune_rounded,
        accentColor: const Color(0xFF059669),
        bgColor: const Color(0xFFECFDF5),
      ));
    }

    return kpis;
  }

  Widget _buildKPICard(_ReportKPICardData kpi) {
    return Container(
      constraints: const BoxConstraints(minWidth: 190, maxWidth: 250),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: kpi.bgColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(kpi.icon, size: 20, color: kpi.accentColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  kpi.label.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.4,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  kpi.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: kpi.accentColor,
                  ),
                ),
                Text(
                  kpi.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.grey.shade500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatTableCellValue(String rawVal, String rowHeader, int colIdx) {
    final trimmed = rawVal.trim();
    if (trimmed.isEmpty || trimmed == '—' || trimmed == '-') return trimmed;
    if (colIdx == 0) return rawVal;

    final dVal = double.tryParse(trimmed);
    if (dVal == null) return rawVal;

    final rowUpper = rowHeader.toUpperCase();
    final isCurrency = rowUpper.contains('₹') ||
        rowUpper.contains('COST') ||
        rowUpper.contains('AMOUNT') ||
        rowUpper.contains('FINANCIAL') ||
        rowUpper.contains('EXPENDITURE') ||
        rowUpper.contains('RATE') ||
        rowUpper.contains('PRICE') ||
        rowUpper.contains('CHARGES');

    if (isCurrency) {
      if (dVal % 1 == 0) {
        return '₹ ${NumberFormat('#,##,###', 'en_IN').format(dVal.toInt())}';
      } else {
        return '₹ ${NumberFormat('#,##,##0.00', 'en_IN').format(dVal)}';
      }
    } else {
      if (dVal % 1 == 0) {
        return NumberFormat('#,##,###', 'en_IN').format(dVal.toInt());
      } else {
        return NumberFormat('#,##,##0.##', 'en_IN').format(dVal);
      }
    }
  }

  Future<void> _showReportPreview(int annexureNum) async {
    if (annexureNum == 16 || annexureNum == 17 || annexureNum == 18 || annexureNum == 19 || annexureNum == 20 || annexureNum == 22 || annexureNum == 23 || annexureNum == 24 || annexureNum == 26 || annexureNum == 27 || annexureNum == 28) {
      _openOfficialStatementView(annexureNum);
      return;
    }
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
                    if (annexureNum == 5) ...[
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            const Text(
                              'Notebook Type: ',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryNavy,
                              ),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('Exercise Only'),
                              selected: _annexureVNotebookType == 'Exercise',
                              selectedColor: Colors.blue.shade100,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _annexureVNotebookType == 'Exercise'
                                    ? Colors.blue.shade900
                                    : Colors.black87,
                              ),
                              onSelected: (val) async {
                                if (val) {
                                  _annexureVNotebookType = 'Exercise';
                                  final newRep = await _generateReportData(5);
                                  setDialogState(() => report = newRep);
                                }
                              },
                            ),
                            const SizedBox(width: 6),
                            ChoiceChip(
                              label: const Text('Cursive Only'),
                              selected: _annexureVNotebookType == 'Cursive',
                              selectedColor: Colors.purple.shade100,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _annexureVNotebookType == 'Cursive'
                                    ? Colors.purple.shade900
                                    : Colors.black87,
                              ),
                              onSelected: (val) async {
                                if (val) {
                                  _annexureVNotebookType = 'Cursive';
                                  final newRep = await _generateReportData(5);
                                  setDialogState(() => report = newRep);
                                }
                              },
                            ),
                            const SizedBox(width: 6),
                            ChoiceChip(
                              label: const Text('Combined All'),
                              selected: _annexureVNotebookType == 'Combined',
                              selectedColor: Colors.teal.shade100,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _annexureVNotebookType == 'Combined'
                                    ? Colors.teal.shade900
                                    : Colors.black87,
                              ),
                              onSelected: (val) async {
                                if (val) {
                                  _annexureVNotebookType = 'Combined';
                                  final newRep = await _generateReportData(5);
                                  setDialogState(() => report = newRep);
                                }
                              },
                            ),
                            const SizedBox(width: 16),
                            Container(
                              height: 20,
                              width: 1.5,
                              color: Colors.grey.shade300,
                            ),
                            const SizedBox(width: 16),
                            const Text(
                              'Caste: ',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryNavy,
                              ),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('Combined (OEBC + SC)'),
                              selected: _annexureVCasteFilter == 'Combined' ||
                                  _annexureVCasteFilter == 'All',
                              selectedColor: Colors.indigo.shade100,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: (_annexureVCasteFilter == 'Combined' ||
                                        _annexureVCasteFilter == 'All')
                                    ? Colors.indigo.shade900
                                    : Colors.black87,
                              ),
                              onSelected: (val) async {
                                if (val) {
                                  _annexureVCasteFilter = 'Combined';
                                  final newRep = await _generateReportData(5);
                                  setDialogState(() => report = newRep);
                                }
                              },
                            ),
                            const SizedBox(width: 6),
                            ChoiceChip(
                              label: const Text('OEBC Only'),
                              selected: _annexureVCasteFilter == 'OEBC',
                              selectedColor: Colors.teal.shade100,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _annexureVCasteFilter == 'OEBC'
                                    ? Colors.teal.shade900
                                    : Colors.black87,
                              ),
                              onSelected: (val) async {
                                if (val) {
                                  _annexureVCasteFilter = 'OEBC';
                                  final newRep = await _generateReportData(5);
                                  setDialogState(() => report = newRep);
                                }
                              },
                            ),
                            const SizedBox(width: 6),
                            ChoiceChip(
                              label: const Text('SC Only'),
                              selected: _annexureVCasteFilter == 'SC',
                              selectedColor: Colors.deepOrange.shade100,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _annexureVCasteFilter == 'SC'
                                    ? Colors.deepOrange.shade900
                                    : Colors.black87,
                              ),
                              onSelected: (val) async {
                                if (val) {
                                  _annexureVCasteFilter = 'SC';
                                  final newRep = await _generateReportData(5);
                                  setDialogState(() => report = newRep);
                                }
                              },
                            ),
                            const SizedBox(width: 6),
                            ChoiceChip(
                              label: const Text('Split Matrix (All 4)'),
                              selected: _annexureVCasteFilter == 'Split',
                              selectedColor: Colors.grey.shade300,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _annexureVCasteFilter == 'Split'
                                    ? Colors.grey.shade900
                                    : Colors.black87,
                              ),
                              onSelected: (val) async {
                                if (val) {
                                  _annexureVCasteFilter = 'Split';
                                  final newRep = await _generateReportData(5);
                                  setDialogState(() => report = newRep);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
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
                    Builder(
                      builder: (context) {
                        final kpis = _extractReportKPIs(filteredReport);
                        if (kpis.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: kpis
                                  .map(
                                    (kpi) => Padding(
                                      padding: const EdgeInsets.only(right: 12),
                                      child: _buildKPICard(kpi),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                        );
                      },
                    ),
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
                                      .asMap()
                                      .entries
                                      .map(
                                        (hEntry) {
                                          final idx = hEntry.key;
                                          final h = hEntry.value;
                                          final isSummaryCol = h.toUpperCase().contains('TOTAL') ||
                                              h.toUpperCase().contains('COST') ||
                                              h.toUpperCase().contains('AMOUNT');
                                          return DataColumn(
                                            label: Align(
                                              alignment: idx == 0 ? Alignment.centerLeft : Alignment.centerRight,
                                              child: Text(
                                                h,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 12,
                                                  color: isSummaryCol ? Colors.indigo.shade900 : AppTheme.primaryNavy,
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      )
                                      .toList(),
                                  rows: filteredReport.rows.asMap().entries.map((entry) {
                                    final rowIndex = entry.key;
                                    final r = entry.value;
                                    final firstCell = r.cells.isNotEmpty ? r.cells.first.trim() : '';
                                    final firstCellUpper = firstCell.toUpperCase();
                                    final isOnlyFirstNonEmpty = r.cells.length > 1 &&
                                        r.cells.skip(1).every((c) => c.trim().isEmpty);

                                    final isSectionHeader = firstCell.startsWith('===') ||
                                        (isOnlyFirstNonEmpty &&
                                            firstCell.isNotEmpty &&
                                            !firstCellUpper.contains('TOTAL') &&
                                            (firstCellUpper.startsWith('BOYS') ||
                                                firstCellUpper.startsWith('GIRLS') ||
                                                firstCellUpper.startsWith('COMBINED') ||
                                                firstCellUpper.startsWith('STAGE') ||
                                                firstCellUpper.contains('DEMOGRAPHIC') ||
                                                firstCellUpper.contains('CATEGORY') ||
                                                firstCellUpper.contains('SECTION')));

                                    final isGrandTotalRow = !isSectionHeader &&
                                        (firstCellUpper.contains('GRAND TOTAL') ||
                                            firstCellUpper.contains('OVERALL TOTAL') ||
                                            firstCellUpper.startsWith('STATE GRAND TOTAL'));

                                    final isSubTotalRow = !isSectionHeader &&
                                        !isGrandTotalRow &&
                                        (firstCellUpper.contains('TOTAL') ||
                                            firstCellUpper.contains('SUBTOTAL') ||
                                            firstCellUpper.contains('SUB-TOTAL'));

                                    Color? rowColor;
                                    if (isSectionHeader) {
                                      rowColor = AppTheme.primaryNavy;
                                    } else if (isGrandTotalRow) {
                                      rowColor = const Color(0xFFDCFCE7); // Soft fresh emerald
                                    } else if (isSubTotalRow) {
                                      rowColor = const Color(0xFFFEF3C7); // Warm amber
                                    } else {
                                      rowColor = (rowIndex % 2 == 0)
                                          ? Colors.white
                                          : const Color(0xFFF8FAFC); // Zebra striping
                                    }

                                    final targetLen = filteredReport.headers.length;
                                    List<String> cells = List<String>.from(r.cells);
                                    if (cells.length < targetLen) {
                                      cells.addAll(List.filled(targetLen - cells.length, ''));
                                    } else if (cells.length > targetLen) {
                                      cells = cells.sublist(0, targetLen);
                                    }

                                    return DataRow(
                                      color: WidgetStateProperty.all(rowColor),
                                      cells: cells.asMap().entries.map((cEntry) {
                                        final colIdx = cEntry.key;
                                        final c = cEntry.value;

                                        if (isSectionHeader) {
                                          if (colIdx == 0) {
                                            final cleanTitle = firstCell.replaceAll('===', '').trim();
                                            final icon = firstCellUpper.contains('BOY')
                                                ? Icons.boy_rounded
                                                : firstCellUpper.contains('GIRL')
                                                    ? Icons.girl_rounded
                                                    : (firstCellUpper.contains('COMBINED') ||
                                                            firstCellUpper.contains('ALL'))
                                                        ? Icons.groups_rounded
                                                        : Icons.folder_special_rounded;
                                            return DataCell(
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.all(4),
                                                    decoration: BoxDecoration(
                                                      color: Colors.white.withValues(alpha: 0.15),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Icon(icon, color: Colors.amber.shade300, size: 16),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Text(
                                                    cleanTitle,
                                                    style: const TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight: FontWeight.w800,
                                                      color: Colors.white,
                                                      letterSpacing: 0.8,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          } else {
                                            return const DataCell(Text(''));
                                          }
                                        }

                                        if (colIdx == 0) {
                                          if (isGrandTotalRow) {
                                            return DataCell(
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(Icons.verified_rounded,
                                                      color: Color(0xFF15803D), size: 16),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    firstCell,
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w900,
                                                      color: Color(0xFF15803D),
                                                      letterSpacing: 0.4,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          } else if (isSubTotalRow) {
                                            return DataCell(
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(Icons.functions_rounded,
                                                      color: Color(0xFFB45309), size: 15),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    firstCell,
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w800,
                                                      color: Color(0xFF92400E),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          }
                                        }

                                        final formattedText = _formatTableCellValue(c, firstCell, colIdx);
                                        final isNum = double.tryParse(c.trim()) != null;

                                        Color textColor;
                                        FontWeight textWeight;
                                        if (isGrandTotalRow) {
                                          textColor = const Color(0xFF15803D);
                                          textWeight = FontWeight.w900;
                                        } else if (isSubTotalRow) {
                                          textColor = const Color(0xFF92400E);
                                          textWeight = FontWeight.w800;
                                        } else {
                                          textColor = AppTheme.textMain;
                                          textWeight = (colIdx == 0) ? FontWeight.w600 : FontWeight.normal;
                                        }

                                        return DataCell(
                                          Align(
                                            alignment: (colIdx > 0 && isNum)
                                                ? Alignment.centerRight
                                                : Alignment.centerLeft,
                                            child: Text(
                                              formattedText,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: textWeight,
                                                color: textColor,
                                              ),
                                            ),
                                          ),
                                        );
                                      }).toList(),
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
                            try {
                              final path = await _reportService.exportReportToExcel(
                                filteredReport,
                              );
                              if (mounted) {
                                if (path.isNotEmpty) {
                                  setState(() {
                                    _lastSavedFilePath = path;
                                  });
                                  AppSnackBar.showFileSaved(
                                    context,
                                    title: 'Report saved to Excel:',
                                    filePath: path,
                                  );
                                } else {
                                  AppSnackBar.showCancelled(context);
                                }
                              }
                            } catch (e) {
                              if (mounted) AppSnackBar.showError(context, 'Export failed: $e');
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
                            try {
                              final path = await _reportService.exportReportToCsv(
                                filteredReport,
                              );
                              if (mounted) {
                                if (path.isNotEmpty) {
                                  setState(() {
                                    _lastSavedFilePath = path;
                                  });
                                  AppSnackBar.showFileSaved(
                                    context,
                                    title: 'Report saved to CSV:',
                                    filePath: path,
                                  );
                                } else {
                                  AppSnackBar.showCancelled(context);
                                }
                              }
                            } catch (e) {
                              if (mounted) AppSnackBar.showError(context, 'Export failed: $e');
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
                            type: IndentStatementType.cursiveNotebook,
                            isModal: true,
                            initialAcademicYearId: _activeAyId,
                            initialCommunity: _tbCommunity,
                            initialBufferPct: _schemeBufferPct,
                            initialBookDiscountPct: _bookDiscountPct,
                            initialStandardRange: _tbStandardRange,
                            initialSchoolTypeFilter: _schoolTypeFilter,
                            initialExcludedBookIds: _excludedNotebookIds,
                            initialIsActual: isActual,
                          )
                        : annexureNum == 21
                            ? OfficialIndentStatementScreen(
                                type: IndentStatementType.exerciseNotebook,
                                isModal: true,
                                initialAcademicYearId: _activeAyId,
                                initialCommunity: _tbCommunity,
                                initialBufferPct: _schemeBufferPct,
                                initialBookDiscountPct: _bookDiscountPct,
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
                                initialBufferPct: _schemeBufferPct,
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
                                    : annexureNum == 16
                                        ? SchoolWiseClothReportScreen(
                                            isModal: true,
                                            initialAcademicYearId: _activeAyId,
                                            initialUniformSetCount: _uniformSetCount,
                                            initialIsActual: isActual,
                                            initialRegionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
                                            initialZoneFilter: _zoneFilter != 'All Zones' ? _zoneFilter : null,
                                          )
                                        : annexureNum == 17
                                            ? SchoolWisePiecesReportScreen(
                                                isModal: true,
                                                initialType: SchoolWisePiecesType.samacheer,
                                                initialAcademicYearId: _activeAyId,
                                                initialIsActual: isActual,
                                                initialRegionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
                                                initialZoneFilter: _zoneFilter != 'All Zones' ? _zoneFilter : null,
                                              )
                                            : annexureNum == 18
                                                ? SchoolWisePiecesReportScreen(
                                                    isModal: true,
                                                    initialType: SchoolWisePiecesType.ncert,
                                                    initialAcademicYearId: _activeAyId,
                                                    initialIsActual: isActual,
                                                    initialRegionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
                                                    initialZoneFilter: _zoneFilter != 'All Zones' ? _zoneFilter : null,
                                                  )
                                                : annexureNum == 19
                                                    ? SchoolWisePiecesReportScreen(
                                                        isModal: true,
                                                        initialType: SchoolWisePiecesType.cursiveNotebook,
                                                        initialAcademicYearId: _activeAyId,
                                                        initialIsActual: isActual,
                                                        initialRegionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
                                                        initialZoneFilter: _zoneFilter != 'All Zones' ? _zoneFilter : null,
                                                      )
                                                    : annexureNum == 20
                                                        ? SchoolWisePiecesReportScreen(
                                                            isModal: true,
                                                            initialType: SchoolWisePiecesType.exerciseNotebook,
                                                            initialAcademicYearId: _activeAyId,
                                                            initialIsActual: isActual,
                                                            initialRegionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
                                                            initialZoneFilter: _zoneFilter != 'All Zones' ? _zoneFilter : null,
                                                          )
                                                    : annexureNum == 22
                                                        ? const SchemeFinancialAbstractScreen(
                                                            isModal: true,
                                                          )
                                                    : annexureNum == 23
                                                        ? const ItemWiseIndentScreen(
                                                            isModal: true,
                                                          )
                                                    : annexureNum == 24
                                                        ? SchoolWisePiecesReportScreen(
                                                            isModal: true,
                                                            initialType: SchoolWisePiecesType.shoesAndBags,
                                                            initialAcademicYearId: _activeAyId,
                                                            initialIsActual: isActual,
                                                            initialRegionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
                                                            initialZoneFilter: _zoneFilter != 'All Zones' ? _zoneFilter : null,
                                                          )
                                                    : annexureNum == 25
                                                        ? OfficialIndentStatementScreen(
                                                            type: IndentStatementType.shoesAndBags,
                                                            isModal: true,
                                                            initialAcademicYearId: _activeAyId,
                                                            initialCommunity: _tbCommunity,
                                                            initialBufferPct: _schemeBufferPct,
                                                            initialIsActual: isActual,
                                                          )
                                                    : annexureNum == 26
                                                        ? SanctionReportScreen(
                                                            schemeType: SanctionSchemeType.shoesAndBags,
                                                            isModal: true,
                                                            initialAcademicYearId: _activeAyId,
                                                            initialIsActual: isActual,
                                                          )
                                                    : annexureNum == 27
                                                        ? SchoolWisePiecesReportScreen(
                                                            isModal: true,
                                                            initialType: SchoolWisePiecesType.vocationalTextbook,
                                                            initialAcademicYearId: _activeAyId,
                                                            initialIsActual: isActual,
                                                            initialRegionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
                                                            initialZoneFilter: _zoneFilter != 'All Zones' ? _zoneFilter : null,
                                                          )
                                                    : annexureNum == 28
                                                        ? OfficialIndentStatementScreen(
                                                            type: IndentStatementType.vocational,
                                                            isModal: true,
                                                            initialAcademicYearId: _activeAyId,
                                                            initialCommunity: _tbCommunity,
                                                            initialBufferPct: _schemeBufferPct,
                                                            initialIsActual: isActual,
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
      if (annexureNum == 23 && _activeAyId != null) {
        final List<ItemWiseIndentReportData> allSheets = [];
        for (var cat in ItemWiseCategory.values) {
          final d = await _reportService.generateItemWiseIndentReportData(
            academicYearId: _activeAyId!,
            category: cat,
            bufferPct: _schemeBufferPct,
            regionFilter: _regionFilter != 'All Regions' ? _regionFilter : '',
            schoolTypeFilter: _schoolTypeFilter != 'All School Types' ? _schoolTypeFilter : '',
            isActual: isActual,
          );
          allSheets.add(d);
        }
        path = await _excelService.exportMasterItemWiseIndentWorkbook(allSheets);
      } else if (annexureNum == 22 && _activeAyId != null) {
        final allStmts = <SchemeAbstractCategory, SchemeFinancialAbstractStatement>{};
        for (var cat in SchemeAbstractCategory.values) {
          allStmts[cat] = await _reportService.generateSchemeFinancialAbstractReport(
            academicYearId: _activeAyId!,
            category: cat,
            discountPct: (cat == SchemeAbstractCategory.samacheerTextbooks ||
                    cat == SchemeAbstractCategory.ncertTextbooks)
                ? _bookDiscountPct
                : 0.0,
            schoolTypeFilter: _schoolTypeFilter != 'All School Types' ? _schoolTypeFilter : '',
            isActual: isActual,
          );
        }
        path = await _excelService.generateAllSchemeFinancialAbstractsExcel(
          allStmts,
          _activeAyName,
        );
      } else if (annexureNum == 10 && _activeAyId != null) {
        final rep = await _reportService.generateOfficialClothMaterialRequirementReport(
          _activeAyId!,
          uniformSetCount: _uniformSetCount,
          bufferPct: _schemeBufferPct,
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
      } else if (annexureNum == 26 && _activeAyId != null) {
        final rep = await _sanctionService.generateOfficialShoeBagSanctionReport(
          _activeAyId!,
          isActual: isActual,
        );
        path = await _excelService.generateOfficialSanctionReportExcel(
          rep,
          categoryTab: _tbCommunity != 'All Categories' ? _tbCommunity : null,
        );
      } else if (annexureNum == 16 && _activeAyId != null) {
        final rep = await _reportService.generateSchoolWiseClothRequirementReport(
          _activeAyId!,
          uniformSetCount: _uniformSetCount,
          schoolTypeFilter: _schoolTypeFilter != 'All School Types' ? _schoolTypeFilter : null,
          isActual: isActual,
          regionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
          zoneFilter: _zoneFilter != 'All Zones' ? _zoneFilter : null,
        );
        path = await _excelService.generateSchoolWiseClothRequirementExcel(
          rep,
          regionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
          zoneFilter: _zoneFilter != 'All Zones' ? _zoneFilter : null,
        );
      } else if ((annexureNum == 17 || annexureNum == 18 || annexureNum == 19 || annexureNum == 20 || annexureNum == 24 || annexureNum == 27) && _activeAyId != null) {
        final pType = annexureNum == 17
            ? SchoolWisePiecesType.samacheer
            : (annexureNum == 18
                ? SchoolWisePiecesType.ncert
                : (annexureNum == 19
                    ? SchoolWisePiecesType.cursiveNotebook
                    : (annexureNum == 20
                        ? SchoolWisePiecesType.exerciseNotebook
                        : (annexureNum == 27
                            ? SchoolWisePiecesType.vocationalTextbook
                            : SchoolWisePiecesType.shoesAndBags))));
        final rep = await _reportService.generateSchoolWisePiecesRequirementReport(
          academicYearId: _activeAyId!,
          reportType: pType,
          schoolTypeFilter: _schoolTypeFilter != 'All School Types' ? _schoolTypeFilter : null,
          isActual: isActual,
          regionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
          zoneFilter: _zoneFilter != 'All Zones' ? _zoneFilter : null,
        );
        path = await _excelService.generateSchoolWisePiecesRequirementExcel(
          rep,
          regionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
          zoneFilter: _zoneFilter != 'All Zones' ? _zoneFilter : null,
        );
      } else {
        final report = await _generateReportData(annexureNum);
        path = await _reportService.exportReportToExcel(report);
      }

      if (path.isNotEmpty && mounted) {
        setState(() {
          _lastSavedFilePath = path;
        });
        AppSnackBar.showFileSaved(
          context,
          title: 'Report saved to Excel:',
          filePath: path,
        );
      } else if (mounted) {
        AppSnackBar.showCancelled(context);
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, 'Export Error: $e');
      }
    }
  }

  Future<void> _exportAnnexureCsv(int annexureNum) async {
    try {
      final isActual = _isActualMode;
      String path = '';
      if ((annexureNum == 17 ||
              annexureNum == 18 ||
              annexureNum == 19 ||
              annexureNum == 20 ||
              annexureNum == 24 ||
              annexureNum == 27) &&
          _activeAyId != null) {
        final pType = annexureNum == 17
            ? SchoolWisePiecesType.samacheer
            : (annexureNum == 18
                ? SchoolWisePiecesType.ncert
                : (annexureNum == 19
                    ? SchoolWisePiecesType.cursiveNotebook
                    : (annexureNum == 20
                        ? SchoolWisePiecesType.exerciseNotebook
                        : (annexureNum == 27
                            ? SchoolWisePiecesType.vocationalTextbook
                            : SchoolWisePiecesType.shoesAndBags))));
        final rep = await _reportService.generateSchoolWisePiecesRequirementReport(
          academicYearId: _activeAyId!,
          reportType: pType,
          schoolTypeFilter: _schoolTypeFilter != 'All School Types' ? _schoolTypeFilter : null,
          isActual: isActual,
          regionFilter: _regionFilter != 'All Regions' ? _regionFilter : null,
          zoneFilter: _zoneFilter != 'All Zones' ? _zoneFilter : null,
        );
        path = await _reportService.exportSchoolWisePiecesReportToCsv(rep);
      } else {
        final report = await _generateReportData(annexureNum);
        path = await _reportService.exportReportToCsv(report);
      }
      if (path.isNotEmpty && mounted) {
        setState(() {
          _lastSavedFilePath = path;
        });
        AppSnackBar.showFileSaved(
          context,
          title: 'Report saved to CSV:',
          filePath: path,
        );
      } else if (mounted) {
        AppSnackBar.showCancelled(context);
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, 'Export Error: $e');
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
                        value: const [
                          0, -6, -1, -2, -3, -5, -4, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28
                        ].contains(_categoryFilter)
                            ? _categoryFilter
                            : 0,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryNavy,
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 0,
                            child: Text('🌟 All Reports (${_getCategoryCount(0)})'),
                          ),
                          DropdownMenuItem(
                            value: -6,
                            child: Text('🏛️ Statutory Annexures (I–VI) (${_getCategoryCount(-6)})'),
                          ),
                          DropdownMenuItem(
                            value: -1,
                            child: Text('🧵 Uniform & Stitching (${_getCategoryCount(-1)})'),
                          ),
                          DropdownMenuItem(
                            value: -2,
                            child: Text('📚 Textbooks & Vocational (${_getCategoryCount(-2)})'),
                          ),
                          DropdownMenuItem(
                            value: -3,
                            child: Text('📓 Notebooks (${_getCategoryCount(-3)})'),
                          ),
                          DropdownMenuItem(
                            value: -5,
                            child: Text('👟 Shoes & Bags (${_getCategoryCount(-5)})'),
                          ),
                          DropdownMenuItem(
                            value: -4,
                            child: Text('📊 Financial & Master (${_getCategoryCount(-4)})'),
                          ),
                          ..._allReportMetadata.map((r) => DropdownMenuItem(
                            value: r.annexureNum,
                            child: Text('${r.title} - ${r.subtitle}'),
                          )),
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

            // Category Quick Tabs with Dynamic Counts
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildCategoryChip('🌟 All Reports (${_getCategoryCount(0)})', 0),
                  const SizedBox(width: 8),
                  _buildCategoryChip('🏛️ Statutory Annexures (${_getCategoryCount(-6)})', -6),
                  const SizedBox(width: 8),
                  _buildCategoryChip('🧵 Uniform & Stitching (${_getCategoryCount(-1)})', -1),
                  const SizedBox(width: 8),
                  _buildCategoryChip('📚 Textbooks (${_getCategoryCount(-2)})', -2),
                  const SizedBox(width: 8),
                  _buildCategoryChip('📓 Notebooks (${_getCategoryCount(-3)})', -3),
                  const SizedBox(width: 8),
                  _buildCategoryChip('👟 Shoes & Bags (${_getCategoryCount(-5)})', -5),
                  const SizedBox(width: 8),
                  _buildCategoryChip('📊 Financial & Master (${_getCategoryCount(-4)})', -4),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Grid of Annexures & Reports (Ordered dynamically)
            Builder(
              builder: (context) {
                final displayedReports = _allReportMetadata
                    .where((r) => r.matchesCategory(_categoryFilter) && r.matchesSearch(_searchQuery))
                    .toList();

                if (displayedReports.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.search_off_rounded, size: 48, color: Colors.grey.shade400),
                          const SizedBox(height: 12),
                          Text(
                            'No reports found matching "$_searchQuery"',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.grey.shade600),
                          ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            icon: const Icon(Icons.clear, size: 16),
                            label: const Text('Clear Filter / Search'),
                            onPressed: () {
                              setState(() {
                                _categoryFilter = 0;
                                _searchQuery = '';
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    childAspectRatio: 1.8,
                  ),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: displayedReports.length,
                  itemBuilder: (context, index) {
                    final r = displayedReports[index];
                    return _buildReportCard(
                      title: r.title,
                      subtitle: r.subtitle,
                      desc: r.desc,
                      icon: r.icon,
                      annexureNum: r.annexureNum,
                    );
                  },
                );
              },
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
                if (annexureNum == 7 ||
                    annexureNum == 8 ||
                    annexureNum == 9 ||
                    annexureNum == 10 ||
                    annexureNum == 11 ||
                    annexureNum == 12 ||
                    annexureNum == 15 ||
                    annexureNum == 16 ||
                    annexureNum == 17 ||
                    annexureNum == 18 ||
                    annexureNum == 19 ||
                    annexureNum == 20 ||
                    annexureNum == 21 ||
                    annexureNum == 22 ||
                    annexureNum == 23 ||
                    annexureNum == 24 ||
                    annexureNum == 25 ||
                    annexureNum == 26 ||
                    annexureNum == 28)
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
                  label: Text(((annexureNum >= 7 && annexureNum <= 12) ||
                          annexureNum == 21 ||
                          annexureNum == 25 ||
                          annexureNum == 26 ||
                          annexureNum == 28)
                      ? 'Preview Table'
                      : 'View Report'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ((annexureNum >= 7 && annexureNum <= 12) ||
                            annexureNum == 21 ||
                            annexureNum == 25 ||
                            annexureNum == 26 ||
                            annexureNum == 28)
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
