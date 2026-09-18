class ClothMaterialRequirementRow {
  final String label;
  final bool isSectionHeader;
  final bool isSubtotal;
  final bool isGrandTotal;

  // Standard values (14 standard points: I-VIII, LKG/UKG, IX-XII)
  final num std1;
  final num std2;
  final num std3;
  final num std4;
  final num std5;
  final num std6;
  final num std7;
  final num std8;
  final num lkgUkg;
  final num std9;
  final num std10;
  final num std11;
  final num std12;

  const ClothMaterialRequirementRow({
    required this.label,
    this.isSectionHeader = false,
    this.isSubtotal = false,
    this.isGrandTotal = false,
    this.std1 = 0,
    this.std2 = 0,
    this.std3 = 0,
    this.std4 = 0,
    this.std5 = 0,
    this.std6 = 0,
    this.std7 = 0,
    this.std8 = 0,
    this.lkgUkg = 0,
    this.std9 = 0,
    this.std10 = 0,
    this.std11 = 0,
    this.std12 = 0,
  });

  num get total1To8 =>
      std1 + std2 + std3 + std4 + std5 + std6 + std7 + std8;

  num get total9To12 => std9 + std10 + std11 + std12;

  num get grandTotal => total1To8 + lkgUkg + total9To12;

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
    lkgUkg,
    std9,
    std10,
    std11,
    std12,
    total9To12,
    grandTotal,
  ];

  List<String> toFormattedCells({bool isMeters = false}) {
    String fmt(num n) {
      if (n == 0) return '0';
      if (isMeters) {
        return n is int
            ? n.toString()
            : (n % 1 == 0 ? n.toInt().toString() : n.toStringAsFixed(2));
      }
      return n is int
          ? n.toString()
          : (n % 1 == 0 ? n.toInt().toString() : n.toStringAsFixed(1));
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
      fmt(lkgUkg),
      fmt(std9),
      fmt(std10),
      fmt(std11),
      fmt(std12),
      fmt(total9To12),
      fmt(grandTotal),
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

  const RegionalClothRequirementStatement({
    required this.regionName,
    required this.academicYearName,
    required this.previousAcademicYearName,
    required this.boysOebcRows,
    required this.girlsOebcRows,
    required this.boysScRows,
    required this.girlsScRows,
    required this.studentStrengthRows,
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
  ];
}

class ClothMaterialRequirementReportResult {
  final int academicYearId;
  final String academicYearName;
  final String previousAcademicYearName;
  final Map<String, RegionalClothRequirementStatement> regionalStatements;

  const ClothMaterialRequirementReportResult({
    required this.academicYearId,
    required this.academicYearName,
    required this.previousAcademicYearName,
    required this.regionalStatements,
  });

  RegionalClothRequirementStatement? getStatement(String region) =>
      regionalStatements[region];
}
