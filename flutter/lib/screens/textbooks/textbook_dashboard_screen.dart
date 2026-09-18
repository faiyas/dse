import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../repositories/academic_year_repository.dart';
import '../../services/statistics_print_service.dart';
import '../../services/textbook_calculation_service.dart';
import '../../utils/dashboard_breakpoints.dart';
import '../../utils/dashboard_formatters.dart';
import '../../widgets/dashboard/chart_card.dart';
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
import '../../widgets/print_share_statistics_button.dart';

class TextbookDashboardScreen extends StatefulWidget {
  final String? syllabusFilter; // 'NCERT' or 'Samacheer' or null
  const TextbookDashboardScreen({super.key, this.syllabusFilter});

  @override
  State<TextbookDashboardScreen> createState() =>
      _TextbookDashboardScreenState();
}

class _TextbookDashboardScreenState extends State<TextbookDashboardScreen> {
  final TextbookCalculationService _calcService = TextbookCalculationService();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();

  bool _isLoading = true;
  String _activeAyName = '';
  int? _selectedAyId;
  List<AcademicYear> _ayList = [];
  TextbookMetricsSummary? _metrics;

  String _selectedSyllabus = 'ALL';

  @override
  void initState() {
    super.initState();
    _selectedSyllabus = widget.syllabusFilter ?? 'ALL';
    _loadMetrics();
  }

