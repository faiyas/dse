import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_theme.dart';
import '../../../providers/navigation_provider.dart';
import '../../../repositories/academic_year_repository.dart';
import '../../../repositories/region_repository.dart';
import '../../../repositories/school_repository.dart';
import '../../../repositories/textbook_repository.dart';
import '../../../repositories/zone_repository.dart';
import '../../../database/database_helper.dart';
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
import '../../../widgets/horizontal_table_nav_wrapper.dart';
import '../../../widgets/print_share_statistics_button.dart';
import '../../../widgets/warehouse_stock_analytics_section.dart';

class NcertDashboardScreen extends StatefulWidget {
  const NcertDashboardScreen({super.key});

  @override
  State<NcertDashboardScreen> createState() => _NcertDashboardScreenState();
}

class _NcertDashboardScreenState extends State<NcertDashboardScreen> {
  final TextbookRepository _repo = TextbookRepository();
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
  List<TextbookItemModel> _books = [];
  List<TextbookDistributionModel> _dists = [];
  double _allocatedNcertBudget = 0.0;

  String _catalogClassLevel = 'All Levels';
  String _catalogSearch = '';
  String _selectedRegion = 'All Regions';
  String _selectedZone = 'All Zones';
  String _selectedSchool = 'All Schools';
  String _selectedClass = 'All Classes';
  String _selectedCaste = 'All Castes';
  String _selectedStream = 'All Streams';

  static const List<String> _streamOptions = [
    'All Streams',
    'Class 11',
    'Class 11 (Acc)',
    'Class 12',
    'Class 12 (Acc)',
  ];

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

      final books = await _repo.getTextbooks(
        syllabusFilter: 'NCERT',
        includeCrossSyllabusForNcert: true,
        classFilter: _selectedClass,
      );
      final dists = await _repo.getTextbookDistributions(
        academicYearId: targetAy.id,
        syllabusFilter: 'NCERT',
        includeCrossSyllabusForNcert: true,
        schoolFilter: _selectedSchool,
        classFilter: _selectedClass,
        regionFilter: _selectedRegion,
        zoneFilter: _selectedZone,
      );
      final db = await DatabaseHelper.instance.database;
      final allocs = await db.query(
        'procurement_budget_allocations',
        where: 'academic_year_id = ?',
        whereArgs: [targetAy.id],
      );
      double ncertAlloc = 0.0;
      for (var a in allocs) {
        final val = a['ncert_books_override'] ?? a['ncert_override'];
        if (val != null) {
          ncertAlloc += (val as num).toDouble();
        }
      }

