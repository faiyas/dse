class ProcurementBudgetAllocation {
  final int? id;
  final int academicYearId;
  final String community; // 'OEBC' or 'SC'
  final String region; // 'PDY', 'KKL', 'MAHE', 'YANAM'
  final double fundProvided;
  final double? cursiveNotebookOverride;
  final double? ncertBooksOverride;
  final double? samacheerBooksOverride;
  final double? shoeOverride;
  final double? bagOverride;
  final double? uniformClothOverride;
  final double? stitchingOverride;
  final double? notebookOverride;
  final String? notes;
  final String updatedAt;

  ProcurementBudgetAllocation({
    this.id,
    required this.academicYearId,
    required this.community,
    required this.region,
    this.fundProvided = 0.0,
    this.cursiveNotebookOverride,
    this.ncertBooksOverride,
    this.samacheerBooksOverride,
    this.shoeOverride,
    this.bagOverride,
    this.uniformClothOverride,
    this.stitchingOverride,
    this.notebookOverride,
    this.notes,
    required this.updatedAt,
  });

  factory ProcurementBudgetAllocation.fromMap(Map<String, dynamic> map) {
    return ProcurementBudgetAllocation(
      id: map['id'] as int?,
      academicYearId: map['academic_year_id'] as int,
      community: map['community'] as String,
      region: map['region'] as String,
      fundProvided: (map['fund_provided'] as num? ?? 0.0).toDouble(),
      cursiveNotebookOverride: (map['cursive_notebook_override'] as num?)?.toDouble() ??
          (map['samacheer_expost_facto'] as num?)?.toDouble(),
      ncertBooksOverride: (map['ncert_books_override'] as num?)?.toDouble(),
      samacheerBooksOverride: (map['samacheer_books_override'] as num?)?.toDouble(),
      shoeOverride: (map['shoe_override'] as num?)?.toDouble(),
      bagOverride: (map['bag_override'] as num?)?.toDouble(),
      uniformClothOverride: (map['uniform_cloth_override'] as num?)?.toDouble(),
      stitchingOverride: (map['stitching_override'] as num?)?.toDouble(),
      notebookOverride: (map['notebook_override'] as num?)?.toDouble(),
      notes: map['notes'] as String?,
      updatedAt: map['updated_at'] as String? ?? DateTime.now().toIso8601String(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'academic_year_id': academicYearId,
      'community': community,
      'region': region,
      'fund_provided': fundProvided,
      'samacheer_expost_facto': cursiveNotebookOverride ?? 0.0,
      'ncert_books_override': ncertBooksOverride,
      'samacheer_books_override': samacheerBooksOverride,
      'shoe_override': shoeOverride,
      'bag_override': bagOverride,
      'uniform_cloth_override': uniformClothOverride,
      'stitching_override': stitchingOverride,
      'notebook_override': notebookOverride,
      'notes': notes,
      'updated_at': updatedAt,
    };
  }
}

class ProcurementMatrixRow {
  final String key;
  final String label;
  final bool isBalanceRow;
  final bool isSummaryRow;
  final bool isHeaderOrFundRow;
  final bool isManualOverride;
  final Map<String, double> oebcValues;
  final double oebcTotal;
  final Map<String, double> scValues;
  final double scTotal;
  final double grandTotal;

  const ProcurementMatrixRow({
    required this.key,
    required this.label,
    this.isBalanceRow = false,
    this.isSummaryRow = false,
    this.isHeaderOrFundRow = false,
    this.isManualOverride = false,
    required this.oebcValues,
    required this.oebcTotal,
    required this.scValues,
    required this.scTotal,
    required this.grandTotal,
  });

  double getOebc(String region) => oebcValues[region.toUpperCase()] ?? 0.0;
  double getSc(String region) => scValues[region.toUpperCase()] ?? 0.0;
}

class SchemeRegionalData {
  final String schemeKey;
  final String schemeTitle;
  final Map<String, double> oebcValues;
  final Map<String, double> scValues;
  final bool hasOverride;

  SchemeRegionalData({
    required this.schemeKey,
    required this.schemeTitle,
    required this.oebcValues,
    required this.scValues,
    this.hasOverride = false,
  });

  double get oebcTotal => oebcValues.values.fold(0.0, (a, b) => a + b);
  double get scTotal => scValues.values.fold(0.0, (a, b) => a + b);
  double get grandTotal => oebcTotal + scTotal;
}

class ProcurementBudgetMatrixResult {
  final int academicYearId;
  final String academicYearName;
  final List<ProcurementMatrixRow> rows;
  final double totalFundProvided;
  final double totalExpenditureSoFar;
  final double finalNetBalance;
  final double burnRatePercentage;

  // Region breakdown helpers
  final Map<String, double> oebcExpenditures;
  final Map<String, double> scExpenditures;
  final Map<String, double> totalExpendituresByRegion;

  const ProcurementBudgetMatrixResult({
    required this.academicYearId,
    required this.academicYearName,
    required this.rows,
    required this.totalFundProvided,
    required this.totalExpenditureSoFar,
    required this.finalNetBalance,
    required this.burnRatePercentage,
    required this.oebcExpenditures,
    required this.scExpenditures,
    required this.totalExpendituresByRegion,
  });

  ProcurementMatrixRow? getRow(String key) =>
      rows.cast<ProcurementMatrixRow?>().firstWhere((r) => r?.key == key, orElse: () => null);
}
