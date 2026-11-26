import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../database/database_helper.dart';
import '../../providers/academic_year_provider.dart';
import '../../repositories/actual_student_repository.dart';
import '../../repositories/school_repository.dart';
import '../../repositories/zone_repository.dart';
import '../../repositories/region_repository.dart';
import '../../services/actual_import_service.dart';
import '../../services/actual_report_service.dart';
import '../../services/excel_service.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/two_step_delete_dialog.dart';
import '../../widgets/horizontal_table_nav_wrapper.dart';

class ActualStudentScreen extends StatefulWidget {
  const ActualStudentScreen({super.key});

  @override
  State<ActualStudentScreen> createState() => _ActualStudentScreenState();
}

class _ActualStudentScreenState extends State<ActualStudentScreen> {
  final ActualStudentRepository _studentRepo = ActualStudentRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();
  final ZoneRepository _zoneRepo = ZoneRepository();
  final RegionRepository _regionRepo = RegionRepository();
  final ActualImportService _importService = ActualImportService();
  final ActualReportService _reportService = ActualReportService();
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  List<SchoolItem> _schools = [];
  List<ZoneItem> _zones = [];
  List<RegionItem> _regions = [];
  List<Map<String, dynamic>> _classLevels = [];
  List<Map<String, dynamic>> _casteCategories = [];

  RegionItem? _selectedRegion;
  ZoneItem? _selectedZone;
  SchoolItem? _selectedSchool;

  int? _activeAyId;
  String _activeAyName = '';

