import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../repositories/region_repository.dart';
import '../../repositories/school_repository.dart';
import '../../repositories/zone_repository.dart';
import '../../database/database_helper.dart';
import '../../services/notebook_calculation_service.dart';
import '../../services/statistics_print_service.dart';
import '../../utils/dashboard_breakpoints.dart';
import '../../utils/dashboard_formatters.dart';
import '../../widgets/dashboard/chart_card.dart';
import '../../widgets/dashboard/compact_workflow_strip.dart';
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

class NotebookDashboardScreen extends StatefulWidget {
  final String? typeFilter; // 'Cursive' or 'Exercise' or null
  const NotebookDashboardScreen({super.key, this.typeFilter});

  @override
  State<NotebookDashboardScreen> createState() =>
      _NotebookDashboardScreenState();
}

class _NotebookDashboardScreenState extends State<NotebookDashboardScreen> {
  final NotebookCalculationService _calcService = NotebookCalculationService();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();
  final RegionRepository _regionRepo = RegionRepository();
  final ZoneRepository _zoneRepo = ZoneRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();

  bool _isLoading = true;
  String _activeAyName = '';
  int? _selectedAyId;
  List<AcademicYear> _ayList = [];
  List<RegionItem> _regions = [];
  List<ZoneItem> _zones = [];
  List<SchoolItem> _schools = [];
  String _activeTypeFilter = 'All'; // 'All', 'Exercise', 'Cursive'
  NotebookMetricsSummary? _metrics;
  NotebookMetricsSummary? _metricsExercise;
  NotebookMetricsSummary? _metricsCursive;
  double _exerciseBudget = 0.0;
  double _cursiveBudget = 0.0;
  double _allocatedNotebookBudget = 0.0;

