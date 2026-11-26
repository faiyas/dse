import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../models/school_wise_cloth_requirement_model.dart';
import '../../providers/data_mode_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../services/excel_service.dart';
import '../../services/report_service.dart';
import '../../services/statistics_print_service.dart';
import '../../widgets/print_share_statistics_button.dart';
import '../../widgets/horizontal_table_nav_wrapper.dart';

enum _TableRowType {
  zoneBanner,
  schoolRow,
  zoneSubtotal,
  grandTotal,
}

class _TableRowItem {
  final _TableRowType type;
  final DynamicZoneClothGroup? group;
  final DynamicSchoolClothRow? school;
  final int? schoolIndex;
  final int? filteredSchoolCount;

  const _TableRowItem.zoneBanner({
    required DynamicZoneClothGroup this.group,
    required int schoolCount,
  })  : type = _TableRowType.zoneBanner,
        school = null,
        schoolIndex = null,
        filteredSchoolCount = schoolCount;

  const _TableRowItem.school({
    required DynamicZoneClothGroup this.group,
    required DynamicSchoolClothRow this.school,
    required int this.schoolIndex,
  })  : type = _TableRowType.schoolRow,
        filteredSchoolCount = null;

  const _TableRowItem.zoneSubtotal({
    required DynamicZoneClothGroup this.group,
  })  : type = _TableRowType.zoneSubtotal,
        school = null,
        schoolIndex = null,
        filteredSchoolCount = null;

  const _TableRowItem.grandTotal()
      : type = _TableRowType.grandTotal,
        group = null,
        school = null,
        schoolIndex = null,
        filteredSchoolCount = null;
}

class SchoolWiseClothReportScreen extends StatefulWidget {
  final bool isModal;
  final int? initialAcademicYearId;
  final bool initialIsActual;
  final int? initialUniformSetCount;
  final String? initialRegionFilter;
  final String? initialZoneFilter;

  const SchoolWiseClothReportScreen({
    super.key,
    this.isModal = false,
    this.initialAcademicYearId,
    this.initialIsActual = false,
    this.initialUniformSetCount,
    this.initialRegionFilter,
    this.initialZoneFilter,
  });

  @override
  State<SchoolWiseClothReportScreen> createState() =>
      _SchoolWiseClothReportScreenState();
}