  // Key: classLevelId -> {'boys': Ctrl, 'girls': Ctrl, 'sc_boys': Ctrl, 'sc_girls': Ctrl, 'oebc_boys': Ctrl, 'oebc_girls': Ctrl}
  final Map<int, Map<String, TextEditingController>> _controllers = {};
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    for (var m in _controllers.values) {
      for (var ctrl in m.values) {
        ctrl.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    _activeAyId = ayProvider.activeYearId;
    _activeAyName = ayProvider.activeYearName;

    final db = await _dbHelper.database;
    final schools = await _schoolRepo.getSchools();
    final zones = await _zoneRepo.getZones();
    final regions = await _regionRepo.getRegions();
    final rawClassLevels = await db.query('class_levels', orderBy: 'display_order ASC');
    final casteCats = await db.query('caste_categories', orderBy: 'id ASC');

    // Filter out 'acc' classes (Class 11 (Acc), Class 12 (Acc))
    final filtered = rawClassLevels.where((cl) {
      final name = (cl['name'] as String? ?? '').toLowerCase();
      return !name.contains('acc');
    }).toList();

    // Pedagogical sort order: LKG -> 0, UKG -> 1, Class 1..12 -> 2..13
    int pedagogicalOrder(String name) {
      final n = name.trim().toLowerCase();
      if (n == 'lkg') return 0;
      if (n == 'ukg') return 1;
      final match = RegExp(r'\d+').firstMatch(n);
      if (match != null) {
        return int.parse(match.group(0)!) + 1;
      }
      return 99;
    }

    filtered.sort((a, b) => pedagogicalOrder(a['name'] as String? ?? '')
        .compareTo(pedagogicalOrder(b['name'] as String? ?? '')));

    _schools = schools;
    _zones = zones;
    _regions = regions;
    _classLevels = filtered;
    _casteCategories = casteCats;

    await _loadSchoolCounts();
  }

  List<ZoneItem> get _filteredZones {
    if (_selectedRegion == null) return _zones;
    return _zones.where((z) => z.regionId == _selectedRegion!.id).toList();
  }

  List<SchoolItem> get _filteredSchools {
    if (_selectedZone != null) {
      return _schools.where((s) => s.zoneId == _selectedZone!.id).toList();
    } else if (_selectedRegion != null) {
      final validZoneIds = _zones.where((z) => z.regionId == _selectedRegion!.id).map((z) => z.id).toSet();
      return _schools.where((s) => validZoneIds.contains(s.zoneId)).toList();
    }
    return _schools;
  }

  Future<void> _loadSchoolCounts() async {
    if (_activeAyId == null) {
      setState(() => _isLoading = false);
      return;
    }
    setState(() => _isLoading = true);

    // Initialize/reset controllers with 0
    for (var cl in _classLevels) {
      final clId = cl['id'] as int;
      _controllers.putIfAbsent(clId, () => {
        'boys': TextEditingController(text: '0'),
        'girls': TextEditingController(text: '0'),
        'sc_boys': TextEditingController(text: '0'),
        'sc_girls': TextEditingController(text: '0'),
        'oebc_boys': TextEditingController(text: '0'),
        'oebc_girls': TextEditingController(text: '0'),
      });
      final m = _controllers[clId]!;
      m['boys']!.text = '0';
      m['girls']!.text = '0';
      m['sc_boys']!.text = '0';
      m['sc_girls']!.text = '0';
      m['oebc_boys']!.text = '0';
      m['oebc_girls']!.text = '0';
    }

    final db = await _dbHelper.database;
    final scCategory = _casteCategories.where((c) => c['code'] == 'SC').firstOrNull;
    final oebcCategory = _casteCategories.where((c) => c['code'] == 'OEBC' || c['code'] == 'OBC').firstOrNull;

    if (_selectedSchool != null) {
      // Load specific school
      final counts = await _studentRepo.getStudentCountsForSchoolAndYear(
        schoolId: _selectedSchool!.id,
        academicYearId: _activeAyId!,
      );

      final c11Id = _classLevels.where((cl) => (cl['name'] as String? ?? '').toLowerCase() == 'class 11').firstOrNull?['id'] as int?;
      final c12Id = _classLevels.where((cl) => (cl['name'] as String? ?? '').toLowerCase() == 'class 12').firstOrNull?['id'] as int?;

      for (var r in counts) {
        int targetClId = r.classLevelId;
        if (targetClId == 45 && c11Id != null) targetClId = c11Id;
        if (targetClId == 46 && c12Id != null) targetClId = c12Id;

        final m = _controllers[targetClId];
        if (m != null) {
          final curB = int.tryParse(m['boys']!.text) ?? 0;
          final curG = int.tryParse(m['girls']!.text) ?? 0;
          m['boys']!.text = (curB + r.boysCount).toString();
          m['girls']!.text = (curG + r.girlsCount).toString();

          if (scCategory != null && r.casteCounts.containsKey(scCategory['id'])) {
            final curScB = int.tryParse(m['sc_boys']!.text) ?? 0;
            final curScG = int.tryParse(m['sc_girls']!.text) ?? 0;
            m['sc_boys']!.text = (curScB + (r.casteCounts[scCategory['id']]?['boys'] ?? 0)).toString();
            m['sc_girls']!.text = (curScG + (r.casteCounts[scCategory['id']]?['girls'] ?? 0)).toString();
          }
          if (oebcCategory != null && r.casteCounts.containsKey(oebcCategory['id'])) {
            final curOebcB = int.tryParse(m['oebc_boys']!.text) ?? 0;
            final curOebcG = int.tryParse(m['oebc_girls']!.text) ?? 0;
            m['oebc_boys']!.text = (curOebcB + (r.casteCounts[oebcCategory['id']]?['boys'] ?? 0)).toString();
            m['oebc_girls']!.text = (curOebcG + (r.casteCounts[oebcCategory['id']]?['girls'] ?? 0)).toString();
          }
        }
      }
    } else {
      // Aggregated for ALL schools (or filtered zone/region schools)
      final schoolIds = _filteredSchools.map((s) => s.id).toList();
      String whereClause = 'asc_tbl.academic_year_id = ?';
      List<dynamic> whereArgs = [_activeAyId!];

      if (schoolIds.isNotEmpty) {
        final placeholders = List.filled(schoolIds.length, '?').join(',');
        whereClause += ' AND asc_tbl.school_id IN ($placeholders)';
        whereArgs.addAll(schoolIds);
      }

      final aggRes = await db.rawQuery('''
        SELECT asc_tbl.class_level_id,
               COALESCE(SUM(asc_tbl.boys_count), 0) as total_boys,
               COALESCE(SUM(asc_tbl.girls_count), 0) as total_girls
        FROM actual_student_counts asc_tbl
        WHERE $whereClause
        GROUP BY asc_tbl.class_level_id
      ''', whereArgs);

      final c11Id = _classLevels.where((cl) => (cl['name'] as String? ?? '').toLowerCase() == 'class 11').firstOrNull?['id'] as int?;
      final c12Id = _classLevels.where((cl) => (cl['name'] as String? ?? '').toLowerCase() == 'class 12').firstOrNull?['id'] as int?;

      for (var r in aggRes) {
        int clId = r['class_level_id'] as int;
        if (clId == 45 && c11Id != null) clId = c11Id;
        if (clId == 46 && c12Id != null) clId = c12Id;

        final m = _controllers[clId];
        if (m != null) {
          final curB = int.tryParse(m['boys']!.text) ?? 0;
          final curG = int.tryParse(m['girls']!.text) ?? 0;
          m['boys']!.text = (curB + (r['total_boys'] as num? ?? 0).toInt()).toString();
          m['girls']!.text = (curG + (r['total_girls'] as num? ?? 0).toInt()).toString();
        }
      }

      // Aggregate Caste
      final casteAggRes = await db.rawQuery('''
        SELECT asc_tbl.class_level_id, acsc.caste_category_id,
               COALESCE(SUM(acsc.boys_count), 0) as caste_boys,
               COALESCE(SUM(acsc.girls_count), 0) as caste_girls
        FROM actual_caste_student_counts acsc
        JOIN actual_student_counts asc_tbl ON acsc.actual_student_count_id = asc_tbl.id
        WHERE $whereClause
        GROUP BY asc_tbl.class_level_id, acsc.caste_category_id
      ''', whereArgs);

      for (var c in casteAggRes) {
        int clId = c['class_level_id'] as int;
        if (clId == 45 && c11Id != null) clId = c11Id;
        if (clId == 46 && c12Id != null) clId = c12Id;

        final cId = c['caste_category_id'] as int;
        final m = _controllers[clId];
        if (m != null) {
          if (scCategory != null && cId == scCategory['id']) {
            final curB = int.tryParse(m['sc_boys']!.text) ?? 0;
            final curG = int.tryParse(m['sc_girls']!.text) ?? 0;
            m['sc_boys']!.text = (curB + (c['caste_boys'] as num? ?? 0).toInt()).toString();
            m['sc_girls']!.text = (curG + (c['caste_girls'] as num? ?? 0).toInt()).toString();
          }
          if (oebcCategory != null && cId == oebcCategory['id']) {
            final curB = int.tryParse(m['oebc_boys']!.text) ?? 0;
            final curG = int.tryParse(m['oebc_girls']!.text) ?? 0;
            m['oebc_boys']!.text = (curB + (c['caste_boys'] as num? ?? 0).toInt()).toString();
            m['oebc_girls']!.text = (curG + (c['caste_girls'] as num? ?? 0).toInt()).toString();
          }
        }
      }
    }

    setState(() => _isLoading = false);
  }



  void _saveCounts() async {
    if (_activeAyId == null) return;

    if (_selectedSchool == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a specific school from the dropdown to edit and save individual school census.')),
      );
      return;
    }

    setState(() => _isSaving = true);

    final scCategory = _casteCategories.where((c) => c['code'] == 'SC').firstOrNull;
    final oebcCategory = _casteCategories.where((c) => c['code'] == 'OEBC' || c['code'] == 'OBC').firstOrNull;

    for (var cl in _classLevels) {
      final clId = cl['id'] as int;
      final m = _controllers[clId];
      if (m == null) continue;

      final boys = int.tryParse(m['boys']!.text.trim()) ?? 0;
      final girls = int.tryParse(m['girls']!.text.trim()) ?? 0;
      final scB = int.tryParse(m['sc_boys']!.text.trim()) ?? 0;
      final scG = int.tryParse(m['sc_girls']!.text.trim()) ?? 0;
      final oebcB = int.tryParse(m['oebc_boys']!.text.trim()) ?? 0;
      final oebcG = int.tryParse(m['oebc_girls']!.text.trim()) ?? 0;

      final Map<int, Map<String, int>> casteCounts = {};
      if (scCategory != null) {
        casteCounts[scCategory['id'] as int] = {'boys': scB, 'girls': scG};
      }
      if (oebcCategory != null) {
        casteCounts[oebcCategory['id'] as int] = {'boys': oebcB, 'girls': oebcG};
      }

      await _studentRepo.saveStudentCount(
        schoolId: _selectedSchool!.id,
        academicYearId: _activeAyId!,
        classLevelId: clId,
        boysCount: boys,
        girlsCount: girls,
        casteCounts: casteCounts,
      );
    }

    // Clean up any legacy 45/46 rows for this school and year
    final db = await _dbHelper.database;
    await db.delete('actual_student_counts',
      where: 'school_id = ? AND academic_year_id = ? AND class_level_id IN (45, 46)',
      whereArgs: [_selectedSchool!.id, _activeAyId!],
    );

    if (mounted) {
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Verified Actual Student Census saved for ${_selectedSchool!.name}!'),
          backgroundColor: Colors.teal,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    int sumBoys = 0, sumGirls = 0, sumScBoys = 0, sumScGirls = 0, sumOebcBoys = 0, sumOebcGirls = 0;
    for (var m in _controllers.values) {
      sumBoys += int.tryParse(m['boys']?.text ?? '0') ?? 0;
      sumGirls += int.tryParse(m['girls']?.text ?? '0') ?? 0;
      sumScBoys += int.tryParse(m['sc_boys']?.text ?? '0') ?? 0;
      sumScGirls += int.tryParse(m['sc_girls']?.text ?? '0') ?? 0;
      sumOebcBoys += int.tryParse(m['oebc_boys']?.text ?? '0') ?? 0;
      sumOebcGirls += int.tryParse(m['oebc_girls']?.text ?? '0') ?? 0;
    }
    final int sumTotal = sumBoys + sumGirls;
    final isAllSchools = _selectedSchool == null;

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.teal))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DashboardHeader(
                    title: 'Verified School Student Headcount & Census Matrix',
                    subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • VERIFIED ACTUAL PHYSICAL ENROLLMENT',
                    contextText: 'Session: $_activeAyName • ${isAllSchools ? "Viewing Aggregated Census across All Reporting Schools" : "Editing Headcount for ${_selectedSchool!.name}"}',
                    statusBadgeText: 'ACTUAL VERIFIED CENSUS',
                    statusBadgeColor: Colors.teal,
                    accentBarColor: Colors.teal,
                    leadingIcon: const Icon(Icons.groups_outlined, color: Colors.white, size: 24),
                    actions: [
                      ElevatedButton.icon(
                        onPressed: _isSaving ? null : () async {
                          final scopeText = isAllSchools
                              ? 'ALL schools in session $_activeAyName'
                              : '${_selectedSchool!.name} in session $_activeAyName';
                          final confirmed = await TwoStepDeleteDialog.show(
                            context: context,
                            count: isAllSchools ? _schools.length : 1,
                            itemType: isAllSchools ? 'Schools Census Data' : 'School Census Data',
                            extraScopeDescription: 'This will reset and permanently delete all actual student headcount records for $scopeText.',
                            onDelete: () async {
                              await _studentRepo.bulkDeleteActualStudentCounts(
                                academicYearId: _activeAyId!,
                                schoolId: _selectedSchool?.id,
                              );
                              await _loadSchoolCounts();
                            },
                          );
                          if (confirmed && mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Actual student census cleared for $scopeText.'),
                                backgroundColor: Colors.red.shade700,
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.delete_sweep, size: 16),
                        label: Text(isAllSchools ? 'Bulk Delete All Census' : 'Delete / Clear Census'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red.shade700,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                      ),
                      if (!isAllSchools) ...[
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: _isSaving ? null : _saveCounts,
                          icon: _isSaving
                              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.save_outlined, size: 16),
                          label: const Text('Save Actual Census'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.teal.shade700,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Excel Toolbar
                  ExcelActionToolbar(
                    title: 'Actual Student Census Operations',
                    onGenerateTemplate: () => _reportService.generateStudentCensusTemplate(academicYearId: _activeAyId),
                    onImportExcel: (path) async {
                      if (_activeAyId == null) {
                        return ExcelImportResult(
                          totalRowsProcessed: 0,
                          rowsFailed: 1,
                          errorMessages: ['No active session selected.'],
                        );
                      }
                      final res = await _importService.importActualStudentCounts(
                        filePath: path,
                        academicYearId: _activeAyId!,
                      );
                      await _loadSchoolCounts();
                      return ExcelImportResult(
                        totalRowsProcessed: res.totalRowsProcessed,
                        rowsInsertedOrUpdated: res.rowsInsertedOrUpdated,
                        rowsFailed: res.rowsFailed,
                        errorMessages: res.errorMessages,
                      );
                    },
                    onExportData: () => _reportService.exportActualStudentCensusExcel(
                      academicYearId: _activeAyId ?? 1,
                      academicYearName: _activeAyName,
                      schoolId: _selectedSchool?.id,
                    ),
                    onRefresh: _loadInitialData,
                  ),
                  const SizedBox(height: 14),
                  // Multi-Filter Card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                // Region Filter
                                SizedBox(
                                  width: 180,
                                  child: DropdownButtonFormField<int?>(
                                    isExpanded: true,
                                    value: _selectedRegion?.id,
                                    decoration: const InputDecoration(labelText: 'Filter Region', isDense: true),
                                    items: [
                                      const DropdownMenuItem<int?>(value: null, child: Text('All Regions')),
                                      ..._regions.map((r) => DropdownMenuItem<int?>(value: r.id, child: Text(r.name))),
                                    ],
                                    onChanged: (val) {
                                      setState(() {
                                        _selectedRegion = val != null ? _regions.where((r) => r.id == val).firstOrNull : null;
                                        _selectedZone = null;
                                        _selectedSchool = null;
                                      });
                                      _loadSchoolCounts();
                                    },
                                  ),
                                ),
                                const SizedBox(width: 12),

                                // Zone Filter
                                SizedBox(
                                  width: 180,
                                  child: DropdownButtonFormField<int?>(
                                    isExpanded: true,
                                    value: _selectedZone?.id,
                                    decoration: const InputDecoration(labelText: 'Filter Zone', isDense: true),
                                    items: [
                                      const DropdownMenuItem<int?>(value: null, child: Text('All Zones')),
                                      ..._filteredZones.map((z) => DropdownMenuItem<int?>(value: z.id, child: Text(z.name))),
                                    ],
                                    onChanged: (val) {
                                      setState(() {
                                        _selectedZone = val != null ? _zones.where((z) => z.id == val).firstOrNull : null;
                                        _selectedSchool = null;
                                      });
                                      _loadSchoolCounts();
                                    },
                                  ),
                                ),
                                const SizedBox(width: 12),

                                // School Selector (WITH ALL SCHOOLS OPTION)
                                SizedBox(
                                  width: 360,
                                  child: DropdownButtonFormField<int?>(
                                    isExpanded: true,
                                    value: _selectedSchool?.id,
                                    decoration: const InputDecoration(labelText: 'Select School (or All Schools)', isDense: true),
                                    items: [
                                      const DropdownMenuItem<int?>(
                                        value: null,
                                        child: Text(
                                          '★ All Schools (Aggregated Summary)',
                                          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.teal),
                                        ),
                                      ),
                                      ..._filteredSchools.map((s) {
                                        return DropdownMenuItem<int?>(
                                          value: s.id,
                                          child: Text('${s.name} (${s.udiseCode})', overflow: TextOverflow.ellipsis),
                                        );
                                      }),
                                    ],
                                    onChanged: (val) {
                                      setState(() {
                                        _selectedSchool = val != null ? _schools.where((s) => s.id == val).firstOrNull : null;
                                      });
                                      _loadSchoolCounts();
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Grand Summary Stats Chips
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildStatChip('Total Verified', '$sumTotal', Colors.teal.shade800),
                        _buildStatChip('Boys', '$sumBoys', Colors.indigo),
                        _buildStatChip('Girls', '$sumGirls', Colors.pink),
                        _buildStatChip('SC Boys', '$sumScBoys', Colors.deepPurple),
                        _buildStatChip('SC Girls', '$sumScGirls', Colors.deepPurple.shade300),
                        _buildStatChip('OEBC Boys', '$sumOebcBoys', Colors.amber.shade900),
                        _buildStatChip('OEBC Girls', '$sumOebcGirls', Colors.amber.shade700),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Data Entry Matrix Table
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              isAllSchools
                                  ? 'Class-Wise Verified Student Strength Matrix (All Schools Aggregated)'
                                  : 'Class-Wise Verified Student Strength Matrix (${_selectedSchool?.name})',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            Text(
                              isAllSchools ? 'ALL SCHOOLS' : 'UDISE: ${_selectedSchool?.udiseCode ?? ""}',
                              style: const TextStyle(color: Colors.teal, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        HorizontalTableNavWrapper(
                          title: 'Class-Wise Strength Entries',
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 800),
                            child: Table(
                              border: TableBorder.all(color: Colors.grey.shade300),
                              columnWidths: const {
                                0: FlexColumnWidth(1.6),
                                1: FlexColumnWidth(1.2),
                                2: FlexColumnWidth(1.2),
                                3: FlexColumnWidth(1.2),
                                4: FlexColumnWidth(1.2),
                                5: FlexColumnWidth(1.2),
                                6: FlexColumnWidth(1.2),
                                7: FlexColumnWidth(1.4),
                              },
                              children: [
                                TableRow(
                                  decoration: BoxDecoration(color: Colors.teal.shade50),
                                  children: const [
                                    Padding(padding: EdgeInsets.all(10), child: Text('Class Level', style: TextStyle(fontWeight: FontWeight.bold))),
                                    Padding(padding: EdgeInsets.all(10), child: Text('Total Boys', style: TextStyle(fontWeight: FontWeight.bold))),
                                    Padding(padding: EdgeInsets.all(10), child: Text('Total Girls', style: TextStyle(fontWeight: FontWeight.bold))),
                                    Padding(padding: EdgeInsets.all(10), child: Text('SC Boys', style: TextStyle(fontWeight: FontWeight.bold))),
                                    Padding(padding: EdgeInsets.all(10), child: Text('SC Girls', style: TextStyle(fontWeight: FontWeight.bold))),
                                    Padding(padding: EdgeInsets.all(10), child: Text('OEBC Boys', style: TextStyle(fontWeight: FontWeight.bold))),
                                    Padding(padding: EdgeInsets.all(10), child: Text('OEBC Girls', style: TextStyle(fontWeight: FontWeight.bold))),
                                    Padding(padding: EdgeInsets.all(10), child: Text('Class Total', style: TextStyle(fontWeight: FontWeight.bold))),
                                  ],
                                ),
                                ..._classLevels.map((cl) {
                                  final clId = cl['id'] as int;
                                  final m = _controllers[clId];
                                  if (m == null) return const TableRow(children: []);

                                  final b = int.tryParse(m['boys']?.text ?? '0') ?? 0;
                                  final g = int.tryParse(m['girls']?.text ?? '0') ?? 0;

                                  return TableRow(
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                                        child: Text(cl['name'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
                                      ),
                                      _buildNumberCell(m['boys']!, enabled: !isAllSchools),
                                      _buildNumberCell(m['girls']!, enabled: !isAllSchools),
                                      _buildNumberCell(m['sc_boys']!, enabled: !isAllSchools),
                                      _buildNumberCell(m['sc_girls']!, enabled: !isAllSchools),
                                      _buildNumberCell(m['oebc_boys']!, enabled: !isAllSchools),
                                      _buildNumberCell(m['oebc_girls']!, enabled: !isAllSchools),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                                        child: Text('${b + g}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal)),
                                      ),
                                    ],
                                  );
                                }),
                              ],
                            ),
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

  Widget _buildStatChip(String label, String value, Color color) {
    return Column(
      children: [
        Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
      ],
    );
  }

  Widget _buildNumberCell(TextEditingController ctrl, {bool enabled = true}) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: TextField(
        controller: ctrl,
        enabled: enabled,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        onChanged: (val) => setState(() {}),
        decoration: InputDecoration(
          isDense: true,
          filled: !enabled,
          fillColor: !enabled ? Colors.grey.shade100 : Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
    );
  }
}
