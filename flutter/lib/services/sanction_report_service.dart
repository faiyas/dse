import '../database/database_helper.dart';
import '../models/sanction_report_model.dart';

class SanctionReportService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<String> _getAcademicYearName(dynamic db, int academicYearId) async {
    final res = await db.query(
      'academic_years',
      columns: ['name'],
      where: 'id = ?',
      whereArgs: [academicYearId],
      limit: 1,
    );
    if (res.isNotEmpty && res.first['name'] != null) {
      return (res.first['name'] as String).trim();
    }
    return '2026-27';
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

  bool _isRegionMatch(String? dbRegion, String targetRegion) {
    final raw = (dbRegion ?? '').toLowerCase().trim();
    final target = targetRegion.toLowerCase().trim();
    if (target.contains('puducherry') || target.contains('pondicherry') || target == 'pdy' || target == 'py001') {
      return raw.isEmpty ||
          raw.contains('puducherry') ||
          raw.contains('pondicherry') ||
          raw.contains('pondy') ||
          raw == 'pdy' ||
          raw == 'py001';
    }
    if (target.contains('karaikal') || target == 'kkl' || target == 'py004') {
      return raw.contains('karaikal') || raw == 'kkl' || raw == 'py004';
    }
    if (target.contains('mahe') || target == 'py002') {
      return raw.contains('mahe') || raw == 'py002';
    }
    if (target.contains('yanam') || target == 'py003') {
      return raw.contains('yanam') || raw == 'py003';
    }
    return raw == target;
  }

  /// Master Dynamic Sanction Report Generator for Uniform Materials
  /// Supports both Estimation (isActual = false) and Actual (isActual = true) modes
  Future<SanctionReportResult> generateOfficialUniformSanctionReport(
    int academicYearId, {
    int uniformSetCount = 2,
    String? schoolTypeFilter,
    bool isActual = false,
  }) async {
    final db = await _dbHelper.database;
    final ayName = await _getAcademicYearName(db, academicYearId);
    final prevAyName = await _getPreviousAcademicYearName(db, academicYearId, ayName);

    final regions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];

    // 1. Fetch Dynamic Rates from uniform_items and Global Budget
    final itemRows = await db.query('uniform_items');
    final Map<String, Map<String, dynamic>> itemsMap = {};
    for (var r in itemRows) {
      final code = (r['code'] as String? ?? '').toLowerCase();
      final name = (r['name'] as String? ?? '').toLowerCase();
      itemsMap[code] = r;
      itemsMap[name] = r;
    }

    Map<String, dynamic>? findItem(List<String> keywords) {
      for (var kw in keywords) {
        final lkw = kw.toLowerCase();
        for (var entry in itemsMap.entries) {
          if (entry.key.contains(lkw)) return entry.value;
        }
      }
      return null;
    }

    final shirtItem = findItem(['shirt', 'shirting', 'top']);
    final pantItem = findItem(['pant', 'suiting', 'trouser', 'bottom']);
    final skirtItem = findItem(['skirt', 'suiting']);
    final chudiItem = findItem(['chudi', 'salwar', 'kurta', 'pant']);
    final overcoatItem = findItem(['coat', 'overcoat', 'waistcoat', 'jacket']);

    double getRate(Map<String, dynamic>? item, double fallback) {
      if (item != null) {
        final r = (item['rate_per_meter'] as num?)?.toDouble() ??
            (item['rate'] as num?)?.toDouble() ??
            0.0;
        if (r > 0) return r;
      }
      return fallback;
    }

    // Dynamic Rates (fetched live from database)
    final double shirtRate = getRate(shirtItem, 61.81);
    final double pantSkirtRate = getRate(pantItem ?? skirtItem, 156.90);
    final double chudiRate = getRate(chudiItem, 89.54);
    final double overcoatRate = getRate(overcoatItem, 68.15);

    // 2. Fetch Dynamic Meters from uniform_configurations
    final configRows = await db.rawQuery('''
      SELECT uc.uniform_item_id, uc.class_level_id, cl.name as class_name, uc.gender, uc.meter, ui.name as item_name, ui.code as item_code
      FROM uniform_configurations uc
      JOIN class_levels cl ON uc.class_level_id = cl.id
      JOIN uniform_items ui ON uc.uniform_item_id = ui.id
    ''');

    // Default meter statutory constants scaled by uniformSetCount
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

    // 3. Query Student Strengths dynamically (Separated for SC and OEBC)
    final scTable = isActual ? 'actual_student_counts' : 'student_counts';
    final cscTable = isActual ? 'actual_caste_student_counts' : 'caste_student_counts';
    final cscFk = isActual ? 'actual_student_count_id' : 'student_count_id';

