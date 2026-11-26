class ClothMaterialRequirementRow {
  final String label;
  final bool isSectionHeader;
  final bool isSubtotal;
  final bool isGrandTotal;
  final bool roundUpGrandTotal;

  // Standard values (14 standard points: I-VIII, LKG/UKG, IX-XII)
  final num std1;
  final num std2;
  final num std3;
  final num std4;
  final num std5;
  final num std6;
  final num std7;
  final num std8;
  final num lkg;
  final num ukg;
  final num std9;
  final num std10;
  final num std11;
  final num std12;

  const ClothMaterialRequirementRow({
    required this.label,
    this.isSectionHeader = false,
    this.isSubtotal = false,
    this.isGrandTotal = false,
    this.roundUpGrandTotal = false,
    this.std1 = 0,
    this.std2 = 0,
    this.std3 = 0,
    this.std4 = 0,
    this.std5 = 0,
    this.std6 = 0,
    this.std7 = 0,
    this.std8 = 0,
    this.lkg = 0,
    this.ukg = 0,
    num? lkgUkg,
    this.std9 = 0,
    this.std10 = 0,
    this.std11 = 0,
    this.std12 = 0,
  });

  num get total1To8 =>
      std1 + std2 + std3 + std4 + std5 + std6 + std7 + std8;

  num get total9To12 => std9 + std10 + std11 + std12;

  num get totalLkgUkg => lkg + ukg;
  num get lkgUkg => totalLkgUkg;

  num get grandTotal {
    final sum = total1To8 + totalLkgUkg + total9To12;
    return roundUpGrandTotal ? sum.ceil() : sum;
  }

  List<num> get standardValues => [
    std1,
    std2,
    std3,
    std4,
    std5,
    std6,
    std7,
    std8,
    total1To8,
    lkg,
    ukg,
    totalLkgUkg,
    std9,
    std10,
    std11,
    std12,
    total9To12,
    grandTotal,
  ];

  List<String> toFormattedCells({bool isMeters = false, bool isCurrency = false}) {
    String fmt(num n) {
      if (isCurrency) {
        if (n == 0) return '0.00';
        return n.toDouble().toStringAsFixed(2);
      }
      if (isMeters) {
        return n.toDouble().toStringAsFixed(1);
      }
      if (n == 0) return '0';
      return (n % 1 == 0) ? n.toInt().toString() : n.toDouble().toStringAsFixed(1);
    }

    return [
      label,
      fmt(std1),
      fmt(std2),
      fmt(std3),
      fmt(std4),
      fmt(std5),
      fmt(std6),
      fmt(std7),
      fmt(std8),
      fmt(total1To8),
      fmt(lkg),
      fmt(ukg),
      fmt(totalLkgUkg),
      fmt(std9),
      fmt(std10),
      fmt(std11),
      fmt(std12),
      fmt(total9To12),
      roundUpGrandTotal ? grandTotal.toInt().toString() : fmt(grandTotal),
    ];
  }
}

class RegionalClothRequirementStatement {
  final String regionName; // 'Puducherry', 'Karaikal', 'Mahe', 'Yanam'
  final String academicYearName;
  final String previousAcademicYearName;

  final List<ClothMaterialRequirementRow> boysOebcRows;
  final List<ClothMaterialRequirementRow> girlsOebcRows;
  final List<ClothMaterialRequirementRow> boysScRows;
  final List<ClothMaterialRequirementRow> girlsScRows;
  final List<ClothMaterialRequirementRow> studentStrengthRows;
  final List<ClothMaterialRequirementRow> stockReconciliationRows;

  const RegionalClothRequirementStatement({
    required this.regionName,
    required this.academicYearName,
    required this.previousAcademicYearName,
    required this.boysOebcRows,
    required this.girlsOebcRows,
    required this.boysScRows,
    required this.girlsScRows,
    required this.studentStrengthRows,
    this.stockReconciliationRows = const [],
  });

  /// Official Heading matching required pattern:
  /// Requirement of cloth materials in respect of [REGION] region for the year [ACADEMIC YEAR]
  String get heading =>
      'Requirement of cloth materials in respect of $regionName region for the year $academicYearName';

