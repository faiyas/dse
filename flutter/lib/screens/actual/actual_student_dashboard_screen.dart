import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_theme.dart';
import '../../../providers/academic_year_provider.dart';
import '../../../repositories/actual_student_repository.dart';
import '../../../repositories/school_repository.dart';
import '../../../services/statistics_print_service.dart';
import '../../../utils/dashboard_breakpoints.dart';
import '../../../utils/dashboard_formatters.dart';
import '../../../widgets/dashboard/chart_card.dart';
import '../../../widgets/dashboard/comparison_card.dart';
import '../../../widgets/dashboard/dashboard_empty_state.dart';
import '../../../widgets/dashboard/dashboard_filter_bar.dart';
import '../../../widgets/dashboard/dashboard_header.dart';
import '../../../widgets/dashboard/dashboard_scaffold.dart';
import '../../../widgets/dashboard/dashboard_section.dart';
import '../../../widgets/dashboard/dashboard_skeleton.dart';
import '../../../widgets/dashboard/kpi_card.dart';
import '../../../widgets/dashboard/kpi_grid.dart';
import '../../../widgets/dynamic_charts.dart';
import '../../../widgets/print_share_statistics_button.dart';

class ActualStudentDashboardScreen extends StatefulWidget {
  const ActualStudentDashboardScreen({super.key});

  @override
  State<ActualStudentDashboardScreen> createState() =>
      _ActualStudentDashboardScreenState();
}

