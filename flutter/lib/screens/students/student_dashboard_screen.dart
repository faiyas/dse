import 'package:flutter/material.dart';
import '../../core/app_snackbar.dart';
import '../../core/app_theme.dart';
import '../../repositories/academic_year_repository.dart';
import '../../repositories/region_repository.dart';
import '../../repositories/school_repository.dart';
import '../../repositories/student_repository.dart';
import '../../repositories/zone_repository.dart';
import '../../services/statistics_print_service.dart';
import '../../services/excel_service.dart';
import '../../services/report_service.dart';
import '../../utils/dashboard_breakpoints.dart';
import '../../utils/dashboard_formatters.dart';
import '../../widgets/dashboard/chart_card.dart';
import '../../widgets/dashboard/comparison_card.dart';
import '../../widgets/dashboard/dashboard_empty_state.dart';
import '../../widgets/dashboard/dashboard_filter_bar.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/dashboard/dashboard_scaffold.dart';
import '../../widgets/dashboard/dashboard_section.dart';
import '../../widgets/dashboard/dashboard_skeleton.dart';
import '../../widgets/dashboard/kpi_card.dart';
import '../../widgets/dashboard/kpi_grid.dart';
import '../../widgets/dynamic_charts.dart';
import '../../widgets/print_share_statistics_button.dart';

class StudentDashboardScreen extends StatefulWidget {
  const StudentDashboardScreen({super.key});

  @override
  State<StudentDashboardScreen> createState() => _StudentDashboardScreenState();
}

class _StudentDashboardScreenState extends State<StudentDashboardScreen> {
  final StudentRepository _studentRepo = StudentRepository();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();
  final RegionRepository _regionRepo = RegionRepository();
  final ZoneRepository _zoneRepo = ZoneRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();
  final ExcelService _excelService = ExcelService();

  bool _isLoading = true;
  bool _isExporting = false;
  int? _activeAyId;
  String _activeAyName = '';
  StudentSummaryMetrics? _metrics;

  List<AcademicYear> _ayList = [];
  List<RegionItem> _regions = [];
  List<ZoneItem> _zones = [];
  List<SchoolItem> _schools = [];

  String _selectedRegion = 'All Regions';
  String _selectedZone = 'All Zones';
  String _selectedSchool = 'All Schools';
  String _selectedClass = 'All Classes';
  String _selectedMgmtType = 'All Management Types';
  String _selectedGender = 'All Genders';
  String _selectedCaste = 'All Castes';
  String _selectedScheme = 'All Schemes';

  final List<String> _schemeOptions = const [
    'All Schemes',
    'Uniform Scheme',
    'NCERT Textbooks',
    'Samacheer Kalvi Textbooks',
    'Shoes Scheme',
    'School Bags Scheme',
    'Exercise Notebooks',
    'Cursive Writing Notebooks',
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
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    final ays = await _ayRepo.getAllAcademicYears();
    final rList = await _regionRepo.getRegions();
    final zList = await _zoneRepo.getZones();
    final sList = await _schoolRepo.getSchools();

    if (ays.isNotEmpty) {
      final activeAy = ays.firstWhere((a) => a.isActive, orElse: () => ays.first);
      _activeAyId = activeAy.id;
      _activeAyName = activeAy.name;
    }

    _ayList = ays;
    _regions = rList;
    _zones = zList;
    _schools = sList;

    await _fetchMetrics();
  }

  Future<void> _fetchMetrics() async {
    if (_activeAyId == null) return;
    setState(() => _isLoading = true);
    final m = await _studentRepo.getOverallSummaryMetrics(
      _activeAyId!,
      regionFilter: _selectedRegion,
      zoneFilter: _selectedZone,
      schoolFilter: _selectedSchool,
      classFilter: _selectedClass,
      managementTypeFilter: _selectedMgmtType,
      genderFilter: _selectedGender,
      casteFilter: _selectedCaste,
      schemeFilter: _selectedScheme,
    );
    setState(() {
      _metrics = m;
      _isLoading = false;
    });
  }

  Future<void> _exportCensusExcel() async {
    if (_activeAyId == null) return;
    setState(() => _isExporting = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Generating Student Census Excel statement...'),
        duration: Duration(seconds: 2),
      ),
    );

