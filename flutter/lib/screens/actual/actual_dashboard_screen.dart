import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/academic_year_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/actual_year_closure_repository.dart';
import '../../repositories/region_repository.dart';
import '../../repositories/school_repository.dart';
import '../../repositories/zone_repository.dart';
import '../../services/actual_budget_service.dart';
import '../../services/actual_calculation_service.dart';
import '../../services/statistics_print_service.dart';
import '../../utils/dashboard_breakpoints.dart';
import '../../utils/dashboard_formatters.dart';
import '../../widgets/dashboard/chart_card.dart';
import '../../widgets/dashboard/dashboard_filter_bar.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/dashboard/dashboard_scaffold.dart';
import '../../widgets/dashboard/dashboard_section.dart';
import '../../widgets/dashboard/dashboard_skeleton.dart';
import '../../widgets/dashboard/procurement_performance_card.dart';
import '../../widgets/dashboard/kpi_card.dart';
import '../../widgets/dashboard/kpi_grid.dart';
import '../../widgets/dynamic_charts.dart';
import '../../widgets/print_share_statistics_button.dart';
import '../../widgets/warehouse_stock_analytics_section.dart';
import 'actual_budget_screen.dart';
import 'actual_notebook_screen.dart';
import 'actual_procurement_screen.dart';
import 'actual_stock_screen.dart';
import 'actual_student_screen.dart';
import 'actual_textbook_screen.dart';
import 'actual_uniform_screen.dart';
import 'actual_year_closure_screen.dart';

class ActualDashboardScreen extends StatefulWidget {
  const ActualDashboardScreen({super.key});

  @override
  State<ActualDashboardScreen> createState() => _ActualDashboardScreenState();
}

class _ActualDashboardScreenState extends State<ActualDashboardScreen> {
  final ActualCalculationService _calcService = ActualCalculationService();
  final ActualBudgetService _budgetService = ActualBudgetService();
  final ActualYearClosureRepository _closureRepo = ActualYearClosureRepository();
  final RegionRepository _regionRepo = RegionRepository();
  final ZoneRepository _zoneRepo = ZoneRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();

  ActualOverallMetrics? _metrics;
  ActualBudgetSummaryReport? _budgetSummary;
  ActualYearClosureModel? _closure;
  bool _isLoading = true;
  String _activeStockScheme = 'UNIFORM';

  int? _activeAyId;

  // Cascading Filters
  List<RegionItem> _regions = [];
  List<ZoneItem> _zones = [];
  List<SchoolItem> _schools = [];

