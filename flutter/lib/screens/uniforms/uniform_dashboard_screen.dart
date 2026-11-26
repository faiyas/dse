import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../repositories/region_repository.dart';
import '../../repositories/school_repository.dart';
import '../../repositories/zone_repository.dart';
import '../../services/statistics_print_service.dart';
import '../../services/uniform_calculation_service.dart';
import '../../utils/dashboard_breakpoints.dart';
import '../../utils/dashboard_formatters.dart';
import '../../widgets/dashboard/chart_card.dart';
import '../../widgets/dashboard/compact_workflow_strip.dart';
import '../../widgets/dashboard/comparison_card.dart';
import '../../widgets/dashboard/dashboard_empty_state.dart';
import '../../widgets/dashboard/dashboard_filter_bar.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/dashboard/dashboard_scaffold.dart';
import '../../widgets/dashboard/dashboard_section.dart';
import '../../widgets/dashboard/dashboard_skeleton.dart';
import '../../widgets/dashboard/kpi_card.dart';
import '../../widgets/dashboard/kpi_grid.dart';
import '../../widgets/dashboard/procurement_performance_card.dart';
import '../../widgets/dynamic_charts.dart';
import '../../widgets/horizontal_table_nav_wrapper.dart';
import '../../widgets/print_share_statistics_button.dart';
import '../../widgets/warehouse_stock_analytics_section.dart';

class UniformDashboardScreen extends StatefulWidget {
  const UniformDashboardScreen({super.key});

  @override
  State<UniformDashboardScreen> createState() => _UniformDashboardScreenState();
}

class _UniformDashboardScreenState extends State<UniformDashboardScreen> {
  final UniformCalculationService _calcService = UniformCalculationService();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();
  final RegionRepository _regionRepo = RegionRepository();
  final ZoneRepository _zoneRepo = ZoneRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();

  bool _isLoading = true;
  String _activeAyName = '2026-2027';
  int? _selectedAyId;
  List<AcademicYear> _ayList = [];
  List<RegionItem> _regions = [];
  List<ZoneItem> _zones = [];
  List<SchoolItem> _schools = [];
  SchoolUniformSummary? _summary;

  String _selectedRegion = 'All Regions';
  String _selectedZone = 'All Zones';
  String _selectedSchool = 'All Schools';
  String _selectedClass = 'All Classes';
  String _selectedManagementType = 'All Management Types';
  String _selectedCaste = 'All Castes';

  String _itemMatrixCategory = 'All Items';
  String _itemMatrixSearch = '';

  final List<String> _classOptions = const [
    'All Classes',
    'Pre-Primary (LKG & UKG)',
    'Primary (I to V)',
    'Middle (VI to VIII)',
    'Elementary (I to VIII)',
    'Secondary (IX & X)',
    'Higher Sec (XI & XII)',
    'LKG',
    'UKG',
    'Class 1',
    'Class 2',
    'Class 3',
    'Class 4',
    'Class 5',
    'Class 6',
    'Class 7',
    'Class 8',
    'Class 9',
    'Class 10',
    'Class 11',
    'Class 12',
  ];

  List<String> get _regionOptions {
    final list = ['All Regions'];
    list.addAll(_regions.map((r) => r.name));
    return list;
  }

  List<String> get _zoneOptions {
    final list = ['All Zones'];
    for (var z in _zones) {
      if (_selectedRegion == 'All Regions' || z.regionName == _selectedRegion) {
        list.add(z.name);
      }
    }
    return list;
  }

