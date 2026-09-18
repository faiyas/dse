import '../repositories/actual_budget_repository.dart';
import 'actual_calculation_service.dart';

class ModuleBudgetStatus {
  final String moduleName;
  final double allocatedBudget;
  final double actualExpenditure;

  ModuleBudgetStatus({
    required this.moduleName,
    required this.allocatedBudget,
    required this.actualExpenditure,
  });

  double get variance => actualExpenditure - allocatedBudget;
  double get remaining => (allocatedBudget - actualExpenditure) > 0 ? (allocatedBudget - actualExpenditure) : 0.0;
  double get excess => (actualExpenditure - allocatedBudget) > 0 ? (actualExpenditure - allocatedBudget) : 0.0;
  bool get isExceeded => actualExpenditure > allocatedBudget;
  double get percentageUtilized => allocatedBudget > 0.0 ? ((actualExpenditure / allocatedBudget) * 100) : 0.0;
}

class ActualBudgetSummaryReport {
  final double totalAllocatedBudget;
  final double totalActualExpenditure;
  final double remainingBudget;
  final double excessBudget;
  final bool isOverallExceeded;
  final List<ModuleBudgetStatus> moduleBreakdowns;

  ActualBudgetSummaryReport({
    required this.totalAllocatedBudget,
    required this.totalActualExpenditure,
    required this.remainingBudget,
    required this.excessBudget,
    required this.isOverallExceeded,
    required this.moduleBreakdowns,
  });
}

class ActualBudgetService {
  final ActualBudgetRepository _budgetRepo = ActualBudgetRepository();
  final ActualCalculationService _calcService = ActualCalculationService();

  Future<ActualBudgetSummaryReport> getBudgetSummary(int academicYearId) async {
    final b = await _budgetRepo.getBudgetForAcademicYear(academicYearId);
    final metrics = await _calcService.calculateOverallMetrics(academicYearId);

    final clothAlloc = b?.clothBudget ?? 0.0;
    final stitchAlloc = b?.stitchingBudget ?? 0.0;
    final shoeAlloc = b?.shoeBudget ?? 0.0;
    final bagAlloc = b?.bagBudget ?? 0.0;
    final ncertBAlloc = b?.ncertBooks ?? 0.0;
    final samBAlloc = b?.samacheerBooks ?? 0.0;
    final ncertNAlloc = b?.ncertNotes ?? 0.0;
    final samNAlloc = b?.samacheerNotes ?? 0.0;

    final modules = [
      ModuleBudgetStatus(
        moduleName: 'Uniform Cloth',
        allocatedBudget: clothAlloc,
        actualExpenditure: metrics.uniformClothExpenditure,
      ),
      ModuleBudgetStatus(
        moduleName: 'Stitching / Tailoring',
        allocatedBudget: stitchAlloc,
        actualExpenditure: metrics.tailoringExpenditure,
      ),
      ModuleBudgetStatus(
        moduleName: 'Shoes',
        allocatedBudget: shoeAlloc,
        actualExpenditure: metrics.shoeExpenditure,
      ),
      ModuleBudgetStatus(
        moduleName: 'School Bags',
        allocatedBudget: bagAlloc,
        actualExpenditure: metrics.bagExpenditure,
      ),
      ModuleBudgetStatus(
        moduleName: 'NCERT Textbooks',
        allocatedBudget: ncertBAlloc,
        actualExpenditure: metrics.ncertExpenditure,
      ),
      ModuleBudgetStatus(
        moduleName: 'Samacheer Textbooks',
        allocatedBudget: samBAlloc,
        actualExpenditure: metrics.samacheerExpenditure,
      ),
      ModuleBudgetStatus(
        moduleName: 'Notebooks',
        allocatedBudget: ncertNAlloc + samNAlloc,
        actualExpenditure: metrics.notebookExpenditure,
      ),
    ];

    return ActualBudgetSummaryReport(
      totalAllocatedBudget: metrics.totalBudget,
      totalActualExpenditure: metrics.totalExpenditure,
      remainingBudget: metrics.remainingBudget,
      excessBudget: metrics.excessBudget,
      isOverallExceeded: metrics.isBudgetExceeded,
      moduleBreakdowns: modules,
    );
  }
}
