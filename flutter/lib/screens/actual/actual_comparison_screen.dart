import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_snackbar.dart';
import '../../core/app_theme.dart';
import '../../providers/academic_year_provider.dart';
import '../../repositories/region_repository.dart';
import '../../repositories/school_repository.dart';
import '../../repositories/zone_repository.dart';
import '../../services/actual_report_service.dart';
import '../../services/comparison_service.dart';
import '../../services/excel_service.dart';
import '../../services/statistics_print_service.dart';
import '../../utils/dashboard_formatters.dart';
import '../../widgets/dashboard/dashboard_empty_state.dart';
import '../../widgets/dashboard/dashboard_filter_bar.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/dashboard/dashboard_scaffold.dart';
import '../../widgets/dashboard/dashboard_section.dart';
import '../../widgets/dashboard/dashboard_skeleton.dart';
import '../../widgets/dashboard/kpi_card.dart';
import '../../widgets/dashboard/kpi_grid.dart';
import '../../widgets/print_share_statistics_button.dart';

class ActualComparisonScreen extends StatefulWidget {
  final String? initialCategory;

  const ActualComparisonScreen({
    super.key,
    this.initialCategory,
  });

  @override
  State<ActualComparisonScreen> createState() => _ActualComparisonScreenState();
}

class _ActualComparisonScreenState extends State<ActualComparisonScreen> {
  final ComparisonService _comparisonService = ComparisonService();
  final ActualReportService _reportService = ActualReportService();
  final RegionRepository _regionRepo = RegionRepository();
  final ZoneRepository _zoneRepo = ZoneRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();

  ComparisonReportData? _reportData;
  late String _selectedCategory;
  bool _isLoading = true;
  bool _isExporting = false;
  int? _currentAyId;

  // Cascading Filters
  List<RegionItem> _regions = [];
  List<ZoneItem> _zones = [];
  List<SchoolItem> _schools = [];