      setState(() {
        _books = books;
        _dists = dists;
        _allocatedNcertBudget = ncertAlloc;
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

    int totalTargetCopies = 0;
    int totalDistributedCopies = 0;
    int ncertDistributedCopies = 0;
    int samacheerLangDistributedCopies = 0;
    double ncertFinancialCost = 0.0;
    double samacheerLangCost = 0.0;

    int totalWarehouseStock = 0;
    double totalWarehouseValue = 0.0;
    final Map<String, Map<String, double>> subjectGroups = {};

    for (var b in _books) {
      if (b.syllabus == 'NCERT') {
        totalWarehouseStock += b.totalStock;
        totalWarehouseValue += (b.totalStock * b.rate);
      }
      final subj = b.subject;
      if (!subjectGroups.containsKey(subj)) {
        subjectGroups[subj] = {'target': 0.0, 'dist': 0.0};
      }
      subjectGroups[subj]!['target'] = (subjectGroups[subj]!['target'] ?? 0.0) + b.totalStock;
    }

    int totalOldStock = 0;

    for (var d in _dists) {
      // Apply stream filter client-side on className
      if (_selectedStream != 'All Streams') {
        final appCls = (d.className ?? '').toLowerCase();
        if (!appCls.contains(_selectedStream.toLowerCase())) continue;
      }

      int targetQty = d.targetQuantity;
      if (_selectedCaste == 'SC') {
        targetQty = d.scBeneficiaries;
      } else if (_selectedCaste == 'OEBC') {
        targetQty = d.oebcBeneficiaries;
      }
      totalTargetCopies += targetQty;
      totalDistributedCopies += d.distributedQuantity;
      totalOldStock += d.oldStock;

      final isSamacheerLang = d.crossSyllabus || d.syllabus.contains('Samacheer');
      if (isSamacheerLang) {
        samacheerLangDistributedCopies += d.distributedQuantity;
        samacheerLangCost += targetQty * d.rate;
      } else {
        ncertDistributedCopies += d.distributedQuantity;
        ncertFinancialCost += targetQty * d.rate;
      }

      final bookMatch = _books.where((b) => b.id == d.textbookId);
      if (bookMatch.isNotEmpty) {
        final subj = bookMatch.first.subject;
        subjectGroups[subj]!['dist'] = (subjectGroups[subj]!['dist'] ?? 0.0) + d.distributedQuantity;
      }
    }

    final pendingCopies = totalTargetCopies > totalDistributedCopies
        ? totalTargetCopies - totalDistributedCopies
        : 0;
    final completionPct = totalTargetCopies > 0
        ? ((totalDistributedCopies / totalTargetCopies) * 100).clamp(0.0, 100.0)
        : 0.0;

    return DashboardScaffold(
      header: DashboardHeader(
        title: 'NCERT Textbooks Scheme Analytics & Procurement Dashboard',
        subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • GOVERNMENT OF PUDUCHERRY',
        contextText: 'Scope: $_activeAyName • $_selectedRegion • $_selectedZone • $_selectedSchool • $_selectedClass',
        statusBadgeText: 'CENTRAL SYLLABUS SCHEME',
        statusBadgeColor: AppTheme.successGreen,
        accentBarColor: Colors.indigo,
        leadingIcon: const Icon(Icons.menu_book_outlined, color: Colors.white, size: 24),
        actions: [
          PrintShareStatisticsButton(
            onGetPayload: () {
              return StatisticsPrintPayload(
                title: 'NCERT Textbooks Scheme Analytics Report',
                subtitle: 'Directorate of School Education, Puducherry',
                academicYearName: _activeAyName,
                modeName: 'NCERT Curriculum Distribution',
                kpis: [
                  StatisticMetricItem(
                    label: 'Total Target Copies',
                    value: DashboardFormatters.formatNumber(totalTargetCopies),
                    subtitle: 'Nominal Rolls Requirement',
                  ),
                  StatisticMetricItem(
                    label: 'Dispatched to Schools',
                    value: DashboardFormatters.formatNumber(totalDistributedCopies),
                    subtitle: '${completionPct.toStringAsFixed(1)}% Completed',
                  ),
                  StatisticMetricItem(
                    label: 'Warehouse Stock',
                    value: DashboardFormatters.formatNumber(totalWarehouseStock),
                    subtitle: 'Value: ${DashboardFormatters.formatCurrency(totalWarehouseValue)}',
                  ),
                  StatisticMetricItem(
                    label: 'NCERT Scheme Budget Outlay',
                    value: DashboardFormatters.formatCurrency(ncertFinancialCost),
                    subtitle: 'Direct NCERT Purchases',
                  ),
                ],
                tableHeaders: const ['Subject / Medium', 'Target Required Copies', 'Distributed Copies', 'Fulfillment %'],
                tableRows: subjectGroups.entries.map((e) {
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
                  'TOTAL NCERT CURRICULUM',
                  DashboardFormatters.formatNumber(totalTargetCopies),
                  DashboardFormatters.formatNumber(totalDistributedCopies),
                  '${completionPct.toStringAsFixed(1)} %',
                ],
                notes: 'Includes cross-syllabus Tamil language tracking for NCERT English-medium schools.',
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
                setState(() {
                  _selectedClass = val;
                  final isHigherSec = val.contains('11') || val.contains('12') || val.contains('Higher Sec');
                  if (!isHigherSec) _selectedStream = 'All Streams';
                });
                _loadSummary();
              }
            },
          ),
          FilterDropdownSpec(
            label: 'Stream',
            value: _selectedStream,
            items: _streamOptions,
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedStream = val);
                // No reload needed — stream filter is applied client-side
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
            _selectedCaste = 'All Castes';
            _selectedStream = 'All Streams';
          });
          _loadSummary();
        },
        activeFiltersSummary: {
          'Session': _activeAyName,
          if (_selectedRegion != 'All Regions') 'Region': _selectedRegion,
          if (_selectedZone != 'All Zones') 'Zone': _selectedZone,
          if (_selectedSchool != 'All Schools') 'School': _selectedSchool,
          if (_selectedClass != 'All Classes') 'Class': _selectedClass,
          if (_selectedStream != 'All Streams') 'Stream': _selectedStream,
          if (_selectedCaste != 'All Castes') 'Caste': _selectedCaste,
        },
      ),
      children: [
        CompactWorkflowStrip(
          schemeName: 'NCERT Curriculum',
          activeIndex: 4,
          steps: [
            WorkflowStepItem(
              label: 'Catalog',
              icon: Icons.menu_book_outlined,
              onTap: () => Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.ncertCatalog),
            ),
            WorkflowStepItem(
              label: 'Textbook Pricing',
              icon: Icons.payments_outlined,
              onTap: () => Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.ncertConfigs),
            ),
            WorkflowStepItem(
              label: 'Warehouse Stock',
              icon: Icons.inventory_2_outlined,
              onTap: () => Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.ncertStock),
            ),
            WorkflowStepItem(
              label: 'Distribution',
              icon: Icons.local_shipping_outlined,
              onTap: () => Provider.of<NavigationProvider>(context, listen: false).setTab(AppTab.ncertDistribution),
            ),
            const WorkflowStepItem(
              label: 'Analytics',
              icon: Icons.analytics_outlined,
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (_books.isEmpty && _dists.isEmpty)
          const DashboardEmptyState(
            type: EmptyStateType.zeroDemand,
            customTitle: 'No NCERT Textbooks Found',
            customMessage: 'No textbook titles or school distributions match the active filter criteria.',
          )
        else ...[
          // 1. NCERT Procurement & Fulfillment Performance Card
          ProcurementPerformanceCard(
            title: 'NCERT Books Procurement & Fulfillment Overview',
            subtitle: 'Gross nominal rolls demand vs school opening stocks, dispatched books, and net balance',
            requiredDemand: totalTargetCopies.toDouble(),
            availableStock: totalOldStock.toDouble(),
            dispatchedUnits: totalDistributedCopies.toDouble(),
            pendingUnits: pendingCopies.toDouble(),
            unit: 'Books',
            fulfillmentPercent: completionPct,
            decisionMessage: 'Fulfillment is at ${completionPct.toStringAsFixed(1)}% (${DashboardFormatters.formatNumber(totalDistributedCopies)} books dispatched). ${pendingCopies > 0 ? "Pending balance: ${DashboardFormatters.formatNumber(pendingCopies)} books." : "All schools fully supplied."}',
            accentColor: Colors.indigo,
            extraMetrics: samacheerLangDistributedCopies > 0
                ? [
                    ProcurementMetricItem(
                      label: 'CROSS-SYLLABUS TAMIL',
                      value: '${DashboardFormatters.formatNumber(samacheerLangDistributedCopies)} Copies',
                      icon: Icons.translate_outlined,
                    ),
                  ]
                : null,
          ),

          const SizedBox(height: 14),

          // 2. Categorized KPI Grids
          DashboardSection(
            title: 'NCERT Textbooks Procurement & Distribution Key Indicators',
            subtitle: 'Catalog volumes, central warehouse stocks, school dispatches, and budget expenditures',
            icon: Icons.auto_stories_outlined,
            child: Column(
              children: [
                KpiGrid(
                  cards: [
                    KpiCard(
                      title: 'CATALOG TITLES',
                      value: '${_books.length} Books',
                      secondaryValue: 'Standardized NCERT syllabus',
                      badgeText: _activeAyName,
                      badgeColor: Colors.indigo,
                      subtitle: 'Active textbook curriculum',
                      icon: Icons.menu_book_outlined,
                      accentColor: Colors.indigo,
                    ),
                    KpiCard(
                      title: 'DISTRIBUTED TO SCHOOLS',
                      value: DashboardFormatters.formatNumber(totalDistributedCopies),
                      secondaryValue: samacheerLangDistributedCopies > 0
                          ? 'NCERT: ${DashboardFormatters.formatNumber(ncertDistributedCopies)} | Tamil Lang: ${DashboardFormatters.formatNumber(samacheerLangDistributedCopies)}'
                          : 'Dispatched textbook copies',
                      progress: completionPct / 100,
                      progressColor: completionPct >= 100 ? AppTheme.successGreen : AppTheme.accentAmber,
                      subtitle: '${completionPct.toStringAsFixed(1)}% of demand fulfilled',
                      icon: Icons.local_shipping_outlined,
                      accentColor: completionPct >= 100 ? AppTheme.successGreen : AppTheme.accentAmber,
                    ),
                    KpiCard(
                      title: 'WAREHOUSE STOCK RECEIVED',
                      value: DashboardFormatters.formatNumber(totalWarehouseStock),
                      secondaryValue: 'Value: ${DashboardFormatters.formatCurrency(totalWarehouseValue)}',
                      subtitle: 'Central store inward stock',
                      icon: Icons.inventory_2_outlined,
                      accentColor: Colors.teal,
                    ),
                    KpiCard(
                      title: 'NCERT SCHEME RECONCILIATION',
                      value: DashboardFormatters.formatCurrency(ncertFinancialCost),
                      secondaryValue: 'Allocated: ${DashboardFormatters.formatCurrency(_allocatedNcertBudget)}',
                      badgeText: _allocatedNcertBudget <= 0 || ((_allocatedNcertBudget - ncertFinancialCost).abs() < 1)
                          ? 'BALANCED'
                          : ((_allocatedNcertBudget - ncertFinancialCost) > 0 ? '+ SURPLUS' : '- DEFICIT'),
                      badgeColor: _allocatedNcertBudget <= 0 || ((_allocatedNcertBudget - ncertFinancialCost).abs() < 1)
                          ? AppTheme.accentTeal
                          : ((_allocatedNcertBudget - ncertFinancialCost) > 0 ? AppTheme.successGreen : AppTheme.errorRed),
                      subtitle: _allocatedNcertBudget <= 0 || ((_allocatedNcertBudget - ncertFinancialCost).abs() < 1)
                          ? 'Net Balance: ₹ 0.00'
                          : 'Net Balance: ${(_allocatedNcertBudget - ncertFinancialCost) > 0 ? "+" : "-"}${DashboardFormatters.formatCurrency((_allocatedNcertBudget - ncertFinancialCost).abs())}',
                      icon: Icons.account_balance_wallet_outlined,
                      accentColor: Colors.pink,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                KpiGrid(
                  cards: [
                    KpiCard(
                      title: 'LIVE STOCK AVAILABLE',
                      value: DashboardFormatters.formatNumber(totalWarehouseStock - ncertDistributedCopies < 0 ? 0 : totalWarehouseStock - ncertDistributedCopies),
                      secondaryValue: 'Unallocated copies in central store',
                      subtitle: 'Warehouse physical balance',
                      icon: Icons.store_outlined,
                      accentColor: Colors.purple,
                    ),
                    KpiCard(
                      title: 'OLD STOCK (CARRYOVER)',
                      value: DashboardFormatters.formatNumber(totalOldStock),
                      secondaryValue: 'Estimated Value: ${DashboardFormatters.formatCurrency(totalOldStock * 65.0)}',
                      subtitle: 'Opening balance at schools',
                      icon: Icons.history_outlined,
                      accentColor: Colors.amber.shade900,
                    ),
                    KpiCard(
                      title: 'NET PENDING COPIES',
                      value: DashboardFormatters.formatNumber(pendingCopies),
                      badgeText: pendingCopies == 0 ? 'Fully Met' : 'Pending',
                      badgeColor: pendingCopies == 0 ? AppTheme.successGreen : AppTheme.errorRed,
                      subtitle: 'Remaining school demand',
                      icon: Icons.assignment_late_outlined,
                      accentColor: pendingCopies == 0 ? AppTheme.successGreen : AppTheme.errorRed,
                    ),
                    KpiCard(
                      title: 'FULFILLMENT PROGRESS',
                      value: '${completionPct.toStringAsFixed(1)}%',
                      secondaryValue: '${DashboardFormatters.formatNumber(totalDistributedCopies)} / ${DashboardFormatters.formatNumber(totalTargetCopies)} copies',
                      progress: completionPct / 100,
                      progressColor: completionPct >= 100 ? AppTheme.successGreen : Colors.blue,
                      subtitle: 'Overall distribution rate',
                      icon: Icons.trending_up_outlined,
                      accentColor: Colors.blue,
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 3. Visual Charts Workspace (2-Column Responsive Layout)
          DashboardSection(
            title: 'Subject-Wise Requirements & Stock Inventory Analytics',
            subtitle: 'Dispatched copies per academic subject and warehouse stock proportions',
            icon: Icons.bar_chart_outlined,
            headerTrailing: MultiGraphPageExportButton(
              pageTitle: 'NCERT Textbooks Analytics',
              academicYearName: _activeAyName,
              getAvailableGraphs: () {
                return [
                  StatisticsPrintPayload(
                    title: '📊 NCERT Subject-Wise Book Demand & Distribution',
                    subtitle: 'Directorate of School Education, Puducherry',
                    academicYearName: _activeAyName,
                    modeName: 'NCERT Subject Demand Statistics',
                    tableHeaders: const ['Subject / Medium', 'Target Required Copies', 'Distributed Copies'],
                    tableRows: subjectGroups.entries.map((e) {
                      return [
                        e.key,
                        DashboardFormatters.formatNumber(e.value['target']?.toInt() ?? 0),
                        DashboardFormatters.formatNumber(e.value['dist']?.toInt() ?? 0),
                      ];
                    }).toList(),
                  ),
                  StatisticsPrintPayload(
                    title: '🍩 NCERT Warehouse & Distribution Stock Inventory',
                    subtitle: 'Directorate of School Education, Puducherry',
                    academicYearName: _activeAyName,
                    modeName: 'NCERT Warehouse Stock Analytics',
                    kpis: [
                      StatisticMetricItem(
                        label: 'Total Received Stock',
                        value: DashboardFormatters.formatNumber(totalWarehouseStock),
                      ),
                      StatisticMetricItem(
                        label: 'Distributed Copies',
                        value: DashboardFormatters.formatNumber(totalDistributedCopies),
                      ),
                    ],
                    tableHeaders: const ['Inventory Stream', 'Copies Quantity', 'Share'],
                    tableRows: [
                      ['Distributed to Schools', DashboardFormatters.formatNumber(totalDistributedCopies), '${totalWarehouseStock > 0 ? (totalDistributedCopies / totalWarehouseStock * 100).toStringAsFixed(1) : "0"}%'],
                      ['Live Stock Available in Warehouse', DashboardFormatters.formatNumber(totalWarehouseStock > totalDistributedCopies ? totalWarehouseStock - totalDistributedCopies : 0), '${totalWarehouseStock > 0 ? ((totalWarehouseStock - totalDistributedCopies) / totalWarehouseStock * 100).clamp(0, 100).toStringAsFixed(1) : "0"}%'],
                    ],
                  ),
                ];
              },
            ),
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
                              title: '📊 NCERT Subject-Wise Book Demand & Distribution',
                              subtitle: 'Subject-wise required vs dispatched copies',
                              chart: DynamicBarChart(
                                title: '📊 NCERT Subject-Wise Book Demand & Distribution Bar Graph',
                                unit: 'copies',
                                height: 250,
                                seriesNames: const ['Target Required', 'Distributed'],
                                seriesColors: const [Colors.indigo, AppTheme.successGreen],
                                groups: subjectGroups.entries.map((e) {
                                  return BarGroup(
                                    label: e.key,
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
                              title: '🍩 NCERT Warehouse & Distribution Stock Inventory',
                              subtitle: 'Dispatched copies vs live warehouse balance vs opening stock',
                              chart: DynamicDonutChart(
                                title: '🍩 NCERT Warehouse & Distribution Stock Donut Chart',
                                centerText: DashboardFormatters.formatNumber(totalWarehouseStock),
                                centerSubtext: 'Received Stock',
                                height: 250,
                                segments: [
                                  ChartSegment(label: 'Distributed to Schools', value: totalDistributedCopies > 0 ? totalDistributedCopies.toDouble() : 1.0, color: AppTheme.successGreen),
                                  ChartSegment(label: 'Live Stock Available', value: (totalWarehouseStock - totalDistributedCopies < 0 ? 0 : totalWarehouseStock - totalDistributedCopies).toDouble(), color: Colors.purple.shade600),
                                  ChartSegment(label: 'Old Stock Carryover', value: totalOldStock.toDouble(), color: Colors.amber.shade800),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          ChartCard(
                            title: '📊 NCERT Subject-Wise Book Demand & Distribution',
                            chart: DynamicBarChart(
                              title: '📊 NCERT Subject-Wise Book Demand & Distribution',
                              unit: 'copies',
                              height: 240,
                              seriesNames: const ['Target Required', 'Distributed'],
                              seriesColors: const [Colors.indigo, AppTheme.successGreen],
                              groups: subjectGroups.entries.map((e) {
                                return BarGroup(
                                  label: e.key,
                                  values: [e.value['target'] ?? 0.0, e.value['dist'] ?? 0.0],
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 14),
                          ChartCard(
                            title: '🍩 NCERT Warehouse & Distribution Stock Inventory',
                            chart: DynamicDonutChart(
                              title: '🍩 NCERT Warehouse & Distribution Stock Inventory',
                              centerText: DashboardFormatters.formatNumber(totalWarehouseStock),
                              centerSubtext: 'Received Stock',
                              height: 240,
                              segments: [
                                ChartSegment(label: 'Distributed', value: totalDistributedCopies > 0 ? totalDistributedCopies.toDouble() : 1.0, color: AppTheme.successGreen),
                                ChartSegment(label: 'Live Stock', value: (totalWarehouseStock - totalDistributedCopies < 0 ? 0 : totalWarehouseStock - totalDistributedCopies).toDouble(), color: Colors.purple.shade600),
                                ChartSegment(label: 'Carryover', value: totalOldStock.toDouble(), color: Colors.amber.shade800),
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
            subtitle: 'Live warehouse opening stock, inward receipts, dispatches, and school demand balance',
            icon: Icons.inventory_2_outlined,
            child: WarehouseStockAnalyticsSection(
              schemeType: 'NCERT',
              academicYearId: _selectedAyId ?? 1,
              academicYearName: _activeAyName,
              targetStockTab: AppTab.ncertStock,
              isActual: false,
            ),
          ),

          const SizedBox(height: 16),

          // 5. NCERT Master Catalog Table Card
          DashboardSection(
            title: 'NCERT Textbook Master Catalog & Warehouse Stock Levels',
            subtitle: 'Full curriculum master inventory with class levels, subjects, mediums, and unit prices',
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
                          children: ['All Levels', 'Primary (I-V)', 'Middle (VI-VIII)', 'Secondary (IX-X)', 'Higher Sec (XI-XII)'].map((lvl) {
                            final isSel = _catalogClassLevel == lvl;
                            return ChoiceChip(
                              label: Text(
                                lvl,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                                  color: isSel ? Colors.white : AppTheme.primaryNavy,
                                ),
                              ),
                              selected: isSel,
                              selectedColor: AppTheme.primaryNavy,
                              backgroundColor: Colors.grey.shade100,
                              onSelected: (_) => setState(() => _catalogClassLevel = lvl),
                            );
                          }).toList(),
                        ),
                        const Spacer(),
                        SizedBox(
                          width: 220,
                          height: 38,
                          child: TextField(
                            onChanged: (val) => setState(() => _catalogSearch = val),
                            decoration: InputDecoration(
                              hintText: 'Search textbooks...',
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

                    Builder(
                      builder: (context) {
                        var list = _books;
                        if (_catalogClassLevel == 'Primary (I-V)') {
                          list = list.where((b) {
                            final name = (b.applicableClasses ?? b.className).toLowerCase();
                            return name.contains('class 1') || name.contains('class 2') || name.contains('class 3') || name.contains('class 4') || name.contains('class 5') || (b.classLevelId >= 3 && b.classLevelId <= 7);
                          }).toList();
                        } else if (_catalogClassLevel == 'Middle (VI-VIII)') {
                          list = list.where((b) {
                            final name = (b.applicableClasses ?? b.className).toLowerCase();
                            return name.contains('class 6') || name.contains('class 7') || name.contains('class 8') || (b.classLevelId >= 8 && b.classLevelId <= 10);
                          }).toList();
                        } else if (_catalogClassLevel == 'Secondary (IX-X)') {
                          list = list.where((b) {
                            final name = (b.applicableClasses ?? b.className).toLowerCase();
                            return name.contains('class 9') || name.contains('class 10') || name.contains('ix') || name.contains(' x') || (b.classLevelId >= 11 && b.classLevelId <= 12);
                          }).toList();
                        } else if (_catalogClassLevel == 'Higher Sec (XI-XII)') {
                          list = list.where((b) {
                            final name = (b.applicableClasses ?? b.className).toLowerCase();
                            return name.contains('11') || name.contains('12') || name.contains('xi') || name.contains('xii') || b.isElective || b.classLevelId >= 13;
                          }).toList();
                        }

                        if (_catalogSearch.isNotEmpty) {
                          final q = _catalogSearch.toLowerCase();
                          list = list.where((b) =>
                            b.name.toLowerCase().contains(q) ||
                            b.code.toLowerCase().contains(q) ||
                            b.subject.toLowerCase().contains(q) ||
                            b.medium.toLowerCase().contains(q)
                          ).toList();
                        }

                        final totalStock = list.fold<int>(0, (acc, b) => acc + b.totalStock);
                        final totalValuation = list.fold<double>(0.0, (acc, b) => acc + (b.rate * b.totalStock));

                        return HorizontalTableNavWrapper(
                          title: 'NCERT Master Catalog Inventory',
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(AppTheme.bgSlate),
                            headingTextStyle: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryDarkNavy, fontSize: 12),
                            columns: const [
                              DataColumn(label: Text('Code')),
                              DataColumn(label: Text('Title')),
                              DataColumn(label: Text('Class Level')),
                              DataColumn(label: Text('Subject')),
                              DataColumn(label: Text('Medium')),
                              DataColumn(label: Text('Unit Rate (₹)'), numeric: true),
                              DataColumn(label: Text('Warehouse Stock'), numeric: true),
                              DataColumn(label: Text('Stock Valuation (₹)'), numeric: true),
                            ],
                            rows: [
                              ...list.map((b) {
                                final val = b.rate * b.totalStock;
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
                                        child: Text(b.code, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.indigo.shade900)),
                                      ),
                                    ),
                                    DataCell(Text(b.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                                    DataCell(Text(b.displayClassName)),
                                    DataCell(Text(b.subject)),
                                    DataCell(Text(b.medium)),
                                    DataCell(Text(DashboardFormatters.formatCurrency(b.rate), style: const TextStyle(fontWeight: FontWeight.bold))),
                                    DataCell(Text('${DashboardFormatters.formatNumber(b.totalStock)} copies', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo))),
                                    DataCell(Text(DashboardFormatters.formatCurrency(val), style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.successGreen))),
                                  ],
                                );
                              }),
                              // Grand Total Row
                              DataRow(
                                color: WidgetStateProperty.all(AppTheme.primaryNavy.withValues(alpha: 0.08)),
                                cells: [
                                  const DataCell(Text('TOTAL', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  DataCell(Text('${list.length} Titles', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  const DataCell(Text('—', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  const DataCell(Text('—', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  const DataCell(Text('—', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  const DataCell(Text('—', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  DataCell(Text('${DashboardFormatters.formatNumber(totalStock)} copies', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo))),
                                  DataCell(Text(DashboardFormatters.formatCurrency(totalValuation), style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.successGreen, fontSize: 13))),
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
