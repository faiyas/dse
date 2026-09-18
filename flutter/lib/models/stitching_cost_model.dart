class StitchingStatementRowData {
  final String item;
  final double rateForTwoSets;
  final bool isSectionHeader;
  final bool isSubtotal;
  final bool isGrandTotal;

  final int puducherryStudents;
  final double puducherryCost;

  final int karaikalStudents;
  final double karaikalCost;

  final int maheStudents;
  final double maheCost;

  final int yanamStudents;
  final double yanamCost;

  final double grandTotalCost;

  const StitchingStatementRowData({
    required this.item,
    this.rateForTwoSets = 0.0,
    this.isSectionHeader = false,
    this.isSubtotal = false,
    this.isGrandTotal = false,
    this.puducherryStudents = 0,
    this.puducherryCost = 0.0,
    this.karaikalStudents = 0,
    this.karaikalCost = 0.0,
    this.maheStudents = 0,
    this.maheCost = 0.0,
    this.yanamStudents = 0,
    this.yanamCost = 0.0,
    this.grandTotalCost = 0.0,
  });

  int get totalStudents =>
      puducherryStudents + karaikalStudents + maheStudents + yanamStudents;
}

class StitchingCostStatementData {
  final String title;
  final String casteCategory; // 'OEBC' or 'SC'
  final String academicYearName;
  final List<StitchingStatementRowData> rows;

  const StitchingCostStatementData({
    required this.title,
    required this.casteCategory,
    required this.academicYearName,
    required this.rows,
  });
}

class StitchingCostReportResult {
  final int academicYearId;
  final String academicYearName;
  final StitchingCostStatementData oebcStatement;
  final StitchingCostStatementData scStatement;

  const StitchingCostReportResult({
    required this.academicYearId,
    required this.academicYearName,
    required this.oebcStatement,
    required this.scStatement,
  });

  double get combinedGrandTotal =>
      oebcStatement.rows.where((r) => r.isGrandTotal).fold<double>(0.0, (sum, r) => sum + r.grandTotalCost) +
      scStatement.rows.where((r) => r.isGrandTotal).fold<double>(0.0, (sum, r) => sum + r.grandTotalCost);
}