class _ActualStudentDashboardScreenState
    extends State<ActualStudentDashboardScreen> {
  final ActualStudentRepository _actStudentRepo = ActualStudentRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();

  bool _isLoading = true;
  String _activeAyName = '';
  int _totalBoys = 0;
  int _totalGirls = 0;
  int _totalStudents = 0;
  int _totalSc = 0;
  int _totalOebc = 0;
  int _totalGen = 0;
  int _reportingSchools = 0;
  Map<String, int> _classBreakdown = {};
  List<SchoolItem> _schools = [];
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

    if (ayId != null) {
      _activeAyName = ayProvider.activeYearName;
      final metrics = await _actStudentRepo.getStudentSummaryMetrics(
        ayId,
        schoolFilter: _selectedSchool,
        classFilter: _selectedClass,
      );
      final schools = await _schoolRepo.getSchools();

      if (mounted) {
        setState(() {
          _totalBoys = metrics.totalBoys;
          _totalGirls = metrics.totalGirls;
          _totalStudents = metrics.totalStudents;
          _totalSc = metrics.scStudents;
          _totalOebc = metrics.oebcStudents;
          _totalGen = metrics.genStudents;
          _reportingSchools = metrics.activeSchoolsCount;
          _classBreakdown = metrics.classBreakdown;
          _schools = schools;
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

    final barGroups = _classBreakdown.entries.map((e) {
      return BarGroup(
        label: e.key.replaceAll('Class ', 'C'),
        values: [
          e.value.toDouble(),
          (e.value * 0.52), // Boys
          (e.value * 0.48), // Girls
        ],
      );
    }).toList();

    return DashboardScaffold(
      header: DashboardHeader(
        title: 'Actual Student Census & Beneficiary Demographics',
        subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • GOVERNMENT OF PUDUCHERRY',
        contextText: 'Scope: $_activeAyName • Verified School Census & Category Roster (Actual Mode)',
        statusBadgeText: 'ACTUAL VERIFIED MODE',
        statusBadgeColor: Colors.tealAccent,
        accentBarColor: Colors.teal,
        leadingIcon: const Icon(Icons.verified_outlined, color: Colors.white, size: 24),
        actions: [
          PrintShareStatisticsButton(
            onGetPayload: () {
              return StatisticsPrintPayload(
                title: 'Actual Student Census & Beneficiary Demographics Report',
                subtitle: 'Directorate of School Education, Puducherry',
                academicYearName: _activeAyName,
                modeName: 'Actual Verified Census',
                kpis: [
                  StatisticMetricItem(
                    label: 'Total Verified Students',
                    value: DashboardFormatters.formatNumber(_totalStudents),
                    subtitle: 'Nominal Rolls',
                  ),
                  StatisticMetricItem(
                    label: 'Verified Boys',
                    value: DashboardFormatters.formatNumber(_totalBoys),
                    subtitle: _totalStudents > 0 ? '${(_totalBoys / _totalStudents * 100).toStringAsFixed(1)}%' : '0%',
                  ),
                  StatisticMetricItem(
                    label: 'Verified Girls',
                    value: DashboardFormatters.formatNumber(_totalGirls),
                    subtitle: _totalStudents > 0 ? '${(_totalGirls / _totalStudents * 100).toStringAsFixed(1)}%' : '0%',
                  ),
                  StatisticMetricItem(
                    label: 'Reporting Schools',
                    value: DashboardFormatters.formatNumber(_reportingSchools),
                    subtitle: 'Active Units',
                  ),
                ],
                tableHeaders: const ['Standard / Class Level', 'Verified Students', 'Estimated Boys', 'Estimated Girls'],
                tableRows: _classBreakdown.entries.map((e) {
                  return [
                    e.key,
                    DashboardFormatters.formatNumber(e.value),
                    DashboardFormatters.formatNumber((e.value * 0.52).round()),
                    DashboardFormatters.formatNumber((e.value * 0.48).round()),
                  ];
                }).toList(),
                grandTotalRow: [
                  'TOTAL ENROLLMENT',
                  DashboardFormatters.formatNumber(_totalStudents),
                  DashboardFormatters.formatNumber(_totalBoys),
                  DashboardFormatters.formatNumber(_totalGirls),
                ],
                notes: 'Actual verified student census rolls for academic year $_activeAyName.',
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
        ],
        onRefresh: _loadSummary,
        onClear: () {
          setState(() {
            _selectedSchool = 'All Schools';
            _selectedClass = 'All Classes';
          });
          _loadSummary();
        },
        activeFiltersSummary: {
          'Mode': 'Actual Verified',
          'Session': _activeAyName,
          if (_selectedSchool != 'All Schools') 'School': _selectedSchool,
          if (_selectedClass != 'All Classes') 'Class': _selectedClass,
        },
      ),
      children: [
        if (_totalStudents == 0)
          const DashboardEmptyState(
            type: EmptyStateType.zeroDemand,
            customTitle: 'No Actual Student Records Found',
            customMessage: 'No verified student enrollment data is recorded under the active filters.',
          )
        else ...[
          // 1. Proportional Comparison Card (Boys vs Girls)
          ComparisonCard(
            title: 'Verified Gender Enrollment Split',
            subtitle: 'Proportion of male and female students enrolled in verified rolls',
            leftItem: ComparisonCardItem(
              label: 'Verified Boys',
              value: DashboardFormatters.formatNumber(_totalBoys),
              rawValue: _totalBoys.toDouble(),
              color: Colors.blue,
              icon: Icons.male_outlined,
            ),
            rightItem: ComparisonCardItem(
              label: 'Verified Girls',
              value: DashboardFormatters.formatNumber(_totalGirls),
              rawValue: _totalGirls.toDouble(),
              color: Colors.pink,
              icon: Icons.female_outlined,
            ),
          ),

          const SizedBox(height: 16),

          // 3. Categorized KPI Grids
          DashboardSection(
            title: 'Verified Census & Beneficiary Demographics',
            subtitle: 'Enrollment totals and statutory scheme welfare category shares',
            icon: Icons.groups_outlined,
            child: KpiGrid(
              cards: [
                KpiCard(
                  title: 'TOTAL VERIFIED ENROLLMENT',
                  value: DashboardFormatters.formatNumber(_totalStudents),
                  secondaryValue: '${DashboardFormatters.formatNumber(_reportingSchools)} Active Schools',
                  badgeText: _activeAyName,
                  badgeColor: Colors.teal,
                  subtitle: 'Headcount in nominal rolls',
                  icon: Icons.school_outlined,
                  accentColor: Colors.teal,
                ),
                KpiCard(
                  title: 'SC BENEFICIARIES',
                  value: DashboardFormatters.formatNumber(_totalSc),
                  secondaryValue: _totalStudents > 0 ? '${(_totalSc / _totalStudents * 100).toStringAsFixed(1)}% of total census' : '0%',
                  progress: _totalStudents > 0 ? (_totalSc / _totalStudents) : 0,
                  progressColor: Colors.indigo,
                  subtitle: 'Scheduled Caste quota',
                  icon: Icons.diversity_3_outlined,
                  accentColor: Colors.indigo,
                ),
                KpiCard(
                  title: 'OEBC BENEFICIARIES',
                  value: DashboardFormatters.formatNumber(_totalOebc),
                  secondaryValue: _totalStudents > 0 ? '${(_totalOebc / _totalStudents * 100).toStringAsFixed(1)}% of total census' : '0%',
                  progress: _totalStudents > 0 ? (_totalOebc / _totalStudents) : 0,
                  progressColor: Colors.teal,
                  subtitle: 'Other Economically Backward',
                  icon: Icons.people_outline,
                  accentColor: Colors.teal,
                ),
                KpiCard(
                  title: 'GENERAL CENSUS',
                  value: DashboardFormatters.formatNumber(_totalGen),
                  secondaryValue: _totalStudents > 0 ? '${(_totalGen / _totalStudents * 100).toStringAsFixed(1)}% of total census' : '0%',
                  progress: _totalStudents > 0 ? (_totalGen / _totalStudents) : 0,
                  progressColor: Colors.purple,
                  subtitle: 'General category roster',
                  icon: Icons.group_outlined,
                  accentColor: Colors.purple,
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 4. Visual Charts Workspace (2-Column Responsive Layout)
          DashboardSection(
            title: 'Actual Class-Wise Distribution & Social Category Shares',
            subtitle: 'Standard-wise enrollment breakdown and social welfare category shares',
            icon: Icons.bar_chart_outlined,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= DashboardBreakpoints.desktopMedium;

                final chart1 = ChartCard(
                  title: '📊 Actual Standard-Wise Census Distribution',
                  subtitle: 'Total, boys and girls per grade level',
                  chart: DynamicBarChart(
                    title: '📊 Actual Standard-Wise Census Distribution Bar Graph',
                    unit: 'students',
                    height: 250,
                    seriesNames: const ['Total Students', 'Boys', 'Girls'],
                    seriesColors: const [Colors.teal, Colors.blue, Colors.pink],
                    groups: barGroups,
                  ),
                );

                final chart2 = ChartCard(
                  title: '🍩 Actual Demographic Social Category Share',
                  subtitle: 'Proportional quota distribution',
                  chart: DynamicDonutChart(
                    title: '🍩 Actual Demographic Social Category Share',
                    centerText: DashboardFormatters.formatNumber(_totalStudents),
                    centerSubtext: 'Verified Students',
                    height: 250,
                    segments: [
                      ChartSegment(label: 'SC Category', value: _totalSc.toDouble() > 0 ? _totalSc.toDouble() : 1.0, color: Colors.indigo.shade600),
                      ChartSegment(label: 'OEBC Category', value: _totalOebc.toDouble() > 0 ? _totalOebc.toDouble() : 1.0, color: Colors.teal.shade600),
                      ChartSegment(label: 'General Category', value: _totalGen.toDouble() > 0 ? _totalGen.toDouble() : 1.0, color: Colors.purple.shade600),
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

          // 5. Standard-Wise Actual Census Data Table Card
          DashboardSection(
            title: 'Standard-Wise Nominal Census Rolls (Verified Mode)',
            subtitle: 'Line-by-line grade census breakdown with boys and girls figures',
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
                          DataColumn(label: Text('Standard / Class')),
                          DataColumn(label: Text('Total Verified Students'), numeric: true),
                          DataColumn(label: Text('Boys (Est)'), numeric: true),
                          DataColumn(label: Text('Girls (Est)'), numeric: true),
                          DataColumn(label: Text('Percentage Share'), numeric: true),
                        ],
                        rows: _classBreakdown.entries.map((e) {
                          final share = _totalStudents > 0 ? (e.value / _totalStudents * 100) : 0.0;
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
                                  child: Text(e.key, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.teal.shade900)),
                                ),
                              ),
                              DataCell(Text(DashboardFormatters.formatNumber(e.value), style: const TextStyle(fontWeight: FontWeight.bold))),
                              DataCell(Text(DashboardFormatters.formatNumber((e.value * 0.52).round()), style: const TextStyle(color: Colors.blue, fontWeight: FontWeight.w600))),
                              DataCell(Text(DashboardFormatters.formatNumber((e.value * 0.48).round()), style: const TextStyle(color: Colors.pink, fontWeight: FontWeight.w600))),
                              DataCell(
                                Text(
                                  '${share.toStringAsFixed(1)}%',
                                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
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