  String _selectedRegion = 'All Regions';
  String _selectedZone = 'All Zones';
  String _selectedSchool = 'All Schools';
  String _selectedClass = 'All Classes';
  String _selectedCaste = 'All Castes';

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
    'Class 11 (Acc)',
    'Class 12',
    'Class 12 (Acc)',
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ayProvider = Provider.of<AcademicYearProvider>(context);
    if (_activeAyId != ayProvider.activeYearId) {
      _activeAyId = ayProvider.activeYearId;
      _loadDashboardData();
    }
  }

  Future<void> _loadDashboardData() async {
    setState(() => _isLoading = true);
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;

    try {
      final rList = await _regionRepo.getRegions();
      final zList = await _zoneRepo.getZones();
      final sList = await _schoolRepo.getSchools();
      _regions = rList;
      _zones = zList;
      _schools = sList;

      if (ayId != null) {
        final m = await _calcService.calculateOverallMetrics(
          ayId,
          schoolFilter: _selectedSchool != 'All Schools' ? _selectedSchool : null,
          classFilter: _selectedClass != 'All Classes' ? _selectedClass : null,
          regionFilter: _selectedRegion != 'All Regions' ? _selectedRegion : null,
          zoneFilter: _selectedZone != 'All Zones' ? _selectedZone : null,
        );
        final b = await _budgetService.getBudgetSummary(ayId);
        final c = await _closureRepo.getClosureStatus(ayId);

        if (mounted) {
          setState(() {
            _metrics = m;
            _budgetSummary = b;
            _closure = c;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (e) {
      debugPrint('Error loading actual dashboard data: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ayProvider = Provider.of<AcademicYearProvider>(context);
    final activeAyName = ayProvider.activeYearName;

    if (_isLoading) {
      return const DashboardScaffold(
        isLoading: true,
        loadingWidget: DashboardSkeleton(kpiCount: 4, chartCount: 2),
        children: [],
      );
    }

    final m = _metrics;
    final b = _budgetSummary;
    final c = _closure;

    Color closureColor = Colors.grey.shade600;
    if (c?.isVerified == true) closureColor = Colors.orange.shade700;
    if (c?.isFinalized == true) closureColor = Colors.green.shade700;

    final isExceeded = m?.isBudgetExceeded == true;
    final totalSpend = m?.totalExpenditure ?? 0.0;
    final totalBudget = m?.totalBudget ?? 0.0;

    return DashboardScaffold(
      header: DashboardHeader(
        title: 'Actual & Final Executive Dashboard',
        subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • GOVERNMENT OF PUDUCHERRY',
        contextText: 'Scope: $activeAyName • Real-World Procurement & Distribution Audit (Actual Mode)',
        statusBadgeText: 'ACTUAL VERIFIED MODE',
        statusBadgeColor: Colors.tealAccent,
        accentBarColor: Colors.teal,
        leadingIcon: const Icon(Icons.verified_user_outlined, color: Colors.white, size: 24),
        actions: [
          PrintShareStatisticsButton(
            onGetPayload: () {
              return StatisticsPrintPayload(
                title: 'Actual & Final Executive Master Audit Report',
                subtitle: 'Directorate of School Education, Puducherry',
                academicYearName: activeAyName,
                modeName: 'Actual Executive Audit',
                kpis: [
                  StatisticMetricItem(
                    label: 'Actual Census Beneficiaries',
                    value: DashboardFormatters.formatNumber(m?.totalStudents ?? 0),
                    subtitle: 'Boys: ${m?.totalBoys ?? 0} | Girls: ${m?.totalGirls ?? 0}',
                  ),
                  StatisticMetricItem(
                    label: 'Sanctioned Budget',
                    value: DashboardFormatters.formatCurrency(totalBudget),
                    subtitle: 'State Allocated Fund',
                  ),
                  StatisticMetricItem(
                    label: 'Actual Expenditure Outlay',
                    value: DashboardFormatters.formatCurrency(totalSpend),
                    subtitle: isExceeded ? 'Excess: ${DashboardFormatters.formatCurrency(m?.excessBudget ?? 0.0)}' : 'Balance: ${DashboardFormatters.formatCurrency(m?.remainingBudget ?? 0.0)}',
                  ),
                  StatisticMetricItem(
                    label: 'Physical Closing Stock',
                    value: DashboardFormatters.formatNumber(m?.totalClosingStock ?? 0),
                    subtitle: 'Eligible for Carry-Forward',
                  ),
                ],
                tableHeaders: const ['Module Head', 'Allocated Budget (₹)', 'Actual Spend (₹)', 'Variance / Balance (₹)', 'Audit Status'],
                tableRows: (b?.moduleBreakdowns ?? []).map((mod) {
                  return [
                    mod.moduleName,
                    DashboardFormatters.formatCurrency(mod.allocatedBudget),
                    DashboardFormatters.formatCurrency(mod.actualExpenditure),
                    mod.isExceeded ? '- ${DashboardFormatters.formatCurrency(mod.excess)}' : DashboardFormatters.formatCurrency(mod.remaining),
                    mod.isExceeded ? 'EXCEEDED' : 'WITHIN BUDGET',
                  ];
                }).toList(),
                grandTotalRow: [
                  'CONSOLIDATED STATE TOTAL',
                  DashboardFormatters.formatCurrency(totalBudget),
                  DashboardFormatters.formatCurrency(totalSpend),
                  isExceeded ? '- ${DashboardFormatters.formatCurrency(m?.excessBudget ?? 0.0)}' : DashboardFormatters.formatCurrency(m?.remainingBudget ?? 0.0),
                  isExceeded ? 'OVERRUN' : 'SOLVENT',
                ],
                notes: 'Consolidated actual financial accounts and year-end inventory closure for academic session $activeAyName.',
              );
            },
          ),
          ElevatedButton.icon(
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ActualYearClosureScreen(),
                ),
              );
              _loadDashboardData();
            },
            icon: const Icon(Icons.lock_clock_outlined, size: 14),
            label: const Text('Year Closing'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white24,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
          ElevatedButton.icon(
            onPressed: _loadDashboardData,
            icon: const Icon(Icons.refresh, size: 14),
            label: const Text('Refresh'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal.shade800,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
        ],
        bottomChild: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: closureColor.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.white70),
              ),
              child: Text(
                'STATUS: ${c?.status ?? "DRAFT"}',
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 12),
            Text('Academic Session: $activeAyName', style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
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
                _loadDashboardData();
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
                _loadDashboardData();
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
                _loadDashboardData();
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
                _loadDashboardData();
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
                _loadDashboardData();
              }
            },
          ),
        ],
        onRefresh: _loadDashboardData,
        onClear: () {
          setState(() {
            _selectedRegion = 'All Regions';
            _selectedZone = 'All Zones';
            _selectedSchool = 'All Schools';
            _selectedClass = 'All Classes';
            _selectedCaste = 'All Castes';
          });
          _loadDashboardData();
        },
        activeFiltersSummary: {
          'Mode': 'Actual Executive Audit',
          'Session': activeAyName,
          if (_selectedRegion != 'All Regions') 'Region': _selectedRegion,
          if (_selectedZone != 'All Zones') 'Zone': _selectedZone,
          if (_selectedSchool != 'All Schools') 'School': _selectedSchool,
          if (_selectedClass != 'All Classes') 'Class': _selectedClass,
        },
      ),
      children: [
        // 1. Grand Actual Performance Overview
        ProcurementPerformanceCard(
          title: 'Actual State Expenditure & Inventory Reconciliation',
          subtitle: 'Verified fiscal disbursements against sanctioned state scheme budget allocations',
          requiredDemand: totalBudget,
          availableStock: (m?.totalClosingStock ?? 0).toDouble(),
          dispatchedUnits: totalSpend,
          pendingUnits: (totalBudget - totalSpend) < 0 ? (totalSpend - totalBudget) : (totalBudget - totalSpend),
          unit: '₹',
          fulfillmentPercent: totalBudget > 0 ? ((totalSpend / totalBudget) * 100).clamp(0.0, 100.0) : 0.0,
          decisionMessage: isExceeded
              ? 'Budget Overrun: Total expenditure ${DashboardFormatters.formatCurrency(totalSpend)} exceeded budget by ${DashboardFormatters.formatCurrency(m?.excessBudget ?? 0.0)}.'
              : 'Solvent Operations: Total verified expenditure ${DashboardFormatters.formatCurrency(totalSpend)} within sanctioned budget (surplus: ${DashboardFormatters.formatCurrency(m?.remainingBudget ?? 0.0)}).',
          accentColor: Colors.teal,
          extraMetrics: [
            ProcurementMetricItem(
              label: 'CLOSING STOCK',
              value: '${DashboardFormatters.formatNumber(m?.totalClosingStock ?? 0)} Units',
              icon: Icons.inventory_2_outlined,
            ),
            ProcurementMetricItem(
              label: 'CLOSING STATUS',
              value: c?.status ?? 'DRAFT',
              icon: Icons.verified_outlined,
            ),
          ],
        ),

        const SizedBox(height: 14),

        // 2. Categorized KPI Grids
        DashboardSection(
          title: 'Actual Verified Key Performance Indicators',
          subtitle: 'Actual student census, budget sanction, certified disbursements, and inventory balance',
          icon: Icons.speed_outlined,
          child: KpiGrid(
            cards: [
              KpiCard(
                title: 'ACTUAL STUDENTS',
                value: DashboardFormatters.formatNumber(m?.totalStudents ?? 0),
                secondaryValue: 'Boys: ${DashboardFormatters.formatNumber(m?.totalBoys ?? 0)} | Girls: ${DashboardFormatters.formatNumber(m?.totalGirls ?? 0)}',
                badgeText: activeAyName,
                badgeColor: Colors.teal,
                subtitle: 'Verified Nominal Rolls',
                icon: Icons.people_alt_outlined,
                accentColor: Colors.teal,
              ),
              KpiCard(
                title: 'SANCTIONED BUDGET',
                value: DashboardFormatters.formatCurrency(totalBudget),
                secondaryValue: 'State approved allocation',
                subtitle: 'Sanctioned Real Fund',
                icon: Icons.account_balance_wallet_outlined,
                accentColor: Colors.indigo,
              ),
              KpiCard(
                title: 'ACTUAL EXPENDITURE',
                value: DashboardFormatters.formatCurrency(totalSpend),
                secondaryValue: isExceeded
                    ? 'EXCEEDED BY ${DashboardFormatters.formatCurrency(m?.excessBudget ?? 0.0)}'
                    : 'REMAINING: ${DashboardFormatters.formatCurrency(m?.remainingBudget ?? 0.0)}',
                badgeText: isExceeded ? 'Deficit' : 'Surplus',
                badgeColor: isExceeded ? AppTheme.errorRed : AppTheme.successGreen,
                subtitle: 'Certified Disbursed Invoices',
                icon: Icons.payments_outlined,
                accentColor: isExceeded ? AppTheme.errorRed : AppTheme.successGreen,
              ),
              KpiCard(
                title: 'CLOSING STOCK',
                value: DashboardFormatters.formatNumber(m?.totalClosingStock ?? 0),
                secondaryValue: 'Eligible for Carry-Forward',
                subtitle: 'Physical inventory balance',
                icon: Icons.inventory_2_outlined,
                accentColor: Colors.deepPurple,
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 3. Quick Modules Navigation
        DashboardSection(
          title: 'Direct Navigation to Actual Execution Ledgers',
          subtitle: 'Access scheme-specific verified transaction registers and procurement tools',
          icon: Icons.apps_outlined,
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: AppTheme.borderLight, width: 1),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _buildModuleButton('Actual Census', Icons.school_outlined, () => _navigateTo(const ActualStudentScreen())),
                  _buildModuleButton('Actual Budget', Icons.payments_outlined, () => _navigateTo(const ActualBudgetScreen())),
                  _buildModuleButton('Actual Textbooks', Icons.menu_book_outlined, () => _navigateTo(const ActualTextbookScreen())),
                  _buildModuleButton('Actual Uniforms', Icons.checkroom_outlined, () => _navigateTo(const ActualUniformScreen())),
                  _buildModuleButton('Actual Notebooks', Icons.book_outlined, () => _navigateTo(const ActualNotebookScreen())),
                  _buildModuleButton('Procurement & PO', Icons.local_shipping_outlined, () => _navigateTo(const ActualProcurementScreen())),
                  _buildModuleButton('Stock Ledger', Icons.inventory_outlined, () => _navigateTo(const ActualStockScreen())),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 16),

        // 4. Visual Charts Workspace (2-Column Responsive Layout)
        DashboardSection(
          title: 'Module Budget Allocation & Expenditure Breakdown',
          subtitle: 'Allocated vs spent comparative bar chart and scheme-wise expenditure distribution',
          icon: Icons.bar_chart_outlined,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= DashboardBreakpoints.desktopMedium;

              final chart1 = ChartCard(
                title: '📊 Module-Wise Budget Allocation vs Actual Outlay',
                subtitle: 'Allocated funding vs certified disbursements',
                chart: DynamicBarChart(
                  title: '📊 Module-Wise Budget Allocation vs Actual Outlay',
                  unit: '₹',
                  height: 250,
                  seriesNames: const ['Allocated Budget', 'Actual Spend'],
                  seriesColors: [Colors.indigo.shade400, Colors.teal.shade700],
                  groups: (b?.moduleBreakdowns ?? []).map((mb) {
                    final label = mb.moduleName.length > 10
                        ? '${mb.moduleName.substring(0, 8)}..'
                        : mb.moduleName;
                    return BarGroup(
                      label: label,
                      values: [mb.allocatedBudget, mb.actualExpenditure],
                    );
                  }).toList(),
                ),
              );

              final chart2 = ChartCard(
                title: '🍩 Actual Outlay Distribution Across Schemes',
                subtitle: 'Share of expenditure per statutory scheme',
                chart: DynamicDonutChart(
                  title: '🍩 Actual Outlay Distribution Across Schemes',
                  centerText: DashboardFormatters.formatCurrency(m?.totalExpenditure ?? 0.0),
                  centerSubtext: 'Total Actual Spend',
                  height: 250,
                  segments: [
                    ChartSegment(label: 'NCERT Books', value: m?.ncertExpenditure ?? 0.0, color: Colors.indigo.shade600),
                    ChartSegment(label: 'Samacheer Books', value: m?.samacheerExpenditure ?? 0.0, color: Colors.teal.shade600),
                    ChartSegment(label: 'Uniform Fabric', value: m?.uniformClothExpenditure ?? 0.0, color: Colors.deepPurple.shade600),
                    ChartSegment(label: 'Tailoring', value: m?.tailoringExpenditure ?? 0.0, color: Colors.orange.shade700),
                    ChartSegment(label: 'Notebooks', value: m?.notebookExpenditure ?? 0.0, color: Colors.pink.shade600),
                  ],
                ),
              );

              return isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: chart1),
                        const SizedBox(width: 14),
                        Expanded(flex: 5, child: chart2),
                      ],
                    )
                  : Column(
                      children: [
                        chart1,
                        const SizedBox(height: 14),
                        chart2,
                      ],
                    );
            },
          ),
        ),

        const SizedBox(height: 16),

        // 5. Budget Module Breakdown Table Card
        DashboardSection(
          title: 'Actual Module-Wise Expenditure vs Sanctioned Budget',
          subtitle: 'Certified financial balances and overrun alerts per administrative head',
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
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingRowColor: WidgetStateProperty.all(AppTheme.bgSlate),
                      headingTextStyle: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryDarkNavy, fontSize: 12),
                      columns: const [
                        DataColumn(label: Text('Module Head')),
                        DataColumn(label: Text('Allocated Budget (₹)'), numeric: true),
                        DataColumn(label: Text('Actual Expenditure (₹)'), numeric: true),
                        DataColumn(label: Text('Remaining / (Excess) (₹)'), numeric: true),
                        DataColumn(label: Text('Audit Status')),
                      ],
                      rows: (b?.moduleBreakdowns ?? []).map((mod) {
                        final modExceeded = mod.isExceeded;
                        return DataRow(
                          cells: [
                            DataCell(Text(mod.moduleName, style: const TextStyle(fontWeight: FontWeight.w600))),
                            DataCell(Text(DashboardFormatters.formatCurrency(mod.allocatedBudget))),
                            DataCell(Text(DashboardFormatters.formatCurrency(mod.actualExpenditure))),
                            DataCell(
                              Text(
                                modExceeded
                                    ? '- ${DashboardFormatters.formatCurrency(mod.excess)}'
                                    : DashboardFormatters.formatCurrency(mod.remaining),
                                style: TextStyle(
                                  color: modExceeded ? AppTheme.errorRed : AppTheme.successGreen,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            DataCell(
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: modExceeded ? Colors.red.shade50 : Colors.green.shade50,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: modExceeded ? Colors.red.shade200 : Colors.green.shade200),
                                ),
                                child: Text(
                                  modExceeded ? 'EXCEEDED' : 'WITHIN BUDGET',
                                  style: TextStyle(
                                    color: modExceeded ? Colors.red.shade800 : Colors.green.shade800,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 16),

        // 6. Central Warehouse Stock Explorer Section
        DashboardSection(
          title: 'Central Warehouse Stock Explorer (Actual Inventory)',
          subtitle: 'Live warehouse opening stock, inward receipts, dispatches, and school demand balance',
          icon: Icons.inventory_2_outlined,
          headerTrailing: Wrap(
            spacing: 6,
            children: [
              ChoiceChip(
                label: const Text('Uniforms', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                selected: _activeStockScheme == 'UNIFORM',
                selectedColor: AppTheme.primaryNavy,
                labelStyle: TextStyle(color: _activeStockScheme == 'UNIFORM' ? Colors.white : Colors.black87),
                onSelected: (sel) {
                  if (sel) setState(() => _activeStockScheme = 'UNIFORM');
                },
              ),
              ChoiceChip(
                label: const Text('NCERT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                selected: _activeStockScheme == 'NCERT',
                selectedColor: AppTheme.primaryNavy,
                labelStyle: TextStyle(color: _activeStockScheme == 'NCERT' ? Colors.white : Colors.black87),
                onSelected: (sel) {
                  if (sel) setState(() => _activeStockScheme = 'NCERT');
                },
              ),
              ChoiceChip(
                label: const Text('Samacheer', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                selected: _activeStockScheme == 'SAMACHEER',
                selectedColor: AppTheme.primaryNavy,
                labelStyle: TextStyle(color: _activeStockScheme == 'SAMACHEER' ? Colors.white : Colors.black87),
                onSelected: (sel) {
                  if (sel) setState(() => _activeStockScheme = 'SAMACHEER');
                },
              ),
              ChoiceChip(
                label: const Text('Notebooks', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                selected: _activeStockScheme == 'NOTEBOOK',
                selectedColor: AppTheme.primaryNavy,
                labelStyle: TextStyle(color: _activeStockScheme == 'NOTEBOOK' ? Colors.white : Colors.black87),
                onSelected: (sel) {
                  if (sel) setState(() => _activeStockScheme = 'NOTEBOOK');
                },
              ),
            ],
          ),
          child: WarehouseStockAnalyticsSection(
            key: ValueKey('act_dash_stock_${_activeStockScheme}_${_activeAyId ?? 1}'),
            schemeType: _activeStockScheme,
            academicYearId: _activeAyId ?? 1,
            academicYearName: activeAyName,
            targetStockTab: _activeStockScheme == 'UNIFORM'
                ? AppTab.uniformStock
                : (_activeStockScheme == 'NCERT'
                    ? AppTab.ncertStock
                    : (_activeStockScheme == 'SAMACHEER'
                        ? AppTab.samacheerStock
                        : AppTab.notebookStock)),
            isActual: true,
          ),
        ),
      ],
    );
  }

  Widget _buildModuleButton(String label, IconData icon, VoidCallback onTap) {
    return ElevatedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 14),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.teal.shade50,
        foregroundColor: Colors.teal.shade900,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        side: BorderSide(color: Colors.teal.shade200),
      ),
    );
  }

  void _navigateTo(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _loadDashboardData();
  }
}