  String _selectedRegion = 'All Regions';
  String _selectedZone = 'All Zones';
  String _selectedSchool = 'All Schools';
  String _selectedClass = 'All Classes';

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
    _selectedCategory = widget.initialCategory ?? 'ALL';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ayProvider = Provider.of<AcademicYearProvider>(context);
    if (_currentAyId != ayProvider.activeYearId) {
      _currentAyId = ayProvider.activeYearId;
      _loadComparisonData();
    }
  }

  @override
  void didUpdateWidget(ActualComparisonScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialCategory != widget.initialCategory && widget.initialCategory != null) {
      setState(() {
        _selectedCategory = widget.initialCategory!;
      });
    }
  }

  Future<void> _loadComparisonData() async {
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
        final rep = await _comparisonService.getComparisonData(
          ayId,
          ayProvider.activeYearName,
          schoolFilter: _selectedSchool != 'All Schools' ? _selectedSchool : null,
          classFilter: _selectedClass != 'All Classes' ? _selectedClass : null,
          regionFilter: _selectedRegion != 'All Regions' ? _selectedRegion : null,
          zoneFilter: _selectedZone != 'All Zones' ? _selectedZone : null,
        );

        if (mounted) {
          setState(() {
            _reportData = rep;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (e) {
      debugPrint('Error loading comparison data: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<ComparisonRowItem> get _filteredRows {
    if (_reportData == null) return [];
    if (_selectedCategory == 'ALL') return _reportData!.rows;
    return _reportData!.rows.where((it) {
      final cat = it.category.toUpperCase();
      final sel = _selectedCategory.toUpperCase();
      return cat.contains(sel) || sel.contains(cat);
    }).toList();
  }

  Future<void> _exportBudgetReport() async {
    if (_reportData == null) return;
    setState(() => _isExporting = true);
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    try {
      final path = await _reportService.exportComparisonExcel(
        academicYearId: _reportData!.academicYearId,
        academicYearName: _reportData!.academicYearName,
        schoolFilter: _selectedSchool != 'All Schools' ? _selectedSchool : null,
        classFilter: _selectedClass != 'All Classes' ? _selectedClass : null,
        regionFilter: _selectedRegion != 'All Regions' ? _selectedRegion : null,
        zoneFilter: _selectedZone != 'All Zones' ? _selectedZone : null,
      );
      if (mounted && path.isNotEmpty) {
        AppSnackBar.showFileSaved(
          context,
          title: 'Estimation vs Actual Excel exported:',
          filePath: path,
        );
      }
    } catch (e) {
      if (mounted) {
        scaffoldMessenger.showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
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

    final rep = _reportData;
    final summary = rep?.summary ?? {};
    final estStudents = (summary['est_students'] as num? ?? 0).toInt();
    final actStudents = (summary['act_students'] as num? ?? 0).toInt();
    final studentVar = (summary['student_variance'] as num? ?? 0).toInt();

    final estBudget = (summary['est_budget'] as num? ?? 0.0).toDouble();
    final actBudget = (summary['act_budget'] as num? ?? 0.0).toDouble();
    final budgetVar = (summary['budget_variance'] as num? ?? 0.0).toDouble();

    final actExp = (summary['act_expenditure'] as num? ?? 0.0).toDouble();
    final actClosingStock = (summary['act_closing_stock'] as num? ?? 0).toInt();

    final filtered = _filteredRows;

    return DashboardScaffold(
      header: DashboardHeader(
        title: 'Estimated Demand vs Actual Audit & Variance Analytics',
        subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • GOVERNMENT OF PUDUCHERRY',
        contextText: 'Scope: $activeAyName • State Procurement Variance & Financial Reconciliation',
        statusBadgeText: 'AUDIT & VARIANCE RECONCILIATION',
        statusBadgeColor: Colors.amberAccent,
        accentBarColor: Colors.amber.shade700,
        leadingIcon: const Icon(Icons.compare_arrows_rounded, color: Colors.white, size: 24),
        actions: [
          PrintShareStatisticsButton(
            onGetPayload: () {
              return StatisticsPrintPayload(
                title: 'Estimated Demand vs Actual Audit & Variance Report',
                subtitle: 'Directorate of School Education, Puducherry',
                academicYearName: activeAyName,
                modeName: 'Estimate vs Actual Variance Audit',
                kpis: [
                  StatisticMetricItem(
                    label: 'Estimated Students',
                    value: DashboardFormatters.formatNumber(estStudents),
                    subtitle: 'Baseline Projection',
                  ),
                  StatisticMetricItem(
                    label: 'Actual Students',
                    value: DashboardFormatters.formatNumber(actStudents),
                    subtitle: 'Variance: ${studentVar > 0 ? "+" : ""}${DashboardFormatters.formatNumber(studentVar)}',
                  ),
                  StatisticMetricItem(
                    label: 'Sanctioned Budget',
                    value: DashboardFormatters.formatCurrency(estBudget),
                    subtitle: 'Allocated Fund',
                  ),
                  StatisticMetricItem(
                    label: 'Actual Expenditure',
                    value: DashboardFormatters.formatCurrency(actExp),
                    subtitle: 'Closing Stock: ${DashboardFormatters.formatNumber(actClosingStock)} Units',
                  ),
                ],
                tableHeaders: const ['Category', 'Parameter Field', 'Unit', 'Estimated Value', 'Actual Value', 'Variance', 'Variance %'],
                tableRows: filtered.map((r) {
                  return [
                    r.category,
                    r.fieldName,
                    r.unit.isEmpty ? '-' : r.unit,
                    r.unit == '₹' ? DashboardFormatters.formatCurrency(r.estimatedValue.toDouble()) : DashboardFormatters.formatNumber(r.estimatedValue.toInt()),
                    r.unit == '₹' ? DashboardFormatters.formatCurrency(r.actualValue.toDouble()) : DashboardFormatters.formatNumber(r.actualValue.toInt()),
                    r.unit == '₹'
                        ? '${r.variance > 0 ? "+" : ""}${DashboardFormatters.formatCurrency(r.variance.toDouble())}'
                        : '${r.variance > 0 ? "+" : ""}${DashboardFormatters.formatNumber(r.variance.toInt())}',
                    '${r.variancePercentage.toStringAsFixed(1)}%',
                  ];
                }).toList(),
                notes: 'Consolidated Estimate vs Actual audit and physical variance report for academic year $activeAyName.',
              );
            },
          ),
          ElevatedButton.icon(
            onPressed: _isExporting ? null : _exportBudgetReport,
            icon: const Icon(Icons.table_view_outlined, size: 14),
            label: const Text('Export Excel'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.successGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
          ElevatedButton.icon(
            onPressed: _loadComparisonData,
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
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text('ESTIMATE VS ACTUAL AUDIT', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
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
                _loadComparisonData();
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
                _loadComparisonData();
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
                _loadComparisonData();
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
                _loadComparisonData();
              }
            },
          ),
        ],
        onRefresh: _loadComparisonData,
        onClear: () {
          setState(() {
            _selectedRegion = 'All Regions';
            _selectedZone = 'All Zones';
            _selectedSchool = 'All Schools';
            _selectedClass = 'All Classes';
          });
          _loadComparisonData();
        },
        activeFiltersSummary: {
          'Session': activeAyName,
          if (_selectedRegion != 'All Regions') 'Region': _selectedRegion,
          if (_selectedZone != 'All Zones') 'Zone': _selectedZone,
          if (_selectedSchool != 'All Schools') 'School': _selectedSchool,
          if (_selectedClass != 'All Classes') 'Class': _selectedClass,
        },
      ),
      children: [
        // 1. Categorized KPI Grids
        DashboardSection(
          title: 'Estimated vs Actual Variance Key Indicators',
          subtitle: 'Baseline projections compared directly with certified actual operational delivery',
          icon: Icons.analytics_outlined,
          child: KpiGrid(
            cards: [
              KpiCard(
                title: 'STUDENT DEMAND VARIANCE',
                value: '${studentVar >= 0 ? "+" : ""}${DashboardFormatters.formatNumber(studentVar)}',
                secondaryValue: 'Est: ${DashboardFormatters.formatNumber(estStudents)} | Act: ${DashboardFormatters.formatNumber(actStudents)}',
                badgeText: studentVar == 0 ? 'Match' : (studentVar > 0 ? '+ Increase' : '- Decrease'),
                badgeColor: studentVar == 0 ? AppTheme.successGreen : (studentVar > 0 ? Colors.indigo : Colors.orange),
                subtitle: 'Nominal headcount variance',
                icon: Icons.people_outline,
                accentColor: Colors.teal,
              ),
              KpiCard(
                title: 'SANCTIONED BUDGET',
                value: DashboardFormatters.formatCurrency(estBudget),
                secondaryValue: 'Actual: ${DashboardFormatters.formatCurrency(actBudget)} | Var: ${budgetVar >= 0 ? "+" : ""}${DashboardFormatters.formatCurrency(budgetVar)}',
                subtitle: 'Original financial projection',
                icon: Icons.account_balance_wallet_outlined,
                accentColor: Colors.indigo,
              ),
              KpiCard(
                title: 'ACTUAL EXPENDITURE',
                value: DashboardFormatters.formatCurrency(actExp),
                secondaryValue: actExp <= estBudget
                    ? 'Savings: ${DashboardFormatters.formatCurrency(estBudget - actExp)}'
                    : 'Overrun: ${DashboardFormatters.formatCurrency(actExp - estBudget)}',
                badgeText: actExp <= estBudget ? 'Within Budget' : 'Exceeded',
                badgeColor: actExp <= estBudget ? AppTheme.successGreen : AppTheme.errorRed,
                subtitle: 'Certified Disbursed Spend',
                icon: Icons.payments_outlined,
                accentColor: actExp <= estBudget ? AppTheme.successGreen : AppTheme.errorRed,
              ),
              KpiCard(
                title: 'PHYSICAL CLOSING STOCK',
                value: DashboardFormatters.formatNumber(actClosingStock),
                secondaryValue: 'Eligible for Carry-Forward',
                subtitle: 'Physical inventory balance',
                icon: Icons.inventory_2_outlined,
                accentColor: Colors.deepPurple,
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 3. Scheme Category Filter Chips
        DashboardSection(
          title: 'Filter Variance Ledger by Scheme Category',
          subtitle: 'Select specific statutory component to isolate estimates vs actuals',
          icon: Icons.category_outlined,
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: AppTheme.borderLight, width: 1),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildCategoryChip('ALL', 'All Schemes (${rep?.rows.length ?? 0})'),
                  _buildCategoryChip('NCERT', 'NCERT Books'),
                  _buildCategoryChip('SAMACHEER', 'Samacheer Books'),
                  _buildCategoryChip('UNIFORM', 'Uniforms & Tailoring'),
                  _buildCategoryChip('NOTEBOOK', 'Notebooks'),
                  _buildCategoryChip('STOCK', 'Inventory Stock'),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 16),

        // 4. Line-Item Comparison & Variance Ledger Table Card
        DashboardSection(
          title: 'Line-Item Estimated vs Actual Variance Ledger',
          subtitle: 'Item-level comparison across quantities, units, and certified costs',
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
                  if (filtered.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: DashboardEmptyState(
                        type: EmptyStateType.zeroDemand,
                        customTitle: 'No Matching Comparison Records',
                        customMessage: 'No variance records found under the active category filter.',
                      ),
                    )
                  else
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowColor: WidgetStateProperty.all(AppTheme.bgSlate),
                        headingTextStyle: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryDarkNavy, fontSize: 12),
                        columns: const [
                          DataColumn(label: Text('Category')),
                          DataColumn(label: Text('Parameter Field')),
                          DataColumn(label: Text('Unit')),
                          DataColumn(label: Text('Estimated Value'), numeric: true),
                          DataColumn(label: Text('Actual Value'), numeric: true),
                          DataColumn(label: Text('Variance'), numeric: true),
                          DataColumn(label: Text('Variance %'), numeric: true),
                          DataColumn(label: Text('Status')),
                        ],
                        rows: filtered.map((r) {
                          final isMoney = r.unit == '₹';
                          final isOver = r.variance > 0;
                          final isMatch = r.variance == 0;

                          String estText = isMoney
                              ? DashboardFormatters.formatCurrency(r.estimatedValue.toDouble())
                              : DashboardFormatters.formatNumber(r.estimatedValue.toInt());

                          String actText = isMoney
                              ? DashboardFormatters.formatCurrency(r.actualValue.toDouble())
                              : DashboardFormatters.formatNumber(r.actualValue.toInt());

                          String varText = isMoney
                              ? '${isOver ? "+" : ""}${DashboardFormatters.formatCurrency(r.variance.toDouble())}'
                              : '${isOver ? "+" : ""}${DashboardFormatters.formatNumber(r.variance.toInt())}';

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
                                  child: Text(r.category, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.teal.shade900)),
                                ),
                              ),
                              DataCell(Text(r.fieldName, style: const TextStyle(fontWeight: FontWeight.w600))),
                              DataCell(Text(r.unit.isEmpty ? '-' : r.unit)),
                              DataCell(Text(estText)),
                              DataCell(Text(actText, style: const TextStyle(fontWeight: FontWeight.bold))),
                              DataCell(
                                Text(
                                  varText,
                                  style: TextStyle(
                                    color: isOver ? (isMoney ? AppTheme.errorRed : Colors.indigo) : (isMatch ? Colors.black87 : AppTheme.successGreen),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '${r.variancePercentage.toStringAsFixed(1)}%',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: isMatch ? Colors.grey.shade700 : (isOver ? Colors.orange.shade800 : AppTheme.successGreen),
                                  ),
                                ),
                              ),
                              DataCell(
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isMatch ? Colors.grey.shade100 : (isOver ? Colors.amber.shade50 : Colors.green.shade50),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    isMatch ? 'MATCH' : (isOver ? 'VARIANCE (+)' : 'SAVINGS (-)'),
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: isMatch ? Colors.grey.shade800 : (isOver ? Colors.amber.shade900 : Colors.green.shade800),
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
    );
  }

  Widget _buildCategoryChip(String code, String label) {
    final isSelected = _selectedCategory == code;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isSelected ? Colors.white : AppTheme.textMain)),
      selected: isSelected,
      selectedColor: AppTheme.primaryNavy,
      backgroundColor: Colors.white,
      side: BorderSide(color: isSelected ? AppTheme.primaryNavy : AppTheme.borderLight),
      onSelected: (sel) {
        if (sel) {
          setState(() => _selectedCategory = code);
        }
      },
    );
  }
}