  String _itemMatrixType = 'All Notebooks';
  String _itemMatrixSearch = '';
  List<Map<String, dynamic>> _itemizedNotebooks = [];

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
    if (widget.typeFilter != null) {
      _activeTypeFilter = widget.typeFilter!;
    }
    _loadMetrics();
  }

  Future<void> _loadMetrics() async {
    setState(() => _isLoading = true);
    try {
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

        final typeToPass = _activeTypeFilter == 'All' ? null : _activeTypeFilter;

        final m = await _calcService.calculateNotebookSummary(
          academicYearId: targetAy.id,
          typeFilter: typeToPass,
          casteFilter: _selectedCaste,
          schoolFilter: _selectedSchool,
          classFilter: _selectedClass,
          regionFilter: _selectedRegion,
          zoneFilter: _selectedZone,
          streamFilter: _selectedStream,
        );

        final mEx = await _calcService.calculateNotebookSummary(
          academicYearId: targetAy.id,
          typeFilter: 'Exercise',
          casteFilter: _selectedCaste,
          schoolFilter: _selectedSchool,
          classFilter: _selectedClass,
          regionFilter: _selectedRegion,
          zoneFilter: _selectedZone,
          streamFilter: _selectedStream,
        );

        final mCur = await _calcService.calculateNotebookSummary(
          academicYearId: targetAy.id,
          typeFilter: 'Cursive',
          casteFilter: _selectedCaste,
          schoolFilter: _selectedSchool,
          classFilter: _selectedClass,
          regionFilter: _selectedRegion,
          zoneFilter: _selectedZone,
          streamFilter: _selectedStream,
        );

        final db = await DatabaseHelper.instance.database;
        final allocs = await db.query(
          'procurement_budget_allocations',
          where: 'academic_year_id = ?',
          whereArgs: [targetAy.id],
        );
        double nbAlloc = 0.0;
        double curAlloc = 0.0;
        for (var a in allocs) {
          if (a['notebook_override'] != null && (a['notebook_override'] as num) > 0) {
            nbAlloc += (a['notebook_override'] as num).toDouble();
          }
          if (a['cursive_notebook_override'] != null && (a['cursive_notebook_override'] as num) > 0) {
            curAlloc += (a['cursive_notebook_override'] as num).toDouble();
          }
        }

        final itemsRes = await db.rawQuery('''
          SELECT ni.id, ni.code, ni.name, ni.type, ni.ruling_type, ni.page_count, ni.rate,
                 cl.name as class_name,
                 COALESCE(SUM(nd.sc_beneficiaries + nd.oebc_beneficiaries), 0) as target_qty,
                 COALESCE(SUM(nd.old_stock), 0) as old_stock_qty,
                 COALESCE(SUM(nd.distributed_quantity), 0) as dist_qty
          FROM notebook_items ni
          JOIN class_levels cl ON ni.class_level_id = cl.id
          LEFT JOIN notebook_distributions nd ON (nd.notebook_item_id = ni.id AND nd.academic_year_id = ?)
          GROUP BY ni.id
          ORDER BY ni.type, cl.display_order, ni.name
        ''', [targetAy.id]);

        if (mounted) {
          setState(() {
            _metrics = m;
            _metricsExercise = mEx;
            _metricsCursive = mCur;
            _exerciseBudget = nbAlloc;
            _cursiveBudget = curAlloc;
            _allocatedNotebookBudget = nbAlloc + curAlloc;
            _itemizedNotebooks = itemsRes;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (e, st) {
      debugPrint('Error loading notebook metrics: $e\n$st');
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

    final m = _metrics ??
        NotebookMetricsSummary(
          notebookType: widget.typeFilter ?? 'All',
          totalTargetQuantity: 0,
          totalOldStock: 0,
          totalDistributedQuantity: 0,
          totalNetProcurementQuantity: 0,
          totalPendingQuantity: 0,
          totalTargetCost: 0.0,
          totalNetProcurementCost: 0.0,
          totalDistributedCost: 0.0,
        );

    final titlePrefix = widget.typeFilter ?? 'All Notebooks';
    final completionPct = m.totalTargetQuantity > 0
        ? (((m.totalOldStock + m.totalDistributedQuantity) / m.totalTargetQuantity) * 100).clamp(0.0, 100.0)
        : 0.0;
    final stockSavings = (m.totalTargetCost - m.totalNetProcurementCost) < 0 ? 0.0 : (m.totalTargetCost - m.totalNetProcurementCost);

    return DashboardScaffold(
      header: DashboardHeader(
        title: '$titlePrefix Procurement & Logistics Dashboard',
        subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • GOVERNMENT OF PUDUCHERRY',
        contextText: 'Scope: $_activeAyName • $_selectedRegion • $_selectedZone • $_selectedSchool • $_selectedClass',
        statusBadgeText: 'STUDENT STATIONERY SCHEME',
        statusBadgeColor: AppTheme.successGreen,
        accentBarColor: Colors.blueAccent,
        leadingIcon: const Icon(Icons.collections_bookmark_outlined, color: Colors.white, size: 24),
        actions: [
          PrintShareStatisticsButton(
            onGetPayload: () {
              return StatisticsPrintPayload(
                title: '$titlePrefix Procurement & Logistics Report',
                subtitle: 'Directorate of School Education, Puducherry',
                academicYearName: _activeAyName,
                modeName: 'Notebooks Scheme Analytics',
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
                notes: 'Notebook multiplier standards and school-level old stock deductions applied for academic year $_activeAyName.',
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
        bottomChild: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.calendar_today, size: 14, color: Colors.white70),
                const SizedBox(width: 8),
                const Text('Session: ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white70)),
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
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Scheme: ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white70)),
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('All Notebooks', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      selected: _activeTypeFilter == 'All',
                      selectedColor: AppTheme.accentCyan,
                      onSelected: (s) {
                        if (s) {
                          setState(() => _activeTypeFilter = 'All');
                          _loadMetrics();
                        }
                      },
                    ),
                    ChoiceChip(
                      label: const Text('📘 Exercise', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      selected: _activeTypeFilter == 'Exercise',
                      selectedColor: AppTheme.accentCyan,
                      onSelected: (s) {
                        if (s) {
                          setState(() => _activeTypeFilter = 'Exercise');
                          _loadMetrics();
                        }
                      },
                    ),
                    ChoiceChip(
                      label: const Text('✍️ Cursive', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      selected: _activeTypeFilter == 'Cursive',
                      selectedColor: AppTheme.accentCyan,
                      onSelected: (s) {
                        if (s) {
                          setState(() => _activeTypeFilter = 'Cursive');
                          _loadMetrics();
                        }
                      },
                    ),
                  ],
                ),
              ],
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
                _loadMetrics();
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
                _loadMetrics();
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
                _loadMetrics();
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
                  // Reset stream when moving away from Higher Sec
                  final isHigherSec = val.contains('11') || val.contains('12') || val.contains('Higher Sec');
                  if (!isHigherSec) _selectedStream = 'All Streams';
                });
                _loadMetrics();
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
                _loadMetrics();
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
                _loadMetrics();
              }
            },
          ),
        ],
        onRefresh: _loadMetrics,
        onClear: () {
          setState(() {
            _selectedRegion = 'All Regions';
            _selectedZone = 'All Zones';
            _selectedSchool = 'All Schools';
            _selectedClass = 'All Classes';
            _selectedCaste = 'All Castes';
            _selectedStream = 'All Streams';
          });
          _loadMetrics();
        },
        activeFiltersSummary: {
          'Session': _activeAyName,
          'Scheme': _activeTypeFilter,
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
          schemeName: 'Notebooks Scheme',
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
              label: 'Analytics',
              icon: Icons.analytics_outlined,
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (m.totalTargetQuantity == 0)
          const DashboardEmptyState(
            type: EmptyStateType.zeroDemand,
            customTitle: 'No Notebook Requirements Found',
            customMessage: 'No student demand or notebook allocations match the active filter criteria.',
          )
        else ...[
          // Separate Scheme Overview Section for Exercise vs Cursive when viewing All
          if (_activeTypeFilter == 'All' && _metricsExercise != null && _metricsCursive != null) ...[
            DashboardSection(
              title: 'Scheme-Wise Logistics (Exercise vs Cursive Writing)',
              subtitle: 'Dedicated physical delivery progress and budget ceiling comparison',
              icon: Icons.splitscreen_outlined,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= DashboardBreakpoints.desktopMedium;
                  final ex = _metricsExercise!;
                  final cur = _metricsCursive!;
                  final exComp = ex.totalTargetQuantity > 0 ? ((ex.totalOldStock + ex.totalDistributedQuantity) / ex.totalTargetQuantity * 100).clamp(0.0, 100.0) : 0.0;
                  final curComp = cur.totalTargetQuantity > 0 ? ((cur.totalOldStock + cur.totalDistributedQuantity) / cur.totalTargetQuantity * 100).clamp(0.0, 100.0) : 0.0;

                  return isWide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: ProcurementPerformanceCard(
                                title: '📘 Exercise Notebooks Scheme',
                                subtitle: 'General syllabus copybooks for Classes 1 to 12 (6 units/student standard)',
                                requiredDemand: ex.totalTargetQuantity.toDouble(),
                                availableStock: ex.totalOldStock.toDouble(),
                                dispatchedUnits: ex.totalDistributedQuantity.toDouble(),
                                pendingUnits: ex.totalPendingQuantity.toDouble(),
                                unit: 'Units',
                                fulfillmentPercent: exComp,
                                decisionMessage: 'Target: ${DashboardFormatters.formatNumber(ex.totalTargetQuantity)} | Dispatched: ${DashboardFormatters.formatNumber(ex.totalDistributedQuantity)} | Budget: ${DashboardFormatters.formatCurrency(_exerciseBudget)}',
                                accentColor: Colors.blueAccent,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: ProcurementPerformanceCard(
                                title: '✍️ Cursive Writing Notebooks Scheme',
                                subtitle: 'English & Regional cursive copybooks for Primary Classes 1 to 5 (2 units/student)',
                                requiredDemand: cur.totalTargetQuantity.toDouble(),
                                availableStock: cur.totalOldStock.toDouble(),
                                dispatchedUnits: cur.totalDistributedQuantity.toDouble(),
                                pendingUnits: cur.totalPendingQuantity.toDouble(),
                                unit: 'Units',
                                fulfillmentPercent: curComp,
                                decisionMessage: 'Target: ${DashboardFormatters.formatNumber(cur.totalTargetQuantity)} | Dispatched: ${DashboardFormatters.formatNumber(cur.totalDistributedQuantity)} | Budget: ${DashboardFormatters.formatCurrency(_cursiveBudget)}',
                                accentColor: Colors.teal,
                              ),
                            ),
                          ],
                        )
                      : Column(
                          children: [
                            ProcurementPerformanceCard(
                              title: '📘 Exercise Notebooks Scheme',
                              subtitle: 'General syllabus copybooks for Classes 1 to 12',
                              requiredDemand: ex.totalTargetQuantity.toDouble(),
                              availableStock: ex.totalOldStock.toDouble(),
                              dispatchedUnits: ex.totalDistributedQuantity.toDouble(),
                              pendingUnits: ex.totalPendingQuantity.toDouble(),
                              unit: 'Units',
                              fulfillmentPercent: exComp,
                              decisionMessage: 'Target: ${DashboardFormatters.formatNumber(ex.totalTargetQuantity)} | Dispatched: ${DashboardFormatters.formatNumber(ex.totalDistributedQuantity)} | Budget: ${DashboardFormatters.formatCurrency(_exerciseBudget)}',
                              accentColor: Colors.blueAccent,
                            ),
                            const SizedBox(height: 12),
                            ProcurementPerformanceCard(
                              title: '✍️ Cursive Writing Notebooks Scheme',
                              subtitle: 'Primary Classes 1 to 5 cursive copybooks',
                              requiredDemand: cur.totalTargetQuantity.toDouble(),
                              availableStock: cur.totalOldStock.toDouble(),
                              dispatchedUnits: cur.totalDistributedQuantity.toDouble(),
                              pendingUnits: cur.totalPendingQuantity.toDouble(),
                              unit: 'Units',
                              fulfillmentPercent: curComp,
                              decisionMessage: 'Target: ${DashboardFormatters.formatNumber(cur.totalTargetQuantity)} | Dispatched: ${DashboardFormatters.formatNumber(cur.totalDistributedQuantity)} | Budget: ${DashboardFormatters.formatCurrency(_cursiveBudget)}',
                              accentColor: Colors.teal,
                            ),
                          ],
                        );
                },
              ),
            ),
            const SizedBox(height: 14),
          ],

          // 1. Notebook Procurement & Fulfillment Performance Card
          ProcurementPerformanceCard(
            title: '${_activeTypeFilter == "All" ? "Consolidated Notebooks" : _activeTypeFilter} Procurement & Stock Coverage Overview',
            subtitle: 'Gross nominal rolls demand vs school opening stocks, dispatched copies, and net balance',
            requiredDemand: m.totalTargetQuantity.toDouble(),
            availableStock: m.totalOldStock.toDouble(),
            dispatchedUnits: m.totalDistributedQuantity.toDouble(),
            pendingUnits: m.totalPendingQuantity.toDouble(),
            unit: 'Notebooks',
            fulfillmentPercent: completionPct,
            decisionMessage: 'Fulfillment is at ${completionPct.toStringAsFixed(1)}% (${DashboardFormatters.formatNumber(m.totalDistributedQuantity)} copies delivered). ${m.totalPendingQuantity > 0 ? "Pending balance: ${DashboardFormatters.formatNumber(m.totalPendingQuantity)} copies." : "All school indents fully supplied."}',
            accentColor: Colors.blueAccent,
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
                      title: 'GROSS TARGET QUANTITY',
                      value: '${DashboardFormatters.formatNumber(m.totalTargetQuantity)} units',
                      secondaryValue: 'SC + OEBC statutory demand',
                      badgeText: _activeAyName,
                      badgeColor: AppTheme.primaryNavy,
                      subtitle: 'Nominal rolls requirement',
                      icon: Icons.book_outlined,
                      accentColor: AppTheme.primaryNavy,
                    ),
                    KpiCard(
                      title: 'OLD AVAILABLE STOCK',
                      value: '${DashboardFormatters.formatNumber(m.totalOldStock)} units',
                      secondaryValue: 'Deducted from fresh demand',
                      badgeText: 'Stock Deducted',
                      badgeColor: Colors.amber.shade900,
                      subtitle: 'Opening balance at schools',
                      icon: Icons.inventory_outlined,
                      accentColor: Colors.amber.shade900,
                    ),
                    KpiCard(
                      title: 'NET PROCUREMENT DEMAND',
                      value: '${DashboardFormatters.formatNumber(m.totalNetProcurementQuantity)} units',
                      secondaryValue: 'Net purchase financial: ${DashboardFormatters.formatCurrency(m.totalNetProcurementCost)}',
                      subtitle: 'Gross demand minus old stock',
                      icon: Icons.add_shopping_cart_outlined,
                      accentColor: Colors.indigo,
                    ),
                    KpiCard(
                      title: 'PENDING DISPATCH BALANCE',
                      value: '${DashboardFormatters.formatNumber(m.totalPendingQuantity)} units',
                      badgeText: m.totalPendingQuantity == 0 ? 'Completed' : 'Pending',
                      badgeColor: m.totalPendingQuantity == 0 ? AppTheme.successGreen : AppTheme.errorRed,
                      subtitle: 'Remaining undelivered copies',
                      icon: Icons.pending_actions_outlined,
                      accentColor: m.totalPendingQuantity == 0 ? AppTheme.successGreen : AppTheme.errorRed,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                KpiGrid(
                  cards: [
                    KpiCard(
                      title: 'NOTEBOOK RECONCILIATION',
                      value: DashboardFormatters.formatCurrency(m.totalTargetCost),
                      secondaryValue: 'Allocated: ${DashboardFormatters.formatCurrency(_allocatedNotebookBudget)}',
                      badgeText: _allocatedNotebookBudget <= 0 || ((_allocatedNotebookBudget - m.totalTargetCost).abs() < 1)
                          ? 'BALANCED'
                          : ((_allocatedNotebookBudget - m.totalTargetCost) > 0 ? '+ SURPLUS' : '- DEFICIT'),
                      badgeColor: _allocatedNotebookBudget <= 0 || ((_allocatedNotebookBudget - m.totalTargetCost).abs() < 1)
                          ? AppTheme.accentTeal
                          : ((_allocatedNotebookBudget - m.totalTargetCost) > 0 ? AppTheme.successGreen : AppTheme.errorRed),
                      subtitle: _allocatedNotebookBudget <= 0 || ((_allocatedNotebookBudget - m.totalTargetCost).abs() < 1)
                          ? 'Net Balance: ₹ 0.00'
                          : 'Net Balance: ${(_allocatedNotebookBudget - m.totalTargetCost) > 0 ? "+" : "-"}${DashboardFormatters.formatCurrency((_allocatedNotebookBudget - m.totalTargetCost).abs())}',
                      icon: Icons.payments_outlined,
                      accentColor: Colors.teal,
                    ),
                    KpiCard(
                      title: 'NET PROCUREMENT COST',
                      value: DashboardFormatters.formatCurrency(m.totalNetProcurementCost),
                      secondaryValue: 'Net new purchase financial value',
                      subtitle: 'State procurement fund',
                      icon: Icons.savings_outlined,
                      accentColor: AppTheme.successGreen,
                    ),
                    KpiCard(
                      title: 'DISTRIBUTED VALUE',
                      value: DashboardFormatters.formatCurrency(m.totalDistributedCost),
                      secondaryValue: 'Delivered: ${DashboardFormatters.formatNumber(m.totalDistributedQuantity)} copies',
                      subtitle: 'Value of delivered copies',
                      icon: Icons.mark_email_read_outlined,
                      accentColor: Colors.purple,
                    ),
                    KpiCard(
                      title: 'NOTEBOOK SCHEME TYPE',
                      value: titlePrefix,
                      secondaryValue: 'Multiplier rules applied',
                      badgeText: titlePrefix,
                      badgeColor: Colors.deepOrange,
                      subtitle: 'Active catalog scope',
                      icon: Icons.edit_note_outlined,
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
            headerTrailing: MultiGraphPageExportButton(
              pageTitle: '$titlePrefix Analytics',
              academicYearName: _activeAyName,
              getAvailableGraphs: () {
                return [
                  StatisticsPrintPayload(
                    title: '📊 $titlePrefix Demand, Stock & Distribution',
                    subtitle: 'Directorate of School Education, Puducherry',
                    academicYearName: _activeAyName,
                    modeName: 'Notebooks Logistics & Fulfillment',
                    tableHeaders: const ['Metric Parameter', 'Quantity (Units)', 'Expenditure Outlay (₹)'],
                    tableRows: [
                      ['Gross Target Demand', DashboardFormatters.formatNumber(m.totalTargetQuantity), DashboardFormatters.formatCurrency(m.totalTargetCost)],
                      ['Opening School Stock', DashboardFormatters.formatNumber(m.totalOldStock), DashboardFormatters.formatCurrency(stockSavings)],
                      ['Net Needed Requirement', DashboardFormatters.formatNumber(m.totalNetProcurementQuantity), DashboardFormatters.formatCurrency(m.totalNetProcurementCost)],
                      ['Distributed to Schools', DashboardFormatters.formatNumber(m.totalDistributedQuantity), DashboardFormatters.formatCurrency(m.totalDistributedCost)],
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
                              title: '📊 Notebook Target Demand, Old Stock & Distribution',
                              subtitle: 'Gross demand vs opening carryover vs dispatched copies',
                              chart: DynamicBarChart(
                                title: '📊 Notebook Target Demand, Old Stock & Distribution Bar Graph',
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
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 5,
                            child: ChartCard(
                              title: '🍩 Notebook Financial Spend & Savings Breakdown',
                              subtitle: 'Dispatched cost vs pending spend vs old stock savings',
                              chart: DynamicDonutChart(
                                title: '🍩 Notebook Financial Spend & Savings Breakdown',
                                centerText: DashboardFormatters.formatCurrency(m.totalNetProcurementCost),
                                centerSubtext: 'Net Purchase Cost',
                                height: 250,
                                segments: [
                                  ChartSegment(label: 'Distributed Value', value: m.totalDistributedCost > 0 ? m.totalDistributedCost : 1.0, color: AppTheme.successGreen),
                                  ChartSegment(label: 'Pending Purchase', value: (m.totalNetProcurementCost - m.totalDistributedCost) < 0 ? 0.0 : (m.totalNetProcurementCost - m.totalDistributedCost), color: Colors.indigo.shade600),
                                  ChartSegment(label: 'Old Stock Savings', value: stockSavings, color: Colors.amber.shade800),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          ChartCard(
                            title: '📊 Notebook Target Demand, Old Stock & Distribution',
                            chart: DynamicBarChart(
                              title: '📊 Notebook Target Demand, Old Stock & Distribution',
                              unit: 'units',
                              height: 240,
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
                          ),
                          const SizedBox(height: 14),
                          ChartCard(
                            title: '🍩 Notebook Financial Spend & Savings Breakdown',
                            chart: DynamicDonutChart(
                              title: '🍩 Notebook Financial Spend & Savings Breakdown',
                              centerText: DashboardFormatters.formatCurrency(m.totalNetProcurementCost),
                              centerSubtext: 'Net Purchase Cost',
                              height: 240,
                              segments: [
                                ChartSegment(label: 'Distributed', value: m.totalDistributedCost > 0 ? m.totalDistributedCost : 1.0, color: AppTheme.successGreen),
                                ChartSegment(label: 'Pending', value: (m.totalNetProcurementCost - m.totalDistributedCost) < 0 ? 0.0 : (m.totalNetProcurementCost - m.totalDistributedCost), color: Colors.indigo.shade600),
                                ChartSegment(label: 'Savings', value: stockSavings, color: Colors.amber.shade800),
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
              schemeType: 'NOTEBOOK',
              academicYearId: _selectedAyId ?? 1,
              academicYearName: _activeAyName,
              targetStockTab: AppTab.notebookStock,
              isActual: false,
            ),
          ),

          const SizedBox(height: 16),

          // 5. Itemized Breakdown Table Card
          DashboardSection(
            title: 'Itemized Notebook Scheme Requirement & Logistics Matrix',
            subtitle: 'Exercise & Cursive Notebooks Demand vs School Opening Stock vs Financial Spend',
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
                          children: ['All Notebooks', '📓 Exercise', '✍️ Cursive'].map((type) {
                            final isSel = _itemMatrixType == type;
                            return ChoiceChip(
                              label: Text(
                                type,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                                  color: isSel ? Colors.white : AppTheme.primaryNavy,
                                ),
                              ),
                              selected: isSel,
                              selectedColor: AppTheme.primaryNavy,
                              backgroundColor: Colors.grey.shade100,
                              onSelected: (_) => setState(() => _itemMatrixType = type),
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
                              hintText: 'Search notebooks...',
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
                        var list = _itemizedNotebooks;
                        if (_itemMatrixType == '📓 Exercise') {
                          list = list.where((i) => (i['type'] as String? ?? '').toLowerCase().contains('exercise')).toList();
                        } else if (_itemMatrixType == '✍️ Cursive') {
                          list = list.where((i) => (i['type'] as String? ?? '').toLowerCase().contains('cursive')).toList();
                        }

                        if (_itemMatrixSearch.isNotEmpty) {
                          final q = _itemMatrixSearch.toLowerCase();
                          list = list.where((i) {
                            final code = (i['code'] as String? ?? '').toLowerCase();
                            final name = (i['name'] as String? ?? '').toLowerCase();
                            final cls = (i['class_name'] as String? ?? '').toLowerCase();
                            final ruling = (i['ruling_type'] as String? ?? '').toLowerCase();
                            return code.contains(q) || name.contains(q) || cls.contains(q) || ruling.contains(q);
                          }).toList();
                        }

                        final totalTarget = list.fold<int>(0, (acc, i) => acc + ((i['target_qty'] as num?)?.toInt() ?? 0));
                        final totalOld = list.fold<int>(0, (acc, i) => acc + ((i['old_stock_qty'] as num?)?.toInt() ?? 0));
                        final totalNet = list.fold<int>(0, (acc, i) {
                          final t = (i['target_qty'] as num?)?.toInt() ?? 0;
                          final o = (i['old_stock_qty'] as num?)?.toInt() ?? 0;
                          return acc + (t > o ? (t - o) : 0);
                        });
                        final totalDist = list.fold<int>(0, (acc, i) => acc + ((i['dist_qty'] as num?)?.toInt() ?? 0));
                        final totalCost = list.fold<double>(0.0, (acc, i) {
                          final t = (i['target_qty'] as num?)?.toInt() ?? 0;
                          final r = (i['rate'] as num?)?.toDouble() ?? 0.0;
                          return acc + (t * r);
                        });

                        return HorizontalTableNavWrapper(
                          title: 'Itemized Notebooks Breakdown Matrix',
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(AppTheme.bgSlate),
                            headingTextStyle: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryDarkNavy, fontSize: 12),
                            columns: const [
                              DataColumn(label: Text('Item Code')),
                              DataColumn(label: Text('Type')),
                              DataColumn(label: Text('Notebook Title & Spec')),
                              DataColumn(label: Text('Class Level')),
                              DataColumn(label: Text('Gross Demand'), numeric: true),
                              DataColumn(label: Text('Old Stock'), numeric: true),
                              DataColumn(label: Text('Net Fresh Req'), numeric: true),
                              DataColumn(label: Text('Dispatched'), numeric: true),
                              DataColumn(label: Text('Rate (₹)'), numeric: true),
                              DataColumn(label: Text('Estimated Cost (₹)'), numeric: true),
                            ],
                            rows: [
                              ...list.map((item) {
                                final code = item['code'] as String? ?? '—';
                                final type = item['type'] as String? ?? 'Exercise';
                                final isCursive = type.toLowerCase().contains('cursive');
                                final name = item['name'] as String? ?? 'Notebook';
                                final pageCount = item['page_count'] ?? 80;
                                final ruling = item['ruling_type'] as String? ?? '';
                                final spec = '$pageCount Pages • $ruling';
                                final cls = item['class_name'] as String? ?? '—';
                                final target = (item['target_qty'] as num?)?.toInt() ?? 0;
                                final oldStock = (item['old_stock_qty'] as num?)?.toInt() ?? 0;
                                final netReq = target > oldStock ? target - oldStock : 0;
                                final dist = (item['dist_qty'] as num?)?.toInt() ?? 0;
                                final rate = (item['rate'] as num?)?.toDouble() ?? 0.0;
                                final cost = target * rate;

                                return DataRow(
                                  cells: [
                                    DataCell(
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: isCursive ? Colors.purple.shade50 : Colors.indigo.shade50,
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: isCursive ? Colors.purple.shade200 : Colors.indigo.shade200),
                                        ),
                                        child: Text(
                                          code,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 11,
                                            color: isCursive ? Colors.purple.shade900 : Colors.indigo.shade900,
                                          ),
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: isCursive ? Colors.purple.shade50 : Colors.blue.shade50,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: isCursive ? Colors.purple.shade300 : Colors.blue.shade300),
                                        ),
                                        child: Text(
                                          isCursive ? '✍️ Cursive' : '📓 Exercise',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: isCursive ? Colors.purple.shade900 : Colors.blue.shade900,
                                          ),
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                          if (ruling.isNotEmpty)
                                            Text(spec, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                                        ],
                                      ),
                                    ),
                                    DataCell(Text(cls)),
                                    DataCell(Text('${DashboardFormatters.formatNumber(target)} copies', style: const TextStyle(fontWeight: FontWeight.bold))),
                                    DataCell(Text('${DashboardFormatters.formatNumber(oldStock)} copies', style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold))),
                                    DataCell(Text('${DashboardFormatters.formatNumber(netReq)} copies', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo))),
                                    DataCell(Text('${DashboardFormatters.formatNumber(dist)} copies', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.successGreen))),
                                    DataCell(Text(DashboardFormatters.formatCurrency(rate))),
                                    DataCell(Text(DashboardFormatters.formatCurrency(cost), style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.successGreen))),
                                  ],
                                );
                              }),
                              // Grand Total Row
                              DataRow(
                                color: WidgetStateProperty.all(AppTheme.primaryNavy.withValues(alpha: 0.08)),
                                cells: [
                                  const DataCell(Text('TOTAL', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  const DataCell(Text('—', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  DataCell(Text('${list.length} Notebook Types', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  const DataCell(Text('All Classes', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  DataCell(Text('${DashboardFormatters.formatNumber(totalTarget)} copies', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
                                  DataCell(Text('${DashboardFormatters.formatNumber(totalOld)} copies', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.amber))),
                                  DataCell(Text('${DashboardFormatters.formatNumber(totalNet)} copies', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo))),
                                  DataCell(Text('${DashboardFormatters.formatNumber(totalDist)} copies', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.successGreen))),
                                  const DataCell(Text('—', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy))),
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
