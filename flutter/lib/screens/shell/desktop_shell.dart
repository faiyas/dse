import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/academic_year_provider.dart';
import '../../providers/navigation_provider.dart';
import '../admin/academic_years_screen.dart';
import '../admin/master_dropdowns_screen.dart';
import '../admin/regions_screen.dart';
import '../admin/schools_screen.dart';
import '../admin/admin_warehouse_stock_screen.dart';
import '../admin/directorate_godown_screen.dart';
import '../admin/zones_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../notebooks/notebook_config_screen.dart';
import '../notebooks/notebook_dashboard_screen.dart';
import '../notebooks/notebook_distribution_screen.dart';
import '../notebooks/notebook_master_screen.dart';
import '../reports/procurement_budget_screen.dart';
import '../reports/reports_screen.dart';
import '../reports/scheme_financial_abstract_screen.dart';
import '../settings/backup_restore_screen.dart';
import '../settings/security_settings_screen.dart';
import '../settings/settings_screen.dart';
import '../students/student_collection_screen.dart';
import '../students/student_dashboard_screen.dart';
import '../textbooks/ncert/ncert_catalog_screen.dart';
import '../textbooks/ncert/ncert_config_screen.dart';
import '../textbooks/ncert/ncert_dashboard_screen.dart';
import '../textbooks/ncert/ncert_distribution_screen.dart';
import '../textbooks/samacheer/samacheer_catalog_screen.dart';
import '../textbooks/samacheer/samacheer_config_screen.dart';
import '../textbooks/samacheer/samacheer_dashboard_screen.dart';
import '../textbooks/samacheer/samacheer_distribution_screen.dart';
import '../textbooks/textbook_distribution_screen.dart';
import '../textbooks/textbook_master_screen.dart';
import '../uniforms/cloth_material_requirement_screen.dart';
import '../uniforms/stitching_cost_output_screen.dart';
import '../uniforms/tailoring_costs_screen.dart';
import '../uniforms/uniform_config_screen.dart';
import '../uniforms/uniform_dashboard_screen.dart';
import '../uniforms/uniform_distribution_screen.dart';
import '../uniforms/uniform_items_screen.dart';
import '../uniforms/uniform_stock_screen.dart';
import '../textbooks/ncert/ncert_stock_screen.dart';
import '../textbooks/samacheer/samacheer_stock_screen.dart';
import '../notebooks/notebook_stock_screen.dart';
import 'header.dart';
import 'sidebar.dart';

import '../../providers/data_mode_provider.dart';
import '../actual/actual_dashboard_screen.dart';
import '../actual/actual_student_screen.dart';
import '../actual/actual_budget_screen.dart';
import '../actual/actual_textbook_screen.dart';
import '../actual/actual_comparison_screen.dart';
import '../actual/actual_ncert_distribution_screen.dart';
import '../actual/actual_samacheer_distribution_screen.dart';
import '../actual/actual_uniform_distribution_screen.dart';
import '../actual/actual_notebook_distribution_screen.dart';
import '../actual/actual_student_dashboard_screen.dart';
import '../actual/actual_ncert_dashboard_screen.dart';
import '../actual/actual_samacheer_dashboard_screen.dart';
import '../actual/actual_uniform_dashboard_screen.dart';
import '../actual/actual_notebook_dashboard_screen.dart';

import '../../services/keyboard_shortcut_service.dart';

