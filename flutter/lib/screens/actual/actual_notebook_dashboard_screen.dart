import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_theme.dart';
import '../../../providers/academic_year_provider.dart';
import '../../../providers/navigation_provider.dart';
import '../../../repositories/actual_notebook_repository.dart';
import '../../../repositories/notebook_repository.dart';
import '../../../repositories/school_repository.dart';
import '../../../services/statistics_print_service.dart';
import '../../../utils/dashboard_breakpoints.dart';
import '../../../utils/dashboard_formatters.dart';
import '../../../widgets/dashboard/chart_card.dart';
import '../../../widgets/dashboard/compact_workflow_strip.dart';
import '../../../widgets/dashboard/dashboard_empty_state.dart';
import '../../../widgets/dashboard/dashboard_filter_bar.dart';
import '../../../widgets/dashboard/dashboard_header.dart';
import '../../../widgets/dashboard/dashboard_scaffold.dart';
import '../../../widgets/dashboard/dashboard_section.dart';
import '../../../widgets/dashboard/dashboard_skeleton.dart';
import '../../../widgets/dashboard/kpi_card.dart';
import '../../../widgets/dashboard/kpi_grid.dart';
import '../../../widgets/dashboard/procurement_performance_card.dart';
import '../../../widgets/dynamic_charts.dart';
import '../../../widgets/print_share_statistics_button.dart';
import '../../../widgets/warehouse_stock_analytics_section.dart';

class ActualNotebookDashboardScreen extends StatefulWidget {
  const ActualNotebookDashboardScreen({super.key});

  @override
  State<ActualNotebookDashboardScreen> createState() =>
      _ActualNotebookDashboardScreenState();
}

