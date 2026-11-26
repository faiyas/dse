/// Supported Categories for Scheme Financial Abstract Statements
enum SchemeAbstractCategory {
  samacheerTextbooks,
  ncertTextbooks,
  vocationalTextbooks,
  exerciseNotebooks,
  cursiveNotebooks,
}

extension SchemeAbstractCategoryExt on SchemeAbstractCategory {
  String get title {
    switch (this) {
      case SchemeAbstractCategory.samacheerTextbooks:
        return 'Samacheer Textbooks';
      case SchemeAbstractCategory.ncertTextbooks:
        return 'NCERT Textbooks';
      case SchemeAbstractCategory.vocationalTextbooks:
        return 'Vocational Textbooks';
      case SchemeAbstractCategory.exerciseNotebooks:
        return 'Exercise Notebooks';
      case SchemeAbstractCategory.cursiveNotebooks:
        return 'Cursive Notebooks';
    }
  }

  String get shortCode {
    switch (this) {
      case SchemeAbstractCategory.samacheerTextbooks:
        return 'SAMACHEER_TB';
      case SchemeAbstractCategory.ncertTextbooks:
        return 'NCERT_TB';
      case SchemeAbstractCategory.vocationalTextbooks:
        return 'VOCATIONAL_TB';
      case SchemeAbstractCategory.exerciseNotebooks:
        return 'EXERCISE_NB';
      case SchemeAbstractCategory.cursiveNotebooks:
        return 'CURSIVE_NB';
    }
  }
}

/// Represents the OEBC and SC costs for a single region
class RegionalCasteCost {
  final double oebcCost;
  final double scCost;

  const RegionalCasteCost({
    this.oebcCost = 0.0,
    this.scCost = 0.0,
  });

  double get total => oebcCost + scCost;

  RegionalCasteCost operator +(RegionalCasteCost other) {
    return RegionalCasteCost(
      oebcCost: oebcCost + other.oebcCost,
      scCost: scCost + other.scCost,
    );
  }

  RegionalCasteCost operator -(RegionalCasteCost other) {
    return RegionalCasteCost(
      oebcCost: (oebcCost - other.oebcCost).clamp(0.0, double.infinity),
      scCost: (scCost - other.scCost).clamp(0.0, double.infinity),
    );
  }

  RegionalCasteCost operator *(double factor) {
    return RegionalCasteCost(
      oebcCost: oebcCost * factor,
      scCost: scCost * factor,
    );
  }
}

/// Represents a standard tier row in Table 1 (e.g. Cost of I to VIII Std)
class AbstractCostTierRow {
  final String label;
  final Map<String, RegionalCasteCost> regionalCosts; // 'Puducherry', 'Karaikal', 'Mahe', 'Yanam'
  final bool isDiscountRow;
  final bool isGrandTotalRow;

  const AbstractCostTierRow({
    required this.label,
    required this.regionalCosts,
    this.isDiscountRow = false,
    this.isGrandTotalRow = false,
  });

  double get grandTotalOebc =>
      regionalCosts.values.fold(0.0, (acc, r) => acc + r.oebcCost);

  double get grandTotalSc =>
      regionalCosts.values.fold(0.0, (acc, r) => acc + r.scCost);

  double get grandTotal =>
      regionalCosts.values.fold(0.0, (acc, r) => acc + r.total);
}

/// Represents an Inspecting Officer summary row in Table 2
class InspectingOfficerRow {
  final int slNo;
  final String designation;
  final String regionName;
  final double actualOebc;
  final double actualSc;
  final double roundedOebc;
  final double roundedSc;

  const InspectingOfficerRow({
    required this.slNo,
    required this.designation,
    required this.regionName,
    required this.actualOebc,
    required this.actualSc,
    required this.roundedOebc,
    required this.roundedSc,
  });

  double get actualTotal => actualOebc + actualSc;
  double get roundedTotal => roundedOebc + roundedSc;
}

/// Full Statement containing Table 1 and Table 2 for a single category
class SchemeFinancialAbstractStatement {
  final SchemeAbstractCategory category;
  final String academicYearName;
  final double discountPct;
  final int roundingUnit; // e.g. 10000, 50000, 100000, or 1 for exact
  final List<AbstractCostTierRow> tierRows;
  final AbstractCostTierRow discountRow;
  final AbstractCostTierRow grandTotalRow;
  final List<InspectingOfficerRow> officerRows;
  final InspectingOfficerRow officerGrandTotalRow;

  const SchemeFinancialAbstractStatement({
    required this.category,
    required this.academicYearName,
    required this.discountPct,
    required this.roundingUnit,
    required this.tierRows,
    required this.discountRow,
    required this.grandTotalRow,
    required this.officerRows,
    required this.officerGrandTotalRow,
  });
}

