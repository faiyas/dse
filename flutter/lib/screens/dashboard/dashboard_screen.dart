import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../database/database_helper.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/region_repository.dart';
import '../../repositories/zone_repository.dart';
import '../../repositories/school_repository.dart';
import '../../services/statistics_print_service.dart';
import '../../services/procurement_budget_service.dart';
import '../../utils/dashboard_breakpoints.dart';
import '../../utils/dashboard_formatters.dart';
import '../../widgets/dashboard/chart_card.dart';
import '../../widgets/dashboard/dashboard_filter_bar.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/dashboard/dashboard_scaffold.dart';
import '../../widgets/dashboard/dashboard_section.dart';
import '../../widgets/dashboard/dashboard_skeleton.dart';
import '../../widgets/dashboard/kpi_card.dart';
import '../../widgets/dashboard/kpi_grid.dart';
import '../../widgets/dashboard/procurement_performance_card.dart';
import '../../widgets/dynamic_charts.dart';
import '../../widgets/print_share_statistics_button.dart';
import '../../widgets/warehouse_stock_analytics_section.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final RegionRepository _regionRepo = RegionRepository();
  final ZoneRepository _zoneRepo = ZoneRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();

  bool _isLoading = true;
  String _activeStockScheme = 'UNIFORM'; // 'UNIFORM', 'NCERT', 'SAMACHEER', 'NOTEBOOK'

  // Master Session selection
  List<Map<String, dynamic>> _academicYears = [];
  int? _selectedAyId; // null = All Academic Sessions Aggregate
  String _selectedAyName = 'All Sessions';

  // Cascading Filters
  List<RegionItem> _regions = [];
  List<ZoneItem> _zones = [];
  List<SchoolItem> _schools = [];

  String _selectedRegion = 'All Regions';
  String _selectedZone = 'All Zones';
  String _selectedSchool = 'All Schools';
  String _selectedClass = 'All Classes';
  String _selectedCaste = 'All Castes';

  final List<String> _classOptions = const [
    'All Classes',
    'Pre-Primary (LKG & UKG)',
    'Primary (I to V)',
    'Middle (VI to VIII)',
    'Elementary (I to VIII)',
    'Secondary (IX & X)',
    'Higher Sec (XI & XII)',
    'LKG',
    'UKG',
    'Class 1',
    'Class 2',
    'Class 3',
    'Class 4',
    'Class 5',
    'Class 6',
    'Class 7',
    'Class 8',
    'Class 9',
    'Class 10',
    'Class 11',
    'Class 11 (Acc)',
    'Class 12',
    'Class 12 (Acc)',
  ];

  List<String> get _regionOptions {
    final list = ['All Regions'];
    list.addAll(_regions.map((r) => r.name));
    return list;
  }

  List<String> get _zoneOptions {
    final list = ['All Zones'];
    for (var z in _zones) {
      if (_selectedRegion == 'All Regions' || z.regionName == _selectedRegion) {
        list.add(z.name);
      }
    }
    return list;
  }

  List<String> get _schoolOptions {
    final list = ['All Schools'];
    for (var s in _schools) {
      if (_selectedZone == 'All Zones' || s.zoneName == _selectedZone) {
        if (_selectedRegion == 'All Regions' || s.regionName == _selectedRegion) {
          list.add(s.name);
        }
      }
    }
    return list;
  }

  // Master KPI counts
  int _regionCount = 0;
  int _zoneCount = 0;
  int _schoolCount = 0;

  // Student metrics
  int _totalStudents = 0;
  int _totalBoys = 0;
  int _totalGirls = 0;
  int _scBoys = 0;
  int _scGirls = 0;
  int _oebcBoys = 0;
  int _oebcGirls = 0;

  // Budget metrics
  double _totalBudget = 0.0;
  double _clothBudget = 0.0;
  double _stitchingBudget = 0.0;
  double _shoeBudget = 0.0;
  double _bagBudget = 0.0;
  double _ncertBooksBudget = 0.0;
  double _samacheerBooksBudget = 0.0;
  double _exerciseNotesBudget = 0.0;
  double _cursiveNotesBudget = 0.0;

  // Scheme Fulfillment metrics (target, oldStock, dist)
  int _uniformTarget = 0;
  int _uniformOldStock = 0;
  int _uniformDist = 0;

  int _ncertTarget = 0;
  int _ncertOldStock = 0;
  int _ncertDist = 0;

  int _samacheerTarget = 0;
  int _samacheerOldStock = 0;
  int _samacheerDist = 0;

  int _exerciseNoteTarget = 0;
  int _exerciseNoteOldStock = 0;
  int _exerciseNoteDist = 0;

  int _cursiveNoteTarget = 0;
  int _cursiveNoteOldStock = 0;
  int _cursiveNoteDist = 0;

  int get _notebookDist => _exerciseNoteDist + _cursiveNoteDist;
  int get _notebookTarget => _exerciseNoteTarget + _cursiveNoteTarget;
  int get _notebookOldStock => _exerciseNoteOldStock + _cursiveNoteOldStock;
  double get _ncertNotesBudget => _exerciseNotesBudget;
  double get _samacheerNotesBudget => _cursiveNotesBudget;

  // Regional breakdown
  List<Map<String, dynamic>> _regionStats = [];

  // Preset comparison data
  List<BarGroup> _yearComparisonGroups = [];
  List<BarGroup> _regionComparisonGroups = [];
  List<BarGroup> _streamComparisonGroups = [];

  // CUSTOM GRAPH & FILTER ENGINE STATE
  String _customChartType = 'BAR'; // 'BAR', 'LINE', 'PIE', 'SCATTER'
  String _customDimension = 'YEAR'; // 'YEAR', 'REGION', 'SCHEME', 'DEMO'
  String _customMetric = 'DISPATCHED'; // 'DISPATCHED', 'STUDENTS', 'STOCK', 'BUDGET'
  String _customSchemeFilter = 'ALL'; // 'ALL', 'UNIFORM', 'NCERT', 'SAMACHEER', 'NOTEBOOK'
  String _customCasteFilter = 'ALL'; // 'ALL', 'SC', 'OEBC'

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  int _firstIntValue(List<Map<String, dynamic>> res) {
    if (res.isEmpty || res.first.values.isEmpty) return 0;
    final val = res.first.values.first;
    return (val as num?)?.toInt() ?? 0;
  }

  Future<void> _loadDashboardData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final db = await DatabaseHelper.instance.database;

      final rList = await _regionRepo.getRegions();
      final zList = await _zoneRepo.getZones();
      final sList = await _schoolRepo.getSchools();
      _regions = rList;
      _zones = zList;
      _schools = sList;

      // 1. Fetch Academic Sessions
      List<Map<String, dynamic>> ayRows = [];
      try {
        ayRows = await db.query('academic_years', orderBy: 'id ASC');
        _academicYears = ayRows;
      } catch (e) {
        debugPrint('Error querying academic_years: $e');
      }

      if (_selectedAyId == null && ayRows.isNotEmpty) {
        final activeRow = ayRows.where((r) => r['is_active'] == 1).firstOrNull ?? ayRows.last;
        _selectedAyId = activeRow['id'] as int;
        _selectedAyName = activeRow['name'] as String;
      } else if (_selectedAyId != null) {
        final match = ayRows.where((r) => r['id'] == _selectedAyId).firstOrNull;
        if (match != null) {
          _selectedAyName = match['name'] as String;
        } else {
          _selectedAyName = 'All Sessions';
        }
      }

      String buildSchoolFilterSql(String prefix) {
        if (_selectedSchool != 'All Schools') {
          return " AND ${prefix}name = '${_selectedSchool.replaceAll("'", "''")}'";
        }
        return '';
      }

      String buildRegionFilterSql(String prefix) {
        if (_selectedRegion != 'All Regions') {
          return " AND ${prefix}name = '${_selectedRegion.replaceAll("'", "''")}'";
        }
        return '';
      }

      String buildZoneFilterSql(String prefix) {
        if (_selectedZone != 'All Zones') {
          return " AND ${prefix}name = '${_selectedZone.replaceAll("'", "''")}'";
        }
        return '';
      }

      String buildClassFilterSql(String prefix) {
        if (_selectedClass == 'All Classes') return '';
        final cfLower = _selectedClass.toLowerCase();
        if (cfLower.contains('pre-primary') || (cfLower.contains('lkg') && cfLower.contains('ukg'))) {
          return " AND (LOWER(${prefix}name) LIKE '%lkg%' OR LOWER(${prefix}name) LIKE '%ukg%')";
        } else if (cfLower.contains('primary (i to v)') || cfLower == 'primary') {
          return " AND ${prefix}display_order BETWEEN 3 AND 7";
        } else if (cfLower.contains('middle') || cfLower.contains('vi to viii')) {
          return " AND ${prefix}display_order BETWEEN 8 AND 10";
        } else if (cfLower.contains('elementary') || cfLower.contains('i to viii')) {
          return " AND ${prefix}display_order BETWEEN 3 AND 10";
        } else if (cfLower.contains('secondary (ix & x)') || cfLower == 'secondary') {
          return " AND ${prefix}display_order BETWEEN 11 AND 12";
        } else if (cfLower.contains('higher sec') || cfLower.contains('xi & xii')) {
          return " AND ${prefix}display_order BETWEEN 13 AND 16";
        } else {
          return " AND LOWER(${prefix}name) = '${cfLower.replaceAll("'", "''")}'";
        }
      }

      // 2. Master Counts
      int rRes = 0, zRes = 0, sRes = 0;
      try {
        rRes = _selectedRegion != 'All Regions' ? 1 : _firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM regions'));
        zRes = _selectedZone != 'All Zones' ? 1 : _firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM zones'));
        sRes = _firstIntValue(await db.rawQuery('''
          SELECT COUNT(DISTINCT s.id) 
          FROM schools s
          LEFT JOIN zones z ON s.zone_id = z.id
          LEFT JOIN regions r ON z.region_id = r.id
          WHERE s.status = 'Active'
          ${buildSchoolFilterSql('s.')}
          ${buildRegionFilterSql('r.')}
          ${buildZoneFilterSql('z.')}
        '''));
      } catch (e) {
        debugPrint('Error querying master counts: $e');
      }

      // 3. Student Census Metrics
      int bCount = 0, gCount = 0, tCount = 0;
      try {
        String studentWhere = 'WHERE 1=1';
        List<dynamic> studentArgs = [];
        if (_selectedAyId != null) {
          studentWhere += ' AND sc.academic_year_id = ?';
          studentArgs.add(_selectedAyId);
        }
        studentWhere += buildSchoolFilterSql('s.');
        studentWhere += buildRegionFilterSql('r.');
        studentWhere += buildZoneFilterSql('z.');
        studentWhere += buildClassFilterSql('cl.');

        final stRes = await db.rawQuery('''
          SELECT SUM(sc.boys_count) as b, SUM(sc.girls_count) as g, SUM(sc.boys_count + sc.girls_count) as total 
          FROM student_counts sc
          JOIN schools s ON sc.school_id = s.id
          LEFT JOIN zones z ON s.zone_id = z.id
          LEFT JOIN regions r ON z.region_id = r.id
          JOIN class_levels cl ON sc.class_level_id = cl.id
          $studentWhere
        ''', studentArgs);

        if (stRes.isNotEmpty && stRes.first['total'] != null) {
          bCount = (stRes.first['b'] as num?)?.toInt() ?? 0;
          gCount = (stRes.first['g'] as num?)?.toInt() ?? 0;
          tCount = (stRes.first['total'] as num?)?.toInt() ?? 0;
        }
      } catch (e) {
        debugPrint('Error querying student_counts: $e');
      }

      // Caste Breakdown
      int scB = 0, scG = 0, oebcB = 0, oebcG = 0;
      try {
        String casteWhere = 'WHERE 1=1';
        List<dynamic> casteArgs = [];
        if (_selectedAyId != null) {
          casteWhere += ' AND sc.academic_year_id = ?';
          casteArgs.add(_selectedAyId);
        }
        casteWhere += buildSchoolFilterSql('s.');
        casteWhere += buildRegionFilterSql('r.');
        casteWhere += buildZoneFilterSql('z.');
        casteWhere += buildClassFilterSql('cl.');

        final casteRes = await db.rawQuery('''
          SELECT cc.code as code, cc.name as name, SUM(csc.boys_count) as b, SUM(csc.girls_count) as g
          FROM caste_student_counts csc
          JOIN caste_categories cc ON csc.caste_category_id = cc.id
          JOIN student_counts sc ON csc.student_count_id = sc.id
          JOIN schools s ON sc.school_id = s.id
          LEFT JOIN zones z ON s.zone_id = z.id
          LEFT JOIN regions r ON z.region_id = r.id
          JOIN class_levels cl ON sc.class_level_id = cl.id
          $casteWhere
          GROUP BY cc.id
        ''', casteArgs);

        for (var r in casteRes) {
          final code = (r['code'] as String? ?? '').toUpperCase();
          final name = (r['name'] as String? ?? '').toUpperCase();
          final isSc = code == 'SC' || name.contains('SCHEDULED');
          final b = (r['b'] as num?)?.toInt() ?? 0;
          final g = (r['g'] as num?)?.toInt() ?? 0;

          if (isSc) {
            scB += b;
            scG += g;
          } else {
            oebcB += b;
            oebcG += g;
          }
        }
      } catch (e) {
        debugPrint('Error querying caste breakdown: $e');
      }

      // 4. Budget Metrics
      double cB = 0.0, sB = 0.0, shoeB = 0.0, bagB = 0.0, nBookB = 0.0, sBookB = 0.0, exNoteB = 0.0, curNoteB = 0.0;
      try {
        if (_selectedAyId != null) {
          final pService = ProcurementBudgetService();
          final bMatrix = await pService.computeProcurementBudgetMatrix(_selectedAyId!);
          cB = bMatrix.getRow('uniforms')?.grandTotal ?? 0.0;
          sB = bMatrix.getRow('stitching_charges')?.grandTotal ?? 0.0;
          shoeB = bMatrix.getRow('shoes')?.grandTotal ?? 0.0;
          bagB = bMatrix.getRow('bags')?.grandTotal ?? 0.0;
          nBookB = bMatrix.getRow('ncert_textbooks')?.grandTotal ?? 0.0;
          sBookB = bMatrix.getRow('samacheer_kalvi')?.grandTotal ?? 0.0;
          exNoteB = bMatrix.getRow('exercise_notebook')?.grandTotal ?? 0.0;
          curNoteB = bMatrix.getRow('cursive_notebook')?.grandTotal ?? 0.0;
        }
      } catch (e) {
        debugPrint('Error querying unified budgets: $e');
      }
      final double totalB = cB + sB + shoeB + bagB + nBookB + sBookB + exNoteB + curNoteB;

      // 5. Uniform Distributions
      int uTgt = 0, uStk = 0, uDist = 0;
      try {
        String uWhere = 'WHERE 1=1';
        List<dynamic> uArgs = [];
        if (_selectedAyId != null) {
          uWhere += ' AND ud.academic_year_id = ?';
          uArgs.add(_selectedAyId);
        }
        uWhere += buildSchoolFilterSql('s.');
        uWhere += buildRegionFilterSql('r.');
        uWhere += buildZoneFilterSql('z.');

        final uRes = await db.rawQuery('''
          SELECT SUM(ud.target_qty) as tgt, SUM(ud.old_stock) as stk, SUM(ud.distributed_qty) as dist
          FROM uniform_distributions ud
          JOIN schools s ON ud.school_id = s.id
          LEFT JOIN zones z ON s.zone_id = z.id
          LEFT JOIN regions r ON z.region_id = r.id
          $uWhere
        ''', uArgs);

        if (uRes.isNotEmpty && uRes.first['tgt'] != null) {
          uTgt = (uRes.first['tgt'] as num?)?.toInt() ?? 0;
          uStk = (uRes.first['stk'] as num?)?.toInt() ?? 0;
          uDist = (uRes.first['dist'] as num?)?.toInt() ?? 0;
        }
      } catch (e) {
        debugPrint('Error querying uniform distributions: $e');
      }

      // 6. Textbook Distributions (NCERT vs Samacheer)
      int ncertT = 0, ncertS = 0, ncertD = 0;
      int samT = 0, samS = 0, samD = 0;
      try {
        String tbWhere = 'WHERE 1=1';
        List<dynamic> tbArgs = [];
        if (_selectedAyId != null) {
          tbWhere += ' AND td.academic_year_id = ?';
          tbArgs.add(_selectedAyId);
        }
        tbWhere += buildSchoolFilterSql('s.');
        tbWhere += buildRegionFilterSql('r.');
        tbWhere += buildZoneFilterSql('z.');
        if (_selectedClass != 'All Classes') {
          tbWhere += " AND (LOWER(tb.applicable_classes) LIKE '%${_selectedClass.toLowerCase().replaceAll("'", "''")}%' OR LOWER(tb.class_level) LIKE '%${_selectedClass.toLowerCase().replaceAll("'", "''")}%')";
        }

        final tbRes = await db.rawQuery('''
          SELECT 
            tb.syllabus as type,
            SUM(td.sc_beneficiaries + td.oebc_beneficiaries) as tgt,
            SUM(td.old_stock) as stk,
            SUM(td.distributed_quantity) as dist
          FROM textbook_distributions td
          JOIN textbooks tb ON td.textbook_id = tb.id
          JOIN schools s ON td.school_id = s.id
          LEFT JOIN zones z ON s.zone_id = z.id
          LEFT JOIN regions r ON z.region_id = r.id
          $tbWhere
          GROUP BY tb.syllabus
        ''', tbArgs);

        for (var r in tbRes) {
          final type = (r['type'] as String? ?? '').toUpperCase();
          final tgt = (r['tgt'] as num?)?.toInt() ?? 0;
          final stk = (r['stk'] as num?)?.toInt() ?? 0;
          final dist = (r['dist'] as num?)?.toInt() ?? 0;

          if (type == 'NCERT') {
            ncertT = tgt;
            ncertS = stk;
            ncertD = dist;
          } else if (type == 'SAMACHEER') {
            samT = tgt;
            samS = stk;
            samD = dist;
          }
        }
      } catch (e) {
        debugPrint('Error querying textbook distributions: $e');
      }

      // 7. Notebook Distributions (Exercise vs Cursive)
      int exT = 0, exS = 0, exD = 0;
      int curT = 0, curS = 0, curD = 0;
      try {
        String nbWhere = 'WHERE 1=1';
        List<dynamic> nbArgs = [];
        if (_selectedAyId != null) {
          nbWhere += ' AND nd.academic_year_id = ?';
          nbArgs.add(_selectedAyId);
        }
        nbWhere += buildSchoolFilterSql('s.');
        nbWhere += buildRegionFilterSql('r.');
        nbWhere += buildZoneFilterSql('z.');
        if (_selectedClass != 'All Classes') {
          nbWhere += " AND (LOWER(ni.applicable_classes) LIKE '%${_selectedClass.toLowerCase().replaceAll("'", "''")}%' OR LOWER(ni.class_level) LIKE '%${_selectedClass.toLowerCase().replaceAll("'", "''")}%')";
        }

        final nbRes = await db.rawQuery('''
          SELECT 
            LOWER(ni.type) as ntype,
            SUM(nd.sc_beneficiaries + nd.oebc_beneficiaries) as tgt,
            SUM(nd.old_stock) as stk,
            SUM(nd.distributed_quantity) as dist
          FROM notebook_distributions nd
          JOIN notebook_items ni ON nd.notebook_item_id = ni.id
          JOIN schools s ON nd.school_id = s.id
          LEFT JOIN zones z ON s.zone_id = z.id
          LEFT JOIN regions r ON z.region_id = r.id
          $nbWhere
          GROUP BY LOWER(ni.type)
        ''', nbArgs);

        for (var row in nbRes) {
          final t = (row['ntype'] as String?) ?? '';
          final isCur = t.contains('cursive');
          final tgt = (row['tgt'] as num?)?.toInt() ?? 0;
          final stk = (row['stk'] as num?)?.toInt() ?? 0;
          final dist = (row['dist'] as num?)?.toInt() ?? 0;

          if (isCur) {
            curT += tgt;
            curS += stk;
            curD += dist;
          } else {
            exT += tgt;
            exS += stk;
            exD += dist;
          }
        }
      } catch (e) {
        debugPrint('Error querying notebook distributions: $e');
      }

      // 8. Year-Wise Comparison Across Academic Sessions
      List<BarGroup> yGroups = [];
      try {
        for (var ay in ayRows) {
          final ayId = ay['id'] as int;
          final ayName = ay['name'] as String;

          final sCount = _firstIntValue(await db.rawQuery('''
            SELECT SUM(sc.boys_count + sc.girls_count) 
            FROM student_counts sc
            JOIN schools s ON sc.school_id = s.id
            LEFT JOIN zones z ON s.zone_id = z.id
            LEFT JOIN regions r ON z.region_id = r.id
            JOIN class_levels cl ON sc.class_level_id = cl.id
            WHERE sc.academic_year_id = ?
            ${buildSchoolFilterSql('s.')}
            ${buildRegionFilterSql('r.')}
            ${buildZoneFilterSql('z.')}
            ${buildClassFilterSql('cl.')}
          ''', [ayId]));

          final uDistCount = _firstIntValue(await db.rawQuery('''
            SELECT SUM(ud.distributed_qty) 
            FROM uniform_distributions ud
            JOIN schools s ON ud.school_id = s.id
            LEFT JOIN zones z ON s.zone_id = z.id
            LEFT JOIN regions r ON z.region_id = r.id
            WHERE ud.academic_year_id = ?
            ${buildSchoolFilterSql('s.')}
            ${buildRegionFilterSql('r.')}
            ${buildZoneFilterSql('z.')}
          ''', [ayId]));

          final tbDistCount = _firstIntValue(await db.rawQuery('''
            SELECT SUM(td.distributed_quantity) 
            FROM textbook_distributions td
            JOIN textbooks tb ON td.textbook_id = tb.id
            JOIN schools s ON td.school_id = s.id
            LEFT JOIN zones z ON s.zone_id = z.id
            LEFT JOIN regions r ON z.region_id = r.id
            WHERE td.academic_year_id = ?
            ${buildSchoolFilterSql('s.')}
            ${buildRegionFilterSql('r.')}
            ${buildZoneFilterSql('z.')}
          ''', [ayId]));

          final nbDistCount = _firstIntValue(await db.rawQuery('''
            SELECT SUM(nd.distributed_quantity) 
            FROM notebook_distributions nd
            JOIN schools s ON nd.school_id = s.id
            LEFT JOIN zones z ON s.zone_id = z.id
            LEFT JOIN regions r ON z.region_id = r.id
            WHERE nd.academic_year_id = ?
            ${buildSchoolFilterSql('s.')}
            ${buildRegionFilterSql('r.')}
            ${buildZoneFilterSql('z.')}
          ''', [ayId]));

          yGroups.add(
            BarGroup(
              label: ayName,
              values: [
                sCount.toDouble(),
                uDistCount.toDouble(),
                tbDistCount.toDouble(),
                nbDistCount.toDouble(),
              ],
            ),
          );
        }
      } catch (e) {
        debugPrint('Error querying year-wise comparison: $e');
      }

      // 9. Regional Breakdown
      List<BarGroup> regGroups = [];
      List<Map<String, dynamic>> regRows = [];
      try {
        regRows = await db.rawQuery('''
          SELECT 
            r.id, r.name,
            COUNT(DISTINCT s.id) as school_count,
            SUM(sc.boys_count + sc.girls_count) as total_students
          FROM regions r
          LEFT JOIN zones z ON z.region_id = r.id
          LEFT JOIN schools s ON s.zone_id = z.id
          LEFT JOIN student_counts sc ON sc.school_id = s.id ${(_selectedAyId != null) ? 'AND sc.academic_year_id = $_selectedAyId' : ''}
          WHERE 1=1
          ${buildRegionFilterSql('r.')}
          ${buildZoneFilterSql('z.')}
          ${buildSchoolFilterSql('s.')}
          GROUP BY r.id
        ''');

        for (var r in regRows) {
          final rName = r['name'] as String? ?? 'Region';
          final schCount = (r['school_count'] as num?)?.toInt() ?? 0;
          final stdCount = (r['total_students'] as num?)?.toInt() ?? 0;

          regGroups.add(
            BarGroup(
              label: rName,
              values: [
                schCount.toDouble(),
                stdCount.toDouble(),
              ],
            ),
          );
        }
      } catch (e) {
        debugPrint('Error querying regional breakdown: $e');
      }

      // 10. Class 11 & 12 Stream Comparison Groups
      List<BarGroup> streamGroups = [];
      try {
        String streamWhere = 'WHERE cl.display_order BETWEEN 13 AND 16';
        List<dynamic> streamArgs = [];
        if (_selectedAyId != null) {
          streamWhere += ' AND sc.academic_year_id = ?';
          streamArgs.add(_selectedAyId);
        }
        streamWhere += buildSchoolFilterSql('s.');
        streamWhere += buildRegionFilterSql('r.');
        streamWhere += buildZoneFilterSql('z.');

        final streamRes = await db.rawQuery('''
          SELECT cl.name as name, SUM(sc.boys_count) as b, SUM(sc.girls_count) as g, SUM(sc.boys_count + sc.girls_count) as total
          FROM student_counts sc
          JOIN schools s ON sc.school_id = s.id
          LEFT JOIN zones z ON s.zone_id = z.id
          LEFT JOIN regions r ON z.region_id = r.id
          JOIN class_levels cl ON sc.class_level_id = cl.id
          $streamWhere
          GROUP BY cl.id, cl.name, cl.display_order
          ORDER BY cl.display_order ASC
        ''', streamArgs);

        for (var row in streamRes) {
          final cName = row['name'] as String? ?? '';
          final b = (row['b'] as num?)?.toDouble() ?? 0.0;
          final g = (row['g'] as num?)?.toDouble() ?? 0.0;
          streamGroups.add(BarGroup(label: cName, values: [b, g]));
        }
      } catch (e) {
        debugPrint('Error querying stream groups: $e');
      }

      if (!mounted) return;
      setState(() {
        _regionCount = rRes;
        _zoneCount = zRes;
        _schoolCount = sRes;

        _totalStudents = tCount;
        _totalBoys = bCount;
        _totalGirls = gCount;

        _scBoys = scB;
        _scGirls = scG;
        _oebcBoys = oebcB;
        _oebcGirls = oebcG;

        _totalBudget = totalB;
        _clothBudget = cB;
        _stitchingBudget = sB;
        _shoeBudget = shoeB;
        _bagBudget = bagB;
        _ncertBooksBudget = nBookB;
        _samacheerBooksBudget = sBookB;
        _exerciseNotesBudget = exNoteB;
        _cursiveNotesBudget = curNoteB;

        _uniformTarget = uTgt;
        _uniformOldStock = uStk;
        _uniformDist = uDist;

        _ncertTarget = ncertT;
        _ncertOldStock = ncertS;
        _ncertDist = ncertD;

        _samacheerTarget = samT;
        _samacheerOldStock = samS;
        _samacheerDist = samD;

        _exerciseNoteTarget = exT;
        _exerciseNoteOldStock = exS;
        _exerciseNoteDist = exD;

        _cursiveNoteTarget = curT;
        _cursiveNoteOldStock = curS;
        _cursiveNoteDist = curD;

        _yearComparisonGroups = yGroups;
        _regionComparisonGroups = regGroups;
        _streamComparisonGroups = streamGroups;
        _regionStats = regRows;

        _isLoading = false;
      });
    } catch (e, st) {
      debugPrint('Critical error loading dashboard data: $e\n$st');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }



  String _calcCompletionRate(int target, int oldStock, int dist) {
    if (target <= 0) return '0.0%';
    final totalFulfilled = oldStock + dist;
    final pct = (totalFulfilled / target * 100).clamp(0.0, 100.0);
    return '${pct.toStringAsFixed(1)}%';
  }

  // BUILD DYNAMIC CUSTOM GRAPH DATA BASED ON FILTERS
  Widget _buildCustomChartCanvas() {
    // 1. If Pie / Donut Chart
    if (_customChartType == 'PIE') {
      List<ChartSegment> segments = [];
      if (_customDimension == 'SCHEME') {
        segments = [
          ChartSegment(label: 'Uniforms', value: _uniformDist > 0 ? _uniformDist.toDouble() : 1.0, color: Colors.deepOrange),
          ChartSegment(label: 'NCERT Books', value: _ncertDist > 0 ? _ncertDist.toDouble() : 1.0, color: Colors.indigo),
          ChartSegment(label: 'Samacheer Books', value: _samacheerDist > 0 ? _samacheerDist.toDouble() : 1.0, color: Colors.teal),
          ChartSegment(label: 'Notebooks', value: _notebookDist > 0 ? _notebookDist.toDouble() : 1.0, color: Colors.blueAccent),
        ];
      } else if (_customDimension == 'DEMO') {
        segments = [
          ChartSegment(label: 'SC Boys', value: _scBoys > 0 ? _scBoys.toDouble() : 1.0, color: Colors.indigo),
          ChartSegment(label: 'SC Girls', value: _scGirls > 0 ? _scGirls.toDouble() : 1.0, color: Colors.purple),
          ChartSegment(label: 'OEBC Boys', value: _oebcBoys > 0 ? _oebcBoys.toDouble() : 1.0, color: Colors.orange),
          ChartSegment(label: 'OEBC Girls', value: _oebcGirls > 0 ? _oebcGirls.toDouble() : 1.0, color: Colors.teal),
        ];
      } else if (_customDimension == 'REGION') {
        final colors = [Colors.amber.shade700, Colors.blue.shade700, Colors.deepOrange.shade600, Colors.purple.shade600];
        int cIdx = 0;
        for (var r in _regionStats) {
          final name = r['name'] as String? ?? 'Region';
          final val = (r['total_students'] as num?)?.toDouble() ?? 10.0;
          segments.add(ChartSegment(label: name, value: val > 0 ? val : 1.0, color: colors[cIdx % colors.length]));
          cIdx++;
        }
        if (segments.isEmpty) {
          segments = [
            ChartSegment(label: 'Puducherry', value: 1800, color: Colors.amber.shade700),
            ChartSegment(label: 'Karaikal', value: 650, color: Colors.blue.shade700),
            ChartSegment(label: 'Mahe', value: 150, color: Colors.deepOrange.shade600),
            ChartSegment(label: 'Yanam', value: 57, color: Colors.purple.shade600),
          ];
        }
      } else {
        // YEAR
        int cIdx = 0;
        final colors = [Colors.blue, Colors.deepOrange, Colors.teal, Colors.purple];
        for (var g in _yearComparisonGroups) {
          final val = g.values.isNotEmpty ? g.values.first : 1.0;
          segments.add(ChartSegment(label: g.label, value: val > 0 ? val : 1.0, color: colors[cIdx % colors.length]));
          cIdx++;
        }
        if (segments.isEmpty) {
          segments = _academicYears.map((ay) {
            return ChartSegment(
              label: ay['name'] as String,
              value: (_totalStudents > 0 ? _totalStudents.toDouble() : 100.0),
              color: Colors.blue,
            );
          }).toList();
        }
      }
      return DynamicPieChart(
        title: '🥧 Custom Filter Pie Chart (${_customDimension.toUpperCase()} Breakdown)',
        segments: segments,
        height: 240,
      );
    }

    // 2. If Scatter Plot
    if (_customChartType == 'SCATTER') {
      List<ScatterPoint> points = [
        ScatterPoint(label: 'Puducherry', x: 12, y: 1800, radius: 12, color: Colors.blue, seriesName: 'Puducherry Region'),
        ScatterPoint(label: 'Karaikal', x: 5, y: 650, radius: 10, color: Colors.deepOrange, seriesName: 'Karaikal Region'),
        ScatterPoint(label: 'Mahe', x: 2, y: 150, radius: 7, color: Colors.teal, seriesName: 'Mahe Region'),
        ScatterPoint(label: 'Yanam', x: 1, y: 57, radius: 5, color: Colors.purple, seriesName: 'Yanam Region'),
      ];
      return DynamicScatterPlot(
        title: '🔵 Custom Interactive 2D Scatter Bubble Plot (Schools vs Enrolled Students)',
        points: points,
        seriesNames: const ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'],
        seriesColors: const [Colors.blue, Colors.deepOrange, Colors.teal, Colors.purple],
        height: 240,
        xLabel: 'Registered Schools',
        yLabel: 'Enrolled Students',
      );
    }

    // 3. If Line Chart or Bar Chart
    List<BarGroup> groups = _customDimension == 'REGION'
        ? (_regionComparisonGroups.isNotEmpty
            ? _regionComparisonGroups
            : [
                BarGroup(label: 'Puducherry', values: [12, 1800]),
                BarGroup(label: 'Karaikal', values: [5, 650]),
                BarGroup(label: 'Mahe', values: [2, 150]),
                BarGroup(label: 'Yanam', values: [1, 57]),
              ])
        : (_yearComparisonGroups.isNotEmpty
            ? _yearComparisonGroups
            : _academicYears.map((ay) => BarGroup(
                label: ay['name'] as String,
                values: [_totalStudents.toDouble(), _uniformDist.toDouble(), (_ncertDist + _samacheerDist).toDouble(), _notebookDist.toDouble()],
              )).toList());

    if (_customChartType == 'LINE') {
      return DynamicLineChart(
        title: '📈 Custom Line Trend Analytics Chart (${_customMetric.toUpperCase()} by ${_customDimension.toUpperCase()})',
        groups: groups,
        seriesNames: const ['Series 1', 'Series 2', 'Series 3', 'Series 4'],
        seriesColors: const [Colors.blue, Colors.deepOrange, Colors.indigo, Colors.teal],
        height: 240,
      );
    }

    // Default BAR Chart
    return DynamicBarChart(
      title: '📊 Custom Grouped Bar Analytics Chart (${_customMetric.toUpperCase()} by ${_customDimension.toUpperCase()})',
      groups: groups,
      seriesNames: const ['Students', 'Uniforms', 'Textbooks', 'Notebooks'],
      seriesColors: const [Colors.blue, Colors.deepOrange, Colors.indigo, Colors.teal],
      height: 240,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const DashboardScaffold(
        isLoading: true,
        loadingWidget: DashboardSkeleton(kpiCount: 4, chartCount: 2),
        children: [],
      );
    }

    final totalSc = _scBoys + _scGirls;
    final totalOebc = _oebcBoys + _oebcGirls;
    final grandDispatched = _uniformDist + _ncertDist + _samacheerDist + _exerciseNoteDist + _cursiveNoteDist;
    final grandOldStock = _uniformOldStock + _ncertOldStock + _samacheerOldStock + _exerciseNoteOldStock + _cursiveNoteOldStock;
    final grandTarget = _uniformTarget + _ncertTarget + _samacheerTarget + _exerciseNoteTarget + _cursiveNoteTarget;
    final grandPending = (grandTarget - (grandOldStock + grandDispatched)) > 0
        ? (grandTarget - (grandOldStock + grandDispatched))
        : 0;
    final grandFulfillmentPct = grandTarget > 0 ? ((grandOldStock + grandDispatched) / grandTarget * 100).clamp(0.0, 100.0) : 0.0;

    // Dynamic Insights from live data
    String topRegionName = 'Puducherry';
    num topRegionStudents = 0;
    for (var r in _regionStats) {
      final cnt = (r['total_students'] as num?) ?? 0;
      if (cnt > topRegionStudents) {
        topRegionStudents = cnt;
        topRegionName = r['name'] as String? ?? 'Puducherry';
      }
    }

    return DashboardScaffold(
      header: DashboardHeader(
        title: 'System Overview & Scheme Distribution Analytics',
        subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • GOVERNMENT OF PUDUCHERRY',
        contextText: 'Scope: $_selectedAyName • $_selectedRegion • $_selectedZone • $_selectedSchool • $_selectedClass',
        statusBadgeText: 'LIVE STATE CENSUS',
        statusBadgeColor: AppTheme.successGreen,
        accentBarColor: AppTheme.primaryGold,
        leadingIcon: const Icon(Icons.dashboard_outlined, color: Colors.white, size: 24),
        actions: [
          PrintShareStatisticsButton(
            onGetPayload: () {
              return StatisticsPrintPayload(
                title: 'Executive System Overview & Scheme Distribution Analytics',
                subtitle: 'Directorate of School Education, Puducherry',
                academicYearName: _selectedAyName,
                modeName: 'Consolidated MIS Statistics',
                kpis: [
                  StatisticMetricItem(
                    label: 'Total Student Beneficiaries',
                    value: DashboardFormatters.formatNumber(_totalStudents),
                    subtitle: 'Boys: $_totalBoys | Girls: $_totalGirls',
                  ),
                  StatisticMetricItem(
                    label: 'SC / OEBC Beneficiaries',
                    value: 'SC: $totalSc | OEBC: $totalOebc',
                    subtitle: 'Caste Matrix Breakdown',
                  ),
                  StatisticMetricItem(
                    label: 'Total Scheme Allocation',
                    value: DashboardFormatters.formatCurrency(_totalBudget),
                    subtitle: 'State Budgetary Fund',
                  ),
                  StatisticMetricItem(
                    label: 'Total Material Dispatched',
                    value: DashboardFormatters.formatNumber(grandDispatched),
                    subtitle: '${grandFulfillmentPct.toStringAsFixed(1)}% Target Fulfilled',
                  ),
                ],
                tableHeaders: const [
                  'Scheme / Module',
                  'Target Demand',
                  'Opening Stock',
                  'Dispatched to Schools',
                  'Pending Demand',
                  'Fulfillment %',
                  'Allocated Budget',
                ],
                tableRows: [
                  [
                    'Uniforms (Cloth & Stitching)',
                    DashboardFormatters.formatNumber(_uniformTarget),
                    DashboardFormatters.formatNumber(_uniformOldStock),
                    DashboardFormatters.formatNumber(_uniformDist),
                    DashboardFormatters.formatNumber(_uniformTarget - (_uniformOldStock + _uniformDist) > 0 ? _uniformTarget - (_uniformOldStock + _uniformDist) : 0),
                    _calcCompletionRate(_uniformTarget, _uniformOldStock, _uniformDist),
                    DashboardFormatters.formatCurrency(_clothBudget + _stitchingBudget),
                  ],
                  [
                    'NCERT Textbooks',
                    DashboardFormatters.formatNumber(_ncertTarget),
                    DashboardFormatters.formatNumber(_ncertOldStock),
                    DashboardFormatters.formatNumber(_ncertDist),
                    DashboardFormatters.formatNumber(_ncertTarget - (_ncertOldStock + _ncertDist) > 0 ? _ncertTarget - (_ncertOldStock + _ncertDist) : 0),
                    _calcCompletionRate(_ncertTarget, _ncertOldStock, _ncertDist),
                    DashboardFormatters.formatCurrency(_ncertBooksBudget),
                  ],
                  [
                    'Samacheer Textbooks',
                    DashboardFormatters.formatNumber(_samacheerTarget),
                    DashboardFormatters.formatNumber(_samacheerOldStock),
                    DashboardFormatters.formatNumber(_samacheerDist),
                    DashboardFormatters.formatNumber(_samacheerTarget - (_samacheerOldStock + _samacheerDist) > 0 ? _samacheerTarget - (_samacheerOldStock + _samacheerDist) : 0),
                    _calcCompletionRate(_samacheerTarget, _samacheerOldStock, _samacheerDist),
                    DashboardFormatters.formatCurrency(_samacheerBooksBudget),
                  ],
                  [
                    'Exercise Notebooks',
                    DashboardFormatters.formatNumber(_exerciseNoteTarget),
                    DashboardFormatters.formatNumber(_exerciseNoteOldStock),
                    DashboardFormatters.formatNumber(_exerciseNoteDist),
                    DashboardFormatters.formatNumber(_exerciseNoteTarget - (_exerciseNoteOldStock + _exerciseNoteDist) > 0 ? _exerciseNoteTarget - (_exerciseNoteOldStock + _exerciseNoteDist) : 0),
                    _calcCompletionRate(_exerciseNoteTarget, _exerciseNoteOldStock, _exerciseNoteDist),
                    DashboardFormatters.formatCurrency(_exerciseNotesBudget),
                  ],
                  [
                    'Cursive Writing Notebooks',
                    DashboardFormatters.formatNumber(_cursiveNoteTarget),
                    DashboardFormatters.formatNumber(_cursiveNoteOldStock),
                    DashboardFormatters.formatNumber(_cursiveNoteDist),
                    DashboardFormatters.formatNumber(_cursiveNoteTarget - (_cursiveNoteOldStock + _cursiveNoteDist) > 0 ? _cursiveNoteTarget - (_cursiveNoteOldStock + _cursiveNoteDist) : 0),
                    _calcCompletionRate(_cursiveNoteTarget, _cursiveNoteOldStock, _cursiveNoteDist),
                    DashboardFormatters.formatCurrency(_cursiveNotesBudget),
                  ],
                ],
                grandTotalRow: [
                  'CONSOLIDATED TOTAL',
                  DashboardFormatters.formatNumber(grandTarget),
                  DashboardFormatters.formatNumber(grandOldStock),
                  DashboardFormatters.formatNumber(grandDispatched),
                  DashboardFormatters.formatNumber(grandPending),
                  '${grandFulfillmentPct.toStringAsFixed(1)}%',
                  DashboardFormatters.formatCurrency(_totalBudget),
                ],
                notes: 'Summary covers state-wide student census across $_regionCount regions, $_zoneCount sub-district zones, and $_schoolCount government and aided schools.',
              );
            },
          ),
          ElevatedButton.icon(
            onPressed: _loadDashboardData,
            icon: const Icon(Icons.refresh, size: 14),
            label: const Text('Refresh'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white24,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
        ],
        bottomChild: Row(
          children: [
            const Icon(Icons.calendar_today, size: 14, color: Colors.white70),
            const SizedBox(width: 8),
            const Text('Academic Session: ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white70)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white12,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.white30),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int?>(
                  dropdownColor: AppTheme.primaryDarkNavy,
                  value: _selectedAyId,
                  hint: const Text('All Sessions Aggregate', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('🌐 All Sessions (Aggregate)'),
                    ),
                    ..._academicYears.map((ay) {
                      return DropdownMenuItem<int?>(
                        value: ay['id'] as int,
                        child: Text('📅 ${ay['name']}'),
                      );
                    }),
                  ],
                  onChanged: (val) {
                    setState(() => _selectedAyId = val);
                    _loadDashboardData();
                  },
                  isDense: true,
                ),
              ),
            ),
          ],
        ),
      ),
      filterBar: DashboardFilterBar(
        filters: [
          FilterDropdownSpec(
            label: 'Region',
            value: _selectedRegion,
            items: _regionOptions,
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedRegion = val;
                  _selectedZone = 'All Zones';
                  _selectedSchool = 'All Schools';
                });
                _loadDashboardData();
              }
            },
          ),
          FilterDropdownSpec(
            label: 'Zone',
            value: _selectedZone,
            items: _zoneOptions,
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedZone = val;
                  _selectedSchool = 'All Schools';
                });
                _loadDashboardData();
              }
            },
          ),
          FilterDropdownSpec(
            label: 'School',
            value: _selectedSchool,
            items: _schoolOptions,
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedSchool = val);
                _loadDashboardData();
              }
            },
          ),
          FilterDropdownSpec(
            label: 'Class',
            value: _selectedClass,
            items: _classOptions,
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedClass = val);
                _loadDashboardData();
              }
            },
          ),
          FilterDropdownSpec(
            label: 'Category',
            value: _selectedCaste,
            items: const ['All Castes', 'SC', 'OEBC'],
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedCaste = val);
                _loadDashboardData();
              }
            },
          ),
        ],
        onRefresh: _loadDashboardData,
        onClear: () {
          setState(() {
            _selectedRegion = 'All Regions';
            _selectedZone = 'All Zones';
            _selectedSchool = 'All Schools';
            _selectedClass = 'All Classes';
            _selectedCaste = 'All Castes';
          });
          _loadDashboardData();
        },
        activeFiltersSummary: {
          'Session': _selectedAyName,
          if (_selectedRegion != 'All Regions') 'Region': _selectedRegion,
          if (_selectedZone != 'All Zones') 'Zone': _selectedZone,
          if (_selectedSchool != 'All Schools') 'School': _selectedSchool,
          if (_selectedClass != 'All Classes') 'Class': _selectedClass,
          if (_selectedCaste != 'All Castes') 'Caste': _selectedCaste,
        },
      ),
      children: [
        // 1. Full-Width Enhanced Quick-Stat Summary Grid
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 1000;
            final isMedium = constraints.maxWidth >= 650;

            final statItems = [
              _buildQuickStatItem('Schools in Scope', DashboardFormatters.formatNumber(_schoolCount), Icons.school_outlined, AppTheme.accentAmber, 'Active Institutions'),
              _buildQuickStatItem('Enrolled Students', DashboardFormatters.formatNumber(_totalStudents), Icons.groups_outlined, Colors.purple, 'Boys: ${DashboardFormatters.formatCompact(_totalBoys)} | Girls: ${DashboardFormatters.formatCompact(_totalGirls)}'),
              _buildQuickStatItem('Total Demand', DashboardFormatters.formatCompact(grandTarget), Icons.assignment_outlined, Colors.blue, 'Gross Material Units'),
              _buildQuickStatItem('Opening Stock', DashboardFormatters.formatCompact(grandOldStock), Icons.inventory_2_outlined, AppTheme.accentTeal, 'Warehouse Inventory'),
              _buildQuickStatItem('Dispatched to Units', DashboardFormatters.formatCompact(grandDispatched), Icons.local_shipping_outlined, AppTheme.successGreen, 'Delivered to Date'),
              _buildQuickStatItem('Scheme Fulfillment', '${grandFulfillmentPct.toStringAsFixed(1)}%', Icons.pie_chart_outline, grandFulfillmentPct >= 100 ? AppTheme.successGreen : AppTheme.accentAmber, grandFulfillmentPct >= 100 ? '100% Fulfilled' : 'In Progress'),
            ];

            if (isWide) {
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderLight),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    for (int i = 0; i < statItems.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(child: statItems[i]),
                    ],
                  ],
                ),
              );
            }

            final columns = isMedium ? 3 : 2;
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: isMedium ? 2.8 : 2.2,
                children: statItems,
              ),
            );
          },
        ),

        const SizedBox(height: 12),

        // 2. Grand State Procurement Performance Overview
        ProcurementPerformanceCard(
          title: 'Consolidated State Scheme Procurement Performance',
          subtitle: 'Combined physical logistics across Uniforms, NCERT, Samacheer, and Notebook schemes',
          requiredDemand: grandTarget.toDouble(),
          availableStock: grandOldStock.toDouble(),
          dispatchedUnits: grandDispatched.toDouble(),
          pendingUnits: grandPending.toDouble(),
          unit: 'Units',
          fulfillmentPercent: grandFulfillmentPct,
          decisionMessage: '$topRegionName accounts for the largest demand ($topRegionStudents students). ${grandPending > 0 ? "Pending dispatch balance of ${DashboardFormatters.formatNumber(grandPending)} units across schools." : "All state student materials fully dispatched."}',
        ),

        const SizedBox(height: 14),

        // 3. Categorized KPI Grids
        DashboardSection(
          title: 'Demographics & Scheme Coverage Performance',
          subtitle: 'Key administrative census and scheme fulfillment indicators across registered institutions',
          icon: Icons.analytics_outlined,
          child: Column(
            children: [
              KpiGrid(
                cards: [
                  KpiCard(
                    title: 'ENROLLED STUDENTS',
                    value: DashboardFormatters.formatNumber(_totalStudents),
                    secondaryValue: 'Boys: ${DashboardFormatters.formatNumber(_totalBoys)} | Girls: ${DashboardFormatters.formatNumber(_totalGirls)}',
                    progress: _totalStudents > 0 ? (_totalBoys / _totalStudents) : 0.5,
                    progressColor: Colors.blue,
                    subtitle: 'Boys vs Girls proportion',
                    icon: Icons.people_outline,
                    accentColor: Colors.purple,
                  ),
                  KpiCard(
                    title: 'GLOBAL SCHEME BUDGET',
                    value: DashboardFormatters.formatCurrency(_totalBudget),
                    secondaryValue: 'Allocated across 6 statutory components',
                    badgeText: _selectedAyName,
                    badgeColor: Colors.green,
                    subtitle: 'State procurement allocation',
                    icon: Icons.payments_outlined,
                    accentColor: Colors.green,
                  ),
                  KpiCard(
                    title: 'MATERIAL FULFILLMENT',
                    value: '${grandFulfillmentPct.toStringAsFixed(1)}%',
                    secondaryValue: 'Dispatched: ${DashboardFormatters.formatNumber(grandDispatched)} / ${DashboardFormatters.formatNumber(grandTarget)}',
                    progress: grandFulfillmentPct / 100,
                    progressColor: grandFulfillmentPct >= 100 ? AppTheme.successGreen : AppTheme.accentAmber,
                    subtitle: 'Pending: ${DashboardFormatters.formatNumber(grandPending)} units',
                    icon: Icons.local_shipping_outlined,
                    accentColor: grandFulfillmentPct >= 100 ? AppTheme.successGreen : AppTheme.accentAmber,
                  ),
                  KpiCard(
                    title: 'REGISTERED INSTITUTIONS',
                    value: DashboardFormatters.formatNumber(_schoolCount),
                    secondaryValue: '$_regionCount Regions • $_zoneCount Sub-District Zones',
                    badgeText: '$_regionCount Regions',
                    badgeColor: AppTheme.accentAmber,
                    subtitle: 'Active beneficiary schools',
                    icon: Icons.account_balance_outlined,
                    accentColor: AppTheme.accentAmber,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              KpiGrid(
                cards: [
                  KpiCard(
                    title: 'UNIFORMS (2-SETS)',
                    value: _calcCompletionRate(_uniformTarget, _uniformOldStock, _uniformDist),
                    secondaryValue: 'Dispatched: ${DashboardFormatters.formatNumber(_uniformDist)} / ${DashboardFormatters.formatNumber(_uniformTarget)} sets',
                    progress: _uniformTarget > 0 ? ((_uniformOldStock + _uniformDist) / _uniformTarget).clamp(0.0, 1.0) : 0.0,
                    subtitle: 'Budget: ${DashboardFormatters.formatCurrency(_clothBudget + _stitchingBudget)}',
                    icon: Icons.dry_cleaning_outlined,
                    accentColor: Colors.deepOrange,
                  ),
                  KpiCard(
                    title: 'NCERT TEXTBOOKS',
                    value: _calcCompletionRate(_ncertTarget, _ncertOldStock, _ncertDist),
                    secondaryValue: 'Dispatched: ${DashboardFormatters.formatNumber(_ncertDist)} / ${DashboardFormatters.formatNumber(_ncertTarget)} books',
                    progress: _ncertTarget > 0 ? ((_ncertOldStock + _ncertDist) / _ncertTarget).clamp(0.0, 1.0) : 0.0,
                    subtitle: 'Budget: ${DashboardFormatters.formatCurrency(_ncertBooksBudget)}',
                    icon: Icons.menu_book_outlined,
                    accentColor: Colors.indigo,
                  ),
                  KpiCard(
                    title: 'SAMACHEER TEXTBOOKS',
                    value: _calcCompletionRate(_samacheerTarget, _samacheerOldStock, _samacheerDist),
                    secondaryValue: 'Dispatched: ${DashboardFormatters.formatNumber(_samacheerDist)} / ${DashboardFormatters.formatNumber(_samacheerTarget)} books',
                    progress: _samacheerTarget > 0 ? ((_samacheerOldStock + _samacheerDist) / _samacheerTarget).clamp(0.0, 1.0) : 0.0,
                    subtitle: 'Budget: ${DashboardFormatters.formatCurrency(_samacheerBooksBudget)}',
                    icon: Icons.auto_stories_outlined,
                    accentColor: Colors.teal,
                  ),
                  KpiCard(
                    title: 'NOTEBOOKS SCHEME',
                    value: _calcCompletionRate(_notebookTarget, _notebookOldStock, _notebookDist),
                    secondaryValue: 'Dispatched: ${DashboardFormatters.formatNumber(_notebookDist)} / ${DashboardFormatters.formatNumber(_notebookTarget)} copies',
                    progress: _notebookTarget > 0 ? ((_notebookOldStock + _notebookDist) / _notebookTarget).clamp(0.0, 1.0) : 0.0,
                    subtitle: 'Budget: ${DashboardFormatters.formatCurrency(_ncertNotesBudget + _samacheerNotesBudget)}',
                    icon: Icons.collections_bookmark_outlined,
                    accentColor: Colors.blueAccent,
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 8),

        // 4. Interactive Visual Analytics Workspace (2-Column Responsive Grid)
        DashboardSection(
          title: 'Comparative Trends & Regional Analytics',
          subtitle: 'Multi-session performance, regional school coverage, and demographic shares',
          icon: Icons.bar_chart_outlined,
          headerTrailing: MultiGraphPageExportButton(
            pageTitle: 'Executive Dashboard Analytics',
            academicYearName: _selectedAyName,
            getAvailableGraphs: () {
              final graphs = <StatisticsPrintPayload>[];

              final yearRows = <List<String>>[];
              for (var g in _yearComparisonGroups) {
                yearRows.add([
                  g.label,
                  ...g.values.map((v) => DashboardFormatters.formatNumber(v.toInt())),
                ]);
              }
              graphs.add(
                StatisticsPrintPayload(
                  title: '📅 Year-Wise Academic Session Comparison (All Data)',
                  subtitle: 'Directorate of School Education, Puducherry',
                  academicYearName: _selectedAyName,
                  modeName: 'Multi-Session Trend Comparison',
                  tableHeaders: const ['Academic Session', 'Students Enrolled', 'Uniform Sets', 'Textbook Copies', 'Notebook Copies'],
                  tableRows: yearRows,
                ),
              );

              final regionRows = <List<String>>[];
              for (var r in _regionStats) {
                regionRows.add([
                  r['name'] as String? ?? 'Region',
                  DashboardFormatters.formatNumber((r['school_count'] as num?)?.toInt() ?? 0),
                  DashboardFormatters.formatNumber((r['total_students'] as num?)?.toInt() ?? 0),
                ]);
              }
              graphs.add(
                StatisticsPrintPayload(
                  title: '🏛️ Regional School & Student Coverage',
                  subtitle: 'Directorate of School Education, Puducherry',
                  academicYearName: _selectedAyName,
                  modeName: 'Territorial Distribution Analytics',
                  tableHeaders: const ['Region Territory', 'Schools Count', 'Enrolled Students'],
                  tableRows: regionRows,
                ),
              );

              return graphs;
            },
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= DashboardBreakpoints.desktopMedium;

              return Column(
                children: [
                  // Row 1: Session Trends + Regional Coverage
                  if (isWide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 6,
                          child: ChartCard(
                            title: '📅 Year-Wise Academic Session Comparison',
                            subtitle: 'Multi-year student enrollment and material distribution metrics',
                            chart: DynamicBarChart(
                              title: '📅 Year-Wise Academic Session Comparison (All Data)',
                              height: 250,
                              unit: 'units',
                              seriesNames: const ['Students', 'Uniforms', 'Textbooks', 'Notebooks'],
                              seriesColors: const [Colors.blue, Colors.deepOrange, Colors.indigo, Colors.teal],
                              groups: _yearComparisonGroups.isNotEmpty
                                  ? _yearComparisonGroups
                                  : _academicYears.map((ay) => BarGroup(
                                      label: ay['name'] as String,
                                      values: [_totalStudents.toDouble(), _uniformDist.toDouble(), (_ncertDist + _samacheerDist).toDouble(), _notebookDist.toDouble()],
                                    )).toList(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 5,
                          child: ChartCard(
                            title: '🏛️ Regional School & Student Coverage',
                            subtitle: 'Territorial institutional density and student counts',
                            chart: DynamicBarChart(
                              title: '🏛️ Regional School & Student Coverage',
                              height: 250,
                              unit: '',
                              seriesNames: const ['Schools Count', 'Enrolled Students'],
                              seriesColors: const [AppTheme.accentAmber, AppTheme.primaryNavy],
                              groups: _regionComparisonGroups.isNotEmpty
                                  ? _regionComparisonGroups
                                  : [
                                      BarGroup(label: 'Puducherry', values: [12, 1800]),
                                      BarGroup(label: 'Karaikal', values: [5, 650]),
                                      BarGroup(label: 'Mahe', values: [2, 150]),
                                      BarGroup(label: 'Yanam', values: [1, 57]),
                                    ],
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Column(
                      children: [
                        ChartCard(
                          title: '📅 Year-Wise Academic Session Comparison',
                          chart: DynamicBarChart(
                            title: '📅 Year-Wise Academic Session Comparison',
                            height: 240,
                            seriesNames: const ['Students', 'Uniforms', 'Textbooks', 'Notebooks'],
                            seriesColors: const [Colors.blue, Colors.deepOrange, Colors.indigo, Colors.teal],
                            groups: _yearComparisonGroups,
                          ),
                        ),
                        const SizedBox(height: 14),
                        ChartCard(
                          title: '🏛️ Regional School & Student Coverage',
                          chart: DynamicBarChart(
                            title: '🏛️ Regional School & Student Coverage',
                            height: 240,
                            seriesNames: const ['Schools Count', 'Enrolled Students'],
                            seriesColors: const [AppTheme.accentAmber, AppTheme.primaryNavy],
                            groups: _regionComparisonGroups,
                          ),
                        ),
                      ],
                    ),

                  const SizedBox(height: 14),

                  // Row 2: Class 11/12 Academic Streams + Demographic Shares Donut
                  if (isWide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 6,
                          child: ChartCard(
                            title: '🎓 Class 11 & 12 Academic Streams Enrollment',
                            subtitle: 'General vs Accounts / Commerce stream student census',
                            chart: DynamicBarChart(
                              title: '🎓 Class 11 & 12 Academic Streams Enrollment (General vs Accounts)',
                              height: 240,
                              unit: 'students',
                              seriesNames: const ['Boys', 'Girls'],
                              seriesColors: const [AppTheme.primaryNavy, AppTheme.accentTeal],
                              groups: _streamComparisonGroups.isNotEmpty
                                  ? _streamComparisonGroups
                                  : [
                                      BarGroup(label: 'Class 11 (General)', values: [120, 140]),
                                      BarGroup(label: 'Class 11 (Acc)', values: [45, 50]),
                                      BarGroup(label: 'Class 12 (General)', values: [110, 135]),
                                      BarGroup(label: 'Class 12 (Acc)', values: [40, 48]),
                                    ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 5,
                          child: ChartCard(
                            title: '👥 Beneficiaries Demographic Category Share',
                            subtitle: 'Scheduled Caste (SC) vs OEBC / General student breakdown',
                            chart: DynamicDonutChart(
                              title: '👥 Beneficiaries Demographic Category Share',
                              centerText: DashboardFormatters.formatNumber(_totalStudents),
                              centerSubtext: 'Total Students',
                              height: 240,
                              segments: [
                                ChartSegment(label: 'SC Boys', value: _scBoys > 0 ? _scBoys.toDouble() : 1.0, color: Colors.indigo),
                                ChartSegment(label: 'SC Girls', value: _scGirls > 0 ? _scGirls.toDouble() : 1.0, color: Colors.purple),
                                ChartSegment(label: 'OEBC Boys', value: _oebcBoys > 0 ? _oebcBoys.toDouble() : 1.0, color: Colors.orange),
                                ChartSegment(label: 'OEBC Girls', value: _oebcGirls > 0 ? _oebcGirls.toDouble() : 1.0, color: Colors.teal),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Column(
                      children: [
                        ChartCard(
                          title: '🎓 Class 11 & 12 Academic Streams Enrollment',
                          chart: DynamicBarChart(
                            title: '🎓 Class 11 & 12 Academic Streams Enrollment',
                            height: 240,
                            seriesNames: const ['Boys', 'Girls'],
                            seriesColors: const [AppTheme.primaryNavy, AppTheme.accentTeal],
                            groups: _streamComparisonGroups,
                          ),
                        ),
                        const SizedBox(height: 14),
                        ChartCard(
                          title: '👥 Beneficiaries Demographic Category Share',
                          chart: DynamicDonutChart(
                            title: '👥 Beneficiaries Demographic Category Share',
                            centerText: DashboardFormatters.formatNumber(_totalStudents),
                            centerSubtext: 'Total Students',
                            height: 240,
                            segments: [
                              ChartSegment(label: 'SC Boys', value: _scBoys > 0 ? _scBoys.toDouble() : 1.0, color: Colors.indigo),
                              ChartSegment(label: 'SC Girls', value: _scGirls > 0 ? _scGirls.toDouble() : 1.0, color: Colors.purple),
                              ChartSegment(label: 'OEBC Boys', value: _oebcBoys > 0 ? _oebcBoys.toDouble() : 1.0, color: Colors.orange),
                              ChartSegment(label: 'OEBC Girls', value: _oebcGirls > 0 ? _oebcGirls.toDouble() : 1.0, color: Colors.teal),
                            ],
                          ),
                        ),
                      ],
                    ),

                  const SizedBox(height: 14),

                  // Row 3: Grand Procurement Fulfillment + Scheme Budget Breakdown
                  if (isWide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: ChartCard(
                            title: '📦 Grand Procurement Fulfillment Distribution',
                            subtitle: 'Dispatched units vs school stock vs pending deficit',
                            chart: DynamicDonutChart(
                              title: '📦 Grand Procurement Fulfillment Distribution',
                              centerText: DashboardFormatters.formatNumber(grandDispatched),
                              centerSubtext: 'Dispatched Units',
                              height: 240,
                              segments: [
                                ChartSegment(
                                  label: 'Newly Dispatched',
                                  value: grandDispatched > 0 ? grandDispatched.toDouble() : 1.0,
                                  color: AppTheme.successGreen,
                                ),
                                ChartSegment(
                                  label: 'School Opening Stock',
                                  value: grandOldStock.toDouble(),
                                  color: Colors.blue,
                                ),
                                ChartSegment(
                                  label: 'Pending Allocation Deficit',
                                  value: grandPending.toDouble(),
                                  color: Colors.amber.shade700,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 6,
                          child: Card(
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: const BorderSide(color: AppTheme.borderLight, width: 1),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '💰 Scheme Budget Allocation Breakdown',
                                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.textMain),
                                          ),
                                          SizedBox(height: 2),
                                          Text(
                                            'Distribution across 6 statutory budget allocations',
                                            style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        DashboardFormatters.formatCurrency(_totalBudget),
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.successGreen),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  _buildBudgetItemProgress('Fabric Cloth Scheme', _clothBudget, _totalBudget, Colors.blue),
                                  _buildBudgetItemProgress('Tailoring / Stitching Charge', _stitchingBudget, _totalBudget, Colors.deepOrange),
                                  _buildBudgetItemProgress('Shoes Scheme', _shoeBudget, _totalBudget, Colors.amber.shade700),
                                  _buildBudgetItemProgress('School Bags Scheme', _bagBudget, _totalBudget, Colors.cyan),
                                  _buildBudgetItemProgress('NCERT Textbooks', _ncertBooksBudget, _totalBudget, Colors.indigo),
                                  _buildBudgetItemProgress('Samacheer Kalvi Textbooks', _samacheerBooksBudget, _totalBudget, Colors.teal),
                                  _buildBudgetItemProgress('Exercise Notebooks', _exerciseNotesBudget, _totalBudget, Colors.purple),
                                  _buildBudgetItemProgress('Cursive Writing Notebooks', _cursiveNotesBudget, _totalBudget, Colors.pink.shade700),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Column(
                      children: [
                        ChartCard(
                          title: '📦 Grand Procurement Fulfillment Distribution',
                          chart: DynamicDonutChart(
                            title: '📦 Grand Procurement Fulfillment Distribution',
                            centerText: DashboardFormatters.formatNumber(grandDispatched),
                            centerSubtext: 'Dispatched Units',
                            height: 240,
                            segments: [
                              ChartSegment(label: 'Newly Dispatched', value: grandDispatched > 0 ? grandDispatched.toDouble() : 1.0, color: AppTheme.successGreen),
                              ChartSegment(label: 'School Opening Stock', value: grandOldStock.toDouble(), color: Colors.blue),
                              ChartSegment(label: 'Pending Allocation Deficit', value: grandPending.toDouble(), color: Colors.amber.shade700),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Card(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: const BorderSide(color: AppTheme.borderLight, width: 1),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('💰 Scheme Budget Breakdown (${DashboardFormatters.formatCurrency(_totalBudget)})', style: const TextStyle(fontWeight: FontWeight.bold)),
                                const SizedBox(height: 12),
                                _buildBudgetItemProgress('Fabric Cloth Scheme', _clothBudget, _totalBudget, Colors.blue),
                                _buildBudgetItemProgress('Stitching Charge', _stitchingBudget, _totalBudget, Colors.deepOrange),
                                _buildBudgetItemProgress('NCERT Books', _ncertBooksBudget, _totalBudget, Colors.indigo),
                                _buildBudgetItemProgress('Samacheer Books', _samacheerBooksBudget, _totalBudget, Colors.teal),
                                _buildBudgetItemProgress('Notebooks', _ncertNotesBudget + _samacheerNotesBudget, _totalBudget, Colors.purple),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              );
            },
          ),
        ),

        const SizedBox(height: 16),

        // 5. Interactive Custom Analytics & Graph Builder Card
        DashboardSection(
          title: 'Custom Multi-Filter Graph Studio',
          subtitle: 'Interactive visual analytics builder with dynamic dimensions, metrics, and chart types',
          icon: Icons.tune,
          headerTrailing: PrintShareStatisticsButton(
            label: 'Print / Share Graph',
            onGetPayload: () {
              final rows = <List<String>>[];
              if (_customDimension == 'REGION') {
                for (var r in _regionStats) {
                  rows.add([
                    r['name'] as String? ?? 'Region',
                    DashboardFormatters.formatNumber((r['school_count'] as num?)?.toInt() ?? 0),
                    DashboardFormatters.formatNumber((r['total_students'] as num?)?.toInt() ?? 0),
                    DashboardFormatters.formatNumber((r['boys'] as num?)?.toInt() ?? 0),
                    DashboardFormatters.formatNumber((r['girls'] as num?)?.toInt() ?? 0),
                  ]);
                }
              } else if (_customDimension == 'SCHEME') {
                rows.addAll([
                  ['Uniforms Scheme', DashboardFormatters.formatNumber(_uniformDist), DashboardFormatters.formatCurrency(_clothBudget + _stitchingBudget)],
                  ['NCERT Textbooks', DashboardFormatters.formatNumber(_ncertDist), DashboardFormatters.formatCurrency(_ncertBooksBudget)],
                  ['Samacheer Textbooks', DashboardFormatters.formatNumber(_samacheerDist), DashboardFormatters.formatCurrency(_samacheerBooksBudget)],
                  ['Notebooks', DashboardFormatters.formatNumber(_notebookDist), DashboardFormatters.formatCurrency(_ncertNotesBudget + _samacheerNotesBudget)],
                ]);
              } else if (_customDimension == 'DEMO') {
                rows.addAll([
                  ['Scheduled Caste (SC) Boys', DashboardFormatters.formatNumber(_scBoys)],
                  ['Scheduled Caste (SC) Girls', DashboardFormatters.formatNumber(_scGirls)],
                  ['OEBC Boys', DashboardFormatters.formatNumber(_oebcBoys)],
                  ['OEBC Girls', DashboardFormatters.formatNumber(_oebcGirls)],
                ]);
              } else {
                for (var g in _yearComparisonGroups) {
                  rows.add([
                    g.label,
                    ...g.values.map((v) => DashboardFormatters.formatNumber(v.toInt())),
                  ]);
                }
              }

              return StatisticsPrintPayload(
                title: 'Interactive Studio Graph Statistics ($_customChartType Chart • $_customDimension Analysis)',
                subtitle: 'Directorate of School Education, Puducherry',
                academicYearName: _selectedAyName,
                modeName: 'Multi-Filter Graph Studio (Scheme: $_customSchemeFilter, Demo: $_customCasteFilter, Metric: $_customMetric)',
                kpis: [
                  StatisticMetricItem(label: 'Visual Chart Format', value: '$_customChartType Chart', subtitle: 'Dynamic Graph'),
                  StatisticMetricItem(label: 'Grouping Dimension', value: _customDimension, subtitle: 'Active Aggregation'),
                  StatisticMetricItem(label: 'Target Metric', value: _customMetric, subtitle: 'Data Dimension'),
                ],
                tableHeaders: _customDimension == 'REGION'
                    ? const ['Region Territory', 'Schools', 'Total Students', 'Boys', 'Girls']
                    : (_customDimension == 'SCHEME'
                        ? const ['Scheme Component', 'Dispatched Units', 'Allocated Budget']
                        : (_customDimension == 'DEMO'
                            ? const ['Demographic Category', 'Census Count']
                            : const ['Academic Session', 'Students', 'Uniforms', 'Textbooks', 'Notebooks'])),
                tableRows: rows,
                notes: 'Generated from Custom Interactive Graph Studio with filter criteria Scheme: $_customSchemeFilter, Demographics: $_customCasteFilter, Metric: $_customMetric.',
              );
            },
          ),
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: AppTheme.borderLight, width: 1),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Filter Controls
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Scheme Filter
                      SizedBox(
                        width: 195,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _customSchemeFilter,
                          decoration: const InputDecoration(
                            labelText: 'Scheme Scope',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'ALL', child: Text('All Schemes', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'UNIFORM', child: Text('Uniform Scheme', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'NCERT', child: Text('NCERT Books', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'SAMACHEER', child: Text('Samacheer Books', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'NOTEBOOK', child: Text('Notebooks', overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (val) {
                            if (val != null) setState(() => _customSchemeFilter = val);
                          },
                        ),
                      ),
                      // Demographic Filter
                      SizedBox(
                        width: 195,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _customCasteFilter,
                          decoration: const InputDecoration(
                            labelText: 'Demographics',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'ALL', child: Text('All Demographics', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'SC', child: Text('Scheduled Caste (SC)', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'OEBC', child: Text('OEBC Category', overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (val) {
                            if (val != null) setState(() => _customCasteFilter = val);
                          },
                        ),
                      ),
                      // Metric Selection
                      SizedBox(
                        width: 195,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _customMetric,
                          decoration: const InputDecoration(
                            labelText: 'Metric Variable',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'DISPATCHED', child: Text('Dispatched Qty', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'STUDENTS', child: Text('Enrolled Students', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'STOCK', child: Text('Opening Stock', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'BUDGET', child: Text('Allocated Budget', overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (val) {
                            if (val != null) setState(() => _customMetric = val);
                          },
                        ),
                      ),
                      // Dimension Selection
                      SizedBox(
                        width: 195,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _customDimension,
                          decoration: const InputDecoration(
                            labelText: 'Group Dimension',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'YEAR', child: Text('By Academic Year', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'REGION', child: Text('By Region Territory', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'SCHEME', child: Text('By Scheme', overflow: TextOverflow.ellipsis)),
                            DropdownMenuItem(value: 'DEMO', child: Text('By Demographic', overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (val) {
                            if (val != null) setState(() => _customDimension = val);
                          },
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // Chart Type ChoiceChips
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'Format: ',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.textMuted),
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.bar_chart, size: 14),
                        label: const Text('Bar', style: TextStyle(fontSize: 11)),
                        selected: _customChartType == 'BAR',
                        onSelected: (sel) {
                          if (sel) setState(() => _customChartType = 'BAR');
                        },
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.show_chart, size: 14),
                        label: const Text('Line', style: TextStyle(fontSize: 11)),
                        selected: _customChartType == 'LINE',
                        onSelected: (sel) {
                          if (sel) setState(() => _customChartType = 'LINE');
                        },
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.pie_chart, size: 14),
                        label: const Text('Pie / Donut', style: TextStyle(fontSize: 11)),
                        selected: _customChartType == 'PIE',
                        onSelected: (sel) {
                          if (sel) setState(() => _customChartType = 'PIE');
                        },
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.bubble_chart, size: 14),
                        label: const Text('Scatter', style: TextStyle(fontSize: 11)),
                        selected: _customChartType == 'SCATTER',
                        onSelected: (sel) {
                          if (sel) setState(() => _customChartType = 'SCATTER');
                        },
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Live Custom Chart Canvas
                  _buildCustomChartCanvas(),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 16),

        // 6. Multi-Scheme Fulfillment Matrix Card
        DashboardSection(
          title: 'Multi-Scheme Fulfillment Performance Matrix',
          subtitle: 'Institutional demand vs school stock vs dispatched balance across all 4 procurement schemes',
          icon: Icons.table_chart_outlined,
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: AppTheme.borderLight, width: 1),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSchemeMatrixRow('Uniform Sets Scheme', _uniformTarget, _uniformOldStock, _uniformDist, Colors.deepOrange),
                  const Divider(height: 18, color: AppTheme.borderLight),
                  _buildSchemeMatrixRow('NCERT Textbooks', _ncertTarget, _ncertOldStock, _ncertDist, Colors.indigo),
                  const Divider(height: 18, color: AppTheme.borderLight),
                  _buildSchemeMatrixRow('Samacheer Kalvi Textbooks', _samacheerTarget, _samacheerOldStock, _samacheerDist, Colors.teal),
                  const Divider(height: 18, color: AppTheme.borderLight),
                  _buildSchemeMatrixRow('Exercise Notebooks', _exerciseNoteTarget, _exerciseNoteOldStock, _exerciseNoteDist, Colors.blueAccent),
                  const Divider(height: 18, color: AppTheme.borderLight),
                  _buildSchemeMatrixRow('Cursive Writing Notebooks', _cursiveNoteTarget, _cursiveNoteOldStock, _cursiveNoteDist, Colors.pinkAccent),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 16),

        // 7. Central Warehouse Stock Explorer Section
        DashboardSection(
          title: 'Central Warehouse Stock & Material Inventory Explorer',
          subtitle: 'Live warehouse opening stock, inward receipts, dispatches, and school demand balance',
          icon: Icons.inventory_2_outlined,
          headerTrailing: Wrap(
            spacing: 6,
            children: [
              ChoiceChip(
                label: const Text('Uniforms', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                selected: _activeStockScheme == 'UNIFORM',
                onSelected: (sel) {
                  if (sel) setState(() => _activeStockScheme = 'UNIFORM');
                },
              ),
              ChoiceChip(
                label: const Text('NCERT Books', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                selected: _activeStockScheme == 'NCERT',
                onSelected: (sel) {
                  if (sel) setState(() => _activeStockScheme = 'NCERT');
                },
              ),
              ChoiceChip(
                label: const Text('Samacheer Books', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                selected: _activeStockScheme == 'SAMACHEER',
                onSelected: (sel) {
                  if (sel) setState(() => _activeStockScheme = 'SAMACHEER');
                },
              ),
              ChoiceChip(
                label: const Text('Notebooks', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                selected: _activeStockScheme == 'NOTEBOOK',
                onSelected: (sel) {
                  if (sel) setState(() => _activeStockScheme = 'NOTEBOOK');
                },
              ),
            ],
          ),
          child: WarehouseStockAnalyticsSection(
            key: ValueKey('dash_stock_${_activeStockScheme}_${_selectedAyId ?? 1}'),
            schemeType: _activeStockScheme,
            academicYearId: _selectedAyId ?? 1,
            academicYearName: _selectedAyName,
            targetStockTab: _activeStockScheme == 'UNIFORM'
                ? AppTab.uniformStock
                : (_activeStockScheme == 'NCERT'
                    ? AppTab.ncertStock
                    : (_activeStockScheme == 'SAMACHEER'
                        ? AppTab.samacheerStock
                        : AppTab.notebookStock)),
            isActual: false,
          ),
        ),
      ],
    );
  }

  Widget _buildQuickStatItem(String label, String value, IconData icon, Color color, String subtitle) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 22, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textMuted,
                    letterSpacing: 0.4,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textMain,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBudgetItemProgress(String label, double val, double total, Color color) {
    final pct = total > 0 ? (val / total * 100).clamp(0.0, 100.0) : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textMain)),
              Text(
                '${DashboardFormatters.formatCurrency(val)} (${pct.toStringAsFixed(1)}%)',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: pct / 100,
              backgroundColor: color.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(color),
              minHeight: 5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSchemeMatrixRow(String label, int target, int oldStock, int dist, Color color) {
    final totalFulfilled = oldStock + dist;
    final pct = target > 0 ? (totalFulfilled / target * 100).clamp(0.0, 100.0) : 0.0;
    final pending = (target - totalFulfilled) > 0 ? (target - totalFulfilled) : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textMain)),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: pct >= 100 ? Colors.green.shade50 : Colors.amber.shade50,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: pct >= 100 ? Colors.green.shade300 : Colors.amber.shade300),
              ),
              child: Text(
                '${pct.toStringAsFixed(1)}% Fulfilled',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: pct >= 100 ? Colors.green.shade900 : Colors.amber.shade900,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Demand: ${DashboardFormatters.formatNumber(target)}', style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
            Text('Stock: ${DashboardFormatters.formatNumber(oldStock)}', style: const TextStyle(fontSize: 11, color: Colors.blue)),
            Text('Dispatched: ${DashboardFormatters.formatNumber(dist)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy)),
            Text('Pending: ${DashboardFormatters.formatNumber(pending)}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: pending > 0 ? Colors.red : Colors.green)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: pct / 100,
            backgroundColor: color.withValues(alpha: 0.12),
            valueColor: AlwaysStoppedAnimation<Color>(color),
            minHeight: 5,
          ),
        ),
      ],
    );
  }
}