    try {
      final path = await _excelService.generateStudentDemographicCensusExcel(
        academicYearId: _activeAyId!,
        academicYearName: _activeAyName,
        selectedClass: _selectedClass,
        selectedRegion: _selectedRegion,
        selectedZone: _selectedZone,
        selectedSchool: _selectedSchool,
        selectedMgmtType: _selectedMgmtType,
        selectedGender: _selectedGender,
        selectedCaste: _selectedCaste,
        selectedScheme: _selectedScheme,
      );

      if (mounted && path.isNotEmpty) {
        AppSnackBar.showFileSaved(
          context,
          title: 'Student Census statement exported successfully:',
          filePath: path,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to export Excel: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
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
        StudentSummaryMetrics(
          totalBoys: 0,
          totalGirls: 0,
          totalStudents: 0,
          scStudents: 0,
          oebcStudents: 0,
          genStudents: 0,
          activeSchoolsCount: 0,
          classBreakdown: {},
          zoneBreakdown: {},
          regionBreakdown: {},
        );

    String topClassName = 'N/A';
    int topClassCount = 0;
    m.classBreakdown.forEach((cls, cnt) {
      if (cnt > topClassCount) {
        topClassCount = cnt;
        topClassName = cls;
      }
    });

    return DashboardScaffold(
      header: DashboardHeader(
        title: 'Student Census & Demographic Analytics',
        subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • GOVERNMENT OF PUDUCHERRY',
        contextText: 'Scope: $_activeAyName • $_selectedRegion • $_selectedZone • $_selectedSchool • $_selectedClass${_selectedScheme != 'All Schemes' ? ' • Scheme: $_selectedScheme' : ''}',
        statusBadgeText: 'STATE CENSUS NOMINAL ROLLS',
        statusBadgeColor: AppTheme.successGreen,
        accentBarColor: Colors.purple.shade700,
        leadingIcon: const Icon(Icons.groups_outlined, color: Colors.white, size: 24),
        actions: [
          PrintShareStatisticsButton(
            onGetPayload: () {
              return StatisticsPrintPayload(
                title: 'Student Census & Demographic Analytics Report',
                subtitle: 'Directorate of School Education, Puducherry',
                academicYearName: _activeAyName,
                modeName: 'Student Population Census',
                kpis: [
                  StatisticMetricItem(
                    label: 'Total Students',
                    value: DashboardFormatters.formatNumber(m.totalStudents),
                    subtitle: 'Boys: ${DashboardFormatters.formatNumber(m.totalBoys)} | Girls: ${DashboardFormatters.formatNumber(m.totalGirls)}',
                  ),
                  StatisticMetricItem(
                    label: 'SC Category Beneficiaries',
                    value: DashboardFormatters.formatNumber(m.scStudents),
                    subtitle: '${m.totalStudents > 0 ? (m.scStudents / m.totalStudents * 100).toStringAsFixed(1) : 0}% of Total',
                  ),
                  StatisticMetricItem(
                    label: 'OEBC Beneficiaries',
                    value: DashboardFormatters.formatNumber(m.oebcStudents),
                    subtitle: '${m.totalStudents > 0 ? (m.oebcStudents / m.totalStudents * 100).toStringAsFixed(1) : 0}% of Total',
                  ),
                  StatisticMetricItem(
                    label: 'Active Schools Covered',
                    value: DashboardFormatters.formatNumber(m.activeSchoolsCount),
                    subtitle: 'Institutions',
                  ),
                ],
                tableHeaders: const ['Class Level', 'Enrolled Students', 'Boys', 'Girls', 'Population Share %'],
                tableRows: m.classBreakdown.entries.map((entry) {
                  final share = m.totalStudents > 0 ? (entry.value / m.totalStudents * 100).toStringAsFixed(1) : '0';
                  return [
                    entry.key,
                    DashboardFormatters.formatNumber(entry.value),
                    '-',
                    '-',
                    '$share %',
                  ];
                }).toList(),
                grandTotalRow: [
                  'TOTAL STUDENT POPULATION',
                  DashboardFormatters.formatNumber(m.totalStudents),
                  DashboardFormatters.formatNumber(m.totalBoys),
                  DashboardFormatters.formatNumber(m.totalGirls),
                  '100.0 %',
                ],
                notes: 'Student counts compiled from school-level nominal rolls for academic session $_activeAyName.',
              );
            },
          ),
          ElevatedButton.icon(
            onPressed: _isExporting ? null : _exportCensusExcel,
            icon: _isExporting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.file_download_outlined, size: 16),
            label: Text(_isExporting ? 'Exporting...' : 'Export Excel'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.successGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
          ElevatedButton.icon(
            onPressed: _fetchMetrics,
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
                child: DropdownButton<String>(
                  dropdownColor: AppTheme.primaryDarkNavy,
                  value: _activeAyName,
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                  items: _ayList.map((ay) {
                    return DropdownMenuItem<String>(
                      value: ay.name,
                      child: Text('📅 ${ay.name}'),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      final ay = _ayList.firstWhere((a) => a.name == val);
                      setState(() {
                        _activeAyId = ay.id;
                        _activeAyName = ay.name;
                      });
                      _fetchMetrics();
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
                _fetchMetrics();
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
                _fetchMetrics();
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
                _fetchMetrics();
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
                _fetchMetrics();
              }
            },
          ),
          FilterDropdownSpec(
            label: 'Management',
            value: _selectedMgmtType == 'Govt Aided' || _selectedMgmtType == 'Private' ? 'Government-Aided' : _selectedMgmtType,
            items: const ['All Management Types', 'Government', 'Government-Aided'],
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedMgmtType = val);
                _fetchMetrics();
              }
            },
          ),
          FilterDropdownSpec(
            label: 'Gender',
            value: _selectedGender,
            items: const ['All Genders', 'Boys', 'Girls'],
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedGender = val);
                _fetchMetrics();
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
                _fetchMetrics();
              }
            },
          ),
          FilterDropdownSpec(
            label: 'Scheme',
            value: _selectedScheme,
            items: _schemeOptions,
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedScheme = val);
                _fetchMetrics();
              }
            },
          ),
        ],
        onRefresh: _fetchMetrics,
        onClear: () {
          setState(() {
            _selectedRegion = 'All Regions';
            _selectedZone = 'All Zones';
            _selectedSchool = 'All Schools';
            _selectedClass = 'All Classes';
            _selectedMgmtType = 'All Management Types';
            _selectedGender = 'All Genders';
            _selectedCaste = 'All Castes';
            _selectedScheme = 'All Schemes';
          });
          _fetchMetrics();
        },
        activeFiltersSummary: {
          'Session': _activeAyName,
          if (_selectedRegion != 'All Regions') 'Region': _selectedRegion,
          if (_selectedZone != 'All Zones') 'Zone': _selectedZone,
          if (_selectedSchool != 'All Schools') 'School': _selectedSchool,
          if (_selectedClass != 'All Classes') 'Class': _selectedClass,
          if (_selectedScheme != 'All Schemes') 'Scheme': _selectedScheme,
          if (_selectedMgmtType != 'All Management Types') 'Management': _selectedMgmtType,
          if (_selectedGender != 'All Genders') 'Gender': _selectedGender,
          if (_selectedCaste != 'All Castes') 'Caste': _selectedCaste,
        },
      ),
      children: [
        if (m.totalStudents == 0)
          const DashboardEmptyState(
            type: EmptyStateType.noData,
            customTitle: 'No Students Found',
            customMessage: 'No student records match the active filter criteria for this session.',
          )
        else ...[
          // 1. Proportional Gender Comparison Card + Key Demographic Indicators
          LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= DashboardBreakpoints.desktopMedium;
              final compCard = ComparisonCard(
                title: 'Gender Distribution Ratio',
                subtitle: 'Comparative enrollment breakdown between Boys and Girls',
                leftItem: ComparisonCardItem(
                  label: 'Boys',
                  value: DashboardFormatters.formatNumber(m.totalBoys),
                  rawValue: m.totalBoys,
                  color: Colors.blue,
                  icon: Icons.boy_outlined,
                ),
                rightItem: ComparisonCardItem(
                  label: 'Girls',
                  value: DashboardFormatters.formatNumber(m.totalGirls),
                  rawValue: m.totalGirls,
                  color: Colors.pink,
                  icon: Icons.girl_outlined,
                ),
              );

              final kpiRow = KpiGrid(
                cards: [
                  KpiCard(
                    title: 'TOTAL ENROLLED',
                    value: DashboardFormatters.formatNumber(m.totalStudents),
                    secondaryValue: 'Across ${m.activeSchoolsCount} schools',
                    badgeText: _activeAyName,
                    badgeColor: AppTheme.primaryNavy,
                    subtitle: 'State student population',
                    icon: Icons.groups_outlined,
                    accentColor: AppTheme.primaryNavy,
                  ),
                  KpiCard(
                    title: 'SC BENEFICIARIES',
                    value: DashboardFormatters.formatNumber(m.scStudents),
                    secondaryValue: '${m.totalStudents > 0 ? (m.scStudents / m.totalStudents * 100).toStringAsFixed(1) : 0}% of student census',
                    progress: m.totalStudents > 0 ? (m.scStudents / m.totalStudents) : 0.0,
                    progressColor: Colors.amber.shade800,
                    subtitle: 'Scheduled Caste Scheme',
                    icon: Icons.person_pin_outlined,
                    accentColor: Colors.amber.shade900,
                  ),
                  KpiCard(
                    title: 'OEBC BENEFICIARIES',
                    value: DashboardFormatters.formatNumber(m.oebcStudents),
                    secondaryValue: '${m.totalStudents > 0 ? (m.oebcStudents / m.totalStudents * 100).toStringAsFixed(1) : 0}% of student census',
                    progress: m.totalStudents > 0 ? (m.oebcStudents / m.totalStudents) : 0.0,
                    progressColor: Colors.teal,
                    subtitle: 'Backward Class Scheme',
                    icon: Icons.people_outline,
                    accentColor: Colors.teal,
                  ),
                  KpiCard(
                    title: 'ACTIVE INSTITUTIONS',
                    value: DashboardFormatters.formatNumber(m.activeSchoolsCount),
                    secondaryValue: 'Beneficiary school units',
                    badgeText: _selectedRegion,
                    badgeColor: AppTheme.accentAmber,
                    subtitle: 'Government & Aided',
                    icon: Icons.school_outlined,
                    accentColor: AppTheme.accentAmber,
                  ),
                ],
              );

              if (isDesktop) {
                return Column(
                  children: [
                    compCard,
                    const SizedBox(height: 14),
                    kpiRow,
                  ],
                );
              } else {
                return Column(
                  children: [
                    compCard,
                    const SizedBox(height: 14),
                    kpiRow,
                  ],
                );
              }
            },
          ),

          const SizedBox(height: 20),

          // 3. Visual Charts (2-Column Responsive Layout)
          DashboardSection(
            title: 'Demographic Distributions & Enrollment Curves',
            subtitle: 'Gender shares, caste matrix, and class-wise population distribution',
            icon: Icons.pie_chart_outline,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= DashboardBreakpoints.desktopMedium;

                return Column(
                  children: [
                    if (isWide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: ChartCard(
                              title: '🍩 Gender Demographic Share',
                              subtitle: 'Proportionate ratio between Boys and Girls',
                              chart: DynamicDonutChart(
                                title: '🍩 Gender Demographics Breakdown',
                                centerText: DashboardFormatters.formatNumber(m.totalStudents),
                                centerSubtext: 'Total Students',
                                height: 230,
                                segments: [
                                  ChartSegment(label: 'Boys', value: m.totalBoys.toDouble(), color: Colors.blue.shade600),
                                  ChartSegment(label: 'Girls', value: m.totalGirls.toDouble(), color: Colors.pink.shade500),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: ChartCard(
                              title: '🏷️ Caste Category Distribution',
                              subtitle: 'Statutory beneficiary distribution for SC, OEBC, and General',
                              chart: DynamicDonutChart(
                                title: '🏷️ Caste Category Distribution',
                                centerText: DashboardFormatters.formatNumber(m.totalStudents),
                                centerSubtext: 'Total Census',
                                height: 230,
                                segments: [
                                  ChartSegment(label: 'SC (Scheduled Caste)', value: m.scStudents.toDouble(), color: Colors.amber.shade800),
                                  ChartSegment(label: 'OEBC (Backward Class)', value: m.oebcStudents.toDouble(), color: Colors.teal.shade700),
                                  ChartSegment(label: 'General / Other', value: m.genStudents.toDouble(), color: Colors.indigo.shade600),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Column(
                        children: [
                          ChartCard(
                            title: '🍩 Gender Demographic Share',
                            chart: DynamicDonutChart(
                              title: '🍩 Gender Demographics Breakdown',
                              centerText: DashboardFormatters.formatNumber(m.totalStudents),
                              centerSubtext: 'Total Students',
                              height: 230,
                              segments: [
                                ChartSegment(label: 'Boys', value: m.totalBoys.toDouble(), color: Colors.blue.shade600),
                                ChartSegment(label: 'Girls', value: m.totalGirls.toDouble(), color: Colors.pink.shade500),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          ChartCard(
                            title: '🏷️ Caste Category Distribution',
                            chart: DynamicDonutChart(
                              title: '🏷️ Caste Category Distribution',
                              centerText: DashboardFormatters.formatNumber(m.totalStudents),
                              centerSubtext: 'Total Census',
                              height: 230,
                              segments: [
                                ChartSegment(label: 'SC', value: m.scStudents.toDouble(), color: Colors.amber.shade800),
                                ChartSegment(label: 'OEBC', value: m.oebcStudents.toDouble(), color: Colors.teal.shade700),
                                ChartSegment(label: 'General', value: m.genStudents.toDouble(), color: Colors.indigo.shade600),
                              ],
                            ),
                          ),
                        ],
                      ),

                    const SizedBox(height: 14),

                    // Class-Wise Enrollment Bar Chart
                    ChartCard(
                      title: '📊 Class-Wise Student Enrollment Distribution',
                      subtitle: 'Student counts across all class standards (Pre-Primary through Higher Secondary)',
                      chart: DynamicBarChart(
                        title: '📊 Class-Wise Student Enrollment Bar Graph',
                        unit: 'students',
                        height: 260,
                        seriesNames: const ['Enrolled Students'],
                        seriesColors: const [AppTheme.primaryNavy],
                        groups: m.classBreakdown.entries.map((e) {
                          return BarGroup(label: e.key, values: [e.value.toDouble()]);
                        }).toList(),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          const SizedBox(height: 16),

          // 4. Class-Wise Enrollment Census Data Table
          DashboardSection(
            title: 'Standard-Wise Nominal Census Breakdown',
            subtitle: 'Detailed student distribution and percentage shares across individual class levels',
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
                        headingTextStyle: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryDarkNavy,
                          fontSize: 12,
                        ),
                        columns: const [
                          DataColumn(label: Text('Class / Standard')),
                          DataColumn(label: Text('Enrolled Students'), numeric: true),
                          DataColumn(label: Text('Population Share %'), numeric: true),
                          DataColumn(label: Text('Enrollment Status')),
                        ],
                        rows: m.classBreakdown.entries.map((entry) {
                          final share = m.totalStudents > 0 ? (entry.value / m.totalStudents * 100).toStringAsFixed(1) : '0.0';
                          final isHighest = entry.key == topClassName;

                          return DataRow(
                            cells: [
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      entry.key,
                                      style: TextStyle(
                                        fontWeight: isHighest ? FontWeight.bold : FontWeight.w600,
                                        color: isHighest ? AppTheme.primaryNavy : AppTheme.textMain,
                                      ),
                                    ),
                                    if (isHighest) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppTheme.accentAmber.withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: const Text('Peak', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.accentAmber)),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              DataCell(
                                Text(
                                  DashboardFormatters.formatNumber(entry.value),
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                              DataCell(
                                Text(
                                  '$share%',
                                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textMuted),
                                ),
                              ),
                              DataCell(
                                SizedBox(
                                  width: 120,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(3),
                                    child: LinearProgressIndicator(
                                      value: m.totalStudents > 0 ? (entry.value / m.totalStudents) : 0.0,
                                      backgroundColor: AppTheme.primaryNavy.withValues(alpha: 0.1),
                                      valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.primaryNavy),
                                      minHeight: 6,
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