class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key});

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nav = Provider.of<NavigationProvider>(context);
    final ayProvider = Provider.of<AcademicYearProvider>(context);
    final dataModeProvider = Provider.of<DataModeProvider>(context);

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (node, event) => KeyboardShortcutService.handleKeyEvent(
        node: node,
        event: event,
        context: context,
      ),
      child: Scaffold(
        body: Row(
          children: [
            const DesktopSidebar(),
            Expanded(
              child: Column(
                children: [
                  const DesktopHeader(),
                  Expanded(
                    key: ValueKey('ay_${ayProvider.activeYearId}_mode_${dataModeProvider.currentMode.name}_tab_${nav.currentTab.name}'),
                    child: _buildBody(nav.currentTab, dataModeProvider.currentMode),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(AppTab tab, DataMode mode) {
    // 1. If in COMPARISON mode:
    if (mode == DataMode.comparison) {
      switch (tab) {
        case AppTab.ncertDashboard:
        case AppTab.ncertDistribution:
          return const ActualComparisonScreen(initialCategory: 'NCERT Textbooks');
        case AppTab.samacheerDashboard:
        case AppTab.samacheerDistribution:
          return const ActualComparisonScreen(initialCategory: 'Samacheer Textbooks');
        case AppTab.uniformDashboard:
        case AppTab.uniformDistribution:
          return const ActualComparisonScreen(initialCategory: 'Uniforms & Tailoring');
        case AppTab.notebookDashboard:
        case AppTab.notebookDistribution:
          return const ActualComparisonScreen(initialCategory: 'Notebooks');
        case AppTab.studentDashboard:
        case AppTab.studentCollection:
          return const ActualComparisonScreen(initialCategory: 'Student Census');
        case AppTab.budget:
          return const ActualComparisonScreen(initialCategory: 'Financial Budget');
        case AppTab.dashboard:
        case AppTab.textbookDistribution:
        case AppTab.reports:
        case AppTab.annexures:
          return const ActualComparisonScreen(initialCategory: 'ALL');
        default:
          break;
      }
    }

    // 2. If in ACTUAL mode:
    if (mode == DataMode.actual) {
      switch (tab) {
        case AppTab.dashboard:
          return const ActualDashboardScreen();
        case AppTab.budget:
          return const ActualBudgetScreen();
        case AppTab.studentDashboard:
          return const ActualStudentDashboardScreen();
        case AppTab.studentCollection:
          return const ActualStudentScreen();
        case AppTab.uniformDashboard:
          return const ActualUniformDashboardScreen();
        case AppTab.uniformDistribution:
          return const ActualUniformDistributionScreen();
        case AppTab.ncertDashboard:
          return const ActualNcertDashboardScreen();
        case AppTab.ncertDistribution:
          return const ActualNcertDistributionScreen();
        case AppTab.samacheerDashboard:
          return const ActualSamacheerDashboardScreen();
        case AppTab.samacheerDistribution:
          return const ActualSamacheerDistributionScreen();
        case AppTab.textbookDistribution:
          return const ActualTextbookScreen();
        case AppTab.notebookDashboard:
          return const ActualNotebookDashboardScreen();
        case AppTab.notebookDistribution:
          return const ActualNotebookDistributionScreen();
        default:
          break;
      }
    }

    // 3. In ESTIMATION mode (or for shared administrative masters in all modes):
    switch (tab) {
      case AppTab.dashboard:
        return const DashboardScreen();
      case AppTab.academicYears:
        return const AcademicYearsScreen();
      case AppTab.regions:
        return const RegionsScreen();
      case AppTab.zones:
        return const ZonesScreen();
      case AppTab.schools:
        return const SchoolsScreen();
      case AppTab.budget:
      case AppTab.procurementBudget:
        return const ProcurementBudgetScreen();
      case AppTab.warehouseAdministration:
        return const AdminWarehouseStockScreen();
      case AppTab.directorateGodown:
        return const DirectorateGodownScreen();
      case AppTab.dropdownMasters:
        return const MasterDropdownsScreen();
      case AppTab.studentDashboard:
        return const StudentDashboardScreen();
      case AppTab.studentCollection:
        return const StudentCollectionScreen();
      case AppTab.uniformDashboard:
        return const UniformDashboardScreen();
      case AppTab.uniformItems:
        return const UniformItemsScreen();
      case AppTab.uniformConfigs:
        return const UniformConfigScreen();
      case AppTab.clothRequirement:
        return const ClothMaterialRequirementScreen();
      case AppTab.tailoringCosts:
        return const TailoringCostsScreen();
      case AppTab.stitchingCostOutput:
        return const StitchingCostOutputScreen();
      case AppTab.uniformStock:
        return const UniformStockScreen();
      case AppTab.uniformDistribution:
        return const UniformDistributionScreen();
      case AppTab.ncertDashboard:
        return const NcertDashboardScreen();
      case AppTab.ncertCatalog:
        return const NcertCatalogScreen();
      case AppTab.ncertConfigs:
        return const NcertConfigScreen();
      case AppTab.ncertStock:
        return const NcertStockScreen();
      case AppTab.ncertDistribution:
        return const NcertDistributionScreen();
      case AppTab.samacheerDashboard:
        return const SamacheerDashboardScreen();
      case AppTab.samacheerCatalog:
        return const SamacheerCatalogScreen();
      case AppTab.samacheerConfigs:
        return const SamacheerConfigScreen();
      case AppTab.samacheerStock:
        return const SamacheerStockScreen();
      case AppTab.samacheerDistribution:
        return const SamacheerDistributionScreen();
      case AppTab.vocationalCatalog:
        return const TextbookMasterScreen(fixedSyllabus: 'VOCATIONAL');
      case AppTab.vocationalDistribution:
        return const TextbookDistributionScreen(fixedSyllabus: 'VOCATIONAL');
      case AppTab.textbookMaster:
        return const TextbookMasterScreen();
      case AppTab.textbookDistribution:
        return const TextbookDistributionScreen();
      case AppTab.notebookDashboard:
        return const NotebookDashboardScreen();
      case AppTab.notebookMaster:
        return const NotebookMasterScreen();
      case AppTab.notebookConfigs:
        return const NotebookConfigScreen();
      case AppTab.notebookStock:
        return const NotebookStockScreen();
      case AppTab.notebookDistribution:
        return const NotebookDistributionScreen();
      case AppTab.reports:
      case AppTab.annexures:
        return const ReportsScreen();
      case AppTab.financialAbstract:
        return const SchemeFinancialAbstractScreen();
      case AppTab.backupRestore:
        return const BackupRestoreScreen();
      case AppTab.securitySettings:
        return const SecuritySettingsScreen();
      case AppTab.settings:
        return const SettingsScreen();
    }
  }
}
