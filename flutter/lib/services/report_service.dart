import 'dart:convert';
import 'dart:io';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import '../database/database_helper.dart';
import '../models/cloth_material_requirement_model.dart';
import '../models/school_wise_cloth_requirement_model.dart';
import '../models/school_wise_pieces_requirement_model.dart';
import '../models/stitching_cost_model.dart';
import 'excel_service.dart';
import '../models/scheme_financial_abstract_model.dart';
import '../models/item_wise_indent_model.dart';

class AnnexureRowData {
  final List<String> cells;
  AnnexureRowData(this.cells);
}

class AnnexureReportData {
  final String title;
  final String code; // 'ANNEXURE_I' to 'ANNEXURE_VI'
  final List<String> headers;
  final List<AnnexureRowData> rows;

  AnnexureReportData({
    required this.title,
    required this.code,
    required this.headers,
    required this.rows,
  });
}

class ReportService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<String> _getAcademicYearName(dynamic db, int academicYearId) async {
    final ayRes = await db.query(
      'academic_years',
      where: 'id = ?',
      whereArgs: [academicYearId],
      limit: 1,
    );
    if (ayRes.isNotEmpty) {
      return (ayRes.first['name'] as String? ?? '').trim();
    }
    final activeAy = await db.query(
      'academic_years',
      orderBy: 'is_active DESC, id DESC',
      limit: 1,
    );
    if (activeAy.isNotEmpty) {
      return (activeAy.first['name'] as String? ?? '').trim();
    }
    return '';
  }

  Future<String> _getPreviousAcademicYearName(
    dynamic db,
    int academicYearId,
    String currentAyName,
  ) async {
    try {
      final prevAyRes = await db.rawQuery(
        'SELECT name FROM academic_years WHERE id < ? ORDER BY id DESC LIMIT 1',
        [academicYearId],
      );
      if (prevAyRes.isNotEmpty && prevAyRes.first['name'] != null) {
        final pName = (prevAyRes.first['name'] as String).trim();
        if (pName.isNotEmpty) return pName;
      }
    } catch (_) {}

    // Fallback: parse string pattern e.g. 2026-27 or 2026-2027
    final parts = currentAyName.split(RegExp(r'[-/]'));
    if (parts.isNotEmpty) {
      final startYear = int.tryParse(parts[0].trim());
      if (startYear != null) {
        final prevStart = startYear - 1;
        if (parts.length > 1 && parts[1].trim().length == 2) {
          final prevEnd = (startYear % 100).toString().padLeft(2, '0');
          return '$prevStart-$prevEnd';
        } else if (parts.length > 1 && parts[1].trim().length == 4) {
          return '$prevStart-$startYear';
        }
        return '$prevStart-${startYear % 100}';
      }
    }
    return '2025-26';
  }

  bool _isRegionMatch(String? dbRegion, String targetRegion) {
    final raw = (dbRegion ?? '').toLowerCase().trim();
    final target = targetRegion.toLowerCase().trim();
    if (target.contains('puducherry') || target.contains('pondicherry')) {
      return raw.isEmpty ||
          raw.contains('puducherry') ||
          raw.contains('pondicherry') ||
          raw.contains('pondy');
    }
    if (target.contains('karaikal')) return raw.contains('karaikal');
    if (target.contains('mahe')) return raw.contains('mahe');
    if (target.contains('yanam')) return raw.contains('yanam');
    return raw == target;
  }

  bool _isClassEligibleForSchool(String? allowedClassesStr, String className) {
    if (allowedClassesStr == null || allowedClassesStr.trim().isEmpty)
      return true;
    final allowed = allowedClassesStr
        .toLowerCase()
        .split(',')
        .map((c) => c.trim())
        .toSet();
    if (allowed.contains('all') || allowed.isEmpty) return true;
    final cLower = className.toLowerCase().trim();
    final norm = cLower.replaceAll('(acc)', '').replaceAll('acc', '').trim();
    return allowed.contains(cLower) || allowed.contains(norm);
  }

  int? _resolveClassIndex(String? rawName) {
    if (rawName == null || rawName.trim().isEmpty) return null;
    final clean = rawName.trim();
    final lower = clean.toLowerCase();

    if (lower == 'lkg' || lower == 'pre-kg' || lower == 'prekg') return 0;
    if (lower == 'ukg' || lower == 'kg') return 1;

    final romanMap = {
      'i': 2,
      'ii': 3,
      'iii': 4,
      'iv': 5,
      'v': 6,
      'vi': 7,
      'vii': 8,
      'viii': 9,
      'ix': 10,
      'x': 11,
      'xi': 12,
      'xii': 13,
    };
    final stripped = lower
        .replaceAll('class', '')
        .replaceAll('standard', '')
        .replaceAll('std', '')
        .replaceAll('(acc)', '')
        .replaceAll('acc', '')
        .replaceAll('st', '')
        .replaceAll('nd', '')
        .replaceAll('rd', '')
        .replaceAll('th', '')
        .trim();

    if (romanMap.containsKey(stripped)) {
      return romanMap[stripped];
    }

    final digits = RegExp(r'\d+').firstMatch(clean)?.group(0);
    if (digits != null) {
      final numVal = int.tryParse(digits);
      if (numVal != null && numVal >= 1 && numVal <= 12) {
        return numVal + 1; // 1->2, 2->3, ..., 12->13
      }
    }

    return null;
  }

  /// Master Splitted Matrix Report Generator
  Future<AnnexureReportData> generateSplittedMatrixReport(
    int academicYearId, {
    required String reportTitle,
    String code = 'ANNEXURE_REPORT',
    int uniformSetCount = 2,
    double bookDiscountPct = 0.0,
    double bufferPct = 0.0,
    bool includeUniformDetails = false,
    bool includeTextbookDetails = false,
    bool includeNotebookDetails = false,
    String? regionFilter,
    String? zoneFilter,
    String? schoolFilter,
    String? schoolTypeFilter,
    String? casteFilter,
    String notebookTypeFilter = 'Exercise', // 'Exercise', 'Cursive', 'Combined'
    String syllabus = 'SAMACHEER',
    bool isActual = false,
  }) async {
    await _dbHelper.ensureSchoolBenefitSchemaPublic();
    final db = await _dbHelper.database;

    final ayName = await _getAcademicYearName(db, academicYearId);

    final headers = [
      'STANDARD / CATEGORY',
      'LKG',
      'UKG',
      'I',
      'II',
      'III',
      'IV',
      'V',
      'VI',
      'VII',
      'VIII',
      'TOTAL LKG TO VIII',
      'IX',
      'X',
      'XI',
      'XII',
      'TOTAL IX TO XII',
      'GRAND TOTAL',
    ];

    final classMap = {
      'LKG': 0,
      'UKG': 1,
      'Class 1': 2,
      'I': 2,
      'Class 2': 3,
      'II': 3,
      'Class 3': 4,
      'III': 4,
      'Class 4': 5,
      'IV': 5,
      'Class 5': 6,
      'V': 6,
      'Class 6': 7,
      'VI': 7,
      'Class 7': 8,
      'VII': 8,
      'Class 8': 9,
      'VIII': 9,
      'Class 9': 10,
      'IX': 10,
      'Class 10': 11,
      'X': 11,
      'Class 11': 12,
      'XI': 12,
      'Class 11 (Acc)': 12,
      'XI (Acc)': 12,
      'Class 12': 13,
      'XII': 13,
      'Class 12 (Acc)': 13,
      'XII (Acc)': 13,
    };

    final Map<int, Map<String, List<int>>> sectionCounts = {
      0: {'Govt': List.filled(14, 0), 'Aided': List.filled(14, 0)},
      1: {'Govt': List.filled(14, 0), 'Aided': List.filled(14, 0)},
      2: {'Govt': List.filled(14, 0), 'Aided': List.filled(14, 0)},
      3: {'Govt': List.filled(14, 0), 'Aided': List.filled(14, 0)},
    };

    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual
        ? 'actual_caste_student_counts'
        : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    final isNcert = reportTitle.toUpperCase().contains('NCERT') ||
        code.toUpperCase().contains('NCERT') ||
        syllabus.toUpperCase() == 'NCERT';
    final syl = isNcert ? 'NCERT' : 'SAMACHEER';

    final String benefitCondition;
    if (includeNotebookDetails && !includeUniformDetails) {
      final nbTypeNorm = notebookTypeFilter.trim().toUpperCase();
      if (nbTypeNorm == 'CURSIVE') {
        benefitCondition = 'AND COALESCE(sbs.cursive_notebook_enabled, 1) = 1';
      } else if (nbTypeNorm == 'COMBINED' || nbTypeNorm == 'ALL') {
        benefitCondition =
            'AND (COALESCE(sbs.exercise_notebook_enabled, 1) = 1 OR COALESCE(sbs.cursive_notebook_enabled, 1) = 1)';
      } else {
        benefitCondition = 'AND COALESCE(sbs.exercise_notebook_enabled, 1) = 1';
      }
    } else if (includeUniformDetails) {
      benefitCondition = 'AND COALESCE(sbs.uniform_enabled, 1) = 1';
    } else if (includeTextbookDetails) {
      benefitCondition = isNcert
          ? 'AND COALESCE(sbs.ncert_enabled, 1) = 1'
          : 'AND COALESCE(sbs.samacheer_enabled, 1) = 1';
    } else {
      benefitCondition = '';
    }

    String sql =
        '''
      SELECT 
        COALESCE(cc.code, 'OEBC') as caste_code,
        s.management_type,
        cl.name as class_name,
        COALESCE(r.name, '') as region_name,
        COALESCE(sbs.uniform_enabled, 1) as uniform_enabled,
        sbs.uniform_classes,
        COALESCE(sbs.exercise_notebook_enabled, 1) as exercise_notebook_enabled,
        sbs.exercise_notebook_classes,
        COALESCE(sbs.cursive_notebook_enabled, 1) as cursive_notebook_enabled,
        sbs.cursive_notebook_classes,
        COALESCE(sbs.samacheer_enabled, 1) as samacheer_enabled,
        sbs.samacheer_classes,
        COALESCE(sbs.ncert_enabled, 1) as ncert_enabled,
        sbs.ncert_classes,
        SUM(COALESCE(csc.boys_count, sc.boys_count)) as boys,
        SUM(COALESCE(csc.girls_count, sc.girls_count)) as girls
      FROM $scTable sc
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      LEFT JOIN $cscTable csc ON csc.$cscFk = sc.id
      LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
      WHERE sc.academic_year_id = ?
        $benefitCondition
    ''';
    final List<dynamic> whereArgs = [academicYearId];

    if (regionFilter != null &&
        regionFilter.isNotEmpty &&
        regionFilter != 'All Regions') {
      sql += ' AND UPPER(TRIM(r.name)) = UPPER(TRIM(?))';
      whereArgs.add(regionFilter);
    }
    if (zoneFilter != null &&
        zoneFilter.isNotEmpty &&
        zoneFilter != 'All Zones') {
      sql += ' AND UPPER(TRIM(z.name)) = UPPER(TRIM(?))';
      whereArgs.add(zoneFilter);
    }
    if (schoolFilter != null &&
        schoolFilter.isNotEmpty &&
        schoolFilter != 'All Schools') {
      sql += ' AND UPPER(TRIM(s.name)) = UPPER(TRIM(?))';
      whereArgs.add(schoolFilter);
    }
    if (schoolTypeFilter != null &&
        schoolTypeFilter.isNotEmpty &&
        schoolTypeFilter != 'All School Types') {
      sql += ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }

    sql += ' GROUP BY cc.code, s.management_type, cl.name, r.name, sbs.uniform_classes, sbs.exercise_notebook_classes, sbs.cursive_notebook_classes, sbs.samacheer_classes, sbs.ncert_classes, sbs.uniform_enabled, sbs.exercise_notebook_enabled, sbs.cursive_notebook_enabled, sbs.samacheer_enabled, sbs.ncert_enabled';

    final res = await db.rawQuery(sql, whereArgs);

    final Map<int, int> nbPiecesPerClassIndex = {};
    Map<String, dynamic> accRegCounts = {};
    int accBookQty = 2;
    if (includeNotebookDetails) {
      try {
        final accItemRows = await db.rawQuery(
          "SELECT elective_region_counts FROM notebook_items WHERE code = 'E_ACC_ACCTS' LIMIT 1",
        );
        if (accItemRows.isNotEmpty && accItemRows.first['elective_region_counts'] != null) {
          accRegCounts = jsonDecode(accItemRows.first['elective_region_counts'] as String);
        }
      } catch (_) {}

      try {
        final accCfgRows = await db.rawQuery('''
          SELECT COALESCE(nc.quantity_per_student, 2) as qty
          FROM notebook_configurations nc
          JOIN notebook_items ni ON nc.notebook_item_id = ni.id
          WHERE ni.code = 'E_ACC_ACCTS'
          LIMIT 1
        ''');
        if (accCfgRows.isNotEmpty) {
          accBookQty = (accCfgRows.first['qty'] as num?)?.toInt() ?? 2;
        }
      } catch (_) {}

      try {
        final nbTypeNorm = notebookTypeFilter.trim().toUpperCase();
        String whereClause;
        if (nbTypeNorm == 'CURSIVE') {
          whereClause = "UPPER(TRIM(ni.type)) = 'CURSIVE'";
        } else if (nbTypeNorm == 'COMBINED' || nbTypeNorm == 'ALL') {
          whereClause = "nc.class_level_id NOT IN (45, 46)";
        } else {
          whereClause = "UPPER(TRIM(ni.type)) = 'EXERCISE' AND nc.class_level_id NOT IN (45, 46)";
        }

        final nbCfgRows = await db.rawQuery('''
          SELECT cl.name as class_name, SUM(nc.quantity_per_student) as total_qty
          FROM notebook_configurations nc
          JOIN notebook_items ni ON nc.notebook_item_id = ni.id
          JOIN class_levels cl ON nc.class_level_id = cl.id
          WHERE $whereClause
          GROUP BY cl.name
        ''');
        for (var r in nbCfgRows) {
          final cName = (r['class_name'] as String? ?? '').trim();
          final cIdx = classMap[cName];
          final q = (r['total_qty'] as num?)?.toInt() ?? 0;
          if (cIdx != null) {
            nbPiecesPerClassIndex[cIdx] = (nbPiecesPerClassIndex[cIdx] ?? 0) + q;
          }
        }
      } catch (_) {}
    }

    final Map<int, int> tbPiecesPerClassIndex = {};
    final Map<int, double> tbAvgRatePerClassIndex = {};
    if (includeTextbookDetails) {
      try {
        final tbCfgRows = await db.rawQuery('''
          SELECT cl.name as class_name, 
                 SUM(COALESCE(tc.quantity_per_student, 1)) as total_qty,
                 AVG(t.rate) as avg_rate
          FROM textbook_configurations tc
          JOIN textbooks t ON tc.textbook_id = t.id
          JOIN class_levels cl ON tc.class_level_id = cl.id
          WHERE UPPER(t.syllabus) = ?
          GROUP BY cl.name
        ''', [syl]);
        for (var r in tbCfgRows) {
          final cName = (r['class_name'] as String? ?? '').trim();
          final cIdx = classMap[cName];
          final q = (r['total_qty'] as num?)?.toInt() ?? 0;
          final rt = (r['avg_rate'] as num?)?.toDouble() ?? 0.0;
          if (cIdx != null) {
            tbPiecesPerClassIndex[cIdx] = (tbPiecesPerClassIndex[cIdx] ?? 0) + q;
            tbAvgRatePerClassIndex[cIdx] = rt;
          }
        }
      } catch (_) {}
    }

    final Map<int, double> boysShirtMeters = {};
    final Map<int, double> boysPantMeters = {};
    final Map<int, double> boysTailoringCosts = {};
    final Map<int, double> girlsShirtMeters = {};
    final Map<int, double> girlsSkirtMeters = {};
    final Map<int, double> girlsChudiMeters = {};
    final Map<int, double> girlsCoatMeters = {};
    final Map<int, double> girlsTailoringCosts = {};

    if (includeUniformDetails) {
      try {
        final ucRows = await db.rawQuery('''
          SELECT cl.name as class_name, UPPER(TRIM(uc.gender)) as gender, 
                 UPPER(TRIM(ui.code)) as item_code, uc.meter
          FROM uniform_configurations uc
          JOIN uniform_items ui ON uc.uniform_item_id = ui.id
          JOIN class_levels cl ON uc.class_level_id = cl.id
        ''');
        for (var r in ucRows) {
          final cName = (r['class_name'] as String? ?? '').trim();
          final cIdx = classMap[cName];
          if (cIdx == null) continue;
          final g = (r['gender'] as String? ?? '').toUpperCase();
          final code = (r['item_code'] as String? ?? '').toUpperCase();
          final m = (r['meter'] as num?)?.toDouble() ?? 0.0;

          if (g.contains('BOY')) {
            if (code == 'SHIRT') boysShirtMeters[cIdx] = m;
            if (code == 'BOTTOM') boysPantMeters[cIdx] = m;
          } else if (g.contains('GIRL')) {
            if (code == 'SHIRT') girlsShirtMeters[cIdx] = m;
            if (code == 'BOTTOM') girlsSkirtMeters[cIdx] = m;
            if (code == 'GIRLS PANT') girlsChudiMeters[cIdx] = m;
            if (code == 'OVERCOAT') girlsCoatMeters[cIdx] = m;
          }
        }

        final tcRows = await db.rawQuery('''
          SELECT cl.name as class_name, UPPER(TRIM(tc.gender)) as gender, tc.cost
          FROM tailoring_costs tc
          JOIN class_levels cl ON tc.class_level_id = cl.id
        ''');
        for (var r in tcRows) {
          final cName = (r['class_name'] as String? ?? '').trim();
          final cIdx = classMap[cName];
          if (cIdx == null) continue;
          final g = (r['gender'] as String? ?? '').toUpperCase();
          final cost = (r['cost'] as num?)?.toDouble() ?? 0.0;

          if (g.contains('BOY')) {
            boysTailoringCosts[cIdx] = cost;
          } else if (g.contains('GIRL')) {
            girlsTailoringCosts[cIdx] = cost;
          }
        }
      } catch (_) {}
    }

    final Map<int, double> nbAvgRatePerClassIndex = {};
    if (includeNotebookDetails) {
      try {
        final nbRateRows = await db.rawQuery('''
          SELECT cl.name as class_name, AVG(ni.rate) as avg_rate
          FROM notebook_configurations nc
          JOIN notebook_items ni ON nc.notebook_item_id = ni.id
          JOIN class_levels cl ON nc.class_level_id = cl.id
          WHERE ni.rate > 0
          GROUP BY cl.name
        ''');
        for (var r in nbRateRows) {
          final cName = (r['class_name'] as String? ?? '').trim();
          final cIdx = classMap[cName];
          final rt = (r['avg_rate'] as num?)?.toDouble() ?? 0.0;
          if (cIdx != null && rt > 0) {
            nbAvgRatePerClassIndex[cIdx] = rt;
          }
        }
      } catch (_) {}
    }

    final Map<int, List<int>> sectionAcc = {
      0: List.filled(14, 0),
      1: List.filled(14, 0),
      2: List.filled(14, 0),
      3: List.filled(14, 0),
    };

    if (includeNotebookDetails || (includeTextbookDetails && isNcert)) {
      try {
        final hsSchoolRows = await db.rawQuery('''
          SELECT s.id as school_id, COALESCE(cc.code, 'OEBC') as caste_code, cl.name as class_name, COALESCE(r.name, '') as region_name,
                 sbs.exercise_notebook_enabled, sbs.exercise_notebook_classes,
                 sbs.ncert_enabled, sbs.ncert_classes,
                 SUM(COALESCE(csc.boys_count, sc.boys_count)) as boys,
                 SUM(COALESCE(csc.girls_count, sc.girls_count)) as girls
          FROM $scTable sc
          JOIN class_levels cl ON sc.class_level_id = cl.id
          JOIN schools s ON sc.school_id = s.id
          LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
          LEFT JOIN zones z ON s.zone_id = z.id
          LEFT JOIN regions r ON z.region_id = r.id
          LEFT JOIN $cscTable csc ON csc.$cscFk = sc.id
          LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
          WHERE sc.academic_year_id = ?
            AND (cl.name LIKE '%11%' OR cl.name LIKE '%12%')
          GROUP BY s.id, cc.code, cl.name, r.name, sbs.exercise_notebook_enabled, sbs.exercise_notebook_classes, sbs.ncert_enabled, sbs.ncert_classes
        ''', [academicYearId]);

        for (var hr in hsSchoolRows) {
          final cName = (hr['class_name'] as String? ?? '').trim();
          final cIndex = classMap[cName];
          if (cIndex != 12 && cIndex != 13) continue;
          final int cIdx = cIndex!;

          if (includeNotebookDetails) {
            if ((hr['exercise_notebook_enabled'] as int? ?? 1) == 0) continue;
            final nbClasses = hr['exercise_notebook_classes'] as String?;
            if (!_isClassEligibleForSchool(nbClasses, cName)) continue;
          } else if (includeTextbookDetails && isNcert) {
            if ((hr['ncert_enabled'] as int? ?? 1) == 0) continue;
            final tbClasses = hr['ncert_classes'] as String?;
            if (!_isClassEligibleForSchool(tbClasses, cName)) continue;
          }

          final bCount = (hr['boys'] as num?)?.toInt() ?? 0;
          final gCount = (hr['girls'] as num?)?.toInt() ?? 0;
          final caste = (hr['caste_code'] as String? ?? '').toUpperCase();
          final regName = (hr['region_name'] as String? ?? '').trim().toLowerCase();

          Map<String, dynamic>? rCfg;
          for (var entry in accRegCounts.entries) {
            final k = entry.key.toLowerCase();
            if (k.contains(regName) || regName.contains(k)) {
              rCfg = entry.value as Map<String, dynamic>?;
              break;
            }
          }
          rCfg ??= accRegCounts['Puducherry'] as Map<String, dynamic>?;

          final cKey = cIndex == 12 ? '11' : '12';
          final cTot = (rCfg?['class_$cKey'] as num? ?? 0).toInt();
          final cAcc = (rCfg?['class_${cKey}_acc'] as num? ?? 0).toInt();
          final totCat = cTot + cAcc;
          final ratio = totCat > 0 ? (cAcc / totCat) : 0.5;

          final totAcc = ((bCount + gCount) * ratio).round();
          final bAcc = (bCount + gCount > 0)
              ? (totAcc * bCount / (bCount + gCount)).round()
              : 0;
          final gAcc = totAcc - bAcc;

          if (caste.contains('SC')) {
            sectionAcc[2]![cIdx] += bAcc;
            sectionAcc[3]![cIdx] += gAcc;
          } else {
            sectionAcc[0]![cIdx] += bAcc;
            sectionAcc[1]![cIdx] += gAcc;
          }
        }
      } catch (_) {}
    }

    for (var r in res) {
      final cName = r['class_name'] as String? ?? '';
      if (includeNotebookDetails && !includeUniformDetails) {
        final nbTypeNorm = notebookTypeFilter.trim().toUpperCase();
        if (nbTypeNorm == 'CURSIVE') {
          if ((r['cursive_notebook_enabled'] as int? ?? 1) == 0) continue;
          final cClasses = r['cursive_notebook_classes'] as String?;
          if (!_isClassEligibleForSchool(cClasses, cName)) continue;
        } else if (nbTypeNorm == 'COMBINED' || nbTypeNorm == 'ALL') {
          final isExEligible = (r['exercise_notebook_enabled'] as int? ?? 1) == 1 &&
              _isClassEligibleForSchool(r['exercise_notebook_classes'] as String?, cName);
          final isCurEligible = (r['cursive_notebook_enabled'] as int? ?? 1) == 1 &&
              _isClassEligibleForSchool(r['cursive_notebook_classes'] as String?, cName);
          if (!isExEligible && !isCurEligible) continue;
        } else {
          if ((r['exercise_notebook_enabled'] as int? ?? 1) == 0) continue;
          final nbClasses = r['exercise_notebook_classes'] as String?;
          if (!_isClassEligibleForSchool(nbClasses, cName)) continue;
        }
      } else if (includeUniformDetails) {
        if ((r['uniform_enabled'] as int? ?? 1) == 0) continue;
        final uClasses = r['uniform_classes'] as String?;
        if (!_isClassEligibleForSchool(uClasses, cName)) continue;
      } else if (includeTextbookDetails) {
        if (isNcert) {
          if ((r['ncert_enabled'] as int? ?? 1) == 0) continue;
          final tbClasses = r['ncert_classes'] as String?;
          if (!_isClassEligibleForSchool(tbClasses, cName)) continue;
        } else {
          if ((r['samacheer_enabled'] as int? ?? 1) == 0) continue;
          final tbClasses = r['samacheer_classes'] as String?;
          if (!_isClassEligibleForSchool(tbClasses, cName)) continue;
        }
      }

      final caste = (r['caste_code'] as String? ?? '').toUpperCase();
      final mgmt = (r['management_type'] as String? ?? '').toLowerCase();
      final bCount = (r['boys'] as num?)?.toInt() ?? 0;
      final gCount = (r['girls'] as num?)?.toInt() ?? 0;

      final cIndex = classMap[cName];
      if (cIndex == null) continue;

      final isAided = mgmt.contains('aided');
      final mgmtKey = isAided ? 'Aided' : 'Govt';

      if (caste.contains('SC')) {
        sectionCounts[2]![mgmtKey]![cIndex] += bCount; // BOYS (SC)
        sectionCounts[3]![mgmtKey]![cIndex] += gCount; // GIRLS (SC)
      } else {
        sectionCounts[0]![mgmtKey]![cIndex] += bCount; // BOYS (OEBC)
        sectionCounts[1]![mgmtKey]![cIndex] += gCount; // GIRLS (OEBC)
      }

    }

    List<String> buildMatrixRow(String label, List<num> vals) {
      final t1To8 = vals.sublist(0, 10).fold<num>(0, (a, b) => a + b);
      final t9To12 = vals.sublist(10, 14).fold<num>(0, (a, b) => a + b);
      final grandTotal = t1To8 + t9To12;

      final res = <String>[label];
      for (int i = 0; i < 10; i++) {
        res.add(
          vals[i] == 0
              ? ''
              : (vals[i] is int
                    ? '${vals[i]}'
                    : (vals[i] as double).toStringAsFixed(1)),
        );
      }
      res.add(
        t1To8 == 0
            ? ''
            : (t1To8 is int ? '$t1To8' : (t1To8 as double).toStringAsFixed(1)),
      );
      for (int i = 10; i < 14; i++) {
        res.add(
          vals[i] == 0
              ? ''
              : (vals[i] is int
                    ? '${vals[i]}'
                    : (vals[i] as double).toStringAsFixed(1)),
        );
      }
      res.add(
        t9To12 == 0
            ? ''
            : (t9To12 is int
                  ? '$t9To12'
                  : (t9To12 as double).toStringAsFixed(1)),
      );
      res.add(
        grandTotal == 0
            ? ''
            : (grandTotal is int
                  ? '$grandTotal'
                  : (grandTotal as double).toStringAsFixed(1)),
      );

      return res;
    }

    final List<AnnexureRowData> rows = [];
    final List<_SplittedMatrixSection> activeSections = [];

    final isCombined = casteFilter == null ||
        casteFilter.isEmpty ||
        casteFilter.toUpperCase() == 'COMBINED' ||
        casteFilter.toUpperCase() == 'ALL' ||
        casteFilter.toUpperCase() == 'TOTAL';
    final isSplit = casteFilter?.toUpperCase() == 'SPLIT';
    final isOEBC = casteFilter?.toUpperCase() == 'OEBC';
    final isSC = casteFilter?.toUpperCase() == 'SC';

    if (isCombined && !isSplit) {
      final bGovt = List<int>.generate(
        14,
        (i) => sectionCounts[0]!['Govt']![i] + sectionCounts[2]!['Govt']![i],
      );
      final bAided = List<int>.generate(
        14,
        (i) => sectionCounts[0]!['Aided']![i] + sectionCounts[2]!['Aided']![i],
      );
      final bAcc = List<int>.generate(
        14,
        (i) => (sectionAcc[0]?[i] ?? 0) + (sectionAcc[2]?[i] ?? 0),
      );
      activeSections.add(
        _SplittedMatrixSection(
          title: 'BOYS (COMBINED OEBC + SC)',
          isBoys: true,
          gCounts: bGovt,
          aCounts: bAided,
          accCounts: bAcc,
        ),
      );

      final gGovt = List<int>.generate(
        14,
        (i) => sectionCounts[1]!['Govt']![i] + sectionCounts[3]!['Govt']![i],
      );
      final gAided = List<int>.generate(
        14,
        (i) => sectionCounts[1]!['Aided']![i] + sectionCounts[3]!['Aided']![i],
      );
      final gAcc = List<int>.generate(
        14,
        (i) => (sectionAcc[1]?[i] ?? 0) + (sectionAcc[3]?[i] ?? 0),
      );
      activeSections.add(
        _SplittedMatrixSection(
          title: 'GIRLS (COMBINED OEBC + SC)',
          isBoys: false,
          gCounts: gGovt,
          aCounts: gAided,
          accCounts: gAcc,
        ),
      );

      final totGovt = List<int>.generate(14, (i) => bGovt[i] + gGovt[i]);
      final totAided = List<int>.generate(14, (i) => bAided[i] + gAided[i]);
      final totAcc = List<int>.generate(14, (i) => bAcc[i] + gAcc[i]);
      activeSections.add(
        _SplittedMatrixSection(
          title: 'CONSOLIDATED STATE TOTAL (BOYS + GIRLS: ALL COMMUNITIES)',
          isBoys: false,
          isCombined: true,
          gCounts: totGovt,
          aCounts: totAided,
          accCounts: totAcc,
          bGovtCounts: bGovt,
          bAidedCounts: bAided,
          gGovtCounts: gGovt,
          gAidedCounts: gAided,
        ),
      );
    } else {
      if (isOEBC || isSplit) {
        activeSections.add(
          _SplittedMatrixSection(
            title: 'BOYS (OEBC)',
            isBoys: true,
            gCounts: sectionCounts[0]!['Govt']!,
            aCounts: sectionCounts[0]!['Aided']!,
            accCounts: sectionAcc[0] ?? List.filled(14, 0),
          ),
        );
        activeSections.add(
          _SplittedMatrixSection(
            title: 'GIRLS (OEBC)',
            isBoys: false,
            gCounts: sectionCounts[1]!['Govt']!,
            aCounts: sectionCounts[1]!['Aided']!,
            accCounts: sectionAcc[1] ?? List.filled(14, 0),
          ),
        );
      }
      if (isSC || isSplit) {
        activeSections.add(
          _SplittedMatrixSection(
            title: 'BOYS (SC)',
            isBoys: true,
            gCounts: sectionCounts[2]!['Govt']!,
            aCounts: sectionCounts[2]!['Aided']!,
            accCounts: sectionAcc[2] ?? List.filled(14, 0),
          ),
        );
        activeSections.add(
          _SplittedMatrixSection(
            title: 'GIRLS (SC)',
            isBoys: false,
            gCounts: sectionCounts[3]!['Govt']!,
            aCounts: sectionCounts[3]!['Aided']!,
            accCounts: sectionAcc[3] ?? List.filled(14, 0),
          ),
        );
      }
    }

    for (var sec in activeSections) {
      final bannerRow = List<String>.filled(18, '');
      bannerRow[0] = sec.title;
      rows.add(AnnexureRowData(bannerRow));

      final gCounts = sec.gCounts;
      final aCounts = sec.aCounts;
      final totCounts = List<int>.generate(14, (i) => gCounts[i] + aCounts[i]);

      rows.add(
        AnnexureRowData(buildMatrixRow('Govt. Schools [$ayName]', gCounts)),
      );
      rows.add(
        AnnexureRowData(buildMatrixRow('Aided Schools [$ayName]', aCounts)),
      );
      rows.add(
        AnnexureRowData(buildMatrixRow('Total Beneficiaries', totCounts)),
      );

      final isBoys = sec.isBoys;

      if (includeUniformDetails) {
        final mult = uniformSetCount.toDouble();
        final bufferFactor = 1.0 + (bufferPct / 100.0);
        final setsMultiplier = uniformSetCount / 2.0;

        if (sec.isCombined) {
          final bTot = List<int>.generate(
            14,
            (i) => (sec.bGovtCounts?[i] ?? 0) + (sec.bAidedCounts?[i] ?? 0),
          );
          final gTot = List<int>.generate(
            14,
            (i) => (sec.gGovtCounts?[i] ?? 0) + (sec.gAidedCounts?[i] ?? 0),
          );

          final shirtMeters = List<double>.generate(14, (i) {
            final bm = boysShirtMeters[i] ?? 0.0;
            final gm = girlsShirtMeters[i] ?? 0.0;
            return (bTot[i] * bm * mult) + (gTot[i] * gm * mult);
          });
          final pantMeters = List<double>.generate(14, (i) {
            final m = boysPantMeters[i] ?? 0.0;
            return bTot[i] * m * mult;
          });
          final skirtMeters = List<double>.generate(14, (i) {
            final m = girlsSkirtMeters[i] ?? 0.0;
            return gTot[i] * m * mult;
          });
          final chudiMeters = List<double>.generate(14, (i) {
            final m = girlsChudiMeters[i] ?? 0.0;
            return gTot[i] * m * mult;
          });
          final coatMeters = List<double>.generate(14, (i) {
            final m = girlsCoatMeters[i] ?? 0.0;
            return gTot[i] * m * mult;
          });
          final tailoringCost = List<double>.generate(14, (i) {
            final bCost = boysTailoringCosts[i] ?? 0.0;
            final gCost = girlsTailoringCosts[i] ?? 0.0;
            return (bTot[i] * bCost * setsMultiplier) +
                (gTot[i] * gCost * setsMultiplier);
          });

          final shirtGross = shirtMeters.map((v) => v * bufferFactor).toList();
          final pantGross = pantMeters.map((v) => v * bufferFactor).toList();
          final skirtGross = skirtMeters.map((v) => v * bufferFactor).toList();
          final chudiGross = chudiMeters.map((v) => v * bufferFactor).toList();
          final coatGross = coatMeters.map((v) => v * bufferFactor).toList();
          final tailoringGross =
              tailoringCost.map((v) => v * bufferFactor).toList();

          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Shirt material for $uniformSetCount nos (m)',
                shirtMeters,
              ),
            ),
          );
          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Pant material for $uniformSetCount nos (m)',
                pantMeters,
              ),
            ),
          );
          rows.add(
            AnnexureRowData(
              buildMatrixRow('Skirt for $uniformSetCount nos (m)', skirtMeters),
            ),
          );
          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Chudi pant for $uniformSetCount nos (m)',
                chudiMeters,
              ),
            ),
          );
          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Overcoat material for $uniformSetCount nos (m)',
                coatMeters,
              ),
            ),
          );
          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Total Uniform Stitching Charges (₹)',
                tailoringCost,
              ),
            ),
          );
          if (bufferPct > 0) {
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Shirt Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)',
                  shirtGross,
                ),
              ),
            );
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Pant Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)',
                  pantGross,
                ),
              ),
            );
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Skirt Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)',
                  skirtGross,
                ),
              ),
            );
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Chudi Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)',
                  chudiGross,
                ),
              ),
            );
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Overcoat Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)',
                  coatGross,
                ),
              ),
            );
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Stitching Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (₹)',
                  tailoringGross,
                ),
              ),
            );
          }
        } else if (isBoys) {
          final shirtMeters = List<double>.generate(14, (i) {
            final m = boysShirtMeters[i] ?? 0.0;
            return totCounts[i] * m * mult;
          });
          final pantMeters = List<double>.generate(14, (i) {
            final m = boysPantMeters[i] ?? 0.0;
            return totCounts[i] * m * mult;
          });
          final tailoringCost = List<double>.generate(14, (i) {
            final cost = boysTailoringCosts[i] ?? 0.0;
            return totCounts[i] * cost * setsMultiplier;
          });
          final shirtGross = shirtMeters.map((v) => v * bufferFactor).toList();
          final pantGross = pantMeters.map((v) => v * bufferFactor).toList();
          final tailoringGross =
              tailoringCost.map((v) => v * bufferFactor).toList();

          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Shirt material for $uniformSetCount nos (m)',
                shirtMeters,
              ),
            ),
          );
          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Pant material for $uniformSetCount nos (m)',
                pantMeters,
              ),
            ),
          );
          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Total Uniform Stitching Charges (₹)',
                tailoringCost,
              ),
            ),
          );
          if (bufferPct > 0) {
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Shirt Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)',
                  shirtGross,
                ),
              ),
            );
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Pant Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)',
                  pantGross,
                ),
              ),
            );
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Stitching Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (₹)',
                  tailoringGross,
                ),
              ),
            );
          }
        } else {
          final shirtMeters = List<double>.generate(14, (i) {
            final m = girlsShirtMeters[i] ?? 0.0;
            return totCounts[i] * m * mult;
          });
          final skirtMeters = List<double>.generate(14, (i) {
            final m = girlsSkirtMeters[i] ?? 0.0;
            return totCounts[i] * m * mult;
          });
          final chudiMeters = List<double>.generate(14, (i) {
            final m = girlsChudiMeters[i] ?? 0.0;
            return totCounts[i] * m * mult;
          });
          final coatMeters = List<double>.generate(14, (i) {
            final m = girlsCoatMeters[i] ?? 0.0;
            return totCounts[i] * m * mult;
          });
          final tailoringCost = List<double>.generate(14, (i) {
            final cost = girlsTailoringCosts[i] ?? 0.0;
            return totCounts[i] * cost * setsMultiplier;
          });
          final shirtGross = shirtMeters.map((v) => v * bufferFactor).toList();
          final skirtGross = skirtMeters.map((v) => v * bufferFactor).toList();
          final chudiGross = chudiMeters.map((v) => v * bufferFactor).toList();
          final coatGross = coatMeters.map((v) => v * bufferFactor).toList();
          final tailoringGross =
              tailoringCost.map((v) => v * bufferFactor).toList();

          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Shirt material for $uniformSetCount nos (m)',
                shirtMeters,
              ),
            ),
          );
          rows.add(
            AnnexureRowData(
              buildMatrixRow('Skirt for $uniformSetCount nos (m)', skirtMeters),
            ),
          );
          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Chudi pant for $uniformSetCount nos (m)',
                chudiMeters,
              ),
            ),
          );
          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Overcoat material for $uniformSetCount nos (m)',
                coatMeters,
              ),
            ),
          );
          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Total Uniform Stitching Charges (₹)',
                tailoringCost,
              ),
            ),
          );
          if (bufferPct > 0) {
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Shirt Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)',
                  shirtGross,
                ),
              ),
            );
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Skirt Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)',
                  skirtGross,
                ),
              ),
            );
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Chudi Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)',
                  chudiGross,
                ),
              ),
            );
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Overcoat Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)',
                  coatGross,
                ),
              ),
            );
            rows.add(
              AnnexureRowData(
                buildMatrixRow(
                  'Stitching Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (₹)',
                  tailoringGross,
                ),
              ),
            );
          }
        }
      }

      if (includeTextbookDetails) {
        final bDiscFactor = 1.0 - (bookDiscountPct / 100.0);
        final bufferFactor = 1.0 + (bufferPct / 100.0);
        final tbNetDemand = List<int>.generate(14, (i) {
          if (isNcert && (i == 12 || i == 13)) {
            final genBooks = (i == 12) ? 23 : 26;
            final accBooks = 2;
            final accStudents = sec.accCounts[i];
            return (totCounts[i] * genBooks) + (accStudents * accBooks);
          }
          final q = tbPiecesPerClassIndex[i] ?? 0;
          return totCounts[i] * q;
        });
        final tbGrossDemand = tbNetDemand
            .map((v) => (v * bufferFactor).round())
            .toList();
        final tbNetCost = List<double>.generate(14, (i) {
          final rt = (tbAvgRatePerClassIndex[i] != null &&
                  tbAvgRatePerClassIndex[i]! > 0)
              ? tbAvgRatePerClassIndex[i]!
              : 0.0;
          return tbNetDemand[i] * rt * bDiscFactor;
        });
        final tbGrossCost = tbNetCost.map((v) => v * bufferFactor).toList();

        rows.add(
          AnnexureRowData(
            buildMatrixRow('Textbooks Net Demand (Copies)', tbNetDemand),
          ),
        );
        rows.add(
          AnnexureRowData(
            buildMatrixRow(
              'Textbooks Net Financial Demand (₹, ${bookDiscountPct.toStringAsFixed(1)}% Disc)',
              tbNetCost,
            ),
          ),
        );
        if (bufferPct > 0) {
          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Textbooks Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (Copies)',
                tbGrossDemand,
              ),
            ),
          );
          rows.add(
            AnnexureRowData(
              buildMatrixRow('Textbooks Gross Demand (₹)', tbGrossCost),
            ),
          );
        }
      }

      if (includeNotebookDetails) {
        final bufferFactor = 1.0 + (bufferPct / 100.0);
        final nbNetDemand = List<int>.generate(14, (i) {
          final mult = nbPiecesPerClassIndex[i] ?? 4;
          final isCursiveOnly = notebookTypeFilter.trim().toUpperCase() == 'CURSIVE';
          final accStudents = isCursiveOnly ? 0 : (sec.accCounts[i] * accBookQty);
          return (totCounts[i] * mult) + accStudents;
        });
        final nbGrossDemand = nbNetDemand
            .map((v) => (v * bufferFactor).round())
            .toList();
        final nbNetCost = List<double>.generate(14, (i) {
          final rt = (nbAvgRatePerClassIndex[i] != null &&
                  nbAvgRatePerClassIndex[i]! > 0)
              ? nbAvgRatePerClassIndex[i]!
              : 25.0;
          return nbNetDemand[i] * rt;
        });
        final nbGrossCost = nbNetCost.map((v) => v * bufferFactor).toList();

        rows.add(
          AnnexureRowData(
            buildMatrixRow('Notebooks Net Demand (Copies)', nbNetDemand),
          ),
        );
        rows.add(
          AnnexureRowData(
            buildMatrixRow('Notebooks Net Financial Demand (₹)', nbNetCost),
          ),
        );
        if (bufferPct > 0) {
          rows.add(
            AnnexureRowData(
              buildMatrixRow(
                'Notebooks Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (Copies)',
                nbGrossDemand,
              ),
            ),
          );
          rows.add(
            AnnexureRowData(
              buildMatrixRow('Notebooks Gross Demand (₹)', nbGrossCost),
            ),
          );
        }
      }
    }

    return AnnexureReportData(
      title: reportTitle,
      code: code,
      headers: headers,
      rows: rows,
    );
  }

  /// Annexure I: State Level Beneficiary Census Splitted Matrix
  Future<AnnexureReportData> generateAnnexureI(
    int academicYearId, {
    String? regionFilter,
    String? zoneFilter,
    String? schoolFilter,
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    return await generateSplittedMatrixReport(
      academicYearId,
      reportTitle: 'Annexure I: State Level Beneficiary Census Matrix Report',
      code: 'ANNEXURE_I',
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
      schoolFilter: schoolFilter,
      schoolTypeFilter: schoolTypeFilter,
      isActual: isActual,
    );
  }

  /// Annexure II: School Scheme Benefit Matrix
  Future<AnnexureReportData> generateAnnexureII({
    String? regionFilter,
    String? zoneFilter,
    String? schoolFilter,
    String? schoolTypeFilter,
  }) async {
    final db = await _dbHelper.database;
    String sql = '''
      SELECT s.udise_code, s.name as school_name, z.name as zone_name, r.name as region_name,
             s.management_type,
             sbs.uniform_enabled, sbs.uniform_classes,
             sbs.ncert_enabled, sbs.ncert_classes,
             sbs.samacheer_enabled, sbs.samacheer_classes,
             sbs.cursive_notebook_enabled, sbs.cursive_notebook_classes,
             sbs.exercise_notebook_enabled, sbs.exercise_notebook_classes
      FROM schools s
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      WHERE 1=1
    ''';
    final List<dynamic> whereArgs = [];

    if (regionFilter != null &&
        regionFilter.isNotEmpty &&
        regionFilter != 'All Regions') {
      sql += ' AND UPPER(TRIM(r.name)) = UPPER(TRIM(?))';
      whereArgs.add(regionFilter);
    }
    if (zoneFilter != null &&
        zoneFilter.isNotEmpty &&
        zoneFilter != 'All Zones') {
      sql += ' AND UPPER(TRIM(z.name)) = UPPER(TRIM(?))';
      whereArgs.add(zoneFilter);
    }
    if (schoolFilter != null &&
        schoolFilter.isNotEmpty &&
        schoolFilter != 'All Schools') {
      sql += ' AND UPPER(TRIM(s.name)) = UPPER(TRIM(?))';
      whereArgs.add(schoolFilter);
    }
    if (schoolTypeFilter != null &&
        schoolTypeFilter.isNotEmpty &&
        schoolTypeFilter != 'All School Types') {
      sql += ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }

    sql += ' ORDER BY s.name ASC';

    final res = await db.rawQuery(sql, whereArgs);
    final List<AnnexureRowData> rows = [];

    for (var r in res) {
      final uEnc = (r['uniform_enabled'] as int? ?? 1) == 1;
      final nEnc = (r['ncert_enabled'] as int? ?? 1) == 1;
      final sEnc = (r['samacheer_enabled'] as int? ?? 1) == 1;
      final cursEnc = (r['cursive_notebook_enabled'] as int? ?? 1) == 1;
      final exeEnc = (r['exercise_notebook_enabled'] as int? ?? 1) == 1;

      rows.add(
        AnnexureRowData([
          r['udise_code'] as String? ?? 'N/A',
          r['school_name'] as String? ?? 'N/A',
          r['zone_name'] as String? ?? 'N/A',
          r['region_name'] as String? ?? 'N/A',
          uEnc ? 'ACTIVE (${r['uniform_classes'] ?? "All"})' : 'DISABLED',
          nEnc ? 'ACTIVE (${r['ncert_classes'] ?? "All"})' : 'DISABLED',
          sEnc ? 'ACTIVE (${r['samacheer_classes'] ?? "All"})' : 'DISABLED',
          cursEnc
              ? 'ACTIVE (${r['cursive_notebook_classes'] ?? "All"})'
              : 'DISABLED',
          exeEnc
              ? 'ACTIVE (${r['exercise_notebook_classes'] ?? "All"})'
              : 'DISABLED',
        ]),
      );
    }

    return AnnexureReportData(
      title: 'Annexure II: School Scheme Benefit Eligibility Matrix',
      code: 'ANNEXURE_II',
      headers: [
        'UDISE Code',
        'School Name',
        'Zone',
        'Region',
        'Uniform Scheme',
        'NCERT Textbooks',
        'Samacheer Kalvi',
        'Cursive Notebooks',
        'Exercise Notebooks',
      ],
      rows: rows,
    );
  }

  /// Annexure III: Uniform Fabric & Tailoring Budget Splitted Matrix
  Future<AnnexureReportData> generateAnnexureIII(
    int academicYearId, {
    int uniformSetCount = 2,
    double bufferPct = 0.0,
    String? regionFilter,
    String? zoneFilter,
    String? schoolFilter,
    String? schoolTypeFilter,
    String? casteFilter,
    bool isActual = false,
  }) async {
    final titleSuffix = (casteFilter != null &&
            casteFilter.isNotEmpty &&
            casteFilter != 'All' &&
            casteFilter != 'TOTAL')
        ? ' [$casteFilter]'
        : '';
    return await generateSplittedMatrixReport(
      academicYearId,
      reportTitle:
          'Annexure III: Uniform Fabric & Stitching Budget Matrix$titleSuffix ($uniformSetCount Sets, Buffer: ${bufferPct.toStringAsFixed(1)}%)',
      code: 'ANNEXURE_III',
      uniformSetCount: uniformSetCount,
      bufferPct: bufferPct,
      includeUniformDetails: true,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
      schoolFilter: schoolFilter,
      schoolTypeFilter: schoolTypeFilter,
      casteFilter: casteFilter,
      isActual: isActual,
    );
  }

  /// Annexure IV: Textbook Net Procurement Statement Splitted Matrix
  Future<AnnexureReportData> generateAnnexureIV(
    int academicYearId, {
    double bookDiscountPct = 0.0,
    double bufferPct = 0.0,
    String? regionFilter,
    String? zoneFilter,
    String? schoolFilter,
    String? schoolTypeFilter,
    String? casteFilter,
    String syllabus = 'SAMACHEER',
    Set<int>? excludedBookIds,
    Set<String>? excludedBookCodes,
    bool isActual = false,
  }) async {
    final titleSuffix = (casteFilter != null &&
            casteFilter.isNotEmpty &&
            casteFilter != 'All' &&
            casteFilter != 'TOTAL')
        ? ' [$casteFilter]'
        : '';
    return await generateSplittedMatrixReport(
      academicYearId,
      reportTitle:
          'Annexure IV: Textbook Net Procurement Matrix$titleSuffix (Disc: ${bookDiscountPct.toStringAsFixed(1)}%, Buffer: ${bufferPct.toStringAsFixed(1)}%)',
      code: 'ANNEXURE_IV',
      bookDiscountPct: bookDiscountPct,
      bufferPct: bufferPct,
      includeTextbookDetails: true,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
      schoolFilter: schoolFilter,
      schoolTypeFilter: schoolTypeFilter,
      casteFilter: casteFilter,
      syllabus: syllabus,
      isActual: isActual,
    );
  }

  /// Annexure V: Notebook Requirement Statement Splitted Matrix
  Future<AnnexureReportData> generateAnnexureV(
    int academicYearId, {
    double bufferPct = 0.0,
    String? regionFilter,
    String? zoneFilter,
    String? schoolFilter,
    String? schoolTypeFilter,
    String? casteFilter,
    String notebookTypeFilter = 'Exercise', // 'Exercise', 'Cursive', 'Combined'
    Set<int>? excludedNotebookIds,
    Set<String>? excludedNotebookCodes,
    bool isActual = false,
  }) async {
    final typeLabel = notebookTypeFilter.toUpperCase() == 'CURSIVE'
        ? 'Cursive Notebooks'
        : (notebookTypeFilter.toUpperCase() == 'COMBINED' ||
                notebookTypeFilter.toUpperCase() == 'ALL'
            ? 'Combined Notebooks'
            : 'Exercise Notebooks');
    final casteSuffix = (casteFilter != null &&
            casteFilter.isNotEmpty &&
            casteFilter != 'All' &&
            casteFilter != 'TOTAL')
        ? ' [$casteFilter]'
        : '';
    return await generateSplittedMatrixReport(
      academicYearId,
      reportTitle:
          'Annexure V: $typeLabel Requirement Matrix$casteSuffix (Buffer: ${bufferPct.toStringAsFixed(1)}%)',
      code: 'ANNEXURE_V',
      bufferPct: bufferPct,
      includeNotebookDetails: true,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
      schoolFilter: schoolFilter,
      schoolTypeFilter: schoolTypeFilter,
      casteFilter: casteFilter,
      notebookTypeFilter: notebookTypeFilter,
      isActual: isActual,
    );
  }

  /// Annexure VI: Comprehensive Master Scheme Splitted Matrix Report
  Future<AnnexureReportData> generateAnnexureVI(
    int academicYearId, {
    int uniformSetCount = 2,
    double bookDiscountPct = 0.0,
    double bufferPct = 0.0,
    String? regionFilter,
    String? zoneFilter,
    String? schoolFilter,
    String? schoolTypeFilter,
    String? casteFilter,
    Set<int>? excludedBookIds,
    Set<int>? excludedNotebookIds,
    bool isActual = false,
  }) async {
    final titleSuffix = (casteFilter != null &&
            casteFilter.isNotEmpty &&
            casteFilter != 'All' &&
            casteFilter != 'TOTAL')
        ? ' [$casteFilter]'
        : '';
    return await generateSplittedMatrixReport(
      academicYearId,
      reportTitle:
          'Annexure VI: Comprehensive Master Scheme Splitted Matrix Report$titleSuffix (Buffer: ${bufferPct.toStringAsFixed(1)}%)',
      code: 'ANNEXURE_VI',
      uniformSetCount: uniformSetCount,
      bookDiscountPct: bookDiscountPct,
      bufferPct: bufferPct,
      includeUniformDetails: true,
      includeTextbookDetails: true,
      includeNotebookDetails: true,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
      schoolFilter: schoolFilter,
      schoolTypeFilter: schoolTypeFilter,
      casteFilter: casteFilter,
      isActual: isActual,
    );
  }

  /// ---------------------------------------------------------------------------
  /// 7. STATUTORY REGIONAL TEXTBOOK REQUIREMENT & COST REPORT (NCERT / SAMACHEER)
  /// ---------------------------------------------------------------------------
  Future<AnnexureReportData> generateRegionalTextbookRequirementReport({
    required int academicYearId,
    required String syllabus, // 'NCERT' or 'Samacheer'
    required String community, // 'OEBC', 'SC', or 'TOTAL'
    double additionalBufferPct = 3.0,
    Map<String, double>? regionBufferPcts,
    double bookDiscountPct = 0.0,
    String standardRange =
        'All Standards', // e.g. 'All Standards', 'Pre-Primary (LKG & UKG)', 'Primary (I to V)', 'Middle (VI to VIII)', 'Elementary (I to VIII)', 'Secondary (IX & X)', 'Higher Sec (XI & XII)', 'Secondary & Higher Sec (IX to XII)'
    String schoolTypeFilter = 'All School Types',
    Set<int>? excludedBookIds,
    Set<String>? excludedBookCodes,
    bool isActual = false,
  }) async {
    await _dbHelper.ensureSchoolBenefitSchemaPublic();
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);

    double getRegionBuffer(String regKey) {
      if (regionBufferPcts != null) {
        for (var e in regionBufferPcts.entries) {
          final k = e.key.toLowerCase().trim();
          if (regKey.contains(k) || k.contains(regKey)) {
            return e.value;
          }
        }
      }
      return additionalBufferPct;
    }

    // 1. Fetch Class Levels
    final classLevels = await db.query(
      'class_levels',
      orderBy: 'display_order ASC',
    );
    final Map<int, String> classIdToName = {};
    final Map<String, int> classNameToId = {};
    final Map<int, int> classIdToDisplayOrder = {};
    for (var cl in classLevels) {
      final id = cl['id'] as int;
      final name = (cl['name'] as String).trim();
      final dOrder = (cl['display_order'] as num? ?? 999).toInt();
      classIdToName[id] = name;
      classNameToId[name.toLowerCase()] = id;
      classNameToId[name.toLowerCase().replaceAll(' ', '')] = id;
      classIdToDisplayOrder[id] = dOrder;
    }

    // 2. Fetch Textbooks matching syllabus & standardRange
    String tbSql = '''
      SELECT t.*, cl.name as class_name, cl.display_order
      FROM textbooks t
      JOIN class_levels cl ON t.class_level_id = cl.id
      WHERE 1=1
    ''';
    List<dynamic> tbArgs = [];
    if (syllabus.toUpperCase() != 'ALL') {
      if (syllabus.toUpperCase() == 'VOCATIONAL') {
        tbSql += " AND (UPPER(t.syllabus) = 'VOCATIONAL' OR COALESCE(t.is_vocational, 0) = 1)";
      } else {
        tbSql += ' AND UPPER(t.syllabus) = ?';
        tbArgs.add(syllabus.toUpperCase());
      }
    }

    tbSql += ' ORDER BY cl.display_order ASC, t.code ASC, t.name ASC';
    final tbRows = await db.rawQuery(tbSql, tbArgs);

    bool matchStandardRange(String allText) {
      final sr = standardRange.toLowerCase().trim();
      if (sr.isEmpty ||
          sr == 'all standards' ||
          sr == 'all classes' ||
          sr == 'all' ||
          sr.contains('all standards') ||
          sr.contains('all classes')) {
        return true;
      }
      if (sr.contains('pre-primary') ||
          sr.contains('lkg') ||
          sr.contains('ukg')) {
        return allText.contains('lkg') || allText.contains('ukg');
      }
      if (sr.contains('elementary') ||
          sr.contains('i to viii') ||
          sr.contains('1 to 8')) {
        return [
          '1',
          '2',
          '3',
          '4',
          '5',
          '6',
          '7',
          '8',
          'i',
          'ii',
          'iii',
          'iv',
          'v',
          'vi',
          'vii',
          'viii',
        ].any((t) => allText.contains(t));
      }
      if (sr.contains('secondary & higher sec') ||
          sr.contains('ix to xii') ||
          sr.contains('9 to 12')) {
        return [
          '9',
          '10',
          '11',
          '12',
          'ix',
          'x',
          'xi',
          'xii',
        ].any((t) => allText.contains(t));
      }
      if (sr.contains('higher sec') ||
          sr.contains('xi & xii') ||
          sr.contains('11 & 12') ||
          sr.contains('11 to 12')) {
        return allText.contains('11') ||
            allText.contains('12') ||
            allText.contains('xi') ||
            allText.contains('xii');
      }
      if (sr.contains('secondary') ||
          sr.contains('ix & x') ||
          sr.contains('9 & 10') ||
          sr.contains('9 to 10')) {
        return allText.contains('9') ||
            allText.contains('10') ||
            allText.contains('ix') ||
            allText.contains('x');
      }
      if (sr.contains('middle') ||
          sr.contains('vi to viii') ||
          sr.contains('6 to 8')) {
        return allText.contains('6') ||
            allText.contains('7') ||
            allText.contains('8') ||
            allText.contains('vi') ||
            allText.contains('vii') ||
            allText.contains('viii');
      }
      if (sr.contains('primary') ||
          sr.contains('i to v') ||
          sr.contains('1 to 5')) {
        return allText.contains('1') ||
            allText.contains('2') ||
            allText.contains('3') ||
            allText.contains('4') ||
            allText.contains('5');
      }
      return allText.contains(sr);
    }

    // Filter textbooks by standardRange
    final filteredTbRows = tbRows.where((tb) {
      final cName = (tb['class_name'] as String? ?? '').toLowerCase();
      final appClasses = (tb['applicable_classes'] as String? ?? '')
          .toLowerCase();
      final allText = '$cName $appClasses';
      return matchStandardRange(allText);
    }).toList();

    // 3. Fetch Region-wise student census by class and caste
    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual
        ? 'actual_caste_student_counts'
        : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    String censusSql =
        '''
      SELECT 
        LOWER(COALESCE(r.name, 'puducherry')) as region_name,
        sc.class_level_id,
        cl.name as class_name,
        COALESCE(cc.code, 'OEBC') as caste_code,
        s.management_type,
        COALESCE(sbs.samacheer_enabled, 1) as samacheer_enabled,
        sbs.samacheer_classes,
        COALESCE(sbs.ncert_enabled, 1) as ncert_enabled,
        sbs.ncert_classes,
        SUM(COALESCE(csc.boys_count, sc.boys_count, 0)) as boys,
        SUM(COALESCE(csc.girls_count, sc.girls_count, 0)) as girls
      FROM $scTable sc
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      LEFT JOIN $cscTable csc ON csc.$cscFk = sc.id
      LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
      WHERE sc.academic_year_id = ?
    ''';
    List<dynamic> censusArgs = [academicYearId];
    if (schoolTypeFilter != 'All School Types' && schoolTypeFilter.isNotEmpty) {
      censusSql += ' AND LOWER(s.management_type) LIKE ?';
      censusArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }
    censusSql +=
        ' GROUP BY r.name, sc.school_id, sc.class_level_id, cl.name, cc.code, s.management_type, sbs.samacheer_enabled, sbs.samacheer_classes, sbs.ncert_enabled, sbs.ncert_classes';

    final censusRows = await db.rawQuery(censusSql, censusArgs);

    final Map<String, Map<int, Map<String, int>>> regionClassDemand = {};
    for (var reg in regions) {
      regionClassDemand[reg.toLowerCase()] = {};
    }

    for (var row in censusRows) {
      final regRaw = (row['region_name'] as String? ?? 'puducherry')
          .toLowerCase();
      String regKey = 'puducherry';
      if (regRaw.contains('karaikal'))
        regKey = 'karaikal';
      else if (regRaw.contains('mahe'))
        regKey = 'mahe';
      else if (regRaw.contains('yanam'))
        regKey = 'yanam';
      else
        regKey = 'puducherry';

      final classId = row['class_level_id'] as int;
      final cName = (row['class_name'] as String? ?? '').trim();
      final caste = (row['caste_code'] as String? ?? '').toUpperCase();

      bool isEligible = true;
      if (syllabus.toUpperCase() == 'SAMACHEER') {
        isEligible =
            (row['samacheer_enabled'] as int? ?? 1) == 1 &&
            _isClassEligibleForSchool(
              row['samacheer_classes'] as String?,
              cName,
            );
      } else if (syllabus.toUpperCase() == 'NCERT') {
        isEligible =
            (row['ncert_enabled'] as int? ?? 1) == 1 &&
            _isClassEligibleForSchool(row['ncert_classes'] as String?, cName);
      } else {
        isEligible =
            ((row['samacheer_enabled'] as int? ?? 1) == 1 &&
                _isClassEligibleForSchool(
                  row['samacheer_classes'] as String?,
                  cName,
                )) ||
            ((row['ncert_enabled'] as int? ?? 1) == 1 &&
                _isClassEligibleForSchool(
                  row['ncert_classes'] as String?,
                  cName,
                ));
      }
      if (!isEligible) continue;

      final count =
          ((row['boys'] as num?)?.toInt() ?? 0) +
          ((row['girls'] as num?)?.toInt() ?? 0);
      final accCount = (count / 2.0).round();

      regionClassDemand[regKey] ??= {};
      regionClassDemand[regKey]![classId] ??= {
        'SC': 0,
        'OEBC': 0,
        'TOTAL': 0,
        'SC_ACC': 0,
        'OEBC_ACC': 0,
        'TOTAL_ACC': 0,
      };

      if (caste == 'SC') {
        regionClassDemand[regKey]![classId]!['SC'] =
            (regionClassDemand[regKey]![classId]!['SC'] ?? 0) + count;
        regionClassDemand[regKey]![classId]!['SC_ACC'] =
            (regionClassDemand[regKey]![classId]!['SC_ACC'] ?? 0) + accCount;
      } else {
        regionClassDemand[regKey]![classId]!['OEBC'] =
            (regionClassDemand[regKey]![classId]!['OEBC'] ?? 0) + count;
        regionClassDemand[regKey]![classId]!['OEBC_ACC'] =
            (regionClassDemand[regKey]![classId]!['OEBC_ACC'] ?? 0) + accCount;
      }
      regionClassDemand[regKey]![classId]!['TOTAL'] =
          (regionClassDemand[regKey]![classId]!['TOTAL'] ?? 0) + count;
      regionClassDemand[regKey]![classId]!['TOTAL_ACC'] =
          (regionClassDemand[regKey]![classId]!['TOTAL_ACC'] ?? 0) + accCount;
    }

    // 4. Fetch textbook config quantities per student
    final configRes = await db.query('textbook_configurations');
    final Map<String, int> tbClassQty = {};
    for (var cfg in configRes) {
      final tId = cfg['textbook_id'] as int;
      final cId = cfg['class_level_id'] as int;
      final q = cfg['quantity_per_student'] as int? ?? 1;
      tbClassQty['$tId-$cId'] = q;
    }

    final String tbSchemeType = syllabus.toUpperCase() == 'SAMACHEER'
        ? 'SAMACHEER'
        : (syllabus.toUpperCase() == 'VOCATIONAL' ? 'VOCATIONAL' : 'NCERT');
    // Warehouse Stock on Hand per Region (Opening + Received)
    final Map<String, Map<int, int>> regionWarehouseTbStock = {
      'puducherry': {},
      'karaikal': {},
      'mahe': {},
      'yanam': {},
    };
    final tbStockRows = await db.query(
      'warehouse_stock_entries',
      where: 'academic_year_id = ? AND scheme_type = ?',
      whereArgs: [academicYearId, tbSchemeType],
    );
    for (var r in tbStockRows) {
      final regName =
          (r['region_name'] as String? ?? 'puducherry').toLowerCase().trim();
      final iId = r['item_id'] as int;
      final opening = (r['opening_stock'] as num? ?? 0).toInt();
      final received = (r['received_stock'] as num? ?? 0).toInt();
      final st = opening + received;
      for (var k in regionWarehouseTbStock.keys) {
        if (regName.contains(k) || k.contains(regName)) {
          regionWarehouseTbStock[k]![iId] =
              (regionWarehouseTbStock[k]![iId] ?? 0) + st;
          break;
        }
      }
    }

    // Zonal / Zone Head Stock on Hand per Region (Opening + Received/Allocated)
    final Map<String, Map<int, int>> regionZonalTbStock = {
      'puducherry': {},
      'karaikal': {},
      'mahe': {},
      'yanam': {},
    };
    try {
      final zoneTbRows = await db.rawQuery(
        '''
        SELECT LOWER(r.name) as region_name, zhse.item_id,
               SUM(COALESCE(zhse.opening_stock, 0) + COALESCE(zhse.allocated_stock, 0)) as total_stock
        FROM zone_head_stock_entries zhse
        JOIN zones z ON zhse.zone_id = z.id
        JOIN regions r ON z.region_id = r.id
        WHERE zhse.academic_year_id = ? AND zhse.scheme_type = ?
        GROUP BY LOWER(r.name), zhse.item_id
      ''',
        [academicYearId, tbSchemeType],
      );
      for (var r in zoneTbRows) {
        final regName = (r['region_name'] as String? ?? '').toLowerCase();
        final iId = r['item_id'] as int;
        final st = (r['total_stock'] as num? ?? 0).toInt();
        for (var k in regionZonalTbStock.keys) {
          if (regName.contains(k) || k.contains(regName)) {
            regionZonalTbStock[k]![iId] =
                (regionZonalTbStock[k]![iId] ?? 0) + st;
            break;
          }
        }
      }
    } catch (_) {}

    // School-Level Unissued Carryforward Stock (old_stock) within each Zone & Region
    final String tbDistTable = isActual
        ? 'actual_textbook_distributions'
        : 'textbook_distributions';
    try {
      final schoolTbRows = await db.rawQuery(
        '''
        SELECT LOWER(r.name) as region_name, d.textbook_id as item_id,
               SUM(COALESCE(d.old_stock, 0)) as total_school_stock
        FROM $tbDistTable d
        JOIN schools s ON d.school_id = s.id
        JOIN zones z ON s.zone_id = z.id
        JOIN regions r ON z.region_id = r.id
        WHERE d.academic_year_id = ?
        GROUP BY LOWER(r.name), d.textbook_id
      ''',
        [academicYearId],
      );
      for (var r in schoolTbRows) {
        final regName = (r['region_name'] as String? ?? '').toLowerCase();
        final iId = r['item_id'] as int;
        final st = (r['total_school_stock'] as num? ?? 0).toInt();
        for (var k in regionZonalTbStock.keys) {
          if (regName.contains(k) || k.contains(regName)) {
            regionZonalTbStock[k]![iId] =
                (regionZonalTbStock[k]![iId] ?? 0) + st;
            break;
          }
        }
      }
    } catch (_) {}

    String fmtPct(double p) => p.toString().replaceAll(RegExp(r'\.0$'), '');
    final pPctStr = fmtPct(getRegionBuffer('puducherry'));
    final kPctStr = fmtPct(getRegionBuffer('karaikal'));
    final mPctStr = fmtPct(getRegionBuffer('mahe'));
    final yPctStr = fmtPct(getRegionBuffer('yanam'));

    // Headers
    final headers = [
      'Std',
      'Subject code',
      'Subject',
      'Rate',
      'Puducherry Actual requirement',
      'Puducherry Stock',
      'Puducherry Total Req',
      'Puducherry Additional ($pPctStr%)',
      'Puducherry Requirement',
      'Puducherry Cost',
      'Karaikal Actual requirement',
      'Karaikal Stock',
      'Karaikal Total Req',
      'Karaikal Additional ($kPctStr%)',
      'Karaikal Requirement',
      'Karaikal Cost',
      'Mahe Actual requirement',
      'Mahe Stock',
      'Mahe Total Req',
      'Mahe Additional ($mPctStr%)',
      'Mahe Requirement',
      'Mahe Cost',
      'Yanam Actual requirement',
      'Yanam Stock',
      'Yanam Total Req',
      'Yanam Additional ($yPctStr%)',
      'Yanam Requirement',
      'Yanam Cost',
      'Total No. of copies',
      'Total Cost',
    ];

    final List<AnnexureRowData> rows = [];

    // Grand total accumulator variables
    int totalPuducherryActual = 0,
        totalPuducherryStock = 0,
        totalPuducherryReq = 0,
        totalPuducherryAdd = 0,
        totalPuducherryFinal = 0;
    double totalPuducherryCost = 0;

    int totalKaraikalActual = 0,
        totalKaraikalStock = 0,
        totalKaraikalReq = 0,
        totalKaraikalAdd = 0,
        totalKaraikalFinal = 0;
    double totalKaraikalCost = 0;

    int totalMaheActual = 0,
        totalMaheStock = 0,
        totalMaheReq = 0,
        totalMaheAdd = 0,
        totalMaheFinal = 0;
    double totalMaheCost = 0;

    int totalYanamActual = 0,
        totalYanamStock = 0,
        totalYanamReq = 0,
        totalYanamAdd = 0,
        totalYanamFinal = 0;
    double totalYanamCost = 0;

    int grandTotalCopies = 0;
    double grandTotalCost = 0;

    String? currentStdGroup;

    final Map<String, Map<int, Map<String, int>>> vocationalRegionalDistMap = {
      'puducherry': {},
      'karaikal': {},
      'mahe': {},
      'yanam': {},
    };
    if (syllabus.toUpperCase() == 'VOCATIONAL') {
      try {
        final vRows = await db.rawQuery('''
          SELECT LOWER(COALESCE(r.name, 'puducherry')) as region_name,
                 td.textbook_id,
                 SUM(COALESCE(td.sc_beneficiaries, 0)) as sc_qty,
                 SUM(COALESCE(td.oebc_beneficiaries, 0)) as oebc_qty,
                 SUM(COALESCE(td.distributed_quantity, 0)) as total_qty
          FROM $tbDistTable td
          JOIN textbooks t ON td.textbook_id = t.id
          JOIN schools s ON td.school_id = s.id
          LEFT JOIN zones z ON s.zone_id = z.id
          LEFT JOIN regions r ON z.region_id = r.id
          WHERE td.academic_year_id = ? AND (UPPER(t.syllabus) = 'VOCATIONAL' OR COALESCE(t.is_vocational, 0) = 1)
          GROUP BY LOWER(COALESCE(r.name, 'puducherry')), td.textbook_id
        ''', [academicYearId]);
        for (var vr in vRows) {
          final regRaw = (vr['region_name'] as String? ?? 'puducherry').toLowerCase();
          String regKey = 'puducherry';
          if (regRaw.contains('karaikal')) {
            regKey = 'karaikal';
          } else if (regRaw.contains('mahe')) {
            regKey = 'mahe';
          } else if (regRaw.contains('yanam')) {
            regKey = 'yanam';
          }

          final tId = vr['textbook_id'] as int;
          final sc = (vr['sc_qty'] as num? ?? 0).toInt();
          final oebc = (vr['oebc_qty'] as num? ?? 0).toInt();
          final tot = (vr['total_qty'] as num? ?? (sc + oebc)).toInt();
          vocationalRegionalDistMap[regKey]![tId] = {
            'SC': sc,
            'OEBC': oebc,
            'TOTAL': tot,
          };
        }
      } catch (_) {}
    }

    // Group identical textbooks by standard and name to eliminate duplicate rows in consolidated indent
    final Map<String, List<Map<String, dynamic>>> tbGroups = {};
    for (var tb in filteredTbRows) {
      final name = (tb['name'] as String? ?? '').trim().toUpperCase();
      final pClassId = tb['class_level_id'] as int;
      final specKey = '$pClassId|$name';
      tbGroups.putIfAbsent(specKey, () => []).add(tb);
    }

    for (var entry in tbGroups.entries) {
      final items = entry.value;
      final primaryTb = items.first;
      final name = (primaryTb['name'] as String? ?? '').trim();
      final rate = (primaryTb['rate'] as num?)?.toDouble() ?? 0.0;
      final primaryClassId = primaryTb['class_level_id'] as int;
      final primaryClassName = classIdToName[primaryClassId] ?? 'Class';

      // Extract unified display code
      final rawCodes = items
          .map((i) => (i['code'] as String? ?? '').trim())
          .where((c) => c.isNotEmpty)
          .toSet()
          .toList();
      String code = rawCodes.isNotEmpty ? rawCodes.first : '';
      if (rawCodes.length > 1) {
        final baseCode = rawCodes.first.replaceAll(RegExp(r'\d+$'), '');
        if (baseCode.isNotEmpty && rawCodes.every((c) => c.startsWith(baseCode))) {
          code = baseCode;
        } else {
          code = rawCodes.join(', ');
        }
      }

      final isBufferExcluded = items.any((tb) {
        final tbId = tb['id'] as int;
        final c = (tb['code'] as String? ?? '').trim();
        return (excludedBookIds != null && excludedBookIds.contains(tbId)) ||
            (excludedBookCodes != null &&
                (excludedBookCodes.contains(c) ||
                    excludedBookCodes.contains(c.toUpperCase())));
      });

      // Roman Standard formatting e.g. Class 11 -> XI, Class 11 (Acc) -> XI (Acc)
      String stdLabel = primaryClassName
          .replaceAll('Class ', '')
          .replaceAll('Class', '')
          .trim();
      if (stdLabel == '11') {
        stdLabel = 'XI';
      } else if (stdLabel == '11 (Acc)') {
        stdLabel = 'XI (Acc)';
      } else if (stdLabel == '12') {
        stdLabel = 'XII';
      } else if (stdLabel == '12 (Acc)') {
        stdLabel = 'XII (Acc)';
      } else if (stdLabel == '10') {
        stdLabel = 'X';
      } else if (stdLabel == '9') {
        stdLabel = 'IX';
      } else if (stdLabel == '8') {
        stdLabel = 'VIII';
      } else if (stdLabel == '7') {
        stdLabel = 'VII';
      } else if (stdLabel == '6') {
        stdLabel = 'VI';
      } else if (stdLabel == '5') {
        stdLabel = 'V';
      } else if (stdLabel == '4') {
        stdLabel = 'IV';
      } else if (stdLabel == '3') {
        stdLabel = 'III';
      } else if (stdLabel == '2') {
        stdLabel = 'II';
      } else if (stdLabel == '1') {
        stdLabel = 'I';
      }

      final showStdLabel = (currentStdGroup != stdLabel) ? stdLabel : '';
      currentStdGroup = stdLabel;

      final Map<String, int> groupActuals = {
        'puducherry': 0,
        'karaikal': 0,
        'mahe': 0,
        'yanam': 0,
      };
      final Map<String, int> groupStock = {
        'puducherry': 0,
        'karaikal': 0,
        'mahe': 0,
        'yanam': 0,
      };

      for (var tb in items) {
        final tbId = tb['id'] as int;
        // Determine all applicable class ids for this textbook
        final appClassesStr =
            (tb['applicable_classes'] as String? ?? primaryClassName);
        final rawClassTokens = appClassesStr
            .split(',')
            .map((c) => c.trim().toLowerCase())
            .toList();
        final List<int> applicableClassIds = [];
        for (var token in rawClassTokens) {
          final cleanToken = token.replaceAll(' ', '');
          final mId =
              classNameToId[token] ??
              classNameToId[cleanToken] ??
              classNameToId['class $token'] ??
              classNameToId['class $cleanToken'] ??
              classNameToId['class ${token.toUpperCase()}'];
          if (mId != null && !applicableClassIds.contains(mId)) {
            applicableClassIds.add(mId);
          }
        }
        if (applicableClassIds.isEmpty) {
          applicableClassIds.add(primaryClassId);
        }

        final isElec = (tb['is_elective'] as int? ?? 0) == 1;
        final c11 = (tb['class_11_count'] as num? ?? 0).toInt();
        final c11Acc = (tb['class_11_acc_count'] as num? ?? 0).toInt();
        final c12 = (tb['class_12_count'] as num? ?? 0).toInt();
        final c12Acc = (tb['class_12_acc_count'] as num? ?? 0).toInt();
        final elecRegionsRaw =
            (tb['elective_regions'] as String? ?? 'All Regions').trim();
        final elecRegionCountsRaw = (tb['elective_region_counts'] as String?)
            ?.trim();

        Map<String, Map<String, int>> granularRegionCounts = {};
        if (elecRegionCountsRaw != null && elecRegionCountsRaw.isNotEmpty) {
          try {
            final decoded = jsonDecode(elecRegionCountsRaw);
            if (decoded is Map) {
              decoded.forEach((k, v) {
                if (v is Map) {
                  final rKey = k.toString().toLowerCase().trim();
                  final rc11 = (v['class_11'] as num? ?? v['11'] as num? ?? 0)
                      .toInt();
                  final rc11Acc =
                      (v['class_11_acc'] as num? ??
                              v['11_acc'] as num? ??
                              v['11acc'] as num? ??
                              0)
                          .toInt();
                  final rc12 = (v['class_12'] as num? ?? v['12'] as num? ?? 0)
                      .toInt();
                  final rc12Acc =
                      (v['class_12_acc'] as num? ??
                              v['12_acc'] as num? ??
                              v['12acc'] as num? ??
                              0)
                          .toInt();
                  granularRegionCounts[rKey] = {
                    'class_11': rc11,
                    'class_11_acc': rc11Acc,
                    'class_12': rc12,
                    'class_12_acc': rc12Acc,
                  };
                }
              });
            }
          } catch (_) {}
        }

        bool isRegionSelectedForElective(String rKey) {
          if (elecRegionsRaw.isEmpty ||
              elecRegionsRaw.toLowerCase().contains('all') ||
              elecRegionsRaw.toLowerCase().contains('all 4')) {
            return true;
          }
          final norm = elecRegionsRaw.toLowerCase();
          if (rKey == 'puducherry')
            return norm.contains('puducherry') || norm.contains('pdy');
          if (rKey == 'karaikal')
            return norm.contains('karaikal') || norm.contains('kkl');
          if (rKey == 'mahe')
            return norm.contains('mahe') || norm.contains('mah');
          if (rKey == 'yanam')
            return norm.contains('yanam') || norm.contains('ynm');
          return false;
        }

        final pCn = primaryClassName.toLowerCase();
        final isAccStream11 =
            stdLabel == 'XI (Acc)' ||
            stdLabel == '11 (Acc)' ||
            (pCn.contains('11') && pCn.contains('acc'));
        final isAccStream12 =
            stdLabel == 'XII (Acc)' ||
            stdLabel == '12 (Acc)' ||
            (pCn.contains('12') && pCn.contains('acc'));
        final isGenStream11 =
            (stdLabel == 'XI' || stdLabel == '11' || pCn.contains('11')) &&
            !pCn.contains('acc');
        final isGenStream12 =
            (stdLabel == 'XII' || stdLabel == '12' || pCn.contains('12')) &&
            !pCn.contains('acc');

        final bool tbHas11Gen = rawClassTokens.any(
          (t) => t == 'class 11' || t == '11' || t == 'xi',
        );
        final bool tbHas11Acc = rawClassTokens.any(
          (t) => t.contains('11') && t.contains('acc'),
        );
        final bool tbHas12Gen = rawClassTokens.any(
          (t) => t == 'class 12' || t == '12' || t == 'xii',
        );
        final bool tbHas12Acc = rawClassTokens.any(
          (t) => t.contains('12') && t.contains('acc'),
        );

        int calcTbStreamDemand(int r11, int r11Acc, int r12, int r12Acc) {
          if (!tbHas11Gen && !tbHas11Acc && !tbHas12Gen && !tbHas12Acc) {
            if (isAccStream11) return r11Acc;
            if (isAccStream12) return r12Acc;
            if (isGenStream11) return r11;
            if (isGenStream12) return r12;
            return r11 + r11Acc + r12 + r12Acc;
          }
          int sum = 0;
          if (tbHas11Gen) sum += r11;
          if (tbHas11Acc) sum += r11Acc;
          if (tbHas12Gen) sum += r12;
          if (tbHas12Acc) sum += r12Acc;
          return sum;
        }

        final hasTbGranular = granularRegionCounts.values.any((m) =>
            (m['class_11'] ?? 0) > 0 ||
            (m['class_11_acc'] ?? 0) > 0 ||
            (m['class_12'] ?? 0) > 0 ||
            (m['class_12_acc'] ?? 0) > 0);
        final hasTbFlat = (c11 > 0 || c11Acc > 0 || c12 > 0 || c12Acc > 0);
        final isVoc = (tb['is_vocational'] as int? ?? 0) == 1 ||
            (tb['syllabus'] as String? ?? '').toUpperCase() == 'VOCATIONAL';
        final bool isElectiveEffective = (isElec || isVoc) && (hasTbGranular || hasTbFlat);

        for (var reg in regions) {
          final regKey = reg.toLowerCase();
          int actualReq = 0;

          if (!isRegionSelectedForElective(regKey)) {
            actualReq = 0;
          } else if (isElectiveEffective) {
            if (granularRegionCounts.isNotEmpty) {
              final regEntry = granularRegionCounts.entries
                  .where((e) => regKey.contains(e.key) || e.key.contains(regKey))
                  .firstOrNull;
              if (regEntry != null) {
                final rc11 = regEntry.value['class_11'] ?? 0;
                final rc11Acc = regEntry.value['class_11_acc'] ?? 0;
                final rc12 = regEntry.value['class_12'] ?? 0;
                final rc12Acc = regEntry.value['class_12_acc'] ?? 0;
                actualReq = calcTbStreamDemand(rc11, rc11Acc, rc12, rc12Acc);
              } else {
                actualReq = 0;
              }
            } else if (!isRegionSelectedForElective(regKey)) {
              actualReq = 0;
            } else {
              actualReq = calcTbStreamDemand(c11, c11Acc, c12, c12Acc);
            }
          } else {
            for (var cId in applicableClassIds) {
              final factor = tbClassQty['$tbId-$cId'] ?? 1;
              int effectiveClassId = cId;
              final clName = (classIdToName[cId] ?? '').toLowerCase();
              if (clName.contains('11') && clName.contains('acc')) {
                effectiveClassId = classNameToId['class 11'] ?? 41;
              } else if (clName.contains('12') && clName.contains('acc')) {
                effectiveClassId = classNameToId['class 12'] ?? 42;
              }
              final demandMap = regionClassDemand[regKey]?[effectiveClassId];
              final isAccBook = (tb['code'] as String? ?? '').toLowerCase().contains('acc') ||
                  (tb['name'] as String? ?? '').toLowerCase().contains('accountan');
              final cCount = isAccBook
                  ? ((community.toUpperCase() == 'SC')
                        ? (demandMap?['SC_ACC'] ?? 0)
                        : (community.toUpperCase() == 'OEBC'
                              ? (demandMap?['OEBC_ACC'] ?? 0)
                              : (demandMap?['TOTAL_ACC'] ?? 0)))
                  : ((community.toUpperCase() == 'SC')
                        ? (demandMap?['SC'] ?? 0)
                        : (community.toUpperCase() == 'OEBC'
                              ? (demandMap?['OEBC'] ?? 0)
                              : (demandMap?['TOTAL'] ?? 0)));
              actualReq += (cCount * factor);
            }
          }
          groupActuals[regKey] = (groupActuals[regKey] ?? 0) + actualReq;
          groupStock[regKey] = (groupStock[regKey] ?? 0) +
              (regionWarehouseTbStock[regKey]?[tbId] ?? 0);
        }
      }

      // 2. Compute stock deduction, netReq, buffer, finalReq and cost for each region
      // Stock on hand is dedicated exclusively to OEBC (SC has zero stock deduction)
      final bool isScCommunity = community.toUpperCase() == 'SC';
      Map<String, Map<String, num>> regionResults = {};

      for (var reg in regions) {
        final regKey = reg.toLowerCase();
        final actualReq = groupActuals[regKey] ?? 0;
        final stock = isScCommunity ? 0 : (groupStock[regKey] ?? 0);
        final netReq = (actualReq - stock) > 0 ? (actualReq - stock) : 0;
        final regBuffer = getRegionBuffer(regKey);
        final additional = (!isBufferExcluded && netReq > 0 && regBuffer > 0)
            ? (netReq * (regBuffer / 100.0)).round()
            : 0;
        final finalReq = netReq + additional;
        final effectiveRate = bookDiscountPct > 0
            ? (rate * (1.0 - (bookDiscountPct / 100.0))).clamp(
                0.0,
                double.infinity,
              )
            : rate;
        final cost = (finalReq * effectiveRate).roundToDouble();

        regionResults[regKey] = {
          'actual': actualReq,
          'stock': stock,
          'netReq': netReq,
          'additional': additional,
          'finalReq': finalReq,
          'cost': cost,
        };
      }

      final p = regionResults['puducherry']!;
      final k = regionResults['karaikal']!;
      final m = regionResults['mahe']!;
      final y = regionResults['yanam']!;

      final combinedActual =
          p['actual']! + k['actual']! + m['actual']! + y['actual']!;
      final combinedStock =
          p['stock']! + k['stock']! + m['stock']! + y['stock']!;
      final combinedNetReq = (combinedActual - combinedStock) > 0
          ? (combinedActual - combinedStock)
          : 0;

      final effectiveRate = bookDiscountPct > 0
          ? (rate * (1.0 - (bookDiscountPct / 100.0))).clamp(
              0.0,
              double.infinity,
            )
          : rate;

      final int rowTotalCopies;
      final double rowTotalCost;

      if (combinedStock >= combinedActual) {
        rowTotalCopies = 0;
        rowTotalCost = 0.0;
      } else {
        rowTotalCopies = p['finalReq']!.toInt() +
            k['finalReq']!.toInt() +
            m['finalReq']!.toInt() +
            y['finalReq']!.toInt();
        rowTotalCost = (rowTotalCopies * effectiveRate).roundToDouble();
      }

      // Accumulate totals
      totalPuducherryActual += p['actual']!.toInt();
      totalPuducherryStock += p['stock']!.toInt();
      totalPuducherryReq += p['netReq']!.toInt();
      totalPuducherryAdd += p['additional']!.toInt();
      totalPuducherryFinal += p['finalReq']!.toInt();
      totalPuducherryCost += p['cost']!;

      totalKaraikalActual += k['actual']!.toInt();
      totalKaraikalStock += k['stock']!.toInt();
      totalKaraikalReq += k['netReq']!.toInt();
      totalKaraikalAdd += k['additional']!.toInt();
      totalKaraikalFinal += k['finalReq']!.toInt();
      totalKaraikalCost += k['cost']!;

      totalMaheActual += m['actual']!.toInt();
      totalMaheStock += m['stock']!.toInt();
      totalMaheReq += m['netReq']!.toInt();
      totalMaheAdd += m['additional']!.toInt();
      totalMaheFinal += m['finalReq']!.toInt();
      totalMaheCost += m['cost']!;

      totalYanamActual += y['actual']!.toInt();
      totalYanamStock += y['stock']!.toInt();
      totalYanamReq += y['netReq']!.toInt();
      totalYanamAdd += y['additional']!.toInt();
      totalYanamFinal += y['finalReq']!.toInt();
      totalYanamCost += y['cost']!;

      grandTotalCopies += rowTotalCopies;
      grandTotalCost += rowTotalCost;

      String fmt(num val) =>
          val == 0 ? '' : (val is int ? '$val' : val.toStringAsFixed(2));
      String fmtStock(num val) =>
          val is int ? '$val' : val.toStringAsFixed(0);

      rows.add(
        AnnexureRowData([
          showStdLabel,
          code,
          name,
          rate > 0 ? rate.toStringAsFixed(2) : '',
          fmt(p['actual']!),
          fmtStock(p['stock']!),
          fmt(p['netReq']!),
          fmt(p['additional']!),
          fmt(p['finalReq']!),
          fmt(p['cost']!),
          fmt(k['actual']!),
          fmtStock(k['stock']!),
          fmt(k['netReq']!),
          fmt(k['additional']!),
          fmt(k['finalReq']!),
          fmt(k['cost']!),
          fmt(m['actual']!),
          fmtStock(m['stock']!),
          fmt(m['netReq']!),
          fmt(m['additional']!),
          fmt(m['finalReq']!),
          fmt(m['cost']!),
          fmt(y['actual']!),
          fmtStock(y['stock']!),
          fmt(y['netReq']!),
          fmt(y['additional']!),
          fmt(y['finalReq']!),
          fmt(y['cost']!),
          fmt(rowTotalCopies),
          fmt(rowTotalCost),
        ]),
      );
    }

    // Append Summary Total Row
    String fmtTot(num val) =>
        (val is int ? '$val' : (val as double).toStringAsFixed(2));
    rows.add(
      AnnexureRowData([
        'Total',
        '',
        '',
        '',
        fmtTot(totalPuducherryActual),
        fmtTot(totalPuducherryStock),
        fmtTot(totalPuducherryReq),
        fmtTot(totalPuducherryAdd),
        fmtTot(totalPuducherryFinal),
        fmtTot(totalPuducherryCost),
        fmtTot(totalKaraikalActual),
        fmtTot(totalKaraikalStock),
        fmtTot(totalKaraikalReq),
        fmtTot(totalKaraikalAdd),
        fmtTot(totalKaraikalFinal),
        fmtTot(totalKaraikalCost),
        fmtTot(totalMaheActual),
        fmtTot(totalMaheStock),
        fmtTot(totalMaheReq),
        fmtTot(totalMaheAdd),
        fmtTot(totalMaheFinal),
        fmtTot(totalMaheCost),
        fmtTot(totalYanamActual),
        fmtTot(totalYanamStock),
        fmtTot(totalYanamReq),
        fmtTot(totalYanamAdd),
        fmtTot(totalYanamFinal),
        fmtTot(totalYanamCost),
        fmtTot(grandTotalCopies),
        fmtTot(grandTotalCost),
      ]),
    );

    final reportTitle =
        'Requirement of $standardRange $syllabus Text Books for the year $ayName ($community)';

    return AnnexureReportData(
      title: reportTitle,
      code:
          '${syllabus}_REQUIREMENT_${community}_${standardRange.replaceAll(' ', '_')}',
      headers: headers,
      rows: rows,
    );
  }

  /// ---------------------------------------------------------------------------
  /// 8. STATUTORY REGIONAL NOTEBOOK REQUIREMENT & COST REPORT
  /// ---------------------------------------------------------------------------
  Future<AnnexureReportData> generateRegionalNotebookRequirementReport({
    required int academicYearId,
    String notebookType = 'ALL', // 'ALL', 'Cursive', 'Exercise'
    required String community, // 'OEBC', 'SC', or 'TOTAL'
    double additionalBufferPct = 3.0,
    double bookDiscountPct = 0.0,
    String standardRange =
        'All Standards', // e.g. 'All Standards', 'Pre-Primary (LKG & UKG)', 'Primary (I to V)', 'Middle (VI to VIII)', 'Elementary (I to VIII)', 'Secondary (IX & X)', 'Higher Sec (XI & XII)', 'Secondary & Higher Sec (IX to XII)'
    String schoolTypeFilter = 'All School Types',
    Set<int>? excludedNotebookIds,
    Set<String>? excludedNotebookCodes,
    Map<String, double>? regionBufferPcts,
    bool isActual = false,
  }) async {
    await _dbHelper.ensureSchoolBenefitSchemaPublic();
    final db = await _dbHelper.database;

    final ayName = await _getAcademicYearName(db, academicYearId);

    double getRegionBuffer(String regKey) {
      if (regionBufferPcts != null) {
        final matchKey = regionBufferPcts.keys.firstWhere(
          (k) => k.toLowerCase().contains(regKey.toLowerCase()),
          orElse: () => '',
        );
        if (matchKey.isNotEmpty && regionBufferPcts[matchKey] != null) {
          return regionBufferPcts[matchKey]!;
        }
      }
      return additionalBufferPct;
    }

    // 1. Fetch Class Levels
    final classLevels = await db.query(
      'class_levels',
      orderBy: 'display_order ASC',
    );
    final Map<int, String> classIdToName = {};
    final Map<String, int> classNameToId = {};
    final Map<int, int> classIdToDisplayOrder = {};
    for (var cl in classLevels) {
      final id = cl['id'] as int;
      final name = (cl['name'] as String).trim();
      final dOrder = (cl['display_order'] as num? ?? 999).toInt();
      classIdToName[id] = name;
      classNameToId[name.toLowerCase()] = id;
      classNameToId[name.toLowerCase().replaceAll(' ', '')] = id;
      classIdToDisplayOrder[id] = dOrder;
    }

    // 2. Fetch Notebook Items matching notebookType & standardRange
    String nbSql = '''
      SELECT ni.*, cl.name as class_name, cl.display_order
      FROM notebook_items ni
      JOIN class_levels cl ON ni.class_level_id = cl.id
      WHERE 1=1
        AND (ni.id IN (SELECT DISTINCT notebook_item_id FROM notebook_configurations WHERE class_level_id NOT IN (45, 46)) OR ni.code = 'E_ACC_ACCTS')
    ''';
    List<dynamic> nbArgs = [];
    if (notebookType.toUpperCase() != 'ALL' && notebookType.isNotEmpty) {
      nbSql += ' AND LOWER(ni.type) = ?';
      nbArgs.add(notebookType.toLowerCase());
    }

    nbSql += ' ORDER BY cl.display_order ASC, ni.type ASC, ni.name ASC';
    final nbRows = await db.rawQuery(nbSql, nbArgs);

    bool matchStandardRange(String allText) {
      final sr = standardRange.toLowerCase().trim();
      if (sr.isEmpty ||
          sr == 'all standards' ||
          sr == 'all classes' ||
          sr == 'all' ||
          sr.contains('all standards') ||
          sr.contains('all classes')) {
        return true;
      }
      if (sr.contains('pre-primary') ||
          sr.contains('lkg') ||
          sr.contains('ukg')) {
        return allText.contains('lkg') || allText.contains('ukg');
      }
      if (sr.contains('elementary') ||
          sr.contains('i to viii') ||
          sr.contains('1 to 8')) {
        return [
          '1',
          '2',
          '3',
          '4',
          '5',
          '6',
          '7',
          '8',
          'i',
          'ii',
          'iii',
          'iv',
          'v',
          'vi',
          'vii',
          'viii',
        ].any((t) => allText.contains(t));
      }
      if (sr.contains('secondary & higher sec') ||
          sr.contains('ix to xii') ||
          sr.contains('9 to 12')) {
        return [
          '9',
          '10',
          '11',
          '12',
          'ix',
          'x',
          'xi',
          'xii',
        ].any((t) => allText.contains(t));
      }
      if (sr.contains('higher sec') ||
          sr.contains('xi & xii') ||
          sr.contains('11 & 12') ||
          sr.contains('11 to 12')) {
        return allText.contains('11') ||
            allText.contains('12') ||
            allText.contains('xi') ||
            allText.contains('xii');
      }
      if (sr.contains('secondary') ||
          sr.contains('ix & x') ||
          sr.contains('9 & 10') ||
          sr.contains('9 to 10')) {
        return allText.contains('9') ||
            allText.contains('10') ||
            allText.contains('ix') ||
            allText.contains('x');
      }
      if (sr.contains('middle') ||
          sr.contains('vi to viii') ||
          sr.contains('6 to 8')) {
        return allText.contains('6') ||
            allText.contains('7') ||
            allText.contains('8') ||
            allText.contains('vi') ||
            allText.contains('vii') ||
            allText.contains('viii');
      }
      if (sr.contains('primary') ||
          sr.contains('i to v') ||
          sr.contains('1 to 5')) {
        return allText.contains('1') ||
            allText.contains('2') ||
            allText.contains('3') ||
            allText.contains('4') ||
            allText.contains('5');
      }
      return allText.contains(sr);
    }

    // Filter notebook items by standardRange without duplicating items
    final filteredNbRows = nbRows.where((nb) {
      if (standardRange.isEmpty ||
          standardRange.toLowerCase().contains('all')) {
        return true;
      }
      final pClassId = nb['class_level_id'] as int;
      final pClassName = classIdToName[pClassId] ?? 'Class';
      final appClassesStr =
          (nb['applicable_classes'] as String? ?? pClassName).toLowerCase();
      final allText = '$appClassesStr $pClassName ${nb['name']} ${nb['type']}';
      return matchStandardRange(appClassesStr) ||
          matchStandardRange(pClassName) ||
          matchStandardRange(allText);
    }).toList();

    // 3. Fetch Region-wise student census by class and caste
    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual
        ? 'actual_caste_student_counts'
        : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    String censusSql =
        '''
      SELECT 
        LOWER(COALESCE(r.name, 'puducherry')) as region_name,
        sc.class_level_id,
        cl.name as class_name,
        COALESCE(cc.code, 'OEBC') as caste_code,
        s.management_type,
        COALESCE(sbs.cursive_notebook_enabled, 1) as cursive_notebook_enabled,
        sbs.cursive_notebook_classes,
        COALESCE(sbs.exercise_notebook_enabled, 1) as exercise_notebook_enabled,
        sbs.exercise_notebook_classes,
        SUM(COALESCE(csc.boys_count, sc.boys_count, 0)) as boys,
        SUM(COALESCE(csc.girls_count, sc.girls_count, 0)) as girls
      FROM $scTable sc
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      LEFT JOIN $cscTable csc ON csc.$cscFk = sc.id
      LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
      WHERE sc.academic_year_id = ?
    ''';
    List<dynamic> censusArgs = [academicYearId];
    if (schoolTypeFilter != 'All School Types' && schoolTypeFilter.isNotEmpty) {
      censusSql += ' AND LOWER(s.management_type) LIKE ?';
      censusArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }
    censusSql +=
        ' GROUP BY r.name, sc.school_id, sc.class_level_id, cl.name, cc.code, s.management_type, sbs.cursive_notebook_enabled, sbs.cursive_notebook_classes, sbs.exercise_notebook_enabled, sbs.exercise_notebook_classes';

    final censusRows = await db.rawQuery(censusSql, censusArgs);

    Map<String, dynamic> accRegCounts = {};
    try {
      final accItemRows = await db.rawQuery(
        "SELECT elective_region_counts FROM notebook_items WHERE code = 'E_ACC_ACCTS' LIMIT 1",
      );
      if (accItemRows.isNotEmpty && accItemRows.first['elective_region_counts'] != null) {
        accRegCounts = jsonDecode(accItemRows.first['elective_region_counts'] as String);
      }
    } catch (_) {}

    final Map<String, Map<String, int>> regionAccDemand = {
      'puducherry': {'SC': 0, 'OEBC': 0, 'TOTAL': 0},
      'karaikal': {'SC': 0, 'OEBC': 0, 'TOTAL': 0},
      'mahe': {'SC': 0, 'OEBC': 0, 'TOTAL': 0},
      'yanam': {'SC': 0, 'OEBC': 0, 'TOTAL': 0},
    };

    final Map<String, Map<int, Map<String, int>>> regionClassDemand = {};
    for (var reg in regions) {
      regionClassDemand[reg.toLowerCase()] = {};
    }

    for (var row in censusRows) {
      final regRaw = (row['region_name'] as String? ?? 'puducherry')
          .toLowerCase();
      String regKey = 'puducherry';
      if (regRaw.contains('karaikal'))
        regKey = 'karaikal';
      else if (regRaw.contains('mahe'))
        regKey = 'mahe';
      else if (regRaw.contains('yanam'))
        regKey = 'yanam';
      else
        regKey = 'puducherry';

      final classId = row['class_level_id'] as int;
      final cName = (row['class_name'] as String? ?? '').trim();
      final caste = (row['caste_code'] as String? ?? '').toUpperCase();

      bool isEligible = true;
      if (notebookType.toUpperCase() == 'CURSIVE') {
        isEligible =
            (row['cursive_notebook_enabled'] as int? ?? 1) == 1 &&
            _isClassEligibleForSchool(
              row['cursive_notebook_classes'] as String?,
              cName,
            );
      } else if (notebookType.toUpperCase() == 'EXERCISE') {
        isEligible =
            (row['exercise_notebook_enabled'] as int? ?? 1) == 1 &&
            _isClassEligibleForSchool(
              row['exercise_notebook_classes'] as String?,
              cName,
            );
      } else {
        isEligible =
            ((row['cursive_notebook_enabled'] as int? ?? 1) == 1 &&
                _isClassEligibleForSchool(
                  row['cursive_notebook_classes'] as String?,
                  cName,
                )) ||
            ((row['exercise_notebook_enabled'] as int? ?? 1) == 1 &&
                _isClassEligibleForSchool(
                  row['exercise_notebook_classes'] as String?,
                  cName,
                ));
      }
      if (!isEligible) continue;

      final count =
          ((row['boys'] as num?)?.toInt() ?? 0) +
          ((row['girls'] as num?)?.toInt() ?? 0);
      final accCount = (count / 2.0).round();

      regionClassDemand[regKey] ??= {};
      regionClassDemand[regKey]![classId] ??= {
        'SC': 0,
        'OEBC': 0,
        'TOTAL': 0,
        'SC_ACC': 0,
        'OEBC_ACC': 0,
        'TOTAL_ACC': 0,
      };

      if (caste == 'SC') {
        regionClassDemand[regKey]![classId]!['SC'] =
            (regionClassDemand[regKey]![classId]!['SC'] ?? 0) + count;
        regionClassDemand[regKey]![classId]!['SC_ACC'] =
            (regionClassDemand[regKey]![classId]!['SC_ACC'] ?? 0) + accCount;
      } else {
        regionClassDemand[regKey]![classId]!['OEBC'] =
            (regionClassDemand[regKey]![classId]!['OEBC'] ?? 0) + count;
        regionClassDemand[regKey]![classId]!['OEBC_ACC'] =
            (regionClassDemand[regKey]![classId]!['OEBC_ACC'] ?? 0) + accCount;
      }
      regionClassDemand[regKey]![classId]!['TOTAL'] =
          (regionClassDemand[regKey]![classId]!['TOTAL'] ?? 0) + count;
      regionClassDemand[regKey]![classId]!['TOTAL_ACC'] =
          (regionClassDemand[regKey]![classId]!['TOTAL_ACC'] ?? 0) + accCount;

      if (cName.toLowerCase().contains('11') || cName.toLowerCase().contains('12')) {
        Map<String, dynamic>? rCfg;
        for (var entry in accRegCounts.entries) {
          final k = entry.key.toLowerCase();
          if (k.contains(regKey) || regKey.contains(k)) {
            rCfg = entry.value as Map<String, dynamic>?;
            break;
          }
        }
        rCfg ??= accRegCounts['Puducherry'] as Map<String, dynamic>?;

        final cKey = cName.toLowerCase().contains('11') ? '11' : '12';
        final cTot = (rCfg?['class_$cKey'] as num? ?? 0).toInt();
        final cAcc = (rCfg?['class_${cKey}_acc'] as num? ?? 0).toInt();
        final totCat = cTot + cAcc;
        final ratio = totCat > 0 ? (cAcc / totCat) : 0.0;

        final totAcc = (count * ratio).round();
        final accPieces = totAcc * 2;

        regionAccDemand[regKey] ??= {'SC': 0, 'OEBC': 0, 'TOTAL': 0};
        if (caste == 'SC') {
          regionAccDemand[regKey]!['SC'] = (regionAccDemand[regKey]!['SC'] ?? 0) + accPieces;
        } else {
          regionAccDemand[regKey]!['OEBC'] = (regionAccDemand[regKey]!['OEBC'] ?? 0) + accPieces;
        }
        regionAccDemand[regKey]!['TOTAL'] = (regionAccDemand[regKey]!['TOTAL'] ?? 0) + accPieces;
      }
    }

    // 4. Fetch notebook config quantities per student
    final configRes = await db.query('notebook_configurations');
    final Map<String, int> nbClassQty = {};
    for (var cfg in configRes) {
      final nId = cfg['notebook_item_id'] as int;
      final cId = cfg['class_level_id'] as int;
      final q = cfg['quantity_per_student'] as int? ?? 1;
      nbClassQty['$nId-$cId'] = q;
    }

    // Warehouse Stock on Hand for Notebooks per Region (Opening + Received)
    final Map<String, Map<int, int>> regionWarehouseNbStock = {
      'puducherry': {},
      'karaikal': {},
      'mahe': {},
      'yanam': {},
    };
    final nbStockRows = await db.query(
      'warehouse_stock_entries',
      where: 'academic_year_id = ? AND UPPER(scheme_type) LIKE ?',
      whereArgs: [academicYearId, 'NOTEBOOK%'],
    );
    for (var r in nbStockRows) {
      final regName =
          (r['region_name'] as String? ?? 'puducherry').toLowerCase().trim();
      final iId = r['item_id'] as int;
      final opening = (r['opening_stock'] as num? ?? 0).toInt();
      final received = (r['received_stock'] as num? ?? 0).toInt();
      final st = opening + received;
      for (var k in regionWarehouseNbStock.keys) {
        if (regName.contains(k) || k.contains(regName)) {
          regionWarehouseNbStock[k]![iId] =
              (regionWarehouseNbStock[k]![iId] ?? 0) + st;
          break;
        }
      }
    }

    // Zonal / Zone Head Stock on Hand for Notebooks per Region (Opening + Received/Allocated)
    final Map<String, Map<int, int>> regionZonalNbStock = {
      'puducherry': {},
      'karaikal': {},
      'mahe': {},
      'yanam': {},
    };
    try {
      final zoneNbRows = await db.rawQuery(
        '''
        SELECT LOWER(r.name) as region_name, zhse.item_id,
               SUM(COALESCE(zhse.opening_stock, 0) + COALESCE(zhse.allocated_stock, 0)) as total_stock
        FROM zone_head_stock_entries zhse
        JOIN zones z ON zhse.zone_id = z.id
        JOIN regions r ON z.region_id = r.id
        WHERE zhse.academic_year_id = ? AND zhse.scheme_type = ?
        GROUP BY LOWER(r.name), zhse.item_id
      ''',
        [academicYearId, 'NOTEBOOK'],
      );
      for (var r in zoneNbRows) {
        final regName = (r['region_name'] as String? ?? '').toLowerCase();
        final iId = r['item_id'] as int;
        final st = (r['total_stock'] as num? ?? 0).toInt();
        for (var k in regionZonalNbStock.keys) {
          if (regName.contains(k) || k.contains(regName)) {
            regionZonalNbStock[k]![iId] =
                (regionZonalNbStock[k]![iId] ?? 0) + st;
            break;
          }
        }
      }
    } catch (_) {}

    // School-Level Unissued Carryforward Stock (old_stock) within each Zone & Region
    final String nbDistTable = isActual
        ? 'actual_notebook_distributions'
        : 'notebook_distributions';
    try {
      final schoolNbRows = await db.rawQuery(
        '''
        SELECT LOWER(r.name) as region_name, d.notebook_item_id as item_id,
               SUM(COALESCE(d.old_stock, 0)) as total_school_stock
        FROM $nbDistTable d
        JOIN schools s ON d.school_id = s.id
        JOIN zones z ON s.zone_id = z.id
        JOIN regions r ON z.region_id = r.id
        WHERE d.academic_year_id = ?
        GROUP BY LOWER(r.name), d.notebook_item_id
      ''',
        [academicYearId],
      );
      for (var r in schoolNbRows) {
        final regName = (r['region_name'] as String? ?? '').toLowerCase();
        final iId = r['item_id'] as int;
        final st = (r['total_school_stock'] as num? ?? 0).toInt();
        for (var k in regionZonalNbStock.keys) {
          if (regName.contains(k) || k.contains(regName)) {
            regionZonalNbStock[k]![iId] =
                (regionZonalNbStock[k]![iId] ?? 0) + st;
            break;
          }
        }
      }
    } catch (_) {}

    String fmtPct(double p) => p.toString().replaceAll(RegExp(r'\.0$'), '');
    final pPctStr = fmtPct(getRegionBuffer('puducherry'));
    final kPctStr = fmtPct(getRegionBuffer('karaikal'));
    final mPctStr = fmtPct(getRegionBuffer('mahe'));
    final yPctStr = fmtPct(getRegionBuffer('yanam'));

    final headers = [
      'Notebook code',
      'Notebook Item Specification',
      'Rate',
      'Puducherry Actual requirement',
      'Puducherry Stock',
      'Puducherry Total Req',
      'Puducherry Additional ($pPctStr%)',
      'Puducherry Requirement',
      'Puducherry Cost',
      'Karaikal Actual requirement',
      'Karaikal Stock',
      'Karaikal Total Req',
      'Karaikal Additional ($kPctStr%)',
      'Karaikal Requirement',
      'Karaikal Cost',
      'Mahe Actual requirement',
      'Mahe Stock',
      'Mahe Total Req',
      'Mahe Additional ($mPctStr%)',
      'Mahe Requirement',
      'Mahe Cost',
      'Yanam Actual requirement',
      'Yanam Stock',
      'Yanam Total Req',
      'Yanam Additional ($yPctStr%)',
      'Yanam Requirement',
      'Yanam Cost',
      'Total No. of copies',
      'Total Cost',
    ];

    final List<AnnexureRowData> rows = [];

    int totalPuducherryActual = 0,
        totalPuducherryStock = 0,
        totalPuducherryReq = 0,
        totalPuducherryAdd = 0,
        totalPuducherryFinal = 0;
    double totalPuducherryCost = 0;

    int totalKaraikalActual = 0,
        totalKaraikalStock = 0,
        totalKaraikalReq = 0,
        totalKaraikalAdd = 0,
        totalKaraikalFinal = 0;
    double totalKaraikalCost = 0;

    int totalMaheActual = 0,
        totalMaheStock = 0,
        totalMaheReq = 0,
        totalMaheAdd = 0,
        totalMaheFinal = 0;
    double totalMaheCost = 0;

    int totalYanamActual = 0,
        totalYanamStock = 0,
        totalYanamReq = 0,
        totalYanamAdd = 0,
        totalYanamFinal = 0;
    double totalYanamCost = 0;

    int grandTotalCopies = 0;
    double grandTotalCost = 0;

    // Group identical notebook items by their physical specification to eliminate duplicates in the consolidated indent
    final Map<String, List<Map<String, dynamic>>> nbGroups = {};
    for (var nb in filteredNbRows) {
      final name = (nb['name'] as String? ?? '').trim().toUpperCase();
      final ruling = (nb['ruling_type'] as String? ?? '').trim().toUpperCase();
      final pages = (nb['page_count'] as int? ?? 80);
      final nbType = (nb['type'] as String? ?? 'Notebook').trim().toUpperCase();
      final specKey = '$name|$nbType|$ruling|$pages';
      nbGroups.putIfAbsent(specKey, () => []).add(nb);
    }

    for (var entry in nbGroups.entries) {
      final items = entry.value;
      final primaryNb = items.first;
      final name = (primaryNb['name'] as String? ?? '').trim();
      final ruling = (primaryNb['ruling_type'] as String? ?? '').trim();
      final pages = (primaryNb['page_count'] as int? ?? 80);
      final nbType = (primaryNb['type'] as String? ?? 'Notebook').trim();
      final fullDesc = '$name ($nbType, $ruling, $pages Pages)';
      final rate = (primaryNb['rate'] as num?)?.toDouble() ?? 0.0;

      // Extract unified display code
      final rawCodes = items
          .map((i) => (i['code'] as String? ?? '').trim())
          .where((c) => c.isNotEmpty)
          .toSet()
          .toList();
      String code = rawCodes.isNotEmpty ? rawCodes.first : '';
      if (rawCodes.length > 1) {
        final baseCode = rawCodes.first.replaceAll(RegExp(r'\d+$'), '');
        if (baseCode.isNotEmpty && rawCodes.every((c) => c.startsWith(baseCode))) {
          code = baseCode;
        } else {
          code = rawCodes.join(', ');
        }
      }

      final isBufferExcluded = items.any((nb) {
        final nbId = nb['id'] as int;
        final c = (nb['code'] as String? ?? '').trim();
        return (excludedNotebookIds != null && excludedNotebookIds.contains(nbId)) ||
            (excludedNotebookCodes != null &&
                (excludedNotebookCodes.contains(c) ||
                    excludedNotebookCodes.contains(c.toUpperCase())));
      });

      // Sum actual demand across all items in this specification group
      final Map<String, int> groupActuals = {
        'puducherry': 0,
        'karaikal': 0,
        'mahe': 0,
        'yanam': 0,
      };
      final Map<String, int> groupStock = {
        'puducherry': 0,
        'karaikal': 0,
        'mahe': 0,
        'yanam': 0,
      };

      for (var nb in items) {
        final nbId = nb['id'] as int;
        final nbCode = (nb['code'] as String? ?? '').trim();
        final primaryClassId = nb['class_level_id'] as int;
        final primaryClassName = classIdToName[primaryClassId] ?? 'Class';

        final List<int> applicableClassIds = configRes
            .where((cfg) =>
                (cfg['notebook_item_id'] as int) == nbId &&
                (cfg['class_level_id'] as int) != 45 &&
                (cfg['class_level_id'] as int) != 46)
            .map((cfg) => cfg['class_level_id'] as int)
            .toList();
        if (applicableClassIds.isEmpty) {
          final appClassesStr =
              (nb['applicable_classes'] as String? ?? primaryClassName);
          final rawClassTokens = appClassesStr
              .split(',')
              .map((c) => c.trim().toLowerCase())
              .toList();
          for (var token in rawClassTokens) {
            final mId =
                classNameToId[token] ??
                classNameToId['class $token'] ??
                classNameToId['class ${token.toUpperCase()}'];
            if (mId != null && !applicableClassIds.contains(mId)) {
              applicableClassIds.add(mId);
            }
          }
          if (applicableClassIds.isEmpty) {
            if (configRes.any((cfg) =>
                (cfg['notebook_item_id'] as int) == nbId &&
                (cfg['class_level_id'] == 45 || cfg['class_level_id'] == 46)) &&
                nbCode != 'E_ACC_ACCTS') {
              continue;
            }
            applicableClassIds.add(primaryClassId);
          }
        }

        final pCn = primaryClassName.toLowerCase();
        final isHsClass =
            pCn.contains('11') ||
            pCn.contains('12') ||
            pCn.contains('xi') ||
            pCn.contains('xii');
        final isElec = (nb['is_elective'] as int? ?? 0) == 1 && isHsClass;
        final elecRegionCountsRaw = (nb['elective_region_counts'] as String?)
            ?.trim();
        final c11Flat = (nb['class_11_count'] as num? ?? 0).toInt();
        final c11AccFlat = (nb['class_11_acc_count'] as num? ?? 0).toInt();
        final c12Flat = (nb['class_12_count'] as num? ?? 0).toInt();
        final c12AccFlat = (nb['class_12_acc_count'] as num? ?? 0).toInt();
        final elecRegionsRaw =
            (nb['elective_regions'] as String? ?? 'All Regions').trim();

        int calcNbStreamDemand(int r11, int r11Acc, int r12, int r12Acc) {
          return r11 + r11Acc + r12 + r12Acc;
        }

        bool isRegionSelectedForElective(String rKey) {
          if (elecRegionsRaw.isEmpty ||
              elecRegionsRaw.toLowerCase().contains('all') ||
              elecRegionsRaw.toLowerCase().contains('all 4') ||
              elecRegionsRaw.toLowerCase().contains('all regions')) {
            return true;
          }
          final norm = elecRegionsRaw.toLowerCase();
          if (rKey == 'puducherry')
            return norm.contains('puducherry') || norm.contains('pdy');
          if (rKey == 'karaikal')
            return norm.contains('karaikal') || norm.contains('kkl');
          if (rKey == 'mahe')
            return norm.contains('mahe') || norm.contains('mah');
          if (rKey == 'yanam')
            return norm.contains('yanam') || norm.contains('ynm');
          return false;
        }

        Map<String, Map<String, int>> granularRegionCounts = {};
        if (elecRegionCountsRaw != null && elecRegionCountsRaw.isNotEmpty) {
          try {
            final decoded = jsonDecode(elecRegionCountsRaw);
            if (decoded is Map) {
              decoded.forEach((k, v) {
                if (v is Map) {
                  final rKey = k.toString().toLowerCase().trim();
                  final rc11 = (v['class_11'] as num? ?? v['11'] as num? ?? 0)
                      .toInt();
                  final rc11Acc =
                      (v['class_11_acc'] as num? ??
                              v['11_acc'] as num? ??
                              v['11acc'] as num? ??
                              0)
                          .toInt();
                  final rc12 = (v['class_12'] as num? ?? v['12'] as num? ?? 0)
                      .toInt();
                  final rc12Acc =
                      (v['class_12_acc'] as num? ??
                              v['12_acc'] as num? ??
                              v['12acc'] as num? ??
                              0)
                          .toInt();
                  granularRegionCounts[rKey] = {
                    'class_11': rc11,
                    'class_11_acc': rc11Acc,
                    'class_12': rc12,
                    'class_12_acc': rc12Acc,
                  };
                }
              });
            }
          } catch (_) {}
        }

        final hasGranular = granularRegionCounts.values.any((m) =>
            (m['class_11'] ?? 0) > 0 ||
            (m['class_11_acc'] ?? 0) > 0 ||
            (m['class_12'] ?? 0) > 0 ||
            (m['class_12_acc'] ?? 0) > 0);
        final hasFlat =
            (c11Flat > 0 || c11AccFlat > 0 || c12Flat > 0 || c12AccFlat > 0);
        final bool isElectiveEffective = isElec && (hasGranular || hasFlat);

        for (var reg in regions) {
          final regKey = reg.toLowerCase();
          int actualReq = 0;

          if (nbCode == 'E_ACC_ACCTS') {
            actualReq = (community.toUpperCase() == 'SC')
                ? (regionAccDemand[regKey]?['SC'] ?? 0)
                : (community.toUpperCase() == 'OEBC')
                    ? (regionAccDemand[regKey]?['OEBC'] ?? 0)
                    : (regionAccDemand[regKey]?['TOTAL'] ?? 0);
          } else if (isElectiveEffective) {
            int streamDemand = 0;
            if (granularRegionCounts.isNotEmpty) {
              final regEntry = granularRegionCounts.entries
                  .where((e) => regKey.contains(e.key) || e.key.contains(regKey))
                  .firstOrNull;
              if (regEntry != null) {
                final rc11 = regEntry.value['class_11'] ?? 0;
                final rc11Acc = regEntry.value['class_11_acc'] ?? 0;
                final rc12 = regEntry.value['class_12'] ?? 0;
                final rc12Acc = regEntry.value['class_12_acc'] ?? 0;
                final int accFactor = (nbCode == 'E_ACC_ACCTS')
                    ? (nbClassQty['$nbId-$primaryClassId'] ?? 2)
                    : 1;
                streamDemand = (nbCode == 'E_ACC_ACCTS')
                    ? (rc11Acc + rc12Acc) * accFactor
                    : calcNbStreamDemand(rc11, rc11Acc, rc12, rc12Acc);
              }
            } else if (isRegionSelectedForElective(regKey)) {
              final int accFactor = (nbCode == 'E_ACC_ACCTS')
                  ? (nbClassQty['$nbId-$primaryClassId'] ?? 2)
                  : 1;
              streamDemand = (nbCode == 'E_ACC_ACCTS')
                  ? (c11AccFlat + c12AccFlat) * accFactor
                  : calcNbStreamDemand(c11Flat, c11AccFlat, c12Flat, c12AccFlat);
            }

            if (streamDemand > 0) {
              final regDem = regionClassDemand[regKey];
              final c11Dem = regDem?[classNameToId['class 11'] ?? 41] ?? {};
              final c12Dem = regDem?[classNameToId['class 12'] ?? 42] ?? {};
              final oebcTot = (c11Dem['OEBC'] ?? 0) + (c12Dem['OEBC'] ?? 0);
              final scTot = (c11Dem['SC'] ?? 0) + (c12Dem['SC'] ?? 0);
              final totReg = oebcTot + scTot;
              if (totReg > 0) {
                if (community.toUpperCase() == 'SC') {
                  actualReq = (streamDemand * (scTot / totReg)).round();
                } else if (community.toUpperCase() == 'OEBC') {
                  actualReq = streamDemand - (streamDemand * (scTot / totReg)).round();
                } else {
                  actualReq = streamDemand;
                }
              } else {
                actualReq = (community.toUpperCase() == 'SC') ? 0 : streamDemand;
              }
            } else {
              actualReq = 0;
            }
          } else {
            for (var cId in applicableClassIds) {
              final factor = nbClassQty['$nbId-$cId'] ??
                  nbClassQty['$nbId-$primaryClassId'] ??
                  1;
              final demandMap = regionClassDemand[regKey]?[cId];
              final cCount = (community.toUpperCase() == 'SC')
                  ? (demandMap?['SC'] ?? 0)
                  : (community.toUpperCase() == 'OEBC'
                        ? (demandMap?['OEBC'] ?? 0)
                        : (demandMap?['TOTAL'] ?? 0));
              actualReq += (cCount * factor);
            }
          }
          groupActuals[regKey] = (groupActuals[regKey] ?? 0) + actualReq;
          groupStock[regKey] = (groupStock[regKey] ?? 0) +
              (regionWarehouseNbStock[regKey]?[nbId] ?? 0);
        }
      }

      // 2. Compute stock deduction, netReq, buffer, finalReq and cost for each region strictly isolated
      // Stock on hand is dedicated exclusively to OEBC (SC has zero stock deduction)
      final bool isScCommunity = community.toUpperCase() == 'SC';
      Map<String, Map<String, num>> regionResults = {};

      for (var reg in regions) {
        final regKey = reg.toLowerCase();
        final actualReq = groupActuals[regKey] ?? 0;
        // Central warehouse is the overall stock on hand, deducted only for OEBC and TOTAL
        final warehouseStock = isScCommunity ? 0 : (groupStock[regKey] ?? 0);
        final stock = warehouseStock;
        final netReq = (actualReq - stock) > 0 ? (actualReq - stock) : 0;
        final regBuffer = getRegionBuffer(regKey);
        final additional = (!isBufferExcluded && netReq > 0 && regBuffer > 0)
            ? (netReq * (regBuffer / 100.0)).round()
            : 0;
        final finalReq = netReq + additional;
        final effectiveRate = bookDiscountPct > 0
            ? (rate * (1.0 - (bookDiscountPct / 100.0))).clamp(
                0.0,
                double.infinity,
              )
            : rate;
        final cost = (finalReq * effectiveRate).roundToDouble();

        regionResults[regKey] = {
          'actual': actualReq,
          'stock': stock,
          'netReq': netReq,
          'additional': additional,
          'finalReq': finalReq,
          'cost': cost,
        };
      }

      final p = regionResults['puducherry']!;
      final k = regionResults['karaikal']!;
      final m = regionResults['mahe']!;
      final y = regionResults['yanam']!;

      final combinedActual =
          p['actual']! + k['actual']! + m['actual']! + y['actual']!;
      final combinedStock =
          p['stock']! + k['stock']! + m['stock']! + y['stock']!;
      final combinedNetReq = (combinedActual - combinedStock) > 0
          ? (combinedActual - combinedStock)
          : 0;

      final effectiveRate = bookDiscountPct > 0
          ? (rate * (1.0 - (bookDiscountPct / 100.0))).clamp(
              0.0,
              double.infinity,
            )
          : rate;

      final int rowTotalCopies;
      final double rowTotalCost;

      if (combinedStock >= combinedActual) {
        rowTotalCopies = 0;
        rowTotalCost = 0.0;
      } else {
        rowTotalCopies = p['finalReq']!.toInt() +
            k['finalReq']!.toInt() +
            m['finalReq']!.toInt() +
            y['finalReq']!.toInt();
        rowTotalCost = (rowTotalCopies * effectiveRate).roundToDouble();
      }

      totalPuducherryActual += p['actual']!.toInt();
      totalPuducherryStock += p['stock']!.toInt();
      totalPuducherryReq += p['netReq']!.toInt();
      totalPuducherryAdd += p['additional']!.toInt();
      totalPuducherryFinal += p['finalReq']!.toInt();
      totalPuducherryCost += p['cost']!;

      totalKaraikalActual += k['actual']!.toInt();
      totalKaraikalStock += k['stock']!.toInt();
      totalKaraikalReq += k['netReq']!.toInt();
      totalKaraikalAdd += k['additional']!.toInt();
      totalKaraikalFinal += k['finalReq']!.toInt();
      totalKaraikalCost += k['cost']!;

      totalMaheActual += m['actual']!.toInt();
      totalMaheStock += m['stock']!.toInt();
      totalMaheReq += m['netReq']!.toInt();
      totalMaheAdd += m['additional']!.toInt();
      totalMaheFinal += m['finalReq']!.toInt();
      totalMaheCost += m['cost']!;

      totalYanamActual += y['actual']!.toInt();
      totalYanamStock += y['stock']!.toInt();
      totalYanamReq += y['netReq']!.toInt();
      totalYanamAdd += y['additional']!.toInt();
      totalYanamFinal += y['finalReq']!.toInt();
      totalYanamCost += y['cost']!;

      grandTotalCopies += rowTotalCopies;
      grandTotalCost += rowTotalCost;

      String fmt(num val) =>
          val == 0 ? '' : (val is int ? '$val' : val.toStringAsFixed(2));
      String fmtStock(num val) =>
          val is int ? '$val' : val.toStringAsFixed(0);

      rows.add(
        AnnexureRowData([
          code,
          fullDesc,
          rate > 0 ? rate.toStringAsFixed(2) : '',
          fmt(p['actual']!),
          fmtStock(p['stock']!),
          fmt(p['netReq']!),
          fmt(p['additional']!),
          fmt(p['finalReq']!),
          fmt(p['cost']!),
          fmt(k['actual']!),
          fmtStock(k['stock']!),
          fmt(k['netReq']!),
          fmt(k['additional']!),
          fmt(k['finalReq']!),
          fmt(k['cost']!),
          fmt(m['actual']!),
          fmtStock(m['stock']!),
          fmt(m['netReq']!),
          fmt(m['additional']!),
          fmt(m['finalReq']!),
          fmt(m['cost']!),
          fmt(y['actual']!),
          fmtStock(y['stock']!),
          fmt(y['netReq']!),
          fmt(y['additional']!),
          fmt(y['finalReq']!),
          fmt(y['cost']!),
          fmt(rowTotalCopies),
          fmt(rowTotalCost),
        ]),
      );
    }

    String fmtTot(num val) =>
        (val is int ? '$val' : (val as double).toStringAsFixed(2));
    rows.add(
      AnnexureRowData([
        'TOTAL',
        '',
        '',
        fmtTot(totalPuducherryActual),
        fmtTot(totalPuducherryStock),
        fmtTot(totalPuducherryReq),
        fmtTot(totalPuducherryAdd),
        fmtTot(totalPuducherryFinal),
        fmtTot(totalPuducherryCost),
        fmtTot(totalKaraikalActual),
        fmtTot(totalKaraikalStock),
        fmtTot(totalKaraikalReq),
        fmtTot(totalKaraikalAdd),
        fmtTot(totalKaraikalFinal),
        fmtTot(totalKaraikalCost),
        fmtTot(totalMaheActual),
        fmtTot(totalMaheStock),
        fmtTot(totalMaheReq),
        fmtTot(totalMaheAdd),
        fmtTot(totalMaheFinal),
        fmtTot(totalMaheCost),
        fmtTot(totalYanamActual),
        fmtTot(totalYanamStock),
        fmtTot(totalYanamReq),
        fmtTot(totalYanamAdd),
        fmtTot(totalYanamFinal),
        fmtTot(totalYanamCost),
        fmtTot(grandTotalCopies),
        fmtTot(grandTotalCost),
      ]),
    );

    final reportTitle =
        'Requirement of $standardRange $notebookType Note Books for the year $ayName ($community)';

    return AnnexureReportData(
      title: reportTitle,
      code:
          '${notebookType.toUpperCase()}_NOTEBOOK_REQUIREMENT_${community}_${standardRange.replaceAll(' ', '_')}',
      headers: headers,
      rows: rows,
    );
  }

  /// Regional Free Supply of School Shoes & School Bags Requirement Indent Statement (Classes I to VIII)
  Future<AnnexureReportData> generateRegionalShoeBagRequirementReport({
    required int academicYearId,
    String itemCategory = 'ALL', // 'ALL', 'SHOES', 'BAGS'
    required String community, // 'OEBC', 'SC', or 'TOTAL'
    double additionalBufferPct = 3.0,
    String schoolTypeFilter = 'All School Types',
    Map<String, double>? regionBufferPcts,
    bool isActual = false,
  }) async {
    await _dbHelper.ensureSchoolBenefitSchemaPublic();
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);

    double getRegionBuffer(String regKey) {
      if (regionBufferPcts != null) {
        final matchKey = regionBufferPcts.keys.firstWhere(
          (k) => k.toLowerCase().contains(regKey.toLowerCase()),
          orElse: () => '',
        );
        if (matchKey.isNotEmpty && regionBufferPcts[matchKey] != null) {
          return regionBufferPcts[matchKey]!;
        }
      }
      return additionalBufferPct;
    }

    // 1. Query Student Census grouped by Region, Caste, and School Class with School Benefit Settings
    final studentTable = isActual ? 'actual_student_counts' : 'student_counts';
    final casteTable = isActual ? 'actual_caste_student_counts' : 'caste_student_counts';
    final casteFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];
    final Map<String, Map<String, int>> regionDemand = {
      'puducherry': {'SC': 0, 'OEBC': 0, 'TOTAL': 0},
      'karaikal': {'SC': 0, 'OEBC': 0, 'TOTAL': 0},
      'mahe': {'SC': 0, 'OEBC': 0, 'TOTAL': 0},
      'yanam': {'SC': 0, 'OEBC': 0, 'TOTAL': 0},
    };

    String censusSql = '''
      SELECT LOWER(r.name) as region_name, cc.code as caste_code, cl.name as class_name,
             sbs.uniform_enabled, sbs.uniform_classes,
             SUM(COALESCE(csc.boys_count, sc.boys_count, 0) + COALESCE(csc.girls_count, sc.girls_count, 0)) as total_students
      FROM $casteTable csc
      JOIN $studentTable sc ON csc.$casteFk = sc.id
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      JOIN caste_categories cc ON csc.caste_category_id = cc.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      WHERE sc.academic_year_id = ?
        AND COALESCE(sbs.uniform_enabled, 1) = 1
    ''';
    List<dynamic> cArgs = [academicYearId];
    if (schoolTypeFilter.isNotEmpty && schoolTypeFilter != 'All School Types') {
      censusSql += ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      cArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      cArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }
    censusSql += ' GROUP BY LOWER(r.name), cc.code, cl.name, sbs.uniform_enabled, sbs.uniform_classes';

    final censusRows = await db.rawQuery(censusSql, cArgs);
    for (var row in censusRows) {
      final className = (row['class_name'] as String? ?? '').trim();
      final allowedClasses = row['uniform_classes'] as String?;
      if (!_isClassEligibleForSchool(allowedClasses, className)) {
        continue;
      }
      final cIdx = _resolveClassIndex(className);
      if (cIdx == null || cIdx < 2 || cIdx > 9) {
        // Statutory mandate: Free supply of Shoes & Bags is strictly for Classes I to VIII
        continue;
      }

      final regRaw = (row['region_name'] as String? ?? 'puducherry').toLowerCase();
      String regKey = 'puducherry';
      if (regRaw.contains('karaikal')) {
        regKey = 'karaikal';
      } else if (regRaw.contains('mahe')) {
        regKey = 'mahe';
      } else if (regRaw.contains('yanam')) {
        regKey = 'yanam';
      }

      final caste = (row['caste_code'] as String? ?? '').toUpperCase();
      final count = (row['total_students'] as num? ?? 0).toInt();

      if (caste.contains('SC')) {
        regionDemand[regKey]!['SC'] = (regionDemand[regKey]!['SC'] ?? 0) + count;
      } else {
        regionDemand[regKey]!['OEBC'] = (regionDemand[regKey]!['OEBC'] ?? 0) + count;
      }
      regionDemand[regKey]!['TOTAL'] = (regionDemand[regKey]!['TOTAL'] ?? 0) + count;
    }

    // 2. Fetch items dynamically from uniform_items table based on Category (Shoe / Bag)
    final List<Map<String, dynamic>> items = [];
    final catUpper = itemCategory.toUpperCase();
    String itemTypeWhere;
    if (catUpper == 'SHOES') {
      itemTypeWhere = "LOWER(item_type) = 'shoe'";
    } else if (catUpper == 'BAGS') {
      itemTypeWhere = "LOWER(item_type) = 'bag'";
    } else {
      itemTypeWhere = "LOWER(item_type) IN ('shoe', 'bag')";
    }

    final dbItems = await db.rawQuery('''
      SELECT id, code, name, unit, rate_per_meter, item_type
      FROM uniform_items
      WHERE $itemTypeWhere
      ORDER BY CASE WHEN LOWER(item_type) = 'shoe' THEN 1 ELSE 2 END, id ASC
    ''');

    if (dbItems.isNotEmpty) {
      for (var r in dbItems) {
        final iType = (r['item_type'] as String? ?? '').toLowerCase();
        final isShoe = iType == 'shoe';
        final code = (r['code'] as String? ?? '').trim();
        final name = (r['name'] as String? ?? '').trim();
        final unit = (r['unit'] as String? ?? (isShoe ? 'Pairs' : 'Pieces')).trim();
        final rate = (r['rate_per_meter'] as num?)?.toDouble() ?? 0.0;

        items.add({
          'id': r['id'] as int,
          'code': code,
          'name': name.isNotEmpty ? name : (isShoe ? 'Shoes' : 'Bags'),
          'type': isShoe ? 'Shoe' : 'Bag',
          'unit': unit,
          'rate': rate,
        });
      }
    }

    // Fetch warehouse stock for shoes/bags if available (both by item_id and by item_type)
    final Map<String, Map<int, int>> regionStockById = {
      'puducherry': {},
      'karaikal': {},
      'mahe': {},
      'yanam': {},
    };
    final Map<String, Map<String, int>> regionStockByType = {
      'puducherry': {},
      'karaikal': {},
      'mahe': {},
      'yanam': {},
    };
    try {
      final stockRows = await db.rawQuery('''
        SELECT COALESCE(r.name, wse.region_name, 'Puducherry') as region_name, wse.item_id, LOWER(ui.item_type) as item_type,
               SUM(COALESCE(wse.opening_stock, 0) + COALESCE(wse.received_stock, 0)) as total_stock
        FROM warehouse_stock_entries wse
        JOIN uniform_items ui ON wse.item_id = ui.id
        LEFT JOIN regions r ON wse.region_id = r.id
        WHERE wse.academic_year_id = ?
          AND wse.scheme_type = 'UNIFORM'
          AND LOWER(ui.item_type) IN ('shoe', 'bag')
        GROUP BY COALESCE(r.name, wse.region_name, 'Puducherry'), wse.item_id, LOWER(ui.item_type)
      ''', [academicYearId]);
      for (var r in stockRows) {
        final regName = (r['region_name'] as String? ?? '').toLowerCase();
        final itemId = r['item_id'] as int;
        final iType = (r['item_type'] as String? ?? '').toLowerCase();
        final st = (r['total_stock'] as num? ?? 0).toInt();
        for (var k in regionStockById.keys) {
          if (regName.contains(k) || k.contains(regName)) {
            regionStockById[k]![itemId] = (regionStockById[k]![itemId] ?? 0) + st;
            regionStockByType[k]![iType] = (regionStockByType[k]![iType] ?? 0) + st;
            break;
          }
        }
      }
    } catch (_) {}

    String fmtPct(double p) => p.toString().replaceAll(RegExp(r'\.0$'), '');
    final pPctStr = fmtPct(getRegionBuffer('puducherry'));
    final kPctStr = fmtPct(getRegionBuffer('karaikal'));
    final mPctStr = fmtPct(getRegionBuffer('mahe'));
    final yPctStr = fmtPct(getRegionBuffer('yanam'));

    final headers = [
      'Item Code',
      'Item Specification',
      'Rate',
      'Puducherry Actual requirement',
      'Puducherry Stock',
      'Puducherry Total Req',
      'Puducherry Additional ($pPctStr%)',
      'Puducherry Requirement',
      'Puducherry Cost',
      'Karaikal Actual requirement',
      'Karaikal Stock',
      'Karaikal Total Req',
      'Karaikal Additional ($kPctStr%)',
      'Karaikal Requirement',
      'Karaikal Cost',
      'Mahe Actual requirement',
      'Mahe Stock',
      'Mahe Total Req',
      'Mahe Additional ($mPctStr%)',
      'Mahe Requirement',
      'Mahe Cost',
      'Yanam Actual requirement',
      'Yanam Stock',
      'Yanam Total Req',
      'Yanam Additional ($yPctStr%)',
      'Yanam Requirement',
      'Yanam Cost',
      'State Grand Total Copies',
      'State Grand Total Cost (Rs.)',
    ];

    List<AnnexureRowData> rows = [];
    int totalPuducherryActual = 0, totalPuducherryStock = 0, totalPuducherryReq = 0, totalPuducherryAdd = 0, totalPuducherryFinal = 0;
    double totalPuducherryCost = 0.0;
    int totalKaraikalActual = 0, totalKaraikalStock = 0, totalKaraikalReq = 0, totalKaraikalAdd = 0, totalKaraikalFinal = 0;
    double totalKaraikalCost = 0.0;
    int totalMaheActual = 0, totalMaheStock = 0, totalMaheReq = 0, totalMaheAdd = 0, totalMaheFinal = 0;
    double totalMaheCost = 0.0;
    int totalYanamActual = 0, totalYanamStock = 0, totalYanamReq = 0, totalYanamAdd = 0, totalYanamFinal = 0;
    double totalYanamCost = 0.0;
    int grandTotalPieces = 0;
    double grandTotalCost = 0.0;

    for (var item in items) {
      final itemId = (item['id'] as num?)?.toInt() ?? 0;
      final code = item['code'] as String;
      final name = item['name'] as String;
      final typeLower = (item['type'] as String).toLowerCase();
      final rate = (item['rate'] as num).toDouble();

      Map<String, Map<String, num>> regionResults = {};
      final bool isScComm = community.toUpperCase() == 'SC';
      for (var reg in regions) {
        final regKey = reg.toLowerCase();
        final commKey = isScComm
            ? 'SC'
            : (community.toUpperCase() == 'OEBC' ? 'OEBC' : 'TOTAL');
        final actualReq = regionDemand[regKey]?[commKey] ?? 0;
        // Central warehouse stock on hand is dedicated exclusively to OEBC (SC has zero stock deduction)
        final stock = isScComm
            ? 0
            : (regionStockById[regKey]?[itemId] ??
                regionStockByType[regKey]?[typeLower] ??
                0);
        final netReq = (actualReq - stock) > 0 ? (actualReq - stock) : 0;
        final regBuffer = getRegionBuffer(regKey);
        final additional = (netReq > 0 && regBuffer > 0)
            ? (netReq * (regBuffer / 100.0)).round()
            : 0;
        final finalReq = netReq + additional;
        final cost = (finalReq * rate).roundToDouble();

        regionResults[regKey] = {
          'actual': actualReq,
          'stock': stock,
          'netReq': netReq,
          'additional': additional,
          'finalReq': finalReq,
          'cost': cost,
        };
      }

      final p = regionResults['puducherry']!;
      final k = regionResults['karaikal']!;
      final m = regionResults['mahe']!;
      final y = regionResults['yanam']!;

      final rowTotalPieces =
          (p['finalReq']! + k['finalReq']! + m['finalReq']! + y['finalReq']!).toInt();
      final rowTotalCost = p['cost']! + k['cost']! + m['cost']! + y['cost']!;

      totalPuducherryActual += p['actual']!.toInt();
      totalPuducherryStock += p['stock']!.toInt();
      totalPuducherryReq += p['netReq']!.toInt();
      totalPuducherryAdd += p['additional']!.toInt();
      totalPuducherryFinal += p['finalReq']!.toInt();
      totalPuducherryCost += p['cost']!;

      totalKaraikalActual += k['actual']!.toInt();
      totalKaraikalStock += k['stock']!.toInt();
      totalKaraikalReq += k['netReq']!.toInt();
      totalKaraikalAdd += k['additional']!.toInt();
      totalKaraikalFinal += k['finalReq']!.toInt();
      totalKaraikalCost += k['cost']!;

      totalMaheActual += m['actual']!.toInt();
      totalMaheStock += m['stock']!.toInt();
      totalMaheReq += m['netReq']!.toInt();
      totalMaheAdd += m['additional']!.toInt();
      totalMaheFinal += m['finalReq']!.toInt();
      totalMaheCost += m['cost']!;

      totalYanamActual += y['actual']!.toInt();
      totalYanamStock += y['stock']!.toInt();
      totalYanamReq += y['netReq']!.toInt();
      totalYanamAdd += y['additional']!.toInt();
      totalYanamFinal += y['finalReq']!.toInt();
      totalYanamCost += y['cost']!;

      grandTotalPieces += rowTotalPieces;
      grandTotalCost += rowTotalCost;

      String fmt(num val) => (val is int ? '$val' : (val as double).toStringAsFixed(2));
      String fmtStock(num val) => val is int ? '$val' : val.toStringAsFixed(0);

      rows.add(
        AnnexureRowData([
          code,
          name,
          fmt(rate),
          fmt(p['actual']!),
          fmtStock(p['stock']!),
          fmt(p['netReq']!),
          fmt(p['additional']!),
          fmt(p['finalReq']!),
          fmt(p['cost']!),
          fmt(k['actual']!),
          fmtStock(k['stock']!),
          fmt(k['netReq']!),
          fmt(k['additional']!),
          fmt(k['finalReq']!),
          fmt(k['cost']!),
          fmt(m['actual']!),
          fmtStock(m['stock']!),
          fmt(m['netReq']!),
          fmt(m['additional']!),
          fmt(m['finalReq']!),
          fmt(m['cost']!),
          fmt(y['actual']!),
          fmtStock(y['stock']!),
          fmt(y['netReq']!),
          fmt(y['additional']!),
          fmt(y['finalReq']!),
          fmt(y['cost']!),
          fmt(rowTotalPieces),
          fmt(rowTotalCost),
        ]),
      );
    }

    String fmtTot(num val) =>
        (val is int ? '$val' : (val as double).toStringAsFixed(2));
    rows.add(
      AnnexureRowData([
        'TOTAL',
        '',
        '',
        fmtTot(totalPuducherryActual),
        fmtTot(totalPuducherryStock),
        fmtTot(totalPuducherryReq),
        fmtTot(totalPuducherryAdd),
        fmtTot(totalPuducherryFinal),
        fmtTot(totalPuducherryCost),
        fmtTot(totalKaraikalActual),
        fmtTot(totalKaraikalStock),
        fmtTot(totalKaraikalReq),
        fmtTot(totalKaraikalAdd),
        fmtTot(totalKaraikalFinal),
        fmtTot(totalKaraikalCost),
        fmtTot(totalMaheActual),
        fmtTot(totalMaheStock),
        fmtTot(totalMaheReq),
        fmtTot(totalMaheAdd),
        fmtTot(totalMaheFinal),
        fmtTot(totalMaheCost),
        fmtTot(totalYanamActual),
        fmtTot(totalYanamStock),
        fmtTot(totalYanamReq),
        fmtTot(totalYanamAdd),
        fmtTot(totalYanamFinal),
        fmtTot(totalYanamCost),
        fmtTot(grandTotalPieces),
        fmtTot(grandTotalCost),
      ]),
    );

    final reportTitle =
        'Statutory Requirement of Free Supply of School Shoes & Bags for the year $ayName ($community)';

    return AnnexureReportData(
      title: reportTitle,
      code: 'SHOE_BAG_REQUIREMENT_${community}',
      headers: headers,
      rows: rows,
    );
  }

  /// Official Cloth Material Requirement Statement Generator (Exact Government Standard Format)
  Future<ClothMaterialRequirementReportResult>
  generateOfficialClothMaterialRequirementReport(
    int academicYearId, {
    int uniformSetCount = 2,
    double bufferPct = 0.0,
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);
    final prevAyName = await _getPreviousAcademicYearName(
      db,
      academicYearId,
      ayName,
    );

    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    // Load dynamic uniform configurations for meters
    final configRows = await db.rawQuery('''
      SELECT uc.uniform_item_id, uc.class_level_id, cl.name as class_name, uc.gender, uc.meter, ui.name as item_name, ui.code as item_code
      FROM uniform_configurations uc
      JOIN class_levels cl ON uc.class_level_id = cl.id
      JOIN uniform_items ui ON uc.uniform_item_id = ui.id
    ''');

    // Dynamic single-set meters from uniform_configurations, scaled strictly by uniformSetCount
    final shirtBoysMeters = List<double>.filled(14, 0.0);
    final pantBoysMeters = List<double>.filled(14, 0.0);
    final shirtGirlsMeters = List<double>.filled(14, 0.0);
    final skirtGirlsMeters = List<double>.filled(14, 0.0);
    final chudiGirlsMeters = List<double>.filled(14, 0.0);
    final overcoatGirlsMeters = List<double>.filled(14, 0.0);

    for (var r in configRows) {
      final cName = r['class_name'] as String? ?? '';
      final g = (r['gender'] as String? ?? 'All').toLowerCase();
      final m = (r['meter'] as num?)?.toDouble() ?? 0.0;
      final iCode = (r['item_code'] as String? ?? '').toLowerCase();
      final iName = (r['item_name'] as String? ?? '').toLowerCase();
      final cIndex = _resolveClassIndex(cName);
      if (cIndex == null || m <= 0) continue;

      final mDynamic = m * uniformSetCount;
      if (g == 'boys' || g == 'all') {
        if (iCode.contains('shirt') || iName.contains('shirt')) {
          shirtBoysMeters[cIndex] = mDynamic;
        } else if (iCode.contains('pant') ||
            iCode.contains('bottom') ||
            iName.contains('pant') ||
            iName.contains('bottom')) {
          pantBoysMeters[cIndex] = mDynamic;
        }
      }
      if (g == 'girls' || g == 'all') {
        if (iCode.contains('shirt') ||
            iCode.contains('top') ||
            iName.contains('shirt') ||
            iName.contains('top')) {
          shirtGirlsMeters[cIndex] = mDynamic;
        } else if (iCode.contains('skirt') || iName.contains('skirt')) {
          skirtGirlsMeters[cIndex] = mDynamic;
        } else if (iCode.contains('chudi') ||
            iCode.contains('pant') ||
            iName.contains('chudi') ||
            iName.contains('pant')) {
          chudiGirlsMeters[cIndex] = mDynamic;
        } else if (iCode.contains('coat') ||
            iCode.contains('overcoat') ||
            iName.contains('coat') ||
            iName.contains('overcoat')) {
          overcoatGirlsMeters[cIndex] = mDynamic;
        }
      }
    }

    ClothMaterialRequirementRow makeRow(
      String label,
      List<num> vals, {
      bool isSectionHeader = false,
      bool isSubtotal = false,
      bool isGrandTotal = false,
      bool roundUpGrandTotal = false,
    }) {
      return ClothMaterialRequirementRow(
        label: label,
        isSectionHeader: isSectionHeader,
        isSubtotal: isSubtotal,
        isGrandTotal: isGrandTotal,
        roundUpGrandTotal: roundUpGrandTotal,
        std1: vals[2],
        std2: vals[3],
        std3: vals[4],
        std4: vals[5],
        std5: vals[6],
        std6: vals[7],
        std7: vals[8],
        std8: vals[9],
        lkg: vals[0],
        ukg: vals[1],
        std9: vals[10],
        std10: vals[11],
        std11: vals[12],
        std12: vals[13],
      );
    }

    // Fetch Opening Stock on Hand from Central Warehouse per Region
    final Map<String, double> regionWarehouseUniformStock = {
      'puducherry': 0.0,
      'karaikal': 0.0,
      'mahe': 0.0,
      'yanam': 0.0,
    };
    try {
      final stockRows = await db.rawQuery(
        '''
        SELECT wse.opening_stock, wse.received_stock,
               COALESCE(r.name, wse.region_name, 'Puducherry') as resolved_region_name
        FROM warehouse_stock_entries wse
        LEFT JOIN regions r ON wse.region_id = r.id
        WHERE wse.academic_year_id = ? AND wse.scheme_type = 'UNIFORM'
      ''',
        [academicYearId],
      );
      for (var r in stockRows) {
        final reg = (r['resolved_region_name'] as String? ?? 'Puducherry')
            .toLowerCase()
            .trim();
        final st =
            (r['opening_stock'] as num? ?? 0.0).toDouble() +
            (r['received_stock'] as num? ?? 0.0).toDouble();
        regionWarehouseUniformStock[reg] =
            (regionWarehouseUniformStock[reg] ?? 0.0) + st;
      }
    } catch (_) {}

    // Regional Zonal & School Stock for Uniforms
    final Map<String, double> regionZonalUniformStock = {
      'puducherry': 0.0,
      'karaikal': 0.0,
      'mahe': 0.0,
      'yanam': 0.0,
    };
    try {
      final zoneURows = await db.rawQuery(
        '''
        SELECT LOWER(r.name) as region_name,
               SUM(COALESCE(zhse.opening_stock, 0) + COALESCE(zhse.allocated_stock, 0)) as total_stock
        FROM zone_head_stock_entries zhse
        JOIN zones z ON zhse.zone_id = z.id
        JOIN regions r ON z.region_id = r.id
        WHERE zhse.academic_year_id = ? AND zhse.scheme_type = 'UNIFORM'
        GROUP BY LOWER(r.name)
      ''',
        [academicYearId],
      );
      for (var r in zoneURows) {
        final regName = (r['region_name'] as String? ?? '').toLowerCase();
        final st = (r['total_stock'] as num? ?? 0.0).toDouble();
        for (var k in regionZonalUniformStock.keys) {
          if (regName.contains(k) || k.contains(regName)) {
            regionZonalUniformStock[k] =
                (regionZonalUniformStock[k] ?? 0.0) + st;
            break;
          }
        }
      }
    } catch (_) {}

    final String uDistTable = isActual
        ? 'actual_uniform_distributions'
        : 'uniform_distributions';
    try {
      final schoolURows = await db.rawQuery(
        '''
        SELECT LOWER(r.name) as region_name,
               SUM(COALESCE(d.old_stock, 0)) as total_school_stock
        FROM $uDistTable d
        JOIN schools s ON d.school_id = s.id
        JOIN zones z ON s.zone_id = z.id
        JOIN regions r ON z.region_id = r.id
        WHERE d.academic_year_id = ?
        GROUP BY LOWER(r.name)
      ''',
        [academicYearId],
      );
      for (var r in schoolURows) {
        final regName = (r['region_name'] as String? ?? '').toLowerCase();
        final st = (r['total_school_stock'] as num? ?? 0.0).toDouble();
        for (var k in regionZonalUniformStock.keys) {
          if (regName.contains(k) || k.contains(regName)) {
            regionZonalUniformStock[k] =
                (regionZonalUniformStock[k] ?? 0.0) + st;
            break;
          }
        }
      }
    } catch (_) {}

    // Dynamic Average Cloth Rate
    final itemRows = await db.query('uniform_items');
    double totalRate = 0.0;
    int rateCount = 0;
    for (var r in itemRows) {
      final rate =
          (r['rate_per_meter'] as num?)?.toDouble() ??
          (r['rate'] as num?)?.toDouble() ??
          0.0;
      if (rate > 0) {
        totalRate += rate;
        rateCount++;
      }
    }
    final double avgRate = rateCount > 0 ? (totalRate / rateCount) : 75.0;

    final Map<String, RegionalClothRequirementStatement> regionalMap = {};
    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual
        ? 'actual_caste_student_counts'
        : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    String sql =
        '''
      SELECT 
        COALESCE(cc.code, 'OEBC') as caste_code,
        LOWER(r.name) as region_name,
        s.management_type,
        cl.name as class_name,
        sbs.uniform_classes,
        SUM(COALESCE(csc.boys_count, sc.boys_count, 0)) as boys,
        SUM(COALESCE(csc.girls_count, sc.girls_count, 0)) as girls
      FROM $scTable sc
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      LEFT JOIN $cscTable csc ON csc.$cscFk = sc.id
      LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
      WHERE sc.academic_year_id = ?
        AND COALESCE(sbs.uniform_enabled, 1) = 1
    ''';
    final List<dynamic> whereArgs = [academicYearId];

    if (schoolTypeFilter != null &&
        schoolTypeFilter.isNotEmpty &&
        schoolTypeFilter != 'All School Types') {
      sql += ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }

    sql +=
        ' GROUP BY cc.code, r.name, s.management_type, cl.name, sbs.uniform_classes';
    final res = await db.rawQuery(sql, whereArgs);

    // First pass: compute regional gross meters to know state total
    final Map<String, double> regionalGrossTotals = {};
    for (var regName in regions) {
      double rGross = 0.0;
      for (var r in res) {
        final rName = r['region_name'] as String?;
        if (!_isRegionMatch(rName, regName)) continue;
        final cName = r['class_name'] as String? ?? '';
        final uClasses = r['uniform_classes'] as String?;
        if (!_isClassEligibleForSchool(uClasses, cName)) continue;

        final cIndex = _resolveClassIndex(cName);
        if (cIndex == null) continue;
        final bCount = (r['boys'] as num?)?.toInt() ?? 0;
        final gCount = (r['girls'] as num?)?.toInt() ?? 0;
        final isSc = (r['caste_code'] as String? ?? '').toUpperCase().contains(
          'SC',
        );

        rGross += bCount * shirtBoysMeters[cIndex];
        rGross += bCount * pantBoysMeters[cIndex];
        rGross += gCount * shirtGirlsMeters[cIndex];
        rGross += gCount * skirtGirlsMeters[cIndex];
        rGross += gCount * chudiGirlsMeters[cIndex];
        rGross += gCount * overcoatGirlsMeters[cIndex];
      }
      regionalGrossTotals[regName] = rGross;
    }
    final double totalStateGrossMeters = regionalGrossTotals.values
        .fold<double>(0.0, (a, b) => a + b);

    for (var regName in regions) {
      final boysGovtOebc = List<int>.filled(14, 0);
      final boysAidedOebc = List<int>.filled(14, 0);
      final girlsGovtOebc = List<int>.filled(14, 0);
      final girlsAidedOebc = List<int>.filled(14, 0);

      final boysGovtSc = List<int>.filled(14, 0);
      final boysAidedSc = List<int>.filled(14, 0);
      final girlsGovtSc = List<int>.filled(14, 0);
      final girlsAidedSc = List<int>.filled(14, 0);

      for (var r in res) {
        final rName = r['region_name'] as String?;
        if (!_isRegionMatch(rName, regName)) continue;

        final cName = r['class_name'] as String? ?? '';
        final uClasses = r['uniform_classes'] as String?;
        if (!_isClassEligibleForSchool(uClasses, cName)) continue;

        final caste = (r['caste_code'] as String? ?? '').toUpperCase();
        final mgmt = (r['management_type'] as String? ?? '').toLowerCase();
        final bCount = (r['boys'] as num?)?.toInt() ?? 0;
        final gCount = (r['girls'] as num?)?.toInt() ?? 0;

        final cIndex = _resolveClassIndex(cName);
        if (cIndex == null) continue;

        final isAided = mgmt.contains('aided');
        final isSc = caste.contains('SC');

        if (isSc) {
          if (isAided) {
            boysAidedSc[cIndex] += bCount;
            girlsAidedSc[cIndex] += gCount;
          } else {
            boysGovtSc[cIndex] += bCount;
            girlsGovtSc[cIndex] += gCount;
          }
        } else {
          if (isAided) {
            boysAidedOebc[cIndex] += bCount;
            girlsAidedOebc[cIndex] += gCount;
          } else {
            boysGovtOebc[cIndex] += bCount;
            girlsGovtOebc[cIndex] += gCount;
          }
        }
      }

      final setsSuffix = '$uniformSetCount nos';
      final studentYearLabel = isActual ? ayName : prevAyName;

      // 1. BOYS (OEBC)
      final totalBoysOebc = List<int>.generate(
        14,
        (i) => boysGovtOebc[i] + boysAidedOebc[i],
      );
      final shirtMetersBoysOebc = List<double>.generate(
        14,
        (i) => totalBoysOebc[i] * shirtBoysMeters[i],
      );
      final pantMetersBoysOebc = List<double>.generate(
        14,
        (i) => totalBoysOebc[i] * pantBoysMeters[i],
      );

      final boysOebcRows = [
        makeRow('Govt. Schools $studentYearLabel', boysGovtOebc),
        makeRow('Aided Schools $studentYearLabel', boysAidedOebc),
        makeRow('Total Beneficiaries', totalBoysOebc, isSubtotal: true),
        makeRow('Shirt material for $setsSuffix', shirtMetersBoysOebc),
        makeRow('Pant material for $setsSuffix', pantMetersBoysOebc),
      ];

      // 2. GIRLS (OEBC)
      final totalGirlsOebc = List<int>.generate(
        14,
        (i) => girlsGovtOebc[i] + girlsAidedOebc[i],
      );
      final shirtMetersGirlsOebc = List<double>.generate(
        14,
        (i) => totalGirlsOebc[i] * shirtGirlsMeters[i],
      );
      final skirtMetersGirlsOebc = List<double>.generate(
        14,
        (i) => totalGirlsOebc[i] * skirtGirlsMeters[i],
      );
      final chudiMetersGirlsOebc = List<double>.generate(
        14,
        (i) => totalGirlsOebc[i] * chudiGirlsMeters[i],
      );
      final overcoatMetersGirlsOebc = List<double>.generate(
        14,
        (i) => totalGirlsOebc[i] * overcoatGirlsMeters[i],
      );

      final girlsOebcRows = [
        makeRow('Govt. Schools $studentYearLabel', girlsGovtOebc),
        makeRow('Aided Schools $studentYearLabel', girlsAidedOebc),
        makeRow('Total Beneficiaries', totalGirlsOebc, isSubtotal: true),
        makeRow('Shirt material for $setsSuffix', shirtMetersGirlsOebc),
        makeRow('Skirt for $setsSuffix', skirtMetersGirlsOebc),
        makeRow('Chudi pant for $setsSuffix', chudiMetersGirlsOebc),
        makeRow('Overcoat material for $setsSuffix', overcoatMetersGirlsOebc),
      ];

      // 3. BOYS (SC)
      final totalBoysSc = List<int>.generate(
        14,
        (i) => boysGovtSc[i] + boysAidedSc[i],
      );
      final shirtMetersBoysSc = List<double>.generate(
        14,
        (i) => totalBoysSc[i] * shirtBoysMeters[i],
      );
      final pantMetersBoysSc = List<double>.generate(
        14,
        (i) => totalBoysSc[i] * pantBoysMeters[i],
      );

      final boysScRows = [
        makeRow('Govt. Schools $studentYearLabel', boysGovtSc),
        makeRow('Aided Schools $studentYearLabel', boysAidedSc),
        makeRow('Total Beneficiaries', totalBoysSc, isSubtotal: true),
        makeRow('Shirt material for $setsSuffix', shirtMetersBoysSc),
        makeRow('Pant material for $setsSuffix', pantMetersBoysSc),
      ];

      // 4. Girls (SC)
      final totalGirlsSc = List<int>.generate(
        14,
        (i) => girlsGovtSc[i] + girlsAidedSc[i],
      );
      final shirtMetersGirlsSc = List<double>.generate(
        14,
        (i) => totalGirlsSc[i] * shirtGirlsMeters[i],
      );
      final skirtMetersGirlsSc = List<double>.generate(
        14,
        (i) => totalGirlsSc[i] * skirtGirlsMeters[i],
      );
      final chudiMetersGirlsSc = List<double>.generate(
        14,
        (i) => totalGirlsSc[i] * chudiGirlsMeters[i],
      );
      final overcoatMetersGirlsSc = List<double>.generate(
        14,
        (i) => totalGirlsSc[i] * overcoatGirlsMeters[i],
      );

      final girlsScRows = [
        makeRow('Govt. Schools $studentYearLabel', girlsGovtSc),
        makeRow('Aided Schools $studentYearLabel', girlsAidedSc),
        makeRow('Total Beneficiaries', totalGirlsSc, isSubtotal: true),
        makeRow('Shirt material for $setsSuffix', shirtMetersGirlsSc),
        makeRow('Skirt for $setsSuffix', skirtMetersGirlsSc),
        makeRow('Chudi pant for $setsSuffix', chudiMetersGirlsSc),
        makeRow('Overcoat material for $setsSuffix', overcoatMetersGirlsSc),
      ];

      // 5. Standard wise Student Strength
      final oebcTotalStrength = List<int>.generate(
        14,
        (i) => totalBoysOebc[i] + totalGirlsOebc[i],
      );
      final scTotalStrength = List<int>.generate(
        14,
        (i) => totalBoysSc[i] + totalGirlsSc[i],
      );
      final grandTotalStrength = List<int>.generate(
        14,
        (i) => oebcTotalStrength[i] + scTotalStrength[i],
      );

      final studentStrengthRows = <ClothMaterialRequirementRow>[
        makeRow('OEBC Student Strength', oebcTotalStrength),
        makeRow('SC Student Strength', scTotalStrength),
      ];

      final bufLabel = bufferPct % 1 == 0
          ? bufferPct.toInt().toString()
          : bufferPct.toStringAsFixed(1);
      if (bufferPct > 0) {
        final bufferStrength = List<int>.generate(14, (i) {
          final base = grandTotalStrength[i];
          return base > 0 ? (base * (bufferPct / 100.0)).round() : 0;
        });
        final totalWithBuffer = List<int>.generate(
          14,
          (i) => grandTotalStrength[i] + bufferStrength[i],
        );
        studentStrengthRows.add(
          makeRow('Buffer Allowance (+$bufLabel%)', bufferStrength),
        );
        studentStrengthRows.add(
          makeRow(
            'Grand Total (with Buffer)',
            totalWithBuffer,
            isGrandTotal: true,
          ),
        );
      } else {
        studentStrengthRows.add(
          makeRow('Grand Total', grandTotalStrength, isGrandTotal: true),
        );
      }

      // 6. Stock on Hand Reconciliation & Net Requirement
      final totalGrossClothMeters = List<double>.generate(
        14,
        (i) =>
            shirtMetersBoysOebc[i] +
            pantMetersBoysOebc[i] +
            shirtMetersGirlsOebc[i] +
            skirtMetersGirlsOebc[i] +
            chudiMetersGirlsOebc[i] +
            overcoatMetersGirlsOebc[i] +
            shirtMetersBoysSc[i] +
            pantMetersBoysSc[i] +
            shirtMetersGirlsSc[i] +
            skirtMetersGirlsSc[i] +
            chudiMetersGirlsSc[i] +
            overcoatMetersGirlsSc[i],
      );

      final List<double> finalTargetMetersList;
      final stockReconciliationRows = <ClothMaterialRequirementRow>[];

      if (bufferPct > 0) {
        final bufferClothMeters = List<double>.generate(14, (i) {
          final base = totalGrossClothMeters[i];
          return base > 0 ? (base * (bufferPct / 100.0)) : 0.0;
        });
        final grossWithBufferMeters = List<double>.generate(
          14,
          (i) => totalGrossClothMeters[i] + bufferClothMeters[i],
        );
        finalTargetMetersList = grossWithBufferMeters;

        stockReconciliationRows.add(
          makeRow(
            'Total Cloth Required (Without Buffer) [Mtrs]',
            totalGrossClothMeters,
            isSubtotal: true,
          ),
        );
        stockReconciliationRows.add(
          makeRow('Buffer Allowance (+$bufLabel%) [Mtrs]', bufferClothMeters),
        );
        stockReconciliationRows.add(
          makeRow(
            'Total Gross Requirement (With Buffer) [Mtrs]',
            grossWithBufferMeters,
            isSubtotal: true,
          ),
        );
      } else {
        finalTargetMetersList = totalGrossClothMeters;
        stockReconciliationRows.add(
          makeRow(
            'Total Cloth Required (Gross Mtrs)',
            totalGrossClothMeters,
            isSubtotal: true,
          ),
        );
      }

      final double regionTargetMeters = finalTargetMetersList.fold<double>(
        0.0,
        (sum, m) => sum + m,
      );

      // Central warehouse stock is the overall stock on hand for this region
      final regKey = regName.toLowerCase();
      final double centralStock = regionWarehouseUniformStock[regKey] ?? 0.0;
      final double regionStock = centralStock.clamp(
        0.0,
        regionTargetMeters,
      );

      // Apportion standard-wise
      final stockMetersList = List<double>.generate(14, (i) {
        return regionTargetMeters > 0
            ? (regionStock * (finalTargetMetersList[i] / regionTargetMeters))
            : 0.0;
      });

      final netMetersList = List<double>.generate(14, (i) {
        final net = finalTargetMetersList[i] - stockMetersList[i];
        return net < 0 ? 0.0 : net;
      });

      final netCostList = List<double>.generate(14, (i) {
        return netMetersList[i] * avgRate;
      });

      stockReconciliationRows.add(
        makeRow('Stock on Hand (Mtrs)', stockMetersList),
      );
      stockReconciliationRows.add(
        makeRow(
          'Net Fresh Procurement Required (Mtrs)',
          netMetersList,
          isGrandTotal: true,
          roundUpGrandTotal: true,
        ),
      );
      if (isActual) {
        stockReconciliationRows.add(
          makeRow(
            'Net Procurement Cost (Rs.)',
            netCostList,
            isGrandTotal: true,
          ),
        );
      }

      regionalMap[regName] = RegionalClothRequirementStatement(
        regionName: regName,
        academicYearName: ayName,
        previousAcademicYearName: prevAyName,
        boysOebcRows: boysOebcRows,
        girlsOebcRows: girlsOebcRows,
        boysScRows: boysScRows,
        girlsScRows: girlsScRows,
        studentStrengthRows: studentStrengthRows,
        stockReconciliationRows: stockReconciliationRows,
      );
    }

    return ClothMaterialRequirementReportResult(
      academicYearId: academicYearId,
      academicYearName: ayName,
      previousAcademicYearName: prevAyName,
      bufferPct: bufferPct,
      regionalStatements: regionalMap,
    );
  }

  /// 10. Statutory Cloth Material Requirement & Cost Matrix (Exact Official Standard Format)
  Future<AnnexureReportData> generateStatutoryClothRequirementReportData(
    int academicYearId, {
    int uniformSetCount = 2,
    double bufferPct = 0.0,
    String? regionFilter,
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    final report = await generateOfficialClothMaterialRequirementReport(
      academicYearId,
      uniformSetCount: uniformSetCount,
      bufferPct: bufferPct,
      schoolTypeFilter: schoolTypeFilter,
      isActual: isActual,
    );

    final headers = [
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
      'LKG & UKG',
      'IX',
      'X',
      'XI',
      'XII',
      'Total',
      'Grand Total',
    ];

    final isCombined =
        regionFilter == null ||
        regionFilter.isEmpty ||
        regionFilter == 'All Regions' ||
        regionFilter.contains('Combined');

    final stmt = isCombined
        ? report.combinedStatement
        : (report.getStatement(regionFilter) ??
              report.regionalStatements[report.regionalStatements.keys
                  .firstWhere(
                    (k) => _isRegionMatch(k, regionFilter),
                    orElse: () => report.regionalStatements.keys.first,
                  )] ??
              report.combinedStatement);

    final List<AnnexureRowData> rows = [];

    void addSection(
      String sectionTitle,
      List<ClothMaterialRequirementRow> sRows,
    ) {
      rows.add(
        AnnexureRowData(['=== $sectionTitle ===', ...List.filled(16, '')]),
      );
      for (var r in sRows) {
        final isCountRow =
            r.label.toLowerCase().contains('school') ||
            r.label.toLowerCase().contains('beneficiar') ||
            r.label.toLowerCase().contains('strength') ||
            r.label.toLowerCase().contains('student');
        rows.add(AnnexureRowData(r.toFormattedCells(isMeters: !isCountRow)));
      }
    }

    addSection('BOYS (OEBC)', stmt.boysOebcRows);
    addSection('GIRLS (OEBC)', stmt.girlsOebcRows);
    addSection('BOYS (SC)', stmt.boysScRows);
    addSection('GIRLS (SC)', stmt.girlsScRows);
    addSection('Standard wise Student Strength', stmt.studentStrengthRows);
    if (stmt.stockReconciliationRows.isNotEmpty) {
      addSection(
        'Stock on Hand Reconciliation & Net Requirement',
        stmt.stockReconciliationRows,
      );
    }

    return AnnexureReportData(
      title: stmt.heading,
      code: 'STATUTORY_CLOTH_MATERIAL_REQUIREMENT',
      headers: headers,
      rows: rows,
    );
  }

  /// Generates the School-wise, Standard-wise, Caste-wise Mixed Cloth Material Requirement Report
  /// 100% dynamically driven from SQLite database (class_levels, uniform_items, uniform_configurations, caste_categories)
  Future<SchoolWiseClothRequirementReportResult>
  generateSchoolWiseClothRequirementReport(
    int academicYearId, {
    int uniformSetCount = 2,
    bool isActual = false,
    String? regionFilter,
    String? zoneFilter,
    String? schoolFilter,
    String? schoolTypeFilter,
  }) async {
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);

    // 1. Fetch Dynamic Class Levels from Database
    // Separate class 11 and class 11 (Acc) is ONLY for notebooks and textbooks, NOT for uniforms.
    // Build a class mapping that redirects any stream-specific class (e.g. 'Class 11 (Acc)') to base class ('Class 11').
    final clRows = await db.query('class_levels', orderBy: 'display_order ASC');

    int? class11Id;
    int? class12Id;
    for (var r in clRows) {
      final id = r['id'] as int;
      final name = (r['name'] as String? ?? '').trim();
      final lower = name.toLowerCase();
      if ((lower == 'class 11' ||
              lower == '11' ||
              lower == 'xi' ||
              (lower.contains('11') && !lower.contains('acc'))) &&
          !lower.contains('acc')) {
        class11Id ??= id;
      } else if ((lower == 'class 12' ||
              lower == '12' ||
              lower == 'xii' ||
              (lower.contains('12') && !lower.contains('acc'))) &&
          !lower.contains('acc')) {
        class12Id ??= id;
      }
    }

    final Map<int, int> classIdToUniformClassId = {};
    final List<DynamicClassLevel> classLevels = [];

    for (var r in clRows) {
      final id = r['id'] as int;
      final name = (r['name'] as String? ?? '').trim();
      final lower = name.toLowerCase();
      final displayOrder = (r['display_order'] as num?)?.toInt() ?? 0;

      if (lower.contains('acc')) {
        // Redirect stream-specific Acc classes to base Class 11 / Class 12
        if (lower.contains('11') || lower.contains('xi')) {
          classIdToUniformClassId[id] = class11Id ?? id;
        } else if (lower.contains('12') || lower.contains('xii')) {
          classIdToUniformClassId[id] = class12Id ?? id;
        } else {
          classIdToUniformClassId[id] = id;
        }
        // Exclude stream-specific Acc classes from uniform report tables
        continue;
      }

      classIdToUniformClassId[id] = id;
      classLevels.add(
        DynamicClassLevel(id: id, name: name, displayOrder: displayOrder),
      );
    }

    // Sort classes in natural pedagogical order: LKG (0), UKG (1), Class 1 (2)... Class 12 (13)
    classLevels.sort((a, b) {
      final idxA = _resolveClassIndex(a.name) ?? a.displayOrder;
      final idxB = _resolveClassIndex(b.name) ?? b.displayOrder;
      return idxA.compareTo(idxB);
    });

    // 2. Fetch Dynamic Uniform Items (Garments) from Database
    final itemRows = await db.query('uniform_items', orderBy: 'id ASC');
    final List<DynamicUniformItem> uniformItems = itemRows
        .map(
          (r) => DynamicUniformItem(
            id: r['id'] as int,
            name: (r['name'] as String? ?? '').trim(),
            code: (r['code'] as String? ?? '').trim(),
            ratePerMeter: (r['rate_per_meter'] as num?)?.toDouble() ?? 0.0,
            itemType: (r['item_type'] as String? ?? 'Garment').trim(),
          ),
        )
        .toList();

    // 3. Fetch Dynamic Caste Categories from Database (OEBC prioritized first, then SC)
    final casteRows = await db.query('caste_categories', orderBy: 'id ASC');
    final List<DynamicCasteCategory> casteCategories = casteRows
        .map(
          (r) => DynamicCasteCategory(
            id: r['id'] as int,
            name: (r['name'] as String? ?? '').trim(),
            code: (r['code'] as String? ?? '').trim(),
          ),
        )
        .toList();

    casteCategories.sort((a, b) {
      final aCode = a.code.toUpperCase();
      final bCode = b.code.toUpperCase();
      if (aCode.contains('OEBC') ||
          aCode.contains('BC') ||
          aCode.contains('OBC'))
        return -1;
      if (bCode.contains('OEBC') ||
          bCode.contains('BC') ||
          bCode.contains('OBC'))
        return 1;
      if (aCode.contains('SC')) return 1;
      if (bCode.contains('SC')) return -1;
      return a.id.compareTo(b.id);
    });

    // 4. Fetch Dynamic Uniform Configurations (Meters per Set per Class/Gender/Item)
    final configRows = await db.rawQuery('''
      SELECT class_level_id, UPPER(TRIM(gender)) as gender, uniform_item_id, meter
      FROM uniform_configurations
    ''');

    // Map: [classId][genderUpper][itemId] -> double meter per set
    final Map<int, Map<String, Map<int, double>>> meterScales = {};
    for (var r in configRows) {
      final rawClId = r['class_level_id'] as int;
      final clId = classIdToUniformClassId[rawClId] ?? rawClId;
      final g = (r['gender'] as String? ?? 'ALL').trim().toUpperCase();
      final itemId = r['uniform_item_id'] as int;
      final m = (r['meter'] as num?)?.toDouble() ?? 0.0;
      meterScales.putIfAbsent(clId, () => {});
      meterScales[clId]!.putIfAbsent(g, () => {});
      // Also populate Title Case ('Boys', 'Girls') so lookups in either casing succeed
      final gTitle = g == 'BOYS' ? 'Boys' : (g == 'GIRLS' ? 'Girls' : g);
      meterScales[clId]!.putIfAbsent(gTitle, () => {});

      if (m > 0 || meterScales[clId]![g]![itemId] == null) {
        meterScales[clId]![g]![itemId] = m;
        meterScales[clId]![gTitle]![itemId] = m;
      }
    }

    // Pure Dynamic Database Lookup - Strictly from uniform_configurations, ZERO hardcoded fallbacks
    double getMeterRate(int classId, String gender, int itemId) {
      final gUpper = gender.trim().toUpperCase();
      final byGenderUpper = meterScales[classId]?[gUpper]?[itemId];
      if (byGenderUpper != null && byGenderUpper > 0) return byGenderUpper;
      final byGender = meterScales[classId]?[gender]?[itemId];
      if (byGender != null && byGender > 0) return byGender;
      final byAll =
          meterScales[classId]?['ALL']?[itemId] ??
          meterScales[classId]?['All']?[itemId];
      if (byAll != null && byAll > 0) return byAll;
      return 0.0;
    }

    // 5. Fetch Schools with Zone & Zone Head details and School Benefit Settings
    String schoolSql = '''
      SELECT s.id as school_id, s.name as school_name, s.udise_code, s.management_type,
             z.id as zone_id, z.name as zone_name, z.head_name as zone_head_name, z.head_designation as zone_head_designation,
             r.name as region_name,
             COALESCE(sbs.uniform_enabled, 1) as uniform_enabled,
             sbs.uniform_classes
      FROM schools s
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      WHERE 1=1
    ''';
    final List<dynamic> whereArgs = [];
    if (regionFilter != null &&
        regionFilter.isNotEmpty &&
        regionFilter != 'All Regions') {
      schoolSql += ' AND UPPER(TRIM(r.name)) = UPPER(TRIM(?))';
      whereArgs.add(regionFilter);
    }
    if (zoneFilter != null &&
        zoneFilter.isNotEmpty &&
        zoneFilter != 'All Zones') {
      schoolSql += ' AND UPPER(TRIM(z.name)) = UPPER(TRIM(?))';
      whereArgs.add(zoneFilter);
    }
    if (schoolFilter != null &&
        schoolFilter.isNotEmpty &&
        schoolFilter != 'All Schools') {
      schoolSql += ' AND UPPER(TRIM(s.name)) = UPPER(TRIM(?))';
      whereArgs.add(schoolFilter);
    }
    if (schoolTypeFilter != null &&
        schoolTypeFilter.isNotEmpty &&
        schoolTypeFilter != 'All School Types') {
      schoolSql +=
          ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }
    schoolSql += ' ORDER BY z.id ASC, s.udise_code ASC, s.name ASC';

    final schoolRows = await db.rawQuery(schoolSql, whereArgs);

    // 6. Fetch Student Counts grouped by school, class_level_id, and caste_category_id
    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual
        ? 'actual_caste_student_counts'
        : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    final censusSql =
        '''
      SELECT sc.school_id, sc.class_level_id, csc.caste_category_id,
             SUM(csc.boys_count) as boys, SUM(csc.girls_count) as girls
      FROM $cscTable csc
      JOIN $scTable sc ON csc.$cscFk = sc.id
      WHERE sc.academic_year_id = ?
      GROUP BY sc.school_id, sc.class_level_id, csc.caste_category_id
    ''';
    final censusRows = await db.rawQuery(censusSql, [academicYearId]);

    // Map: [school_id][caste_id][class_id] => {'boys': int, 'girls': int}
    // Automatically merges any stream-specific Class 11 (Acc) & Class 12 (Acc) student counts into Class 11 & Class 12
    final Map<int, Map<int, Map<int, Map<String, int>>>> countsMap = {};
    for (var r in censusRows) {
      final sId = r['school_id'] as int;
      final cId = r['caste_category_id'] as int;
      final rawClId = r['class_level_id'] as int;
      final clId = classIdToUniformClassId[rawClId] ?? rawClId;
      final b = (r['boys'] as num?)?.toInt() ?? 0;
      final g = (r['girls'] as num?)?.toInt() ?? 0;

      countsMap.putIfAbsent(sId, () => {});
      countsMap[sId]!.putIfAbsent(cId, () => {});
      final existing = countsMap[sId]![cId]![clId] ?? {'boys': 0, 'girls': 0};
      countsMap[sId]![cId]![clId] = {
        'boys': existing['boys']! + b,
        'girls': existing['girls']! + g,
      };
    }

    // 7. Aggregate data per School, Zone, and Overall
    final Map<int, List<DynamicSchoolClothRow>> zoneSchoolsMap = {};
    final Map<int, Map<String, String>> zoneMetaMap = {};

    final Map<int, Map<int, Map<String, Map<int, double>>>>
    overallClassItemMeters = {};
    final Map<int, Map<int, Map<String, int>>> overallClassStudentCounts = {};
    final Map<int, Map<int, double>> overallCasteItemTotals = {};
    final Map<int, Map<String, int>> overallCasteStudentTotals = {};
    final Map<int, double> overallGrandItemTotals = {
      for (var item in uniformItems) item.id: 0.0,
    };
    int overallTotalBoys = 0, overallTotalGirls = 0;

    for (var caste in casteCategories) {
      overallClassItemMeters[caste.id] = {
        for (var cl in classLevels)
          cl.id: {
            'Boys': {for (var item in uniformItems) item.id: 0.0},
            'Girls': {for (var item in uniformItems) item.id: 0.0},
          },
      };
      overallClassStudentCounts[caste.id] = {
        for (var cl in classLevels) cl.id: {'boys': 0, 'girls': 0},
      };
      overallCasteItemTotals[caste.id] = {
        for (var item in uniformItems) item.id: 0.0,
      };
      overallCasteStudentTotals[caste.id] = {'boys': 0, 'girls': 0, 'total': 0};
    }

    for (var sRow in schoolRows) {
      final sId = sRow['school_id'] as int;
      final sName = sRow['school_name'] as String? ?? '';
      final udise = sRow['udise_code'] as String? ?? '';
      final zId = sRow['zone_id'] as int;
      final zName = sRow['zone_name'] as String? ?? '';
      final zHead = sRow['zone_head_name'] as String? ?? '';
      final zDesig = sRow['zone_head_designation'] as String? ?? '';
      final rName = sRow['region_name'] as String? ?? '';
      final mgmt = sRow['management_type'] as String? ?? '';

      zoneMetaMap[zId] = {
        'name': zName,
        'head_name': zHead,
        'head_designation': zDesig,
        'region_name': rName,
      };

      // School level data structures
      final Map<int, Map<int, Map<String, int>>> sStudentCounts = {};
      final Map<int, Map<int, Map<String, Map<int, double>>>> sClassItemMeters =
          {};
      final Map<int, Map<int, double>> sCasteItemTotals = {};
      final Map<int, Map<String, int>> sCasteStudentTotals = {};
      final Map<int, double> sGrandItemTotals = {
        for (var item in uniformItems) item.id: 0.0,
      };
      int sTotalBoys = 0, sTotalGirls = 0;

      final uEnabled = (sRow['uniform_enabled'] as int? ?? 1) == 1;
      final uClassesStr = sRow['uniform_classes'] as String?;

      for (var caste in casteCategories) {
        sStudentCounts[caste.id] = {};
        sClassItemMeters[caste.id] = {};
        sCasteItemTotals[caste.id] = {
          for (var item in uniformItems) item.id: 0.0,
        };
        sCasteStudentTotals[caste.id] = {'boys': 0, 'girls': 0, 'total': 0};

        int cB = 0, cG = 0;

        for (var cl in classLevels) {
          final isEligible =
              uEnabled && _isClassEligibleForSchool(uClassesStr, cl.name);
          final data = countsMap[sId]?[caste.id]?[cl.id];
          final rawB = data?['boys'] ?? 0;
          final rawG = data?['girls'] ?? 0;
          final b = isEligible ? rawB : 0;
          final g = isEligible ? rawG : 0;
          sStudentCounts[caste.id]![cl.id] = {'boys': b, 'girls': g};
          cB += b;
          cG += g;

          overallClassStudentCounts[caste.id]![cl.id]!['boys'] =
              (overallClassStudentCounts[caste.id]![cl.id]!['boys'] ?? 0) + b;
          overallClassStudentCounts[caste.id]![cl.id]!['girls'] =
              (overallClassStudentCounts[caste.id]![cl.id]!['girls'] ?? 0) + g;

          sClassItemMeters[caste.id]![cl.id] = {'Boys': {}, 'Girls': {}};

          final clIdx = _resolveClassIndex(cl.name) ?? 2;
          final hasChudiConfig =
              clIdx >= 7 &&
              uniformItems.any(
                (it) =>
                    it.name.toLowerCase().contains('chudi') &&
                    getMeterRate(cl.id, 'Girls', it.id) > 0,
              );

          for (var item in uniformItems) {
            final bScale = isEligible
                ? getMeterRate(cl.id, 'Boys', item.id)
                : 0.0;
            var gScale = isEligible
                ? getMeterRate(cl.id, 'Girls', item.id)
                : 0.0;

            final lower = item.name.toLowerCase();
            final isBottom = lower.contains('pant') || lower.contains('skirt');
            final isChudi = lower.contains('chudi');

            // 6th to 12th Girls: ignore duplicate generic Pant/Skirt if Chudi Pant exists
            if (clIdx >= 7 && isBottom && !isChudi && hasChudiConfig) {
              gScale = 0.0;
            }

            final bM = b * bScale * uniformSetCount;
            final gM = g * gScale * uniformSetCount;

            sClassItemMeters[caste.id]![cl.id]!['Boys']![item.id] = bM;
            sClassItemMeters[caste.id]![cl.id]!['Girls']![item.id] = gM;

            sCasteItemTotals[caste.id]![item.id] =
                (sCasteItemTotals[caste.id]![item.id] ?? 0.0) + bM + gM;
            sGrandItemTotals[item.id] =
                (sGrandItemTotals[item.id] ?? 0.0) + bM + gM;

            // Overall accumulators
            overallClassItemMeters[caste.id]![cl.id]!['Boys']![item.id] =
                (overallClassItemMeters[caste.id]![cl.id]!['Boys']![item.id] ??
                    0.0) +
                bM;
            overallClassItemMeters[caste.id]![cl.id]!['Girls']![item.id] =
                (overallClassItemMeters[caste.id]![cl.id]!['Girls']![item.id] ??
                    0.0) +
                gM;
            overallCasteItemTotals[caste.id]![item.id] =
                (overallCasteItemTotals[caste.id]![item.id] ?? 0.0) + bM + gM;
            overallGrandItemTotals[item.id] =
                (overallGrandItemTotals[item.id] ?? 0.0) + bM + gM;
          }
        }

        sCasteStudentTotals[caste.id] = {
          'boys': cB,
          'girls': cG,
          'total': cB + cG,
        };
        sTotalBoys += cB;
        sTotalGirls += cG;

        overallCasteStudentTotals[caste.id]!['boys'] =
            (overallCasteStudentTotals[caste.id]!['boys'] ?? 0) + cB;
        overallCasteStudentTotals[caste.id]!['girls'] =
            (overallCasteStudentTotals[caste.id]!['girls'] ?? 0) + cG;
        overallCasteStudentTotals[caste.id]!['total'] =
            (overallCasteStudentTotals[caste.id]!['total'] ?? 0) + cB + cG;
      }

      overallTotalBoys += sTotalBoys;
      overallTotalGirls += sTotalGirls;

      final row = DynamicSchoolClothRow(
        schoolId: sId,
        schoolName: sName,
        udiseCode: udise,
        zoneId: zId,
        zoneName: zName,
        zoneHeadName: zHead,
        zoneHeadDesignation: zDesig,
        regionName: rName,
        managementType: mgmt,
        studentCounts: sStudentCounts,
        classItemMeters: sClassItemMeters,
        casteItemTotals: sCasteItemTotals,
        casteStudentTotals: sCasteStudentTotals,
        grandItemTotals: sGrandItemTotals,
        totalBoys: sTotalBoys,
        totalGirls: sTotalGirls,
      );

      zoneSchoolsMap.putIfAbsent(zId, () => []).add(row);
    }

    // 8. Group by Zone with Zone Subtotals
    final List<DynamicZoneClothGroup> zoneGroups = [];

    for (var entry in zoneSchoolsMap.entries) {
      final zId = entry.key;
      final schools = entry.value;
      final meta = zoneMetaMap[zId] ?? {};

      final Map<int, Map<int, Map<String, Map<int, double>>>> zClassItemMeters =
          {};
      final Map<int, Map<int, Map<String, int>>> zClassStudentCounts = {};
      final Map<int, Map<int, double>> zCasteItemTotals = {};
      final Map<int, Map<String, int>> zCasteStudentTotals = {};
      final Map<int, double> zGrandItemTotals = {
        for (var item in uniformItems) item.id: 0.0,
      };
      int zTotalBoys = 0, zTotalGirls = 0;

      for (var caste in casteCategories) {
        zClassItemMeters[caste.id] = {
          for (var cl in classLevels)
            cl.id: {
              'Boys': {for (var item in uniformItems) item.id: 0.0},
              'Girls': {for (var item in uniformItems) item.id: 0.0},
            },
        };
        zClassStudentCounts[caste.id] = {
          for (var cl in classLevels) cl.id: {'boys': 0, 'girls': 0},
        };
        zCasteItemTotals[caste.id] = {
          for (var item in uniformItems) item.id: 0.0,
        };
        zCasteStudentTotals[caste.id] = {'boys': 0, 'girls': 0, 'total': 0};
      }

      for (var s in schools) {
        zTotalBoys += s.totalBoys;
        zTotalGirls += s.totalGirls;

        for (var caste in casteCategories) {
          final cDemo = s.casteStudentTotals[caste.id]!;
          zCasteStudentTotals[caste.id]!['boys'] =
              (zCasteStudentTotals[caste.id]!['boys'] ?? 0) + cDemo['boys']!;
          zCasteStudentTotals[caste.id]!['girls'] =
              (zCasteStudentTotals[caste.id]!['girls'] ?? 0) + cDemo['girls']!;
          zCasteStudentTotals[caste.id]!['total'] =
              (zCasteStudentTotals[caste.id]!['total'] ?? 0) + cDemo['total']!;

          for (var cl in classLevels) {
            final sCounts = s.studentCounts[caste.id]?[cl.id];
            final sb = sCounts?['boys'] ?? 0;
            final sg = sCounts?['girls'] ?? 0;
            zClassStudentCounts[caste.id]![cl.id]!['boys'] =
                (zClassStudentCounts[caste.id]![cl.id]!['boys'] ?? 0) + sb;
            zClassStudentCounts[caste.id]![cl.id]!['girls'] =
                (zClassStudentCounts[caste.id]![cl.id]!['girls'] ?? 0) + sg;

            for (var item in uniformItems) {
              final bM =
                  s.classItemMeters[caste.id]?[cl.id]?['Boys']?[item.id] ?? 0.0;
              final gM =
                  s.classItemMeters[caste.id]?[cl.id]?['Girls']?[item.id] ??
                  0.0;

              zClassItemMeters[caste.id]![cl.id]!['Boys']![item.id] =
                  (zClassItemMeters[caste.id]![cl.id]!['Boys']![item.id] ??
                      0.0) +
                  bM;
              zClassItemMeters[caste.id]![cl.id]!['Girls']![item.id] =
                  (zClassItemMeters[caste.id]![cl.id]!['Girls']![item.id] ??
                      0.0) +
                  gM;

              zCasteItemTotals[caste.id]![item.id] =
                  (zCasteItemTotals[caste.id]![item.id] ?? 0.0) + bM + gM;
              zGrandItemTotals[item.id] =
                  (zGrandItemTotals[item.id] ?? 0.0) + bM + gM;
            }
          }
        }
      }

      zoneGroups.add(
        DynamicZoneClothGroup(
          zoneId: zId,
          zoneName: meta['name'] ?? 'Zone $zId',
          zoneHeadName: meta['head_name'] ?? '',
          zoneHeadDesignation: meta['head_designation'] ?? 'Inspecting Officer',
          regionName: meta['region_name'] ?? '',
          schools: schools,
          zoneClassItemMeters: zClassItemMeters,
          zoneClassStudentCounts: zClassStudentCounts,
          zoneCasteItemTotals: zCasteItemTotals,
          zoneCasteStudentTotals: zCasteStudentTotals,
          zoneGrandItemTotals: zGrandItemTotals,
          zoneTotalBoys: zTotalBoys,
          zoneTotalGirls: zTotalGirls,
        ),
      );
    }

    return SchoolWiseClothRequirementReportResult(
      academicYearId: academicYearId,
      academicYearName: ayName,
      uniformSetCount: uniformSetCount,
      isActual: isActual,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
      classLevels: classLevels,
      uniformItems: uniformItems,
      casteCategories: casteCategories,
      meterScales: meterScales,
      zoneGroups: zoneGroups,
      overallClassItemMeters: overallClassItemMeters,
      overallClassStudentCounts: overallClassStudentCounts,
      overallCasteItemTotals: overallCasteItemTotals,
      overallCasteStudentTotals: overallCasteStudentTotals,
      overallGrandItemTotals: overallGrandItemTotals,
      overallTotalBoys: overallTotalBoys,
      overallTotalGirls: overallTotalGirls,
    );
  }

  /// Official School-wise Standard-wise & Caste-wise Pieces Requirement Report Generator
  /// Supports: Samacheer Textbooks, NCERT Textbooks, and Notebooks
  /// Fully preserves Class 11 vs Class 11 (Acc) and Class 12 vs Class 12 (Acc)
  Future<SchoolWisePiecesRequirementReportResult>
  generateSchoolWisePiecesRequirementReport({
    required int academicYearId,
    required SchoolWisePiecesType reportType,
    String? regionFilter,
    String? zoneFilter,
    String? schoolFilter,
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    await _dbHelper.ensureSchoolBenefitSchemaPublic();
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);

    // 1. Fetch Caste Categories - prioritizing OEBC first, then SC
    final casteRows = await db.query('caste_categories');
    final casteCategories = casteRows
        .map(
          (r) => DynamicPieceCasteCategory(
            id: r['id'] as int,
            name: (r['name'] as String? ?? '').trim(),
            code: (r['code'] as String? ?? '').trim(),
          ),
        )
        .toList();

    casteCategories.sort((a, b) {
      final aCode = a.code.toUpperCase();
      final bCode = b.code.toUpperCase();
      if (aCode.contains('OEBC') ||
          aCode.contains('BC') ||
          aCode.contains('OBC'))
        return -1;
      if (bCode.contains('OEBC') ||
          bCode.contains('BC') ||
          bCode.contains('OBC'))
        return 1;
      if (aCode.contains('SC')) return 1;
      if (bCode.contains('SC')) return -1;
      return a.id.compareTo(b.id);
    });

    // 2. Fetch all Class Levels - Keeping Class 11, Class 11 (Acc), Class 12, Class 12 (Acc) distinct
    final classRows = await db.query(
      'class_levels',
      orderBy: 'display_order ASC',
    );
    final classLevels = classRows
        .map(
          (r) => DynamicPieceClassLevel(
            id: r['id'] as int,
            name: (r['name'] as String).trim(),
            displayOrder: (r['display_order'] as num?)?.toInt() ?? 0,
          ),
        )
        .toList();

    classLevels.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));

    int? c11Id;
    int? c12Id;
    for (var cl in classLevels) {
      final n = cl.name.toLowerCase().replaceAll(' ', '');
      if (n == 'class11' || n == 'xi' || n == 'std11') c11Id ??= cl.id;
      if (n == 'class12' || n == 'xii' || n == 'std12') c12Id ??= cl.id;
    }
    c11Id ??= 41;
    c12Id ??= 42;

    // 3. Fetch Scheme Items (individual Books or Notebooks) and compute pieces per class level
    final List<DynamicSchemeItem> schemeItems = [];
    final Map<int, int> piecesPerClass = {};

    if (reportType == SchoolWisePiecesType.samacheer ||
        reportType == SchoolWisePiecesType.ncert ||
        reportType == SchoolWisePiecesType.vocationalTextbook) {
      final isVocational = reportType == SchoolWisePiecesType.vocationalTextbook;
      final syl = reportType == SchoolWisePiecesType.samacheer
          ? 'SAMACHEER'
          : (reportType == SchoolWisePiecesType.ncert ? 'NCERT' : 'VOCATIONAL');

      // Ensure any vocational books have configurations matching their applicable classes
      if (isVocational) {
        try {
          final allCl = await db.query('class_levels');
          final Map<String, int> normNameToId = {
            for (var cl in allCl)
              (cl['name'] as String).replaceAll(' ', '').toLowerCase().trim(): cl['id'] as int,
          };

          final vocBooks = await db.rawQuery('''
            SELECT t.id, t.class_level_id, t.applicable_classes, t.is_elective
            FROM textbooks t
            WHERE (UPPER(t.syllabus) = 'VOCATIONAL' OR COALESCE(t.is_vocational, 0) = 1)
          ''');

          for (var tb in vocBooks) {
            final tbId = tb['id'] as int;
            final pClId = tb['class_level_id'] as int?;
            final appStr = tb['applicable_classes'] as String?;

            final existingConfigs = await db.query(
              'textbook_configurations',
              where: 'textbook_id = ?',
              whereArgs: [tbId],
            );

            final existingClassIds = {
              for (var ec in existingConfigs)
                if (ec['class_level_id'] != null)
                  (ec['class_level_id'] as num).toInt(),
            };

            final Set<int> targetClassIds = {};
            if (appStr != null && appStr.isNotEmpty) {
              for (var part in appStr.split(',')) {
                final norm = part.replaceAll(' ', '').toLowerCase().trim();
                if (normNameToId.containsKey(norm)) {
                  targetClassIds.add(normNameToId[norm]!);
                }
              }
            }
            if (targetClassIds.isEmpty && pClId != null && pClId > 0) {
              targetClassIds.add(pClId);
            }
            for (var cId in targetClassIds) {
              if (!existingClassIds.contains(cId)) {
                await db.insert('textbook_configurations', {
                  'class_level_id': cId,
                  'textbook_id': tbId,
                  'quantity_per_student': 1,
                });
              }
            }
          }
        } catch (_) {}
      }

      final itemRows = isVocational
          ? await db.rawQuery(
              '''
              SELECT t.id, t.code, t.name, t.subject, tc.class_level_id, cl.name as class_level_name,
                     COALESCE(tc.quantity_per_student, 1) as quantity_per_student,
                     COALESCE(t.is_elective, 0) as is_elective,
                     COALESCE(t.class_11_count, 0) as class_11_count,
                     COALESCE(t.class_11_acc_count, 0) as class_11_acc_count,
                     COALESCE(t.class_12_count, 0) as class_12_count,
                     COALESCE(t.class_12_acc_count, 0) as class_12_acc_count,
                     t.applicable_classes,
                     COALESCE(t.elective_regions, 'All Regions') as elective_regions,
                     t.elective_region_counts
              FROM textbook_configurations tc
              JOIN textbooks t ON tc.textbook_id = t.id
              JOIN class_levels cl ON tc.class_level_id = cl.id
              WHERE (UPPER(t.syllabus) = 'VOCATIONAL' OR COALESCE(t.is_vocational, 0) = 1)
              ORDER BY cl.display_order ASC, t.id ASC
            ''')
          : await db.rawQuery(
              '''
              SELECT t.id, t.code, t.name, t.subject, tc.class_level_id, cl.name as class_level_name,
                     COALESCE(tc.quantity_per_student, 1) as quantity_per_student,
                     COALESCE(t.is_elective, 0) as is_elective,
                     COALESCE(t.class_11_count, 0) as class_11_count,
                     COALESCE(t.class_11_acc_count, 0) as class_11_acc_count,
                     COALESCE(t.class_12_count, 0) as class_12_count,
                     COALESCE(t.class_12_acc_count, 0) as class_12_acc_count,
                     t.applicable_classes,
                     t.elective_regions,
                     t.elective_region_counts
              FROM textbook_configurations tc
              JOIN textbooks t ON tc.textbook_id = t.id
              JOIN class_levels cl ON tc.class_level_id = cl.id
              WHERE UPPER(t.syllabus) = ?
              ORDER BY cl.display_order ASC, t.id ASC
            ''',
              [syl],
            );

      for (var r in itemRows) {
        final it = DynamicSchemeItem(
          id: r['id'] as int,
          code: (r['code'] as String? ?? '').trim(),
          name: (r['name'] as String? ?? '').trim(),
          classLevelId: r['class_level_id'] as int,
          classLevelName: (r['class_level_name'] as String? ?? '').trim(),
          quantityPerStudent: (r['quantity_per_student'] as num?)?.toInt() ?? 1,
          subject: r['subject'] as String?,
          isElective: (r['is_elective'] as int? ?? 0) == 1,
          class11Count: (r['class_11_count'] as num? ?? 0).toInt(),
          class11AccCount: (r['class_11_acc_count'] as num? ?? 0).toInt(),
          class12Count: (r['class_12_count'] as num? ?? 0).toInt(),
          class12AccCount: (r['class_12_acc_count'] as num? ?? 0).toInt(),
          applicableClasses: r['applicable_classes'] as String?,
          electiveRegions: r['elective_regions'] as String?,
          electiveRegionCounts: r['elective_region_counts'] as String?,
        );
        schemeItems.add(it);
        piecesPerClass[it.classLevelId] =
            (piecesPerClass[it.classLevelId] ?? 0) + it.quantityPerStudent;
      }
    } else if (reportType == SchoolWisePiecesType.shoes ||
        reportType == SchoolWisePiecesType.bags ||
        reportType == SchoolWisePiecesType.shoesAndBags) {
      final isShoeOnly = reportType == SchoolWisePiecesType.shoes;
      final isBagOnly = reportType == SchoolWisePiecesType.bags;
      final targetClasses = classLevels.where((cl) {
        if (cl.id == 45 || cl.id == 46) return false;
        final idx = _resolveClassIndex(cl.name);
        return idx != null && idx >= 2 && idx <= 9; // Classes I to VIII
      }).toList();

      String itemTypeWhere;
      if (isShoeOnly) {
        itemTypeWhere = "LOWER(item_type) = 'shoe'";
      } else if (isBagOnly) {
        itemTypeWhere = "LOWER(item_type) = 'bag'";
      } else {
        itemTypeWhere = "LOWER(item_type) IN ('shoe', 'bag')";
      }

      final dbItems = await db.rawQuery('''
        SELECT id, code, name, unit, item_type 
        FROM uniform_items 
        WHERE $itemTypeWhere 
        ORDER BY CASE WHEN LOWER(item_type) = 'shoe' THEN 1 ELSE 2 END, id ASC
      ''');

      if (dbItems.isNotEmpty) {
        for (var row in dbItems) {
          final itemId = row['id'] as int;
          final iCode = (row['code'] as String? ?? '').trim();
          final iName = (row['name'] as String? ?? '').trim();
          final iUnit = (row['unit'] as String? ?? '').trim();
          final iType = (row['item_type'] as String? ?? '').toLowerCase();
          final isShoeItem = iType == 'shoe';

          final masterCode = iCode.isNotEmpty ? iCode : (isShoeItem ? 'SCH' : 'SCHL_BAG');
          final masterName = iName.isNotEmpty ? iName : (isShoeItem ? 'school_shoe' : 'bag');
          final masterUnit = iUnit.isNotEmpty ? iUnit : (isShoeItem ? 'Pairs' : 'Pieces');

          for (var cl in targetClasses) {
            final it = DynamicSchemeItem(
              id: (isShoeItem ? 1000 : 2000) * itemId + cl.id,
              code: '${masterCode}_${cl.name.toUpperCase().replaceAll(' ', '')}',
              name: '$masterName - ${cl.name} (1 $masterUnit)',
              classLevelId: cl.id,
              classLevelName: cl.name,
              quantityPerStudent: 1,
              subject: masterName,
              isElective: false,
              class11Count: 0,
              class11AccCount: 0,
              class12Count: 0,
              class12AccCount: 0,
            );
            schemeItems.add(it);
            piecesPerClass[it.classLevelId] = (piecesPerClass[it.classLevelId] ?? 0) + 1;
          }
        }
      } else {
        final typesToSeed = isShoeOnly ? ['shoe'] : (isBagOnly ? ['bag'] : ['shoe', 'bag']);
        for (var t in typesToSeed) {
          final isShoeItem = t == 'shoe';
          final masterCode = isShoeItem ? 'SCH' : 'SCHL_BAG';
          final masterName = isShoeItem ? 'school_shoe' : 'bag';
          final masterUnit = isShoeItem ? 'Pairs' : 'Pieces';
          for (var cl in targetClasses) {
            final it = DynamicSchemeItem(
              id: (isShoeItem ? 1000 : 2000) + cl.id,
              code: '${masterCode}_${cl.name.toUpperCase().replaceAll(' ', '')}',
              name: '$masterName - ${cl.name} (1 $masterUnit)',
              classLevelId: cl.id,
              classLevelName: cl.name,
              quantityPerStudent: 1,
              subject: masterName,
              isElective: false,
              class11Count: 0,
              class11AccCount: 0,
              class12Count: 0,
              class12AccCount: 0,
            );
            schemeItems.add(it);
            piecesPerClass[it.classLevelId] = (piecesPerClass[it.classLevelId] ?? 0) + 1;
          }
        }
      }
    } else {
      // Self-heal notebook_configurations if any notebook items lack configurations
      try {
        final missingRows = await db.rawQuery('''
          SELECT ni.id, ni.class_level_id, ni.applicable_classes, ni.is_elective,
                 ni.class_11_count, ni.class_11_acc_count, ni.class_12_count, ni.class_12_acc_count
          FROM notebook_items ni
          WHERE ni.id NOT IN (SELECT DISTINCT notebook_item_id FROM notebook_configurations)
        ''');

        if (missingRows.isNotEmpty) {
          final allCl = await db.query('class_levels');
          final Map<String, int> nameToId = {
            for (var cl in allCl)
              (cl['name'] as String).toLowerCase().trim(): cl['id'] as int,
          };

          for (var nb in missingRows) {
            final nbId = nb['id'] as int;
            final pClId = nb['class_level_id'] as int?;
            final appStr = nb['applicable_classes'] as String?;
            final isElec = (nb['is_elective'] as int? ?? 0) == 1;

            final Set<int> targetClassIds = {};
            if (appStr != null && appStr.isNotEmpty) {
              for (var part in appStr.split(',')) {
                final trimmed = part.trim().toLowerCase();
                if (nameToId.containsKey(trimmed)) {
                  targetClassIds.add(nameToId[trimmed]!);
                }
              }
            }

            if (isElec) {
              final c11 = (nb['class_11_count'] as num? ?? 0).toInt();
              final c11Acc = (nb['class_11_acc_count'] as num? ?? 0).toInt();
              final c12 = (nb['class_12_count'] as num? ?? 0).toInt();
              final c12Acc = (nb['class_12_acc_count'] as num? ?? 0).toInt();

              if (c11 > 0 && nameToId.containsKey('class 11'))
                targetClassIds.add(nameToId['class 11']!);
              if (c12 > 0 && nameToId.containsKey('class 12'))
                targetClassIds.add(nameToId['class 12']!);

              if (targetClassIds.isEmpty) {
                if (nameToId.containsKey('class 11'))
                  targetClassIds.add(nameToId['class 11']!);
                if (nameToId.containsKey('class 12'))
                  targetClassIds.add(nameToId['class 12']!);
              }
            }

            if (targetClassIds.isEmpty && pClId != null && pClId > 0) {
              targetClassIds.add(pClId);
            }

            for (var cId in targetClassIds) {
              await db.insert('notebook_configurations', {
                'class_level_id': cId,
                'notebook_item_id': nbId,
                'quantity_per_student': 1,
              });
            }
          }
        }
      } catch (_) {}

      // Notebooks - strictly from notebook_configurations joined with notebook_items
      String nbWhere = '';
      if (reportType == SchoolWisePiecesType.cursiveNotebook) {
        nbWhere = "WHERE UPPER(TRIM(ni.type)) = 'CURSIVE'";
      } else if (reportType == SchoolWisePiecesType.exerciseNotebook) {
        nbWhere = "WHERE UPPER(TRIM(ni.type)) = 'EXERCISE' AND (nc.class_level_id NOT IN (45, 46) OR ni.code = 'E_ACC_ACCTS')";
      }

      final itemRows = await db.rawQuery('''
        SELECT ni.id, ni.code, ni.name, ni.type, nc.class_level_id, cl.name as class_level_name,
               COALESCE(nc.quantity_per_student, 1) as quantity_per_student,
               COALESCE(ni.is_elective, 0) as is_elective,
               COALESCE(ni.class_11_count, 0) as class_11_count,
               COALESCE(ni.class_11_acc_count, 0) as class_11_acc_count,
               COALESCE(ni.class_12_count, 0) as class_12_count,
               COALESCE(ni.class_12_acc_count, 0) as class_12_acc_count,
               ni.applicable_classes,
               ni.elective_regions,
               ni.elective_region_counts
        FROM notebook_configurations nc
        JOIN notebook_items ni ON nc.notebook_item_id = ni.id
        JOIN class_levels cl ON nc.class_level_id = cl.id
        $nbWhere
        ORDER BY cl.display_order ASC, ni.id ASC
      ''');

      for (var r in itemRows) {
        final code = (r['code'] as String? ?? '').trim();
        int effectiveClassLevelId = r['class_level_id'] as int;
        String effectiveClassLevelName = (r['class_level_name'] as String? ?? '').trim();
        if (code == 'E_ACC_ACCTS') {
          if (effectiveClassLevelId == 45) {
            effectiveClassLevelId = c11Id ?? 41;
            effectiveClassLevelName = 'Class 11';
          } else if (effectiveClassLevelId == 46) {
            effectiveClassLevelId = c12Id ?? 42;
            effectiveClassLevelName = 'Class 12';
          }
        }

        final it = DynamicSchemeItem(
          id: r['id'] as int,
          code: code,
          name: (r['name'] as String? ?? '').trim(),
          classLevelId: effectiveClassLevelId,
          classLevelName: effectiveClassLevelName,
          quantityPerStudent: code == 'E_ACC_ACCTS'
              ? 2
              : ((r['quantity_per_student'] as num?)?.toInt() ?? 1),
          type: r['type'] as String?,
          isElective: (r['is_elective'] as int? ?? 0) == 1,
          class11Count: (r['class_11_count'] as num? ?? 0).toInt(),
          class11AccCount: (r['class_11_acc_count'] as num? ?? 0).toInt(),
          class12Count: (r['class_12_count'] as num? ?? 0).toInt(),
          class12AccCount: (r['class_12_acc_count'] as num? ?? 0).toInt(),
          applicableClasses: r['applicable_classes'] as String?,
          electiveRegions: r['elective_regions'] as String?,
          electiveRegionCounts: r['elective_region_counts'] as String?,
        );
        schemeItems.add(it);
        piecesPerClass[it.classLevelId] =
            (piecesPerClass[it.classLevelId] ?? 0) + it.quantityPerStudent;
      }
    }

    // 4. Fetch Schools matching filters with School Benefit Settings
    String schoolSql = '''
      SELECT s.id, s.name, s.udise_code, s.zone_id, s.management_type,
             z.name as zone_name, z.head_name as zone_head_name,
             z.head_designation as zone_head_designation,
             r.name as region_name,
             sbs.ncert_enabled, sbs.ncert_classes,
             sbs.samacheer_enabled, sbs.samacheer_classes,
             sbs.cursive_notebook_enabled, sbs.cursive_notebook_classes,
             sbs.exercise_notebook_enabled, sbs.exercise_notebook_classes,
             sbs.uniform_enabled, sbs.uniform_classes
      FROM schools s
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      WHERE 1=1
    ''';
    List<dynamic> whereArgs = [];
    if (regionFilter != null &&
        regionFilter.isNotEmpty &&
        regionFilter != 'All Regions') {
      schoolSql += ' AND UPPER(TRIM(r.name)) = UPPER(TRIM(?))';
      whereArgs.add(regionFilter);
    }
    if (zoneFilter != null &&
        zoneFilter.isNotEmpty &&
        zoneFilter != 'All Zones') {
      schoolSql += ' AND UPPER(TRIM(z.name)) = UPPER(TRIM(?))';
      whereArgs.add(zoneFilter);
    }
    if (schoolFilter != null &&
        schoolFilter.isNotEmpty &&
        schoolFilter != 'All Schools') {
      schoolSql += ' AND UPPER(TRIM(s.name)) = UPPER(TRIM(?))';
      whereArgs.add(schoolFilter);
    }
    if (schoolTypeFilter != null &&
        schoolTypeFilter.isNotEmpty &&
        schoolTypeFilter != 'All School Types') {
      schoolSql +=
          ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }
    schoolSql += ' ORDER BY z.id ASC, s.udise_code ASC, s.name ASC';
    final schoolRows = await db.rawQuery(schoolSql, whereArgs);

    // 5. Fetch Student Counts grouped by school, class_level_id, and caste_category_id
    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual
        ? 'actual_caste_student_counts'
        : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    final censusSql =
        '''
      SELECT sc.school_id, sc.class_level_id, csc.caste_category_id,
             SUM(COALESCE(csc.boys_count, sc.boys_count, 0)) as boys,
             SUM(COALESCE(csc.girls_count, sc.girls_count, 0)) as girls
      FROM $cscTable csc
      JOIN $scTable sc ON csc.$cscFk = sc.id
      WHERE sc.academic_year_id = ?
      GROUP BY sc.school_id, sc.class_level_id, csc.caste_category_id
    ''';
    final censusRows = await db.rawQuery(censusSql, [academicYearId]);

    // Map: [school_id][caste_id][class_id] => student count
    final Map<int, Map<int, Map<int, int>>> countsMap = {};
    for (var r in censusRows) {
      final sId = r['school_id'] as int;
      final cId = r['caste_category_id'] as int;
      final clId = r['class_level_id'] as int;
      final b = (r['boys'] as num?)?.toInt() ?? 0;
      final g = (r['girls'] as num?)?.toInt() ?? 0;
      final tot = b + g;

      countsMap.putIfAbsent(sId, () => {});
      countsMap[sId]!.putIfAbsent(cId, () => {});
      countsMap[sId]![cId]![clId] = (countsMap[sId]![cId]![clId] ?? 0) + tot;
    }

    // 6. Aggregate data per School, Zone, and Overall
    final Map<int, List<DynamicSchoolPieceRow>> zoneSchoolsMap = {};
    final Map<int, Map<String, String>> zoneMetaMap = {};

    final Map<int, Map<int, int>> overallClassPieces = {
      for (var c in casteCategories)
        c.id: {for (var cl in classLevels) cl.id: 0},
    };
    final Map<int, Map<dynamic, int>> overallItemPieces = {
      for (var c in casteCategories)
        c.id: {
          for (var it in schemeItems) it.id: 0,
          for (var it in schemeItems) '${it.id}_${it.classLevelId}': 0,
          for (var it in schemeItems) '${it.id}_${it.classLevelId}_gen': 0,
          for (var it in schemeItems) '${it.id}_${it.classLevelId}_acc': 0,
        },
    };
    final Map<int, Map<int, int>> overallClassStudents = {
      for (var c in casteCategories)
        c.id: {for (var cl in classLevels) cl.id: 0},
    };
    final Map<int, int> overallCasteTotalPieces = {
      for (var c in casteCategories) c.id: 0,
    };
    final Map<int, int> overallCasteTotalStudents = {
      for (var c in casteCategories) c.id: 0,
    };
    final Map<int, int> overallClassGrandPieces = {
      for (var cl in classLevels) cl.id: 0,
    };
    int totalSchools = 0;
    int totalBeneficiaries = 0;
    int totalPieces = 0;

    final Map<int, Map<int, Map<String, int>>> vocationalSchoolItemDist = {};
    if (reportType == SchoolWisePiecesType.vocationalTextbook) {
      try {
        final vDistRows = await db.rawQuery('''
          SELECT td.school_id, td.textbook_id, td.sc_beneficiaries, td.oebc_beneficiaries, td.distributed_quantity
          FROM textbook_distributions td
          JOIN textbooks t ON td.textbook_id = t.id
          WHERE td.academic_year_id = ? AND (UPPER(t.syllabus) = 'VOCATIONAL' OR COALESCE(t.is_vocational, 0) = 1)
        ''', [academicYearId]);
        for (var vr in vDistRows) {
          final scId = vr['school_id'] as int;
          final tbId = vr['textbook_id'] as int;
          final scB = (vr['sc_beneficiaries'] as num? ?? 0).toInt();
          final oebcB = (vr['oebc_beneficiaries'] as num? ?? 0).toInt();
          final totB = (vr['distributed_quantity'] as num? ?? (scB + oebcB)).toInt();
          vocationalSchoolItemDist.putIfAbsent(scId, () => {})[tbId] = {
            'SC': scB,
            'OEBC': oebcB,
            'TOTAL': totB,
          };
        }
      } catch (_) {}
    }

    for (var sRow in schoolRows) {
      final sId = sRow['id'] as int;
      final sName = sRow['name'] as String;
      final udise = (sRow['udise_code'] as String? ?? '').trim();
      final zId = sRow['zone_id'] as int;
      final zName = sRow['zone_name'] as String? ?? '';
      final zHead = sRow['zone_head_name'] as String? ?? '';
      final zDesig = sRow['zone_head_designation'] as String? ?? '';
      final rName = sRow['region_name'] as String? ?? '';
      final mgmt = sRow['management_type'] as String? ?? '';

      zoneMetaMap[zId] = {
        'name': zName,
        'head_name': zHead,
        'head_designation': zDesig,
        'region_name': rName,
      };

      bool isSchoolEligibleForScheme = true;
      String? allowedClasses;
      if (reportType == SchoolWisePiecesType.ncert) {
        isSchoolEligibleForScheme = (sRow['ncert_enabled'] as int? ?? 1) == 1;
        allowedClasses = sRow['ncert_classes'] as String?;
      } else if (reportType == SchoolWisePiecesType.samacheer) {
        isSchoolEligibleForScheme =
            (sRow['samacheer_enabled'] as int? ?? 1) == 1;
        allowedClasses = sRow['samacheer_classes'] as String?;
      } else if (reportType == SchoolWisePiecesType.shoes ||
          reportType == SchoolWisePiecesType.bags ||
          reportType == SchoolWisePiecesType.shoesAndBags) {
        isSchoolEligibleForScheme =
            (sRow['uniform_enabled'] as int? ?? 1) == 1;
        allowedClasses = sRow['uniform_classes'] as String?;
      } else if (reportType == SchoolWisePiecesType.cursiveNotebook) {
        isSchoolEligibleForScheme =
            (sRow['cursive_notebook_enabled'] as int? ?? 1) == 1;
        allowedClasses = sRow['cursive_notebook_classes'] as String?;
      } else if (reportType == SchoolWisePiecesType.exerciseNotebook) {
        isSchoolEligibleForScheme =
            (sRow['exercise_notebook_enabled'] as int? ?? 1) == 1;
        allowedClasses = sRow['exercise_notebook_classes'] as String?;
      } else if (reportType == SchoolWisePiecesType.vocationalTextbook) {
        final ncertOn = (sRow['ncert_enabled'] as int? ?? 1) == 1;
        final samOn = (sRow['samacheer_enabled'] as int? ?? 1) == 1;
        isSchoolEligibleForScheme = ncertOn || samOn;
        final List<String> activeClasses = [];
        if (ncertOn && sRow['ncert_classes'] != null && (sRow['ncert_classes'] as String).trim().isNotEmpty) {
          activeClasses.add(sRow['ncert_classes'] as String);
        }
        if (samOn && sRow['samacheer_classes'] != null && (sRow['samacheer_classes'] as String).trim().isNotEmpty) {
          activeClasses.add(sRow['samacheer_classes'] as String);
        }
        allowedClasses = activeClasses.isNotEmpty ? activeClasses.join(',') : null;
      } else {
        isSchoolEligibleForScheme =
            ((sRow['cursive_notebook_enabled'] as int? ?? 1) == 1) ||
            ((sRow['exercise_notebook_enabled'] as int? ?? 1) == 1);
        allowedClasses =
            sRow['exercise_notebook_classes'] as String? ??
            sRow['cursive_notebook_classes'] as String?;
      }

      final Map<int, Map<int, int>> sStudentCounts = {};
      final Map<int, Map<int, int>> sClassPieces = {};
      final Map<int, Map<dynamic, int>> sItemPieces = {};
      final Map<int, int> sCasteTotalPieces = {
        for (var c in casteCategories) c.id: 0,
      };
      final Map<int, int> sCasteTotalStudents = {
        for (var c in casteCategories) c.id: 0,
      };
      final Map<int, int> sClassGrandPieces = {
        for (var cl in classLevels) cl.id: 0,
      };
      int sGrandTotalPieces = 0;
      int sGrandTotalStudents = 0;

      for (var caste in casteCategories) {
        sStudentCounts[caste.id] = {};
        sClassPieces[caste.id] = {};
        sItemPieces[caste.id] = {};

        for (var cl in classLevels) {
          final isShoeBag = reportType == SchoolWisePiecesType.shoes ||
              reportType == SchoolWisePiecesType.bags ||
              reportType == SchoolWisePiecesType.shoesAndBags;
          if (isShoeBag && (cl.id == 45 || cl.id == 46)) {
            sStudentCounts[caste.id]![cl.id] = 0;
            overallClassStudents[caste.id]![cl.id] =
                (overallClassStudents[caste.id]![cl.id] ?? 0);
            continue;
          }
          final isClEligible =
              isSchoolEligibleForScheme &&
              _isClassEligibleForSchool(allowedClasses, cl.name);
          final rawSt = countsMap[sId]?[caste.id]?[cl.id] ?? 0;
          final st = isClEligible ? rawSt : 0;
          sStudentCounts[caste.id]![cl.id] = st;
          sCasteTotalStudents[caste.id] =
              (sCasteTotalStudents[caste.id] ?? 0) + st;
          sGrandTotalStudents += st;

          overallClassStudents[caste.id]![cl.id] =
              (overallClassStudents[caste.id]![cl.id] ?? 0) + st;
        }

        final n11 = countsMap[sId]?[caste.id]?[c11Id] ?? 0;
        final n12 = countsMap[sId]?[caste.id]?[c12Id] ?? 0;

        // Calculate pieces for each individual scheme item (book / notebook)
        for (var item in schemeItems) {
          final isClEligible =
              isSchoolEligibleForScheme &&
              _isClassEligibleForSchool(allowedClasses, item.classLevelName);
          final itemKey = '${item.id}_${item.classLevelId}';
          final itemKeyGen = '${item.id}_${item.classLevelId}_gen';
          final itemKeyAcc = '${item.id}_${item.classLevelId}_acc';
          if (!isClEligible || !item.isRegionEligible(rName)) {
            sItemPieces[caste.id]![itemKey] = 0;
            sItemPieces[caste.id]![itemKeyGen] = 0;
            sItemPieces[caste.id]![itemKeyAcc] = 0;
            sItemPieces[caste.id]![item.id] =
                (sItemPieces[caste.id]![item.id] ?? 0);
            continue;
          }

          int assignedStudents = 0;
          int assignedGen = 0;
          int assignedAcc = 0;

          final isC11 =
              item.classLevelId == c11Id ||
              item.classLevelName.toLowerCase().contains('11');
          final isC12 =
              item.classLevelId == c12Id ||
              item.classLevelName.toLowerCase().contains('12');

          final regCounts = item.getRegionCounts(rName);
          final rC11 = regCounts['class_11'] ?? item.class11Count;
          final rC11Acc = regCounts['class_11_acc'] ?? item.class11AccCount;
          final rC12 = regCounts['class_12'] ?? item.class12Count;
          final rC12Acc = regCounts['class_12_acc'] ?? item.class12AccCount;

          if (isC11) {
            if (reportType == SchoolWisePiecesType.shoes ||
                reportType == SchoolWisePiecesType.bags ||
                reportType == SchoolWisePiecesType.shoesAndBags) {
              assignedStudents = n11;
              assignedGen = n11;
              assignedAcc = 0;
            } else if (n11 <= 0) {
              assignedStudents = 0;
              assignedGen = 0;
              assignedAcc = 0;
            } else if (rC11Acc > 0 && rC11 > 0) {
              final totCatalog = rC11 + rC11Acc;
              final int acc = (n11 * (rC11Acc / totCatalog)).round();
              assignedAcc = acc;
              assignedGen = n11 - acc;
              if (item.isAccountancy) {
                assignedStudents = assignedAcc;
              } else if (item.isElective) {
                assignedStudents = assignedGen;
              } else {
                assignedStudents = n11;
              }
            } else if (rC11Acc > 0 && rC11 == 0) {
              assignedAcc = n11;
              assignedGen = 0;
              assignedStudents = item.isAccountancy ? n11 : (item.isElective ? 0 : n11);
            } else {
              assignedGen = n11;
              assignedAcc = 0;
              assignedStudents = item.isAccountancy ? 0 : n11;
            }
          } else if (isC12) {
            if (reportType == SchoolWisePiecesType.shoes ||
                reportType == SchoolWisePiecesType.bags ||
                reportType == SchoolWisePiecesType.shoesAndBags) {
              assignedStudents = n12;
              assignedGen = n12;
              assignedAcc = 0;
            } else if (n12 <= 0) {
              assignedStudents = 0;
              assignedGen = 0;
              assignedAcc = 0;
            } else if (rC12Acc > 0 && rC12 > 0) {
              final totCatalog = rC12 + rC12Acc;
              final int acc = (n12 * (rC12Acc / totCatalog)).round();
              assignedAcc = acc;
              assignedGen = n12 - acc;
              if (item.isAccountancy) {
                assignedStudents = assignedAcc;
              } else if (item.isElective) {
                assignedStudents = assignedGen;
              } else {
                assignedStudents = n12;
              }
            } else if (rC12Acc > 0 && rC12 == 0) {
              assignedAcc = n12;
              assignedGen = 0;
              assignedStudents = item.isAccountancy ? n12 : (item.isElective ? 0 : n12);
            } else {
              assignedGen = n12;
              assignedAcc = 0;
              assignedStudents = item.isAccountancy ? 0 : n12;
            }
          } else {
            assignedStudents =
                countsMap[sId]?[caste.id]?[item.classLevelId] ?? 0;
            assignedGen = assignedStudents;
            assignedAcc = 0;
          }

          final pcs = assignedStudents * item.quantityPerStudent;
          final pcsGen = assignedGen * item.quantityPerStudent;
          final pcsAcc = assignedAcc * item.quantityPerStudent;

          sItemPieces[caste.id]![itemKey] = pcs;
          sItemPieces[caste.id]![itemKeyGen] = pcsGen;
          sItemPieces[caste.id]![itemKeyAcc] = pcsAcc;
          sItemPieces[caste.id]![item.id] =
              (sItemPieces[caste.id]![item.id] ?? 0) + pcs;
          sClassPieces[caste.id]![item.classLevelId] =
              (sClassPieces[caste.id]![item.classLevelId] ?? 0) + pcs;
          sCasteTotalPieces[caste.id] =
              (sCasteTotalPieces[caste.id] ?? 0) + pcs;
          sClassGrandPieces[item.classLevelId] =
              (sClassGrandPieces[item.classLevelId] ?? 0) + pcs;
          sGrandTotalPieces += pcs;

          overallItemPieces[caste.id]![itemKey] =
              (overallItemPieces[caste.id]![itemKey] ?? 0) + pcs;
          overallItemPieces[caste.id]![itemKeyGen] =
              (overallItemPieces[caste.id]![itemKeyGen] ?? 0) + pcsGen;
          overallItemPieces[caste.id]![itemKeyAcc] =
              (overallItemPieces[caste.id]![itemKeyAcc] ?? 0) + pcsAcc;
          overallItemPieces[caste.id]![item.id] =
              (overallItemPieces[caste.id]![item.id] ?? 0) + pcs;
          overallClassPieces[caste.id]![item.classLevelId] =
              (overallClassPieces[caste.id]![item.classLevelId] ?? 0) + pcs;
          overallClassGrandPieces[item.classLevelId] =
              (overallClassGrandPieces[item.classLevelId] ?? 0) + pcs;
        }

        overallCasteTotalPieces[caste.id] =
            (overallCasteTotalPieces[caste.id] ?? 0) +
            sCasteTotalPieces[caste.id]!;
        overallCasteTotalStudents[caste.id] =
            (overallCasteTotalStudents[caste.id] ?? 0) +
            sCasteTotalStudents[caste.id]!;
      }

      totalSchools++;
      totalBeneficiaries += sGrandTotalStudents;
      totalPieces += sGrandTotalPieces;

      final row = DynamicSchoolPieceRow(
        schoolId: sId,
        schoolName: sName,
        udiseCode: udise,
        zoneId: zId,
        zoneName: zName,
        zoneHeadName: zHead,
        zoneHeadDesignation: zDesig,
        regionName: rName,
        managementType: mgmt,
        studentCounts: sStudentCounts,
        classPieces: sClassPieces,
        itemPieces: sItemPieces,
        casteTotalPieces: sCasteTotalPieces,
        casteTotalStudents: sCasteTotalStudents,
        classGrandPieces: sClassGrandPieces,
        grandTotalPieces: sGrandTotalPieces,
        grandTotalStudents: sGrandTotalStudents,
      );

      zoneSchoolsMap.putIfAbsent(zId, () => []).add(row);
    }

    final List<DynamicZonePieceGroup> zoneGroups = [];
    for (var entry in zoneSchoolsMap.entries) {
      final zId = entry.key;
      final schools = entry.value;
      final meta = zoneMetaMap[zId] ?? {};

      final Map<int, Map<int, int>> zClassPieces = {
        for (var c in casteCategories)
          c.id: {for (var cl in classLevels) cl.id: 0},
      };
      final Map<int, Map<dynamic, int>> zItemPieces = {
        for (var c in casteCategories)
          c.id: {
            for (var it in schemeItems) it.id: 0,
            for (var it in schemeItems) '${it.id}_${it.classLevelId}': 0,
            for (var it in schemeItems) '${it.id}_${it.classLevelId}_gen': 0,
            for (var it in schemeItems) '${it.id}_${it.classLevelId}_acc': 0,
          },
      };
      final Map<int, Map<int, int>> zClassStudents = {
        for (var c in casteCategories)
          c.id: {for (var cl in classLevels) cl.id: 0},
      };
      final Map<int, int> zCasteTotalPieces = {
        for (var c in casteCategories) c.id: 0,
      };
      final Map<int, int> zCasteTotalStudents = {
        for (var c in casteCategories) c.id: 0,
      };
      final Map<int, int> zClassGrandPieces = {
        for (var cl in classLevels) cl.id: 0,
      };
      int zGrandTotalPieces = 0;
      int zGrandTotalStudents = 0;

      for (var s in schools) {
        zGrandTotalPieces += s.grandTotalPieces;
        zGrandTotalStudents += s.grandTotalStudents;

        for (var c in casteCategories) {
          zCasteTotalPieces[c.id] =
              (zCasteTotalPieces[c.id] ?? 0) + (s.casteTotalPieces[c.id] ?? 0);
          zCasteTotalStudents[c.id] =
              (zCasteTotalStudents[c.id] ?? 0) +
              (s.casteTotalStudents[c.id] ?? 0);

          for (var cl in classLevels) {
            zClassPieces[c.id]![cl.id] =
                (zClassPieces[c.id]![cl.id] ?? 0) +
                (s.classPieces[c.id]?[cl.id] ?? 0);
            zClassStudents[c.id]![cl.id] =
                (zClassStudents[c.id]![cl.id] ?? 0) +
                (s.studentCounts[c.id]?[cl.id] ?? 0);
            zClassGrandPieces[cl.id] =
                (zClassGrandPieces[cl.id] ?? 0) +
                (s.classPieces[c.id]?[cl.id] ?? 0);
          }

          for (var it in schemeItems) {
            final itKey = '${it.id}_${it.classLevelId}';
            final itKeyGen = '${it.id}_${it.classLevelId}_gen';
            final itKeyAcc = '${it.id}_${it.classLevelId}_acc';
            zItemPieces[c.id]![itKey] =
                (zItemPieces[c.id]![itKey] ?? 0) +
                (s.itemPieces[c.id]?[itKey] ?? 0);
            zItemPieces[c.id]![itKeyGen] =
                (zItemPieces[c.id]![itKeyGen] ?? 0) +
                (s.itemPieces[c.id]?[itKeyGen] ?? 0);
            zItemPieces[c.id]![itKeyAcc] =
                (zItemPieces[c.id]![itKeyAcc] ?? 0) +
                (s.itemPieces[c.id]?[itKeyAcc] ?? 0);
            zItemPieces[c.id]![it.id] =
                (zItemPieces[c.id]![it.id] ?? 0) +
                (s.itemPieces[c.id]?[it.id] ?? 0);
          }
        }
      }

      zoneGroups.add(
        DynamicZonePieceGroup(
          zoneId: zId,
          zoneName: meta['name'] ?? 'Zone $zId',
          zoneHeadName: meta['head_name'] ?? '',
          zoneHeadDesignation: meta['head_designation'] ?? 'Inspecting Officer',
          regionName:
              meta['region_name'] ??
              (schools.isNotEmpty ? schools.first.regionName : ''),
          schools: schools,
          zoneClassPieces: zClassPieces,
          zoneItemPieces: zItemPieces,
          zoneClassStudents: zClassStudents,
          zoneCasteTotalPieces: zCasteTotalPieces,
          zoneCasteTotalStudents: zCasteTotalStudents,
          zoneClassGrandPieces: zClassGrandPieces,
          zoneGrandTotalPieces: zGrandTotalPieces,
          zoneGrandTotalStudents: zGrandTotalStudents,
        ),
      );
    }

    String titlePrefix;
    switch (reportType) {
      case SchoolWisePiecesType.samacheer:
        titlePrefix =
            'ANNEXURE - SCHOOL-WISE, STANDARD-WISE & CASTE-WISE SAMACHEER TEXTBOOK REQUIREMENT (PIECES)';
        break;
      case SchoolWisePiecesType.ncert:
        titlePrefix =
            'ANNEXURE - SCHOOL-WISE, STANDARD-WISE & CASTE-WISE NCERT TEXTBOOK REQUIREMENT (PIECES)';
        break;
      case SchoolWisePiecesType.vocationalTextbook:
        titlePrefix =
            'ANNEXURE - VOCATIONAL TEXTBOOK REQUIREMENT (PIECES)';
        break;
      case SchoolWisePiecesType.cursiveNotebook:
        titlePrefix =
            'ANNEXURE - SCHOOL-WISE, STANDARD-WISE & CASTE-WISE CURSIVE NOTEBOOK REQUIREMENT (PIECES)';
        break;
      case SchoolWisePiecesType.exerciseNotebook:
        titlePrefix =
            'ANNEXURE - SCHOOL-WISE, STANDARD-WISE & CASTE-WISE EXERCISE NOTEBOOK REQUIREMENT (PIECES)';
        break;
      case SchoolWisePiecesType.notebook:
        titlePrefix =
            'ANNEXURE - SCHOOL-WISE, STANDARD-WISE & CASTE-WISE NOTEBOOK REQUIREMENT (PIECES)';
        break;
      case SchoolWisePiecesType.shoes:
        titlePrefix =
            'ANNEXURE - SCHOOL-WISE, STANDARD-WISE & CASTE-WISE SCHOOL SHOES REQUIREMENT (PAIRS)';
        break;
      case SchoolWisePiecesType.bags:
        titlePrefix =
            'ANNEXURE - SCHOOL-WISE, STANDARD-WISE & CASTE-WISE SCHOOL BAGS REQUIREMENT (PIECES)';
        break;
      case SchoolWisePiecesType.shoesAndBags:
        titlePrefix =
            'ANNEXURE - SCHOOL-WISE, STANDARD-WISE & CASTE-WISE SCHOOL SHOES & BAGS REQUIREMENT (PIECES)';
        break;
    }

    // Fetch regional godown stocks dynamically from directorate_godown_stocks in SQLite DB
    final Map<String, Map<int, double>> regionalGodownStocks = {};
    try {
      String schemeTypeStr = '';
      if (reportType == SchoolWisePiecesType.exerciseNotebook) {
        schemeTypeStr = 'EXERCISE_NOTEBOOK';
      } else if (reportType == SchoolWisePiecesType.cursiveNotebook) {
        schemeTypeStr = 'CURSIVE_NOTEBOOK';
      } else if (reportType == SchoolWisePiecesType.notebook) {
        schemeTypeStr = 'EXERCISE_NOTEBOOK';
      } else if (reportType == SchoolWisePiecesType.samacheer) {
        schemeTypeStr = 'SAMACHEER';
      } else if (reportType == SchoolWisePiecesType.ncert) {
        schemeTypeStr = 'NCERT';
      } else if (reportType == SchoolWisePiecesType.shoes ||
          reportType == SchoolWisePiecesType.bags ||
          reportType == SchoolWisePiecesType.shoesAndBags) {
        schemeTypeStr = 'SHOE_BAG';
      }

      if (schemeTypeStr.isNotEmpty) {
        final stockRows = await db.query(
          'directorate_godown_stocks',
          where: 'academic_year_id = ? AND UPPER(scheme_type) = ?',
          whereArgs: [academicYearId, schemeTypeStr],
        );
        for (var sr in stockRows) {
          final reg = (sr['region_name'] as String? ?? '').trim();
          final itemId = sr['item_id'] as int? ?? 0;
          final qty = (sr['total_available_qty'] as num? ?? sr['report_buffer_qty'] as num? ?? 0.0).toDouble();
          if (reg.isNotEmpty && itemId > 0) {
            regionalGodownStocks.putIfAbsent(reg, () => {})[itemId] = qty;
          }
        }
      }
    } catch (_) {}

    return SchoolWisePiecesRequirementReportResult(
      reportType: reportType,
      title: titlePrefix,
      academicYearName: ayName,
      academicYearId: academicYearId,
      isActual: isActual,
      classLevels: (reportType == SchoolWisePiecesType.shoes ||
              reportType == SchoolWisePiecesType.bags ||
              reportType == SchoolWisePiecesType.shoesAndBags)
          ? classLevels.where((cl) {
              if (cl.id == 45 || cl.id == 46) return false;
              final idx = _resolveClassIndex(cl.name);
              return idx != null && idx >= 2 && idx <= 9; // Classes I to VIII
            }).toList()
          : classLevels,
      casteCategories: casteCategories,
      schemeItems: schemeItems,
      zoneGroups: zoneGroups,
      overallClassPieces: overallClassPieces,
      overallItemPieces: overallItemPieces,
      overallClassStudents: overallClassStudents,
      overallCasteTotalPieces: overallCasteTotalPieces,
      overallCasteTotalStudents: overallCasteTotalStudents,
      overallClassGrandPieces: overallClassGrandPieces,
      piecesPerClass: piecesPerClass,
      regionalGodownStocks: regionalGodownStocks,
      totalSchools: totalSchools,
      totalBeneficiaries: totalBeneficiaries,
      totalPieces: totalPieces,
    );
  }

  /// Official Stitching Cost Statements Generator (Two Separate Statements for OEBC & SC)
  Future<StitchingCostReportResult> generateOfficialStitchingCostReport(
    int academicYearId, {
    int uniformSetCount = 2,
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);

    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];
    final double setsMultiplier = uniformSetCount / 2.0;

    // Dynamic tailoring rates lookup from tailoring_costs SQLite table
    final tcRows = await db.rawQuery('''
      SELECT tc.class_level_id, cl.name as class_name, tc.gender, tc.cost
      FROM tailoring_costs tc
      JOIN class_levels cl ON tc.class_level_id = cl.id
    ''');
    final Map<String, double> tcRates = {};
    for (var r in tcRows) {
      final cName = (r['class_name'] as String? ?? '').trim();
      final gender = (r['gender'] as String? ?? '').trim().toLowerCase();
      final cost = (r['cost'] as num?)?.toDouble() ?? 0.0;
      tcRates['$cName-$gender'] = cost; // 2 sets rate from tailoring_costs
    }

    double getTierRate(
      String gender,
      List<String> classNames, [
      double fallbackRate = 0.0,
    ]) {
      double baseRate = fallbackRate;
      for (var c in classNames) {
        final r = tcRates['$c-${gender.toLowerCase()}'];
        if (r != null && r > 0) {
          baseRate = r;
          break;
        }
      }
      return baseRate * setsMultiplier;
    }

    final tiersPrimary = [
      {
        'name': 'Boys (I to V)',
        'rate': getTierRate('Boys', [
          'Class 1',
          'Class 2',
          'Class 3',
          'Class 4',
          'Class 5',
          '1',
          '2',
          '3',
          '4',
          '5',
        ]),
        'gender': 'Boys',
        'group': '1to5',
      },
      {
        'name': 'Girls (I to V)',
        'rate': getTierRate('Girls', [
          'Class 1',
          'Class 2',
          'Class 3',
          'Class 4',
          'Class 5',
          '1',
          '2',
          '3',
          '4',
          '5',
        ]),
        'gender': 'Girls',
        'group': '1to5',
      },
      {
        'name': 'Boys (VI to VIII)',
        'rate': getTierRate('Boys', [
          'Class 6',
          'Class 7',
          'Class 8',
          '6',
          '7',
          '8',
        ]),
        'gender': 'Boys',
        'group': '6to8',
      },
      {
        'name': 'Girls (VI to VIII)',
        'rate': getTierRate('Girls', [
          'Class 6',
          'Class 7',
          'Class 8',
          '6',
          '7',
          '8',
        ]),
        'gender': 'Girls',
        'group': '6to8',
      },
    ];

    final tiersHigher = [
      {
        'name': 'Boys (LKG & UKG)',
        'rate': getTierRate('Boys', ['LKG', 'UKG']),
        'gender': 'Boys',
        'group': 'kg',
      },
      {
        'name': 'Girls (LKG & UKG)',
        'rate': getTierRate('Girls', ['LKG', 'UKG']),
        'gender': 'Girls',
        'group': 'kg',
      },
      {
        'name': 'Boys (IX to XII)',
        'rate': getTierRate('Boys', [
          'Class 9',
          'Class 10',
          'Class 11',
          'Class 12',
          '9',
          '10',
          '11',
          '12',
        ]),
        'gender': 'Boys',
        'group': '9to12',
      },
      {
        'name': 'Girls (IX to XII)',
        'rate': getTierRate('Girls', [
          'Class 9',
          'Class 10',
          'Class 11',
          'Class 12',
          '9',
          '10',
          '11',
          '12',
        ]),
        'gender': 'Girls',
        'group': '9to12',
      },
    ];

    final classLevels = await db.query('class_levels');
    final Map<int, String> classIdToName = {};
    for (var c in classLevels) {
      classIdToName[c['id'] as int] = c['name'].toString().trim();
    }

    bool isClassInTier(int classId, String tierName) {
      final cName = classIdToName[classId] ?? '';
      final idx = _resolveClassIndex(cName);
      if (idx == null) return false;

      if (tierName.contains('I to V')) {
        return idx >= 2 && idx <= 6; // Standards I to V
      } else if (tierName.contains('VI to VIII')) {
        return idx >= 7 && idx <= 9; // Standards VI to VIII
      } else if (tierName.contains('LKG & UKG')) {
        return idx == 0 || idx == 1; // LKG, UKG
      } else if (tierName.contains('IX to XII')) {
        return idx >= 10 && idx <= 13; // Standards IX to XII
      }
      return false;
    }

    // Load student beneficiaries dynamically from database
    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual
        ? 'actual_caste_student_counts'
        : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    String studentSql =
        '''
      SELECT 
        COALESCE(cc.code, 'OEBC') as caste_code,
        LOWER(r.name) as region_name,
        s.management_type,
        cl.id as class_level_id,
        cl.name as class_name,
        sbs.uniform_classes,
        SUM(COALESCE(csc.boys_count, sc.boys_count, 0)) as boys,
        SUM(COALESCE(csc.girls_count, sc.girls_count, 0)) as girls
      FROM $scTable sc
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      LEFT JOIN $cscTable csc ON csc.$cscFk = sc.id
      LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
      WHERE sc.academic_year_id = ?
        AND COALESCE(sbs.uniform_enabled, 1) = 1
    ''';
    final List<dynamic> studentArgs = [academicYearId];

    if (schoolTypeFilter != null &&
        schoolTypeFilter.isNotEmpty &&
        schoolTypeFilter != 'All School Types') {
      studentSql +=
          ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      studentArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      studentArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }

    studentSql +=
        ' GROUP BY cc.code, r.name, s.management_type, cl.id, cl.name, sbs.uniform_classes';
    final studentRows = await db.rawQuery(studentSql, studentArgs);

    StitchingCostStatementData buildStatement(String casteCategory) {
      final title =
          'Statement Showing details of expenditure towards Stitching charges to $casteCategory Students for the Academic Year $ayName';
      final List<StitchingStatementRowData> rows = [];

      StitchingStatementRowData processTier(Map<String, dynamic> t) {
        final tierName = t['name'] as String;
        final rate = t['rate'] as double;
        final gender = t['gender'] as String;

        final Map<String, int> regStudents = {
          'Puducherry': 0,
          'Karaikal': 0,
          'Mahe': 0,
          'Yanam': 0,
        };

        for (var regName in regions) {
          int count = 0;
          for (var row in studentRows) {
            final rName = row['region_name'] as String?;
            if (!_isRegionMatch(rName, regName)) continue;

            final uClasses = row['uniform_classes'] as String?;
            final cName = row['class_name'] as String? ?? '';
            if (!_isClassEligibleForSchool(uClasses, cName)) continue;

            final caste = (row['caste_code'] as String? ?? 'OEBC')
                .toUpperCase();
            final isSc = caste.contains('SC');
            if (casteCategory == 'SC' && !isSc) continue;
            if (casteCategory == 'OEBC' && isSc) continue;

            final classId = row['class_level_id'] as int;
            if (!isClassInTier(classId, tierName)) continue;

            final b = (row['boys'] as num?)?.toInt() ?? 0;
            final g = (row['girls'] as num?)?.toInt() ?? 0;
            count += (gender.toLowerCase() == 'boys' ? b : g);
          }
          regStudents[regName] = count;
        }

        final pStu = regStudents['Puducherry']!;
        final pCost = pStu * rate;
        final kStu = regStudents['Karaikal']!;
        final kCost = kStu * rate;
        final mStu = regStudents['Mahe']!;
        final mCost = mStu * rate;
        final yStu = regStudents['Yanam']!;
        final yCost = yStu * rate;
        final grandCost = pCost + kCost + mCost + yCost;

        return StitchingStatementRowData(
          item: tierName,
          rateForTwoSets: rate,
          puducherryStudents: pStu,
          puducherryCost: pCost,
          karaikalStudents: kStu,
          karaikalCost: kCost,
          maheStudents: mStu,
          maheCost: mCost,
          yanamStudents: yStu,
          yanamCost: yCost,
          grandTotalCost: grandCost,
        );
      }

      // Primary Classes
      rows.add(
        const StitchingStatementRowData(
          item: 'Primary Classes',
          isSectionHeader: true,
        ),
      );
      final primaryDataRows = tiersPrimary.map(processTier).toList();
      rows.addAll(primaryDataRows);

      final primaryTotal = StitchingStatementRowData(
        item: 'Total',
        isSubtotal: true,
        puducherryStudents: primaryDataRows.fold(
          0,
          (s, r) => s + r.puducherryStudents,
        ),
        puducherryCost: primaryDataRows.fold(
          0.0,
          (s, r) => s + r.puducherryCost,
        ),
        karaikalStudents: primaryDataRows.fold(
          0,
          (s, r) => s + r.karaikalStudents,
        ),
        karaikalCost: primaryDataRows.fold(0.0, (s, r) => s + r.karaikalCost),
        maheStudents: primaryDataRows.fold(0, (s, r) => s + r.maheStudents),
        maheCost: primaryDataRows.fold(0.0, (s, r) => s + r.maheCost),
        yanamStudents: primaryDataRows.fold(0, (s, r) => s + r.yanamStudents),
        yanamCost: primaryDataRows.fold(0.0, (s, r) => s + r.yanamCost),
        grandTotalCost: primaryDataRows.fold(
          0.0,
          (s, r) => s + r.grandTotalCost,
        ),
      );
      rows.add(primaryTotal);

      // Higher Classes
      rows.add(
        const StitchingStatementRowData(
          item: 'Higher Classes',
          isSectionHeader: true,
        ),
      );
      final higherDataRows = tiersHigher.map(processTier).toList();
      rows.addAll(higherDataRows);

      final higherTotal = StitchingStatementRowData(
        item: 'Total',
        isSubtotal: true,
        puducherryStudents: higherDataRows.fold(
          0,
          (s, r) => s + r.puducherryStudents,
        ),
        puducherryCost: higherDataRows.fold(
          0.0,
          (s, r) => s + r.puducherryCost,
        ),
        karaikalStudents: higherDataRows.fold(
          0,
          (s, r) => s + r.karaikalStudents,
        ),
        karaikalCost: higherDataRows.fold(0.0, (s, r) => s + r.karaikalCost),
        maheStudents: higherDataRows.fold(0, (s, r) => s + r.maheStudents),
        maheCost: higherDataRows.fold(0.0, (s, r) => s + r.maheCost),
        yanamStudents: higherDataRows.fold(0, (s, r) => s + r.yanamStudents),
        yanamCost: higherDataRows.fold(0.0, (s, r) => s + r.yanamCost),
        grandTotalCost: higherDataRows.fold(
          0.0,
          (s, r) => s + r.grandTotalCost,
        ),
      );
      rows.add(higherTotal);

      // Final Row
      final finalRow = StitchingStatementRowData(
        item: 'Total Stitching Charges',
        isGrandTotal: true,
        puducherryStudents:
            primaryTotal.puducherryStudents + higherTotal.puducherryStudents,
        puducherryCost:
            primaryTotal.puducherryCost + higherTotal.puducherryCost,
        karaikalStudents:
            primaryTotal.karaikalStudents + higherTotal.karaikalStudents,
        karaikalCost: primaryTotal.karaikalCost + higherTotal.karaikalCost,
        maheStudents: primaryTotal.maheStudents + higherTotal.maheStudents,
        maheCost: primaryTotal.maheCost + higherTotal.maheCost,
        yanamStudents: primaryTotal.yanamStudents + higherTotal.yanamStudents,
        yanamCost: primaryTotal.yanamCost + higherTotal.yanamCost,
        grandTotalCost:
            primaryTotal.grandTotalCost + higherTotal.grandTotalCost,
      );
      rows.add(finalRow);

      return StitchingCostStatementData(
        title: title,
        casteCategory: casteCategory,
        academicYearName: ayName,
        rows: rows,
      );
    }

    return StitchingCostReportResult(
      academicYearId: academicYearId,
      academicYearName: ayName,
      oebcStatement: buildStatement('OEBC'),
      scStatement: buildStatement('SC'),
    );
  }

  /// 11. Statutory Stitching Charges Sanction Report
  Future<AnnexureReportData> generateStatutoryStitchingChargesReportData(
    int academicYearId, {
    int uniformSetCount = 2,
    String? regionFilter,
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    final report = await generateOfficialStitchingCostReport(
      academicYearId,
      uniformSetCount: uniformSetCount,
      schoolTypeFilter: schoolTypeFilter,
      isActual: isActual,
    );

    final headers = [
      'Item',
      'Rate for $uniformSetCount sets',
      'Puducherry Students',
      'Puducherry Cost (Rs.)',
      'Karaikal Students',
      'Karaikal Cost (Rs.)',
      'Mahe Students',
      'Mahe Cost (Rs.)',
      'Yanam Students',
      'Yanam Cost (Rs.)',
      'Grand Total (Rs.)',
    ];

    final List<AnnexureRowData> rows = [];

    void appendStatement(StitchingCostStatementData stmt) {
      rows.add(
        AnnexureRowData(['=== ${stmt.title} ===', ...List.filled(10, '')]),
      );

      for (var r in stmt.rows) {
        if (r.isSectionHeader) {
          rows.add(
            AnnexureRowData(['--- ${r.item} ---', ...List.filled(10, '')]),
          );
        } else {
          rows.add(
            AnnexureRowData([
              r.item,
              r.isSubtotal || r.isGrandTotal
                  ? '—'
                  : r.rateForTwoSets.toStringAsFixed(0),
              r.puducherryStudents.toString(),
              r.puducherryCost.toStringAsFixed(0),
              r.karaikalStudents.toString(),
              r.karaikalCost.toStringAsFixed(0),
              r.maheStudents.toString(),
              r.maheCost.toStringAsFixed(0),
              r.yanamStudents.toString(),
              r.yanamCost.toStringAsFixed(0),
              r.grandTotalCost.toStringAsFixed(0),
            ]),
          );
        }
      }
    }

    appendStatement(report.oebcStatement);
    appendStatement(report.scStatement);

    return AnnexureReportData(
      title:
          'Statement Showing Details of Expenditure towards Stitching Charges to OEBC & SC Students for the Academic Year ${report.academicYearName}',
      code: 'STATUTORY_STITCHING_CHARGES_SANCTION',
      headers: headers,
      rows: rows,
    );
  }

  /// 12. Statutory Final Cloth Cost Report (Exact Official G.O. Layout from Beneficiaries Data)
  Future<AnnexureReportData> generateStatutoryClothCostReportData(
    int academicYearId, {
    int uniformSetCount = 2,
    String? regionFilter,
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);

    final headers = [
      'Item',
      'Rate per metre (Rs.)',
      'Puducherry Req (m)',
      'Puducherry Cost (Rs.)',
      'Karaikal Req (m)',
      'Karaikal Cost (Rs.)',
      'Mahe Req (m)',
      'Mahe Cost (Rs.)',
      'Yanam Req (m)',
      'Yanam Cost (Rs.)',
      'Total Requirement',
      'Total cost (Rs.)',
    ];

    final uniformItems = await db.query('uniform_items', orderBy: 'id ASC');
    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    final schoolClothRes = await generateSchoolWiseClothRequirementReport(
      academicYearId,
      uniformSetCount: uniformSetCount,
      isActual: isActual,
      regionFilter: regionFilter,
      schoolTypeFilter: schoolTypeFilter,
    );

    bool is1to8(String clName) {
      final norm = clName.toLowerCase().replaceAll('class', '').trim();
      final numVal = int.tryParse(norm);
      if (numVal != null) return numVal >= 1 && numVal <= 8;
      return [
        '1',
        '2',
        '3',
        '4',
        '5',
        '6',
        '7',
        '8',
        'i',
        'ii',
        'iii',
        'iv',
        'v',
        'vi',
        'vii',
        'viii'
      ].contains(norm);
    }

    // Map: [group: '1to8' or 'other'][regKey][itemId] -> double meters
    final Map<String, Map<String, Map<int, double>>> clothMetersMap = {
      '1to8': {
        for (var r in regions)
          r.toLowerCase(): {
            for (var it in uniformItems) (it['id'] as int): 0.0
          }
      },
      'other': {
        for (var r in regions)
          r.toLowerCase(): {
            for (var it in uniformItems) (it['id'] as int): 0.0
          }
      },
    };

    for (var zg in schoolClothRes.zoneGroups) {
      String regKey = 'puducherry';
      final rLower = zg.regionName.toLowerCase();
      if (rLower.contains('karaikal'))
        regKey = 'karaikal';
      else if (rLower.contains('mahe'))
        regKey = 'mahe';
      else if (rLower.contains('yanam'))
        regKey = 'yanam';

      for (var c in schoolClothRes.casteCategories) {
        for (var cl in schoolClothRes.classLevels) {
          final grp = is1to8(cl.name) ? '1to8' : 'other';
          final bMap = zg.zoneClassItemMeters[c.id]?[cl.id]?['Boys'] ?? {};
          final gMap = zg.zoneClassItemMeters[c.id]?[cl.id]?['Girls'] ?? {};
          for (var it in uniformItems) {
            final itId = it['id'] as int;
            final m = (bMap[itId] ?? 0.0) + (gMap[itId] ?? 0.0);
            clothMetersMap[grp]![regKey]![itId] =
                (clothMetersMap[grp]![regKey]![itId] ?? 0.0) + m;
          }
        }
      }
    }

    // Find garment items dynamically
    Map<String, dynamic>? findItem(List<String> keywords) {
      for (var u in uniformItems) {
        final code = (u['code'] as String? ?? '').toLowerCase();
        final name = (u['name'] as String? ?? '').toLowerCase();
        for (var kw in keywords) {
          if (code.contains(kw) || name.contains(kw)) return u;
        }
      }
      return uniformItems.isNotEmpty ? uniformItems.first : null;
    }

    final shirtItem = findItem(['shirt']);
    final pantItem = findItem(['bottom', 'pant/ skirt', 'skirt']);
    final chudiItem = findItem(['chudi', 'girls pant', 'girls_pant']);
    final overcoatItem = findItem(['overcoat']);

    List<String> buildClothRow({
      required String label,
      required Map<String, dynamic>? item,
      required String targetGroup,
    }) {
      final itemId = item?['id'] as int? ?? 0;
      final rate = (item?['rate_per_meter'] as num?)?.toDouble() ?? 0.0;

      final List<String> cells = [
        label,
        rate > 0 ? rate.toStringAsFixed(2) : '0.00',
      ];

      double grandTotalM = 0;
      double grandTotalC = 0;

      for (var regName in regions) {
        final regKey = regName.toLowerCase();
        final regMeters = clothMetersMap[targetGroup]?[regKey]?[itemId] ?? 0.0;
        final regCost = regMeters * rate;
        grandTotalM += regMeters;
        grandTotalC += regCost;

        cells.add(regMeters.toStringAsFixed(1));
        cells.add(regCost.toStringAsFixed(2));
      }

      cells.add(grandTotalM.toStringAsFixed(1));
      cells.add(grandTotalC.toStringAsFixed(2));
      return cells;
    }

    final List<AnnexureRowData> rows = [];

    void addSectionTotalRow(List<List<String>> sectionRows) {
      double pudM = 0,
          pudC = 0,
          karM = 0,
          karC = 0,
          mahM = 0,
          mahC = 0,
          yanM = 0,
          yanC = 0,
          totM = 0,
          totC = 0;
      for (var r in sectionRows) {
        pudM += double.tryParse(r[2]) ?? 0;
        pudC += double.tryParse(r[3]) ?? 0;
        karM += double.tryParse(r[4]) ?? 0;
        karC += double.tryParse(r[5]) ?? 0;
        mahM += double.tryParse(r[6]) ?? 0;
        mahC += double.tryParse(r[7]) ?? 0;
        yanM += double.tryParse(r[8]) ?? 0;
        yanC += double.tryParse(r[9]) ?? 0;
        totM += double.tryParse(r[10]) ?? 0;
        totC += double.tryParse(r[11]) ?? 0;
      }
      rows.add(
        AnnexureRowData([
          'Total',
          '—',
          pudM.toStringAsFixed(1),
          pudC.toStringAsFixed(2),
          karM.toStringAsFixed(1),
          karC.toStringAsFixed(2),
          mahM.toStringAsFixed(1),
          mahC.toStringAsFixed(2),
          yanM.toStringAsFixed(1),
          yanC.toStringAsFixed(2),
          totM.toStringAsFixed(1),
          totC.toStringAsFixed(2),
        ]),
      );
    }

    // ==========================================
    // TABLE 1: Standards I to VIII Students
    // ==========================================
    rows.add(
      AnnexureRowData([
        '=== REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF I TO VIII std STUDENTS ===',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
      ]),
    );

    final t1Rows = <List<String>>[];
    t1Rows.add(
      buildClothRow(
        label: 'Shirt Material for boys and Girls (I to VIII)',
        item: shirtItem,
        targetGroup: '1to8',
      ),
    );
    t1Rows.add(
      buildClothRow(
        label: 'Pant/Skirt Material for boys and Girls (I to VIII)',
        item: pantItem,
        targetGroup: '1to8',
      ),
    );
    t1Rows.add(
      buildClothRow(
        label: 'Chudi Pant for Girls (VI to VIII)',
        item: chudiItem,
        targetGroup: '1to8',
      ),
    );
    t1Rows.add(
      buildClothRow(
        label: 'Overcoat for girls (VI to VIII)',
        item: overcoatItem,
        targetGroup: '1to8',
      ),
    );

    for (var r in t1Rows) {
      rows.add(AnnexureRowData(r));
    }
    addSectionTotalRow(t1Rows);

    // ==========================================
    // TABLE 2: Standards LKG & UKG, IX to XII Students
    // ==========================================
    rows.add(
      AnnexureRowData([
        '=== REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF LKG & UKG ,IX to XII std STUDENTS FOR THE ACADEMIC YEAR $ayName ===',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
      ]),
    );

    final t2Rows = <List<String>>[];
    t2Rows.add(
      buildClothRow(
        label: 'Shirt Material for boys and Girls (LKG & UKG ,IX to XII std)',
        item: shirtItem,
        targetGroup: 'other',
      ),
    );
    t2Rows.add(
      buildClothRow(
        label:
            'Pant/Skirt Material for boys and Girls (LKG & UKG ,IX to XII std)',
        item: pantItem,
        targetGroup: 'other',
      ),
    );
    t2Rows.add(
      buildClothRow(
        label: 'Chudi Pant for Girls (IX to XII std)',
        item: chudiItem,
        targetGroup: 'other',
      ),
    );
    t2Rows.add(
      buildClothRow(
        label: 'Overcoat for girls (IX to XII std)',
        item: overcoatItem,
        targetGroup: 'other',
      ),
    );

    for (var r in t2Rows) {
      rows.add(AnnexureRowData(r));
    }
    addSectionTotalRow(t2Rows);

    // ==========================================
    // COMBINED GRAND TOTAL
    // ==========================================
    rows.add(
      AnnexureRowData([
        '=== COMBINED GRAND TOTAL OF ALL STANDARDS & CATEGORIES ===',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
        '',
      ]),
    );

    final allRows = [...t1Rows, ...t2Rows];
    double grandPudM = 0,
        grandPudC = 0,
        grandKarM = 0,
        grandKarC = 0,
        grandMahM = 0,
        grandMahC = 0,
        grandYanM = 0,
        grandYanC = 0,
        grandTotM = 0,
        grandTotC = 0;
    for (var r in allRows) {
      grandPudM += double.tryParse(r[2]) ?? 0;
      grandPudC += double.tryParse(r[3]) ?? 0;
      grandKarM += double.tryParse(r[4]) ?? 0;
      grandKarC += double.tryParse(r[5]) ?? 0;
      grandMahM += double.tryParse(r[6]) ?? 0;
      grandMahC += double.tryParse(r[7]) ?? 0;
      grandYanM += double.tryParse(r[8]) ?? 0;
      grandYanC += double.tryParse(r[9]) ?? 0;
      grandTotM += double.tryParse(r[10]) ?? 0;
      grandTotC += double.tryParse(r[11]) ?? 0;
    }

    rows.add(
      AnnexureRowData([
        'COMBINED GRAND TOTAL',
        '—',
        grandPudM.toStringAsFixed(1),
        grandPudC.toStringAsFixed(2),
        grandKarM.toStringAsFixed(1),
        grandKarC.toStringAsFixed(2),
        grandMahM.toStringAsFixed(1),
        grandMahC.toStringAsFixed(2),
        grandYanM.toStringAsFixed(1),
        grandYanC.toStringAsFixed(2),
        grandTotM.toStringAsFixed(1),
        grandTotC.toStringAsFixed(2),
      ]),
    );

    return AnnexureReportData(
      title:
          'Region-Wise Expenditure Sanction towards Supply of Uniform Materials for Academic Year $ayName',
      code: 'STATUTORY_CLOTH_COST_REPORT',
      headers: headers,
      rows: rows,
    );
  }

  /// Export Report Data to Excel file with location picker
  /// Export Report Data to Excel file with location picker & executive styling
  Future<String> exportReportToExcel(AnnexureReportData report) async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel[report.code];
    excel.delete('Sheet1');

    final isRegionalReport = report.code.contains('_REQUIREMENT_');
    final bool hasStdCol =
        report.headers.isNotEmpty && report.headers[0].toLowerCase() == 'std';
    final int baseOffset = hasStdCol ? 1 : 0;
    final int totalCols =
        isRegionalReport ? (29 + baseOffset) : report.headers.length;

    // Executive Cell Styles
    final titleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 12,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final subTitleBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E293B'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final noteBg = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#475569'),
      italic: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final headerBaseStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final headerSummaryStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final dataLabelStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
      fontSize: 10,
    );
    final dataNumStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      fontSize: 10,
    );
    final subtotalLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#0F172A'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final subtotalNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
      fontColorHex: ExcelColor.fromHexString('#0F172A'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final grandTotalLabelStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
      fontColorHex: ExcelColor.fromHexString('#78350F'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final grandTotalNumStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
      fontColorHex: ExcelColor.fromHexString('#78350F'),
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final sectionHeaderStyle = CellStyle(
      backgroundColorHex: ExcelColor.fromHexString('#1E3A8A'),
      fontColorHex: ExcelColor.white,
      bold: true,
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );

    int curRowIdx = 0;

    if (isRegionalReport) {
      sheet.appendRow([TextCellValue(report.title)]);
      sheet.appendRow([TextCellValue('')]);
      // 1. Column Widths
      if (hasStdCol) {
        sheet.setColumnWidth(0, 10.0); // Std
        sheet.setColumnWidth(1, 15.0); // Subject Code
        sheet.setColumnWidth(2, 32.0); // Subject
        sheet.setColumnWidth(3, 12.0); // Rate
        for (int c = 4; c < 28; c++) {
          sheet.setColumnWidth(c, 13.5);
        }
        sheet.setColumnWidth(28, 16.0); // Total Copies
        sheet.setColumnWidth(29, 17.0); // Total Cost
      } else {
        sheet.setColumnWidth(0, 16.0); // Code
        sheet.setColumnWidth(1, 32.0); // Item Specification
        sheet.setColumnWidth(2, 12.0); // Rate
        for (int c = 3; c < 27; c++) {
          sheet.setColumnWidth(c, 13.5);
        }
        sheet.setColumnWidth(27, 16.0); // Total Copies
        sheet.setColumnWidth(28, 17.0); // Total Cost
      }

      // Row 1 Header: Region groupings
      // 2. Titles Block
      sheet.appendRow([
        TextCellValue(report.title.toUpperCase()),
        for (int i = 1; i < totalCols; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(0, 26.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
        CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 0),
      );
      for (int c = 0; c < totalCols; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
                .cellStyle =
            titleBg;
      }

      sheet.appendRow([
        TextCellValue(
          'DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY',
        ),
        for (int i = 1; i < totalCols; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(1, 22.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
        CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 1),
      );
      for (int c = 0; c < totalCols; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 1))
                .cellStyle =
            subTitleBg;
      }

      sheet.appendRow([
        TextCellValue(
          'STATUTORY FOUR-REGION REQUIREMENT STATEMENT [${report.code}]',
        ),
        for (int i = 1; i < totalCols; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(2, 18.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),
        CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 2),
      );
      for (int c = 0; c < totalCols; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 2))
                .cellStyle =
            noteBg;
      }

      sheet.appendRow([TextCellValue('')]); // Spacer
      sheet.setRowHeight(3, 8.0);

      // Row 4 Header: Region groupings
      final codeHdr = report.headers.length > baseOffset
          ? report.headers[baseOffset]
          : 'Code';
      final specHdr = report.headers.length > (baseOffset + 1)
          ? report.headers[baseOffset + 1]
          : 'Specification';
      final rateHdr = report.headers.length > (baseOffset + 2)
          ? report.headers[baseOffset + 2]
          : 'Rate';

      sheet.appendRow([
        if (hasStdCol) TextCellValue('Std'),
        TextCellValue(codeHdr),
        TextCellValue(specHdr),
        TextCellValue(rateHdr),
        TextCellValue('Puducherry Region'),
        for (int i = 0; i < 5; i++) TextCellValue(''),
        TextCellValue('Karaikal Region'),
        for (int i = 0; i < 5; i++) TextCellValue(''),
        TextCellValue('Mahe Region'),
        for (int i = 0; i < 5; i++) TextCellValue(''),
        TextCellValue('Yanam Region'),
        for (int i = 0; i < 5; i++) TextCellValue(''),
        TextCellValue('Total No. of copies'),
        TextCellValue('Total Cost'),
      ]);
      sheet.setRowHeight(4, 26.0);

      final pAddHdr = report.headers.length > (6 + baseOffset)
          ? report.headers[6 + baseOffset].replaceAll('Puducherry ', '')
          : 'Additional';
      final kAddHdr = report.headers.length > (12 + baseOffset)
          ? report.headers[12 + baseOffset].replaceAll('Karaikal ', '')
          : 'Additional';
      final mAddHdr = report.headers.length > (18 + baseOffset)
          ? report.headers[18 + baseOffset].replaceAll('Mahe ', '')
          : 'Additional';
      final yAddHdr = report.headers.length > (24 + baseOffset)
          ? report.headers[24 + baseOffset].replaceAll('Yanam ', '')
          : 'Additional';

      // Row 5 Header: Column sub-headers
      sheet.appendRow([
        if (hasStdCol) TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Actual requirement'),
        TextCellValue('Stock'),
        TextCellValue('Total Req'),
        TextCellValue(pAddHdr),
        TextCellValue('Requirement'),
        TextCellValue('Cost'),
        TextCellValue('Actual requirement'),
        TextCellValue('Stock'),
        TextCellValue('Total Req'),
        TextCellValue(kAddHdr),
        TextCellValue('Requirement'),
        TextCellValue('Cost'),
        TextCellValue('Actual requirement'),
        TextCellValue('Stock'),
        TextCellValue('Total Req'),
        TextCellValue(mAddHdr),
        TextCellValue('Requirement'),
        TextCellValue('Cost'),
        TextCellValue('Actual requirement'),
        TextCellValue('Stock'),
        TextCellValue('Total Req'),
        TextCellValue(yAddHdr),
        TextCellValue('Requirement'),
        TextCellValue('Cost'),
        TextCellValue(''),
        TextCellValue(''),
      ]);
      sheet.setRowHeight(5, 24.0);

      // Vertical merges for base columns & total columns
      final baseMergeCols = hasStdCol ? [0, 1, 2, 3] : [0, 1, 2];
      for (var col in [...baseMergeCols, totalCols - 2, totalCols - 1]) {
        sheet.merge(
          CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 4),
          CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 5),
        );
      }
      // Horizontal merges in Row 4 for regions
      for (int rIdx = 0; rIdx < 4; rIdx++) {
        final startC = (3 + baseOffset) + (rIdx * 6);
        final endC = startC + 5;
        sheet.merge(
          CellIndex.indexByColumnRow(columnIndex: startC, rowIndex: 4),
          CellIndex.indexByColumnRow(columnIndex: endC, rowIndex: 4),
        );
      }

      for (int c = 0; c < totalCols; c++) {
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4))
            .cellStyle = (c >= totalCols - 2)
            ? headerSummaryStyle
            : headerBaseStyle;
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 5))
            .cellStyle = (c >= totalCols - 2)
            ? headerSummaryStyle
            : headerBaseStyle;
      }

      curRowIdx = 6;
    } else {
      sheet.appendRow([TextCellValue(report.title)]);
      // Single-tier Table
      for (int c = 0; c < totalCols; c++) {
        if (c == 0)
          sheet.setColumnWidth(c, 10.0);
        else if (c == 1)
          sheet.setColumnWidth(c, 16.0);
        else if (c == 2)
          sheet.setColumnWidth(c, 30.0);
        else
          sheet.setColumnWidth(c, 14.5);
      }

      // Title Block
      sheet.appendRow([
        TextCellValue(report.title.toUpperCase()),
        for (int i = 1; i < totalCols; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(0, 26.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
        CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 0),
      );
      for (int c = 0; c < totalCols; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
                .cellStyle =
            titleBg;
      }

      sheet.appendRow([
        TextCellValue(
          'DIRECTORATE OF SCHOOL EDUCATION, GOVERNMENT OF PUDUCHERRY',
        ),
        for (int i = 1; i < totalCols; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(1, 22.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
        CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 1),
      );
      for (int c = 0; c < totalCols; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 1))
                .cellStyle =
            subTitleBg;
      }

      sheet.appendRow([
        TextCellValue('ANNEXURE STATEMENT [${report.code}]'),
        for (int i = 1; i < totalCols; i++) TextCellValue(''),
      ]);
      sheet.setRowHeight(2, 18.0);
      sheet.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),
        CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: 2),
      );
      for (int c = 0; c < totalCols; c++) {
        sheet
                .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 2))
                .cellStyle =
            noteBg;
      }

      sheet.appendRow([TextCellValue('')]); // Spacer
      sheet.setRowHeight(3, 8.0);

      // Header Row (Row 4)
      sheet.appendRow(report.headers.map((h) => TextCellValue(h)).toList());
      sheet.setRowHeight(4, 26.0);
      for (int c = 0; c < totalCols; c++) {
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4))
            .cellStyle = (c >= totalCols - 2)
            ? headerSummaryStyle
            : headerBaseStyle;
      }

      curRowIdx = 5;
    }

    // Populate Data Rows
    for (var r in report.rows) {
      final firstCell = r.cells.isNotEmpty ? r.cells.first.trim() : '';
      final firstCellUpper = firstCell.toUpperCase();
      final isOnlyFirstNonEmpty = r.cells.length > 1 && r.cells.skip(1).every((c) => c.trim().isEmpty);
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

      if (isSectionHeader) {
        final cleanTitle = firstCell.replaceAll('===', '').trim();
        final List<CellValue> hdrCells = [TextCellValue(cleanTitle)];
        for (int i = 1; i < totalCols; i++) {
          hdrCells.add(TextCellValue(''));
        }
        sheet.appendRow(hdrCells);
        sheet.setRowHeight(curRowIdx, 24.0);
        if (totalCols > 1) {
          sheet.merge(
            CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
            CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: curRowIdx),
          );
        }
        for (int c = 0; c < totalCols; c++) {
          sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: curRowIdx))
              .cellStyle = sectionHeaderStyle;
        }
        curRowIdx++;
        continue;
      }

      final cellValues = <CellValue>[];
      bool isTotalRow = false;

      for (int i = 0; i < r.cells.length; i++) {
        final cellStr = r.cells[i].trim();
        if (cellStr.toUpperCase().contains('TOTAL') ||
            cellStr.toUpperCase().contains('SUBTOTAL')) {
          isTotalRow = true;
        }

        if (cellStr.isEmpty) {
          cellValues.add(TextCellValue(''));
        } else {
          final intVal = int.tryParse(cellStr);
          final doubleVal = double.tryParse(cellStr);
          if (intVal != null) {
            cellValues.add(IntCellValue(intVal));
          } else if (doubleVal != null) {
            if (doubleVal % 1 == 0) {
              cellValues.add(IntCellValue(doubleVal.toInt()));
            } else {
              cellValues.add(DoubleCellValue(double.parse(doubleVal.toStringAsFixed(2))));
            }
          } else {
            cellValues.add(TextCellValue(cellStr));
          }
        }
      }
      sheet.appendRow(cellValues);
      sheet.setRowHeight(curRowIdx, isTotalRow ? 22.0 : 20.0);

      if (isTotalRow) {
        final isGrand = r.cells.any((c) => c.toUpperCase().contains('GRAND') || c.toUpperCase().contains('OVERALL'));
        sheet
            .cell(
              CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: curRowIdx),
            )
            .cellStyle = isGrand
            ? grandTotalLabelStyle
            : subtotalLabelStyle;
        for (int c = 1; c < cellValues.length; c++) {
          final cellVal = cellValues[c];
          sheet
                  .cell(
                    CellIndex.indexByColumnRow(
                      columnIndex: c,
                      rowIndex: curRowIdx,
                    ),
                  )
                  .cellStyle =
              (cellVal is DoubleCellValue || cellVal is IntCellValue)
              ? (isGrand ? grandTotalNumStyle : subtotalNumStyle)
              : (isGrand ? grandTotalLabelStyle : subtotalLabelStyle);
        }
      } else {
        for (int c = 0; c < cellValues.length; c++) {
          final cellVal = cellValues[c];
          sheet
                  .cell(
                    CellIndex.indexByColumnRow(
                      columnIndex: c,
                      rowIndex: curRowIdx,
                    ),
                  )
                  .cellStyle =
              (cellVal is DoubleCellValue || cellVal is IntCellValue)
              ? dataNumStyle
              : dataLabelStyle;
        }
      }

      curRowIdx++;
    }

    sheet.appendRow([TextCellValue('')]); // Spacer
    sheet.setRowHeight(curRowIdx, 10.0);
    curRowIdx++;

    // Official Endorsement Signatures Block
    final endCol = isRegionalReport ? 29 : (totalCols > 1 ? totalCols - 1 : 1);
    sheet.appendRow([
      TextCellValue('Prepared by: Data Processing Officer'),
      TextCellValue(''),
      TextCellValue('Inspected by: Inspecting Officer'),
      TextCellValue(''),
      TextCellValue('Verified by: Superintendent (Schemes)'),
      TextCellValue(''),
      TextCellValue('Director of School Education, Puducherry'),
      for (int i = 7; i <= endCol; i++) TextCellValue(''),
    ]);
    sheet.setRowHeight(curRowIdx, 22.0);

    final bytes = excel.save();
    if (bytes == null) return '';

    String? savePath;
    try {
      savePath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save ${report.title} Excel File As',
        fileName: '${report.code}.xlsx',
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );
    } catch (_) {}

    if (savePath == null || savePath.trim().isEmpty) {
      return '';
    }

    if (!savePath.toLowerCase().endsWith('.xlsx')) {
      savePath = '$savePath.xlsx';
    }

    final String cleanPath = ExcelService.normalizeFilePath(savePath);

    try {
      await File(cleanPath).writeAsBytes(bytes);
      return cleanPath;
    } catch (e) {
      final extIndex = cleanPath.lastIndexOf('.');
      final timestamp = DateTime.now().millisecondsSinceEpoch
          .toString()
          .substring(7);
      final fallbackPath = extIndex != -1
          ? '${cleanPath.substring(0, extIndex)}_$timestamp${cleanPath.substring(extIndex)}'
          : '${cleanPath}_$timestamp.xlsx';

      await File(fallbackPath).writeAsBytes(bytes);
      return fallbackPath;
    }
  }

  /// Checks if a given class name is eligible based on the comma-separated classes configuration
  static bool isClassEligible(String? classesConfig, String className) {
    if (classesConfig == null || classesConfig.trim().isEmpty) return true;
    final cleanConfig = classesConfig.trim().toLowerCase();
    if (cleanConfig == 'all' || cleanConfig.contains('all classes'))
      return true;

    final target = className.trim().toLowerCase();
    final parts = cleanConfig
        .split(RegExp(r'[,;]'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    for (final part in parts) {
      if (part == target) return true;
      if (target.contains(part) || part.contains(target)) return true;

      // Match numbers e.g. "1" matches "Class 1" or "I"
      final partDigits = RegExp(r'\d+').firstMatch(part)?.group(0);
      final targetDigits = RegExp(r'\d+').firstMatch(target)?.group(0);
      if (partDigits != null &&
          targetDigits != null &&
          partDigits == targetDigits) {
        return true;
      }
    }
    return false;
  }

  /// Helper to check if a class is in Primary / Middle range (Class 1 to 8) for Bags & Shoes
  static bool isPrimaryOrMiddleClass(String className) {
    final lower = className.toLowerCase().trim();
    if (lower.contains('lkg') ||
        lower.contains('ukg') ||
        lower.contains('kg') ||
        lower.contains('pre'))
      return true;
    final digits = RegExp(r'\d+').firstMatch(lower)?.group(0);
    if (digits != null) {
      final numVal = int.tryParse(digits);
      if (numVal != null && numVal >= 1 && numVal <= 8) return true;
    }
    final romanMap = {
      'i': 1,
      'ii': 2,
      'iii': 3,
      'iv': 4,
      'v': 5,
      'vi': 6,
      'vii': 7,
      'viii': 8,
    };
    final stripped = lower
        .replaceAll('class', '')
        .replaceAll('standard', '')
        .replaceAll('std', '')
        .trim();
    if (romanMap.containsKey(stripped)) return true;
    return false;
  }

  /// Overall Scheme Beneficiaries Matrix Report by School
  Future<AnnexureReportData> generateOverallBeneficiariesReport(
    int academicYearId, {
    String? regionFilter,
    String? zoneFilter,
    String? schoolFilter,
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    await _dbHelper.ensureSchoolBenefitSchemaPublic();
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);

    // 1. Fetch schools
    String sql = '''
      SELECT s.id, s.udise_code, s.name as school_name, z.name as zone_name, r.name as region_name,
             s.management_type,
             sbs.uniform_enabled, sbs.uniform_classes,
             sbs.ncert_enabled, sbs.ncert_classes,
             sbs.samacheer_enabled, sbs.samacheer_classes,
             sbs.cursive_notebook_enabled, sbs.cursive_notebook_classes,
             sbs.exercise_notebook_enabled, sbs.exercise_notebook_classes
      FROM schools s
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      WHERE 1=1
    ''';
    final List<dynamic> whereArgs = [];

    if (regionFilter != null &&
        regionFilter.isNotEmpty &&
        regionFilter != 'All Regions') {
      sql += ' AND UPPER(TRIM(r.name)) = UPPER(TRIM(?))';
      whereArgs.add(regionFilter);
    }
    if (zoneFilter != null &&
        zoneFilter.isNotEmpty &&
        zoneFilter != 'All Zones') {
      sql += ' AND UPPER(TRIM(z.name)) = UPPER(TRIM(?))';
      whereArgs.add(zoneFilter);
    }
    if (schoolFilter != null &&
        schoolFilter.isNotEmpty &&
        schoolFilter != 'All Schools') {
      sql += ' AND UPPER(TRIM(s.name)) = UPPER(TRIM(?))';
      whereArgs.add(schoolFilter);
    }
    if (schoolTypeFilter != null &&
        schoolTypeFilter.isNotEmpty &&
        schoolTypeFilter != 'All School Types') {
      sql += ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }

    sql += ' ORDER BY s.udise_code ASC, s.name ASC';

    final schools = await db.rawQuery(sql, whereArgs);

    // 2. Fetch student census counts for the academic year grouped by school & class
    final countTable = isActual ? 'actual_student_counts' : 'student_counts';
    final studentSql =
        '''
      SELECT sc.school_id, cl.name as class_name, cl.display_order,
             SUM(sc.boys_count) as boys, SUM(sc.girls_count) as girls
      FROM $countTable sc
      JOIN class_levels cl ON sc.class_level_id = cl.id
      WHERE sc.academic_year_id = ?
      GROUP BY sc.school_id, cl.id
      ORDER BY sc.school_id, cl.display_order ASC
    ''';
    final studentRes = await db.rawQuery(studentSql, [academicYearId]);

    // Group student counts by school_id -> list of {class_name, total}
    final Map<int, List<Map<String, dynamic>>> schoolStudents = {};
    for (var row in studentRes) {
      final sId = row['school_id'] as int;
      final cName = row['class_name'] as String;
      final total =
          ((row['boys'] as num?)?.toInt() ?? 0) +
          ((row['girls'] as num?)?.toInt() ?? 0);
      schoolStudents.putIfAbsent(sId, () => []).add({
        'class': cName,
        'total': total,
      });
    }

    final List<AnnexureRowData> rows = [];
    int sNo = 1;

    int totalAllUniform = 0;
    int totalAllBags = 0;
    int totalAllShoes = 0;
    int totalAllNcert = 0;
    int totalAllSamacheer = 0;
    int totalAllExercise = 0;
    int totalAllCursive = 0;
    int totalAllGrand = 0;

    for (var s in schools) {
      final sId = s['id'] as int;
      final udise = s['udise_code'] as String? ?? 'N/A';
      final sName = s['school_name'] as String? ?? 'N/A';
      final zName = s['zone_name'] as String? ?? 'N/A';
      final rName = s['region_name'] as String? ?? 'N/A';

      final uEnabled = (s['uniform_enabled'] as int? ?? 1) == 1;
      final uClasses = s['uniform_classes'] as String?;

      final nEnabled = (s['ncert_enabled'] as int? ?? 1) == 1;
      final nClasses = s['ncert_classes'] as String?;

      final sEnabled = (s['samacheer_enabled'] as int? ?? 1) == 1;
      final sClasses = s['samacheer_classes'] as String?;

      final exeEnabled = (s['exercise_notebook_enabled'] as int? ?? 1) == 1;
      final exeClasses = s['exercise_notebook_classes'] as String?;

      final cursEnabled = (s['cursive_notebook_enabled'] as int? ?? 1) == 1;
      final cursClasses = s['cursive_notebook_classes'] as String?;

      int uniformBeneficiaries = 0;
      int bagBeneficiaries = 0;
      int shoeBeneficiaries = 0;
      int ncertBeneficiaries = 0;
      int samacheerBeneficiaries = 0;
      int exerciseBeneficiaries = 0;
      int cursiveBeneficiaries = 0;

      final enrolledClasses = schoolStudents[sId] ?? [];
      for (var c in enrolledClasses) {
        final cName = c['class'] as String;
        final cTotal = c['total'] as int;

        if (cTotal <= 0) continue;

        if (uEnabled && isClassEligible(uClasses, cName)) {
          uniformBeneficiaries += cTotal;
          if (isPrimaryOrMiddleClass(cName)) {
            bagBeneficiaries += cTotal;
            shoeBeneficiaries += cTotal;
          }
        }

        if (nEnabled && isClassEligible(nClasses, cName)) {
          ncertBeneficiaries += cTotal;
        }

        if (sEnabled && isClassEligible(sClasses, cName)) {
          samacheerBeneficiaries += cTotal;
        }

        if (exeEnabled && isClassEligible(exeClasses, cName)) {
          exerciseBeneficiaries += cTotal;
        }

        if (cursEnabled && isClassEligible(cursClasses, cName)) {
          cursiveBeneficiaries += cTotal;
        }
      }

      final schoolTotalBeneficiaries =
          uniformBeneficiaries +
          bagBeneficiaries +
          shoeBeneficiaries +
          ncertBeneficiaries +
          samacheerBeneficiaries +
          exerciseBeneficiaries +
          cursiveBeneficiaries;

      totalAllUniform += uniformBeneficiaries;
      totalAllBags += bagBeneficiaries;
      totalAllShoes += shoeBeneficiaries;
      totalAllNcert += ncertBeneficiaries;
      totalAllSamacheer += samacheerBeneficiaries;
      totalAllExercise += exerciseBeneficiaries;
      totalAllCursive += cursiveBeneficiaries;
      totalAllGrand += schoolTotalBeneficiaries;

      rows.add(
        AnnexureRowData([
          '$sNo',
          udise,
          sName,
          zName,
          rName,
          '$uniformBeneficiaries',
          '$bagBeneficiaries',
          '$shoeBeneficiaries',
          '$ncertBeneficiaries',
          '$samacheerBeneficiaries',
          '$exerciseBeneficiaries',
          '$cursiveBeneficiaries',
          '$schoolTotalBeneficiaries',
        ]),
      );
      sNo++;
    }

    // Append Summary / Total Row
    rows.add(
      AnnexureRowData([
        'TOTAL',
        '-',
        'ALL SCHOOLS (${schools.length})',
        '-',
        '-',
        '$totalAllUniform',
        '$totalAllBags',
        '$totalAllShoes',
        '$totalAllNcert',
        '$totalAllSamacheer',
        '$totalAllExercise',
        '$totalAllCursive',
        '$totalAllGrand',
      ]),
    );

    return AnnexureReportData(
      title: 'Overall Scheme Beneficiaries Matrix Report [$ayName]',
      code: 'OVERALL_SCHEME_BENEFICIARIES',
      headers: [
        'S.No',
        'UDISE Code',
        'School Name',
        'Zone',
        'Region',
        'Uniform Beneficiaries',
        'School Bag Beneficiaries',
        'Shoes Beneficiaries',
        'NCERT Textbooks',
        'Samacheer Textbooks',
        'Exercise Notebooks',
        'Cursive Notebooks',
        'Total Scheme Beneficiaries',
      ],
      rows: rows,
    );
  }

  /// Overall Student Census & Demographic Distribution Report
  Future<AnnexureReportData> generateOverallStudentCensusReport(
    int academicYearId, {
    String format =
        'all_demographics', // 'combined', 'sc', 'oebc', 'all_demographics'
    String? regionFilter,
    String? zoneFilter,
    String? schoolFilter,
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);

    // 1. Fetch schools
    String sql = '''
      SELECT s.id, s.udise_code, s.name as school_name, z.name as zone_name, r.name as region_name,
             s.management_type
      FROM schools s
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      WHERE 1=1
    ''';
    final List<dynamic> whereArgs = [];

    if (regionFilter != null &&
        regionFilter.isNotEmpty &&
        regionFilter != 'All Regions') {
      sql += ' AND UPPER(TRIM(r.name)) = UPPER(TRIM(?))';
      whereArgs.add(regionFilter);
    }
    if (zoneFilter != null &&
        zoneFilter.isNotEmpty &&
        zoneFilter != 'All Zones') {
      sql += ' AND UPPER(TRIM(z.name)) = UPPER(TRIM(?))';
      whereArgs.add(zoneFilter);
    }
    if (schoolFilter != null &&
        schoolFilter.isNotEmpty &&
        schoolFilter != 'All Schools') {
      sql += ' AND UPPER(TRIM(s.name)) = UPPER(TRIM(?))';
      whereArgs.add(schoolFilter);
    }
    if (schoolTypeFilter != null &&
        schoolTypeFilter.isNotEmpty &&
        schoolTypeFilter != 'All School Types') {
      sql += ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }

    sql += ' ORDER BY s.udise_code ASC, s.name ASC';

    final schools = await db.rawQuery(sql, whereArgs);

    // 2. Fetch demographic breakdown from student census
    final countTable = isActual ? 'actual_student_counts' : 'student_counts';
    final casteCountTable = isActual
        ? 'actual_caste_student_counts'
        : 'caste_student_counts';
    final fkColumn = isActual ? 'actual_student_count_id' : 'student_count_id';

    final censusSql =
        '''
      SELECT sc.school_id, cc.code as caste_code,
             SUM(csc.boys_count) as boys, SUM(csc.girls_count) as girls
      FROM $casteCountTable csc
      JOIN $countTable sc ON csc.$fkColumn = sc.id
      JOIN caste_categories cc ON csc.caste_category_id = cc.id
      WHERE sc.academic_year_id = ?
      GROUP BY sc.school_id, cc.code
    ''';
    final censusRes = await db.rawQuery(censusSql, [academicYearId]);

    // Also fetch school total student counts directly from student_counts
    final totalSql =
        '''
      SELECT sc.school_id,
             SUM(sc.boys_count) as total_boys, SUM(sc.girls_count) as total_girls
      FROM $countTable sc
      WHERE sc.academic_year_id = ?
      GROUP BY sc.school_id
    ''';
    final totalRes = await db.rawQuery(totalSql, [academicYearId]);
    final Map<int, Map<String, int>> schoolTotals = {};
    for (var row in totalRes) {
      final sId = row['school_id'] as int;
      final b = (row['total_boys'] as num?)?.toInt() ?? 0;
      final g = (row['total_girls'] as num?)?.toInt() ?? 0;
      schoolTotals[sId] = {'b': b, 'g': g};
    }

    // Map: school_id -> {'SC': {boys, girls}, 'OEBC': {boys, girls}}
    final Map<int, Map<String, Map<String, int>>> schoolDemographics = {};
    for (var row in censusRes) {
      final sId = row['school_id'] as int;
      final cCode = (row['caste_code'] as String? ?? '').toUpperCase();
      final boys = (row['boys'] as num?)?.toInt() ?? 0;
      final girls = (row['girls'] as num?)?.toInt() ?? 0;

      final key = cCode.contains('SC') ? 'SC' : 'OEBC';
      schoolDemographics.putIfAbsent(
        sId,
        () => {
          'SC': {'b': 0, 'g': 0},
          'OEBC': {'b': 0, 'g': 0},
        },
      );
      schoolDemographics[sId]![key] = {'b': boys, 'g': girls};
    }

    final List<AnnexureRowData> rows = [];
    int sNo = 1;

    int sumScBoys = 0, sumScGirls = 0, sumScTot = 0;
    int sumOebcBoys = 0, sumOebcGirls = 0, sumOebcTot = 0;
    int sumTotBoys = 0, sumTotGirls = 0, sumGrandTot = 0;

    for (var s in schools) {
      final sId = s['id'] as int;
      final udise = s['udise_code'] as String? ?? 'N/A';
      final sName = s['school_name'] as String? ?? 'N/A';
      final zName = s['zone_name'] as String? ?? 'N/A';
      final rName = s['region_name'] as String? ?? 'N/A';

      final demo =
          schoolDemographics[sId] ??
          {
            'SC': {'b': 0, 'g': 0},
            'OEBC': {'b': 0, 'g': 0},
          };
      final scB = demo['SC']?['b'] ?? 0;
      final scG = demo['SC']?['g'] ?? 0;
      final scTot = scB + scG;

      final oebcB = demo['OEBC']?['b'] ?? 0;
      final oebcG = demo['OEBC']?['g'] ?? 0;
      final oebcTot = oebcB + oebcG;

      final fallbackTotals = schoolTotals[sId] ?? {'b': 0, 'g': 0};
      final fallbackB = fallbackTotals['b'] ?? 0;
      final fallbackG = fallbackTotals['g'] ?? 0;

      final totB = (scB + oebcB) > 0 ? (scB + oebcB) : fallbackB;
      final totG = (scG + oebcG) > 0 ? (scG + oebcG) : fallbackG;
      final grandTot = totB + totG;

      sumScBoys += scB;
      sumScGirls += scG;
      sumScTot += scTot;

      sumOebcBoys += oebcB;
      sumOebcGirls += oebcG;
      sumOebcTot += oebcTot;

      sumTotBoys += totB;
      sumTotGirls += totG;
      sumGrandTot += grandTot;

      if (format == 'combined') {
        rows.add(
          AnnexureRowData([
            '$sNo',
            udise,
            sName,
            zName,
            rName,
            '$totB',
            '$totG',
            '$grandTot',
          ]),
        );
      } else if (format == 'sc') {
        rows.add(
          AnnexureRowData([
            '$sNo',
            udise,
            sName,
            zName,
            rName,
            '$scB',
            '$scG',
            '$scTot',
          ]),
        );
      } else if (format == 'oebc') {
        rows.add(
          AnnexureRowData([
            '$sNo',
            udise,
            sName,
            zName,
            rName,
            '$oebcB',
            '$oebcG',
            '$oebcTot',
          ]),
        );
      } else {
        // all_demographics (Combined + SC + OEBC side-by-side)
        rows.add(
          AnnexureRowData([
            '$sNo',
            udise,
            sName,
            zName,
            rName,
            '$scB',
            '$scG',
            '$scTot',
            '$oebcB',
            '$oebcG',
            '$oebcTot',
            '$totB',
            '$totG',
            '$grandTot',
          ]),
        );
      }
      sNo++;
    }

    // Append Summary / Total Row
    if (format == 'combined') {
      rows.add(
        AnnexureRowData([
          'TOTAL',
          '-',
          'ALL SCHOOLS (${schools.length})',
          '-',
          '-',
          '$sumTotBoys',
          '$sumTotGirls',
          '$sumGrandTot',
        ]),
      );
    } else if (format == 'sc') {
      rows.add(
        AnnexureRowData([
          'TOTAL',
          '-',
          'ALL SCHOOLS (${schools.length})',
          '-',
          '-',
          '$sumScBoys',
          '$sumScGirls',
          '$sumScTot',
        ]),
      );
    } else if (format == 'oebc') {
      rows.add(
        AnnexureRowData([
          'TOTAL',
          '-',
          'ALL SCHOOLS (${schools.length})',
          '-',
          '-',
          '$sumOebcBoys',
          '$sumOebcGirls',
          '$sumOebcTot',
        ]),
      );
    } else {
      rows.add(
        AnnexureRowData([
          'TOTAL',
          '-',
          'ALL SCHOOLS (${schools.length})',
          '-',
          '-',
          '$sumScBoys',
          '$sumScGirls',
          '$sumScTot',
          '$sumOebcBoys',
          '$sumOebcGirls',
          '$sumOebcTot',
          '$sumTotBoys',
          '$sumTotGirls',
          '$sumGrandTot',
        ]),
      );
    }

    List<String> headers;
    String reportTitle;
    String reportCode;

    if (format == 'combined') {
      reportTitle = 'Overall Student Census Count (Combined Format) [$ayName]';
      reportCode = 'OVERALL_STUDENT_CENSUS_COMBINED';
      headers = [
        'S.No',
        'UDISE Code',
        'School Name',
        'Zone',
        'Region',
        'Total Boys',
        'Total Girls',
        'Combined Total Students',
      ];
    } else if (format == 'sc') {
      reportTitle =
          'Overall Student Census Count (SC Demographic Breakdown) [$ayName]';
      reportCode = 'OVERALL_STUDENT_CENSUS_SC';
      headers = [
        'S.No',
        'UDISE Code',
        'School Name',
        'Zone',
        'Region',
        'SC Boys',
        'SC Girls',
        'Total SC Students',
      ];
    } else if (format == 'oebc') {
      reportTitle =
          'Overall Student Census Count (OEBC Demographic Breakdown) [$ayName]';
      reportCode = 'OVERALL_STUDENT_CENSUS_OEBC';
      headers = [
        'S.No',
        'UDISE Code',
        'School Name',
        'Zone',
        'Region',
        'OEBC Boys',
        'OEBC Girls',
        'Total OEBC Students',
      ];
    } else {
      reportTitle =
          'Overall Student Census & Demographic Distribution Matrix (SC + OEBC + Combined) [$ayName]';
      reportCode = 'OVERALL_STUDENT_CENSUS_MATRIX';
      headers = [
        'S.No',
        'UDISE Code',
        'School Name',
        'Zone',
        'Region',
        'SC Boys',
        'SC Girls',
        'Total SC',
        'OEBC Boys',
        'OEBC Girls',
        'Total OEBC',
        'Grand Total Boys',
        'Grand Total Girls',
        'Grand Total All',
      ];
    }

    return AnnexureReportData(
      title: reportTitle,
      code: reportCode,
      headers: headers,
      rows: rows,
    );
  }

  /// Export Report Data to CSV file with location picker
  Future<String> exportReportToCsv(AnnexureReportData report) async {
    final StringBuffer sb = StringBuffer();
    sb.writeln('"${report.title.replaceAll('"', '""')}"');
    sb.writeln();
    sb.writeln(
      report.headers.map((h) => '"${h.replaceAll('"', '""')}"').join(','),
    );

    for (var row in report.rows) {
      final escaped = row.cells
          .map((c) => '"${c.replaceAll('"', '""')}"')
          .join(',');
      sb.writeln(escaped);
    }

    final csvString = sb.toString();

    String? savePath;
    try {
      savePath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save ${report.title} CSV File As',
        fileName: '${report.code}.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
    } catch (_) {}

    if (savePath == null || savePath.trim().isEmpty) {
      final tempDir = Directory.systemTemp.createTempSync('dse_csv_');
      savePath = '${tempDir.path}${Platform.pathSeparator}${report.code}.csv';
    }

    if (!savePath.toLowerCase().endsWith('.csv')) {
      savePath = '$savePath.csv';
    }

    final String cleanPath = ExcelService.normalizeFilePath(savePath);

    try {
      await File(cleanPath).writeAsString(csvString);
      return cleanPath;
    } catch (e) {
      final extIndex = cleanPath.lastIndexOf('.');
      final timestamp = DateTime.now().millisecondsSinceEpoch
          .toString()
          .substring(7);
      final fallbackPath = extIndex != -1
          ? '${cleanPath.substring(0, extIndex)}_$timestamp${cleanPath.substring(extIndex)}'
          : '${cleanPath}_$timestamp.csv';

      await File(fallbackPath).writeAsString(csvString);
      return fallbackPath;
    }
  }

  /// Export School-Wise Pieces Report Data to CSV file with location picker
  Future<String> exportSchoolWisePiecesReportToCsv(
      SchoolWisePiecesRequirementReportResult reportResult) async {
    final StringBuffer sb = StringBuffer();
    sb.writeln('"${reportResult.title.replaceAll('"', '""')}"');
    sb.writeln();

    final dynCols = reportResult.buildDynamicColumns();
    final List<String> fixedHeaders = [
      'Sl.No',
      'Region',
      'Inspection Zone',
      'UDISE Code',
      'School Name',
      'Management',
    ];
    final allHeaders = [
      ...fixedHeaders,
      ...dynCols.map((c) =>
          '${c.tier1Header} - ${c.tier2Header} - ${c.tier3Header} (${c.id})'),
    ];
    sb.writeln(allHeaders.map((h) => '"${h.replaceAll('"', '""')}"').join(','));

    int idx = 1;
    for (var zg in reportResult.zoneGroups) {
      for (var row in zg.schools) {
        final List<String> cells = [
          idx.toString(),
          zg.regionName,
          zg.zoneName,
          row.udiseCode,
          row.schoolName,
          row.managementType,
          ...dynCols.map((c) => c.getSchoolRawValue(row).toString()),
        ];
        sb.writeln(cells.map((c) => '"${c.replaceAll('"', '""')}"').join(','));
        idx++;
      }
    }

    final csvString = sb.toString();
    String? savePath;
    try {
      savePath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save ${reportResult.title} CSV File As',
        fileName: 'SchoolWise_Pieces_${reportResult.academicYearName}.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
    } catch (_) {}

    if (savePath == null || savePath.trim().isEmpty) {
      final tempDir = Directory.systemTemp.createTempSync('dse_csv_');
      savePath =
          '${tempDir.path}${Platform.pathSeparator}SchoolWise_Pieces_${reportResult.academicYearName}.csv';
    }

    if (!savePath.toLowerCase().endsWith('.csv')) {
      savePath = '$savePath.csv';
    }

    final String cleanPath = ExcelService.normalizeFilePath(savePath);
    try {
      await File(cleanPath).writeAsString(csvString);
      return cleanPath;
    } catch (e) {
      final extIndex = cleanPath.lastIndexOf('.');
      final timestamp =
          DateTime.now().millisecondsSinceEpoch.toString().substring(7);
      final fallbackPath = extIndex != -1
          ? '${cleanPath.substring(0, extIndex)}_$timestamp${cleanPath.substring(extIndex)}'
          : '${cleanPath}_$timestamp.csv';
      await File(fallbackPath).writeAsString(csvString);
      return fallbackPath;
    }
  }

  /// Open report file using system default program (Excel / Notepad / CSV reader)
  static Future<void> openReportFile(String filePath) async {
    await ExcelService.openFileWithSystemDefault(filePath);
  }

  /// Generates the Official Regional Scheme Financial Abstract Statement (Table 1 + Table 2)
  /// for Samacheer Textbooks, NCERT Textbooks, Exercise Notebooks, or Cursive Notebooks.
  Future<SchemeFinancialAbstractStatement>
  generateSchemeFinancialAbstractReport({
    required int academicYearId,
    required SchemeAbstractCategory category,
    double discountPct = 0.0,
    int roundingUnit = 10000,
    String schoolTypeFilter = 'All School Types',
    bool isActual = false,
  }) async {
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);

    final AnnexureReportData oebcReport;
    final AnnexureReportData scReport;

    switch (category) {
      case SchemeAbstractCategory.samacheerTextbooks:
        oebcReport = await generateRegionalTextbookRequirementReport(
          academicYearId: academicYearId,
          syllabus: 'Samacheer',
          community: 'OEBC',
          schoolTypeFilter: schoolTypeFilter,
          isActual: isActual,
        );
        scReport = await generateRegionalTextbookRequirementReport(
          academicYearId: academicYearId,
          syllabus: 'Samacheer',
          community: 'SC',
          schoolTypeFilter: schoolTypeFilter,
          isActual: isActual,
        );
        break;
      case SchemeAbstractCategory.ncertTextbooks:
        oebcReport = await generateRegionalTextbookRequirementReport(
          academicYearId: academicYearId,
          syllabus: 'NCERT',
          community: 'OEBC',
          schoolTypeFilter: schoolTypeFilter,
          isActual: isActual,
        );
        scReport = await generateRegionalTextbookRequirementReport(
          academicYearId: academicYearId,
          syllabus: 'NCERT',
          community: 'SC',
          schoolTypeFilter: schoolTypeFilter,
          isActual: isActual,
        );
        break;
      case SchemeAbstractCategory.vocationalTextbooks:
        oebcReport = await generateRegionalTextbookRequirementReport(
          academicYearId: academicYearId,
          syllabus: 'VOCATIONAL',
          community: 'OEBC',
          schoolTypeFilter: schoolTypeFilter,
          isActual: isActual,
        );
        scReport = await generateRegionalTextbookRequirementReport(
          academicYearId: academicYearId,
          syllabus: 'VOCATIONAL',
          community: 'SC',
          schoolTypeFilter: schoolTypeFilter,
          isActual: isActual,
        );
        break;
      case SchemeAbstractCategory.exerciseNotebooks:
        oebcReport = await generateRegionalNotebookRequirementReport(
          academicYearId: academicYearId,
          notebookType: 'Exercise',
          community: 'OEBC',
          schoolTypeFilter: schoolTypeFilter,
          isActual: isActual,
        );
        scReport = await generateRegionalNotebookRequirementReport(
          academicYearId: academicYearId,
          notebookType: 'Exercise',
          community: 'SC',
          schoolTypeFilter: schoolTypeFilter,
          isActual: isActual,
        );
        break;
      case SchemeAbstractCategory.cursiveNotebooks:
        oebcReport = await generateRegionalNotebookRequirementReport(
          academicYearId: academicYearId,
          notebookType: 'Cursive',
          community: 'OEBC',
          schoolTypeFilter: schoolTypeFilter,
          isActual: isActual,
        );
        scReport = await generateRegionalNotebookRequirementReport(
          academicYearId: academicYearId,
          notebookType: 'Cursive',
          community: 'SC',
          schoolTypeFilter: schoolTypeFilter,
          isActual: isActual,
        );
        break;
    }

    double parseCost(String cell) {
      final s = cell
          .replaceAll(',', '')
          .replaceAll('₹', '')
          .replaceAll('Rs.', '')
          .trim();
      return double.tryParse(s) ?? 0.0;
    }

    int classifyTier(String stdText, SchemeAbstractCategory cat) {
      final s = stdText.toUpperCase().trim();
      if (cat == SchemeAbstractCategory.cursiveNotebooks) {
        if (s.contains('LKG') || s.contains('UKG') || s.contains('PRE'))
          return 0;
        return 1; // I to V
      }
      if (s.contains('XI') ||
          s.contains('XII') ||
          s.contains('11') ||
          s.contains('12')) {
        return 3; // XI & XII
      }
      if (s.contains('IX') ||
          s.contains('X') ||
          s.contains('9') ||
          s.contains('10')) {
        return 2; // IX & X
      }
      return 1; // I to VIII
    }

    final Map<int, Map<String, double>> tierOebc = {
      0: {'Puducherry': 0, 'Karaikal': 0, 'Mahe': 0, 'Yanam': 0},
      1: {'Puducherry': 0, 'Karaikal': 0, 'Mahe': 0, 'Yanam': 0},
      2: {'Puducherry': 0, 'Karaikal': 0, 'Mahe': 0, 'Yanam': 0},
      3: {'Puducherry': 0, 'Karaikal': 0, 'Mahe': 0, 'Yanam': 0},
    };
    final Map<int, Map<String, double>> tierSc = {
      0: {'Puducherry': 0, 'Karaikal': 0, 'Mahe': 0, 'Yanam': 0},
      1: {'Puducherry': 0, 'Karaikal': 0, 'Mahe': 0, 'Yanam': 0},
      2: {'Puducherry': 0, 'Karaikal': 0, 'Mahe': 0, 'Yanam': 0},
      3: {'Puducherry': 0, 'Karaikal': 0, 'Mahe': 0, 'Yanam': 0},
    };

    String currentStd = '';
    for (var r in oebcReport.rows) {
      if (r.cells.length < 28) continue;
      final rawStd = r.cells[0].trim();
      if (rawStd.isNotEmpty) currentStd = rawStd;
      final tier = classifyTier(currentStd, category);
      final pCost = parseCost(r.cells[9]);
      final kCost = parseCost(r.cells[15]);
      final mCost = parseCost(r.cells[21]);
      final yCost = parseCost(r.cells[27]);

      tierOebc[tier] ??= {
        'Puducherry': 0,
        'Karaikal': 0,
        'Mahe': 0,
        'Yanam': 0,
      };
      tierOebc[tier]!['Puducherry'] =
          (tierOebc[tier]!['Puducherry'] ?? 0) + pCost;
      tierOebc[tier]!['Karaikal'] = (tierOebc[tier]!['Karaikal'] ?? 0) + kCost;
      tierOebc[tier]!['Mahe'] = (tierOebc[tier]!['Mahe'] ?? 0) + mCost;
      tierOebc[tier]!['Yanam'] = (tierOebc[tier]!['Yanam'] ?? 0) + yCost;
    }

    currentStd = '';
    for (var r in scReport.rows) {
      if (r.cells.length < 28) continue;
      final rawStd = r.cells[0].trim();
      if (rawStd.isNotEmpty) currentStd = rawStd;
      final tier = classifyTier(currentStd, category);
      final pCost = parseCost(r.cells[9]);
      final kCost = parseCost(r.cells[15]);
      final mCost = parseCost(r.cells[21]);
      final yCost = parseCost(r.cells[27]);

      tierSc[tier] ??= {'Puducherry': 0, 'Karaikal': 0, 'Mahe': 0, 'Yanam': 0};
      tierSc[tier]!['Puducherry'] = (tierSc[tier]!['Puducherry'] ?? 0) + pCost;
      tierSc[tier]!['Karaikal'] = (tierSc[tier]!['Karaikal'] ?? 0) + kCost;
      tierSc[tier]!['Mahe'] = (tierSc[tier]!['Mahe'] ?? 0) + mCost;
      tierSc[tier]!['Yanam'] = (tierSc[tier]!['Yanam'] ?? 0) + yCost;
    }

    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];
    final itemTypeLabel = category == SchemeAbstractCategory.samacheerTextbooks
        ? 'Text Books'
        : category == SchemeAbstractCategory.ncertTextbooks
        ? 'Text Books'
        : category == SchemeAbstractCategory.vocationalTextbooks
        ? 'Vocational Books'
        : category == SchemeAbstractCategory.exerciseNotebooks
        ? 'Notebooks'
        : 'Cursive Workbooks';

    final tierRows = <AbstractCostTierRow>[];

    if (category == SchemeAbstractCategory.cursiveNotebooks) {
      final preRegMap = <String, RegionalCasteCost>{};
      final prmRegMap = <String, RegionalCasteCost>{};
      for (var reg in regions) {
        preRegMap[reg] = RegionalCasteCost(
          oebcCost: tierOebc[0]?[reg] ?? 0.0,
          scCost: tierSc[0]?[reg] ?? 0.0,
        );
        prmRegMap[reg] = RegionalCasteCost(
          oebcCost: tierOebc[1]?[reg] ?? 0.0,
          scCost: tierSc[1]?[reg] ?? 0.0,
        );
      }
      if (preRegMap.values.any((c) => c.total > 0)) {
        tierRows.add(
          AbstractCostTierRow(
            label: 'Cost of Pre-Primary (LKG & UKG) Cursive Workbooks',
            regionalCosts: preRegMap,
          ),
        );
      }
      tierRows.add(
        AbstractCostTierRow(
          label: 'Cost of I to V Std Cursive Workbooks',
          regionalCosts: prmRegMap,
        ),
      );
    } else {
      final tier1Map = <String, RegionalCasteCost>{};
      final tier2Map = <String, RegionalCasteCost>{};
      final tier3Map = <String, RegionalCasteCost>{};
      for (var reg in regions) {
        tier1Map[reg] = RegionalCasteCost(
          oebcCost: tierOebc[1]?[reg] ?? 0.0,
          scCost: tierSc[1]?[reg] ?? 0.0,
        );
        tier2Map[reg] = RegionalCasteCost(
          oebcCost: tierOebc[2]?[reg] ?? 0.0,
          scCost: tierSc[2]?[reg] ?? 0.0,
        );
        tier3Map[reg] = RegionalCasteCost(
          oebcCost: tierOebc[3]?[reg] ?? 0.0,
          scCost: tierSc[3]?[reg] ?? 0.0,
        );
      }
      tierRows.add(
        AbstractCostTierRow(
          label: 'Cost of I to VIII Std $itemTypeLabel',
          regionalCosts: tier1Map,
        ),
      );
      tierRows.add(
        AbstractCostTierRow(
          label: 'Cost of IX & X Std $itemTypeLabel',
          regionalCosts: tier2Map,
        ),
      );
      tierRows.add(
        AbstractCostTierRow(
          label: 'Cost of XI & XII Std $itemTypeLabel',
          regionalCosts: tier3Map,
        ),
      );
    }

    final grossRegional = <String, RegionalCasteCost>{};
    for (var reg in regions) {
      double oSum = 0;
      double sSum = 0;
      for (var t in tierRows) {
        final c = t.regionalCosts[reg];
        if (c != null) {
          oSum += c.oebcCost;
          sSum += c.scCost;
        }
      }
      grossRegional[reg] = RegionalCasteCost(oebcCost: oSum, scCost: sSum);
    }

    final discountRegional = <String, RegionalCasteCost>{};
    final netRegional = <String, RegionalCasteCost>{};
    for (var reg in regions) {
      final g = grossRegional[reg]!;
      final dO = g.oebcCost * (discountPct / 100.0);
      final dS = g.scCost * (discountPct / 100.0);
      discountRegional[reg] = RegionalCasteCost(oebcCost: dO, scCost: dS);
      netRegional[reg] = RegionalCasteCost(
        oebcCost: g.oebcCost - dO,
        scCost: g.scCost - dS,
      );
    }

    final discountLabel = discountPct > 0
        ? 'Less Discount @ ${discountPct.toStringAsFixed(0)}%'
        : 'Less Discount @ 0%';

    final discountRow = AbstractCostTierRow(
      label: discountLabel,
      regionalCosts: discountRegional,
      isDiscountRow: true,
    );

    final grandTotalRow = AbstractCostTierRow(
      label: 'GRAND TOTAL',
      regionalCosts: netRegional,
      isGrandTotalRow: true,
    );

    double roundToUnit(double val) {
      if (val <= 0) return 0.0;
      if (roundingUnit <= 1) return val.roundToDouble();
      return (val / roundingUnit).ceil() * roundingUnit.toDouble();
    }

    final officerConfigs = [
      {
        'sl': 1,
        'reg': 'Puducherry',
        'desig': 'Junior Accounts Officer, DSE, Puducherry',
      },
      {
        'sl': 2,
        'reg': 'Karaikal',
        'desig': 'Chief Educational Officer, Karaikal',
      },
      {'sl': 3, 'reg': 'Mahe', 'desig': 'Chief Educational Officer, Mahe'},
      {'sl': 4, 'reg': 'Yanam', 'desig': 'Delegate to DSE, Yanam'},
    ];

    final officerRows = <InspectingOfficerRow>[];
    double sumActOebc = 0;
    double sumActSc = 0;
    double sumRndOebc = 0;
    double sumRndSc = 0;

    for (var cfg in officerConfigs) {
      final reg = cfg['reg'] as String;
      final net = netRegional[reg] ?? const RegionalCasteCost();
      final actO = net.oebcCost;
      final actS = net.scCost;
      final rndO = roundToUnit(actO);
      final rndS = roundToUnit(actS);

      sumActOebc += actO;
      sumActSc += actS;
      sumRndOebc += rndO;
      sumRndSc += rndS;

      officerRows.add(
        InspectingOfficerRow(
          slNo: cfg['sl'] as int,
          designation: cfg['desig'] as String,
          regionName: reg,
          actualOebc: actO,
          actualSc: actS,
          roundedOebc: rndO,
          roundedSc: rndS,
        ),
      );
    }

    final officerGrandTotalRow = InspectingOfficerRow(
      slNo: 0,
      designation: 'Grand total Rs.',
      regionName: 'All Regions',
      actualOebc: sumActOebc,
      actualSc: sumActSc,
      roundedOebc: sumRndOebc,
      roundedSc: sumRndSc,
    );

    return SchemeFinancialAbstractStatement(
      category: category,
      academicYearName: ayName,
      discountPct: discountPct,
      roundingUnit: roundingUnit,
      tierRows: tierRows,
      discountRow: discountRow,
      grandTotalRow: grandTotalRow,
      officerRows: officerRows,
      officerGrandTotalRow: officerGrandTotalRow,
    );
  }

  /// ---------------------------------------------------------------------------
  /// 23. MASTER ITEM-WISE INDENT STATEMENT (DUAL VIEW: 32-ROW MATRIX & LEDGER)
  /// ---------------------------------------------------------------------------
  Future<ItemWiseIndentReportData> generateItemWiseIndentReportData({
    required int academicYearId,
    required ItemWiseCategory category,
    double bufferPct = 3.0,
    String regionFilter = 'All Regions',
    String schoolTypeFilter = 'All School Types',
    bool isActual = false,
  }) async {
    await _dbHelper.ensureSchoolBenefitSchemaPublic();
    await _dbHelper.ensureUniformSchemaPublic();
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);

    // 1. Fetch Class Levels
    final classLevels = await db.query(
      'class_levels',
      orderBy: 'display_order ASC',
    );
    final Map<int, String> classIdToName = {};
    final Map<String, int> classNameToId = {};
    final Map<int, int> classIdToDisplayOrder = {};
    for (var cl in classLevels) {
      final id = cl['id'] as int;
      final name = (cl['name'] as String).trim();
      final dOrder = (cl['display_order'] as num? ?? 999).toInt();
      classIdToName[id] = name;
      classNameToId[name.toLowerCase()] = id;
      classNameToId[name.toLowerCase().replaceAll(' ', '')] = id;
      classIdToDisplayOrder[id] = dOrder;
    }

    // Standard string helper
    String getStdCode(String rawName) {
      String s = rawName
          .replaceAll('Class ', '')
          .replaceAll('Class', '')
          .trim();
      if (s == '1') return 'I';
      if (s == '2') return 'II';
      if (s == '3') return 'III';
      if (s == '4') return 'IV';
      if (s == '5') return 'V';
      if (s == '6') return 'VI';
      if (s == '7') return 'VII';
      if (s == '8') return 'VIII';
      if (s == '9') return 'IX';
      if (s == '10') return 'X';
      if (s == '11') return 'XI';
      if (s == '12') return 'XII';
      return s;
    }

    // 2. Fetch Student Census aggregated by Class, Management, Caste & Gender
    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual
        ? 'actual_caste_student_counts'
        : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    String censusSql = '''
      SELECT 
        sc.class_level_id,
        cl.name as class_name,
        COALESCE(cc.code, 'OEBC') as caste_code,
        s.management_type,
        r.name as region_name,
        COALESCE(sbs.cursive_notebook_enabled, 1) as cursive_notebook_enabled,
        sbs.cursive_notebook_classes,
        COALESCE(sbs.exercise_notebook_enabled, 1) as exercise_notebook_enabled,
        sbs.exercise_notebook_classes,
        COALESCE(sbs.uniform_enabled, 1) as uniform_enabled,
        sbs.uniform_classes,
        SUM(COALESCE(csc.boys_count, sc.boys_count, 0)) as boys,
        SUM(COALESCE(csc.girls_count, sc.girls_count, 0)) as girls
      FROM $scTable sc
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN school_benefit_settings sbs ON sbs.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      LEFT JOIN $cscTable csc ON csc.$cscFk = sc.id
      LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
      WHERE sc.academic_year_id = ?
    ''';
    List<dynamic> censusArgs = [academicYearId];
    if (regionFilter != 'All Regions' && regionFilter.isNotEmpty) {
      censusSql += ' AND UPPER(TRIM(r.name)) = UPPER(TRIM(?))';
      censusArgs.add(regionFilter);
    }
    if (schoolTypeFilter != 'All School Types' && schoolTypeFilter.isNotEmpty) {
      censusSql += ' AND LOWER(s.management_type) LIKE ?';
      censusArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }
    censusSql += '''
      GROUP BY sc.class_level_id, cl.name, cc.code, s.management_type, r.name,
               sbs.cursive_notebook_enabled, sbs.cursive_notebook_classes,
               sbs.exercise_notebook_enabled, sbs.exercise_notebook_classes,
               sbs.uniform_enabled, sbs.uniform_classes
    ''';

    final censusRows = await db.rawQuery(censusSql, censusArgs);

    // Class demographics container: classId -> { 'oebc_b_govt': int, 'oebc_b_aided': int, ... }
    final Map<int, Map<String, int>> classDemoCounts = {};
    for (var r in censusRows) {
      final cId = r['class_level_id'] as int;
      final cName = (r['class_name'] as String? ?? '').trim();
      final caste = (r['caste_code'] as String? ?? '').toUpperCase();
      final mgmt = (r['management_type'] as String? ?? '').toLowerCase();
      final isAided = mgmt.contains('aided');
      final boys = (r['boys'] as num?)?.toInt() ?? 0;
      final girls = (r['girls'] as num?)?.toInt() ?? 0;

      // School benefit check based on category
      if (category == ItemWiseCategory.exerciseNotebooks) {
        if ((r['exercise_notebook_enabled'] as int? ?? 1) == 0) continue;
        if (!_isClassEligibleForSchool(r['exercise_notebook_classes'] as String?, cName)) continue;
      } else if (category == ItemWiseCategory.cursiveNotebooks) {
        if ((r['cursive_notebook_enabled'] as int? ?? 1) == 0) continue;
        if (!_isClassEligibleForSchool(r['cursive_notebook_classes'] as String?, cName)) continue;
      } else if (category == ItemWiseCategory.uniforms) {
        if ((r['uniform_enabled'] as int? ?? 1) == 0) continue;
        if (!_isClassEligibleForSchool(r['uniform_classes'] as String?, cName)) continue;
      }

      classDemoCounts[cId] ??= {
        'oebc_b_govt': 0,
        'oebc_b_aided': 0,
        'oebc_g_govt': 0,
        'oebc_g_aided': 0,
        'sc_b_govt': 0,
        'sc_b_aided': 0,
        'sc_g_govt': 0,
        'sc_g_aided': 0,
      };

      final isSc = caste.contains('SC');
      if (isSc) {
        if (isAided) {
          classDemoCounts[cId]!['sc_b_aided'] = (classDemoCounts[cId]!['sc_b_aided'] ?? 0) + boys;
          classDemoCounts[cId]!['sc_g_aided'] = (classDemoCounts[cId]!['sc_g_aided'] ?? 0) + girls;
        } else {
          classDemoCounts[cId]!['sc_b_govt'] = (classDemoCounts[cId]!['sc_b_govt'] ?? 0) + boys;
          classDemoCounts[cId]!['sc_g_govt'] = (classDemoCounts[cId]!['sc_g_govt'] ?? 0) + girls;
        }
      } else {
        if (isAided) {
          classDemoCounts[cId]!['oebc_b_aided'] = (classDemoCounts[cId]!['oebc_b_aided'] ?? 0) + boys;
          classDemoCounts[cId]!['oebc_g_aided'] = (classDemoCounts[cId]!['oebc_g_aided'] ?? 0) + girls;
        } else {
          classDemoCounts[cId]!['oebc_b_govt'] = (classDemoCounts[cId]!['oebc_b_govt'] ?? 0) + boys;
          classDemoCounts[cId]!['oebc_g_govt'] = (classDemoCounts[cId]!['oebc_g_govt'] ?? 0) + girls;
        }
      }
    }

    // 3. Central & Zonal Warehouse Stock Maps
    final String schemeKey = (category == ItemWiseCategory.exerciseNotebooks ||
            category == ItemWiseCategory.cursiveNotebooks)
        ? 'NOTEBOOK'
        : (category == ItemWiseCategory.samacheer
            ? 'SAMACHEER'
            : (category == ItemWiseCategory.ncert
                ? 'NCERT'
                : (category == ItemWiseCategory.vocationalTextbooks ? 'VOCATIONAL' : 'UNIFORM')));

    final Map<int, int> warehouseStockMap = {};
    try {
      String stockSql = 'SELECT item_id, opening_stock, received_stock FROM warehouse_stock_entries WHERE academic_year_id = ? AND scheme_type = ?';
      final List<dynamic> stockArgs = [academicYearId, schemeKey];
      if (regionFilter != 'All Regions' && regionFilter.isNotEmpty) {
        stockSql += ' AND UPPER(TRIM(region_name)) = UPPER(TRIM(?))';
        stockArgs.add(regionFilter);
      }
      final stockRows = await db.rawQuery(stockSql, stockArgs);
      for (var sr in stockRows) {
        final itemId = sr['item_id'] as int;
        final op = (sr['opening_stock'] as num? ?? 0).toInt();
        final rec = (sr['received_stock'] as num? ?? 0).toInt();
        warehouseStockMap[itemId] = (warehouseStockMap[itemId] ?? 0) + op + rec;
      }
    } catch (_) {}

    final Map<int, int> zonalStockMap = {};
    try {
      final zRows = await db.rawQuery('''
        SELECT zhse.item_id, SUM(COALESCE(zhse.opening_stock, 0) + COALESCE(zhse.allocated_stock, 0)) as total_stock
        FROM zone_head_stock_entries zhse
        JOIN zones z ON zhse.zone_id = z.id
        JOIN regions r ON z.region_id = r.id
        WHERE zhse.academic_year_id = ? AND zhse.scheme_type = ?
        ${(regionFilter != 'All Regions' && regionFilter.isNotEmpty) ? "AND UPPER(TRIM(r.name)) = UPPER(TRIM('$regionFilter'))" : ""}
        GROUP BY zhse.item_id
      ''', [academicYearId, schemeKey]);
      for (var zr in zRows) {
        final itemId = zr['item_id'] as int;
        final total = (zr['total_stock'] as num? ?? 0).toInt();
        zonalStockMap[itemId] = (zonalStockMap[itemId] ?? 0) + total;
      }
    } catch (_) {}

    // Stream-Pool Decomposition for Higher Secondary (Classes 11 & 12)
    // Dynamically derive Accountancy stream demographic counts from database
    // Virtual IDs: 45 = Class 11 (Acc), 46 = Class 12 (Acc)
    Map<String, dynamic> accRegCounts = {};
    try {
      final accItemRows = await db.rawQuery(
        "SELECT elective_region_counts FROM notebook_items WHERE code = 'E_ACC_ACCTS' LIMIT 1",
      );
      if (accItemRows.isNotEmpty) {
        final rawJson = accItemRows.first['elective_region_counts'] as String?;
        if (rawJson != null && rawJson.isNotEmpty) {
          final decoded = jsonDecode(rawJson);
          if (decoded is Map<String, dynamic>) {
            accRegCounts = decoded;
          }
        }
      }
    } catch (_) {}

    final Map<int, Map<String, int>> dynamicAccCounts = {
      41: {
        'oebc_b_govt': 0,
        'oebc_b_aided': 0,
        'oebc_g_govt': 0,
        'oebc_g_aided': 0,
        'sc_b_govt': 0,
        'sc_b_aided': 0,
        'sc_g_govt': 0,
        'sc_g_aided': 0,
      },
      42: {
        'oebc_b_govt': 0,
        'oebc_b_aided': 0,
        'oebc_g_govt': 0,
        'oebc_g_aided': 0,
        'sc_b_govt': 0,
        'sc_b_aided': 0,
        'sc_g_govt': 0,
        'sc_g_aided': 0,
      },
    };

    if (accRegCounts.isNotEmpty) {
      for (var r in censusRows) {
        final cId = r['class_level_id'] as int;
        if (cId != 41 && cId != 42) continue;

        final regName =
            (r['region_name'] as String? ?? '').trim().toLowerCase();
        if (regionFilter != 'All Regions' &&
            regionFilter.isNotEmpty &&
            !regName.contains(regionFilter.toLowerCase())) {
          continue;
        }

        final mgmt = (r['management_type'] as String? ?? '').toLowerCase();
        final isAided = mgmt.contains('aided');
        final isSc =
            (r['caste_code'] as String? ?? '').toUpperCase().contains('SC');
        final b = (r['boys'] as num?)?.toInt() ?? 0;
        final g = (r['girls'] as num?)?.toInt() ?? 0;
        final tot = b + g;
        if (tot <= 0) continue;

        int cGen = 0;
        int cAcc = 0;
        for (var entry in accRegCounts.entries) {
          if (entry.key.toLowerCase().contains(regName) ||
              regName.contains(entry.key.toLowerCase())) {
            final v = entry.value as Map<String, dynamic>?;
            if (v != null) {
              if (cId == 41) {
                cGen = (v['class_11'] as num? ?? 0).toInt();
                cAcc = (v['class_11_acc'] as num? ?? 0).toInt();
              } else if (cId == 42) {
                cGen = (v['class_12'] as num? ?? 0).toInt();
                cAcc = (v['class_12_acc'] as num? ?? 0).toInt();
              }
            }
            break;
          }
        }

        final totCat = cGen + cAcc;
        final double ratio = totCat > 0 ? (cAcc / totCat) : 0.0;
        final int accTot = (tot * ratio).round();
        if (accTot <= 0) continue;

        final int accB = tot > 0 ? (b / tot * accTot).round() : 0;
        final int accG = accTot - accB;

        final targetMap = dynamicAccCounts[cId]!;
        if (isSc) {
          if (isAided) {
            targetMap['sc_b_aided'] = targetMap['sc_b_aided']! + accB;
            targetMap['sc_g_aided'] = targetMap['sc_g_aided']! + accG;
          } else {
            targetMap['sc_b_govt'] = targetMap['sc_b_govt']! + accB;
            targetMap['sc_g_govt'] = targetMap['sc_g_govt']! + accG;
          }
        } else {
          if (isAided) {
            targetMap['oebc_b_aided'] = targetMap['oebc_b_aided']! + accB;
            targetMap['oebc_g_aided'] = targetMap['oebc_g_aided']! + accG;
          } else {
            targetMap['oebc_b_govt'] = targetMap['oebc_b_govt']! + accB;
            targetMap['oebc_g_govt'] = targetMap['oebc_g_govt']! + accG;
          }
        }
      }
    }

    if (classDemoCounts.containsKey(41)) {
      final d11 = classDemoCounts[41]!;
      final acc11 = dynamicAccCounts[41]!;
      classDemoCounts[45] = Map<String, int>.from(acc11);

      // Subtract Accountancy from Class 11 General pool
      for (var k in acc11.keys) {
        d11[k] = (d11[k] ?? 0) - acc11[k]!;
      }
    }

    if (classDemoCounts.containsKey(42)) {
      final d12 = classDemoCounts[42]!;
      final acc12 = dynamicAccCounts[42]!;
      classDemoCounts[46] = Map<String, int>.from(acc12);

      // Subtract Accountancy from Class 12 General pool
      for (var k in acc12.keys) {
        d12[k] = (d12[k] ?? 0) - acc12[k]!;
      }
    }

    // 4. Construct Columns & Item Specifications
    final List<ItemWiseColumnItem> columns = [];
    // Helper maps to hold item calculation metadata: columnKey -> metadata
    final Map<String, Map<String, dynamic>> itemMeta = {};

    if (category == ItemWiseCategory.exerciseNotebooks ||
        category == ItemWiseCategory.cursiveNotebooks) {
      final String typeFilter =
          category == ItemWiseCategory.exerciseNotebooks ? 'Exercise' : 'Cursive';
      final nbRows = await db.rawQuery('''
        SELECT n.*, cl.name as class_name, cl.display_order
        FROM notebook_items n
        JOIN class_levels cl ON n.class_level_id = cl.id
        WHERE LOWER(n.type) = LOWER(?)
          AND (n.id IN (SELECT DISTINCT notebook_item_id FROM notebook_configurations WHERE class_level_id NOT IN (45, 46)) OR n.code = 'E_ACC_ACCTS')
        ORDER BY cl.display_order ASC, n.name ASC, n.code ASC
      ''', [typeFilter]);

      final configRes = await db.query('notebook_configurations');
      final Map<String, int> nbConfigQty = {};
      for (var cfg in configRes) {
        final nId = cfg['notebook_item_id'] as int;
        final cId = cfg['class_level_id'] as int;
        nbConfigQty['$nId-$cId'] = (cfg['quantity_per_student'] as int? ?? 1);
      }

      String formatStandardRange(List<int> classIds) {
        if (classIds.isEmpty) return '';
        final cleanIds = classIds.where((id) => id != 45 && id != 46).toList();
        if (cleanIds.isEmpty) {
          final has45 = classIds.contains(45);
          final has46 = classIds.contains(46);
          if (has45 && has46) return 'XI & XII (Acc)';
          if (has45) return 'XI (Acc)';
          if (has46) return 'XII (Acc)';
        }

        final names = cleanIds
            .map((id) => (classIdToName[id] ?? '').toLowerCase())
            .toList();
        final hasLkg = names.any((n) => n.contains('lkg'));
        final hasUkg = names.any((n) => n.contains('ukg'));
        final has1 = names.any((n) => n == 'class 1' || n == '1');
        final has5 = names.any((n) => n == 'class 5' || n == '5');
        final has8 = names.any((n) => n == 'class 8' || n == '8');
        final has12 = names.any((n) => n == 'class 12' || n == '12');

        if (hasLkg && has12) return 'LKG to XII';
        if (hasLkg && has8) return 'LKG to VIII';
        if (hasLkg && hasUkg && cleanIds.length == 2) return 'LKG & UKG';
        if (has1 && has5 && cleanIds.length == 5) return 'I to V';
        if (has1 && has8 && cleanIds.length == 8) return 'I to VIII';

        final codes = cleanIds
            .map((id) => getStdCode(classIdToName[id] ?? ''))
            .toList();
        if (codes.length <= 2) return codes.join(' & ');
        return '${codes.first} to ${codes.last}';
      }

      int orderCounter = 1;
      for (var nb in nbRows) {
        final nbId = nb['id'] as int;
        final code = (nb['code'] as String? ?? '').trim();
        final name = (nb['name'] as String? ?? '').trim();
        final type = (nb['type'] as String? ?? 'Exercise').trim();
        final ruling = (nb['ruling_type'] as String? ?? '').trim();
        final pages = (nb['page_count'] as int? ?? 80);
        final rate = (nb['rate'] as num?)?.toDouble() ?? 25.0;
        final pClassId = nb['class_level_id'] as int;
        final pClassName = classIdToName[pClassId] ?? 'Class';
        final appClassesStr = (nb['applicable_classes'] as String? ?? pClassName).toLowerCase();

        // Identify all classes where this notebook item is configured
        final configuredClassIds = configRes
            .where((cfg) => (cfg['notebook_item_id'] as int) == nbId)
            .map((cfg) => cfg['class_level_id'] as int)
            .toList();
        if (configuredClassIds.isEmpty) {
          configuredClassIds.add(pClassId);
        }

        final bool has11 = configuredClassIds.any((cId) =>
            (classIdToName[cId] ?? '').toLowerCase().contains('11') ||
            cId == 41 || cId == 45);
        final bool has12 = configuredClassIds.any((cId) =>
            (classIdToName[cId] ?? '').toLowerCase().contains('12') ||
            cId == 42 || cId == 46);
        final bool isHsOnly = configuredClassIds.isNotEmpty &&
            configuredClassIds.every((cId) {
              final nm = (classIdToName[cId] ?? '').toLowerCase();
              return cId == 41 || cId == 42 || cId == 45 || cId == 46 || nm.contains('11') || nm.contains('12');
            });
        final isElec = (nb['is_elective'] as int? ?? 0) == 1 && isHsOnly;
        final elecRegionCounts = (nb['elective_region_counts'] as String?)?.trim();
        final c11Flat = (nb['class_11_count'] as num? ?? 0).toInt();
        final c12Flat = (nb['class_12_count'] as num? ?? 0).toInt();

        final bool shouldSplitHs = has11 &&
            has12 &&
            isHsOnly &&
            (code == 'E_ACC_ACCTS' ||
                (isElec &&
                    elecRegionCounts != null &&
                    elecRegionCounts.isNotEmpty &&
                    elecRegionCounts != '{}'));

        if (shouldSplitHs) {
          // Split into XI and XII columns (specifically for E_ACC_ACCTS)
          final c11Id = 45; // Class 11 (Acc)
          final c12Id = 46; // Class 12 (Acc)

          final cids11 = [45];
          final cids12 = [46];

          final key11 = '${nbId}_XI';
          columns.add(ItemWiseColumnItem(
            key: key11,
            code: code,
            title: name,
            specification: '$type, $ruling, $pages Pages',
            standard: 'XI',
            unit: 'Copies',
            rate: rate,
            displayOrder: orderCounter++,
          ));
          itemMeta[key11] = {
            'itemId': nbId,
            'classId': c11Id,
            'classIds': cids11,
            'classMultipliers': {
              45: nbConfigQty['$nbId-45'] ?? (nbConfigQty['$nbId-41'] ?? 1),
            },
            'rate': rate,
            'qtyPerStudent': nbConfigQty['$nbId-45'] ?? (nbConfigQty['$nbId-41'] ?? 1),
            'isElective': true,
            'elecCounts': elecRegionCounts,
            'flatCount': c11Flat,
            'targetStream': '11',
          };

          final key12 = '${nbId}_XII';
          columns.add(ItemWiseColumnItem(
            key: key12,
            code: code,
            title: name,
            specification: '$type, $ruling, $pages Pages',
            standard: 'XII',
            unit: 'Copies',
            rate: rate,
            displayOrder: orderCounter++,
          ));
          itemMeta[key12] = {
            'itemId': nbId,
            'classId': c12Id,
            'classIds': cids12,
            'classMultipliers': {
              46: nbConfigQty['$nbId-46'] ?? (nbConfigQty['$nbId-42'] ?? 1),
            },
            'rate': rate,
            'qtyPerStudent': nbConfigQty['$nbId-46'] ?? (nbConfigQty['$nbId-42'] ?? 1),
            'isElective': true,
            'elecCounts': elecRegionCounts,
            'flatCount': c12Flat,
            'targetStream': '12',
          };
        } else {
          final key = '${nbId}';
          // If configured for Class 11 (41) and not explicitly set for 45, automatically include 45 so full standard is covered
          if (configuredClassIds.contains(41) && !configuredClassIds.contains(45)) {
            configuredClassIds.add(45);
          }
          // If configured for Class 12 (42) and not explicitly set for 46, automatically include 46 so full standard is covered
          if (configuredClassIds.contains(42) && !configuredClassIds.contains(46)) {
            configuredClassIds.add(46);
          }
          final stdCode = formatStandardRange(configuredClassIds);
          columns.add(ItemWiseColumnItem(
            key: key,
            code: code,
            title: name,
            specification: '$type, $ruling, $pages Pages',
            standard: stdCode.isNotEmpty ? stdCode : getStdCode(pClassName),
            unit: 'Copies',
            rate: rate,
            displayOrder: orderCounter++,
          ));
          itemMeta[key] = {
            'itemId': nbId,
            'classId': pClassId,
            'classIds': configuredClassIds,
            'classMultipliers': {
              for (var cId in configuredClassIds)
                cId: nbConfigQty['$nbId-$cId'] ??
                    (cId == 45
                        ? (nbConfigQty['$nbId-41'] ?? 1)
                        : (cId == 46
                            ? (nbConfigQty['$nbId-42'] ?? 1)
                            : 1)),
            },
            'rate': rate,
            'qtyPerStudent': nbConfigQty['$nbId-$pClassId'] ?? 1,
            'isElective': false,
            'elecCounts': elecRegionCounts,
            'flatCount': (has11 && has12)
                ? (c11Flat + c12Flat)
                : (has11 ? c11Flat : (has12 ? c12Flat : 0)),
            'targetStream':
                (has11 && has12) ? 'ALL' : (has11 ? '11' : (has12 ? '12' : 'ALL')),
          };
        }
      }
    } else if (category == ItemWiseCategory.samacheer ||
        category == ItemWiseCategory.ncert ||
        category == ItemWiseCategory.vocationalTextbooks) {
      final syllabusStr = category == ItemWiseCategory.samacheer
          ? 'SAMACHEER'
          : (category == ItemWiseCategory.ncert ? 'NCERT' : 'VOCATIONAL');
      final isVocationalCat = category == ItemWiseCategory.vocationalTextbooks;
      final tbRows = await db.rawQuery(
        isVocationalCat
            ? '''
        SELECT t.*, cl.name as class_name, cl.display_order
        FROM textbooks t
        JOIN class_levels cl ON t.class_level_id = cl.id
        WHERE (UPPER(t.syllabus) = 'VOCATIONAL' OR COALESCE(t.is_vocational, 0) = 1)
        ORDER BY cl.display_order ASC, t.code ASC, t.name ASC
        '''
            : '''
        SELECT t.*, cl.name as class_name, cl.display_order
        FROM textbooks t
        JOIN class_levels cl ON t.class_level_id = cl.id
        WHERE UPPER(t.syllabus) = ?
        ORDER BY cl.display_order ASC, t.code ASC, t.name ASC
      ''',
        isVocationalCat ? [] : [syllabusStr],
      );

      int orderCounter = 1;
      for (var tb in tbRows) {
        final tbId = tb['id'] as int;
        final code = (tb['code'] as String? ?? '').trim();
        final name = (tb['name'] as String? ?? '').trim();
        final subject = (tb['subject'] as String? ?? '').trim();
        final medium = (tb['medium'] as String? ?? '').trim();
        final price = (tb['price'] as num?)?.toDouble() ?? 0.0;
        final classId = tb['class_level_id'] as int;
        final className = classIdToName[classId] ?? 'Class';
        final stdCode = getStdCode(className);

        final key = 'tb_${tbId}';
        columns.add(ItemWiseColumnItem(
          key: key,
          code: code,
          title: name,
          specification: '$subject ($medium)',
          standard: stdCode,
          unit: 'Copies',
          rate: price,
          displayOrder: orderCounter++,
        ));
        itemMeta[key] = {
          'itemId': tbId,
          'classId': classId,
          'rate': price,
          'qtyPerStudent': 1,
          'isElective': false,
        };
      }
    } else if (category == ItemWiseCategory.uniforms) {
      final uiRows = await db.query('uniform_items', orderBy: 'id ASC');
      int orderCounter = 1;

      final ucAvgRows = await db.rawQuery('''
        SELECT uniform_item_id, AVG(meter) as avg_meter
        FROM uniform_configurations
        GROUP BY uniform_item_id
      ''');
      final Map<int, double> itemAvgMeter = {
        for (var r in ucAvgRows)
          r['uniform_item_id'] as int:
              ((r['avg_meter'] as num?)?.toDouble() ?? 0.0) * 2.0,
      };

      if (uiRows.isNotEmpty) {
        for (var ui in uiRows) {
          final uId = ui['id'] as int;
          final name = (ui['name'] as String? ?? '').trim();
          final code = (ui['code'] as String? ?? '').trim();
          final desc = (ui['description'] as String? ??
                  ui['item_type'] as String? ??
                  'Garment')
              .trim();
          final rate = (ui['rate_per_meter'] as num?)?.toDouble() ?? 0.0;
          final unit = (ui['unit'] as String? ?? 'Meters').trim();

          final key = 'uni_${uId}';
          final isBoysOnly = name.toLowerCase().contains('boy') ||
              name.toLowerCase().contains('shirting') ||
              name.toLowerCase().contains('suiting');
          final isGirlsOnly = name.toLowerCase().contains('girl') ||
              name.toLowerCase().contains('skirt') ||
              name.toLowerCase().contains('salwar') ||
              name.toLowerCase().contains('chudi');

          columns.add(ItemWiseColumnItem(
            key: key,
            code: code,
            title: name,
            specification: desc,
            standard: 'I to XII',
            unit: unit,
            rate: rate,
            displayOrder: orderCounter++,
          ));
          itemMeta[key] = {
            'itemId': uId,
            'rate': rate,
            'unit': unit,
            'isBoysOnly': isBoysOnly,
            'isGirlsOnly': isGirlsOnly,
            'meterPerStudent': unit.toLowerCase().contains('meter')
                ? (itemAvgMeter[uId] ?? 0.0)
                : 1.0,
          };
        }
      }
    }

    // Pre-calculate vocational distribution beneficiaries if category is vocationalTextbooks
    final Map<int, Map<String, int>> vocationalItemBeneficiaries = {};
    if (category == ItemWiseCategory.vocationalTextbooks) {
      try {
        final vDistRows = await db.rawQuery('''
          SELECT td.textbook_id, s.management_type,
                 SUM(COALESCE(td.sc_beneficiaries, 0)) as sc_beneficiaries,
                 SUM(COALESCE(td.oebc_beneficiaries, 0)) as oebc_beneficiaries
          FROM textbook_distributions td
          JOIN schools s ON td.school_id = s.id
          JOIN textbooks t ON td.textbook_id = t.id
          WHERE td.academic_year_id = ? AND (UPPER(t.syllabus) = 'VOCATIONAL' OR COALESCE(t.is_vocational, 0) = 1)
          GROUP BY td.textbook_id, s.management_type
        ''', [academicYearId]);
        for (var vr in vDistRows) {
          final tbId = vr['textbook_id'] as int;
          final mgmt = (vr['management_type'] as String? ?? '').toLowerCase();
          final isAided = mgmt.contains('aided');
          final sc = (vr['sc_beneficiaries'] as num? ?? 0).toInt();
          final oebc = (vr['oebc_beneficiaries'] as num? ?? 0).toInt();
          final map = vocationalItemBeneficiaries.putIfAbsent(tbId, () => {
            'oebc_b_govt': 0, 'oebc_b_aided': 0, 'oebc_g_govt': 0, 'oebc_g_aided': 0,
            'sc_b_govt': 0, 'sc_b_aided': 0, 'sc_g_govt': 0, 'sc_g_aided': 0,
          });
          final oebcB = (oebc / 2.0).round();
          final oebcG = oebc - oebcB;
          final scB = (sc / 2.0).round();
          final scG = sc - scB;
          if (isAided) {
            map['oebc_b_aided'] = map['oebc_b_aided']! + oebcB;
            map['oebc_g_aided'] = map['oebc_g_aided']! + oebcG;
            map['sc_b_aided'] = map['sc_b_aided']! + scB;
            map['sc_g_aided'] = map['sc_g_aided']! + scG;
          } else {
            map['oebc_b_govt'] = map['oebc_b_govt']! + oebcB;
            map['oebc_g_govt'] = map['oebc_g_govt']! + oebcG;
            map['sc_b_govt'] = map['sc_b_govt']! + scB;
            map['sc_g_govt'] = map['sc_g_govt']! + scG;
          }
        }
      } catch (_) {}
    }

    // 5. Helper function to compute beneficiaries for an item across the 4 demographic segments
    // Returns: { 'oebc_b_govt': int, 'oebc_b_aided': int, 'oebc_g_govt': int, ... }
    Map<String, int> computeItemBeneficiaries(String colKey) {
      final meta = itemMeta[colKey] ?? {};
      final res = <String, int>{
        'oebc_b_govt': 0,
        'oebc_b_aided': 0,
        'oebc_g_govt': 0,
        'oebc_g_aided': 0,
        'sc_b_govt': 0,
        'sc_b_aided': 0,
        'sc_g_govt': 0,
        'sc_g_aided': 0,
      };

      if (category == ItemWiseCategory.vocationalTextbooks) {
        final tbId = meta['tbId'] as int?;
        if (tbId != null && vocationalItemBeneficiaries.containsKey(tbId)) {
          return Map<String, int>.from(vocationalItemBeneficiaries[tbId]!);
        }
        return res;
      }

      if (category == ItemWiseCategory.uniforms) {
        final bool isBoysOnly = meta['isBoysOnly'] as bool? ?? false;
        final bool isGirlsOnly = meta['isGirlsOnly'] as bool? ?? false;

        for (var cDemo in classDemoCounts.values) {
          if (!isGirlsOnly) {
            res['oebc_b_govt'] = res['oebc_b_govt']! + (cDemo['oebc_b_govt'] ?? 0);
            res['oebc_b_aided'] = res['oebc_b_aided']! + (cDemo['oebc_b_aided'] ?? 0);
            res['sc_b_govt'] = res['sc_b_govt']! + (cDemo['sc_b_govt'] ?? 0);
            res['sc_b_aided'] = res['sc_b_aided']! + (cDemo['sc_b_aided'] ?? 0);
          }
          if (!isBoysOnly) {
            res['oebc_g_govt'] = res['oebc_g_govt']! + (cDemo['oebc_g_govt'] ?? 0);
            res['oebc_g_aided'] = res['oebc_g_aided']! + (cDemo['oebc_g_aided'] ?? 0);
            res['sc_g_govt'] = res['sc_g_govt']! + (cDemo['sc_g_govt'] ?? 0);
            res['sc_g_aided'] = res['sc_g_aided']! + (cDemo['sc_g_aided'] ?? 0);
          }
        }
        return res;
      }

      // For Notebooks & Textbooks:
      final List<int> targetClassIds = (meta['classIds'] as List<int>?) ??
          (meta['classId'] != null ? [meta['classId'] as int] : []);
      if (targetClassIds.isEmpty) {
        return res;
      }

      final int primaryCId = meta['classId'] as int? ?? targetClassIds.first;
      final cDemoPrimary = classDemoCounts[primaryCId] ?? {};
      final bool isElec = meta['isElective'] as bool? ?? false;
      final int flatCount = meta['flatCount'] as int? ?? 0;
      final String targetStream = meta['targetStream'] as String? ?? 'ALL';
      final String? elecCounts = meta['elecCounts'] as String?;

      if (isElec) {
        // Dynamically compute elective/stream beneficiaries from censusRows and regional catalog counts
        Map<String, dynamic> regCountsMap = {};
        if (elecCounts != null && elecCounts.isNotEmpty) {
          try {
            final decoded = jsonDecode(elecCounts);
            if (decoded is Map<String, dynamic>) {
              regCountsMap = decoded;
            }
          } catch (_) {}
        }

        for (var r in censusRows) {
          final cId = r['class_level_id'] as int;
          if (targetStream == '11' && cId != 41) continue;
          if (targetStream == '12' && cId != 42) continue;
          if (targetStream == 'ALL' && cId != 41 && cId != 42) continue;

          final cName = (r['class_name'] as String? ?? '').trim();
          if ((r['exercise_notebook_enabled'] as int? ?? 1) == 0) continue;
          if (!_isClassEligibleForSchool(r['exercise_notebook_classes'] as String?, cName)) continue;

          final regName = (r['region_name'] as String? ?? '').trim().toLowerCase();
          if (regionFilter != 'All Regions' && regionFilter.isNotEmpty && !regName.contains(regionFilter.toLowerCase())) {
            continue;
          }

          final mgmt = (r['management_type'] as String? ?? '').toLowerCase();
          final isAided = mgmt.contains('aided');
          final isSc = (r['caste_code'] as String? ?? '').toUpperCase().contains('SC');
          final b = (r['boys'] as num?)?.toInt() ?? 0;
          final g = (r['girls'] as num?)?.toInt() ?? 0;
          final tot = b + g;
          if (tot <= 0) continue;

          // Find regional elective counts
          int cGen = 0;
          int cAcc = 0;
          for (var entry in regCountsMap.entries) {
            if (entry.key.toLowerCase().contains(regName) || regName.contains(entry.key.toLowerCase())) {
              final v = entry.value as Map<String, dynamic>?;
              if (v != null) {
                if (cId == 41) {
                  cGen = (v['class_11'] as num? ?? 0).toInt();
                  cAcc = (v['class_11_acc'] as num? ?? 0).toInt();
                } else if (cId == 42) {
                  cGen = (v['class_12'] as num? ?? 0).toInt();
                  cAcc = (v['class_12_acc'] as num? ?? 0).toInt();
                }
              }
              break;
            }
          }

          final totCat = cGen + cAcc;
          final double ratio = totCat > 0 ? (cAcc / totCat) : 0.5;
          final int accTot = (tot * ratio).round();
          if (accTot <= 0) continue;

          final int accB = tot > 0 ? (b / tot * accTot).round() : 0;
          final int accG = accTot - accB;

          if (isSc) {
            if (isAided) {
              res['sc_b_aided'] = res['sc_b_aided']! + accB;
              res['sc_g_aided'] = res['sc_g_aided']! + accG;
            } else {
              res['sc_b_govt'] = res['sc_b_govt']! + accB;
              res['sc_g_govt'] = res['sc_g_govt']! + accG;
            }
          } else {
            if (isAided) {
              res['oebc_b_aided'] = res['oebc_b_aided']! + accB;
              res['oebc_g_aided'] = res['oebc_g_aided']! + accG;
            } else {
              res['oebc_b_govt'] = res['oebc_b_govt']! + accB;
              res['oebc_g_govt'] = res['oebc_g_govt']! + accG;
            }
          }
        }
        return res;
      }

      // Standard direct census allocation across all applicable/configured classes
      for (var cId in targetClassIds) {
        final cDemo = classDemoCounts[cId];
        if (cDemo == null) continue;
        res['oebc_b_govt'] = res['oebc_b_govt']! + (cDemo['oebc_b_govt'] ?? 0);
        res['oebc_b_aided'] = res['oebc_b_aided']! + (cDemo['oebc_b_aided'] ?? 0);
        res['oebc_g_govt'] = res['oebc_g_govt']! + (cDemo['oebc_g_govt'] ?? 0);
        res['oebc_g_aided'] = res['oebc_g_aided']! + (cDemo['oebc_g_aided'] ?? 0);
        res['sc_b_govt'] = res['sc_b_govt']! + (cDemo['sc_b_govt'] ?? 0);
        res['sc_b_aided'] = res['sc_b_aided']! + (cDemo['sc_b_aided'] ?? 0);
        res['sc_g_govt'] = res['sc_g_govt']! + (cDemo['sc_g_govt'] ?? 0);
        res['sc_g_aided'] = res['sc_g_aided']! + (cDemo['sc_g_aided'] ?? 0);
      }
      return res;
    }

    // 6. Pre-calculate values for all columns across the 4 segments
    final Map<String, Map<String, int>> colBeneficiaries = {};
    for (var col in columns) {
      colBeneficiaries[col.key] = computeItemBeneficiaries(col.key);
    }

    final double bufferMultiplier = 1.0 + (bufferPct / 100.0);
    final String bufLabel = bufferPct.toStringAsFixed(1);
    final String demandUnitLabel =
        category == ItemWiseCategory.uniforms ? 'Mtrs / Units' : 'Copies';
    final String categoryPrefix = (category == ItemWiseCategory.exerciseNotebooks ||
            category == ItemWiseCategory.cursiveNotebooks)
        ? (category == ItemWiseCategory.exerciseNotebooks ? 'Exercise Notebooks' : 'Cursive')
        : (category == ItemWiseCategory.uniforms
            ? 'Uniforms'
            : (category == ItemWiseCategory.vocationalTextbooks ? 'Vocational Textbooks' : 'Textbooks'));

    // Matrix rows container
    final List<ItemWiseMatrixRow> matrixRows = [];
    final Map<String, num> totalNetDemandVals = {};
    final Map<String, num> bufferDemandVals = {};
    final Map<String, num> totalGrossDemandVals = {};
    final Map<String, num> netFreshProcurementVals = {};

    if (category != ItemWiseCategory.uniforms) {
      // ---------------------------------------------------------
      // TIER 1: OEBC BENEFICIARIES (GENERAL / NON-SC)
      // ---------------------------------------------------------
      final Map<String, num> govtOebcVals = {};
      final Map<String, num> aidedOebcVals = {};
      final Map<String, num> totOebcVals = {};
      final Map<String, num> oebcNetDemandVals = {};
      final Map<String, num> oebcNetCostVals = {};
      num totalGovtOebc = 0;
      num totalAidedOebc = 0;
      num totalTotOebc = 0;
      num totalOebcNetDemand = 0;
      num totalOebcNetCost = 0;

      for (var col in columns) {
        final b = colBeneficiaries[col.key]!;
        final g = (b['oebc_b_govt'] ?? 0) + (b['oebc_g_govt'] ?? 0);
        final a = (b['oebc_b_aided'] ?? 0) + (b['oebc_g_aided'] ?? 0);
        final tot = g + a;
        govtOebcVals[col.key] = g;
        aidedOebcVals[col.key] = a;
        totOebcVals[col.key] = tot;
        totalGovtOebc += g;
        totalAidedOebc += a;
        totalTotOebc += tot;

        final meta = itemMeta[col.key] ?? {};
        final bool isElec = meta['isElective'] as bool? ?? false;
        final Map<int, int>? classMultipliers =
            meta['classMultipliers'] as Map<int, int>?;
        final List<int>? classIds = meta['classIds'] as List<int>?;
        double dem = 0.0;
        if (isElec) {
          final double multiplier =
              (meta['qtyPerStudent'] as num?)?.toDouble() ?? 1.0;
          dem = tot * multiplier;
        } else if (classMultipliers != null && classIds != null && classIds.isNotEmpty) {
          for (var cId in classIds) {
            final cDemo = classDemoCounts[cId];
            if (cDemo == null) continue;
            final oebcStudents = (cDemo['oebc_b_govt'] ?? 0) +
                (cDemo['oebc_g_govt'] ?? 0) +
                (cDemo['oebc_b_aided'] ?? 0) +
                (cDemo['oebc_g_aided'] ?? 0);
            final mult = classMultipliers[cId] ?? 1;
            dem += oebcStudents * mult;
          }
        } else {
          final double multiplier =
              (meta['qtyPerStudent'] as num?)?.toDouble() ?? 1.0;
          dem = tot * multiplier;
        }
        final cost = dem * col.rate;
        oebcNetDemandVals[col.key] = dem;
        oebcNetCostVals[col.key] = cost;
        totalOebcNetDemand += dem;
        totalOebcNetCost += cost;
      }

      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'OEBC',
        categoryTitle: 'OEBC BENEFICIARIES (GENERAL / NON-SC)',
        metricType: 'HEADER',
        rowLabel: 'OEBC BENEFICIARIES (GENERAL / NON-SC)',
        isCategoryHeader: true,
        values: {},
        totalValue: 0,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'OEBC',
        metricType: 'GOVT_SCHOOLS',
        rowLabel: 'Govt. Schools [$ayName]',
        values: govtOebcVals,
        totalValue: totalGovtOebc,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'OEBC',
        metricType: 'AIDED_SCHOOLS',
        rowLabel: 'Aided Schools [$ayName]',
        values: aidedOebcVals,
        totalValue: totalAidedOebc,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'OEBC',
        metricType: 'TOTAL_BENEFICIARIES',
        rowLabel: 'Total OEBC Beneficiaries',
        isSubtotal: true,
        values: totOebcVals,
        totalValue: totalTotOebc,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'OEBC',
        metricType: 'NET_DEMAND',
        rowLabel: '$categoryPrefix OEBC Net Demand ($demandUnitLabel)',
        values: oebcNetDemandVals,
        totalValue: totalOebcNetDemand,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'OEBC',
        metricType: 'NET_FINANCIAL',
        rowLabel: '$categoryPrefix OEBC Net Financial Demand (₹)',
        values: oebcNetCostVals,
        totalValue: totalOebcNetCost,
      ));

      // ---------------------------------------------------------
      // TIER 2: SC BENEFICIARIES (SCHEDULED CASTE)
      // ---------------------------------------------------------
      final Map<String, num> govtScVals = {};
      final Map<String, num> aidedScVals = {};
      final Map<String, num> totScVals = {};
      final Map<String, num> scNetDemandVals = {};
      final Map<String, num> scNetCostVals = {};
      num totalGovtSc = 0;
      num totalAidedSc = 0;
      num totalTotSc = 0;
      num totalScNetDemand = 0;
      num totalScNetCost = 0;

      for (var col in columns) {
        final b = colBeneficiaries[col.key]!;
        final g = (b['sc_b_govt'] ?? 0) + (b['sc_g_govt'] ?? 0);
        final a = (b['sc_b_aided'] ?? 0) + (b['sc_g_aided'] ?? 0);
        final tot = g + a;
        govtScVals[col.key] = g;
        aidedScVals[col.key] = a;
        totScVals[col.key] = tot;
        totalGovtSc += g;
        totalAidedSc += a;
        totalTotSc += tot;

        final meta = itemMeta[col.key] ?? {};
        final bool isElec = meta['isElective'] as bool? ?? false;
        final Map<int, int>? classMultipliers =
            meta['classMultipliers'] as Map<int, int>?;
        final List<int>? classIds = meta['classIds'] as List<int>?;
        double dem = 0.0;
        if (isElec) {
          final double multiplier =
              (meta['qtyPerStudent'] as num?)?.toDouble() ?? 1.0;
          dem = tot * multiplier;
        } else if (classMultipliers != null && classIds != null && classIds.isNotEmpty) {
          for (var cId in classIds) {
            final cDemo = classDemoCounts[cId];
            if (cDemo == null) continue;
            final scStudents = (cDemo['sc_b_govt'] ?? 0) +
                (cDemo['sc_g_govt'] ?? 0) +
                (cDemo['sc_b_aided'] ?? 0) +
                (cDemo['sc_g_aided'] ?? 0);
            final mult = classMultipliers[cId] ?? 1;
            dem += scStudents * mult;
          }
        } else {
          final double multiplier =
              (meta['qtyPerStudent'] as num?)?.toDouble() ?? 1.0;
          dem = tot * multiplier;
        }
        final cost = dem * col.rate;
        scNetDemandVals[col.key] = dem;
        scNetCostVals[col.key] = cost;
        totalScNetDemand += dem;
        totalScNetCost += cost;
      }

      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'SC',
        categoryTitle: 'SC BENEFICIARIES (SCHEDULED CASTE)',
        metricType: 'HEADER',
        rowLabel: 'SC BENEFICIARIES (SCHEDULED CASTE)',
        isCategoryHeader: true,
        values: {},
        totalValue: 0,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'SC',
        metricType: 'GOVT_SCHOOLS',
        rowLabel: 'Govt. Schools [$ayName]',
        values: govtScVals,
        totalValue: totalGovtSc,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'SC',
        metricType: 'AIDED_SCHOOLS',
        rowLabel: 'Aided Schools [$ayName]',
        values: aidedScVals,
        totalValue: totalAidedSc,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'SC',
        metricType: 'TOTAL_BENEFICIARIES',
        rowLabel: 'Total SC Beneficiaries',
        isSubtotal: true,
        values: totScVals,
        totalValue: totalTotSc,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'SC',
        metricType: 'NET_DEMAND',
        rowLabel: '$categoryPrefix SC Net Demand ($demandUnitLabel)',
        values: scNetDemandVals,
        totalValue: totalScNetDemand,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'SC',
        metricType: 'NET_FINANCIAL',
        rowLabel: '$categoryPrefix SC Net Financial Demand (₹)',
        values: scNetCostVals,
        totalValue: totalScNetCost,
      ));

      // ---------------------------------------------------------
      // TIER 3: STANDARD-WISE / DEMOGRAPHIC STRENGTH SUMMARY
      // ---------------------------------------------------------
      final Map<String, num> bufferStrengthVals = {};
      final Map<String, num> grandStrengthVals = {};
      num totalBufStrength = 0;
      num totalGrandStrength = 0;

      for (var col in columns) {
        final totBen = (totOebcVals[col.key] ?? 0) + (totScVals[col.key] ?? 0);
        final buf = (totBen * (bufferPct / 100.0)).round();
        final gr = totBen + buf;
        bufferStrengthVals[col.key] = buf;
        grandStrengthVals[col.key] = gr;
        totalBufStrength += buf;
        totalGrandStrength += gr;
      }

      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'DEMOGRAPHICS',
        categoryTitle: 'Standard wise Student Strength',
        metricType: 'HEADER',
        rowLabel: 'Standard wise Student Strength',
        isCategoryHeader: true,
        values: {},
        totalValue: 0,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'DEMOGRAPHICS',
        metricType: 'OEBC_STRENGTH',
        rowLabel: 'OEBC Student Strength',
        values: totOebcVals,
        totalValue: totalTotOebc,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'DEMOGRAPHICS',
        metricType: 'SC_STRENGTH',
        rowLabel: 'SC Student Strength',
        values: totScVals,
        totalValue: totalTotSc,
      ));
      if (bufferPct > 0) {
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: 'DEMOGRAPHICS',
          metricType: 'BUFFER_STRENGTH',
          rowLabel: 'Buffer Allowance (+$bufLabel%)',
          values: bufferStrengthVals,
          totalValue: totalBufStrength,
        ));
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: 'DEMOGRAPHICS',
          metricType: 'GRAND_TOTAL_STRENGTH',
          rowLabel: 'Grand Total (with Buffer)',
          isSubtotal: true,
          values: grandStrengthVals,
          totalValue: totalGrandStrength,
        ));
      } else {
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: 'DEMOGRAPHICS',
          metricType: 'GRAND_TOTAL_STRENGTH',
          rowLabel: 'Total Student Strength',
          isSubtotal: true,
          values: grandStrengthVals,
          totalValue: totalGrandStrength,
        ));
      }

      // ---------------------------------------------------------
      // TIER 4: STOCK ON HAND RECONCILIATION & NET REQUIREMENT
      // ---------------------------------------------------------
      final Map<String, num> stockOnHandVals = {};
      final Map<String, num> netProcurementCostVals = {};
      num sumTotalNetDemand = 0;
      num sumBufferDemand = 0;
      num sumTotalGrossDemand = 0;
      num sumStockOnHand = 0;
      num sumNetFreshProcurement = 0;
      num sumNetProcurementCost = 0;

      for (var col in columns) {
        final netDem = (oebcNetDemandVals[col.key] ?? 0) + (scNetDemandVals[col.key] ?? 0);
        final bufDem = (netDem * (bufferPct / 100.0)).round();
        final grossDem = netDem + bufDem;
        totalNetDemandVals[col.key] = netDem;
        bufferDemandVals[col.key] = bufDem;
        totalGrossDemandVals[col.key] = grossDem;
        sumTotalNetDemand += netDem;
        sumBufferDemand += bufDem;
        sumTotalGrossDemand += grossDem;

        final meta = itemMeta[col.key] ?? {};
        final int itemId = meta['itemId'] as int? ?? 0;
        // Central warehouse is overall stock on hand
        final stock = (warehouseStockMap[itemId] ?? 0);
        stockOnHandVals[col.key] = stock;
        sumStockOnHand += stock;

        final netFresh = (grossDem - stock) > 0 ? (grossDem - stock).toInt() : 0;
        netFreshProcurementVals[col.key] = netFresh;
        sumNetFreshProcurement += netFresh;

        final netCost = netFresh * col.rate;
        netProcurementCostVals[col.key] = netCost;
        sumNetProcurementCost += netCost;
      }

      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'RECONCILIATION',
        categoryTitle: 'Stock on Hand Reconciliation & Net Requirement',
        metricType: 'HEADER',
        rowLabel: 'Stock on Hand Reconciliation & Net Requirement',
        isCategoryHeader: true,
        values: {},
        totalValue: 0,
      ));
      if (bufferPct > 0) {
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: 'RECONCILIATION',
          metricType: 'NET_DEMAND_NO_BUFFER',
          rowLabel: 'Total Required (Without Buffer) [$demandUnitLabel]',
          isSubtotal: true,
          values: totalNetDemandVals,
          totalValue: sumTotalNetDemand,
        ));
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: 'RECONCILIATION',
          metricType: 'BUFFER_DEMAND',
          rowLabel: 'Buffer Allowance (+$bufLabel%) [$demandUnitLabel]',
          values: bufferDemandVals,
          totalValue: sumBufferDemand,
        ));
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: 'RECONCILIATION',
          metricType: 'GROSS_REQUIREMENT',
          rowLabel: 'Total Gross Requirement (With Buffer) [$demandUnitLabel]',
          isSubtotal: true,
          values: totalGrossDemandVals,
          totalValue: sumTotalGrossDemand,
        ));
      } else {
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: 'RECONCILIATION',
          metricType: 'GROSS_REQUIREMENT',
          rowLabel: 'Total Gross Requirement [$demandUnitLabel]',
          isSubtotal: true,
          values: totalGrossDemandVals,
          totalValue: sumTotalGrossDemand,
        ));
      }
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'RECONCILIATION',
        metricType: 'STOCK_ON_HAND',
        rowLabel: 'Stock on Hand [$demandUnitLabel]',
        values: stockOnHandVals,
        totalValue: sumStockOnHand,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'RECONCILIATION',
        metricType: 'NET_FRESH_PROCUREMENT',
        rowLabel: 'Net Fresh Procurement Required [$demandUnitLabel]',
        isGrandTotal: true,
        values: netFreshProcurementVals,
        totalValue: sumNetFreshProcurement,
      ));
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'RECONCILIATION',
        metricType: 'NET_PROCUREMENT_COST',
        rowLabel: 'Net Procurement Cost (₹)',
        isGrandTotal: true,
        values: netProcurementCostVals,
        totalValue: sumNetProcurementCost,
      ));
    } else {
      // Demographic segment definition for Uniforms (untouched)
      final segments = [
        {'key': 'BOYS_OEBC', 'title': 'BOYS (OEBC)', 'bKeyGovt': 'oebc_b_govt', 'bKeyAided': 'oebc_b_aided'},
        {'key': 'GIRLS_OEBC', 'title': 'GIRLS (OEBC)', 'bKeyGovt': 'oebc_g_govt', 'bKeyAided': 'oebc_g_aided'},
        {'key': 'BOYS_SC', 'title': 'BOYS (SC)', 'bKeyGovt': 'sc_b_govt', 'bKeyAided': 'sc_b_aided'},
        {'key': 'GIRLS_SC', 'title': 'GIRLS (SC)', 'bKeyGovt': 'sc_g_govt', 'bKeyAided': 'sc_g_aided'},
      ];

      // For Consolidated summary calculation
      final Map<String, num> sumConsolidatedGovt = {};
      final Map<String, num> sumConsolidatedAided = {};
      final Map<String, num> sumConsolidatedTotal = {};
      final Map<String, num> sumConsolidatedNetDemand = {};
      final Map<String, num> sumConsolidatedNetCost = {};
      final Map<String, num> sumConsolidatedGrossDemand = {};
      final Map<String, num> sumConsolidatedGrossCost = {};

      for (var col in columns) {
        sumConsolidatedGovt[col.key] = 0;
        sumConsolidatedAided[col.key] = 0;
        sumConsolidatedTotal[col.key] = 0;
        sumConsolidatedNetDemand[col.key] = 0;
        sumConsolidatedNetCost[col.key] = 0;
        sumConsolidatedGrossDemand[col.key] = 0;
        sumConsolidatedGrossCost[col.key] = 0;
      }

      for (var seg in segments) {
        final segKey = seg['key'] as String;
        final segTitle = seg['title'] as String;
        final bKeyGovt = seg['bKeyGovt'] as String;
        final bKeyAided = seg['bKeyAided'] as String;

        // Header row
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: segKey,
          categoryTitle: segTitle,
          metricType: 'HEADER',
          rowLabel: segTitle,
          isCategoryHeader: true,
          values: {},
          totalValue: 0,
        ));

        // Row 1: Govt. Schools
        final Map<String, num> govtVals = {};
        num totalGovt = 0;
        for (var col in columns) {
          final b = colBeneficiaries[col.key]![bKeyGovt] ?? 0;
          govtVals[col.key] = b;
          totalGovt += b;
          sumConsolidatedGovt[col.key] = (sumConsolidatedGovt[col.key] ?? 0) + b;
        }
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: segKey,
          metricType: 'GOVT_SCHOOLS',
          rowLabel: 'Govt. Schools [$ayName]',
          values: govtVals,
          totalValue: totalGovt,
        ));

        // Row 2: Aided Schools
        final Map<String, num> aidedVals = {};
        num totalAided = 0;
        for (var col in columns) {
          final b = colBeneficiaries[col.key]![bKeyAided] ?? 0;
          aidedVals[col.key] = b;
          totalAided += b;
          sumConsolidatedAided[col.key] = (sumConsolidatedAided[col.key] ?? 0) + b;
        }
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: segKey,
          metricType: 'AIDED_SCHOOLS',
          rowLabel: 'Aided Schools [$ayName]',
          values: aidedVals,
          totalValue: totalAided,
        ));

        // Row 3: Total Beneficiaries
        final Map<String, num> totBenVals = {};
        num totalBen = 0;
        for (var col in columns) {
          final b = (govtVals[col.key] ?? 0) + (aidedVals[col.key] ?? 0);
          totBenVals[col.key] = b;
          totalBen += b;
          sumConsolidatedTotal[col.key] = (sumConsolidatedTotal[col.key] ?? 0) + b;
        }
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: segKey,
          metricType: 'TOTAL_BENEFICIARIES',
          rowLabel: 'Total Beneficiaries',
          isSubtotal: true,
          values: totBenVals,
          totalValue: totalBen,
        ));

        // Row 4: Net Demand
        final Map<String, num> netDemandVals = {};
        num totalNetDemand = 0;
        for (var col in columns) {
          final ben = totBenVals[col.key] ?? 0;
          final meta = itemMeta[col.key] ?? {};
          final double multiplier = (meta['meterPerStudent'] as num?)?.toDouble() ?? 1.0;
          final double demand = ben * multiplier;
          netDemandVals[col.key] = demand;
          totalNetDemand += demand;
          sumConsolidatedNetDemand[col.key] = (sumConsolidatedNetDemand[col.key] ?? 0) + demand;
        }
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: segKey,
          metricType: 'NET_DEMAND',
          rowLabel: '$categoryPrefix Net Demand ($demandUnitLabel)',
          values: netDemandVals,
          totalValue: totalNetDemand,
        ));

        // Row 5: Net Financial Demand
        final Map<String, num> netCostVals = {};
        num totalNetCost = 0;
        for (var col in columns) {
          final d = netDemandVals[col.key] ?? 0;
          final r = col.rate;
          final cost = d * r;
          netCostVals[col.key] = cost;
          totalNetCost += cost;
          sumConsolidatedNetCost[col.key] = (sumConsolidatedNetCost[col.key] ?? 0) + cost;
        }
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: segKey,
          metricType: 'NET_FINANCIAL',
          rowLabel: '$categoryPrefix Net Financial Demand (₹)',
          values: netCostVals,
          totalValue: totalNetCost,
        ));

        // Row 6: Gross incl. Buffer
        final Map<String, num> grossDemandVals = {};
        num totalGrossDemand = 0;
        for (var col in columns) {
          final d = netDemandVals[col.key] ?? 0;
          final gd = (d * bufferMultiplier).round();
          grossDemandVals[col.key] = gd;
          totalGrossDemand += gd;
          sumConsolidatedGrossDemand[col.key] = (sumConsolidatedGrossDemand[col.key] ?? 0) + gd;
        }
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: segKey,
          metricType: 'GROSS_DEMAND',
          rowLabel: '$categoryPrefix Gross incl. $bufLabel% Buffer ($demandUnitLabel)',
          values: grossDemandVals,
          totalValue: totalGrossDemand,
        ));

        // Row 7: Gross Financial Demand
        final Map<String, num> grossCostVals = {};
        num totalGrossCost = 0;
        for (var col in columns) {
          final gd = grossDemandVals[col.key] ?? 0;
          final r = col.rate;
          final cost = gd * r;
          grossCostVals[col.key] = cost;
          totalGrossCost += cost;
          sumConsolidatedGrossCost[col.key] = (sumConsolidatedGrossCost[col.key] ?? 0) + cost;
        }
        matrixRows.add(ItemWiseMatrixRow(
          categoryKey: segKey,
          metricType: 'GROSS_FINANCIAL',
          rowLabel: '$categoryPrefix Gross Demand (₹)',
          values: grossCostVals,
          totalValue: totalGrossCost,
        ));
      }

      // Consolidated Totals Section
      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'CONSOLIDATED',
        categoryTitle: 'CONSOLIDATED TOTALS',
        metricType: 'HEADER',
        rowLabel: 'CONSOLIDATED TOTALS',
        isCategoryHeader: true,
        values: {},
        totalValue: 0,
      ));

      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'CONSOLIDATED',
        metricType: 'CONS_BENEFICIARIES',
        rowLabel: 'Consolidated Total Beneficiaries',
        isSubtotal: true,
        values: sumConsolidatedTotal,
        totalValue: sumConsolidatedTotal.values.fold<num>(0, (a, b) => a + b),
      ));

      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'CONSOLIDATED',
        metricType: 'CONS_NET_DEMAND',
        rowLabel: 'Consolidated Net Demand ($demandUnitLabel)',
        values: sumConsolidatedNetDemand,
        totalValue: sumConsolidatedNetDemand.values.fold<num>(0, (a, b) => a + b),
      ));

      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'CONSOLIDATED',
        metricType: 'CONS_NET_FINANCIAL',
        rowLabel: 'Consolidated Net Financial Demand (₹)',
        values: sumConsolidatedNetCost,
        totalValue: sumConsolidatedNetCost.values.fold<num>(0, (a, b) => a + b),
      ));

      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'CONSOLIDATED',
        metricType: 'CONS_GROSS_DEMAND',
        rowLabel: 'Consolidated Gross Demand ($demandUnitLabel)',
        values: sumConsolidatedGrossDemand,
        totalValue: sumConsolidatedGrossDemand.values.fold<num>(0, (a, b) => a + b),
      ));

      matrixRows.add(ItemWiseMatrixRow(
        categoryKey: 'CONSOLIDATED',
        metricType: 'CONS_GROSS_FINANCIAL',
        rowLabel: 'Consolidated Gross Demand (₹)',
        isGrandTotal: true,
        values: sumConsolidatedGrossCost,
        totalValue: sumConsolidatedGrossCost.values.fold<num>(0, (a, b) => a + b),
      ));
    }

    // 7. Construct Itemized Procurement Ledger Rows
    final List<ItemWiseLedgerRow> ledgerRows = [];
    int sNo = 1;

    for (var col in columns) {
      final b = colBeneficiaries[col.key]!;
      final oBoys = (b['oebc_b_govt'] ?? 0) + (b['oebc_b_aided'] ?? 0);
      final oGirls = (b['oebc_g_govt'] ?? 0) + (b['oebc_g_aided'] ?? 0);
      final sBoys = (b['sc_b_govt'] ?? 0) + (b['sc_b_aided'] ?? 0);
      final sGirls = (b['sc_g_govt'] ?? 0) + (b['sc_g_aided'] ?? 0);

      final gBen = (b['oebc_b_govt'] ?? 0) + (b['oebc_g_govt'] ?? 0) + (b['sc_b_govt'] ?? 0) + (b['sc_g_govt'] ?? 0);
      final aBen = (b['oebc_b_aided'] ?? 0) + (b['oebc_g_aided'] ?? 0) + (b['sc_b_aided'] ?? 0) + (b['sc_g_aided'] ?? 0);
      final totBen = gBen + aBen;

      final meta = itemMeta[col.key] ?? {};
      final double multiplier = (meta['qtyPerStudent'] as num?)?.toDouble() ?? (meta['meterPerStudent'] as num?)?.toDouble() ?? 1.0;
      final double netDem = (totalNetDemandVals[col.key] ?? (totBen * multiplier)).toDouble();
      final double netCst = netDem * col.rate;
      final double buffQty = (bufferDemandVals[col.key] ?? (netDem * (bufferPct / 100.0))).roundToDouble();
      final double grossDem = (totalGrossDemandVals[col.key] ?? (netDem * bufferMultiplier)).roundToDouble();
      final double grossCst = grossDem * col.rate;

      final int itemId = meta['itemId'] as int? ?? 0;
      // Central warehouse is overall stock on hand
      final double stockAvail = (warehouseStockMap[itemId] ?? 0).toDouble();
      final double netProc = (netFreshProcurementVals[col.key] ?? ((grossDem - stockAvail) > 0 ? (grossDem - stockAvail) : 0.0)).toDouble();

      ledgerRows.add(ItemWiseLedgerRow(
        sNo: sNo++,
        itemCode: col.code,
        itemName: col.title,
        standard: col.standard,
        specification: col.specification,
        unit: col.unit,
        rate: col.rate,
        oebcBoys: oBoys,
        oebcGirls: oGirls,
        oebcTotal: oBoys + oGirls,
        scBoys: sBoys,
        scGirls: sGirls,
        scTotal: sBoys + sGirls,
        govtBeneficiaries: gBen,
        aidedBeneficiaries: aBen,
        totalBeneficiaries: totBen,
        netDemand: netDem,
        netCost: netCst,
        bufferQty: buffQty,
        grossDemand: grossDem,
        grossCost: grossCst,
        stockAvailable: stockAvail,
        netProcurement: netProc,
      ));
    }

    final int totalBeneficiaries = ledgerRows.fold<int>(0, (prev, r) => prev > r.totalBeneficiaries ? prev : r.totalBeneficiaries);
    final double totalNetDemand = ledgerRows.fold<double>(0.0, (prev, r) => prev + r.netDemand);
    final double totalGrossDemand = ledgerRows.fold<double>(0.0, (prev, r) => prev + r.grossDemand);
    final double totalGrossCost = ledgerRows.fold<double>(0.0, (prev, r) => prev + r.grossCost);

    return ItemWiseIndentReportData(
      category: category,
      academicYearName: ayName,
      regionFilter: regionFilter,
      schoolTypeFilter: schoolTypeFilter,
      bufferPct: bufferPct,
      columns: columns,
      matrixRows: matrixRows,
      ledgerRows: ledgerRows,
      totalItems: columns.length,
      totalBeneficiaries: totalBeneficiaries,
      totalNetDemand: totalNetDemand,
      totalGrossDemand: totalGrossDemand,
      totalGrossCost: totalGrossCost,
    );
  }
}

class _SplittedMatrixSection {
  final String title;
  final bool isBoys;
  final bool isCombined;
  final List<int> gCounts;
  final List<int> aCounts;
  final List<int> accCounts;
  final List<int>? bGovtCounts;
  final List<int>? bAidedCounts;
  final List<int>? gGovtCounts;
  final List<int>? gAidedCounts;

  _SplittedMatrixSection({
    required this.title,
    required this.isBoys,
    this.isCombined = false,
    required this.gCounts,
    required this.aCounts,
    required this.accCounts,
    this.bGovtCounts,
    this.bAidedCounts,
    this.gGovtCounts,
    this.gAidedCounts,
  });
}

