import 'package:flutter/material.dart';

enum AppTab {
  dashboard,
  academicYears,
  regions,
  zones,
  schools,
  budget,
  procurementBudget,
  warehouseAdministration,
  directorateGodown,
  dropdownMasters,
  studentDashboard,
  studentCollection,
  uniformDashboard,
  uniformItems,
  uniformConfigs,
  clothRequirement,
  tailoringCosts,
  stitchingCostOutput,
  uniformStock,
  uniformDistribution,
  textbookMaster,
  textbookDistribution,
  ncertDashboard,
  ncertCatalog,
  ncertConfigs,
  ncertStock,
  ncertDistribution,
  samacheerDashboard,
  samacheerCatalog,
  samacheerConfigs,
  samacheerStock,
  samacheerDistribution,
  vocationalCatalog,
  vocationalDistribution,
  notebookDashboard,
  notebookMaster,
  notebookConfigs,
  notebookStock,
  notebookDistribution,
  reports,
  financialAbstract,
  annexures,
  securitySettings,
  backupRestore,
  settings,
}

class NavigationProvider with ChangeNotifier {
  AppTab _currentTab = AppTab.dashboard;

  AppTab get currentTab => _currentTab;

  void setTab(AppTab tab) {
    _currentTab = tab;
    notifyListeners();
  }

  String get tabTitle {
    switch (_currentTab) {
      case AppTab.dashboard:
        return 'System Overview Dashboard';
      case AppTab.academicYears:
        return 'Academic Sessions Management';
      case AppTab.regions:
        return 'Region Administration';
      case AppTab.zones:
        return 'Zone / Sub-District Administration';
      case AppTab.schools:
        return 'School Directory & Scheme Settings';
      case AppTab.budget:
      case AppTab.procurementBudget:
        return 'Budget Allocation & Procurement Ledger';
      case AppTab.warehouseAdministration:
        return 'Central Warehouse & Zonal Stock Administration';
      case AppTab.directorateGodown:
        return 'Directorate Godown (Buffer Reserve Management)';
      case AppTab.dropdownMasters:
        return 'System Master Dropdown Values Administration';
      case AppTab.studentDashboard:
        return 'Student Population & Demographics Analytics';
      case AppTab.studentCollection:
        return 'Student Count Collection Matrix';
      case AppTab.uniformDashboard:
        return 'Uniform Scheme Analytics & 2-Set Multiplier Summary';
      case AppTab.uniformItems:
        return 'Uniform Item Master Catalog';
      case AppTab.uniformConfigs:
        return 'Uniform Fabric Requirement Configurations';
      case AppTab.clothRequirement:
        return 'Statutory Cloth Material Requirement Output';
      case AppTab.tailoringCosts:
        return 'Stitching Charges Master';
      case AppTab.stitchingCostOutput:
        return 'Stitching Charges Expenditure Output';
      case AppTab.uniformStock:
        return 'Uniform Central Warehouse Stock Management';
      case AppTab.uniformDistribution:
        return 'Uniform Distribution Registry';
      case AppTab.textbookMaster:
        return 'Textbook Catalog Master';
      case AppTab.textbookDistribution:
        return 'Textbook Distribution Registry';
      case AppTab.ncertDashboard:
        return 'NCERT Textbooks Analytics & Demand Summary';
      case AppTab.ncertCatalog:
        return 'NCERT Textbook Master Catalog';
      case AppTab.ncertConfigs:
        return 'NCERT Subject Allocation Rules';
      case AppTab.ncertStock:
        return 'NCERT Central Warehouse Stock Management';
      case AppTab.ncertDistribution:
        return 'NCERT Textbook Distribution Registry';
      case AppTab.samacheerDashboard:
        return 'Samacheer Kalvi Analytics & Demand Summary';
      case AppTab.samacheerCatalog:
        return 'Samacheer Kalvi Textbook Master Catalog';
      case AppTab.samacheerConfigs:
        return 'Samacheer Kalvi Subject Allocation Rules';
      case AppTab.samacheerStock:
        return 'Samacheer Kalvi Central Warehouse Stock Management';
      case AppTab.samacheerDistribution:
        return 'Samacheer Kalvi Textbook Distribution Registry';
      case AppTab.vocationalCatalog:
        return 'Vocational Textbook Master Catalog';
      case AppTab.vocationalDistribution:
        return 'Vocational Textbook Trade Allocations Registry';
      case AppTab.notebookDashboard:
        return 'Notebook Scheme Logistics Analytics';
      case AppTab.notebookMaster:
        return 'Cursive & Exercise Notebook Master Catalog';
      case AppTab.notebookConfigs:
        return 'Notebook Multiplier & Allocation Configurations';
      case AppTab.notebookStock:
        return 'Notebook Central Warehouse Stock Management';
      case AppTab.notebookDistribution:
        return 'Notebook Distribution Registry';
      case AppTab.reports:
        return 'Scheme Analytical Reports';
      case AppTab.financialAbstract:
        return 'Regional Scheme Financial Abstract Statement';
      case AppTab.annexures:
        return 'Government Statutory Annexures (I - VI)';
      case AppTab.securitySettings:
        return 'Application Lock & Security Settings';
      case AppTab.backupRestore:
        return 'Local Database Backup & Restore';
      case AppTab.settings:
        return 'System Preferences & Settings';
    }
  }
}
