import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/navigation_provider.dart';

class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({super.key});

  @override
  Widget build(BuildContext context) {
    final nav = Provider.of<NavigationProvider>(context);

    return Container(
      width: 270,
      color: AppTheme.primaryDarkNavy,
      child: Column(
        children: [
          // Branding Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            color: AppTheme.primaryNavy,
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(color: AppTheme.primaryGold, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Image.asset(
                        'assets/images/puducherry_govt_logo.png',
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) {
                          return const Icon(
                            Icons.account_balance,
                            color: AppTheme.primaryNavy,
                            size: 24,
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'DSE',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 17,
                              letterSpacing: 1.5,
                            ),
                          ),
                          SizedBox(width: 6),
                          Text(
                            'PUDUCHERRY',
                            style: TextStyle(
                              color: AppTheme.primaryGold,
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'School Education Directorate',
                        style: TextStyle(color: Colors.white70, fontSize: 11),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              children: [
                _buildNavItem(
                  context,
                  nav,
                  AppTab.dashboard,
                  'Dashboard',
                  Icons.dashboard_outlined,
                ),
                _buildSectionHeader('ADMINISTRATION'),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.academicYears,
                  'Academic Sessions',
                  Icons.calendar_month_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.regions,
                  'Regions Master',
                  Icons.map_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.zones,
                  'Zones Master',
                  Icons.location_city_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.schools,
                  'Schools & Benefits',
                  Icons.school_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.procurementBudget,
                  'Budget & Allocations',
                  Icons.account_balance_wallet_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.warehouseAdministration,
                  'Warehouse & Zonal Stock',
                  Icons.warehouse_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.directorateGodown,
                  'Directorate Godown',
                  Icons.inventory_2_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.dropdownMasters,
                  'Dropdown Masters',
                  Icons.list_alt_outlined,
                ),
                _buildSectionHeader('STUDENTS'),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.studentCollection,
                  'Student Matrix',
                  Icons.groups_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.studentDashboard,
                  'Student Analytics',
                  Icons.analytics_outlined,
                ),
                _buildSectionHeader('UNIFORMS'),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.uniformItems,
                  'Uniform Catalog',
                  Icons.dry_cleaning_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.uniformConfigs,
                  'Cloth Configuration',
                  Icons.straighten_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.tailoringCosts,
                  'Stitching Charges',
                  Icons.content_cut_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.uniformStock,
                  'Warehouse Stock',
                  Icons.warehouse_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.uniformDistribution,
                  'Uniform Registry',
                  Icons.local_shipping_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.uniformDashboard,
                  'Uniform Analytics',
                  Icons.analytics_outlined,
                ),
                _buildSectionHeader('NCERT TEXTBOOKS'),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.ncertCatalog,
                  'NCERT Catalog',
                  Icons.menu_book_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.ncertConfigs,
                  'Allocation Rules',
                  Icons.rule_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.ncertStock,
                  'Warehouse Stock',
                  Icons.warehouse_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.ncertDistribution,
                  'NCERT Registry',
                  Icons.local_shipping_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.ncertDashboard,
                  'NCERT Analytics',
                  Icons.analytics_outlined,
                ),
                _buildSectionHeader('SAMACHEER KALVI'),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.samacheerCatalog,
                  'Samacheer Catalog',
                  Icons.auto_stories_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.samacheerConfigs,
                  'Allocation Rules',
                  Icons.rule_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.samacheerStock,
                  'Warehouse Stock',
                  Icons.warehouse_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.samacheerDistribution,
                  'Samacheer Registry',
                  Icons.local_shipping_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.samacheerDashboard,
                  'Samacheer Analytics',
                  Icons.analytics_outlined,
                ),
                _buildSectionHeader('NOTEBOOKS'),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.notebookMaster,
                  'Notebook Catalog',
                  Icons.menu_book_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.notebookConfigs,
                  'Allocation Rules',
                  Icons.tune_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.notebookStock,
                  'Warehouse Stock',
                  Icons.warehouse_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.notebookDistribution,
                  'Distribution Registry',
                  Icons.local_shipping_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.notebookDashboard,
                  'Notebook Analytics',
                  Icons.analytics_outlined,
                ),
                _buildSectionHeader('REPORTS & SANCTIONS'),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.reports,
                  'Reports & Annexures',
                  Icons.assessment_outlined,
                ),
                _buildSectionHeader('SETTINGS & SECURITY'),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.securitySettings,
                  'App Lock Security',
                  Icons.security_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.backupRestore,
                  'Backup & Restore',
                  Icons.backup_outlined,
                ),
                _buildNavItem(
                  context,
                  nav,
                  AppTab.settings,
                  'System Info',
                  Icons.info_outline,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 12, top: 16, bottom: 6),
      child: Text(
        title,
        style: const TextStyle(
          color: Colors.white38,
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _buildNavItem(
    BuildContext context,
    NavigationProvider nav,
    AppTab tab,
    String label,
    IconData icon,
  ) {
    final isSelected = nav.currentTab == tab;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: ListTile(
        selected: isSelected,
        selectedTileColor: AppTheme.primaryNavy,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        leading: Icon(
          icon,
          color: isSelected ? Colors.white : Colors.white70,
          size: 20,
        ),
        title: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white70,
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        onTap: () => nav.setTab(tab),
      ),
    );
  }
}
