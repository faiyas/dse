/// Supported Scheme Types for Sanction Statements
enum SanctionSchemeType {
  uniform,
  notebook,
  textbook,
  consolidated,
  shoesAndBags,
}

/// Represents a single item row in an official Sanction Statement table
class SanctionItemRow {
  final String item;
  final double ratePerUnit;
  final String unitLabel;

  // Puducherry Region
  final double puducherryReq;
  final double puducherryStock;
  final double puducherryNetReq;
  final double puducherryCost;

  // Karaikal Region
  final double karaikalReq;
  final double karaikalStock;
  final double karaikalNetReq;
  final double karaikalCost;

  // Mahe Region
  final double maheReq;
  final double maheStock;
  final double maheNetReq;
  final double maheCost;

  // Yanam Region
  final double yanamReq;
  final double yanamStock;
  final double yanamNetReq;
  final double yanamCost;

  // Total Requirement & Cost
  final double totalRequirement;
  final double totalStock;
  final double totalNetRequirement;
  final double totalCost;

  final bool isTotalRow;
  final bool isBufferRow;
  final bool isGrossSanctionRow;

  SanctionItemRow({
    required this.item,
    required this.ratePerUnit,
    this.unitLabel = 'metre',
    required this.puducherryReq,
    this.puducherryStock = 0.0,
    double? puducherryNetReq,
    required this.puducherryCost,
    required this.karaikalReq,
    this.karaikalStock = 0.0,
    double? karaikalNetReq,
    required this.karaikalCost,
    required this.maheReq,
    this.maheStock = 0.0,
    double? maheNetReq,
    required this.maheCost,
    required this.yanamReq,
    this.yanamStock = 0.0,
    double? yanamNetReq,
    required this.yanamCost,
    required this.totalRequirement,
    this.totalStock = 0.0,
    double? totalNetRequirement,
    required this.totalCost,
    this.isTotalRow = false,
    this.isBufferRow = false,
    this.isGrossSanctionRow = false,
  })  : puducherryNetReq = puducherryNetReq ?? ((puducherryReq - puducherryStock) < 0 ? 0.0 : (puducherryReq - puducherryStock)),
        karaikalNetReq = karaikalNetReq ?? ((karaikalReq - karaikalStock) < 0 ? 0.0 : (karaikalReq - karaikalStock)),
        maheNetReq = maheNetReq ?? ((maheReq - maheStock) < 0 ? 0.0 : (maheReq - maheStock)),
        yanamNetReq = yanamNetReq ?? ((yanamReq - yanamStock) < 0 ? 0.0 : (yanamReq - yanamStock)),
        totalNetRequirement = totalNetRequirement ?? ((totalRequirement - totalStock) < 0 ? 0.0 : (totalRequirement - totalStock));

  /// Factory to construct a calculated Total row from a list of rows
  factory SanctionItemRow.calculateTotal(
    List<SanctionItemRow> rows, {
    String label = 'Total',
  }) {
    double pudM = 0, pudS = 0, pudN = 0, pudC = 0;
    double karM = 0, karS = 0, karN = 0, karC = 0;
    double mahM = 0, mahS = 0, mahN = 0, mahC = 0;
    double yanM = 0, yanS = 0, yanN = 0, yanC = 0;
    double totM = 0, totS = 0, totN = 0, totC = 0;

    for (var r in rows) {
      pudM += r.puducherryReq;
      pudS += r.puducherryStock;
      pudN += r.puducherryNetReq;
      pudC += r.puducherryCost;

      karM += r.karaikalReq;
      karS += r.karaikalStock;
      karN += r.karaikalNetReq;
      karC += r.karaikalCost;

      mahM += r.maheReq;
      mahS += r.maheStock;
      mahN += r.maheNetReq;
      mahC += r.maheCost;

      yanM += r.yanamReq;
      yanS += r.yanamStock;
      yanN += r.yanamNetReq;
      yanC += r.yanamCost;

      totM += r.totalRequirement;
      totS += r.totalStock;
      totN += r.totalNetRequirement;
      totC += r.totalCost;
    }

    return SanctionItemRow(
      item: label,
      ratePerUnit: 0.0,
      puducherryReq: pudM,
      puducherryStock: pudS,
      puducherryNetReq: pudN,
      puducherryCost: pudC,
      karaikalReq: karM,
      karaikalStock: karS,
      karaikalNetReq: karN,
      karaikalCost: karC,
      maheReq: mahM,
      maheStock: mahS,
      maheNetReq: mahN,
      maheCost: mahC,
      yanamReq: yanM,
      yanamStock: yanS,
      yanamNetReq: yanN,
      yanamCost: yanC,
      totalRequirement: totM,
      totalStock: totS,
      totalNetRequirement: totN,
      totalCost: totC,
      isTotalRow: true,
    );
  }
}

