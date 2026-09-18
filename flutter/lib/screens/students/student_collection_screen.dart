import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../repositories/academic_year_repository.dart';
import '../../repositories/region_repository.dart';
import '../../repositories/school_repository.dart';
import '../../repositories/student_repository.dart';
import '../../repositories/zone_repository.dart';
import '../../services/excel_service.dart';
import '../../services/statistics_print_service.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/print_share_statistics_button.dart';
import '../../widgets/horizontal_table_nav_wrapper.dart';

class StudentCollectionScreen extends StatefulWidget {
  const StudentCollectionScreen({super.key});

  @override
  State<StudentCollectionScreen> createState() =>
      _StudentCollectionScreenState();
}

class _StudentCollectionScreenState extends State<StudentCollectionScreen> {
  final StudentRepository _studentRepo = StudentRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();
  final RegionRepository _regionRepo = RegionRepository();
  final ZoneRepository _zoneRepo = ZoneRepository();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();
  final ExcelService _excelService = ExcelService();

  List<RegionItem> _regions = [];
  List<ZoneItem> _zones = [];
  List<SchoolItem> _schools = [];
  List<CasteCategoryItem> _casteCategories = [];
  List<ClassLevelItem> _classLevels = [];

  RegionItem? _selectedRegion;
  ZoneItem? _selectedZone;
  SchoolItem? _selectedSchool;
  String _selectedClassFilter = 'All Classes';
  String _schoolSortOrder = 'asc'; // 'asc' for A->Z, 'desc' for Z->A

  int? _activeAyId;
  String _activeAyName = '';

  List<StudentCountRow> _rows = [];
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isSaved = false;

  @override
  void initState() {
    super.initState();
    _initData();
  }

  List<AcademicYear> _ayList = [];

  Future<void> _initData() async {
    setState(() => _isLoading = true);
    final ays = await _ayRepo.getAllAcademicYears();
    final ay = await _ayRepo.getActiveAcademicYear();
    final regions = await _regionRepo.getRegions();
    final zones = await _zoneRepo.getZones();
    final schools = await _schoolRepo.getSchools();
    final castes = await _studentRepo.getCasteCategories();
    final classLevels = await _studentRepo.getClassLevels();

    if (ay != null) {
      _activeAyId = ay.id;
      _activeAyName = ay.name;
    } else if (ays.isNotEmpty) {
      _activeAyId = ays.first.id;
      _activeAyName = ays.first.name;
    }

    _ayList = ays;
    _regions = regions;
    _zones = zones;
    _schools = schools;
    _casteCategories = castes;
    _classLevels = classLevels;

    if (_schools.isNotEmpty) {
      _selectedSchool = _schools.first;
      final z = _zones.where((z) => z.id == _selectedSchool!.zoneId).firstOrNull;
      if (z != null) {
        _selectedZone = z;
        _selectedRegion = _regions.where((r) => r.id == z.regionId).firstOrNull;
      }
      await _loadMatrix();
    } else {
      setState(() => _isLoading = false);
    }
  }

  List<ZoneItem> get _filteredZones {
    if (_selectedRegion == null) return _zones;
    return _zones.where((z) => z.regionId == _selectedRegion!.id).toList();
  }

  List<SchoolItem> get _filteredSchools {
    List<SchoolItem> list;
    if (_selectedZone != null) {
      list = _schools.where((s) => s.zoneId == _selectedZone!.id).toList();
    } else if (_selectedRegion != null) {
      final validZoneIds = _zones
          .where((z) => z.regionId == _selectedRegion!.id)
          .map((z) => z.id)
          .toSet();
      list = _schools.where((s) => validZoneIds.contains(s.zoneId)).toList();
    } else {
      list = _schools;
    }
    final seen = <int>{};
    final uniqueList = list.where((s) => seen.add(s.id)).toList();
    uniqueList.sort((a, b) {
      final cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return _schoolSortOrder == 'desc' ? -cmp : cmp;
    });
    return uniqueList;
  }