class _SchoolWiseClothReportScreenState
    extends State<SchoolWiseClothReportScreen> {
  final ReportService _reportService = ReportService();
  final ExcelService _excelService = ExcelService();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();

  bool _isLoading = true;
  int? _selectedAyId;
  String _selectedAyName = '';
  List<AcademicYear> _ayList = [];
  SchoolWiseClothRequirementReportResult? _reportResult;

  bool _isActualMode = false;
  late int _uniformSetCount;
  bool _includeCounts = true;
  bool _includeMeters = true;
  String _selectedRegion = 'All Regions';
  String _selectedZone = 'All Zones';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  final List<String> _regions = [
    'All Regions',
    'Puducherry',
    'Karaikal',
    'Mahe',
    'Yanam',
  ];

  @override
  void initState() {
    super.initState();
    _selectedAyId = widget.initialAcademicYearId;
    _isActualMode = widget.initialIsActual;
    _uniformSetCount = widget.initialUniformSetCount ?? 2;
    _selectedRegion = widget.initialRegionFilter ?? 'All Regions';
    _selectedZone = widget.initialZoneFilter ?? 'All Zones';
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provActual = Provider.of<DataModeProvider>(context).isActual;
    if (_isActualMode != provActual) {
      _isActualMode = provActual;
      _loadData();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int _loadCounter = 0;

  Future<void> _loadData() async {
    final currentCall = ++_loadCounter;
    setState(() => _isLoading = true);
    final ays = await _ayRepo.getAllAcademicYears();
    if (currentCall != _loadCounter) return;
    _ayList = ays;

    AcademicYear? targetAy;
    if (_selectedAyId != null) {
      targetAy = ays.where((a) => a.id == _selectedAyId).firstOrNull;
    }
    targetAy ??= await _ayRepo.getActiveAcademicYear();
    targetAy ??= ays.isNotEmpty ? ays.first : null;

    if (targetAy != null) {
      _selectedAyId = targetAy.id;
      _selectedAyName = targetAy.name;

      final res = await _reportService.generateSchoolWiseClothRequirementReport(
        targetAy.id,
        uniformSetCount: _uniformSetCount,
        isActual: _isActualMode,
        regionFilter: _selectedRegion != 'All Regions' ? _selectedRegion : null,
        zoneFilter: _selectedZone != 'All Zones' ? _selectedZone : null,
      );

      if (currentCall != _loadCounter) return;

      setState(() {
        _reportResult = res;
        _isLoading = false;
      });
    } else {
      if (currentCall != _loadCounter) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _exportExcel() async {
    if (_reportResult == null) return;
    final path = await _excelService.generateSchoolWiseClothRequirementExcel(
      _reportResult!,
      regionFilter: _selectedRegion != 'All Regions' ? _selectedRegion : null,
      zoneFilter: _selectedZone != 'All Zones' ? _selectedZone : null,
      includeCounts: _includeCounts,
      includeMeters: _includeMeters,
    );

    if (path.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('School-wise Material Requirement exported to Excel:\n$path'),
          backgroundColor: AppTheme.successGreen,
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'OPEN FILE',
            textColor: Colors.white,
            onPressed: () => ReportService.openReportFile(path),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'School-wise Cloth Material Requirement Report & Annexure',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            Text(
              'Dynamic Standard-wise & Caste-wise Statement from Database ($_selectedAyName)',
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        backgroundColor: AppTheme.primaryNavy,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            tooltip: 'Refresh & Recalculate',
            icon: const Icon(Icons.refresh, color: Colors.white),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.15),
              foregroundColor: Colors.white,
            ),
            onPressed: _loadData,
          ),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: ElevatedButton.icon(
              onPressed: _exportExcel,
              icon: const Icon(Icons.table_chart_outlined, size: 16, color: Colors.white),
              label: const Text(
                'Export Excel',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF107C41), // Microsoft Excel Brand Green
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (_reportResult != null)
            Padding(
              padding: const EdgeInsets.only(right: 12.0),
              child: PrintShareStatisticsButton(
                onGetPayload: () {
                  final res = _reportResult!;
                  return StatisticsPrintPayload(
                    title: 'School-wise Cloth Material Requirement Statement',
                    subtitle: 'Directorate of School Education, Puducherry',
                    academicYearName: _selectedAyName,
                    modeName: _isActualMode
                        ? 'Actual Sanction Mode'
                        : 'Budget / Estimation Mode',
                    kpis: [
                      StatisticMetricItem(
                        label: 'Total Schools',
                        value: '${res.totalSchools}',
                      ),
                      StatisticMetricItem(
                        label: 'Total Beneficiaries',
                        value: '${res.totalBeneficiaries}',
                      ),
                      StatisticMetricItem(
                        label: 'Total Cloth Required',
                        value: '${res.totalClothMeters.toStringAsFixed(1)} m',
                      ),
                    ],
                    tableHeaders: [
                      'Zone & Head',
                      'Schools',
                      'Total Boys',
                      'Total Girls',
                      ...res.uniformItems.map((i) => '${i.name} (m)'),
                      'Grand Total (m)',
                    ],
                    tableRows: res.zoneGroups.map((g) {
                      final rowTotalM = g.zoneGrandItemTotals.values.fold(0.0, (a, b) => a + b);
                      return [
                        '${g.zoneName}${g.zoneHeadName.isNotEmpty ? " (${g.zoneHeadName})" : ""}',
                        '${g.schools.length}',
                        '${g.zoneTotalBoys}',
                        '${g.zoneTotalGirls}',
                        ...res.uniformItems.map((i) =>
                            (g.zoneGrandItemTotals[i.id] ?? 0.0).toStringAsFixed(1)),
                        rowTotalM.toStringAsFixed(1),
                      ];
                    }).toList(),
                  );
                },
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _buildFilterBar(),
                if (_reportResult != null) _buildSummaryKpiCards(),
                Expanded(
                  child: _reportResult == null || _reportResult!.zoneGroups.isEmpty
                      ? const Center(
                          child: Text(
                            'No school student strength or material requirements found for the selected filters.',
                            style: TextStyle(color: Colors.grey, fontSize: 14),
                          ),
                        )
                      : _buildDataTable(),
                ),
              ],
            ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: Colors.white,
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Academic Year
          DropdownButton<int>(
            value: _selectedAyId,
            underline: const SizedBox(),
            hint: const Text('Academic Year'),
            items: _ayList.map((a) {
              return DropdownMenuItem<int>(
                value: a.id,
                child: Text(
                  a.name,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null && val != _selectedAyId) {
                setState(() => _selectedAyId = val);
                _loadData();
              }
            },
          ),
          const SizedBox(height: 24, child: VerticalDivider(width: 1)),

          // Mode Toggle
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Mode:',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade700,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Budget/Est', style: TextStyle(fontSize: 11)),
                selected: !_isActualMode,
                onSelected: (val) {
                  if (val && _isActualMode) {
                    setState(() => _isActualMode = false);
                    _loadData();
                  }
                },
              ),
              const SizedBox(width: 4),
              ChoiceChip(
                label: const Text('Actual', style: TextStyle(fontSize: 11)),
                selected: _isActualMode,
                onSelected: (val) {
                  if (val && !_isActualMode) {
                    setState(() => _isActualMode = true);
                    _loadData();
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 24, child: VerticalDivider(width: 1)),

          // Sets Dropdown
          DropdownButton<int>(
            value: _uniformSetCount,
            underline: const SizedBox(),
            items: const [
              DropdownMenuItem(value: 1, child: Text('1 Set (Single)')),
              DropdownMenuItem(value: 2, child: Text('2 Sets (Statutory)')),
              DropdownMenuItem(value: 3, child: Text('3 Sets (Extra)')),
            ],
            onChanged: (val) {
              if (val != null && val != _uniformSetCount) {
                setState(() => _uniformSetCount = val);
                _loadData();
              }
            },
          ),
          const SizedBox(height: 24, child: VerticalDivider(width: 1)),

          // View Mode Dropdown
          DropdownButton<String>(
            value: _includeCounts && _includeMeters
                ? 'All'
                : (_includeMeters ? 'Meters' : 'Counts'),
            underline: const SizedBox(),
            items: const [
              DropdownMenuItem(
                value: 'All',
                child: Text('Master Indent (Counts + Meters)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              ),
              DropdownMenuItem(
                value: 'Meters',
                child: Text('Cloth Meters Only', style: TextStyle(fontSize: 12)),
              ),
              DropdownMenuItem(
                value: 'Counts',
                child: Text('Student Counts Only', style: TextStyle(fontSize: 12)),
              ),
            ],
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  if (val == 'All') {
                    _includeCounts = true;
                    _includeMeters = true;
                  } else if (val == 'Meters') {
                    _includeCounts = false;
                    _includeMeters = true;
                  } else {
                    _includeCounts = true;
                    _includeMeters = false;
                  }
                });
              }
            },
          ),
          const SizedBox(height: 24, child: VerticalDivider(width: 1)),

          // Region Filter
          DropdownButton<String>(
            value: _selectedRegion,
            underline: const SizedBox(),
            items: _regions.map((r) {
              return DropdownMenuItem(value: r, child: Text(r));
            }).toList(),
            onChanged: (val) {
              if (val != null && val != _selectedRegion) {
                setState(() {
                  _selectedRegion = val;
                  _selectedZone = 'All Zones';
                });
                _loadData();
              }
            },
          ),
          const SizedBox(height: 24, child: VerticalDivider(width: 1)),

          // Search School
          SizedBox(
            width: 220,
            height: 36,
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search school name...',
                hintStyle: const TextStyle(fontSize: 12),
                prefixIcon: const Icon(Icons.search, size: 16),
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 14),
                        onPressed: () {
                          setState(() {
                            _searchQuery = '';
                            _searchController.clear();
                          });
                        },
                      )
                    : null,
              ),
              onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryKpiCards() {
    final res = _reportResult!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Colors.white,
      child: Row(
        children: [
          Expanded(
            child: _buildKpiItem(
              'Total Schools',
              '${res.totalSchools}',
              Icons.school,
              AppTheme.primaryNavy,
            ),
          ),
          const SizedBox(width: 12),
          ...res.casteCategories.map((caste) {
            final dem = res.overallCasteStudentTotals[caste.id] ?? {'boys': 0, 'girls': 0, 'total': 0};
            final isSc = caste.code.toUpperCase().contains('SC');
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 12.0),
                child: _buildKpiItem(
                  '${caste.name} (${caste.code})',
                  '${dem['total']} (${dem['boys']}B / ${dem['girls']}G)',
                  Icons.groups,
                  isSc ? Colors.amber.shade800 : Colors.indigo,
                ),
              ),
            );
          }),
          Expanded(
            child: _buildKpiItem(
              'Total Cloth Requirement',
              '${res.totalClothMeters.toStringAsFixed(1)} m',
              Icons.straighten,
              AppTheme.successGreen,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiItem(String title, String val, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  val,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  double _calculateTotalTableWidth(SchoolWiseClothRequirementReportResult res, List<DynamicUniformColumnDefinition> dynCols) {
    double w = 45.0 + 200.0 + 120.0 + 240.0;
    for (var col in dynCols) {
      w += col.columnWidth;
    }
    return w;
  }

  List<_TableRowItem> _buildFlatRowList(
    SchoolWiseClothRequirementReportResult res,
    String searchQuery,
  ) {
    final List<_TableRowItem> items = [];
    final q = searchQuery.trim().toLowerCase();

    for (final group in res.zoneGroups) {
      final filteredSchools = q.isEmpty
          ? group.schools
          : group.schools
              .where((s) =>
                  s.schoolName.toLowerCase().contains(q) ||
                  s.udiseCode.toLowerCase().contains(q))
              .toList();

      if (filteredSchools.isEmpty && q.isNotEmpty) {
        continue;
      }

      // 1. Zone Banner
      items.add(_TableRowItem.zoneBanner(
        group: group,
        schoolCount: filteredSchools.length,
      ));

      // 2. School Rows
      for (int i = 0; i < filteredSchools.length; i++) {
        items.add(_TableRowItem.school(
          group: group,
          school: filteredSchools[i],
          schoolIndex: i + 1,
        ));
      }

      // 3. Zone Subtotal Row
      items.add(_TableRowItem.zoneSubtotal(group: group));
    }

    // 4. Overall Grand Total Row
    if (items.isNotEmpty) {
      items.add(const _TableRowItem.grandTotal());
    }

    return items;
  }

  Widget _buildDataTable() {
    final res = _reportResult!;
    final dynCols = res.buildDynamicColumns(
      includeCounts: _includeCounts,
      includeMeters: _includeMeters,
    );
    final totalWidth = _calculateTotalTableWidth(res, dynCols);
    final flatRows = _buildFlatRowList(res, _searchQuery);

    return HorizontalTableNavWrapper(
      isExpanded: true,
      title: 'Official School-wise Uniform & Cloth Requirement Indent Statement',
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SizedBox(
            width: totalWidth,
            height: constraints.maxHeight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeaderRows(dynCols),
                Expanded(
                  child: ListView.builder(
                    itemCount: flatRows.length,
                    addRepaintBoundaries: true,
                    addAutomaticKeepAlives: false,
                    cacheExtent: 400,
                    itemBuilder: (context, index) {
                      final item = flatRows[index];
                      switch (item.type) {
                        case _TableRowType.zoneBanner:
                          return _buildZoneBanner(
                            item.group!,
                            item.filteredSchoolCount!,
                            totalWidth,
                          );
                        case _TableRowType.schoolRow:
                          return _buildSchoolRow(
                            item.schoolIndex!,
                            item.group!,
                            item.school!,
                            dynCols,
                          );
                        case _TableRowType.zoneSubtotal:
                          return _buildZoneSubtotalRow(item.group!, dynCols);
                        case _TableRowType.grandTotal:
                          return _buildOverallGrandTotalRow(dynCols);
                      }
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeaderRows(List<DynamicUniformColumnDefinition> dynCols) {
    // 1. Calculate Tier 1 horizontal spans
    final List<Map<String, dynamic>> tier1Spans = [];
    String? curTier1;
    double curTier1Width = 0;
    for (var col in dynCols) {
      if (col.tier1Header != curTier1) {
        if (curTier1 != null) {
          tier1Spans.add({'title': curTier1, 'width': curTier1Width});
        }
        curTier1 = col.tier1Header;
        curTier1Width = col.columnWidth;
      } else {
        curTier1Width += col.columnWidth;
      }
    }
    if (curTier1 != null) {
      tier1Spans.add({'title': curTier1, 'width': curTier1Width});
    }

    // 2. Calculate Tier 2 horizontal spans
    final List<Map<String, dynamic>> tier2Spans = [];
    String? curTier2Key;
    String? curTier2;
    double curTier2Width = 0;
    for (var col in dynCols) {
      final key = '${col.tier1Header}_${col.tier2Header}';
      if (key != curTier2Key) {
        if (curTier2Key != null) {
          tier2Spans.add({'title': curTier2, 'width': curTier2Width, 'tier1': col.tier1Header});
        }
        curTier2Key = key;
        curTier2 = col.tier2Header;
        curTier2Width = col.columnWidth;
      } else {
        curTier2Width += col.columnWidth;
      }
    }
    if (curTier2Key != null) {
      tier2Spans.add({'title': curTier2, 'width': curTier2Width, 'tier1': curTier2Key});
    }

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        border: Border(bottom: BorderSide(color: Colors.black26)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Tier 0: Statutory Rate per Set Row
          Row(
            children: [
              _buildHeaderCell('', width: 45, bgColor: const Color(0xFF0F172A)),
              _buildHeaderCell('', width: 200, bgColor: const Color(0xFF0F172A)),
              _buildHeaderCell('', width: 120, bgColor: const Color(0xFF0F172A)),
              _buildHeaderCell('', width: 240, bgColor: const Color(0xFF0F172A)),
              ...dynCols.map((c) => _buildHeaderCell(
                    c.tier0Rate,
                    width: c.columnWidth,
                    bgColor: const Color(0xFF334155),
                    fontSize: 10,
                  )),
            ],
          ),
          // Tier 1: Category Super-Headers
          Row(
            children: [
              _buildHeaderCell('S.No', width: 45, isSuper: true),
              _buildHeaderCell('INSPE (Zone & Head Name)', width: 200, isSuper: true),
              _buildHeaderCell('School Type', width: 120, isSuper: true),
              _buildHeaderCell('Name of the School', width: 240, isSuper: true),
              ...tier1Spans.map((span) {
                final title = span['title'] as String;
                final width = span['width'] as double;
                final isSc = title.toUpperCase().contains('SC');
                final isGt = title.toUpperCase().contains('GRAND TOTAL');
                final color = isGt
                    ? const Color(0xFF047857)
                    : (isSc ? const Color(0xFFB45309) : const Color(0xFF1D4ED8));
                return _buildHeaderCell(title, width: width, isSuper: true, bgColor: color);
              }),
            ],
          ),
          // Tier 2: Standard Headers
          Row(
            children: [
              _buildHeaderCell('', width: 45),
              _buildHeaderCell('', width: 200),
              _buildHeaderCell('', width: 120),
              _buildHeaderCell('', width: 240),
              ...tier2Spans.map((span) {
                final title = span['title'] as String;
                final width = span['width'] as double;
                final tier1 = span['tier1'] as String? ?? '';
                final isSc = tier1.toUpperCase().contains('SC');
                final isGt = tier1.toUpperCase().contains('GRAND TOTAL');
                final color = isGt
                    ? const Color(0xFF059669)
                    : (isSc ? const Color(0xFFD97706) : const Color(0xFF2563EB));
                return _buildHeaderCell(title, width: width, bgColor: color, fontSize: 10);
              }),
            ],
          ),
          // Tier 3: Item Sub-Headers
          Row(
            children: [
              _buildHeaderCell('', width: 45),
              _buildHeaderCell('', width: 200),
              _buildHeaderCell('', width: 120),
              _buildHeaderCell('', width: 240),
              ...dynCols.map((c) {
                final isSc = c.tier1Header.toUpperCase().contains('SC');
                final isGt = c.tier1Header.toUpperCase().contains('GRAND TOTAL');
                final color = isGt
                    ? const Color(0xFF065F46)
                    : (isSc ? const Color(0xFF78350F) : const Color(0xFF1E3A8A));
                return _buildHeaderCell(c.tier3Header, width: c.columnWidth, bgColor: color, fontSize: 9);
              }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderCell(
    String text, {
    required double width,
    bool isSuper = false,
    Color? bgColor,
    double fontSize = 11,
  }) {
    return Container(
      width: width,
      height: isSuper ? 30 : 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bgColor,
        border: Border.all(color: Colors.white24, width: 0.5),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: isSuper ? FontWeight.bold : FontWeight.w600,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildZoneBanner(
    DynamicZoneClothGroup group,
    int schoolCount,
    double totalWidth,
  ) {
    return Container(
      width: totalWidth,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: const Color(0xFFE2E8F0),
      child: Row(
        children: [
          const Icon(Icons.location_city, size: 16, color: Color(0xFF1E293B)),
          const SizedBox(width: 6),
          Text(
            'ZONE: ${group.zoneName.toUpperCase()}',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(width: 16),
          if (group.zoneHeadName.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.blueGrey.shade300),
              ),
              child: Row(
                children: [
                  const Icon(Icons.badge, size: 14, color: AppTheme.primaryNavy),
                  const SizedBox(width: 4),
                  Text(
                    'Inspecting Officer / Zone Head: ${group.zoneHeadName} (${group.zoneHeadDesignation})',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const Spacer(),
          Text(
            '$schoolCount Schools',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.blueGrey,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSchoolRow(
    int index,
    DynamicZoneClothGroup group,
    DynamicSchoolClothRow s,
    List<DynamicUniformColumnDefinition> dynCols,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: index.isEven ? Colors.white : const Color(0xFFF8FAFC),
        border: const Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        children: [
          _buildDataCell('$index', width: 45, isBold: true),
          _buildDataCell(
            group.zoneHeadName.isNotEmpty
                ? '${group.zoneName}\n(${group.zoneHeadName})'
                : group.zoneName,
            width: 200,
            align: Alignment.centerLeft,
            fontSize: 10,
          ),
          _buildSchoolTypeCell(s.managementType, width: 120),
          _buildDataCell(
            '${s.schoolName}\n[${s.udiseCode}]',
            width: 240,
            align: Alignment.centerLeft,
            isBold: true,
            fontSize: 10,
          ),
          ...dynCols.map((col) {
            final isSc = col.tier1Header.toUpperCase().contains('SC');
            final isGt = col.tier1Header.toUpperCase().contains('GRAND TOTAL');
            final isCount = col.type == DynamicColumnType.studentCount;
            Color? bg;
            if (isGt) {
              bg = const Color(0xFF10B981).withOpacity(0.12);
            } else if (isSc) {
              bg = isCount ? const Color(0xFFFFFBEB) : const Color(0xFFFEF3C7);
            } else {
              bg = isCount ? const Color(0xFFF0F9FF) : null;
            }
            return _buildDataCell(
              col.getSchoolDisplayValue(s),
              width: col.columnWidth,
              isBold: col.type == DynamicColumnType.summary || col.tier2Header.contains('Total'),
              bgColor: bg,
              fontSize: 10,
            );
          }),
        ],
      ),
    );
  }

  Widget _buildZoneSubtotalRow(
    DynamicZoneClothGroup group,
    List<DynamicUniformColumnDefinition> dynCols,
  ) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFE0E7FF),
        border: Border(
          top: BorderSide(color: Color(0xFF6366F1), width: 1.5),
          bottom: BorderSide(color: Color(0xFF6366F1), width: 1.5),
        ),
      ),
      child: Row(
        children: [
          _buildDataCell('', width: 45),
          _buildDataCell(
            'SUBTOTAL ${group.zoneName.toUpperCase()}',
            width: 200,
            isBold: true,
            fontSize: 11,
          ),
          _buildDataCell(
            '${group.schools.length} Schools',
            width: 120,
            isBold: true,
            fontSize: 11,
          ),
          _buildDataCell(
            group.zoneHeadName.isNotEmpty
                ? 'Inspecting Officer: ${group.zoneHeadName}'
                : '',
            width: 240,
            isBold: true,
            align: Alignment.centerLeft,
            fontSize: 10,
          ),
          ...dynCols.map((col) {
            final isSc = col.tier1Header.toUpperCase().contains('SC');
            final isGt = col.tier1Header.toUpperCase().contains('GRAND TOTAL');
            Color? bg;
            if (isGt) {
              bg = const Color(0xFF10B981).withOpacity(0.20);
            } else if (isSc) {
              bg = const Color(0xFFFDE68A);
            } else {
              bg = const Color(0xFFBFDBFE);
            }
            return _buildDataCell(
              col.getZoneDisplayValue(group),
              width: col.columnWidth,
              isBold: true,
              bgColor: bg,
              fontSize: 10,
            );
          }),
        ],
      ),
    );
  }

  Widget _buildOverallGrandTotalRow(List<DynamicUniformColumnDefinition> dynCols) {
    final res = _reportResult!;
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0F172A),
        border: Border(
          top: BorderSide(color: Color(0xFF10B981), width: 2),
        ),
      ),
      child: Row(
        children: [
          _buildDataCell('', width: 45, textColor: Colors.white),
          _buildDataCell(
            'STATE GRAND TOTAL',
            width: 200,
            isBold: true,
            textColor: Colors.white,
            fontSize: 12,
          ),
          _buildDataCell(
            '${res.totalSchools} Schools',
            width: 120,
            isBold: true,
            textColor: Colors.white,
            fontSize: 11,
          ),
          _buildDataCell(
            '${res.totalBeneficiaries} Beneficiaries across Puducherry',
            width: 240,
            isBold: true,
            textColor: Colors.white,
            fontSize: 11,
          ),
          ...dynCols.map((col) {
            return _buildDataCell(
              col.getOverallDisplayValue(res),
              width: col.columnWidth,
              isBold: true,
              textColor: Colors.white,
              fontSize: 10,
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDataCell(
    String text, {
    required double width,
    bool isBold = false,
    Color? bgColor,
    Color? textColor,
    Alignment align = Alignment.center,
    double fontSize = 11,
  }) {
    return Container(
      width: width,
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      alignment: align,
      decoration: BoxDecoration(
        color: bgColor,
        border: Border.all(color: Colors.black12, width: 0.5),
      ),
      child: Text(
        text,
        textAlign: align == Alignment.centerLeft
            ? TextAlign.left
            : (align == Alignment.centerRight ? TextAlign.right : TextAlign.center),
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          color: textColor ?? const Color(0xFF1E293B),
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildSchoolTypeCell(String mgmt, {required double width}) {
    final isAided = mgmt.toUpperCase().contains('AIDED');
    final displayText = isAided ? 'Govt-Aided' : 'Government';
    final badgeColor = isAided ? Colors.purple.shade700 : const Color(0xFF0369A1);
    final bgColor = isAided ? const Color(0xFFF3E8FF) : const Color(0xFFE0F2FE);

    return Container(
      width: width,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black12, width: 0.5),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
        ),
        child: Text(
          displayText,
          style: TextStyle(
            color: badgeColor,
            fontWeight: FontWeight.bold,
            fontSize: 10,
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