/// Represents a single statutory Sanction Statement (e.g. Statement 1 or Statement 2)
class SanctionStatementData {
  final String heading;
  final String categoryOrClassGroup;
  final List<SanctionItemRow> rows;
  final SanctionItemRow totalRow;

  SanctionStatementData({
    required this.heading,
    required this.categoryOrClassGroup,
    required this.rows,
    required this.totalRow,
  });
}

/// Consolidated Report Result holding all Sanction Statements for an Academic Session
class SanctionReportResult {
  final String academicYearName;
  final String previousAcademicYearName;
  final SanctionSchemeType schemeType;
  final bool isActualMode;

  // Separate OEBC Statements (I to VIII & LKG/UKG + IX to XII)
  final SanctionStatementData oebcStatement1;
  final SanctionStatementData oebcStatement2;
  final SanctionItemRow oebcCombinedGrandTotalRow;

  // Backward compatibility alias for single statement usage
  SanctionStatementData get oebcStatement => SanctionStatementData(
        heading:
            'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF OEBC STUDENTS FOR THE ACADEMIC YEAR $academicYearName',
        categoryOrClassGroup: 'OEBC (All Classes)',
        rows: [...oebcStatement1.rows, ...oebcStatement2.rows],
        totalRow: SanctionItemRow.calculateTotal(
          [...oebcStatement1.rows, ...oebcStatement2.rows],
          label: 'Total',
        ),
      );

  // Separate SC Statement 1: I to VIII SC Students
  final SanctionStatementData statement1;

  // Separate SC Statement 2: LKG &UKG ,IX to XII std SC Students
  final SanctionStatementData statement2;

  // Combined SC Grand Total Row (Statement 1 + Statement 2)
  final SanctionItemRow scCombinedGrandTotalRow;

  // Combined Grand Total across All Categories (OEBC + SC)
  final SanctionItemRow allCategoriesCombinedGrandTotalRow;

  // Alias for backward compatibility
  SanctionItemRow get combinedGrandTotalRow => scCombinedGrandTotalRow;

  // Optional Buffer & Gross Sanction Rows
  final SanctionItemRow? bufferRow;
  final SanctionItemRow? grossSanctionRow;

  // Global Budget Ceiling & Financial Metrics
  final double allocatedBudget;
  final double totalSanctionCost;
  final double budgetBalance;

  SanctionReportResult({
    required this.academicYearName,
    required this.previousAcademicYearName,
    required this.schemeType,
    this.isActualMode = false,
    required this.oebcStatement1,
    required this.oebcStatement2,
    required this.oebcCombinedGrandTotalRow,
    required this.statement1,
    required this.statement2,
    required this.scCombinedGrandTotalRow,
    required this.allCategoriesCombinedGrandTotalRow,
    this.bufferRow,
    this.grossSanctionRow,
    this.allocatedBudget = 0.0,
    this.totalSanctionCost = 0.0,
    this.budgetBalance = 0.0,
  });
}
