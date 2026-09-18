import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_theme.dart';
import '../../../providers/academic_year_provider.dart';
import '../../../providers/navigation_provider.dart';
import '../../../repositories/actual_uniform_repository.dart';
import '../../../repositories/uniform_repository.dart';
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

class ActualUniformDashboardScreen extends StatefulWidget {
  const ActualUniformDashboardScreen({super.key});

  @override
  State<ActualUniformDashboardScreen> createState() =>
      _ActualUniformDashboardScreenState();
}

class _ActualUniformDashboardScreenState
    extends State<ActualUniformDashboardScreen> {
  final ActualUniformRepository _actRepo = ActualUniformRepository();
  final UniformRepository _estRepo = UniformRepository();

  bool _isLoading = true;
  String _activeAyName = '';
  List<UniformItemModel> _items = [];
  List<ActualUniformDistributionModel> _dists = [];

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    setState(() => _isLoading = true);
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;

    if (ayId != null) {
      _activeAyName = ayProvider.activeYearName;
      final items = await _estRepo.getUniformItems();
      final dists = await _actRepo.getActualDistributions(academicYearId: ayId);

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

    int totalTargetSets = 0;
    int totalDistributedSets = 0;
    int totalReceivedSets = 0;
    int totalOldStock = 0;
    double totalClothCost = 0.0;
    double totalStitchingCost = 0.0;

    final Map<String, Map<String, double>> itemGroups = {};

    for (var d in _dists) {
      totalTargetSets += d.targetQty;
      totalDistributedSets += d.distributedQty;
      totalReceivedSets += d.receivedQty;
      totalOldStock += d.oldStock;
      totalClothCost += d.actualClothCost;
      totalStitchingCost += d.actualStitchingCost;

      final name = d.itemName.isNotEmpty ? d.itemName : 'Uniform';
      if (!itemGroups.containsKey(name)) {
        itemGroups[name] = {'target': 0.0, 'dist': 0.0};
      }
      itemGroups[name]!['target'] = (itemGroups[name]!['target'] ?? 0.0) + d.targetQty;
      itemGroups[name]!['dist'] = (itemGroups[name]!['dist'] ?? 0.0) + d.distributedQty;
    }

    final double completionPct = totalTargetSets > 0
        ? ((totalDistributedSets / totalTargetSets) * 100).clamp(0.0, 100.0)
        : 0.0;

    final pendingSets = totalTargetSets > totalDistributedSets
        ? totalTargetSets - totalDistributedSets
        : 0;

    final totalApparelSpend = totalClothCost + totalStitchingCost;

    return DashboardScaffold(
      header: DashboardHeader(
        title: 'Uniforms & Tailoring Actual Analytics Dashboard',
        subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • GOVERNMENT OF PUDUCHERRY',
        contextText: 'Scope: $_activeAyName • Real-World Apparel Distribution, Fabric Procurement & Tailoring (Actual Mode)',
        statusBadgeText: 'ACTUAL VERIFIED MODE',
        statusBadgeColor: Colors.tealAccent,
        accentBarColor: Colors.teal,
        leadingIcon: const Icon(Icons.verified_outlined, color: Colors.white, size: 24),
        actions: [
          PrintShareStatisticsButton(
            onGetPayload: () {
              return StatisticsPrintPayload(
                title: 'Uniforms & Tailoring Actual Analytics Report (Verified Mode)',
                subtitle: 'Directorate of School Education, Puducherry',
                academicYearName: _activeAyName,
                modeName: 'Actual Verified Distribution Ledger',
                kpis: [
                  StatisticMetricItem(
                    label: 'Target Sets Demand',
                    value: DashboardFormatters.formatNumber(totalTargetSets),
                    subtitle: 'Nominal Rolls',
                  ),
                  StatisticMetricItem(
                    label: 'Distributed to Students',
                    value: DashboardFormatters.formatNumber(totalDistributedSets),
                    subtitle: '${completionPct.toStringAsFixed(1)}% Completed',
                  ),
                  StatisticMetricItem(
                    label: 'Actual Cloth Spend',
                    value: DashboardFormatters.formatCurrency(totalClothCost),
                    subtitle: 'Fabric Procurement',
                  ),
                  StatisticMetricItem(
                    label: 'Actual Stitching Spend',
                    value: DashboardFormatters.formatCurrency(totalStitchingCost),
                    subtitle: 'Tailoring Society Invoices',
                  ),
                ],
                tableHeaders: const ['Item Code', 'Item Name', 'Unit', 'Target Sets', 'Distributed Sets', 'Cloth Cost (₹)', 'Stitching Cost (₹)'],
                tableRows: _items.map((item) {
                  final distMatch = _dists.where((d) => d.uniformItemId == item.id);
                  final distQty = distMatch.fold(0, (sum, d) => sum + d.distributedQty);
                  final targetQty = distMatch.fold(0, (sum, d) => sum + d.targetQty);
                  final cloth = distMatch.fold(0.0, (sum, d) => sum + d.actualClothCost);
                  final stitch = distMatch.fold(0.0, (sum, d) => sum + d.actualStitchingCost);

                  return [
                    item.code,
                    item.name,
                    item.unit,
                    DashboardFormatters.formatNumber(targetQty),
                    DashboardFormatters.formatNumber(distQty),
                    DashboardFormatters.formatCurrency(cloth),
                    DashboardFormatters.formatCurrency(stitch),
                  ];
                }).toList(),
                grandTotalRow: [
                  'CONSOLIDATED ACTUAL OUTLAY',
                  '-',
                  '-',
                  DashboardFormatters.formatNumber(totalTargetSets),
                  DashboardFormatters.formatNumber(totalDistributedSets),
                  DashboardFormatters.formatCurrency(totalClothCost),
                  DashboardFormatters.formatCurrency(totalStitchingCost),
                ],
                notes: 'Verified actual distribution ledger for academic session $_activeAyName.',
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
        bottomChild: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text('ACTUAL VERIFIED MODE', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 12),
            Text('Academic Session: $_activeAyName', style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
      filterBar: DashboardFilterBar(
        filters: const [],
        onRefresh: _loadSummary,
        activeFiltersSummary: {
          'Mode': 'Actual Verified',
          'Session': _activeAyName,
        },
      ),
      children: [
        CompactWorkflowStrip(
          schemeName: 'Uniforms Actual',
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
              label: 'Actual Analytics',
              icon: Icons.analytics_outlined,
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (_dists.isEmpty)
          const DashboardEmptyState(
            type: EmptyStateType.zeroDispatches,
            customTitle: 'No Actual Uniform Records',
            customMessage: 'No actual verified distribution entries have been recorded yet for this session.',
          )
        else ...[
          // 1. Uniform Actual Performance Card
          ProcurementPerformanceCard(
            title: 'Actual Uniform Sets Fulfillment & Stock Status',
            subtitle: 'Verified target sets demand vs school opening stocks, delivered sets, and pending balance',
            requiredDemand: totalTargetSets.toDouble(),
            availableStock: totalOldStock.toDouble(),
            dispatchedUnits: totalDistributedSets.toDouble(),
            pendingUnits: pendingSets.toDouble(),
            unit: 'Sets',
            fulfillmentPercent: completionPct,
            decisionMessage: 'Fulfillment is at ${completionPct.toStringAsFixed(1)}% (${DashboardFormatters.formatNumber(totalDistributedSets)} sets delivered). ${pendingSets > 0 ? "Pending balance: ${DashboardFormatters.formatNumber(pendingSets)} sets." : "All verified schools supplied."}',
            accentColor: Colors.teal,
          ),

          const SizedBox(height: 14),

          // 2. Categorized KPI Grids
          DashboardSection(
            title: 'Verified Distribution & Outlay Key Indicators',
            subtitle: 'Real-world fulfillment progress and actual verified financial expenditure',
            icon: Icons.check_circle_outline,
            child: Column(
              children: [
                KpiGrid(
                  cards: [
                    KpiCard(
                      title: 'VERIFIED DEMAND',
                      value: DashboardFormatters.formatNumber(totalTargetSets),
                      secondaryValue: '${_items.length} Standardized Apparel Designs',
                      badgeText: _activeAyName,
                      badgeColor: Colors.teal,
                      subtitle: 'School registered demand',
                      icon: Icons.assignment_outlined,
                      accentColor: Colors.teal,
                    ),
                    KpiCard(
                      title: 'ACTUAL DISTRIBUTED',
                      value: DashboardFormatters.formatNumber(totalDistributedSets),
                      secondaryValue: 'Pending: ${DashboardFormatters.formatNumber(pendingSets)} sets',
                      progress: completionPct / 100,
                      progressColor: completionPct >= 100 ? AppTheme.successGreen : AppTheme.accentAmber,
                      subtitle: '${completionPct.toStringAsFixed(1)}% of demand fulfilled',
                      icon: Icons.local_shipping_outlined,
                      accentColor: completionPct >= 100 ? AppTheme.successGreen : AppTheme.accentAmber,
                    ),
                    KpiCard(
                      title: 'ACTUAL CLOTH SPEND',
                      value: DashboardFormatters.formatCurrency(totalClothCost),
                      secondaryValue: 'Mill fabric procurement invoices',
                      subtitle: 'Verified cloth outlay',
                      icon: Icons.texture_outlined,
                      accentColor: Colors.purple,
                    ),
                    KpiCard(
                      title: 'ACTUAL STITCHING SPEND',
                      value: DashboardFormatters.formatCurrency(totalStitchingCost),
                      secondaryValue: 'Tailoring society certified bills',
                      subtitle: 'Verified tailoring charges',
                      icon: Icons.content_cut_outlined,
                      accentColor: Colors.orange.shade800,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                KpiGrid(
                  cards: [
                    KpiCard(
                      title: 'ACTUAL RECEIVED SETS',
                      value: DashboardFormatters.formatNumber(totalReceivedSets),
                      secondaryValue: 'From tailoring societies & mills',
                      subtitle: 'Warehouse inward tally',
                      icon: Icons.inventory_2_outlined,
                      accentColor: Colors.indigo,
                    ),
                    KpiCard(
                      title: 'OLD STOCK CARRYOVER',
                      value: DashboardFormatters.formatNumber(totalOldStock),
                      secondaryValue: 'Opening physical balance',
                      subtitle: 'Carryover from prior session',
                      icon: Icons.history_outlined,
                      accentColor: Colors.amber.shade900,
                    ),
                    KpiCard(
                      title: 'TOTAL APPAREL OUTLAY',
                      value: DashboardFormatters.formatCurrency(totalApparelSpend),
                      secondaryValue: 'Cloth + Tailoring consolidated',
                      badgeText: 'Verified',
                      badgeColor: AppTheme.successGreen,
                      subtitle: 'Total statutory scheme spend',
                      icon: Icons.account_balance_wallet_outlined,
                      accentColor: Colors.teal.shade800,
                    ),
                    KpiCard(
                      title: 'DISTRIBUTION COMPLETION',
                      value: '${completionPct.toStringAsFixed(1)}%',
                      secondaryValue: '${DashboardFormatters.formatNumber(totalDistributedSets)} / ${DashboardFormatters.formatNumber(totalTargetSets)} sets',
                      progress: completionPct / 100,
                      progressColor: completionPct >= 100 ? AppTheme.successGreen : Colors.blue,
                      subtitle: 'Overall fulfillment rate',
                      icon: Icons.trending_up_outlined,
                      accentColor: Colors.blue,
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 3. Visual Charts (2-Column Responsive Layout)
          DashboardSection(
            title: 'Verified Item Demands & Financial Outlay Charts',
            subtitle: 'Item-wise target vs distributed progress and cloth vs tailoring cost shares',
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
                              title: '📊 Uniform Item-Wise Verified Demand & Distribution',
                              subtitle: 'Comparative fulfillment per garment design',
                              chart: DynamicBarChart(
                                title: '📊 Uniform Item-Wise Verified Demand & Distribution Bar Graph',
                                unit: 'sets',
                                height: 250,
                                seriesNames: const ['Target Sets', 'Distributed'],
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
                              title: '🍩 Actual Uniform Financial Spend Breakdown',
                              subtitle: 'Share of fabric procurement vs tailoring charges',
                              chart: DynamicDonutChart(
                                title: '🍩 Actual Uniform Financial Spend Breakdown Donut Chart',
                                centerText: DashboardFormatters.formatCurrency(totalApparelSpend),
                                centerSubtext: 'Total Outlay',
                                height: 250,
                                segments: [
                                  ChartSegment(label: 'Cloth Procurement', value: totalClothCost > 0 ? totalClothCost : 1.0, color: Colors.teal.shade700),
                                  ChartSegment(label: 'Tailoring & Stitching', value: totalStitchingCost > 0 ? totalStitchingCost : 1.0, color: Colors.deepPurple.shade600),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          ChartCard(
                            title: '📊 Uniform Item-Wise Verified Demand & Distribution',
                            chart: DynamicBarChart(
                              title: '📊 Uniform Item-Wise Verified Demand & Distribution',
                              unit: 'sets',
                              height: 240,
                              seriesNames: const ['Target Sets', 'Distributed'],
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
                            title: '🍩 Actual Uniform Financial Spend Breakdown',
                            chart: DynamicDonutChart(
                              title: '🍩 Actual Uniform Financial Spend Breakdown',
                              centerText: DashboardFormatters.formatCurrency(totalApparelSpend),
                              centerSubtext: 'Total Outlay',
                              height: 240,
                              segments: [
                                ChartSegment(label: 'Cloth Procurement', value: totalClothCost > 0 ? totalClothCost : 1.0, color: Colors.teal.shade700),
                                ChartSegment(label: 'Tailoring & Stitching', value: totalStitchingCost > 0 ? totalStitchingCost : 1.0, color: Colors.deepPurple.shade600),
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
            subtitle: 'Actual verified warehouse receipts, outward dispatches, and balance inventory',
            icon: Icons.inventory_2_outlined,
            child: WarehouseStockAnalyticsSection(
              schemeType: 'UNIFORM',
              academicYearId: Provider.of<AcademicYearProvider>(context, listen: false).activeYearId ?? 1,
              academicYearName: _activeAyName,
              targetStockTab: AppTab.uniformStock,
              isActual: true,
            ),
          ),

          const SizedBox(height: 16),

          // 5. Itemized Uniform Master Ledger Table Card
          DashboardSection(
            title: 'Uniform Master Specifications & Actual Distribution Ledger',
            subtitle: 'Complete line-item specification ledger with target vs distributed counts and verified costs',
            icon: Icons.table_chart_outlined,
            headerTrailing: ElevatedButton.icon(
              onPressed: () {
                final nav = Provider.of<NavigationProvider>(context, listen: false);
                nav.setTab(AppTab.uniformDistribution);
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
                          DataColumn(label: Text('Item Name')),
                          DataColumn(label: Text('Unit')),
                          DataColumn(label: Text('Target Sets'), numeric: true),
                          DataColumn(label: Text('Distributed Sets'), numeric: true),
                          DataColumn(label: Text('Cloth Cost (₹)'), numeric: true),
                          DataColumn(label: Text('Stitching Cost (₹)'), numeric: true),
                          DataColumn(label: Text('Fulfillment %'), numeric: true),
                        ],
                        rows: _items.map((item) {
                          final distMatch = _dists.where((d) => d.uniformItemId == item.id);
                          final distQty = distMatch.fold(0, (sum, d) => sum + d.distributedQty);
                          final targetQty = distMatch.fold(0, (sum, d) => sum + d.targetQty);
                          final cloth = distMatch.fold(0.0, (sum, d) => sum + d.actualClothCost);
                          final stitch = distMatch.fold(0.0, (sum, d) => sum + d.actualStitchingCost);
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
                                  child: Text(
                                    item.code,
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.teal.shade900),
                                  ),
                                ),
                              ),
                              DataCell(Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                              DataCell(Text(item.unit)),
                              DataCell(Text(DashboardFormatters.formatNumber(targetQty), style: const TextStyle(fontWeight: FontWeight.bold))),
                              DataCell(Text(DashboardFormatters.formatNumber(distQty), style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.successGreen))),
                              DataCell(Text(DashboardFormatters.formatCurrency(cloth))),
                              DataCell(Text(DashboardFormatters.formatCurrency(stitch))),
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