class _ActualNotebookDashboardScreenState
    extends State<ActualNotebookDashboardScreen> {
  final ActualNotebookRepository _actRepo = ActualNotebookRepository();
  final NotebookRepository _estRepo = NotebookRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();

  bool _isLoading = true;
  String _activeAyName = '';
  String _selectedSchool = 'All Schools';
  String _selectedClass = 'All Classes';
  String _selectedCaste = 'All Castes';
  String _selectedType = 'All'; // 'All', 'Exercise', 'Cursive'
  List<SchoolItem> _schools = [];
  List<NotebookItemModel> _items = [];
  List<ActualNotebookDistributionModel> _dists = [];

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

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    setState(() => _isLoading = true);
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;
    final sList = await _schoolRepo.getSchools();
    _schools = sList;

    if (ayId != null) {
      _activeAyName = ayProvider.activeYearName;
      final items = await _estRepo.getNotebookItems(
        classFilter: _selectedClass,
      );
      final dists = await _actRepo.getActualDistributions(
        academicYearId: ayId,
        schoolFilter: _selectedSchool,
        classFilter: _selectedClass,
      );

      if (mounted) {
        setState(() {
          _items = items;
          _dists = dists;
          _isLoading = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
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

    final filteredDists = _dists.where((d) {
      if (_selectedType != 'All') {
        final tf = _selectedType.toLowerCase();
        if (!d.notebookType.toLowerCase().contains(tf) &&
            !d.notebookName.toLowerCase().contains(tf)) {
          return false;
        }
      }
      return true;
    }).toList();

    int totalTargetCopies = 0;
    int totalDistributedCopies = 0;
    int totalReceivedCopies = 0;
    int totalOldStock = 0;
    double totalActualSpend = 0.0;

    final Map<String, Map<String, double>> itemGroups = {};

    for (var d in filteredDists) {
      int targetQty = d.targetQuantity;
      if (_selectedCaste == 'SC') {
        targetQty = d.scBeneficiaries;
      } else if (_selectedCaste == 'OEBC') {
        targetQty = d.oebcBeneficiaries;
      }
      totalTargetCopies += targetQty;
      totalDistributedCopies += d.distributedQuantity;
      totalReceivedCopies += d.receivedQuantity;
      totalOldStock += d.oldStock;
      totalActualSpend += d.totalActualExpenditure;

      final name = d.notebookName.isNotEmpty ? d.notebookName : 'Notebook';
      if (!itemGroups.containsKey(name)) {
        itemGroups[name] = {'target': 0.0, 'dist': 0.0};
      }
      itemGroups[name]!['target'] = (itemGroups[name]!['target'] ?? 0.0) + targetQty;
      itemGroups[name]!['dist'] = (itemGroups[name]!['dist'] ?? 0.0) + d.distributedQuantity;
    }

    final double completionPct = totalTargetCopies > 0
        ? ((totalDistributedCopies / totalTargetCopies) * 100).clamp(0.0, 100.0)
        : 0.0;
    final pendingCopies = totalTargetCopies > totalDistributedCopies
        ? totalTargetCopies - totalDistributedCopies
        : 0;

    return DashboardScaffold(
      header: DashboardHeader(
        title: '${_selectedType == "All" ? "Notebooks" : _selectedType} Actual Logistics & Fulfillment Dashboard',
        subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • GOVERNMENT OF PUDUCHERRY',
        contextText: 'Scope: $_activeAyName • Real-World Notebook Distribution & Verified Invoices (Actual Mode)',
        statusBadgeText: 'ACTUAL VERIFIED MODE',
        statusBadgeColor: Colors.tealAccent,
        accentBarColor: Colors.teal,
        leadingIcon: const Icon(Icons.verified_outlined, color: Colors.white, size: 24),
        bottomChild: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text('ACTUAL VERIFIED MODE', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
            Text('Academic Session: $_activeAyName', style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Scheme: ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white70)),
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('All Types', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      selected: _selectedType == 'All',
                      onSelected: (s) {
                        if (s) setState(() => _selectedType = 'All');
                      },
                    ),
                    ChoiceChip(
                      label: const Text('📘 Exercise', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      selected: _selectedType == 'Exercise',
                      onSelected: (s) {
                        if (s) setState(() => _selectedType = 'Exercise');
                      },
                    ),
                    ChoiceChip(
                      label: const Text('✍️ Cursive', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      selected: _selectedType == 'Cursive',
                      onSelected: (s) {
                        if (s) setState(() => _selectedType = 'Cursive');
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        actions: [
          PrintShareStatisticsButton(
            onGetPayload: () {
              return StatisticsPrintPayload(
                title: 'Notebooks Actual Logistics & Fulfillment Report (Verified Mode)',
                subtitle: 'Directorate of School Education, Puducherry',
                academicYearName: _activeAyName,
                modeName: 'Actual Verified Distribution Ledger',
                kpis: [
                  StatisticMetricItem(
                    label: 'Target Required Copies',
                    value: DashboardFormatters.formatNumber(totalTargetCopies),
                    subtitle: 'Nominal Rolls',
                  ),
                  StatisticMetricItem(
                    label: 'Distributed to Students',
                    value: DashboardFormatters.formatNumber(totalDistributedCopies),
                    subtitle: '${completionPct.toStringAsFixed(1)}% Completed',
                  ),
                  StatisticMetricItem(
                    label: 'Actual Financial Outlay',
                    value: DashboardFormatters.formatCurrency(totalActualSpend),
                    subtitle: 'Verified Invoices',
                  ),
                ],
                tableHeaders: const ['Notebook Title', 'Target Units', 'Distributed Units', 'Fulfillment %'],
                tableRows: itemGroups.entries.map((e) {
                  final target = e.value['target']?.toInt() ?? 0;
                  final dist = e.value['dist']?.toInt() ?? 0;
                  final pct = target > 0 ? ((dist / target) * 100).toStringAsFixed(1) : '0.0';
                  return [
                    e.key,
                    DashboardFormatters.formatNumber(target),
                    DashboardFormatters.formatNumber(dist),
                    '$pct %',
                  ];
                }).toList(),
                grandTotalRow: [
                  'CONSOLIDATED ACTUAL NOTEBOOKS',
                  DashboardFormatters.formatNumber(totalTargetCopies),
                  DashboardFormatters.formatNumber(totalDistributedCopies),
                  '${completionPct.toStringAsFixed(1)} %',
                ],
                notes: 'Actual verified physical delivery ledger for Notebooks scheme for academic year $_activeAyName.',
              );
            },
          ),
          ElevatedButton.icon(
            onPressed: _loadSummary,
            icon: const Icon(Icons.refresh, size: 14),
            label: const Text('Recalculate'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal.shade800,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
        ],
      ),
      filterBar: DashboardFilterBar(
        filters: [
          FilterDropdownSpec(
            label: 'School',
            value: _selectedSchool,
            items: ['All Schools', ..._schools.map((s) => s.name)],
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
            _selectedSchool = 'All Schools';
            _selectedClass = 'All Classes';
            _selectedCaste = 'All Castes';
          });
          _loadSummary();
        },
        activeFiltersSummary: {
          'Mode': 'Actual Verified',
          'Session': _activeAyName,
          if (_selectedSchool != 'All Schools') 'School': _selectedSchool,
          if (_selectedClass != 'All Classes') 'Class': _selectedClass,
          if (_selectedCaste != 'All Castes') 'Caste': _selectedCaste,
        },
      ),
      children: [
        CompactWorkflowStrip(
          schemeName: 'Notebooks Actual',
          activeIndex: 4,
          steps: [
            WorkflowStepItem(
              label: 'Catalog',
              icon: Icons.menu_book_outlined,
              onTap: () => Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.notebookMaster),
            ),
            WorkflowStepItem(
              label: 'Specifications',
              icon: Icons.tune_outlined,
              onTap: () => Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.notebookConfigs),
            ),
            WorkflowStepItem(
              label: 'Warehouse Stock',
              icon: Icons.inventory_2_outlined,
              onTap: () => Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.notebookStock),
            ),
            WorkflowStepItem(
              label: 'Distribution',
              icon: Icons.local_shipping_outlined,
              onTap: () => Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.notebookDistribution),
            ),
            const WorkflowStepItem(
              label: 'Actual Analytics',
              icon: Icons.analytics_outlined,
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (_dists.isEmpty)
          const DashboardEmptyState(
            type: EmptyStateType.zeroDispatches,
            customTitle: 'No Actual Notebook Records',
            customMessage: 'No actual verified distribution entries have been recorded yet for this session.',
          )
        else ...[
          // 1. Notebooks Actual Performance Card
          ProcurementPerformanceCard(
            title: 'Actual Notebook Copies Fulfillment & Stock Status',
            subtitle: 'Verified target demand vs opening stock, delivered copies, and pending balance',
            requiredDemand: totalTargetCopies.toDouble(),
            availableStock: totalOldStock.toDouble(),
            dispatchedUnits: totalDistributedCopies.toDouble(),
            pendingUnits: pendingCopies.toDouble(),
            unit: 'Notebooks',
            fulfillmentPercent: completionPct,
            decisionMessage: 'Fulfillment is at ${completionPct.toStringAsFixed(1)}% (${DashboardFormatters.formatNumber(totalDistributedCopies)} copies delivered). ${pendingCopies > 0 ? "Pending balance: ${DashboardFormatters.formatNumber(pendingCopies)} copies." : "All verified schools supplied."}',
            accentColor: Colors.teal,
          ),

          const SizedBox(height: 14),

          // 2. Categorized KPI Grids
          DashboardSection(
            title: 'Verified Distribution & Financial Key Indicators',
            subtitle: 'Real-world notebook deliveries, warehouse inward tally, and certified expenditures',
            icon: Icons.check_circle_outline,
            child: Column(
              children: [
                KpiGrid(
                  cards: [
                    KpiCard(
                      title: 'CATALOG TITLES',
                      value: '${_items.length} Specifications',
                      secondaryValue: 'Cursive & Exercise types',
                      badgeText: _activeAyName,
                      badgeColor: Colors.teal,
                      subtitle: 'Active notebook models',
                      icon: Icons.edit_note_outlined,
                      accentColor: Colors.teal,
                    ),
                    KpiCard(
                      title: 'ACTUAL DISTRIBUTED',
                      value: DashboardFormatters.formatNumber(totalDistributedCopies),
                      secondaryValue: 'Pending: ${DashboardFormatters.formatNumber(pendingCopies)} copies',
                      progress: completionPct / 100,
                      progressColor: completionPct >= 100 ? AppTheme.successGreen : AppTheme.accentAmber,
                      subtitle: '${completionPct.toStringAsFixed(1)}% of demand fulfilled',
                      icon: Icons.local_shipping_outlined,
                      accentColor: completionPct >= 100 ? AppTheme.successGreen : AppTheme.accentAmber,
                    ),
                    KpiCard(
                      title: 'ACTUAL SCHEME OUTLAY',
                      value: DashboardFormatters.formatCurrency(totalActualSpend),
                      secondaryValue: 'Verified notebook procurement invoices',
                      subtitle: 'Direct financial expenditure',
                      icon: Icons.account_balance_wallet_outlined,
                      accentColor: Colors.pink,
                    ),
                    KpiCard(
                      title: 'WAREHOUSE INWARD',
                      value: DashboardFormatters.formatNumber(totalReceivedCopies),
                      secondaryValue: 'Received from stationary mills',
                      subtitle: 'Total copies delivered',
                      icon: Icons.inventory_2_outlined,
                      accentColor: Colors.indigo,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                KpiGrid(
                  cards: [
                    KpiCard(
                      title: 'OLD STOCK (CARRYOVER)',
                      value: DashboardFormatters.formatNumber(totalOldStock),
                      secondaryValue: 'Physical opening balance',
                      subtitle: 'Carryover from prior session',
                      icon: Icons.history_outlined,
                      accentColor: Colors.amber.shade900,
                    ),
                    KpiCard(
                      title: 'NET PENDING COPIES',
                      value: DashboardFormatters.formatNumber(pendingCopies),
                      badgeText: pendingCopies == 0 ? 'Completed' : 'Pending',
                      badgeColor: pendingCopies == 0 ? AppTheme.successGreen : AppTheme.errorRed,
                      subtitle: 'Balance to be dispatched',
                      icon: Icons.assignment_late_outlined,
                      accentColor: pendingCopies == 0 ? AppTheme.successGreen : AppTheme.errorRed,
                    ),
                    KpiCard(
                      title: 'DISTRIBUTION COMPLETION',
                      value: '${completionPct.toStringAsFixed(1)}%',
                      secondaryValue: '${DashboardFormatters.formatNumber(totalDistributedCopies)} / ${DashboardFormatters.formatNumber(totalTargetCopies)} copies',
                      progress: completionPct / 100,
                      progressColor: completionPct >= 100 ? AppTheme.successGreen : Colors.blue,
                      subtitle: 'Overall fulfillment rate',
                      icon: Icons.trending_up_outlined,
                      accentColor: Colors.blue,
                    ),
                    KpiCard(
                      title: 'REGISTERED SCHOOLS',
                      value: '${_schools.length}',
                      secondaryValue: 'Beneficiary educational units',
                      badgeText: _selectedSchool,
                      badgeColor: AppTheme.accentAmber,
                      subtitle: 'Government & Aided schools',
                      icon: Icons.school_outlined,
                      accentColor: AppTheme.accentAmber,
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 3. Visual Charts (2-Column Responsive Layout)
          DashboardSection(
            title: 'Verified Item Demands & Distribution Status Charts',
            subtitle: 'Specification-wise demand vs delivered copies and inventory status',
            icon: Icons.bar_chart_outlined,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= DashboardBreakpoints.desktopMedium;

                return isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 6,
                            child: ChartCard(
                              title: '📊 Notebook Specification Demand & Distribution',
                              subtitle: 'Comparative actual delivery per notebook model',
                              chart: DynamicBarChart(
                                title: '📊 Notebook Specification Demand & Distribution Bar Graph',
                                unit: 'units',
                                height: 250,
                                seriesNames: const ['Target Required', 'Distributed'],
                                seriesColors: [Colors.teal.shade700, Colors.indigo.shade400],
                                groups: itemGroups.entries.map((e) {
                                  return BarGroup(
                                    label: e.key.length > 8 ? e.key.substring(0, 8) : e.key,
                                    values: [e.value['target'] ?? 0.0, e.value['dist'] ?? 0.0],
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 5,
                            child: ChartCard(
                              title: '🍩 Notebook Fulfillment & Stock Status',
                              subtitle: 'Share of dispatched copies vs carryover opening stock',
                              chart: DynamicDonutChart(
                                title: '🍩 Notebook Fulfillment & Stock Status',
                                centerText: DashboardFormatters.formatNumber(totalDistributedCopies),
                                centerSubtext: 'Distributed Copies',
                                height: 250,
                                segments: [
                                  ChartSegment(label: 'Distributed to Schools', value: totalDistributedCopies > 0 ? totalDistributedCopies.toDouble() : 1.0, color: AppTheme.successGreen),
                                  ChartSegment(label: 'Opening Carryover', value: totalOldStock.toDouble(), color: Colors.amber.shade800),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          ChartCard(
                            title: '📊 Notebook Specification Demand & Distribution',
                            chart: DynamicBarChart(
                              title: '📊 Notebook Specification Demand & Distribution',
                              unit: 'units',
                              height: 240,
                              seriesNames: const ['Target Required', 'Distributed'],
                              seriesColors: [Colors.teal.shade700, Colors.indigo.shade400],
                              groups: itemGroups.entries.map((e) {
                                return BarGroup(
                                  label: e.key.length > 8 ? e.key.substring(0, 8) : e.key,
                                  values: [e.value['target'] ?? 0.0, e.value['dist'] ?? 0.0],
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 14),
                          ChartCard(
                            title: '🍩 Notebook Fulfillment & Stock Status',
                            chart: DynamicDonutChart(
                              title: '🍩 Notebook Fulfillment & Stock Status',
                              centerText: DashboardFormatters.formatNumber(totalDistributedCopies),
                              centerSubtext: 'Distributed Copies',
                              height: 240,
                              segments: [
                                ChartSegment(label: 'Distributed to Schools', value: totalDistributedCopies > 0 ? totalDistributedCopies.toDouble() : 1.0, color: AppTheme.successGreen),
                                ChartSegment(label: 'Opening Carryover', value: totalOldStock.toDouble(), color: Colors.amber.shade800),
                              ],
                            ),
                          ),
                        ],
                      );
              },
            ),
          ),

          const SizedBox(height: 16),

          // 4. Central Warehouse Stock Analytics Section
          DashboardSection(
            title: 'Central Warehouse Stock & Material Inventory Explorer',
            subtitle: 'Actual verified warehouse inward receipts, outward dispatches, and stock balance',
            icon: Icons.inventory_2_outlined,
            child: WarehouseStockAnalyticsSection(
              schemeType: 'NOTEBOOK',
              academicYearId: Provider.of<AcademicYearProvider>(context, listen: false).activeYearId ?? 1,
              academicYearName: _activeAyName,
              targetStockTab: AppTab.notebookStock,
              isActual: true,
            ),
          ),

          const SizedBox(height: 16),

          // 5. Notebook Master Catalog & Distribution Ledger Table Card
          DashboardSection(
            title: 'Notebook Master Catalog & Verified Distribution Ledger',
            subtitle: 'Complete line-item catalog ledger with required vs delivered counts and verified expenditure',
            icon: Icons.table_chart_outlined,
            headerTrailing: ElevatedButton.icon(
              onPressed: () {
                final nav = Provider.of<NavigationProvider>(context, listen: false);
                nav.setTab(AppTab.notebookDistribution);
              },
              icon: const Icon(Icons.table_chart_outlined, size: 14),
              label: const Text('Open Full Registry'),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.teal.shade800, foregroundColor: Colors.white),
            ),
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
                          DataColumn(label: Text('Code')),
                          DataColumn(label: Text('Notebook Title')),
                          DataColumn(label: Text('Class Level')),
                          DataColumn(label: Text('Type')),
                          DataColumn(label: Text('Pages / Ruling')),
                          DataColumn(label: Text('Target Required'), numeric: true),
                          DataColumn(label: Text('Distributed'), numeric: true),
                          DataColumn(label: Text('Actual Cost (₹)'), numeric: true),
                          DataColumn(label: Text('Fulfillment %'), numeric: true),
                        ],
                        rows: _items.map((it) {
                          final distMatch = _dists.where((d) => d.notebookItemId == it.id);
                          final distQty = distMatch.fold(0, (sum, d) => sum + d.distributedQuantity);
                          final targetQty = distMatch.fold(0, (sum, d) => sum + d.targetQuantity);
                          final cost = distMatch.fold(0.0, (sum, d) => sum + d.totalActualExpenditure);
                          final pct = targetQty > 0 ? ((distQty / targetQty) * 100).clamp(0.0, 100.0) : 0.0;

                          return DataRow(
                            cells: [
                              DataCell(
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.teal.shade50,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: Colors.teal.shade200),
                                  ),
                                  child: Text(it.code, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.teal.shade900)),
                                ),
                              ),
                              DataCell(Text(it.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                              DataCell(Text(it.displayClassName)),
                              DataCell(Text(it.type)),
                              DataCell(Text('${it.pageCount} pgs (${it.rulingType})')),
                              DataCell(Text(DashboardFormatters.formatNumber(targetQty), style: const TextStyle(fontWeight: FontWeight.bold))),
                              DataCell(Text(DashboardFormatters.formatNumber(distQty), style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.successGreen))),
                              DataCell(Text(DashboardFormatters.formatCurrency(cost))),
                              DataCell(
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: pct >= 100 ? Colors.green.shade50 : Colors.amber.shade50,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '${pct.toStringAsFixed(1)}%',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: pct >= 100 ? Colors.green.shade900 : Colors.amber.shade900,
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
        ],
      ],
    );
  }
}