  List<StudentCountRow> get _displayedRows {
    if (_selectedClassFilter == 'All Classes') return _rows;
    return _rows.where((r) => r.className == _selectedClassFilter).toList();
  }

  Future<void> _loadMatrix() async {
    if (_activeAyId == null) {
      setState(() {
        _rows = [];
        _isLoading = false;
      });
      return;
    }
    setState(() => _isLoading = true);

    List<StudentCountRow> data;
    if (_selectedSchool != null) {
      data = await _studentRepo.getStudentCountsForSchool(
        schoolId: _selectedSchool!.id,
        academicYearId: _activeAyId!,
      );
    } else {
      final schoolIds = _filteredSchools.map((s) => s.id).toList();
      data = await _studentRepo.getStudentCountsForAllSchools(
        academicYearId: _activeAyId!,
        schoolIdsFilter: schoolIds.isNotEmpty ? schoolIds : [-1],
      );
    }

    setState(() {
      _rows = data;
      _isLoading = false;
    });
  }

  void _saveMatrix() async {
    if (_selectedSchool == null || _activeAyId == null) return;
    setState(() => _isSaving = true);

    await _studentRepo.saveStudentCountsMatrix(
      schoolId: _selectedSchool!.id,
      academicYearId: _activeAyId!,
      rows: _rows,
    );

    setState(() {
      _isSaving = false;
      _isSaved = true;
    });

    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _isSaved = false);
    });
  }

  Future<void> _showManualEditRowDialog(StudentCountRow row) async {
    final boysCtrl = TextEditingController(text: '${row.boysCount}');
    final girlsCtrl = TextEditingController(text: '${row.girlsCount}');

    final scMap = row.casteCounts[_scCategory.id] ?? {'boys': 0, 'girls': 0};
    final scB = TextEditingController(text: '${scMap['boys'] ?? 0}');
    final scG = TextEditingController(text: '${scMap['girls'] ?? 0}');

    final oebcMap = row.casteCounts[_oebcCategory.id] ?? {'boys': 0, 'girls': 0};
    final oebcB = TextEditingController(text: '${oebcMap['boys'] ?? 0}');
    final oebcG = TextEditingController(text: '${oebcMap['girls'] ?? 0}');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Manual Update: ${row.className}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: boysCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Total Boys (Auto/Manual)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: girlsCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Total Girls (Auto/Manual)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Caste Category Counts (SC & OEBC):',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: scB,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'SC Boys'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: scG,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'SC Girls'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: oebcB,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'OEBC Boys'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: oebcG,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'OEBC Girls',
                      ),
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
              setState(() {
                final scBVal = int.tryParse(scB.text) ?? 0;
                final scGVal = int.tryParse(scG.text) ?? 0;
                final oebcBVal = int.tryParse(oebcB.text) ?? 0;
                final oebcGVal = int.tryParse(oebcG.text) ?? 0;

                row.casteCounts[1] = {'boys': scBVal, 'girls': scGVal};
                row.casteCounts[2] = {'boys': oebcBVal, 'girls': oebcGVal};

                final autoB = scBVal + oebcBVal;
                final autoG = scGVal + oebcGVal;
                row.boysCount = autoB > 0
                    ? autoB
                    : (int.tryParse(boysCtrl.text) ?? 0);
                row.girlsCount = autoG > 0
                    ? autoG
                    : (int.tryParse(girlsCtrl.text) ?? 0);
              });
              Navigator.pop(ctx);
            },
            child: const Text('Save Changes'),
          ),
        ],
      ),
    );
  }

  CasteCategoryItem get _scCategory => _casteCategories.firstWhere(
        (c) => c.code.toUpperCase() == 'SC' || c.name.toUpperCase().contains('SCHEDULED'),
        orElse: () => CasteCategoryItem(id: 1, name: 'SC', code: 'SC'),
      );

  CasteCategoryItem get _oebcCategory => _casteCategories.firstWhere(
        (c) => c.code.toUpperCase() == 'OEBC' || c.name.toUpperCase().contains('OTHER') || c.name.toUpperCase().contains('OEBC'),
        orElse: () => CasteCategoryItem(id: 2, name: 'OEBC', code: 'OEBC'),
      );

  int get _grandTotalBoys => _displayedRows.fold(0, (sum, r) => sum + r.boysCount);
  int get _grandTotalGirls => _displayedRows.fold(0, (sum, r) => sum + r.girlsCount);
  int get _grandTotalStudents => _grandTotalBoys + _grandTotalGirls;

  int get _grandTotalScBoys => _displayedRows.fold(0, (sum, r) => sum + (r.casteCounts[_scCategory.id]?['boys'] ?? 0));
  int get _grandTotalScGirls => _displayedRows.fold(0, (sum, r) => sum + (r.casteCounts[_scCategory.id]?['girls'] ?? 0));
  int get _grandTotalOebcBoys => _displayedRows.fold(0, (sum, r) => sum + (r.casteCounts[_oebcCategory.id]?['boys'] ?? 0));
  int get _grandTotalOebcGirls => _displayedRows.fold(0, (sum, r) => sum + (r.casteCounts[_oebcCategory.id]?['girls'] ?? 0));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DashboardHeader(
              title: 'Student Census & Enrollment Collection Matrix',
              subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • STATUTORY STUDENT NOMINAL ROLLS',
              contextText: 'Session: $_activeAyName • Scope: ${_selectedSchool?.name ?? _selectedZone?.name ?? _selectedRegion?.name ?? "All Registered Schools"}',
              statusBadgeText: 'NOMINAL ROLLS ENTRY',
              statusBadgeColor: AppTheme.successGreen,
              leadingIcon: const Icon(Icons.groups_outlined, color: Colors.white, size: 24),
              actions: [
                PrintShareStatisticsButton(
                  onGetPayload: () {
                    final scopeLabel = _selectedSchool?.name ??
                        _selectedZone?.name ??
                        _selectedRegion?.name ??
                        'All Registered Schools';

                    int sumBoys = 0;
                    int sumGirls = 0;
                    int sumScBoys = 0;
                    int sumScGirls = 0;
                    int sumOebcBoys = 0;
                    int sumOebcGirls = 0;

                    final rowsData = _displayedRows.map((r) {
                      final scCategory = _casteCategories.firstWhere(
                        (c) => c.code == 'SC',
                        orElse: () => CasteCategoryItem(id: 1, name: 'SC', code: 'SC'),
                      );
                      final oebcCategory = _casteCategories.firstWhere(
                        (c) => c.code == 'OEBC',
                        orElse: () => CasteCategoryItem(id: 2, name: 'OEBC', code: 'OEBC'),
                      );

                      final scB = r.casteCounts[scCategory.id]?['boys'] ?? 0;
                      final scG = r.casteCounts[scCategory.id]?['girls'] ?? 0;
                      final oebcB = r.casteCounts[oebcCategory.id]?['boys'] ?? 0;
                      final oebcG = r.casteCounts[oebcCategory.id]?['girls'] ?? 0;

                      sumBoys += r.boysCount;
                      sumGirls += r.girlsCount;
                      sumScBoys += scB;
                      sumScGirls += scG;
                      sumOebcBoys += oebcB;
                      sumOebcGirls += oebcG;

                      return [
                        r.className,
                        StatisticsPrintService.formatNumber(r.boysCount),
                        StatisticsPrintService.formatNumber(r.girlsCount),
                        StatisticsPrintService.formatNumber(r.boysCount + r.girlsCount),
                        StatisticsPrintService.formatNumber(scB),
                        StatisticsPrintService.formatNumber(scG),
                        StatisticsPrintService.formatNumber(scB + scG),
                        StatisticsPrintService.formatNumber(oebcB),
                        StatisticsPrintService.formatNumber(oebcG),
                        StatisticsPrintService.formatNumber(oebcB + oebcG),
                      ];
                    }).toList();

                    final totalStudents = sumBoys + sumGirls;
                    final totalSc = sumScBoys + sumScGirls;
                    final totalOebc = sumOebcBoys + sumOebcGirls;

                    return StatisticsPrintPayload(
                      title: 'Student Census & Enrollment Statistics Matrix',
                      subtitle: 'Directorate of School Education, Puducherry',
                      academicYearName: _activeAyName,
                      modeName: 'Scope: $scopeLabel',
                      kpis: [
                        StatisticMetricItem(
                          label: 'Total Enrolled Students',
                          value: StatisticsPrintService.formatNumber(totalStudents),
                          subtitle: 'Boys: ${StatisticsPrintService.formatNumber(sumBoys)} | Girls: ${StatisticsPrintService.formatNumber(sumGirls)}',
                        ),
                        StatisticMetricItem(
                          label: 'Scheduled Caste (SC)',
                          value: StatisticsPrintService.formatNumber(totalSc),
                          subtitle: 'Boys: $sumScBoys | Girls: $sumScGirls',
                        ),
                        StatisticMetricItem(
                          label: 'Other Economically BC (OEBC)',
                          value: StatisticsPrintService.formatNumber(totalOebc),
                          subtitle: 'Boys: $sumOebcBoys | Girls: $sumOebcGirls',
                        ),
                        StatisticMetricItem(
                          label: 'Schools in Scope',
                          value: '${_filteredSchools.length} Schools',
                          subtitle: scopeLabel,
                        ),
                      ],
                      tableHeaders: [
                        'Class Level',
                        'Boys',
                        'Girls',
                        'Class Total',
                        'SC Boys',
                        'SC Girls',
                        'Total SC',
                        'OEBC Boys',
                        'OEBC Girls',
                        'Total OEBC',
                      ],
                      tableRows: rowsData,
                      grandTotalRow: [
                        'GRAND TOTAL',
                        StatisticsPrintService.formatNumber(sumBoys),
                        StatisticsPrintService.formatNumber(sumGirls),
                        StatisticsPrintService.formatNumber(totalStudents),
                        StatisticsPrintService.formatNumber(sumScBoys),
                        StatisticsPrintService.formatNumber(sumScGirls),
                        StatisticsPrintService.formatNumber(totalSc),
                        StatisticsPrintService.formatNumber(sumOebcBoys),
                        StatisticsPrintService.formatNumber(sumOebcGirls),
                        StatisticsPrintService.formatNumber(totalOebc),
                      ],
                      notes: 'Official student census data for $scopeLabel (${_filteredSchools.length} schools).',
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            ExcelActionToolbar(
              title: 'Student Census Enrollment Excel Operations',
              onGenerateTemplate: () {
                final filterLabel = _selectedSchool?.name ??
                    _selectedZone?.name ??
                    _selectedRegion?.name ??
                    'All Regions';
                return _excelService.generateStudentCountTemplate(
                  schoolId: _selectedSchool?.id,
                  zoneId: _selectedSchool == null ? _selectedZone?.id : null,
                  regionId: (_selectedSchool == null && _selectedZone == null)
                      ? _selectedRegion?.id
                      : null,
                  schoolIds: _selectedSchool == null
                      ? _filteredSchools.map((s) => s.id).toList()
                      : null,
                  filterLabel: filterLabel,
                  academicYearId: _activeAyId,
                  schoolSortOrder: _schoolSortOrder,
                );
              },
              onImportExcel: (path) =>
                  _excelService.importStudentCountsFromExcel(
                    filePath: path,
                    academicYearId: _activeAyId ?? 1,
                  ),
              onExportData: () => _excelService.exportStudentCountsToExcel(
                _activeAyId ?? 1,
                schoolId: _selectedSchool?.id,
                schoolSortOrder: _schoolSortOrder,
              ),
              onRefresh: _initData,
            ),
            const SizedBox(height: 14),

            // Live Student Census KPI Strip
            Row(
              children: [
                Expanded(
                  child: _buildCensusKpiCard(
                    title: 'Total Enrolled Students',
                    value: StatisticsPrintService.formatNumber(_grandTotalStudents),
                    subtitle: 'Boys: $_grandTotalBoys | Girls: $_grandTotalGirls',
                    icon: Icons.groups_outlined,
                    color: const Color(0xFF2563EB),
                    progress: _grandTotalStudents > 0 ? (_grandTotalBoys / _grandTotalStudents) : 0.5,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildCensusKpiCard(
                    title: 'SC Category Enrollment',
                    value: StatisticsPrintService.formatNumber(_grandTotalScBoys + _grandTotalScGirls),
                    subtitle: 'Boys: $_grandTotalScBoys | Girls: $_grandTotalScGirls',
                    icon: Icons.diversity_3_outlined,
                    color: const Color(0xFF7C3AED),
                    progress: _grandTotalStudents > 0 ? ((_grandTotalScBoys + _grandTotalScGirls) / _grandTotalStudents) : 0.0,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildCensusKpiCard(
                    title: 'OEBC Category Enrollment',
                    value: StatisticsPrintService.formatNumber(_grandTotalOebcBoys + _grandTotalOebcGirls),
                    subtitle: 'Boys: $_grandTotalOebcBoys | Girls: $_grandTotalOebcGirls',
                    icon: Icons.school_outlined,
                    color: const Color(0xFF0D9488),
                    progress: _grandTotalStudents > 0 ? ((_grandTotalOebcBoys + _grandTotalOebcGirls) / _grandTotalStudents) : 0.0,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildCensusKpiCard(
                    title: 'Schools In Scope',
                    value: '${_filteredSchools.length} Schools',
                    subtitle: _selectedSchool?.name ?? _selectedZone?.name ?? _selectedRegion?.name ?? "All Registered Schools",
                    icon: Icons.location_city_outlined,
                    color: AppTheme.primaryNavy,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Multi-Filters Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          // Session Filter
                          SizedBox(
                            width: 170,
                            child: DropdownButtonFormField<int?>(
                              isExpanded: true,
                              value: _activeAyId,
                              decoration: const InputDecoration(
                                labelText: 'Academic Session',
                                isDense: true,
                              ),
                              items: _ayList
                                  .map(
                                    (a) => DropdownMenuItem<int?>(
                                      value: a.id,
                                      child: Text(
                                        a.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  final sel = _ayList.firstWhere((a) => a.id == val);
                                  setState(() {
                                    _activeAyId = sel.id;
                                    _activeAyName = sel.name;
                                  });
                                  _loadMatrix();
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Region Filter
                          SizedBox(
                            width: 170,
                            child: DropdownButtonFormField<int?>(
                              isExpanded: true,
                              value: _selectedRegion?.id,
                              decoration: const InputDecoration(
                                labelText: 'Filter Region',
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem<int?>(
                                  value: null,
                                  child: Text('All Regions'),
                                ),
                                ..._regions.map(
                                  (r) => DropdownMenuItem<int?>(
                                    value: r.id,
                                    child: Text(
                                      r.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (val) {
                                setState(() {
                                  _selectedRegion = val == null
                                      ? null
                                      : _regions.firstWhere((r) => r.id == val);
                                  _selectedZone = null;
                                  final avail = _filteredSchools;
                                  if (_selectedSchool != null &&
                                      !avail.any((s) => s.id == _selectedSchool!.id)) {
                                    _selectedSchool = null;
                                  }
                                });
                                _loadMatrix();
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Zone Filter
                          SizedBox(
                            width: 170,
                            child: DropdownButtonFormField<int?>(
                              isExpanded: true,
                              value: _filteredZones.any((z) => z.id == _selectedZone?.id)
                                  ? _selectedZone?.id
                                  : null,
                              decoration: const InputDecoration(
                                labelText: 'Filter Zone',
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem<int?>(
                                  value: null,
                                  child: Text('All Zones'),
                                ),
                                ..._filteredZones.map(
                                  (z) => DropdownMenuItem<int?>(
                                    value: z.id,
                                    child: Text(
                                      z.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (val) {
                                setState(() {
                                  _selectedZone = val == null
                                      ? null
                                      : _zones.firstWhere((z) => z.id == val);
                                  if (_selectedZone != null) {
                                    _selectedRegion = _regions
                                        .where((r) => r.id == _selectedZone!.regionId)
                                        .firstOrNull;
                                  }
                                  final avail = _filteredSchools;
                                  if (_selectedSchool != null &&
                                      !avail.any((s) => s.id == _selectedSchool!.id)) {
                                    _selectedSchool = null;
                                  }
                                });
                                _loadMatrix();
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          // School Directory Unit Filter
                          if (_schools.isNotEmpty) ...[
                            SizedBox(
                              width: 250,
                              child: DropdownButtonFormField<int?>(
                                isExpanded: true,
                                value: _filteredSchools.any((s) => s.id == _selectedSchool?.id)
                                    ? _selectedSchool?.id
                                    : null,
                                decoration: const InputDecoration(
                                  labelText: 'Select School Unit',
                                  isDense: true,
                                ),
                                items: [
                                  const DropdownMenuItem<int?>(
                                    value: null,
                                    child: Text('All Schools'),
                                  ),
                                  ..._filteredSchools.map(
                                    (s) => DropdownMenuItem<int?>(
                                      value: s.id,
                                      child: Text(
                                        '${s.name} (${s.udiseCode})',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                                onChanged: (val) {
                                  setState(() {
                                    _selectedSchool = val == null
                                        ? null
                                        : _schools.firstWhere((s) => s.id == val);
                                    if (_selectedSchool != null) {
                                      final z = _zones
                                          .where((z) => z.id == _selectedSchool!.zoneId)
                                          .firstOrNull;
                                      if (z != null) {
                                        _selectedZone = z;
                                        _selectedRegion = _regions
                                            .where((r) => r.id == z.regionId)
                                            .firstOrNull;
                                      }
                                    }
                                  });
                                  _loadMatrix();
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                          ],
                          // School Sort Order (A to Z / Z to A)
                          SizedBox(
                            width: 165,
                            child: DropdownButtonFormField<String>(
                              isExpanded: true,
                              value: _schoolSortOrder,
                              decoration: const InputDecoration(
                                labelText: 'School Sort',
                                isDense: true,
                                prefixIcon: Icon(Icons.sort_by_alpha, size: 16, color: AppTheme.primaryNavy),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'asc',
                                  child: Text('Name (A → Z)'),
                                ),
                                DropdownMenuItem(
                                  value: 'desc',
                                  child: Text('Name (Z → A)'),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _schoolSortOrder = val);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Class Level Filter
                          SizedBox(
                            width: 160,
                            child: DropdownButtonFormField<String>(
                              isExpanded: true,
                              value: _selectedClassFilter,
                              decoration: const InputDecoration(
                                labelText: 'Filter Class Level',
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: 'All Classes',
                                  child: Text('All Class Levels'),
                                ),
                                ..._classLevels.map(
                                  (cl) => DropdownMenuItem(
                                    value: cl.name,
                                    child: Text(
                                      cl.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _selectedClassFilter = val);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

            // Main Collection Table Card
            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_schools.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: Text(
                      'No schools registered. Please add schools in Administration before collection.',
                    ),
                  ),
                ),
              )
            else if (_filteredSchools.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Center(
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
                          'No schools found in Region: ${_selectedRegion?.name ?? "All"} • Zone: ${_selectedZone?.name ?? "All"}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: () {
                            setState(() {
                              _selectedRegion = null;
                              _selectedZone = null;
                              _selectedSchool = null;
                              _selectedClassFilter = 'All Classes';
                            });
                            _loadMatrix();
                          },
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text('Reset Filters'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryNavy,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (_displayedRows.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Center(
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
                          'No class records match "$_selectedClassFilter".',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: () {
                            setState(() {
                              _selectedClassFilter = 'All Classes';
                            });
                          },
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text('Show All Classes'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryNavy,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_selectedSchool == null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.blue.shade200),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.info_outline,
                                color: Colors.blue,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Viewing aggregated student census for ${_selectedZone?.name ?? _selectedRegion?.name ?? "All Registered Schools"} (${_filteredSchools.length} schools). Select a specific school unit above to enter or modify individual counts.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.blue.shade900,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      HorizontalTableNavWrapper(
                        title: 'Class-Wise Student Census Breakdown',
                        child: DataTable(
                          headingRowColor: WidgetStateProperty.all(
                            AppTheme.bgSlate,
                          ),
                          headingTextStyle: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryDarkNavy,
                            fontSize: 13.5,
                          ),
                          headingRowHeight: 48,
                          dataRowMinHeight: 52,
                          dataRowMaxHeight: 68,
                          columns: const [
                            DataColumn(label: Text('Class Level')),
                            DataColumn(label: Text('Boys Count')),
                            DataColumn(label: Text('Girls Count')),
                            DataColumn(label: Text('Class Total')),
                            DataColumn(label: Text('SC (Boys / Girls)')),
                            DataColumn(label: Text('OEBC (Boys / Girls)')),
                          ],
                          rows: _displayedRows.map((row) {
                            final scCategory = _casteCategories.firstWhere(
                              (c) => c.code == 'SC',
                              orElse: () => CasteCategoryItem(
                                id: 1,
                                name: 'SC',
                                code: 'SC',
                              ),
                            );
                            final oebcCategory = _casteCategories.firstWhere(
                              (c) => c.code == 'OEBC',
                              orElse: () => CasteCategoryItem(
                                id: 2,
                                name: 'OEBC',
                                code: 'OEBC',
                              ),
                            );

                            return DataRow(
                              cells: [
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        row.className,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.edit_note,
                                          size: 18,
                                          color: AppTheme.primaryNavy,
                                        ),
                                        tooltip: 'Manual Update Counts',
                                        onPressed: () =>
                                            _showManualEditRowDialog(row),
                                      ),
                                    ],
                                  ),
                                ),
                                DataCell(
                                  _buildNumberInput(
                                    ValueKey('b_${row.schoolId}_${row.classLevelId}'),
                                    row.boysCount,
                                    (val) =>
                                        setState(() => row.boysCount = val),
                                  ),
                                ),
                                DataCell(
                                  _buildNumberInput(
                                    ValueKey('g_${row.schoolId}_${row.classLevelId}'),
                                    row.girlsCount,
                                    (val) =>
                                        setState(() => row.girlsCount = val),
                                  ),
                                ),
                                DataCell(
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryNavy.withValues(
                                        alpha: 0.08,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      '${row.totalStudents}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.primaryNavy,
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  _buildCastePairInput(row, scCategory.id),
                                ),
                                DataCell(
                                  _buildCastePairInput(row, oebcCategory.id),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                      const Divider(height: 32),
                      // Grand Totals Banner
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppTheme.bgSlate,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.borderLight),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _buildTotalBadge(
                              'Grand Total Boys',
                              '$_grandTotalBoys',
                              Colors.blue,
                            ),
                            _buildTotalBadge(
                              'Grand Total Girls',
                              '$_grandTotalGirls',
                              Colors.pink,
                            ),
                            _buildTotalBadge(
                              'Total Enrolled Population',
                              '$_grandTotalStudents',
                              AppTheme.primaryNavy,
                            ),
                            _buildTotalBadge(
                              'Total SC Students',
                              '${_grandTotalScBoys + _grandTotalScGirls} (B: $_grandTotalScBoys / G: $_grandTotalScGirls)',
                              Colors.amber.shade800,
                            ),
                            _buildTotalBadge(
                              'Total OEBC Students',
                              '${_grandTotalOebcBoys + _grandTotalOebcGirls} (B: $_grandTotalOebcBoys / G: $_grandTotalOebcGirls)',
                              Colors.teal.shade800,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (_isSaved)
                            Container(
                              margin: const EdgeInsets.only(right: 16),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.green.shade200,
                                ),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.check_circle,
                                    color: AppTheme.successGreen,
                                    size: 18,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Student Matrix Saved to SQLite',
                                    style: TextStyle(
                                      color: AppTheme.successGreen,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ElevatedButton.icon(
                            onPressed: (_isSaving || _selectedSchool == null) ? null : _saveMatrix,
                            icon: const Icon(Icons.save),
                            label: Text(
                              _isSaving
                                  ? 'Saving Matrix...'
                                  : (_selectedSchool == null
                                      ? 'Select School to Edit'
                                      : 'Save Matrix Data'),
                            ),
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNumberInput(Key key, int initialVal, Function(int) onChanged) {
    return SizedBox(
      width: 70,
      child: TextFormField(
        key: key,
        initialValue: '$initialVal',
        keyboardType: TextInputType.number,
        onChanged: (val) {
          final parsed = int.tryParse(val) ?? 0;
          onChanged(parsed >= 0 ? parsed : 0);
        },
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        ),
      ),
    );
  }

  void _recalculateRowTotal(StudentCountRow row) {
    int totalB = 0;
    int totalG = 0;
    row.casteCounts.forEach((_, map) {
      totalB += map['boys'] ?? 0;
      totalG += map['girls'] ?? 0;
    });
    setState(() {
      row.boysCount = totalB;
      row.girlsCount = totalG;
    });
  }

  Widget _buildCastePairInput(StudentCountRow row, int casteId) {
    final Map<String, int> cMap =
        row.casteCounts[casteId] ?? {'boys': 0, 'girls': 0};
    final bVal = cMap['boys'] ?? 0;
    final gVal = cMap['girls'] ?? 0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 55,
          child: TextFormField(
            key: ValueKey('caste_b_${row.schoolId}_${row.classLevelId}_${casteId}_$bVal'),
            initialValue: '$bVal',
            keyboardType: TextInputType.number,
            onChanged: (val) {
              final parsed = int.tryParse(val) ?? 0;
              row.casteCounts[casteId] = {
                'boys': parsed >= 0 ? parsed : 0,
                'girls': cMap['girls'] ?? 0,
              };
              _recalculateRowTotal(row);
            },
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'B',
              contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            ),
          ),
        ),
        const SizedBox(width: 4),
        const Text(
          '/',
          style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: 55,
          child: TextFormField(
            key: ValueKey('caste_g_${row.schoolId}_${row.classLevelId}_${casteId}_$gVal'),
            initialValue: '$gVal',
            keyboardType: TextInputType.number,
            onChanged: (val) {
              final parsed = int.tryParse(val) ?? 0;
              row.casteCounts[casteId] = {
                'boys': cMap['boys'] ?? 0,
                'girls': parsed >= 0 ? parsed : 0,
              };
              _recalculateRowTotal(row);
            },
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'G',
              contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTotalBadge(String title, String value, Color color) {
    return Column(
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildCensusKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    double? progress,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.cardWhite,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.toUpperCase(),
                  style: const TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: const TextStyle(
                    color: AppTheme.textMain,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: color,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (progress != null) ...[
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: progress.clamp(0.0, 1.0),
                      backgroundColor: const Color(0xFFE2E8F0),
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                      minHeight: 4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
