import 'package:flutter/foundation.dart';

/// Supported Scheme Types for Sanction Statements
enum SanctionSchemeType {
  uniform,
  notebook,
  textbook,
  consolidated,
}

/// Represents a single item row in an official Sanction Statement table
class SanctionItemRow {
  final String item;
  final double ratePerUnit;
  final String unitLabel;

  // Puducherry Region
  final double puducherryReq;
  final double puducherryCost;

  // Karaikal Region
  final double karaikalReq;
  final double karaikalCost;

  // Mahe Region
  final double maheReq;
  final double maheCost;

  // Yanam Region
  final double yanamReq;
  final double yanamCost;

  // Total Requirement & Cost
  final double totalRequirement;
  final double totalCost;

  final bool isTotalRow;
  final bool isBufferRow;
  final bool isGrossSanctionRow;

  SanctionItemRow({
    required this.item,
    required this.ratePerUnit,
    this.unitLabel = 'metre',
    required this.puducherryReq,
    required this.puducherryCost,
    required this.karaikalReq,
    required this.karaikalCost,
    required this.maheReq,
    required this.maheCost,
    required this.yanamReq,
    required this.yanamCost,
    required this.totalRequirement,
    required this.totalCost,
    this.isTotalRow = false,
    this.isBufferRow = false,
    this.isGrossSanctionRow = false,
  });

  /// Factory to construct a calculated Total row from a list of rows
  factory SanctionItemRow.calculateTotal(
    List<SanctionItemRow> rows, {
    String label = 'Total',
  }) {
    double pudM = 0, pudC = 0;
    double karM = 0, karC = 0;
    double mahM = 0, mahC = 0;
    double yanM = 0, yanC = 0;
    double totM = 0, totC = 0;

    for (var r in rows) {
      pudM += r.puducherryReq;
      pudC += r.puducherryCost;
      karM += r.karaikalReq;
      karC += r.karaikalCost;
      mahM += r.maheReq;
      mahC += r.maheCost;
      yanM += r.yanamReq;
      yanC += r.yanamCost;
      totM += r.totalRequirement;
      totC += r.totalCost;
    }

    return SanctionItemRow(
      item: label,
      ratePerUnit: 0.0,
      puducherryReq: pudM,
      puducherryCost: pudC,
      karaikalReq: karM,
      karaikalCost: karC,
      maheReq: mahM,
      maheCost: mahC,
      yanamReq: yanM,
      yanamCost: yanC,
      totalRequirement: totM,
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
  SanctionStatementData get oebcStatement => oebcStatement1;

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