  List<ClothMaterialRequirementRow> get allRows => [
    ...boysOebcRows,
    ...girlsOebcRows,
    ...boysScRows,
    ...girlsScRows,
    ...studentStrengthRows,
    ...stockReconciliationRows,
  ];
}

class ClothMaterialRequirementReportResult {
  final int academicYearId;
  final String academicYearName;
  final String previousAcademicYearName;
  final double bufferPct;
  final Map<String, RegionalClothRequirementStatement> regionalStatements;

  const ClothMaterialRequirementReportResult({
    required this.academicYearId,
    required this.academicYearName,
    required this.previousAcademicYearName,
    this.bufferPct = 0.0,
    required this.regionalStatements,
  });

  RegionalClothRequirementStatement get combinedStatement {
    if (regionalStatements.isEmpty) {
      return RegionalClothRequirementStatement(
        regionName: 'All 4 Regions (Combined)',
        academicYearName: academicYearName,
        previousAcademicYearName: previousAcademicYearName,
        boysOebcRows: const [],
        girlsOebcRows: const [],
        boysScRows: const [],
        girlsScRows: const [],
        studentStrengthRows: const [],
        stockReconciliationRows: const [],
      );
    }

    List<ClothMaterialRequirementRow> combineRowLists(List<List<ClothMaterialRequirementRow>> lists) {
      if (lists.isEmpty) return const [];
      final firstList = lists.first;
      final result = <ClothMaterialRequirementRow>[];

      for (int i = 0; i < firstList.length; i++) {
        final sample = firstList[i];
        if (sample.isSectionHeader) {
          result.add(sample);
          continue;
        }

        num s1 = 0, s2 = 0, s3 = 0, s4 = 0, s5 = 0, s6 = 0, s7 = 0, s8 = 0;
        num s9 = 0, s10 = 0, s11 = 0, s12 = 0, lkg = 0, ukg = 0;

        for (var l in lists) {
          if (i < l.length) {
            final r = l[i];
            s1 += r.std1;
            s2 += r.std2;
            s3 += r.std3;
            s4 += r.std4;
            s5 += r.std5;
            s6 += r.std6;
            s7 += r.std7;
            s8 += r.std8;
            s9 += r.std9;
            s10 += r.std10;
            s11 += r.std11;
            s12 += r.std12;
            lkg += r.lkg;
            ukg += r.ukg;
          }
        }

        result.add(ClothMaterialRequirementRow(
          label: sample.label,
          isSectionHeader: sample.isSectionHeader,
          isSubtotal: sample.isSubtotal,
          isGrandTotal: sample.isGrandTotal,
          roundUpGrandTotal: sample.roundUpGrandTotal,
          std1: s1,
          std2: s2,
          std3: s3,
          std4: s4,
          std5: s5,
          std6: s6,
          std7: s7,
          std8: s8,
          lkg: lkg,
          ukg: ukg,
          std9: s9,
          std10: s10,
          std11: s11,
          std12: s12,
        ));
      }
      return result;
    }

    final stmts = regionalStatements.values.toList();
    return RegionalClothRequirementStatement(
      regionName: 'All 4 Regions (Combined)',
      academicYearName: academicYearName,
      previousAcademicYearName: previousAcademicYearName,
      boysOebcRows: combineRowLists(stmts.map((s) => s.boysOebcRows).toList()),
      girlsOebcRows: combineRowLists(stmts.map((s) => s.girlsOebcRows).toList()),
      boysScRows: combineRowLists(stmts.map((s) => s.boysScRows).toList()),
      girlsScRows: combineRowLists(stmts.map((s) => s.girlsScRows).toList()),
      studentStrengthRows: combineRowLists(stmts.map((s) => s.studentStrengthRows).toList()),
      stockReconciliationRows: combineRowLists(stmts.map((s) => s.stockReconciliationRows).toList()),
    );
  }

  RegionalClothRequirementStatement? getStatement(String region) {
    if (region == 'All 4 Regions (Combined)' ||
        region == 'All 4 Regions (Combined Statement)' ||
        region == 'All Regions' ||
        region == 'Combined') {
      return combinedStatement;
    }
    return regionalStatements[region];
  }
}