    final Map<String, List<int>> boysScByRegion = {
      'Puducherry': List<int>.filled(14, 0),
      'Karaikal': List<int>.filled(14, 0),
      'Mahe': List<int>.filled(14, 0),
      'Yanam': List<int>.filled(14, 0),
    };
    final Map<String, List<int>> girlsScByRegion = {
      'Puducherry': List<int>.filled(14, 0),
      'Karaikal': List<int>.filled(14, 0),
      'Mahe': List<int>.filled(14, 0),
      'Yanam': List<int>.filled(14, 0),
    };

    final Map<String, List<int>> boysOebcByRegion = {
      'Puducherry': List<int>.filled(14, 0),
      'Karaikal': List<int>.filled(14, 0),
      'Mahe': List<int>.filled(14, 0),
      'Yanam': List<int>.filled(14, 0),
    };
    final Map<String, List<int>> girlsOebcByRegion = {
      'Puducherry': List<int>.filled(14, 0),
      'Karaikal': List<int>.filled(14, 0),
      'Mahe': List<int>.filled(14, 0),
      'Yanam': List<int>.filled(14, 0),
    };

    String sql = '''
      SELECT 
        COALESCE(cc.code, 'OEBC') as caste_code,
        LOWER(r.name) as region_name,
        r.code as region_code,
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

    sql += ' GROUP BY cc.code, r.name, r.code, cl.name';
    final scRes = await db.rawQuery(sql, whereArgs);

    for (var r in scRes) {
      final caste = (r['caste_code'] as String? ?? '').toUpperCase();
      final rName = r['region_name'] as String?;
      final rCode = r['region_code'] as String?;
      final cName = r['class_name'] as String? ?? '';
      final bCount = (r['boys'] as num?)?.toInt() ?? 0;
      final gCount = (r['girls'] as num?)?.toInt() ?? 0;

      final cIndex = _resolveClassIndex(cName);
      if (cIndex == null) continue;

      final isSc = caste.contains('SC');

      for (var reg in regions) {
        if (_isRegionMatch(rName, reg) || _isRegionMatch(rCode, reg)) {
          if (isSc) {
            boysScByRegion[reg]![cIndex] += bCount;
            girlsScByRegion[reg]![cIndex] += gCount;
          } else {
            boysOebcByRegion[reg]![cIndex] += bCount;
            girlsOebcByRegion[reg]![cIndex] += gCount;
          }
          break;
        }
      }
    }

    // Helper: Compute Actual Requirement (Meters) and Cost for a garment across indices and student pool
    SanctionItemRow buildItemRow({
      required String label,
      required double rate,
      required List<int> classIndices,
      required String garmentType,
      required bool isScPool,
    }) {
      double computeMeters(String reg) {
        double m = 0.0;
        final boys = isScPool ? boysScByRegion[reg]! : boysOebcByRegion[reg]!;
        final girls = isScPool ? girlsScByRegion[reg]! : girlsOebcByRegion[reg]!;

        for (var idx in classIndices) {
          if (garmentType == 'shirt') {
            m += (boys[idx] * shirtBoysMeters[idx]) + (girls[idx] * shirtGirlsMeters[idx]);
          } else if (garmentType == 'pant_skirt') {
            m += (boys[idx] * pantBoysMeters[idx]);
            if (idx >= 2 && idx <= 6) {
              m += (girls[idx] * skirtGirlsMeters[idx]);
            } else {
              m += (girls[idx] * pantBoysMeters[idx]);
            }
          } else if (garmentType == 'chudi') {
            m += (girls[idx] * chudiGirlsMeters[idx]);
          } else if (garmentType == 'overcoat') {
            m += (girls[idx] * overcoatGirlsMeters[idx]);
          }
        }
        return m;
      }

      final pudReq = computeMeters('Puducherry');
      final pudCost = pudReq * rate;

      final karReq = computeMeters('Karaikal');
      final karCost = karReq * rate;

      final mahReq = computeMeters('Mahe');
      final mahCost = mahReq * rate;

      final yanReq = computeMeters('Yanam');
      final yanCost = yanReq * rate;

      final totReq = pudReq + karReq + mahReq + yanReq;
      final totCost = pudCost + karCost + mahCost + yanCost;

      return SanctionItemRow(
        item: label,
        ratePerUnit: rate,
        puducherryReq: pudReq,
        puducherryCost: pudCost,
        karaikalReq: karReq,
        karaikalCost: karCost,
        maheReq: mahReq,
        maheCost: mahCost,
        yanamReq: yanReq,
        yanamCost: yanCost,
        totalRequirement: totReq,
        totalCost: totCost,
      );
    }

    // =========================================================================
    // STATEMENT 1: I TO VIII SC STUDENTS (EXACT VERBATIM FORMAT)
    // =========================================================================
    final stmt1Indices = [2, 3, 4, 5, 6, 7, 8, 9]; // Standards I to VIII
    final stmt1Girls6To8 = [7, 8, 9]; // Standards VI to VIII

    final stmt1Rows = [
      buildItemRow(
        label: 'Shirt Material for boys and Girls (I to VIII)',
        rate: shirtRate,
        classIndices: stmt1Indices,
        garmentType: 'shirt',
        isScPool: true,
      ),
      buildItemRow(
        label: 'Pant/Skiirt Material for boys and Girls (I to VIII)',
        rate: pantSkirtRate,
        classIndices: stmt1Indices,
        garmentType: 'pant_skirt',
        isScPool: true,
      ),
      buildItemRow(
        label: 'Chudi Pant for Girls (VI to VIII)',
        rate: chudiRate,
        classIndices: stmt1Girls6To8,
        garmentType: 'chudi',
        isScPool: true,
      ),
      buildItemRow(
        label: 'Overcoat for girls (VI to VIII)',
        rate: overcoatRate,
        classIndices: stmt1Girls6To8,
        garmentType: 'overcoat',
        isScPool: true,
      ),
    ];
    final stmt1Total = SanctionItemRow.calculateTotal(stmt1Rows, label: 'Total');

    final statement1 = SanctionStatementData(
      heading:
          'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF I TO VIII SC STUDENTS FOR THE ACADEMIC YEAR $ayName',
      categoryOrClassGroup: 'I TO VIII SC STUDENTS',
      rows: stmt1Rows,
      totalRow: stmt1Total,
    );

    // =========================================================================
    // STATEMENT 2: LKG &UKG ,IX to XII std SC STUDENTS (EXACT VERBATIM FORMAT)
    // =========================================================================
    final stmt2Indices = [0, 1, 10, 11, 12, 13]; // LKG, UKG, IX, X, XI, XII
    final stmt2Girls9To12 = [10, 11, 12, 13]; // Standards IX to XII

    final stmt2Rows = [
      buildItemRow(
        label: 'Shirt Material for boys and Girls (LKG &UKG ,IX to XII std)',
        rate: shirtRate,
        classIndices: stmt2Indices,
        garmentType: 'shirt',
        isScPool: true,
      ),
      buildItemRow(
        label: 'Pant/Skiirt Material for boys and Girls (LKG &UKG ,IX to XII std)',
        rate: pantSkirtRate,
        classIndices: stmt2Indices,
        garmentType: 'pant_skirt',
        isScPool: true,
      ),
      buildItemRow(
        label: 'Chudi Pant for Girls (IX to XII std)',
        rate: chudiRate,
        classIndices: stmt2Girls9To12,
        garmentType: 'chudi',
        isScPool: true,
      ),
      buildItemRow(
        label: 'Overcoat for girls (IX to XII std)',
        rate: overcoatRate,
        classIndices: stmt2Girls9To12,
        garmentType: 'overcoat',
        isScPool: true,
      ),
    ];
    final stmt2Total = SanctionItemRow.calculateTotal(stmt2Rows, label: 'Total');

    final statement2 = SanctionStatementData(
      heading:
          'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF LKG &UKG ,IX to XII std SC STUDENTS FOR THE ACADEMIC YEAR $ayName',
      categoryOrClassGroup: 'LKG &UKG ,IX to XII std SC STUDENTS',
      rows: stmt2Rows,
      totalRow: stmt2Total,
    );

    // Combined SC Grand Total
    final scCombinedGrandTotal = SanctionItemRow.calculateTotal(
      [stmt1Total, stmt2Total],
      label: 'TOTAL (SC STUDENTS)',
    );

    // =========================================================================
    // SEPARATE OEBC STATEMENTS (STATEMENT 1: I to VIII & STATEMENT 2: LKG/UKG, IX-XII)
    // =========================================================================
    final oebcStmt1Rows = [
      buildItemRow(
        label: 'Shirt Material for boys and Girls (I to VIII)',
        rate: shirtRate,
        classIndices: stmt1Indices,
        garmentType: 'shirt',
        isScPool: false,
      ),
      buildItemRow(
        label: 'Pant/Skirt Material for boys and Girls (I to VIII)',
        rate: pantSkirtRate,
        classIndices: stmt1Indices,
        garmentType: 'pant_skirt',
        isScPool: false,
      ),
      buildItemRow(
        label: 'Chudi Pant for Girls (VI to VIII)',
        rate: chudiRate,
        classIndices: stmt1Girls6To8,
        garmentType: 'chudi',
        isScPool: false,
      ),
      buildItemRow(
        label: 'Overcoat for girls (VI to VIII)',
        rate: overcoatRate,
        classIndices: stmt1Girls6To8,
        garmentType: 'overcoat',
        isScPool: false,
      ),
    ];
    final oebcStmt1Total = SanctionItemRow.calculateTotal(oebcStmt1Rows, label: 'Total');

    final oebcStatement1 = SanctionStatementData(
      heading:
          'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF I TO VIII OEBC STUDENTS FOR THE ACADEMIC YEAR $ayName',
      categoryOrClassGroup: 'I TO VIII OEBC STUDENTS',
      rows: oebcStmt1Rows,
      totalRow: oebcStmt1Total,
    );

    final oebcStmt2Rows = [
      buildItemRow(
        label: 'Shirt Material for boys and Girls (LKG &UKG ,IX to XII std)',
        rate: shirtRate,
        classIndices: stmt2Indices,
        garmentType: 'shirt',
        isScPool: false,
      ),
      buildItemRow(
        label: 'Pant/Skirt Material for boys and Girls (LKG &UKG ,IX to XII std)',
        rate: pantSkirtRate,
        classIndices: stmt2Indices,
        garmentType: 'pant_skirt',
        isScPool: false,
      ),
      buildItemRow(
        label: 'Chudi Pant for Girls (IX to XII std)',
        rate: chudiRate,
        classIndices: stmt2Girls9To12,
        garmentType: 'chudi',
        isScPool: false,
      ),
      buildItemRow(
        label: 'Overcoat for girls (IX to XII std)',
        rate: overcoatRate,
        classIndices: stmt2Girls9To12,
        garmentType: 'overcoat',
        isScPool: false,
      ),
    ];
    final oebcStmt2Total = SanctionItemRow.calculateTotal(oebcStmt2Rows, label: 'Total');

    final oebcStatement2 = SanctionStatementData(
      heading:
          'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF LKG &UKG ,IX to XII std OEBC STUDENTS FOR THE ACADEMIC YEAR $ayName',
      categoryOrClassGroup: 'LKG &UKG ,IX to XII std OEBC STUDENTS',
      rows: oebcStmt2Rows,
      totalRow: oebcStmt2Total,
    );

    // Combined OEBC Grand Total
    final oebcCombinedGrandTotal = SanctionItemRow.calculateTotal(
      [oebcStmt1Total, oebcStmt2Total],
      label: 'TOTAL (OEBC STUDENTS)',
    );

    // =========================================================================
    // ALL CATEGORIES COMBINED GRAND TOTAL (OEBC + SC)
    // =========================================================================
    final allCategoriesGrandTotal = SanctionItemRow.calculateTotal(
      [oebcCombinedGrandTotal, scCombinedGrandTotal],
      label: 'COMBINED GRAND TOTAL OF ALL STANDARDS & CATEGORIES',
    );

    // Query Unified Budget ceiling for cloth
    final totalSanctionCost = allCategoriesGrandTotal.totalCost;
    double allocatedClothBudget = totalSanctionCost;
    try {
      final allocRes = await db.query(
        'procurement_budget_allocations',
        where: 'academic_year_id = ?',
        whereArgs: [academicYearId],
      );
      double overrideSum = 0.0;
      bool hasOverride = false;
      for (var a in allocRes) {
        if (a['uniform_cloth_override'] != null) {
          overrideSum += (a['uniform_cloth_override'] as num).toDouble();
          hasOverride = true;
        }
      }
      if (hasOverride) {
        allocatedClothBudget = overrideSum;
      }
    } catch (_) {}

    final budgetBalance = allocatedClothBudget - totalSanctionCost;

    return SanctionReportResult(
      academicYearName: ayName,
      previousAcademicYearName: prevAyName,
      schemeType: SanctionSchemeType.uniform,
      isActualMode: isActual,
      oebcStatement1: oebcStatement1,
      oebcStatement2: oebcStatement2,
      oebcCombinedGrandTotalRow: oebcCombinedGrandTotal,
      statement1: statement1,
      statement2: statement2,
      scCombinedGrandTotalRow: scCombinedGrandTotal,
      allCategoriesCombinedGrandTotalRow: allCategoriesGrandTotal,
      bufferRow: null,
      grossSanctionRow: null,
      allocatedBudget: allocatedClothBudget,
      totalSanctionCost: totalSanctionCost,
      budgetBalance: budgetBalance,
    );
  }
}