  List<String> get _schoolOptions {
    final list = ['All Schools'];
    for (var s in _schools) {
      if (_selectedZone == 'All Zones' || s.zoneName == _selectedZone) {
        if (_selectedRegion == 'All Regions' || s.regionName == _selectedRegion) {
          list.add(s.name);
        }
      }
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    setState(() => _isLoading = true);
    final ays = await _ayRepo.getAllAcademicYears();
    final rList = await _regionRepo.getRegions();
    final zList = await _zoneRepo.getZones();
    final sList = await _schoolRepo.getSchools();
    _ayList = ays;
    _regions = rList;
    _zones = zList;
    _schools = sList;

    AcademicYear? targetAy;
    if (_selectedAyId != null) {
      targetAy = ays.where((a) => a.id == _selectedAyId).firstOrNull;
    }
    targetAy ??= await _ayRepo.getActiveAcademicYear();
    targetAy ??= ays.isNotEmpty ? ays.first : null;

    if (targetAy != null) {
      _selectedAyId = targetAy.id;
      _activeAyName = targetAy.name;

      final sum = await _calcService.calculateOverallSummary(
        targetAy.id,
        managementTypeFilter: _selectedManagementType,
        casteFilter: _selectedCaste,
        schoolFilter: _selectedSchool,
        classFilter: _selectedClass,
        regionFilter: _selectedRegion,
        zoneFilter: _selectedZone,
      );
      setState(() {
        _summary = sum;
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const DashboardScaffold(
        isLoading: true,
        loadingWidget: DashboardSkeleton(kpiCount: 4, chartCount: 2),
        children: [],
      );
    }

    final sum = _summary ??
        SchoolUniformSummary(
          schoolId: 0,
          schoolName: 'All Schools',
          udiseCode: '',
          totalBoys: 0,
          totalGirls: 0,
          totalStudents: 0,
          totalClothMeters: 0.0,
          totalTailoringCost: 0.0,
          itemBreakdown: {},
        );

    final double inHandStockMeters = sum.previousYearOldStockMeters;
    final double netClothMeters = (sum.totalClothMeters - inHandStockMeters) < 0
        ? 0.0
        : (sum.totalClothMeters - inHandStockMeters);

    final double garmentFabricCost = sum.itemBreakdown.values
        .where((i) => i.isGarment)
        .fold(0.0, (acc, item) => acc + item.totalCost);
    final double estClothCost = garmentFabricCost > 0
        ? garmentFabricCost
        : (sum.totalClothMeters * 120.0);

    // Calculate net fabric procurement cost after deducting in-hand stock
    final double avgMeterRate = sum.totalClothMeters > 0 ? (estClothCost / sum.totalClothMeters) : 120.0;
    final double inHandSavedCost = inHandStockMeters * avgMeterRate;
    final double estNetClothCost = (estClothCost - inHandSavedCost) < 0 ? 0.0 : (estClothCost - inHandSavedCost);

    final double clothNeeded = estNetClothCost;
    final double clothAllocated = sum.clothBudget;
    final double clothBalance = clothAllocated <= 0 ? 0.0 : (clothAllocated - clothNeeded);

    final double stitchNeeded = sum.totalTailoringCost;
    final double stitchAllocated = sum.tailoringBudget;
    final double stitchBalance = stitchAllocated <= 0 ? 0.0 : (stitchAllocated - stitchNeeded);

    final double shoeNeeded = sum.totalShoeCost;
    final double shoeAllocated = sum.shoeBudget;
    final double shoeBalance = shoeAllocated <= 0 ? 0.0 : (shoeAllocated - shoeNeeded);

    final double bagNeeded = sum.totalBagCost;
    final double bagAllocated = sum.bagBudget;
    final double bagBalance = bagAllocated <= 0 ? 0.0 : (bagAllocated - bagNeeded);

    return DashboardScaffold(
      header: DashboardHeader(
        title: 'Uniform Scheme Requirement & Logistics Analytics',
        subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • GOVERNMENT OF PUDUCHERRY',
        contextText: 'Scope: $_activeAyName • $_selectedRegion • $_selectedZone • $_selectedSchool • $_selectedClass',
        statusBadgeText: '2-SET STATUTORY SCHEME',
        statusBadgeColor: AppTheme.successGreen,
        accentBarColor: Colors.deepOrange,
        leadingIcon: const Icon(Icons.dry_cleaning_outlined, color: Colors.white, size: 24),
        actions: [
          PrintShareStatisticsButton(
            onGetPayload: () {
              return StatisticsPrintPayload(
                title: 'Uniform Scheme Requirement & Logistics Analytics Report',
                subtitle: 'Directorate of School Education, Puducherry',
                academicYearName: _activeAyName,
                modeName: 'Uniforms & Apparel Analytics',
                kpis: [
                  StatisticMetricItem(
                    label: 'Total Beneficiaries',
                    value: DashboardFormatters.formatNumber(sum.totalStudents),
                    subtitle: 'Boys: ${DashboardFormatters.formatNumber(sum.totalBoys)} | Girls: ${DashboardFormatters.formatNumber(sum.totalGirls)}',
                  ),
                  StatisticMetricItem(
                    label: 'Gross Fabric Required',
                    value: DashboardFormatters.formatQuantityWithUnit(sum.totalClothMeters, 'Mtrs'),
                    subtitle: 'Estimated Cost: ${DashboardFormatters.formatCurrency(estClothCost)}',
                  ),
                  StatisticMetricItem(
                    label: 'Cloth Fabric Cost',
                    value: DashboardFormatters.formatCurrency(estClothCost),
                    subtitle: '${DashboardFormatters.formatQuantityWithUnit(sum.totalClothMeters, 'M')} Fabric Demand',
                  ),
                  StatisticMetricItem(
                    label: 'Total Stitching Charges',
                    value: DashboardFormatters.formatCurrency(sum.totalTailoringCost),
                    subtitle: 'Tailoring Labor Cost (2 sets/student)',
                  ),
                ],
                tableHeaders: const ['Item Code', 'Category', 'Item Name', 'Demand (Sets)', 'Gross Req', 'Prev Stock', 'Net Fresh Req', 'Est. Cost'],
                tableRows: sum.itemBreakdown.values.map((item) {
                  final isG = item.isGarment;
                  final prevItemStock = item.availableStock > 0
                      ? item.availableStock
                      : (isG && item.totalMeters > 0 && sum.totalClothMeters > 0
                          ? (sum.previousYearOldStockMeters * (item.totalMeters / sum.totalClothMeters))
                          : 0.0);
                  final netReq = (item.totalMeters - prevItemStock) < 0 ? 0.0 : (item.totalMeters - prevItemStock);

                  return [
                    item.itemCode,
                    isG ? 'Garment' : (item.isShoe ? 'Shoe' : 'Bag'),
                    item.itemName,
                    DashboardFormatters.formatNumber(item.totalSetsRequired),
                    isG ? DashboardFormatters.formatQuantityWithUnit(item.totalMeters, 'm') : '${item.totalSetsRequired}',
                    isG ? DashboardFormatters.formatQuantityWithUnit(prevItemStock, 'm') : '0',
                    isG ? DashboardFormatters.formatQuantityWithUnit(netReq, 'm') : '${item.totalSetsRequired}',
                    DashboardFormatters.formatCurrency(item.totalCost),
                  ];
                }).toList(),
                grandTotalRow: [
                  'TOTAL FINANCIAL OUTLAY',
                  '-',
                  '-',
                  DashboardFormatters.formatNumber(sum.totalStudents),
                  DashboardFormatters.formatQuantityWithUnit(sum.totalClothMeters, 'm'),
                  DashboardFormatters.formatQuantityWithUnit(sum.previousYearOldStockMeters, 'm'),
                  DashboardFormatters.formatQuantityWithUnit(sum.totalClothMeters - sum.previousYearOldStockMeters > 0 ? sum.totalClothMeters - sum.previousYearOldStockMeters : 0, 'm'),
                  DashboardFormatters.formatCurrency(sum.totalAllocatedBudget),
                ],
                notes: 'Calculations based on 2-set multiplier fabric allotment, shoes, bags, and stitching allowances for academic year $_activeAyName.',
              );
            },
          ),
          ElevatedButton.icon(
            onPressed: _loadSummary,
            icon: const Icon(Icons.refresh, size: 14),
            label: const Text('Recalculate'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white24,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
        ],
        bottomChild: Row(
          children: [
            const Icon(Icons.calendar_today, size: 14, color: Colors.white70),
            const SizedBox(width: 8),
            const Text('Academic Session: ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white70)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white12,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.white30),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  dropdownColor: AppTheme.primaryDarkNavy,
                  value: _selectedAyId,
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                  items: _ayList.map((ay) {
                    return DropdownMenuItem<int>(
                      value: ay.id,
                      child: Text('📅 ${ay.name}'),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedAyId = val);
                      _loadSummary();
                    }
                  },
                  isDense: true,
                ),
              ),
            ),
          ],
        ),
      ),
      filterBar: DashboardFilterBar(
        filters: [
          FilterDropdownSpec(
            label: 'Region',
            value: _selectedRegion,
            items: _regionOptions,
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedRegion = val;
                  _selectedZone = 'All Zones';
                  _selectedSchool = 'All Schools';
                });
                _loadSummary();
              }
            },
          ),
          FilterDropdownSpec(
            label: 'Zone',
            value: _selectedZone,
            items: _zoneOptions,
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedZone = val;
                  _selectedSchool = 'All Schools';
                });
                _loadSummary();
              }
            },
          ),
          FilterDropdownSpec(
            label: 'School',
            value: _selectedSchool,
            items: _schoolOptions,
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedSchool = val);
                _loadSummary();
              }
            },
          ),
          FilterDropdownSpec(
            label: 'Class',
            value: _selectedClass,
            items: _classOptions,
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedClass = val);
                _loadSummary();
              }
            },
          ),
          FilterDropdownSpec(
            label: 'Management',
            value: _selectedManagementType,
            items: const ['All Management Types', 'Government', 'Government-Aided'],
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedManagementType = val);
                _loadSummary();
              }
            },
          ),
          FilterDropdownSpec(
            label: 'Category',
            value: _selectedCaste,
            items: const ['All Castes', 'SC', 'OEBC'],
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedCaste = val);
                _loadSummary();
              }
            },
          ),
        ],
        onRefresh: _loadSummary,
        onClear: () {
          setState(() {
            _selectedRegion = 'All Regions';
            _selectedZone = 'All Zones';
            _selectedSchool = 'All Schools';
            _selectedClass = 'All Classes';
            _selectedManagementType = 'All Management Types';
            _selectedCaste = 'All Castes';
          });
          _loadSummary();
        },
        activeFiltersSummary: {
          'Session': _activeAyName,
          if (_selectedRegion != 'All Regions') 'Region': _selectedRegion,
          if (_selectedZone != 'All Zones') 'Zone': _selectedZone,
          if (_selectedSchool != 'All Schools') 'School': _selectedSchool,
          if (_selectedClass != 'All Classes') 'Class': _selectedClass,
          if (_selectedManagementType != 'All Management Types') 'Management': _selectedManagementType,
          if (_selectedCaste != 'All Castes') 'Caste': _selectedCaste,
        },
      ),
      children: [
        CompactWorkflowStrip(
          schemeName: 'Uniform Scheme',
          activeIndex: 5,
          steps: [
            WorkflowStepItem(
              label: 'Catalog',
              icon: Icons.category_outlined,
              onTap: () => Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.uniformItems),
            ),
            WorkflowStepItem(
              label: 'Fabric Config',
              icon: Icons.straighten_outlined,
              onTap: () => Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.uniformConfigs),
            ),
            WorkflowStepItem(
              label: 'Stitching Rates',
              icon: Icons.cut_outlined,
              onTap: () => Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.tailoringCosts),
            ),
            WorkflowStepItem(
              label: 'Warehouse Stock',
              icon: Icons.inventory_2_outlined,
              onTap: () => Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.uniformStock),
            ),
            WorkflowStepItem(
              label: 'Distribution',
              icon: Icons.local_shipping_outlined,
              onTap: () => Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.uniformDistribution),
            ),
            const WorkflowStepItem(
              label: 'Analytics',
              icon: Icons.analytics_outlined,
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (sum.totalStudents == 0)
          const DashboardEmptyState(
            type: EmptyStateType.zeroDemand,
            customTitle: 'No Uniform Requirements Found',
            customMessage: 'No student demand or cloth allocations registered under the active filters.',
          )
        else ...[
          // 1. Uniform Scheme Physical Performance Overview
          ProcurementPerformanceCard(
            title: 'Uniform Fabric Procurement & Stock Coverage',
            subtitle: 'Gross 2-set cloth required vs opening roll balance and fresh procurement target',
            requiredDemand: sum.totalClothMeters,
            availableStock: sum.previousYearOldStockMeters,
            dispatchedUnits: 0,
            pendingUnits: (sum.totalClothMeters - sum.previousYearOldStockMeters) < 0 ? 0.0 : (sum.totalClothMeters - sum.previousYearOldStockMeters),
            unit: 'Mtrs',
            fulfillmentPercent: sum.totalClothMeters > 0 ? ((sum.previousYearOldStockMeters / sum.totalClothMeters) * 100).clamp(0.0, 100.0) : 0.0,
            decisionMessage: 'Net fresh fabric demand: ${DashboardFormatters.formatQuantityWithUnit(sum.totalClothMeters - sum.previousYearOldStockMeters, "Mtrs")} across ${sum.totalStudents} students (2-set multiplier applied).',
            accentColor: Colors.deepOrange,
            extraMetrics: [
              ProcurementMetricItem(
                label: 'SHOES DEMAND',
                value: '${DashboardFormatters.formatNumber(sum.totalShoePairs)} Pairs',
                icon: Icons.snowshoeing_outlined,
              ),
              ProcurementMetricItem(
                label: 'BAGS DEMAND',
                value: '${DashboardFormatters.formatNumber(sum.totalBags)} Bags',
                icon: Icons.backpack_outlined,
              ),
            ],
          ),

          const SizedBox(height: 14),

          // 2. Proportional Comparison Card (Fabric vs Stitching Cost)
          ComparisonCard(
            title: 'Fabric vs Stitching Financial Outlay',
            subtitle: 'Proportional distribution between raw cloth procurement and tailoring charges',
            leftItem: ComparisonCardItem(
              label: 'Cloth Fabric Cost',
              value: DashboardFormatters.formatCurrency(estClothCost),
              rawValue: estClothCost,
              color: Colors.blue,
              icon: Icons.checkroom_outlined,
            ),
            rightItem: ComparisonCardItem(
              label: 'Tailoring Cost',
              value: DashboardFormatters.formatCurrency(sum.totalTailoringCost),
              rawValue: sum.totalTailoringCost,
              color: Colors.purpleAccent,
              icon: Icons.cut_outlined,
            ),
          ),

          const SizedBox(height: 16),

          // 3. Categorized KPI Grids
          DashboardSection(
            title: 'Financial Budget & Materials Key Indicators',
            subtitle: 'Calculated requirements across cloth fabric, tailoring, shoes, and bags',
            icon: Icons.account_balance_wallet_outlined,
            child: Column(
              children: [
                KpiGrid(
                  cards: [
                    KpiCard(
                      title: 'STUDENTS BENEFITTED',
                      value: DashboardFormatters.formatNumber(sum.totalStudents),
                      secondaryValue: 'Boys: ${DashboardFormatters.formatNumber(sum.totalBoys)} | Girls: ${DashboardFormatters.formatNumber(sum.totalGirls)}',
                      progress: sum.totalStudents > 0 ? (sum.totalBoys / sum.totalStudents) : 0.5,
                      progressColor: Colors.blue,
                      subtitle: '2 statutory sets per student',
                      icon: Icons.groups_outlined,
                      accentColor: Colors.blue,
                    ),
                    KpiCard(
                      title: 'NET FRESH FABRIC NEEDED',
                      value: DashboardFormatters.formatQuantityWithUnit(netClothMeters, 'M'),
                      secondaryValue: 'Net Cost: ${DashboardFormatters.formatCurrency(estNetClothCost)}',
                      badgeText: inHandStockMeters > 0
                          ? '-${DashboardFormatters.formatQuantityWithUnit(inHandStockMeters, "M")} Stock'
                          : _activeAyName,
                      badgeColor: inHandStockMeters > 0 ? Colors.teal.shade800 : Colors.amber.shade900,
                      subtitle: inHandStockMeters > 0
                          ? 'Gross: ${DashboardFormatters.formatQuantityWithUnit(sum.totalClothMeters, "M")} | Saved: ${DashboardFormatters.formatCurrency(inHandSavedCost)}'
                          : 'Gross required fabric length',
                      icon: Icons.checkroom_outlined,
                      accentColor: Colors.amber.shade900,
                    ),
                    KpiCard(
                      title: 'CLOTH FABRIC RECONCILIATION',
                      value: DashboardFormatters.formatCurrency(clothNeeded),
                      secondaryValue: inHandSavedCost > 0
                          ? 'Allocated: ${DashboardFormatters.formatCurrency(clothAllocated)} | Saved: ${DashboardFormatters.formatCurrency(inHandSavedCost)}'
                          : 'Allocated: ${DashboardFormatters.formatCurrency(clothAllocated)}',
                      badgeText: clothAllocated <= 0 || clothBalance.abs() < 1
                          ? 'BALANCED'
                          : (clothBalance > 0 ? '+ SURPLUS' : '- DEFICIT'),
                      badgeColor: clothAllocated <= 0 || clothBalance.abs() < 1
                          ? AppTheme.accentTeal
                          : (clothBalance > 0 ? AppTheme.successGreen : AppTheme.errorRed),
                      subtitle: clothAllocated <= 0 || clothBalance.abs() < 1
                          ? 'Net Budget Needed: ${DashboardFormatters.formatCurrency(clothNeeded)}'
                          : 'Net Balance: ${clothBalance > 0 ? "+" : "-"}${DashboardFormatters.formatCurrency(clothBalance.abs())}',
                      icon: Icons.checkroom_outlined,
                      accentColor: Colors.blue,
                    ),
                    KpiCard(
                      title: 'STITCHING RECONCILIATION',
                      value: DashboardFormatters.formatCurrency(stitchNeeded),
                      secondaryValue: 'Allocated: ${DashboardFormatters.formatCurrency(stitchAllocated)}',
                      badgeText: stitchAllocated <= 0 || stitchBalance.abs() < 1
                          ? 'BALANCED'
                          : (stitchBalance > 0 ? '+ SURPLUS' : '- DEFICIT'),
                      badgeColor: stitchAllocated <= 0 || stitchBalance.abs() < 1
                          ? AppTheme.accentTeal
                          : (stitchBalance > 0 ? AppTheme.successGreen : AppTheme.errorRed),
                      subtitle: stitchAllocated <= 0 || stitchBalance.abs() < 1
                          ? 'Net Balance: ₹ 0.00'
                          : 'Net Balance: ${stitchBalance > 0 ? "+" : "-"}${DashboardFormatters.formatCurrency(stitchBalance.abs())}',
                      icon: Icons.content_cut,
                      accentColor: Colors.purpleAccent,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                KpiGrid(
                  cards: [
                    KpiCard(
                      title: 'SHOE SCHEME RECONCILIATION',
                      value: DashboardFormatters.formatCurrency(shoeNeeded),
                      secondaryValue: 'Allocated: ${DashboardFormatters.formatCurrency(shoeAllocated)}',
                      badgeText: shoeAllocated <= 0 || shoeBalance.abs() < 1
                          ? 'BALANCED'
                          : (shoeBalance > 0 ? '+ SURPLUS' : '- DEFICIT'),
                      badgeColor: shoeAllocated <= 0 || shoeBalance.abs() < 1
                          ? AppTheme.accentTeal
                          : (shoeBalance > 0 ? AppTheme.successGreen : AppTheme.errorRed),
                      subtitle: shoeAllocated <= 0 || shoeBalance.abs() < 1
                          ? 'Net Balance: ₹ 0.00'
                          : 'Net Balance: ${shoeBalance > 0 ? "+" : "-"}${DashboardFormatters.formatCurrency(shoeBalance.abs())}',
                      icon: Icons.snowshoeing_outlined,
                      accentColor: Colors.orangeAccent,
                    ),
                    KpiCard(
                      title: 'BAG SCHEME RECONCILIATION',
                      value: DashboardFormatters.formatCurrency(bagNeeded),
                      secondaryValue: 'Allocated: ${DashboardFormatters.formatCurrency(bagAllocated)}',
                      badgeText: bagAllocated <= 0 || bagBalance.abs() < 1
                          ? 'BALANCED'
                          : (bagBalance > 0 ? '+ SURPLUS' : '- DEFICIT'),
                      badgeColor: bagAllocated <= 0 || bagBalance.abs() < 1
                          ? AppTheme.accentTeal
                          : (bagBalance > 0 ? AppTheme.successGreen : AppTheme.errorRed),
                      subtitle: bagAllocated <= 0 || bagBalance.abs() < 1
                          ? 'Net Balance: ₹ 0.00'
                          : 'Net Balance: ${bagBalance > 0 ? "+" : "-"}${DashboardFormatters.formatCurrency(bagBalance.abs())}',
                      icon: Icons.backpack_outlined,
                      accentColor: Colors.tealAccent,
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 4. Visual Charts Workspace (3-Chart Layout)
          DashboardSection(
            title: 'Uniform Scheme Visual Charts & Breakdown',
            subtitle: 'Fabric requirements by garment, tailoring expenditure by region, and item cost distribution',
            icon: Icons.bar_chart_outlined,
            headerTrailing: MultiGraphPageExportButton(
              pageTitle: 'Uniforms Scheme Analytics',
              academicYearName: _activeAyName,
              getAvailableGraphs: () {
                return [
                  StatisticsPrintPayload(
                    title: '👕 Cloth Requirements by Item (Meters)',
                    subtitle: 'Directorate of School Education, Puducherry',
                    academicYearName: _activeAyName,
                    modeName: 'Uniforms Fabric Demand Analytics',
                    tableHeaders: const ['Uniform Garment Item', 'Fabric Required (Mtrs)'],
                    tableRows: sum.itemBreakdown.values.map((item) {
                      return [item.itemName, '${item.totalMeters.toStringAsFixed(1)} Mtrs'];
                    }).toList(),
                  ),
                  StatisticsPrintPayload(
                    title: '🗺️ Stitching Charges by Region (₹)',
                    subtitle: 'Directorate of School Education, Puducherry',
                    academicYearName: _activeAyName,
                    modeName: 'Uniforms Tailoring Expenditure',
                    tableHeaders: const ['Region Territory', 'Stitching Outlay (₹)'],
                    tableRows: sum.regionTailoringCosts.entries.map((e) {
                      return [e.key, DashboardFormatters.formatCurrency(e.value)];
                    }).toList(),
                  ),
                  StatisticsPrintPayload(
                    title: '💸 Cost Breakdown by Item Component',
                    subtitle: 'Directorate of School Education, Puducherry',
                    academicYearName: _activeAyName,
                    modeName: 'Uniforms Financial Cost Distribution',
                    tableHeaders: const ['Garment Item', 'Estimated Cost (₹)'],
                    tableRows: sum.itemBreakdown.values.map((item) {
                      return [item.itemName, DashboardFormatters.formatCurrency(item.totalCost)];
                    }).toList(),
                  ),
                ];
              },
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= DashboardBreakpoints.desktopLarge;

                final chart1 = ChartCard(
                  title: '👕 Cloth Requirements by Item (Meters)',
                  subtitle: 'Gross fabric length per apparel component',
                  chart: DynamicBarChart(
                    title: '👕 Cloth Requirements (M)',
                    unit: 'M',
                    height: 240,
                    seriesNames: const ['Fabric Required (M)'],
                    seriesColors: const [Colors.blue],
                    groups: sum.itemBreakdown.values.map((item) {
                      String cleanLabel = item.itemName;
                      if (cleanLabel.contains('Half Sleeve Shirt')) cleanLabel = 'Shirt';
                      if (cleanLabel.contains('Boys Bottom')) cleanLabel = 'Boys Bottom';
                      if (cleanLabel.contains('Girls Pant')) cleanLabel = 'Girls Pant';
                      if (cleanLabel.contains('Girls Overcoat')) cleanLabel = 'Overcoat';
                      return BarGroup(label: cleanLabel, values: [item.totalMeters]);
                    }).toList(),
                  ),
                );

                final chart2 = ChartCard(
                  title: '🗺️ Stitching Charges by Region (₹)',
                  subtitle: 'Tailoring disbursement across administrative territories',
                  chart: DynamicBarChart(
                    title: '🗺️ Stitching Charges (₹)',
                    unit: '₹',
                    height: 240,
                    seriesNames: const ['Stitching Charges'],
                    seriesColors: const [Colors.pink],
                    groups: sum.regionTailoringCosts.entries.map((e) {
                      return BarGroup(label: e.key, values: [e.value]);
                    }).toList(),
                  ),
                );

                final chart3 = ChartCard(
                  title: '💸 Cost Breakdown by Item Component',
                  subtitle: 'Item-wise share of tailoring expenditure',
                  chart: DynamicDonutChart(
                    title: '💸 Cost Breakdown by Item',
                    centerText: DashboardFormatters.formatCurrency(sum.totalTailoringCost),
                    centerSubtext: 'Stitching Charges',
                    height: 240,
                    segments: sum.itemBreakdown.values.map((item) {
                      final colors = [Colors.blue, Colors.teal, Colors.amber, Colors.orange, Colors.purple];
                      final idx = sum.itemBreakdown.values.toList().indexOf(item) % colors.length;
                      String cleanLabel = item.itemName;
                      if (cleanLabel.contains('Half Sleeve Shirt')) cleanLabel = 'Shirt';
                      if (cleanLabel.contains('Boys Bottom')) cleanLabel = 'Boys Bottom';
                      if (cleanLabel.contains('Girls Pant')) cleanLabel = 'Girls Pant';
                      if (cleanLabel.contains('Girls Overcoat')) cleanLabel = 'Overcoat';
                      return ChartSegment(label: cleanLabel, value: item.totalCost, color: colors[idx]);
                    }).toList(),
                  ),
                );

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: chart1),
                      const SizedBox(width: 14),
                      Expanded(child: chart2),
                      const SizedBox(width: 14),
                      Expanded(child: chart3),
                    ],
                  );
                } else {
                  return Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: chart1),
                          const SizedBox(width: 14),
                          Expanded(child: chart2),
                        ],
                      ),
                      const SizedBox(height: 14),
                      chart3,
                    ],
                  );
                }
              },
            ),
          ),

          const SizedBox(height: 16),

          // 5. Central Warehouse Stock Analytics Section
          DashboardSection(
            title: 'Central Warehouse Stock & Material Inventory Explorer',
            subtitle: 'Live warehouse opening stock, inward receipts, dispatches, and school demand balance',
            icon: Icons.inventory_2_outlined,
            child: WarehouseStockAnalyticsSection(
              schemeType: 'UNIFORM',
              academicYearId: _selectedAyId ?? 1,
              academicYearName: _activeAyName,
              targetStockTab: AppTab.uniformStock,
              isActual: false,
            ),
          ),

          const SizedBox(height: 16),

          // 6. Itemized Breakdown Table Card
          DashboardSection(
            title: 'Itemized Uniform Scheme Requirement & Cost Matrix',
            subtitle: 'Garments, Footwear & School Bags Demand vs Stock vs Financial Outlay',
            icon: Icons.table_chart_outlined,
            child: Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: AppTheme.borderLight, width: 1),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Filter toolbar
                    Row(
                      children: [
                        Wrap(
                          spacing: 8,
                          children: ['All Items', '👔 Garments', '👞 Shoes', '🎒 Bags'].map((cat) {
                            final isSel = _itemMatrixCategory == cat;
                            return ChoiceChip(
                              label: Text(
                                cat,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                                  color: isSel ? Colors.white : AppTheme.primaryNavy,
                                ),
                              ),
                              selected: isSel,
                              selectedColor: AppTheme.primaryNavy,
                              backgroundColor: Colors.grey.shade100,
                              onSelected: (_) => setState(() => _itemMatrixCategory = cat),
                            );
                          }).toList(),
                        ),
                        const Spacer(),
                        SizedBox(
                          width: 220,
                          height: 38,
                          child: TextField(
                            onChanged: (val) => setState(() => _itemMatrixSearch = val),
                            decoration: InputDecoration(
                              hintText: 'Search matrix...',
                              prefixIcon: const Icon(Icons.search, size: 18),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              fillColor: Colors.grey.shade50,
                              filled: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Filtered List
                    Builder(
                      builder: (context) {
                        var list = sum.itemBreakdown.values.toList();
                        if (_itemMatrixCategory == '👔 Garments') {
                          list = list.where((i) => i.isGarment).toList();
                        } else if (_itemMatrixCategory == '👞 Shoes') {
                          list = list.where((i) => i.isShoe).toList();
                        } else if (_itemMatrixCategory == '🎒 Bags') {
                          list = list.where((i) => i.isBag).toList();
                        }

                        if (_itemMatrixSearch.isNotEmpty) {
                          final q = _itemMatrixSearch.toLowerCase();
                          list = list.where((i) =>
                            i.itemName.toLowerCase().contains(q) ||
                            i.itemCode.toLowerCase().contains(q)
                          ).toList();
                        }

                        final totalSets = list.fold<int>(0, (acc, i) => acc + i.totalSetsRequired);
                        final totalMeters = list.where((i) => i.isGarment).fold<double>(0.0, (acc, i) => acc + i.totalMeters);
                        final totalPrev = list.where((i) => i.isGarment).fold<double>(
                            0.0,
                            (acc, i) => acc + (i.availableStock > 0 ? i.availableStock : (sum.totalClothMeters > 0 ? sum.previousYearOldStockMeters * (i.totalMeters / sum.totalClothMeters) : 0.0)));
                        final totalNet = list.where((i) => i.isGarment).fold<double>(0.0, (acc, i) {
                          final p = i.availableStock > 0 ? i.availableStock : (sum.totalClothMeters > 0 ? (sum.previousYearOldStockMeters * (i.totalMeters / sum.totalClothMeters)) : 0.0);
                          return acc + ((i.totalMeters - p) < 0 ? 0.0 : (i.totalMeters - p));
                        });
                        final totalCost = list.fold<double>(0.0, (acc, i) => acc + i.totalCost);

                        return HorizontalTableNavWrapper(
                          title: 'Item Requirement & Cost Matrix',
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(AppTheme.bgSlate),
                            headingTextStyle: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryDarkNavy, fontSize: 12),
                            columns: const [
                              DataColumn(label: Text('Item Code')),
                              DataColumn(label: Text('Category')),
                              DataColumn(label: Text('Item Name')),
                              DataColumn(label: Text('Beneficiaries / Demand'), numeric: true),
                              DataColumn(label: Text('Gross Requirement'), numeric: true),
                              DataColumn(label: Text('Previous Stock'), numeric: true),
                              DataColumn(label: Text('Net Fresh Req'), numeric: true),
                              DataColumn(label: Text('Estimated Cost (₹)'), numeric: true),
                            ],
                            rows: [
                              ...list.map((item) {
                                final isG = item.isGarment;
                                final isS = item.isShoe;
                                final isB = item.isBag;

                                final prevItemStock = item.availableStock > 0
                                    ? item.availableStock
                                    : (isG && item.totalMeters > 0 && sum.totalClothMeters > 0
                                        ? (sum.previousYearOldStockMeters * (item.totalMeters / sum.totalClothMeters))
                                        : 0.0);
                                final netReq = (item.totalMeters - prevItemStock) < 0 ? 0.0 : (item.totalMeters - prevItemStock);

                                String grossDisplay = isG
                                    ? DashboardFormatters.formatQuantityWithUnit(item.totalMeters, 'Mtrs')
                                    : (isS ? '${DashboardFormatters.formatNumber(item.totalSetsRequired)} Pairs' : '${DashboardFormatters.formatNumber(item.totalSetsRequired)} Pcs');

                                String prevDisplay = isG ? DashboardFormatters.formatQuantityWithUnit(prevItemStock, 'Mtrs') : '0.00';

                                String netDisplay = isG
                                    ? DashboardFormatters.formatQuantityWithUnit(netReq, 'Mtrs')
                                    : (isS ? '${DashboardFormatters.formatNumber(item.totalSetsRequired)} Pairs' : '${DashboardFormatters.formatNumber(item.totalSetsRequired)} Pcs');

                                String demandDisplay = isG
                                    ? '${DashboardFormatters.formatNumber(item.totalSetsRequired)} sets (2x)'
                                    : (isS ? '${DashboardFormatters.formatNumber(item.totalSetsRequired)} pairs (1x)' : '${DashboardFormatters.formatNumber(item.totalSetsRequired)} bags (1x)');

                                return DataRow(
                                  cells: [
                                    DataCell(
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: Colors.indigo.shade50,
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: Colors.indigo.shade200),
                                        ),
                                        child: Text(
                                          item.itemCode,
                                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.indigo.shade900),
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: isS ? Colors.brown.shade50 : (isB ? Colors.teal.shade50 : Colors.blue.shade50),
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: isS ? Colors.brown.shade300 : (isB ? Colors.teal.shade300 : Colors.blue.shade300)),
                                        ),
                                        child: Text(
                                          isS ? '👞 Shoe' : (isB ? '🎒 Bag' : '👔 Garment'),
                                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isS ? Colors.brown.shade900 : (isB ? Colors.teal.shade900 : Colors.blue.shade900)),
                                        ),
                                      ),
                                    ),
                                    DataCell(Text(item.itemName, style: const TextStyle(fontWeight: FontWeight.w600))),
                                    DataCell(Text(demandDisplay, style: const TextStyle(fontWeight: FontWeight.bold))),
                                    DataCell(Text(grossDisplay, style: const TextStyle(fontWeight: FontWeight.w600))),
                                    DataCell(Text(prevDisplay, style: const TextStyle(color: Colors.teal, fontWeight: FontWeight.bold))),
                                    DataCell(Text(netDisplay, style: const TextStyle(fontWeight: FontWeight.bold))),
                                    DataCell(Text(DashboardFormatters.formatCurrency(item.totalCost), style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.successGreen))),
                                  ],
                                );
                              }),
                              // Grand Total Row
                              DataRow(
                                color: WidgetStateProperty.all(AppTheme.primaryNavy.withValues(alpha: 0.08)),
                                cells: [
                                  const DataCell(Text('TOTAL', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  const DataCell(Text('—', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  DataCell(Text('${list.length} Items Selected', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  DataCell(Text('${DashboardFormatters.formatNumber(totalSets)} Units', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  DataCell(Text(totalMeters > 0 ? DashboardFormatters.formatQuantityWithUnit(totalMeters, 'Mtrs') : '—', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  DataCell(Text(totalPrev > 0 ? DashboardFormatters.formatQuantityWithUnit(totalPrev, 'Mtrs') : '0.00', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal))),
                                  DataCell(Text(totalNet > 0 ? DashboardFormatters.formatQuantityWithUnit(totalNet, 'Mtrs') : '—', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  DataCell(Text(DashboardFormatters.formatCurrency(totalCost), style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.successGreen, fontSize: 13))),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
