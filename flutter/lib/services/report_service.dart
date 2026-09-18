import 'dart:convert';
import 'dart:io';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import '../database/database_helper.dart';
import '../models/cloth_material_requirement_model.dart';
import '../models/stitching_cost_model.dart';
import 'excel_service.dart';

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
    final activeAy = await db.query('academic_years', orderBy: 'is_active DESC, id DESC', limit: 1);
    if (activeAy.isNotEmpty) {
      return (activeAy.first['name'] as String? ?? '').trim();
    }
    return '';
  }

  Future<String> _getPreviousAcademicYearName(dynamic db, int academicYearId, String currentAyName) async {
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
      return raw.isEmpty || raw.contains('puducherry') || raw.contains('pondicherry') || raw.contains('pondy');
    }
    if (target.contains('karaikal')) return raw.contains('karaikal');
    if (target.contains('mahe')) return raw.contains('mahe');
    if (target.contains('yanam')) return raw.contains('yanam');
    return raw == target;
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
      'TOTAL 1 TO VIII',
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
      'Class 12': 13,
      'XII': 13,
    };

    final Map<int, Map<String, List<int>>> sectionCounts = {
      0: {'Govt': List.filled(14, 0), 'Aided': List.filled(14, 0)},
      1: {'Govt': List.filled(14, 0), 'Aided': List.filled(14, 0)},
      2: {'Govt': List.filled(14, 0), 'Aided': List.filled(14, 0)},
      3: {'Govt': List.filled(14, 0), 'Aided': List.filled(14, 0)},
    };

    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual ? 'actual_caste_student_counts' : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    String sql = '''
      SELECT 
        COALESCE(cc.code, 'OEBC') as caste_code,
        s.management_type,
        cl.name as class_name,
        SUM(COALESCE(csc.boys_count, sc.boys_count)) as boys,
        SUM(COALESCE(csc.girls_count, sc.girls_count)) as girls
      FROM $scTable sc
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      LEFT JOIN $cscTable csc ON csc.$cscFk = sc.id
      LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
      WHERE sc.academic_year_id = ?
    ''';
    final List<dynamic> whereArgs = [academicYearId];

    if (regionFilter != null && regionFilter.isNotEmpty && regionFilter != 'All Regions') {
      sql += ' AND r.name = ?';
      whereArgs.add(regionFilter);
    }
    if (zoneFilter != null && zoneFilter.isNotEmpty && zoneFilter != 'All Zones') {
      sql += ' AND z.name = ?';
      whereArgs.add(zoneFilter);
    }
    if (schoolFilter != null && schoolFilter.isNotEmpty && schoolFilter != 'All Schools') {
      sql += ' AND s.name = ?';
      whereArgs.add(schoolFilter);
    }
    if (schoolTypeFilter != null && schoolTypeFilter.isNotEmpty && schoolTypeFilter != 'All School Types') {
      sql += ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }

    sql += ' GROUP BY cc.code, s.management_type, cl.name';

    final res = await db.rawQuery(sql, whereArgs);

    for (var r in res) {
      final caste = (r['caste_code'] as String? ?? '').toUpperCase();
      final mgmt = (r['management_type'] as String? ?? '').toLowerCase();
      final cName = r['class_name'] as String? ?? '';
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
        res.add(vals[i] == 0
            ? ''
            : (vals[i] is int ? '${vals[i]}' : (vals[i] as double).toStringAsFixed(2)));
      }
      res.add(t1To8 == 0
          ? ''
          : (t1To8 is int ? '$t1To8' : (t1To8 as double).toStringAsFixed(2)));
      for (int i = 10; i < 14; i++) {
        res.add(vals[i] == 0
            ? ''
            : (vals[i] is int ? '${vals[i]}' : (vals[i] as double).toStringAsFixed(2)));
      }
      res.add(t9To12 == 0
          ? ''
          : (t9To12 is int ? '$t9To12' : (t9To12 as double).toStringAsFixed(2)));
      res.add(grandTotal == 0
          ? ''
          : (grandTotal is int ? '$grandTotal' : (grandTotal as double).toStringAsFixed(2)));

      return res;
    }

    final List<AnnexureRowData> rows = [];
    final sectionTitles = [
      'BOYS (OEBC)',
      'GIRLS (OEBC)',
      'BOYS (SC)',
      'GIRLS (SC)',
    ];

    for (int sIdx = 0; sIdx < 4; sIdx++) {
      final bannerRow = List<String>.filled(18, '');
      bannerRow[0] = sectionTitles[sIdx];
      rows.add(AnnexureRowData(bannerRow));

      final gCounts = sectionCounts[sIdx]!['Govt']!;
      final aCounts = sectionCounts[sIdx]!['Aided']!;
      final totCounts = List<int>.generate(14, (i) => gCounts[i] + aCounts[i]);

      rows.add(AnnexureRowData(buildMatrixRow('Govt. Schools [$ayName]', gCounts)));
      rows.add(AnnexureRowData(buildMatrixRow('Aided Schools [$ayName]', aCounts)));
      rows.add(AnnexureRowData(buildMatrixRow('Total Beneficiaries', totCounts)));

      final isBoys = sIdx == 0 || sIdx == 2;

      if (includeUniformDetails) {
        final mult = uniformSetCount / 2.0;
        final bufferFactor = 1.0 + (bufferPct / 100.0);
        if (isBoys) {
          final shirtMeters = totCounts.map((c) => c * 1.2 * mult).toList();
          final pantMeters = totCounts.map((c) => c * 1.3 * mult).toList();
          final tailoringCost = totCounts.map((c) => c * 80.0 * mult).toList();
          final shirtGross = shirtMeters.map((v) => v * bufferFactor).toList();
          final pantGross = pantMeters.map((v) => v * bufferFactor).toList();
          final tailoringGross = tailoringCost.map((v) => v * bufferFactor).toList();

          rows.add(AnnexureRowData(buildMatrixRow('Shirt material for $uniformSetCount nos (m)', shirtMeters)));
          rows.add(AnnexureRowData(buildMatrixRow('Pant material for $uniformSetCount nos (m)', pantMeters)));
          rows.add(AnnexureRowData(buildMatrixRow('Total Uniform Stitching Charges (₹)', tailoringCost)));
          if (bufferPct > 0) {
            rows.add(AnnexureRowData(buildMatrixRow('Shirt Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)', shirtGross)));
            rows.add(AnnexureRowData(buildMatrixRow('Pant Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)', pantGross)));
            rows.add(AnnexureRowData(buildMatrixRow('Stitching Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (₹)', tailoringGross)));
          }
        } else {
          final skirtMeters = totCounts.map((c) => c * 1.2 * mult).toList();
          final chudiMeters = totCounts.map((c) => c * 1.4 * mult).toList();
          final coatMeters = totCounts.map((c) => c * 0.75 * mult).toList();
          final tailoringCost = totCounts.map((c) => c * 80.0 * mult).toList();
          final skirtGross = skirtMeters.map((v) => v * bufferFactor).toList();
          final chudiGross = chudiMeters.map((v) => v * bufferFactor).toList();
          final coatGross = coatMeters.map((v) => v * bufferFactor).toList();
          final tailoringGross = tailoringCost.map((v) => v * bufferFactor).toList();

          rows.add(AnnexureRowData(buildMatrixRow('Skirt for $uniformSetCount nos (m)', skirtMeters)));
          rows.add(AnnexureRowData(buildMatrixRow('Chudi pant for $uniformSetCount nos (m)', chudiMeters)));
          rows.add(AnnexureRowData(buildMatrixRow('Overcoat material for $uniformSetCount nos (m)', coatMeters)));
          rows.add(AnnexureRowData(buildMatrixRow('Total Uniform Stitching Charges (₹)', tailoringCost)));
          if (bufferPct > 0) {
            rows.add(AnnexureRowData(buildMatrixRow('Skirt Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)', skirtGross)));
            rows.add(AnnexureRowData(buildMatrixRow('Chudi Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)', chudiGross)));
            rows.add(AnnexureRowData(buildMatrixRow('Overcoat Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (m)', coatGross)));
            rows.add(AnnexureRowData(buildMatrixRow('Stitching Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (₹)', tailoringGross)));
          }
        }
      }

      if (includeTextbookDetails) {
        final bDiscFactor = 1.0 - (bookDiscountPct / 100.0);
        final bufferFactor = 1.0 + (bufferPct / 100.0);
        final tbNetDemand = totCounts.map((c) => c * 6).toList();
        final tbGrossDemand = tbNetDemand.map((v) => (v * bufferFactor).round()).toList();
        final tbNetCost = totCounts.map((c) => c * 6 * 45.0 * bDiscFactor).toList();
        final tbGrossCost = tbNetCost.map((v) => v * bufferFactor).toList();

        rows.add(AnnexureRowData(buildMatrixRow('Textbooks Net Demand (Copies)', tbNetDemand)));
        rows.add(AnnexureRowData(buildMatrixRow('Textbooks Net Financial Demand (₹, ${bookDiscountPct.toStringAsFixed(1)}% Disc)', tbNetCost)));
        if (bufferPct > 0) {
          rows.add(AnnexureRowData(buildMatrixRow('Textbooks Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (Copies)', tbGrossDemand)));
          rows.add(AnnexureRowData(buildMatrixRow('Textbooks Gross Demand (₹)', tbGrossCost)));
        }
      }

      if (includeNotebookDetails) {
        final bufferFactor = 1.0 + (bufferPct / 100.0);
        final nbNetDemand = totCounts.map((c) => c * 4).toList();
        final nbGrossDemand = nbNetDemand.map((v) => (v * bufferFactor).round()).toList();
        final nbNetCost = totCounts.map((c) => c * 4 * 25.0).toList();
        final nbGrossCost = nbNetCost.map((v) => v * bufferFactor).toList();

        rows.add(AnnexureRowData(buildMatrixRow('Notebooks Net Demand (Copies)', nbNetDemand)));
        rows.add(AnnexureRowData(buildMatrixRow('Notebooks Net Financial Demand (₹)', nbNetCost)));
        if (bufferPct > 0) {
          rows.add(AnnexureRowData(buildMatrixRow('Notebooks Gross incl. ${bufferPct.toStringAsFixed(1)}% Buffer (Copies)', nbGrossDemand)));
          rows.add(AnnexureRowData(buildMatrixRow('Notebooks Gross Demand (₹)', nbGrossCost)));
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

    if (regionFilter != null && regionFilter.isNotEmpty && regionFilter != 'All Regions') {
      sql += ' AND r.name = ?';
      whereArgs.add(regionFilter);
    }
    if (zoneFilter != null && zoneFilter.isNotEmpty && zoneFilter != 'All Zones') {
      sql += ' AND z.name = ?';
      whereArgs.add(zoneFilter);
    }
    if (schoolFilter != null && schoolFilter.isNotEmpty && schoolFilter != 'All Schools') {
      sql += ' AND s.name = ?';
      whereArgs.add(schoolFilter);
    }
    if (schoolTypeFilter != null && schoolTypeFilter.isNotEmpty && schoolTypeFilter != 'All School Types') {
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
    bool isActual = false,
  }) async {
    return await generateSplittedMatrixReport(
      academicYearId,
      reportTitle:
          'Annexure III: Uniform Fabric & Stitching Budget Matrix ($uniformSetCount Sets, Buffer: ${bufferPct.toStringAsFixed(1)}%)',
      code: 'ANNEXURE_III',
      uniformSetCount: uniformSetCount,
      bufferPct: bufferPct,
      includeUniformDetails: true,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
      schoolFilter: schoolFilter,
      schoolTypeFilter: schoolTypeFilter,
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
    Set<int>? excludedBookIds,
    Set<String>? excludedBookCodes,
    bool isActual = false,
  }) async {
    return await generateSplittedMatrixReport(
      academicYearId,
      reportTitle:
          'Annexure IV: Textbook Net Procurement Matrix (Disc: ${bookDiscountPct.toStringAsFixed(1)}%, Buffer: ${bufferPct.toStringAsFixed(1)}%)',
      code: 'ANNEXURE_IV',
      bookDiscountPct: bookDiscountPct,
      bufferPct: bufferPct,
      includeTextbookDetails: true,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
      schoolFilter: schoolFilter,
      schoolTypeFilter: schoolTypeFilter,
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
    Set<int>? excludedNotebookIds,
    Set<String>? excludedNotebookCodes,
    bool isActual = false,
  }) async {
    return await generateSplittedMatrixReport(
      academicYearId,
      reportTitle:
          'Annexure V: Notebook Requirement Matrix (Buffer: ${bufferPct.toStringAsFixed(1)}%)',
      code: 'ANNEXURE_V',
      bufferPct: bufferPct,
      includeNotebookDetails: true,
      regionFilter: regionFilter,
      zoneFilter: zoneFilter,
      schoolFilter: schoolFilter,
      schoolTypeFilter: schoolTypeFilter,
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
    Set<int>? excludedBookIds,
    Set<int>? excludedNotebookIds,
    bool isActual = false,
  }) async {
    return await generateSplittedMatrixReport(
      academicYearId,
      reportTitle:
          'Annexure VI: Comprehensive Master Scheme Splitted Matrix Report (Buffer: ${bufferPct.toStringAsFixed(1)}%)',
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
    String standardRange = 'All Standards', // e.g. 'All Standards', 'Pre-Primary (LKG & UKG)', 'Primary (I to V)', 'Middle (VI to VIII)', 'Elementary (I to VIII)', 'Secondary (IX & X)', 'Higher Sec (XI & XII)', 'Secondary & Higher Sec (IX to XII)'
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
    final classLevels = await db.query('class_levels', orderBy: 'display_order ASC');
    final Map<int, String> classIdToName = {};
    final Map<String, int> classNameToId = {};
    for (var cl in classLevels) {
      final id = cl['id'] as int;
      final name = (cl['name'] as String).trim();
      classIdToName[id] = name;
      classNameToId[name.toLowerCase()] = id;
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
      tbSql += ' AND UPPER(t.syllabus) = ?';
      tbArgs.add(syllabus.toUpperCase());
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
      if (sr.contains('pre-primary') || sr.contains('lkg') || sr.contains('ukg')) {
        return allText.contains('lkg') || allText.contains('ukg');
      }
      if (sr.contains('elementary') || sr.contains('i to viii') || sr.contains('1 to 8')) {
        return ['1', '2', '3', '4', '5', '6', '7', '8', 'i', 'ii', 'iii', 'iv', 'v', 'vi', 'vii', 'viii']
            .any((t) => allText.contains(t));
      }
      if (sr.contains('secondary & higher sec') || sr.contains('ix to xii') || sr.contains('9 to 12')) {
        return ['9', '10', '11', '12', 'ix', 'x', 'xi', 'xii']
            .any((t) => allText.contains(t));
      }
      if (sr.contains('higher sec') || sr.contains('xi & xii') || sr.contains('11 & 12') || sr.contains('11 to 12')) {
        return allText.contains('11') || allText.contains('12') || allText.contains('xi') || allText.contains('xii');
      }
      if (sr.contains('secondary') || sr.contains('ix & x') || sr.contains('9 & 10') || sr.contains('9 to 10')) {
        return allText.contains('9') || allText.contains('10') || allText.contains('ix') || allText.contains('x');
      }
      if (sr.contains('middle') || sr.contains('vi to viii') || sr.contains('6 to 8')) {
        return allText.contains('6') || allText.contains('7') || allText.contains('8') || allText.contains('vi') || allText.contains('vii') || allText.contains('viii');
      }
      if (sr.contains('primary') || sr.contains('i to v') || sr.contains('1 to 5')) {
        return allText.contains('1') || allText.contains('2') || allText.contains('3') || allText.contains('4') || allText.contains('5');
      }
      return allText.contains(sr);
    }

    // Filter textbooks by standardRange
    final filteredTbRows = tbRows.where((tb) {
      final cName = (tb['class_name'] as String? ?? '').toLowerCase();
      final appClasses = (tb['applicable_classes'] as String? ?? '').toLowerCase();
      final allText = '$cName $appClasses';
      return matchStandardRange(allText);
    }).toList();

    // 3. Fetch Region-wise student census by class and caste
    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual ? 'actual_caste_student_counts' : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    String censusSql = '''
      SELECT 
        LOWER(COALESCE(r.name, 'puducherry')) as region_name,
        sc.class_level_id,
        COALESCE(cc.code, 'OEBC') as caste_code,
        s.management_type,
        SUM(COALESCE(csc.boys_count, sc.boys_count, 0)) as boys,
        SUM(COALESCE(csc.girls_count, sc.girls_count, 0)) as girls
      FROM $scTable sc
      JOIN schools s ON sc.school_id = s.id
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
    censusSql += ' GROUP BY r.name, sc.class_level_id, cc.code, s.management_type';

    final censusRows = await db.rawQuery(censusSql, censusArgs);

    final Map<String, Map<int, Map<String, int>>> regionClassDemand = {};
    for (var reg in regions) {
      regionClassDemand[reg.toLowerCase()] = {};
    }

    for (var row in censusRows) {
      final regRaw = (row['region_name'] as String? ?? 'puducherry').toLowerCase();
      String regKey = 'puducherry';
      if (regRaw.contains('karaikal')) regKey = 'karaikal';
      else if (regRaw.contains('mahe')) regKey = 'mahe';
      else if (regRaw.contains('yanam')) regKey = 'yanam';
      else regKey = 'puducherry';

      final classId = row['class_level_id'] as int;
      final caste = (row['caste_code'] as String? ?? '').toUpperCase();
      final count = ((row['boys'] as num?)?.toInt() ?? 0) + ((row['girls'] as num?)?.toInt() ?? 0);

      regionClassDemand[regKey] ??= {};
      regionClassDemand[regKey]![classId] ??= {'SC': 0, 'OEBC': 0, 'TOTAL': 0};

      if (caste == 'SC') {
        regionClassDemand[regKey]![classId]!['SC'] =
            (regionClassDemand[regKey]![classId]!['SC'] ?? 0) + count;
      } else {
        regionClassDemand[regKey]![classId]!['OEBC'] =
            (regionClassDemand[regKey]![classId]!['OEBC'] ?? 0) + count;
      }
      regionClassDemand[regKey]![classId]!['TOTAL'] =
          (regionClassDemand[regKey]![classId]!['TOTAL'] ?? 0) + count;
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
    int totalPuducherryActual = 0, totalPuducherryStock = 0, totalPuducherryReq = 0, totalPuducherryAdd = 0, totalPuducherryFinal = 0;
    double totalPuducherryCost = 0;

    int totalKaraikalActual = 0, totalKaraikalStock = 0, totalKaraikalReq = 0, totalKaraikalAdd = 0, totalKaraikalFinal = 0;
    double totalKaraikalCost = 0;

    int totalMaheActual = 0, totalMaheStock = 0, totalMaheReq = 0, totalMaheAdd = 0, totalMaheFinal = 0;
    double totalMaheCost = 0;

    int totalYanamActual = 0, totalYanamStock = 0, totalYanamReq = 0, totalYanamAdd = 0, totalYanamFinal = 0;
    double totalYanamCost = 0;

    int grandTotalCopies = 0;
    double grandTotalCost = 0;

    String? currentStdGroup;

    for (var tb in filteredTbRows) {
      final tbId = tb['id'] as int;
      final code = (tb['code'] as String? ?? '').trim();
      final isBufferExcluded = (excludedBookIds != null && excludedBookIds.contains(tbId)) ||
          (excludedBookCodes != null &&
              (excludedBookCodes.contains(code) ||
                  excludedBookCodes.contains(code.toUpperCase())));
      final name = (tb['name'] as String? ?? '').trim();
      final rate = (tb['rate'] as num?)?.toDouble() ?? 0.0;
      final primaryClassId = tb['class_level_id'] as int;
      final primaryClassName = classIdToName[primaryClassId] ?? 'Class';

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

      // Determine all applicable class ids for this textbook
      final appClassesStr = (tb['applicable_classes'] as String? ?? primaryClassName);
      final rawClassTokens = appClassesStr.split(',').map((c) => c.trim().toLowerCase()).toList();
      final List<int> applicableClassIds = [];
      for (var token in rawClassTokens) {
        final mId = classNameToId[token] ?? classNameToId['class $token'] ?? classNameToId['class ${token.toUpperCase()}'];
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
      final elecRegionsRaw = (tb['elective_regions'] as String? ?? 'All Regions').trim();
      final elecRegionCountsRaw = (tb['elective_region_counts'] as String?)?.trim();

      Map<String, Map<String, int>> granularRegionCounts = {};
      if (elecRegionCountsRaw != null && elecRegionCountsRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(elecRegionCountsRaw);
          if (decoded is Map) {
            decoded.forEach((k, v) {
              if (v is Map) {
                final rKey = k.toString().toLowerCase().trim();
                final rc11 = (v['class_11'] as num? ?? v['11'] as num? ?? 0).toInt();
                final rc11Acc = (v['class_11_acc'] as num? ?? v['11_acc'] as num? ?? v['11acc'] as num? ?? 0).toInt();
                final rc12 = (v['class_12'] as num? ?? v['12'] as num? ?? 0).toInt();
                final rc12Acc = (v['class_12_acc'] as num? ?? v['12_acc'] as num? ?? v['12acc'] as num? ?? 0).toInt();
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
        if (rKey == 'puducherry') return norm.contains('puducherry') || norm.contains('pdy');
        if (rKey == 'karaikal') return norm.contains('karaikal') || norm.contains('kkl');
        if (rKey == 'mahe') return norm.contains('mahe') || norm.contains('mah');
        if (rKey == 'yanam') return norm.contains('yanam') || norm.contains('ynm');
        return false;
      }

      int totalElectiveDemand = 0;
      if (isElec) {
        if (stdLabel == 'XI' || stdLabel == '11') {
          totalElectiveDemand = c11 > 0 ? c11 : (c11 + c11Acc + c12 + c12Acc);
        } else if (stdLabel == 'XI (Acc)' || stdLabel == '11 (Acc)') {
          totalElectiveDemand = c11Acc > 0 ? c11Acc : (c11 + c11Acc + c12 + c12Acc);
        } else if (stdLabel == 'XII' || stdLabel == '12') {
          totalElectiveDemand = c12 > 0 ? c12 : (c11 + c11Acc + c12 + c12Acc);
        } else if (stdLabel == 'XII (Acc)' || stdLabel == '12 (Acc)') {
          totalElectiveDemand = c12Acc > 0 ? c12Acc : (c11 + c11Acc + c12 + c12Acc);
        } else {
          totalElectiveDemand = (c11 + c11Acc + c12 + c12Acc);
        }
      }

      // Calculate for each region
      Map<String, Map<String, num>> regionResults = {};

      for (var reg in regions) {
        final regKey = reg.toLowerCase();
        int actualReq = 0;

        if (isElec || granularRegionCounts.isNotEmpty) {
          if (granularRegionCounts.isNotEmpty) {
            final regEntry = granularRegionCounts.entries
                .where((e) => regKey.contains(e.key) || e.key.contains(regKey))
                .firstOrNull;
            if (regEntry != null) {
              final rc11 = regEntry.value['class_11'] ?? 0;
              final rc11Acc = regEntry.value['class_11_acc'] ?? 0;
              final rc12 = regEntry.value['class_12'] ?? 0;
              final rc12Acc = regEntry.value['class_12_acc'] ?? 0;
              if (stdLabel == 'XI' || stdLabel == '11') {
                actualReq = rc11;
              } else if (stdLabel == 'XI (Acc)' || stdLabel == '11 (Acc)') {
                actualReq = rc11Acc;
              } else if (stdLabel == 'XII' || stdLabel == '12') {
                actualReq = rc12;
              } else if (stdLabel == 'XII (Acc)' || stdLabel == '12 (Acc)') {
                actualReq = rc12Acc;
              } else {
                actualReq = rc11 + rc11Acc + rc12 + rc12Acc;
              }
            } else {
              actualReq = 0;
            }
          } else if (!isRegionSelectedForElective(regKey)) {
            // Do NOT count for unselected regions
            actualReq = 0;
          } else {
            // Distribute across selected regions based on student census
            int totalCensusAcrossSelected = 0;
            int regionCensus = 0;
            for (var rKey in regions) {
              if (isRegionSelectedForElective(rKey.toLowerCase())) {
                for (var cId in applicableClassIds) {
                  final dMap = regionClassDemand[rKey.toLowerCase()]?[cId];
                  totalCensusAcrossSelected += (community.toUpperCase() == 'SC'
                      ? (dMap?['SC'] ?? 0)
                      : (community.toUpperCase() == 'OEBC'
                          ? (dMap?['OEBC'] ?? 0)
                          : (dMap?['TOTAL'] ?? 0)));
                }
              }
            }
            for (var cId in applicableClassIds) {
              final dMap = regionClassDemand[regKey]?[cId];
              regionCensus += (community.toUpperCase() == 'SC'
                  ? (dMap?['SC'] ?? 0)
                  : (community.toUpperCase() == 'OEBC'
                      ? (dMap?['OEBC'] ?? 0)
                      : (dMap?['TOTAL'] ?? 0)));
            }
            if (totalCensusAcrossSelected > 0) {
              actualReq = (totalElectiveDemand * (regionCensus / totalCensusAcrossSelected)).round();
            } else {
              actualReq = totalElectiveDemand;
            }
          }
        } else {
          for (var cId in applicableClassIds) {
            final factor = tbClassQty['$tbId-$cId'] ?? 1;
            final demandMap = regionClassDemand[regKey]?[cId];
            final cCount = (community.toUpperCase() == 'SC')
                ? (demandMap?['SC'] ?? 0)
                : (community.toUpperCase() == 'OEBC'
                    ? (demandMap?['OEBC'] ?? 0)
                    : (demandMap?['TOTAL'] ?? 0));
            actualReq += (cCount * factor);
          }
        }

        final stock = 0; // Regional opening stock (zero by statutory policy)
        final netReq = (actualReq - stock) > 0 ? (actualReq - stock) : 0;
        final regBuffer = getRegionBuffer(regKey);
        final additional = (!isBufferExcluded && netReq > 0 && regBuffer > 0)
            ? (netReq * (regBuffer / 100.0)).ceil()
            : 0;
        final finalReq = netReq + additional;
        final effectiveRate = bookDiscountPct > 0
            ? (rate * (1.0 - (bookDiscountPct / 100.0))).clamp(0.0, double.infinity)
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

      final rowTotalCopies = (p['finalReq']! + k['finalReq']! + m['finalReq']! + y['finalReq']!).toInt();
      final rowTotalCost = (p['cost']! + k['cost']! + m['cost']! + y['cost']!).toDouble();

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

      String fmt(num val) => val == 0 ? '' : (val is int ? '$val' : val.toStringAsFixed(2));

      rows.add(AnnexureRowData([
        showStdLabel,
        code,
        name,
        rate > 0 ? rate.toStringAsFixed(2) : '',
        fmt(p['actual']!),
        fmt(p['stock']!),
        fmt(p['netReq']!),
        fmt(p['additional']!),
        fmt(p['finalReq']!),
        fmt(p['cost']!),
        fmt(k['actual']!),
        fmt(k['stock']!),
        fmt(k['netReq']!),
        fmt(k['additional']!),
        fmt(k['finalReq']!),
        fmt(k['cost']!),
        fmt(m['actual']!),
        fmt(m['stock']!),
        fmt(m['netReq']!),
        fmt(m['additional']!),
        fmt(m['finalReq']!),
        fmt(m['cost']!),
        fmt(y['actual']!),
        fmt(y['stock']!),
        fmt(y['netReq']!),
        fmt(y['additional']!),
        fmt(y['finalReq']!),
        fmt(y['cost']!),
        fmt(rowTotalCopies),
        fmt(rowTotalCost),
      ]));
    }

    // Append Summary Total Row
    String fmtTot(num val) => (val is int ? '$val' : (val as double).toStringAsFixed(2));
    rows.add(AnnexureRowData([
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
    ]));

    final reportTitle =
        'Requirement of $standardRange $syllabus Text Books for the year $ayName ($community)';

    return AnnexureReportData(
      title: reportTitle,
      code: '${syllabus}_REQUIREMENT_${community}_${standardRange.replaceAll(' ', '_')}',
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
    String standardRange = 'All Standards', // e.g. 'All Standards', 'Pre-Primary (LKG & UKG)', 'Primary (I to V)', 'Middle (VI to VIII)', 'Elementary (I to VIII)', 'Secondary (IX & X)', 'Higher Sec (XI & XII)', 'Secondary & Higher Sec (IX to XII)'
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
    final classLevels = await db.query('class_levels', orderBy: 'display_order ASC');
    final Map<int, String> classIdToName = {};
    final Map<String, int> classNameToId = {};
    for (var cl in classLevels) {
      final id = cl['id'] as int;
      final name = (cl['name'] as String).trim();
      classIdToName[id] = name;
      classNameToId[name.toLowerCase()] = id;
    }

    // 2. Fetch Notebook Items matching notebookType & standardRange
    String nbSql = '''
      SELECT ni.*, cl.name as class_name, cl.display_order
      FROM notebook_items ni
      JOIN class_levels cl ON ni.class_level_id = cl.id
      WHERE 1=1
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
      if (sr.contains('pre-primary') || sr.contains('lkg') || sr.contains('ukg')) {
        return allText.contains('lkg') || allText.contains('ukg');
      }
      if (sr.contains('elementary') || sr.contains('i to viii') || sr.contains('1 to 8')) {
        return ['1', '2', '3', '4', '5', '6', '7', '8', 'i', 'ii', 'iii', 'iv', 'v', 'vi', 'vii', 'viii']
            .any((t) => allText.contains(t));
      }
      if (sr.contains('secondary & higher sec') || sr.contains('ix to xii') || sr.contains('9 to 12')) {
        return ['9', '10', '11', '12', 'ix', 'x', 'xi', 'xii']
            .any((t) => allText.contains(t));
      }
      if (sr.contains('higher sec') || sr.contains('xi & xii') || sr.contains('11 & 12') || sr.contains('11 to 12')) {
        return allText.contains('11') || allText.contains('12') || allText.contains('xi') || allText.contains('xii');
      }
      if (sr.contains('secondary') || sr.contains('ix & x') || sr.contains('9 & 10') || sr.contains('9 to 10')) {
        return allText.contains('9') || allText.contains('10') || allText.contains('ix') || allText.contains('x');
      }
      if (sr.contains('middle') || sr.contains('vi to viii') || sr.contains('6 to 8')) {
        return allText.contains('6') || allText.contains('7') || allText.contains('8') || allText.contains('vi') || allText.contains('vii') || allText.contains('viii');
      }
      if (sr.contains('primary') || sr.contains('i to v') || sr.contains('1 to 5')) {
        return allText.contains('1') || allText.contains('2') || allText.contains('3') || allText.contains('4') || allText.contains('5');
      }
      return allText.contains(sr);
    }

    // Filter by standardRange
    final filteredNbRows = nbRows.where((nb) {
      final cName = (nb['class_name'] as String? ?? '').toLowerCase();
      final appClasses = (nb['applicable_classes'] as String? ?? '').toLowerCase();
      final allText = '$cName $appClasses';
      return matchStandardRange(allText);
    }).toList();

    // 3. Fetch Region-wise student census by class and caste
    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual ? 'actual_caste_student_counts' : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    String censusSql = '''
      SELECT 
        LOWER(COALESCE(r.name, 'puducherry')) as region_name,
        sc.class_level_id,
        COALESCE(cc.code, 'OEBC') as caste_code,
        s.management_type,
        SUM(COALESCE(csc.boys_count, sc.boys_count, 0)) as boys,
        SUM(COALESCE(csc.girls_count, sc.girls_count, 0)) as girls
      FROM $scTable sc
      JOIN schools s ON sc.school_id = s.id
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
    censusSql += ' GROUP BY r.name, sc.class_level_id, cc.code, s.management_type';

    final censusRows = await db.rawQuery(censusSql, censusArgs);

    final Map<String, Map<int, Map<String, int>>> regionClassDemand = {};
    for (var reg in regions) {
      regionClassDemand[reg.toLowerCase()] = {};
    }

    for (var row in censusRows) {
      final regRaw = (row['region_name'] as String? ?? 'puducherry').toLowerCase();
      String regKey = 'puducherry';
      if (regRaw.contains('karaikal')) regKey = 'karaikal';
      else if (regRaw.contains('mahe')) regKey = 'mahe';
      else if (regRaw.contains('yanam')) regKey = 'yanam';
      else regKey = 'puducherry';

      final classId = row['class_level_id'] as int;
      final caste = (row['caste_code'] as String? ?? '').toUpperCase();
      final count = ((row['boys'] as num?)?.toInt() ?? 0) + ((row['girls'] as num?)?.toInt() ?? 0);

      regionClassDemand[regKey] ??= {};
      regionClassDemand[regKey]![classId] ??= {'SC': 0, 'OEBC': 0, 'TOTAL': 0};

      if (caste == 'SC') {
        regionClassDemand[regKey]![classId]!['SC'] =
            (regionClassDemand[regKey]![classId]!['SC'] ?? 0) + count;
      } else {
        regionClassDemand[regKey]![classId]!['OEBC'] =
            (regionClassDemand[regKey]![classId]!['OEBC'] ?? 0) + count;
      }
      regionClassDemand[regKey]![classId]!['TOTAL'] =
          (regionClassDemand[regKey]![classId]!['TOTAL'] ?? 0) + count;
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

    String fmtPct(double p) => p.toString().replaceAll(RegExp(r'\.0$'), '');
    final pPctStr = fmtPct(getRegionBuffer('puducherry'));
    final kPctStr = fmtPct(getRegionBuffer('karaikal'));
    final mPctStr = fmtPct(getRegionBuffer('mahe'));
    final yPctStr = fmtPct(getRegionBuffer('yanam'));

    final headers = [
      'Std',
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

    int totalPuducherryActual = 0, totalPuducherryStock = 0, totalPuducherryReq = 0, totalPuducherryAdd = 0, totalPuducherryFinal = 0;
    double totalPuducherryCost = 0;

    int totalKaraikalActual = 0, totalKaraikalStock = 0, totalKaraikalReq = 0, totalKaraikalAdd = 0, totalKaraikalFinal = 0;
    double totalKaraikalCost = 0;

    int totalMaheActual = 0, totalMaheStock = 0, totalMaheReq = 0, totalMaheAdd = 0, totalMaheFinal = 0;
    double totalMaheCost = 0;

    int totalYanamActual = 0, totalYanamStock = 0, totalYanamReq = 0, totalYanamAdd = 0, totalYanamFinal = 0;
    double totalYanamCost = 0;

    int grandTotalCopies = 0;
    double grandTotalCost = 0;

    String? currentStdGroup;

    for (var nb in filteredNbRows) {
      final nbId = nb['id'] as int;
      final code = (nb['code'] as String? ?? '').trim();
      final isBufferExcluded = (excludedNotebookIds != null && excludedNotebookIds.contains(nbId)) ||
          (excludedNotebookCodes != null &&
              (excludedNotebookCodes.contains(code) ||
                  excludedNotebookCodes.contains(code.toUpperCase())));
      final name = (nb['name'] as String? ?? '').trim();
      final ruling = (nb['ruling_type'] as String? ?? '').trim();
      final pages = (nb['page_count'] as int? ?? 80);
      final nbType = (nb['type'] as String? ?? 'Notebook').trim();
      final fullDesc = '$name ($nbType, $ruling, $pages Pages)';
      final rate = (nb['rate'] as num?)?.toDouble() ?? 0.0;
      final primaryClassId = nb['class_level_id'] as int;
      final primaryClassName = classIdToName[primaryClassId] ?? 'Class';

      String stdLabel = primaryClassName
          .replaceAll('Class ', '')
          .replaceAll('Class', '')
          .trim();
      if (stdLabel == '11') stdLabel = 'XI';
      else if (stdLabel == '11 (Acc)') stdLabel = 'XI (Acc)';
      else if (stdLabel == '12') stdLabel = 'XII';
      else if (stdLabel == '12 (Acc)') stdLabel = 'XII (Acc)';
      else if (stdLabel == '10') stdLabel = 'X';
      else if (stdLabel == '9') stdLabel = 'IX';
      else if (stdLabel == '8') stdLabel = 'VIII';
      else if (stdLabel == '7') stdLabel = 'VII';
      else if (stdLabel == '6') stdLabel = 'VI';
      else if (stdLabel == '5') stdLabel = 'V';
      else if (stdLabel == '4') stdLabel = 'IV';
      else if (stdLabel == '3') stdLabel = 'III';
      else if (stdLabel == '2') stdLabel = 'II';
      else if (stdLabel == '1') stdLabel = 'I';

      final showStdLabel = (currentStdGroup != stdLabel) ? stdLabel : '';
      currentStdGroup = stdLabel;

      final appClassesStr = (nb['applicable_classes'] as String? ?? primaryClassName);
      final rawClassTokens = appClassesStr.split(',').map((c) => c.trim().toLowerCase()).toList();
      final List<int> applicableClassIds = [];
      for (var token in rawClassTokens) {
        final mId = classNameToId[token] ?? classNameToId['class $token'] ?? classNameToId['class ${token.toUpperCase()}'];
        if (mId != null && !applicableClassIds.contains(mId)) {
          applicableClassIds.add(mId);
        }
      }
      if (applicableClassIds.isEmpty) {
        applicableClassIds.add(primaryClassId);
      }

      final isElec = (nb['is_elective'] as int? ?? 0) == 1;
      final elecRegionCountsRaw = (nb['elective_region_counts'] as String?)?.trim();

      Map<String, Map<String, int>> granularRegionCounts = {};
      if (elecRegionCountsRaw != null && elecRegionCountsRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(elecRegionCountsRaw);
          if (decoded is Map) {
            decoded.forEach((k, v) {
              if (v is Map) {
                final rKey = k.toString().toLowerCase().trim();
                final rc11 = (v['class_11'] as num? ?? v['11'] as num? ?? 0).toInt();
                final rc11Acc = (v['class_11_acc'] as num? ?? v['11_acc'] as num? ?? v['11acc'] as num? ?? 0).toInt();
                final rc12 = (v['class_12'] as num? ?? v['12'] as num? ?? 0).toInt();
                final rc12Acc = (v['class_12_acc'] as num? ?? v['12_acc'] as num? ?? v['12acc'] as num? ?? 0).toInt();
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

      Map<String, Map<String, num>> regionResults = {};

      for (var reg in regions) {
        final regKey = reg.toLowerCase();
        int actualReq = 0;

        if (isElec || granularRegionCounts.isNotEmpty) {
          if (granularRegionCounts.isNotEmpty) {
            final regEntry = granularRegionCounts.entries
                .where((e) => regKey.contains(e.key) || e.key.contains(regKey))
                .firstOrNull;
            if (regEntry != null) {
              final rc11 = regEntry.value['class_11'] ?? 0;
              final rc11Acc = regEntry.value['class_11_acc'] ?? 0;
              final rc12 = regEntry.value['class_12'] ?? 0;
              final rc12Acc = regEntry.value['class_12_acc'] ?? 0;
              if (stdLabel == 'XI' || stdLabel == '11') {
                actualReq = rc11;
              } else if (stdLabel == 'XI (Acc)' || stdLabel == '11 (Acc)') {
                actualReq = rc11Acc;
              } else if (stdLabel == 'XII' || stdLabel == '12') {
                actualReq = rc12;
              } else if (stdLabel == 'XII (Acc)' || stdLabel == '12 (Acc)') {
                actualReq = rc12Acc;
              } else {
                actualReq = rc11 + rc11Acc + rc12 + rc12Acc;
              }
            } else {
              actualReq = 0;
            }
          } else {
            actualReq = 0;
          }
        } else {
          for (var cId in applicableClassIds) {
            final factor = nbClassQty['$nbId-$cId'] ?? 1;
            final demandMap = regionClassDemand[regKey]?[cId];
            final cCount = (community.toUpperCase() == 'SC')
                ? (demandMap?['SC'] ?? 0)
                : (community.toUpperCase() == 'OEBC'
                    ? (demandMap?['OEBC'] ?? 0)
                    : (demandMap?['TOTAL'] ?? 0));
            actualReq += (cCount * factor);
          }
        }

        final stock = 0;
        final netReq = (actualReq - stock) > 0 ? (actualReq - stock) : 0;
        final regBuffer = getRegionBuffer(regKey);
        final additional = (!isBufferExcluded && netReq > 0 && regBuffer > 0)
            ? (netReq * (regBuffer / 100.0)).ceil()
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

      final rowTotalCopies = (p['finalReq']! + k['finalReq']! + m['finalReq']! + y['finalReq']!).toInt();
      final rowTotalCost = (p['cost']! + k['cost']! + m['cost']! + y['cost']!).toDouble();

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

      String fmt(num val) => val == 0 ? '' : (val is int ? '$val' : val.toStringAsFixed(2));

      rows.add(AnnexureRowData([
        showStdLabel,
        code,
        fullDesc,
        rate > 0 ? rate.toStringAsFixed(2) : '',
        fmt(p['actual']!),
        fmt(p['stock']!),
        fmt(p['netReq']!),
        fmt(p['additional']!),
        fmt(p['finalReq']!),
        fmt(p['cost']!),
        fmt(k['actual']!),
        fmt(k['stock']!),
        fmt(k['netReq']!),
        fmt(k['additional']!),
        fmt(k['finalReq']!),
        fmt(k['cost']!),
        fmt(m['actual']!),
        fmt(m['stock']!),
        fmt(m['netReq']!),
        fmt(m['additional']!),
        fmt(m['finalReq']!),
        fmt(m['cost']!),
        fmt(y['actual']!),
        fmt(y['stock']!),
        fmt(y['netReq']!),
        fmt(y['additional']!),
        fmt(y['finalReq']!),
        fmt(y['cost']!),
        fmt(rowTotalCopies),
        fmt(rowTotalCost),
      ]));
    }

    String fmtTot(num val) => (val is int ? '$val' : (val as double).toStringAsFixed(2));
    rows.add(AnnexureRowData([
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
    ]));

    final reportTitle =
        'Requirement of $standardRange $notebookType Note Books for the year $ayName ($community)';

    return AnnexureReportData(
      title: reportTitle,
      code: '${notebookType.toUpperCase()}_NOTEBOOK_REQUIREMENT_${community}_${standardRange.replaceAll(' ', '_')}',
      headers: headers,
      rows: rows,
    );
  }

  /// Official Cloth Material Requirement Statement Generator (Exact Government Standard Format)
  /// Official Cloth Material Requirement Statement Generator (Exact Government Standard Format)
  Future<ClothMaterialRequirementReportResult> generateOfficialClothMaterialRequirementReport(
    int academicYearId, {
    int uniformSetCount = 2,
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);
    final prevAyName = await _getPreviousAcademicYearName(db, academicYearId, ayName);

    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    // Load dynamic uniform configurations for meters
    final configRows = await db.rawQuery('''
      SELECT uc.uniform_item_id, uc.class_level_id, cl.name as class_name, uc.gender, uc.meter, ui.name as item_name, ui.code as item_code
      FROM uniform_configurations uc
      JOIN class_levels cl ON uc.class_level_id = cl.id
      JOIN uniform_items ui ON uc.uniform_item_id = ui.id
    ''');

    // Default single-set meter statutory constants scaled strictly by uniformSetCount
    final shirtBoysMeters = List<double>.filled(14, 1.25 * uniformSetCount);
    final pantBoysMeters = List<double>.filled(14, 1.30 * uniformSetCount);
    for (int i = 7; i < 14; i++) {
      pantBoysMeters[i] = 1.50 * uniformSetCount; // 1.50m per set for Class 6-12
    }

    final shirtGirlsMeters = List<double>.filled(14, 1.25 * uniformSetCount);
    final skirtGirlsMeters = List<double>.filled(14, 0.0);
    for (int i = 2; i <= 6; i++) {
      skirtGirlsMeters[i] = 1.20 * uniformSetCount; // 1.20m per set for I to V
    }

    final chudiGirlsMeters = List<double>.filled(14, 0.0);
    final overcoatGirlsMeters = List<double>.filled(14, 0.0);
    for (int i = 7; i < 14; i++) {
      chudiGirlsMeters[i] = 1.40 * uniformSetCount; // 1.40m per set for VI to XII
      overcoatGirlsMeters[i] = 0.75 * uniformSetCount; // 0.75m per set for VI to XII
    }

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
        } else if (iCode.contains('pant') || iCode.contains('bottom') || iName.contains('pant') || iName.contains('bottom')) {
          pantBoysMeters[cIndex] = mDynamic;
        }
      }
      if (g == 'girls' || g == 'all') {
        if (iCode.contains('shirt') || iCode.contains('top') || iName.contains('shirt') || iName.contains('top')) {
          shirtGirlsMeters[cIndex] = mDynamic;
        } else if (iCode.contains('skirt') || iName.contains('skirt')) {
          skirtGirlsMeters[cIndex] = mDynamic;
        } else if (iCode.contains('chudi') || iCode.contains('pant') || iName.contains('chudi') || iName.contains('pant')) {
          chudiGirlsMeters[cIndex] = mDynamic;
        } else if (iCode.contains('coat') || iCode.contains('overcoat') || iName.contains('coat') || iName.contains('overcoat')) {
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
    }) {
      return ClothMaterialRequirementRow(
        label: label,
        isSectionHeader: isSectionHeader,
        isSubtotal: isSubtotal,
        isGrandTotal: isGrandTotal,
        std1: vals[2],
        std2: vals[3],
        std3: vals[4],
        std4: vals[5],
        std5: vals[6],
        std6: vals[7],
        std7: vals[8],
        std8: vals[9],
        lkgUkg: vals[0] + vals[1],
        std9: vals[10],
        std10: vals[11],
        std11: vals[12],
        std12: vals[13],
      );
    }

    final Map<String, RegionalClothRequirementStatement> regionalMap = {};
    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual ? 'actual_caste_student_counts' : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    for (var regName in regions) {
      final boysGovtOebc = List<int>.filled(14, 0);
      final boysAidedOebc = List<int>.filled(14, 0);
      final girlsGovtOebc = List<int>.filled(14, 0);
      final girlsAidedOebc = List<int>.filled(14, 0);

      final boysGovtSc = List<int>.filled(14, 0);
      final boysAidedSc = List<int>.filled(14, 0);
      final girlsGovtSc = List<int>.filled(14, 0);
      final girlsAidedSc = List<int>.filled(14, 0);

      String sql = '''
        SELECT 
          COALESCE(cc.code, 'OEBC') as caste_code,
          LOWER(r.name) as region_name,
          s.management_type,
          cl.name as class_name,
          SUM(COALESCE(csc.boys_count, sc.boys_count, 0)) as boys,
          SUM(COALESCE(csc.girls_count, sc.girls_count, 0)) as girls
        FROM $scTable sc
        JOIN class_levels cl ON sc.class_level_id = cl.id
        JOIN schools s ON sc.school_id = s.id
        LEFT JOIN zones z ON s.zone_id = z.id
        LEFT JOIN regions r ON z.region_id = r.id
        LEFT JOIN $cscTable csc ON csc.$cscFk = sc.id
        LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
        WHERE sc.academic_year_id = ?
      ''';
      final List<dynamic> whereArgs = [academicYearId];

      if (schoolTypeFilter != null && schoolTypeFilter.isNotEmpty && schoolTypeFilter != 'All School Types') {
        sql += ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
        whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
        whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      }

      sql += ' GROUP BY cc.code, r.name, s.management_type, cl.name';
      final res = await db.rawQuery(sql, whereArgs);

      for (var r in res) {
        final rName = r['region_name'] as String?;
        if (!_isRegionMatch(rName, regName)) continue;

        final caste = (r['caste_code'] as String? ?? '').toUpperCase();
        final mgmt = (r['management_type'] as String? ?? '').toLowerCase();
        final cName = r['class_name'] as String? ?? '';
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
      final totalBoysOebc = List<int>.generate(14, (i) => boysGovtOebc[i] + boysAidedOebc[i]);
      final shirtMetersBoysOebc = List<double>.generate(14, (i) => totalBoysOebc[i] * shirtBoysMeters[i]);
      final pantMetersBoysOebc = List<double>.generate(14, (i) => totalBoysOebc[i] * pantBoysMeters[i]);

      final boysOebcRows = [
        makeRow('Govt. Schools $studentYearLabel', boysGovtOebc),
        makeRow('Aided Schools $studentYearLabel', boysAidedOebc),
        makeRow('Total Beneficiaries', totalBoysOebc, isSubtotal: true),
        makeRow('Shirt material for $setsSuffix', shirtMetersBoysOebc),
        makeRow('Pant material for $setsSuffix', pantMetersBoysOebc),
      ];

      // 2. GIRLS (OEBC)
      final totalGirlsOebc = List<int>.generate(14, (i) => girlsGovtOebc[i] + girlsAidedOebc[i]);
      final shirtMetersGirlsOebc = List<double>.generate(14, (i) => totalGirlsOebc[i] * shirtGirlsMeters[i]);
      final skirtMetersGirlsOebc = List<double>.generate(14, (i) => totalGirlsOebc[i] * skirtGirlsMeters[i]);
      final chudiMetersGirlsOebc = List<double>.generate(14, (i) => totalGirlsOebc[i] * chudiGirlsMeters[i]);
      final overcoatMetersGirlsOebc = List<double>.generate(14, (i) => totalGirlsOebc[i] * overcoatGirlsMeters[i]);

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
      final totalBoysSc = List<int>.generate(14, (i) => boysGovtSc[i] + boysAidedSc[i]);
      final shirtMetersBoysSc = List<double>.generate(14, (i) => totalBoysSc[i] * shirtBoysMeters[i]);
      final pantMetersBoysSc = List<double>.generate(14, (i) => totalBoysSc[i] * pantBoysMeters[i]);

      final boysScRows = [
        makeRow('Govt. Schools $studentYearLabel', boysGovtSc),
        makeRow('Aided Schools $studentYearLabel', boysAidedSc),
        makeRow('Total Beneficiaries', totalBoysSc, isSubtotal: true),
        makeRow('Shirt material for $setsSuffix', shirtMetersBoysSc),
        makeRow('Pant material for $setsSuffix', pantMetersBoysSc),
      ];

      // 4. Girls (SC)
      final totalGirlsSc = List<int>.generate(14, (i) => girlsGovtSc[i] + girlsAidedSc[i]);
      final shirtMetersGirlsSc = List<double>.generate(14, (i) => totalGirlsSc[i] * shirtGirlsMeters[i]);
      final skirtMetersGirlsSc = List<double>.generate(14, (i) => totalGirlsSc[i] * skirtGirlsMeters[i]);
      final chudiMetersGirlsSc = List<double>.generate(14, (i) => totalGirlsSc[i] * chudiGirlsMeters[i]);
      final overcoatMetersGirlsSc = List<double>.generate(14, (i) => totalGirlsSc[i] * overcoatGirlsMeters[i]);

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
      final oebcTotalStrength = List<int>.generate(14, (i) => totalBoysOebc[i] + totalGirlsOebc[i]);
      final scTotalStrength = List<int>.generate(14, (i) => totalBoysSc[i] + totalGirlsSc[i]);
      final grandTotalStrength = List<int>.generate(14, (i) => oebcTotalStrength[i] + scTotalStrength[i]);

      final studentStrengthRows = [
        makeRow('OEBC Student Strength', oebcTotalStrength),
        makeRow('SC Student Strength', scTotalStrength),
        makeRow('Grand Total', grandTotalStrength, isGrandTotal: true),
      ];

      regionalMap[regName] = RegionalClothRequirementStatement(
        regionName: regName,
        academicYearName: ayName,
        previousAcademicYearName: prevAyName,
        boysOebcRows: boysOebcRows,
        girlsOebcRows: girlsOebcRows,
        boysScRows: boysScRows,
        girlsScRows: girlsScRows,
        studentStrengthRows: studentStrengthRows,
      );
    }

    return ClothMaterialRequirementReportResult(
      academicYearId: academicYearId,
      academicYearName: ayName,
      previousAcademicYearName: prevAyName,
      regionalStatements: regionalMap,
    );
  }

  /// 10. Statutory Cloth Material Requirement & Cost Matrix (Exact Official Standard Format)
  Future<AnnexureReportData> generateStatutoryClothRequirementReportData(
    int academicYearId, {
    int uniformSetCount = 2,
    String? regionFilter,
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    final report = await generateOfficialClothMaterialRequirementReport(
      academicYearId,
      uniformSetCount: uniformSetCount,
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

    final targetRegion = (regionFilter != null &&
            regionFilter.isNotEmpty &&
            regionFilter != 'All Regions')
        ? (report.regionalStatements.keys.firstWhere(
            (k) => _isRegionMatch(k, regionFilter),
            orElse: () => 'Puducherry',
          ))
        : 'Puducherry';

    final stmt = report.getStatement(targetRegion) ??
        report.regionalStatements.values.first;

    final List<AnnexureRowData> rows = [];

    void addSection(String sectionTitle, List<ClothMaterialRequirementRow> sRows) {
      rows.add(AnnexureRowData([
        '=== $sectionTitle ===',
        ...List.filled(16, ''),
      ]));
      for (var r in sRows) {
        rows.add(AnnexureRowData([
          r.label,
          r.std1.toString(),
          r.std2.toString(),
          r.std3.toString(),
          r.std4.toString(),
          r.std5.toString(),
          r.std6.toString(),
          r.std7.toString(),
          r.std8.toString(),
          r.total1To8.toString(),
          r.lkgUkg.toString(),
          r.std9.toString(),
          r.std10.toString(),
          r.std11.toString(),
          r.std12.toString(),
          r.total9To12.toString(),
          r.grandTotal.toString(),
        ]));
      }
    }

    addSection('BOYS (OEBC)', stmt.boysOebcRows);
    addSection('GIRLS (OEBC)', stmt.girlsOebcRows);
    addSection('BOYS (SC)', stmt.boysScRows);
    addSection('GIRLS (SC)', stmt.girlsScRows);
    addSection('Standard wise Student Strength', stmt.studentStrengthRows);

    return AnnexureReportData(
      title: stmt.heading,
      code: 'STATUTORY_CLOTH_MATERIAL_REQUIREMENT',
      headers: headers,
      rows: rows,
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
      tcRates['$cName-$gender'] = cost * 2.0; // 2 sets rate
    }

    double getTierRate(String gender, List<String> classNames, double fallbackRate) {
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
      {'name': 'Boys (I to V)', 'rate': getTierRate('Boys', ['Class 1', 'Class 2', 'Class 3', 'Class 4', 'Class 5', '1', '2', '3', '4', '5'], 100.0), 'gender': 'Boys', 'group': '1to5'},
      {'name': 'Girls (I to V)', 'rate': getTierRate('Girls', ['Class 1', 'Class 2', 'Class 3', 'Class 4', 'Class 5', '1', '2', '3', '4', '5'], 110.0), 'gender': 'Girls', 'group': '1to5'},
      {'name': 'Boys (VI to VIII)', 'rate': getTierRate('Boys', ['Class 6', 'Class 7', 'Class 8', '6', '7', '8'], 150.0), 'gender': 'Boys', 'group': '6to8'},
      {'name': 'Girls (VI to VIII)', 'rate': getTierRate('Girls', ['Class 6', 'Class 7', 'Class 8', '6', '7', '8'], 225.0), 'gender': 'Girls', 'group': '6to8'},
    ];

    final tiersHigher = [
      {'name': 'Boys (LKG & UKG)', 'rate': getTierRate('Boys', ['LKG', 'UKG'], 100.0), 'gender': 'Boys', 'group': 'kg'},
      {'name': 'Girls (LKG & UKG)', 'rate': getTierRate('Girls', ['LKG', 'UKG'], 100.0), 'gender': 'Girls', 'group': 'kg'},
      {'name': 'Boys (IX to XII)', 'rate': getTierRate('Boys', ['Class 9', 'Class 10', 'Class 11', 'Class 12', '9', '10', '11', '12'], 200.0), 'gender': 'Boys', 'group': '9to12'},
      {'name': 'Girls (IX to XII)', 'rate': getTierRate('Girls', ['Class 9', 'Class 10', 'Class 11', 'Class 12', '9', '10', '11', '12'], 275.0), 'gender': 'Girls', 'group': '9to12'},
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
    final cscTable = isActual ? 'actual_caste_student_counts' : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    String studentSql = '''
      SELECT 
        COALESCE(cc.code, 'OEBC') as caste_code,
        LOWER(r.name) as region_name,
        s.management_type,
        cl.id as class_level_id,
        cl.name as class_name,
        SUM(COALESCE(csc.boys_count, sc.boys_count, 0)) as boys,
        SUM(COALESCE(csc.girls_count, sc.girls_count, 0)) as girls
      FROM $scTable sc
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      LEFT JOIN $cscTable csc ON csc.$cscFk = sc.id
      LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
      WHERE sc.academic_year_id = ?
    ''';
    final List<dynamic> studentArgs = [academicYearId];

    if (schoolTypeFilter != null && schoolTypeFilter.isNotEmpty && schoolTypeFilter != 'All School Types') {
      studentSql += ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      studentArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      studentArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }

    studentSql += ' GROUP BY cc.code, r.name, s.management_type, cl.id, cl.name';
    final studentRows = await db.rawQuery(studentSql, studentArgs);

    StitchingCostStatementData buildStatement(String casteCategory) {
      final title = 'Statement Showing details of expenditure towards Stitching charges to $casteCategory Students for the Academic Year $ayName';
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

            final caste = (row['caste_code'] as String? ?? 'OEBC').toUpperCase();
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
      rows.add(const StitchingStatementRowData(item: 'Primary Classes', isSectionHeader: true));
      final primaryDataRows = tiersPrimary.map(processTier).toList();
      rows.addAll(primaryDataRows);

      final primaryTotal = StitchingStatementRowData(
        item: 'Total',
        isSubtotal: true,
        puducherryStudents: primaryDataRows.fold(0, (s, r) => s + r.puducherryStudents),
        puducherryCost: primaryDataRows.fold(0.0, (s, r) => s + r.puducherryCost),
        karaikalStudents: primaryDataRows.fold(0, (s, r) => s + r.karaikalStudents),
        karaikalCost: primaryDataRows.fold(0.0, (s, r) => s + r.karaikalCost),
        maheStudents: primaryDataRows.fold(0, (s, r) => s + r.maheStudents),
        maheCost: primaryDataRows.fold(0.0, (s, r) => s + r.maheCost),
        yanamStudents: primaryDataRows.fold(0, (s, r) => s + r.yanamStudents),
        yanamCost: primaryDataRows.fold(0.0, (s, r) => s + r.yanamCost),
        grandTotalCost: primaryDataRows.fold(0.0, (s, r) => s + r.grandTotalCost),
      );
      rows.add(primaryTotal);

      // Higher Classes
      rows.add(const StitchingStatementRowData(item: 'Higher Classes', isSectionHeader: true));
      final higherDataRows = tiersHigher.map(processTier).toList();
      rows.addAll(higherDataRows);

      final higherTotal = StitchingStatementRowData(
        item: 'Total',
        isSubtotal: true,
        puducherryStudents: higherDataRows.fold(0, (s, r) => s + r.puducherryStudents),
        puducherryCost: higherDataRows.fold(0.0, (s, r) => s + r.puducherryCost),
        karaikalStudents: higherDataRows.fold(0, (s, r) => s + r.karaikalStudents),
        karaikalCost: higherDataRows.fold(0.0, (s, r) => s + r.karaikalCost),
        maheStudents: higherDataRows.fold(0, (s, r) => s + r.maheStudents),
        maheCost: higherDataRows.fold(0.0, (s, r) => s + r.maheCost),
        yanamStudents: higherDataRows.fold(0, (s, r) => s + r.yanamStudents),
        yanamCost: higherDataRows.fold(0.0, (s, r) => s + r.yanamCost),
        grandTotalCost: higherDataRows.fold(0.0, (s, r) => s + r.grandTotalCost),
      );
      rows.add(higherTotal);

      // Final Row
      final finalRow = StitchingStatementRowData(
        item: 'Total Stitching Charges',
        isGrandTotal: true,
        puducherryStudents: primaryTotal.puducherryStudents + higherTotal.puducherryStudents,
        puducherryCost: primaryTotal.puducherryCost + higherTotal.puducherryCost,
        karaikalStudents: primaryTotal.karaikalStudents + higherTotal.karaikalStudents,
        karaikalCost: primaryTotal.karaikalCost + higherTotal.karaikalCost,
        maheStudents: primaryTotal.maheStudents + higherTotal.maheStudents,
        maheCost: primaryTotal.maheCost + higherTotal.maheCost,
        yanamStudents: primaryTotal.yanamStudents + higherTotal.yanamStudents,
        yanamCost: primaryTotal.yanamCost + higherTotal.yanamCost,
        grandTotalCost: primaryTotal.grandTotalCost + higherTotal.grandTotalCost,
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
      rows.add(AnnexureRowData([
        '=== ${stmt.title} ===',
        ...List.filled(10, ''),
      ]));

      for (var r in stmt.rows) {
        if (r.isSectionHeader) {
          rows.add(AnnexureRowData([
            '--- ${r.item} ---',
            ...List.filled(10, ''),
          ]));
        } else {
          rows.add(AnnexureRowData([
            r.item,
            r.isSubtotal || r.isGrandTotal ? '—' : r.rateForTwoSets.toStringAsFixed(0),
            r.puducherryStudents.toString(),
            r.puducherryCost.toStringAsFixed(0),
            r.karaikalStudents.toString(),
            r.karaikalCost.toStringAsFixed(0),
            r.maheStudents.toString(),
            r.maheCost.toStringAsFixed(0),
            r.yanamStudents.toString(),
            r.yanamCost.toStringAsFixed(0),
            r.grandTotalCost.toStringAsFixed(0),
          ]));
        }
      }
    }

    appendStatement(report.oebcStatement);
    appendStatement(report.scStatement);

    return AnnexureReportData(
      title: 'Statement Showing Details of Expenditure towards Stitching Charges to OEBC & SC Students for the Academic Year ${report.academicYearName}',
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
    final classLevels = await db.query('class_levels');
    final Map<int, String> classIdToName = {};
    for (var c in classLevels) {
      classIdToName[c['id'] as int] = c['name'].toString().trim();
    }

    bool isClassInGroup(int classId, String group) {
      final rawName = (classIdToName[classId] ?? '').toLowerCase().replaceAll('class', '').trim();
      final numVal = int.tryParse(rawName);
      if (group == '1to8') {
        if (numVal != null) return numVal >= 1 && numVal <= 8;
        return ['1', '2', '3', '4', '5', '6', '7', '8', 'i', 'ii', 'iii', 'iv', 'v', 'vi', 'vii', 'viii'].contains(rawName);
      } else if (group == '6to8') {
        if (numVal != null) return numVal >= 6 && numVal <= 8;
        return ['6', '7', '8', 'vi', 'vii', 'viii'].contains(rawName);
      } else if (group == 'sec_sc') {
        if (rawName == 'lkg' || rawName == 'ukg') return true;
        if (numVal != null) return numVal >= 9 && numVal <= 12;
        return ['9', '10', '11', '12', 'ix', 'x', 'xi', 'xii'].contains(rawName);
      } else if (group == '9to12') {
        if (numVal != null) return numVal >= 9 && numVal <= 12;
        return ['9', '10', '11', '12', 'ix', 'x', 'xi', 'xii'].contains(rawName);
      }
      return false;
    }

    // Dynamic uniform configurations lookup
    final configRows = await db.rawQuery('''
      SELECT uc.uniform_item_id, uc.class_level_id, uc.gender, uc.meter
      FROM uniform_configurations uc
    ''');
    final Map<String, double> configMeters = {};
    for (var r in configRows) {
      final itemId = r['uniform_item_id'] as int;
      final clId = r['class_level_id'] as int;
      final g = (r['gender'] as String? ?? 'all').toLowerCase().trim();
      final m = (r['meter'] as num?)?.toDouble() ?? 0.0;
      configMeters['${itemId}_${clId}_$g'] = m;
    }

    final double setsMultiplier = uniformSetCount / 2.0;

    double getMeter(int itemId, int classId, String gender, String garmentType) {
      double baseM = 1.0;
      final k1 = '${itemId}_${classId}_${gender.toLowerCase()}';
      if (configMeters.containsKey(k1) && configMeters[k1]! > 0) {
        baseM = configMeters[k1]!;
      } else {
        final k2 = '${itemId}_${classId}_all';
        if (configMeters.containsKey(k2) && configMeters[k2]! > 0) {
          baseM = configMeters[k2]!;
        } else {
          bool found = false;
          for (var k in configMeters.keys) {
            if (k.startsWith('${itemId}_') && configMeters[k]! > 0) {
              baseM = configMeters[k]!;
              found = true;
              break;
            }
          }
          if (!found) {
            switch (garmentType) {
              case 'shirt':
                baseM = 2.5; // default 2 sets
                break;
              case 'pant':
                baseM = 2.6; // default 2 sets
                break;
              case 'chudi':
                baseM = 2.8; // default 2 sets
                break;
              case 'overcoat':
                baseM = 1.5; // default 2 sets
                break;
              default:
                baseM = 2.0;
            }
          }
        }
      }
      return baseM * setsMultiplier;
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
    final pantItem = findItem(['bottom', 'pant', 'skirt']);
    final chudiItem = findItem(['chudi', 'girls_pant', 'pant']);
    final overcoatItem = findItem(['overcoat']);

    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual ? 'actual_caste_student_counts' : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    // Load student beneficiaries dynamically from database
    final studentRows = await db.rawQuery('''
      SELECT 
        COALESCE(cc.code, 'OEBC') as caste_code,
        LOWER(r.name) as region_name,
        cl.id as class_level_id,
        cl.name as class_name,
        SUM(COALESCE(csc.boys_count, sc.boys_count, 0)) as boys,
        SUM(COALESCE(csc.girls_count, sc.girls_count, 0)) as girls
      FROM $scTable sc
      JOIN class_levels cl ON sc.class_level_id = cl.id
      JOIN schools s ON sc.school_id = s.id
      LEFT JOIN zones z ON s.zone_id = z.id
      LEFT JOIN regions r ON z.region_id = r.id
      LEFT JOIN $cscTable csc ON csc.$cscFk = sc.id
      LEFT JOIN caste_categories cc ON csc.caste_category_id = cc.id
      WHERE sc.academic_year_id = ?
      GROUP BY cc.code, r.name, cl.id, cl.name
    ''', [academicYearId]);

    final bool hasScRecords = studentRows.any((r) => (r['caste_code'] as String? ?? '').toUpperCase().contains('SC'));

    List<String> buildClothRow({
      required String label,
      required Map<String, dynamic>? item,
      required String targetGroup,
      required String garmentType,
      bool scOnly = false,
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
        double regMeters = 0;

        for (var row in studentRows) {
          final rName = row['region_name'] as String?;
          if (!_isRegionMatch(rName, regName)) continue;

          final caste = (row['caste_code'] as String? ?? 'OEBC').toUpperCase();
          if (scOnly && hasScRecords && !caste.contains('SC')) continue;

          final classId = row['class_level_id'] as int;
          if (!isClassInGroup(classId, targetGroup)) continue;

          final boys = (row['boys'] as num?)?.toInt() ?? 0;
          final girls = (row['girls'] as num?)?.toInt() ?? 0;

          if (garmentType == 'shirt' || garmentType == 'pant') {
            final bMeter = getMeter(itemId, classId, 'boys', garmentType);
            final gMeter = getMeter(itemId, classId, 'girls', garmentType);
            regMeters += (boys * bMeter * uniformSetCount) + (girls * gMeter * uniformSetCount);
          } else if (garmentType == 'chudi' || garmentType == 'overcoat') {
            final gMeter = getMeter(itemId, classId, 'girls', garmentType);
            regMeters += (girls * gMeter * uniformSetCount);
          }
        }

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
      double pudM = 0, pudC = 0, karM = 0, karC = 0, mahM = 0, mahC = 0, yanM = 0, yanC = 0, totM = 0, totC = 0;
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
      rows.add(AnnexureRowData([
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
      ]));
    }

    // ==========================================
    // TABLE 1: Standards I to VIII Students
    // ==========================================
    rows.add(AnnexureRowData([
      '=== REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF I TO VIII std STUDENTS ===',
      '', '', '', '', '', '', '', '', '', '', '',
    ]));

    final t1Rows = <List<String>>[];
    t1Rows.add(buildClothRow(
      label: 'Shirt Material for boys and Girls (I to VIII)',
      item: shirtItem,
      targetGroup: '1to8',
      garmentType: 'shirt',
    ));
    t1Rows.add(buildClothRow(
      label: 'Pant/Skirt Material for boys and Girls (I to VIII)',
      item: pantItem,
      targetGroup: '1to8',
      garmentType: 'pant',
    ));
    t1Rows.add(buildClothRow(
      label: 'Chudi Pant for Girls (VI to VIII)',
      item: chudiItem,
      targetGroup: '6to8',
      garmentType: 'chudi',
    ));
    t1Rows.add(buildClothRow(
      label: 'Overcoat for girls (VI to VIII)',
      item: overcoatItem,
      targetGroup: '6to8',
      garmentType: 'overcoat',
    ));

    for (var r in t1Rows) {
      rows.add(AnnexureRowData(r));
    }
    addSectionTotalRow(t1Rows);

    // ==========================================
    // TABLE 2: Standards LKG & UKG, IX to XII SC Students
    // ==========================================
    rows.add(AnnexureRowData([
      '=== REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF LKG & UKG ,IX to XII std SC STUDENTS FOR THE ACADEMIC YEAR $ayName ===',
      '', '', '', '', '', '', '', '', '', '', '',
    ]));

    final t2Rows = <List<String>>[];
    t2Rows.add(buildClothRow(
      label: 'Shirt Material for boys and Girls (LKG & UKG ,IX to XII std)',
      item: shirtItem,
      targetGroup: 'sec_sc',
      garmentType: 'shirt',
      scOnly: true,
    ));
    t2Rows.add(buildClothRow(
      label: 'Pant/Skirt Material for boys and Girls (LKG & UKG ,IX to XII std)',
      item: pantItem,
      targetGroup: 'sec_sc',
      garmentType: 'pant',
      scOnly: true,
    ));
    t2Rows.add(buildClothRow(
      label: 'Chudi Pant for Girls (IX to XII std)',
      item: chudiItem,
      targetGroup: '9to12',
      garmentType: 'chudi',
      scOnly: true,
    ));
    t2Rows.add(buildClothRow(
      label: 'Overcoat for girls (IX to XII std)',
      item: overcoatItem,
      targetGroup: '9to12',
      garmentType: 'overcoat',
      scOnly: true,
    ));

    for (var r in t2Rows) {
      rows.add(AnnexureRowData(r));
    }
    addSectionTotalRow(t2Rows);

    // ==========================================
    // COMBINED GRAND TOTAL
    // ==========================================
    rows.add(AnnexureRowData([
      '=== COMBINED GRAND TOTAL OF ALL STANDARDS & CATEGORIES ===',
      '', '', '', '', '', '', '', '', '', '', '',
    ]));

    final allRows = [...t1Rows, ...t2Rows];
    double grandPudM = 0, grandPudC = 0, grandKarM = 0, grandKarC = 0, grandMahM = 0, grandMahC = 0, grandYanM = 0, grandYanC = 0, grandTotM = 0, grandTotC = 0;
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

    rows.add(AnnexureRowData([
      'COMBINED GRAND TOTAL',
      '—',
      grandPudM.toStringAsFixed(1), grandPudC.toStringAsFixed(2),
      grandKarM.toStringAsFixed(1), grandKarC.toStringAsFixed(2),
      grandMahM.toStringAsFixed(1), grandMahC.toStringAsFixed(2),
      grandYanM.toStringAsFixed(1), grandYanC.toStringAsFixed(2),
      grandTotM.toStringAsFixed(1), grandTotC.toStringAsFixed(2),
    ]));

    return AnnexureReportData(
      title: 'Region-Wise Expenditure Sanction towards Supply of Uniform Materials for Academic Year $ayName',
      code: 'STATUTORY_CLOTH_COST_REPORT',
      headers: headers,
      rows: rows,
    );
  }

  /// Export Report Data to Excel file with location picker
  Future<String> exportReportToExcel(AnnexureReportData report) async {
    final excel = Excel.createExcel();
    final Sheet sheet = excel[report.code];
    excel.delete('Sheet1');

    final isRegionalReport = report.code.contains('_REQUIREMENT_');

    if (isRegionalReport) {
      sheet.appendRow([TextCellValue(report.title)]);
      sheet.appendRow([TextCellValue('')]);

      // Row 1 Header: Region groupings
      sheet.appendRow([
        TextCellValue('Std'),
        TextCellValue('Subject code'),
        TextCellValue('Subject'),
        TextCellValue('Rate'),
        TextCellValue('Puducherry'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Karaikal'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Mahe'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Yanam'),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue(''),
        TextCellValue('Total No. of copies'),
        TextCellValue('Total Cost'),
      ]);

      final pAddHdr = report.headers.length > 7 ? report.headers[7].replaceAll('Puducherry ', '') : 'Additional';
      final kAddHdr = report.headers.length > 13 ? report.headers[13].replaceAll('Karaikal ', '') : 'Additional';
      final mAddHdr = report.headers.length > 19 ? report.headers[19].replaceAll('Mahe ', '') : 'Additional';
      final yAddHdr = report.headers.length > 25 ? report.headers[25].replaceAll('Yanam ', '') : 'Additional';

      // Row 2 Header: Column sub-headers
      sheet.appendRow([
        TextCellValue(''),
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
    } else {
      sheet.appendRow([TextCellValue(report.title)]);
      sheet.appendRow(report.headers.map((h) => TextCellValue(h)).toList());
    }

    for (var r in report.rows) {
      final cellValues = <CellValue>[];
      for (int i = 0; i < r.cells.length; i++) {
        final cellStr = r.cells[i].trim();
        if (cellStr.isEmpty) {
          cellValues.add(TextCellValue(''));
        } else {
          final intVal = int.tryParse(cellStr);
          final doubleVal = double.tryParse(cellStr);
          if (intVal != null) {
            cellValues.add(IntCellValue(intVal));
          } else if (doubleVal != null) {
            cellValues.add(DoubleCellValue(doubleVal));
          } else {
            cellValues.add(TextCellValue(cellStr));
          }
        }
      }
      sheet.appendRow(cellValues);
    }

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
      final timestamp = DateTime.now().millisecondsSinceEpoch.toString().substring(7);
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
    if (cleanConfig == 'all' || cleanConfig.contains('all classes')) return true;

    final target = className.trim().toLowerCase();
    final parts = cleanConfig.split(RegExp(r'[,;]')).map((p) => p.trim()).where((p) => p.isNotEmpty).toList();

    for (final part in parts) {
      if (part == target) return true;
      if (target.contains(part) || part.contains(target)) return true;

      // Match numbers e.g. "1" matches "Class 1" or "I"
      final partDigits = RegExp(r'\d+').firstMatch(part)?.group(0);
      final targetDigits = RegExp(r'\d+').firstMatch(target)?.group(0);
      if (partDigits != null && targetDigits != null && partDigits == targetDigits) {
        return true;
      }
    }
    return false;
  }

  /// Helper to check if a class is in Primary / Middle range (Class 1 to 8) for Bags & Shoes
  static bool isPrimaryOrMiddleClass(String className) {
    final lower = className.toLowerCase().trim();
    if (lower.contains('lkg') || lower.contains('ukg') || lower.contains('kg') || lower.contains('pre')) return true;
    final digits = RegExp(r'\d+').firstMatch(lower)?.group(0);
    if (digits != null) {
      final numVal = int.tryParse(digits);
      if (numVal != null && numVal >= 1 && numVal <= 8) return true;
    }
    final romanMap = {'i': 1, 'ii': 2, 'iii': 3, 'iv': 4, 'v': 5, 'vi': 6, 'vii': 7, 'viii': 8};
    final stripped = lower.replaceAll('class', '').replaceAll('standard', '').replaceAll('std', '').trim();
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

    if (regionFilter != null && regionFilter.isNotEmpty && regionFilter != 'All Regions') {
      sql += ' AND r.name = ?';
      whereArgs.add(regionFilter);
    }
    if (zoneFilter != null && zoneFilter.isNotEmpty && zoneFilter != 'All Zones') {
      sql += ' AND z.name = ?';
      whereArgs.add(zoneFilter);
    }
    if (schoolFilter != null && schoolFilter.isNotEmpty && schoolFilter != 'All Schools') {
      sql += ' AND s.name = ?';
      whereArgs.add(schoolFilter);
    }
    if (schoolTypeFilter != null && schoolTypeFilter.isNotEmpty && schoolTypeFilter != 'All School Types') {
      sql += ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }

    sql += ' ORDER BY s.udise_code ASC, s.name ASC';

    final schools = await db.rawQuery(sql, whereArgs);

    // 2. Fetch student census counts for the academic year grouped by school & class
    final countTable = isActual ? 'actual_student_counts' : 'student_counts';
    final studentSql = '''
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
      final total = ((row['boys'] as num?)?.toInt() ?? 0) + ((row['girls'] as num?)?.toInt() ?? 0);
      schoolStudents.putIfAbsent(sId, () => []).add({'class': cName, 'total': total});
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

      final schoolTotalBeneficiaries = uniformBeneficiaries +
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
    String format = 'all_demographics', // 'combined', 'sc', 'oebc', 'all_demographics'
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

    if (regionFilter != null && regionFilter.isNotEmpty && regionFilter != 'All Regions') {
      sql += ' AND r.name = ?';
      whereArgs.add(regionFilter);
    }
    if (zoneFilter != null && zoneFilter.isNotEmpty && zoneFilter != 'All Zones') {
      sql += ' AND z.name = ?';
      whereArgs.add(zoneFilter);
    }
    if (schoolFilter != null && schoolFilter.isNotEmpty && schoolFilter != 'All Schools') {
      sql += ' AND s.name = ?';
      whereArgs.add(schoolFilter);
    }
    if (schoolTypeFilter != null && schoolTypeFilter.isNotEmpty && schoolTypeFilter != 'All School Types') {
      sql += ' AND (LOWER(s.management_type) LIKE ? OR LOWER(s.status) LIKE ?)';
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
      whereArgs.add('%${schoolTypeFilter.toLowerCase()}%');
    }

    sql += ' ORDER BY s.udise_code ASC, s.name ASC';

    final schools = await db.rawQuery(sql, whereArgs);

    // 2. Fetch demographic breakdown from student census
    final countTable = isActual ? 'actual_student_counts' : 'student_counts';
    final casteCountTable = isActual ? 'actual_caste_student_counts' : 'caste_student_counts';
    final fkColumn = isActual ? 'actual_student_count_id' : 'student_count_id';

    final censusSql = '''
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
    final totalSql = '''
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
      schoolDemographics.putIfAbsent(sId, () => {'SC': {'b': 0, 'g': 0}, 'OEBC': {'b': 0, 'g': 0}});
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

      final demo = schoolDemographics[sId] ?? {'SC': {'b': 0, 'g': 0}, 'OEBC': {'b': 0, 'g': 0}};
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
      reportTitle = 'Overall Student Census Count (SC Demographic Breakdown) [$ayName]';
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
      reportTitle = 'Overall Student Census Count (OEBC Demographic Breakdown) [$ayName]';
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
      reportTitle = 'Overall Student Census & Demographic Distribution Matrix (SC + OEBC + Combined) [$ayName]';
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
    sb.writeln(report.headers.map((h) => '"${h.replaceAll('"', '""')}"').join(','));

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
      final timestamp = DateTime.now().millisecondsSinceEpoch.toString().substring(7);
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
}