  Future<void> _loadMetrics() async {
    setState(() => _isLoading = true);
    final ays = await _ayRepo.getAllAcademicYears();
    _ayList = ays;

    AcademicYear? targetAy;
    if (_selectedAyId != null) {
      targetAy = ays.where((a) => a.id == _selectedAyId).firstOrNull;
    }
    targetAy ??= await _ayRepo.getActiveAcademicYear();
    targetAy ??= ays.isNotEmpty ? ays.first : null;

    if (targetAy != null) {
      _selectedAyId = targetAy.id;
      _activeAyName = targetAy.name;
      final m = await _calcService.calculateTextbookSummary(
        academicYearId: targetAy.id,
        syllabusFilter: _selectedSyllabus == 'ALL' ? null : _selectedSyllabus,
      );
      setState(() {
        _metrics = m;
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

    final m = _metrics ??
        TextbookMetricsSummary(
          syllabus: _selectedSyllabus,
          totalTargetQuantity: 0,
          totalOldStock: 0,
          totalDistributedQuantity: 0,
          totalNetProcurementQuantity: 0,
          totalPendingQuantity: 0,
          totalTargetCost: 0.0,
          totalNetProcurementCost: 0.0,
          totalDistributedCost: 0.0,
        );

    final titlePrefix = _selectedSyllabus == 'ALL' ? 'Consolidated Textbooks' : '$_selectedSyllabus Textbooks';
    final completionPct = m.totalTargetQuantity > 0
        ? (((m.totalOldStock + m.totalDistributedQuantity) / m.totalTargetQuantity) * 100).clamp(0.0, 100.0)
        : 0.0;
    final stockSavings = (m.totalTargetCost - m.totalNetProcurementCost) < 0 ? 0.0 : (m.totalTargetCost - m.totalNetProcurementCost);

    return DashboardScaffold(
      header: DashboardHeader(
        title: '$titlePrefix Logistics & Financial Dashboard',
        subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • GOVERNMENT OF PUDUCHERRY',
        contextText: 'Scope: $_activeAyName • Beneficiary Target: SC + OEBC Category Students',
        statusBadgeText: 'CONSOLIDATED TEXTBOOK POOL',
        statusBadgeColor: AppTheme.successGreen,
        accentBarColor: Colors.deepOrangeAccent,
        leadingIcon: const Icon(Icons.menu_book_outlined, color: Colors.white, size: 24),
        actions: [
          PrintShareStatisticsButton(
            onGetPayload: () {
              return StatisticsPrintPayload(
                title: '$titlePrefix Logistics & Financial Report',
                subtitle: 'Directorate of School Education, Puducherry',
                academicYearName: _activeAyName,
                modeName: 'Textbooks Scheme Summary',
                kpis: [
                  StatisticMetricItem(
                    label: 'Gross Target Demand',
                    value: DashboardFormatters.formatNumber(m.totalTargetQuantity),
                    subtitle: 'Nominal Rolls',
                  ),
                  StatisticMetricItem(
                    label: 'Dispatched to Schools',
                    value: DashboardFormatters.formatNumber(m.totalDistributedQuantity),
                    subtitle: '${completionPct.toStringAsFixed(1)}% Fulfilled',
                  ),
                  StatisticMetricItem(
                    label: 'Net Procurement Cost',
                    value: DashboardFormatters.formatCurrency(m.totalNetProcurementCost),
                    subtitle: 'Net New Purchases',
                  ),
                  StatisticMetricItem(
                    label: 'Opening Stock Savings',
                    value: DashboardFormatters.formatCurrency(stockSavings),
                    subtitle: 'From ${DashboardFormatters.formatNumber(m.totalOldStock)} Units Stock',
                  ),
                ],
                tableHeaders: const ['Metric Parameter', 'Quantity (Units)', 'Expenditure Outlay (₹)', 'Fulfillment %'],
                tableRows: [
                  ['Gross Target Demand', DashboardFormatters.formatNumber(m.totalTargetQuantity), DashboardFormatters.formatCurrency(m.totalTargetCost), '100.0%'],
                  ['Opening School Stock', DashboardFormatters.formatNumber(m.totalOldStock), DashboardFormatters.formatCurrency(stockSavings), '${m.totalTargetQuantity > 0 ? (m.totalOldStock / m.totalTargetQuantity * 100).toStringAsFixed(1) : 0}%'],
                  ['Net Needed Requirement', DashboardFormatters.formatNumber(m.totalNetProcurementQuantity), DashboardFormatters.formatCurrency(m.totalNetProcurementCost), '-'],
                  ['Distributed to Schools', DashboardFormatters.formatNumber(m.totalDistributedQuantity), DashboardFormatters.formatCurrency(m.totalDistributedCost), '${m.totalTargetQuantity > 0 ? (m.totalDistributedQuantity / m.totalTargetQuantity * 100).toStringAsFixed(1) : 0}%'],
                ],
                grandTotalRow: [
                  'TOTAL FULFILLED BALANCE',
                  DashboardFormatters.formatNumber(m.totalOldStock + m.totalDistributedQuantity),
                  DashboardFormatters.formatCurrency(m.totalDistributedCost),
                  '${completionPct.toStringAsFixed(1)} %',
                ],
                notes: 'Consolidated textbook statistics for academic year $_activeAyName.',
              );
            },
          ),
          ElevatedButton.icon(
            onPressed: _loadMetrics,
            icon: const Icon(Icons.refresh, size: 14),
            label: const Text('Refresh'),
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
                      _loadMetrics();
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
            label: 'Syllabus',
            value: _selectedSyllabus,
            items: const ['ALL', 'NCERT', 'Samacheer'],
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedSyllabus = val);
                _loadMetrics();
              }
            },
          ),
        ],
        onRefresh: _loadMetrics,
        onClear: () {
          setState(() => _selectedSyllabus = widget.syllabusFilter ?? 'ALL');
          _loadMetrics();
        },
        activeFiltersSummary: {
          'Session': _activeAyName,
          'Syllabus': _selectedSyllabus,
        },
      ),
      children: [
        if (m.totalTargetQuantity == 0)
          const DashboardEmptyState(
            type: EmptyStateType.zeroDemand,
            customTitle: 'No Textbook Requirements Found',
            customMessage: 'No textbook requirements or dispatches match the active filter criteria.',
          )
        else ...[
          // 1. Consolidated Procurement Performance Card
          ProcurementPerformanceCard(
            title: '$titlePrefix Procurement & Stock Coverage Overview',
            subtitle: 'Gross nominal rolls demand vs opening stocks, dispatched books, and net balance',
            requiredDemand: m.totalTargetQuantity.toDouble(),
            availableStock: m.totalOldStock.toDouble(),
            dispatchedUnits: m.totalDistributedQuantity.toDouble(),
            pendingUnits: m.totalPendingQuantity.toDouble(),
            unit: 'Books',
            fulfillmentPercent: completionPct,
            decisionMessage: 'Fulfillment is at ${completionPct.toStringAsFixed(1)}% (${DashboardFormatters.formatNumber(m.totalDistributedQuantity)} books delivered). ${m.totalPendingQuantity > 0 ? "Pending balance: ${DashboardFormatters.formatNumber(m.totalPendingQuantity)} books." : "All schools fully supplied."}',
            accentColor: Colors.deepOrangeAccent,
          ),

          const SizedBox(height: 14),

          // 2. Categorized KPI Grids
          DashboardSection(
            title: '$titlePrefix Physical Logistics & Financial Key Indicators',
            subtitle: 'Gross demand, school opening stocks, net procurement targets, and budget costs',
            icon: Icons.inventory_2_outlined,
            child: Column(
              children: [
                KpiGrid(
                  cards: [
                    KpiCard(
                      title: 'GROSS TARGET REQUIREMENT',
                      value: '${DashboardFormatters.formatNumber(m.totalTargetQuantity)} books',
                      secondaryValue: 'SC + OEBC Target Demand',
                      badgeText: _activeAyName,
                      badgeColor: AppTheme.primaryNavy,
                      subtitle: 'Nominal rolls requirement',
                      icon: Icons.menu_book_outlined,
                      accentColor: AppTheme.primaryNavy,
                    ),
                    KpiCard(
                      title: 'OLD AVAILABLE STOCK',
                      value: '${DashboardFormatters.formatNumber(m.totalOldStock)} books',
                      secondaryValue: 'Stock deducted from target',
                      badgeText: 'Stock Deducted',
                      badgeColor: Colors.amber.shade900,
                      subtitle: 'Opening balance at schools',
                      icon: Icons.inventory_2_outlined,
                      accentColor: Colors.amber.shade900,
                    ),
                    KpiCard(
                      title: 'NET PROCUREMENT DEMAND',
                      value: '${DashboardFormatters.formatNumber(m.totalNetProcurementQuantity)} books',
                      secondaryValue: 'Target - Old Stock Requirement',
                      subtitle: 'Gross demand minus old stock',
                      icon: Icons.shopping_cart_outlined,
                      accentColor: Colors.indigo,
                    ),
                    KpiCard(
                      title: 'PENDING DISPATCH BALANCE',
                      value: '${DashboardFormatters.formatNumber(m.totalPendingQuantity)} books',
                      badgeText: m.totalPendingQuantity == 0 ? 'Completed' : 'Pending',
                      badgeColor: m.totalPendingQuantity == 0 ? AppTheme.successGreen : AppTheme.errorRed,
                      subtitle: 'Remaining undelivered quantity',
                      icon: Icons.hourglass_empty_outlined,
                      accentColor: m.totalPendingQuantity == 0 ? AppTheme.successGreen : AppTheme.errorRed,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                KpiGrid(
                  cards: [
                    KpiCard(
                      title: 'GROSS TARGET BUDGET',
                      value: DashboardFormatters.formatCurrency(m.totalTargetCost),
                      secondaryValue: 'Target quantity financial value',
                      subtitle: 'Full allocation value',
                      icon: Icons.payments_outlined,
                      accentColor: Colors.teal,
                    ),
                    KpiCard(
                      title: 'NET PROCUREMENT COST',
                      value: DashboardFormatters.formatCurrency(m.totalNetProcurementCost),
                      secondaryValue: 'Net new purchase financial value',
                      subtitle: 'State procurement fund',
                      icon: Icons.account_balance_wallet_outlined,
                      accentColor: AppTheme.successGreen,
                    ),
                    KpiCard(
                      title: 'DISTRIBUTED BOOKS VALUE',
                      value: DashboardFormatters.formatCurrency(m.totalDistributedCost),
                      secondaryValue: 'Value of delivered textbooks',
                      subtitle: 'Delivered: ${DashboardFormatters.formatNumber(m.totalDistributedQuantity)} copies',
                      icon: Icons.local_shipping_outlined,
                      accentColor: Colors.purple,
                    ),
                    KpiCard(
                      title: 'ACTIVE SYLLABUS SCHEME',
                      value: titlePrefix,
                      secondaryValue: 'Current catalog filter',
                      badgeText: _selectedSyllabus,
                      badgeColor: Colors.deepOrange,
                      subtitle: 'Active curriculum scope',
                      icon: Icons.category_outlined,
                      accentColor: Colors.deepOrange,
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 3. Visual Charts Workspace (2-Column Responsive Layout)
          DashboardSection(
            title: '$titlePrefix Demand, Stock & Financial Breakdown Charts',
            subtitle: 'Comparative units demand vs distribution and financial spend breakdown',
            icon: Icons.bar_chart_outlined,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= DashboardBreakpoints.desktopMedium;

                final chart1 = ChartCard(
                  title: '📊 Textbook Target Demand, Old Stock & Distribution',
                  subtitle: 'Gross demand vs opening carryover vs dispatched copies',
                  chart: DynamicBarChart(
                    title: '📊 Textbook Target Demand, Old Stock & Distribution Bar Graph',
                    unit: 'units',
                    height: 250,
                    seriesNames: const ['Gross Demand', 'Old Stock', 'Net Demand', 'Distributed'],
                    seriesColors: const [AppTheme.primaryNavy, Colors.amber, Colors.indigo, AppTheme.successGreen],
                    groups: [
                      BarGroup(
                        label: titlePrefix,
                        values: [
                          m.totalTargetQuantity.toDouble(),
                          m.totalOldStock.toDouble(),
                          m.totalNetProcurementQuantity.toDouble(),
                          m.totalDistributedQuantity.toDouble(),
                        ],
                      ),
                    ],
                  ),
                );

                final chart2 = ChartCard(
                  title: '🍩 Textbook Financial Spend & Savings Breakdown',
                  subtitle: 'Dispatched cost vs pending spend vs old stock savings',
                  chart: DynamicDonutChart(
                    title: '🍩 Textbook Financial Spend & Savings Breakdown',
                    centerText: DashboardFormatters.formatCurrency(m.totalNetProcurementCost),
                    centerSubtext: 'Net Purchase Cost',
                    height: 250,
                    segments: [
                      ChartSegment(label: 'Distributed Value', value: m.totalDistributedCost > 0 ? m.totalDistributedCost : 1.0, color: AppTheme.successGreen),
                      ChartSegment(label: 'Pending Purchase', value: (m.totalNetProcurementCost - m.totalDistributedCost) < 0 ? 0.0 : (m.totalNetProcurementCost - m.totalDistributedCost), color: Colors.indigo.shade600),
                      ChartSegment(label: 'Old Stock Savings', value: stockSavings, color: Colors.amber.shade800),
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
        ],
      ],
    );
  }
}
