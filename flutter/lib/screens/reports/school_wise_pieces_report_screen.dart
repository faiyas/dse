import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/app_snackbar.dart';
import '../../core/app_theme.dart';
import '../../models/school_wise_pieces_requirement_model.dart';
import '../../providers/data_mode_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../services/excel_service.dart';
import '../../services/report_service.dart';
import '../../widgets/print_share_statistics_button.dart';
import '../../services/statistics_print_service.dart';
import '../../widgets/horizontal_table_nav_wrapper.dart';

enum _PieceTableRowType {
  zoneBanner,
  schoolRow,
  zoneSubtotal,
  directorateGodown,
  grandTotal,
  summarySectionBanner,
  summaryZoneRow,
  summaryRegionTotal,
  summaryRegionGodownBuffer,
  summaryStateTotal,
}

class _PieceTableRowItem {
  final _PieceTableRowType type;
  final DynamicZonePieceGroup? group;
  final DynamicSchoolPieceRow? school;
  final int? schoolIndex;
  final int? filteredSchoolCount;
  final String? regionName;
  final List<DynamicZonePieceGroup>? regionZones;
  final Map<int, double>? godownStocks;

  const _PieceTableRowItem._({
    required this.type,
    this.group,
    this.school,
    this.schoolIndex,
    this.filteredSchoolCount,
    this.regionName,
    this.regionZones,
    this.godownStocks,
  });

  factory _PieceTableRowItem.zoneBanner({
    required DynamicZonePieceGroup group,
    required int schoolCount,
  }) =>
      _PieceTableRowItem._(
        type: _PieceTableRowType.zoneBanner,
        group: group,
        filteredSchoolCount: schoolCount,
      );

  factory _PieceTableRowItem.school({
    required DynamicZonePieceGroup group,
    required DynamicSchoolPieceRow school,
    required int schoolIndex,
  }) =>
      _PieceTableRowItem._(
        type: _PieceTableRowType.schoolRow,
        group: group,
        school: school,
        schoolIndex: schoolIndex,
      );

  factory _PieceTableRowItem.zoneSubtotal({
    required DynamicZonePieceGroup group,
  }) =>
      _PieceTableRowItem._(
        type: _PieceTableRowType.zoneSubtotal,
        group: group,
      );

  factory _PieceTableRowItem.directorateGodown({
    required String regionName,
    required Map<int, double> godownStocks,
  }) =>
      _PieceTableRowItem._(
        type: _PieceTableRowType.directorateGodown,
        regionName: regionName,
        godownStocks: godownStocks,
      );

  const _PieceTableRowItem.grandTotal()
      : this._(type: _PieceTableRowType.grandTotal);

  const _PieceTableRowItem.summarySectionBanner()
      : this._(type: _PieceTableRowType.summarySectionBanner);

  factory _PieceTableRowItem.summaryZone({
    required DynamicZonePieceGroup group,
    required int zoneIndex,
  }) =>
      _PieceTableRowItem._(
        type: _PieceTableRowType.summaryZoneRow,
        group: group,
        schoolIndex: zoneIndex,
      );

  factory _PieceTableRowItem.summaryRegion({
    required String regionName,
    required List<DynamicZonePieceGroup> regionZones,
  }) =>
      _PieceTableRowItem._(
        type: _PieceTableRowType.summaryRegionTotal,
        regionName: regionName,
        regionZones: regionZones,
      );

  factory _PieceTableRowItem.summaryRegionGodownBuffer({
    required String regionName,
    required List<DynamicZonePieceGroup> regionZones,
  }) =>
      _PieceTableRowItem._(
        type: _PieceTableRowType.summaryRegionGodownBuffer,
        regionName: regionName,
        regionZones: regionZones,
      );

  const _PieceTableRowItem.summaryStateTotal()
      : this._(type: _PieceTableRowType.summaryStateTotal);
}

class SchoolWisePiecesReportScreen extends StatefulWidget {
  final bool isModal;
  final int? initialAcademicYearId;
  final bool initialIsActual;
  final SchoolWisePiecesType? initialType;
  final String? initialRegionFilter;
  final String? initialZoneFilter;

  const SchoolWisePiecesReportScreen({
    super.key,
    this.isModal = false,
    this.initialAcademicYearId,
    this.initialIsActual = false,
    this.initialType,
    this.initialRegionFilter,
    this.initialZoneFilter,
  });

  @override
  State<SchoolWisePiecesReportScreen> createState() =>
      _SchoolWisePiecesReportScreenState();
}

class _SchoolWisePiecesReportScreenState
    extends State<SchoolWisePiecesReportScreen> {
  final ReportService _reportService = ReportService();
  final ExcelService _excelService = ExcelService();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();

  bool _isLoading = true;
  int? _selectedAyId;
  String _selectedAyName = '';
  List<AcademicYear> _ayList = [];
  SchoolWisePiecesRequirementReportResult? _reportResult;

  late SchoolWisePiecesType _selectedType;
  bool _isActualMode = false;
  bool _includeCounts = true;
  bool _includePieces = true;
  bool _showZoneRegionSummary = true;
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

  final Map<String, String> _directorateNames = {};

  Future<void> _loadDirectorateNames() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (var r in _regions) {
        if (r == 'All Regions') continue;
        final saved = prefs.getString('directorate_display_name_$r');
        if (saved != null && saved.trim().isNotEmpty) {
          _directorateNames[r] = saved.trim();
        } else {
          _directorateNames[r] = 'DIRECTORATE OF ${r.toUpperCase()}';
        }
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  void _showEditDirectorateNameDialog(String regionName) {
    final currentName = _directorateNames[regionName] ?? 'DIRECTORATE OF ${regionName.toUpperCase()}';
    final ctrl = TextEditingController(text: currentName);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Row(
          children: [
            const Icon(Icons.edit_note, color: AppTheme.primaryNavy),
            const SizedBox(width: 8),
            Text('Edit Directorate Name ($regionName)'),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Customize the authority display name for the Godown Stock row in the $regionName statement:',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                decoration: InputDecoration(
                  labelText: 'Directorate Display Name',
                  hintText: 'e.g. DIRECTORATE OF ${regionName.toUpperCase()}',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  prefixIcon: const Icon(Icons.account_balance),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryNavy,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final newName = ctrl.text.trim();
              if (newName.isNotEmpty) {
                try {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('directorate_display_name_$regionName', newName);
                } catch (_) {}
                if (mounted) {
                  setState(() {
                    _directorateNames[regionName] = newName;
                  });
                  Navigator.pop(ctx);
                  AppSnackBar.showSuccess(context, 'Directorate name updated to "$newName"');
                }
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  String _resolveRegionName(DynamicZonePieceGroup group) {
    final reg = group.regionName.trim().toLowerCase();
    if (reg.contains('karaikal') || reg.contains('kkl')) return 'Karaikal';
    if (reg.contains('mahe')) return 'Mahe';
    if (reg.contains('yanam')) return 'Yanam';
    if (reg.contains('puducherry') || reg.contains('pdy') || reg.contains('pondy')) {
      return 'Puducherry';
    }

    final zLower = group.zoneName.toLowerCase();
    if (zLower.contains('karaikal') || zLower.contains('kkl')) return 'Karaikal';
    if (zLower.contains('mahe')) return 'Mahe';
    if (zLower.contains('yanam')) return 'Yanam';
    return 'Puducherry';
  }

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialType ?? SchoolWisePiecesType.samacheer;
    _selectedAyId = widget.initialAcademicYearId;
    _isActualMode = widget.initialIsActual;
    _selectedRegion = widget.initialRegionFilter ?? 'All Regions';
    _selectedZone = widget.initialZoneFilter ?? 'All Zones';
    _loadDirectorateNames();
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

  Future<void> _loadData() async {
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
      _selectedAyName = targetAy.name;

      final res = await _reportService.generateSchoolWisePiecesRequirementReport(
        academicYearId: targetAy.id,
        reportType: _selectedType,
        isActual: _isActualMode,
        regionFilter: _selectedRegion != 'All Regions' ? _selectedRegion : null,
        zoneFilter: _selectedZone != 'All Zones' ? _selectedZone : null,
      );

      if (!mounted) return;
      setState(() {
        _reportResult = res;
        _isLoading = false;
      });
    } else {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _exportExcel() async {
    if (_reportResult == null) return;
    try {
      final path = await _excelService.generateSchoolWisePiecesRequirementExcel(
        _reportResult!,
        regionFilter: _selectedRegion != 'All Regions' ? _selectedRegion : null,
        zoneFilter: _selectedZone != 'All Zones' ? _selectedZone : null,
        includeCounts: _includeCounts,
        includePieces: _includePieces,
        includeZoneRegionSummary: _showZoneRegionSummary,
      );

      if (mounted) {
        if (path.isNotEmpty) {
          AppSnackBar.showFileSaved(
            context,
            title: '${_selectedType.label} requirement exported to Excel:',
            filePath: path,
          );
        } else {
          AppSnackBar.showCancelled(context);
        }
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, 'Export failed: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        leading: widget.isModal
            ? IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              )
            : null,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'School-wise ${_selectedType.label} Requirement (Pieces)',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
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
                backgroundColor: const Color(0xFF107C41),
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
                    title: 'School-wise ${_selectedType.label} Requirement Statement',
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
                        label: 'Total Pieces Required',
                        value: '${res.totalPieces} pcs',
                      ),
                    ],
                    tableHeaders: [
                      'Zone & Head',
                      'Schools',
                      'OEBC Pieces',
                      'SC Pieces',
                      'Total Pieces',
                    ],
                    tableRows: res.zoneGroups.map((g) {
                      final oebcPieces = g.zoneCasteTotalPieces.entries
                          .where((e) {
                            final c = res.casteCategories.firstWhere((cat) => cat.id == e.key, orElse: () => DynamicPieceCasteCategory(id: 0, name: '', code: ''));
                            return !c.code.toUpperCase().contains('SC');
                          })
                          .fold(0, (a, b) => a + b.value);
                      final scPieces = g.zoneCasteTotalPieces.entries
                          .where((e) {
                            final c = res.casteCategories.firstWhere((cat) => cat.id == e.key, orElse: () => DynamicPieceCasteCategory(id: 0, name: '', code: ''));
                            return c.code.toUpperCase().contains('SC');
                          })
                          .fold(0, (a, b) => a + b.value);
                      return [
                        '${g.zoneName}${g.zoneHeadName.isNotEmpty ? " (${g.zoneHeadName})" : ""}',
                        '${g.schools.length}',
                        '$oebcPieces',
                        '$scPieces',
                        '${g.zoneGrandTotalPieces}',
                      ];
                    }).toList(),
                  );
                },
              ),
            ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          // Segmented Scheme Selector: Samacheer | NCERT | Notebooks
          _buildSchemeSelector(),

          // Filters Bar
          _buildFilterBar(),

          // Summary KPIs
          if (_reportResult != null) _buildKpiRow(),

          // Main Interactive Virtualized Data Matrix
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _reportResult == null
                    ? const Center(child: Text('No data found for the selected session.'))
                    : _buildDataTable(),
          ),
        ],
      ),
    );
  }

  Widget _buildSchemeSelector() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
      ),
      child: Row(
        children: [
          const Text(
            'Select Report Category:',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: AppTheme.primaryNavy,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<SchoolWisePiecesType>(
                segments: const [
                  ButtonSegment(
                    value: SchoolWisePiecesType.samacheer,
                    label: Text('Samacheer Textbooks'),
                    icon: Icon(Icons.menu_book, size: 16),
                  ),
                  ButtonSegment(
                    value: SchoolWisePiecesType.ncert,
                    label: Text('NCERT Textbooks'),
                    icon: Icon(Icons.auto_stories, size: 16),
                  ),
                  ButtonSegment(
                    value: SchoolWisePiecesType.vocationalTextbook,
                    label: Text('Vocational Textbooks'),
                    icon: Icon(Icons.work_outline, size: 16),
                  ),
                  ButtonSegment(
                    value: SchoolWisePiecesType.cursiveNotebook,
                    label: Text('Cursive Notebooks'),
                    icon: Icon(Icons.draw, size: 16),
                  ),
                  ButtonSegment(
                    value: SchoolWisePiecesType.exerciseNotebook,
                    label: Text('Exercise Notebooks'),
                    icon: Icon(Icons.edit_note, size: 16),
                  ),
                  ButtonSegment(
                    value: SchoolWisePiecesType.shoesAndBags,
                    label: Text('👟 Shoes & Bags'),
                    icon: Icon(Icons.shopping_bag_outlined, size: 16),
                  ),
                  ButtonSegment(
                    value: SchoolWisePiecesType.shoes,
                    label: Text('Shoes (Only)'),
                    icon: Icon(Icons.snowshoeing_outlined, size: 16),
                  ),
                  ButtonSegment(
                    value: SchoolWisePiecesType.bags,
                    label: Text('Bags (Only)'),
                    icon: Icon(Icons.backpack_outlined, size: 16),
                  ),
                ],
                selected: {_selectedType},
                onSelectionChanged: (Set<SchoolWisePiecesType> newSelection) {
                  setState(() {
                    _selectedType = newSelection.first;
                  });
                  _loadData();
                },
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  textStyle: WidgetStateProperty.all(
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: [
          // Academic Year Dropdown
          DropdownButton<int>(
            value: _selectedAyId,
            underline: const SizedBox(),
            items: _ayList.map((ay) {
              return DropdownMenuItem<int>(
                value: ay.id,
                child: Text(
                  ay.name,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                _selectedAyId = val;
                _loadData();
              }
            },
          ),
          const SizedBox(width: 16),

          // Actual / Budget toggle
          Container(
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Text(
                    'Mode:',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade700,
                    ),
                  ),
                ),
                ChoiceChip(
                  label: const Text('Budget/Est', style: TextStyle(fontSize: 11)),
                  selected: !_isActualMode,
                  onSelected: (val) {
                    if (val) {
                      setState(() => _isActualMode = false);
                      _loadData();
                    }
                  },
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 4),
                ChoiceChip(
                  label: const Text('Actual', style: TextStyle(fontSize: 11)),
                  selected: _isActualMode,
                  onSelected: (val) {
                    if (val) {
                      setState(() => _isActualMode = true);
                      _loadData();
                    }
                  },
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),

          // View Mode Dropdown
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _includeCounts && _includePieces
                    ? 'all'
                    : (_includePieces ? 'pieces_only' : 'counts_only'),
                items: const [
                  DropdownMenuItem(
                    value: 'all',
                    child: Text(
                      'Master Indent (Counts + Pieces)',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'pieces_only',
                    child: Text(
                      'Pieces Only',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'counts_only',
                    child: Text(
                      'Student Counts Only',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
                onChanged: (val) {
                  if (val == null) return;
                  setState(() {
                    if (val == 'all') {
                      _includeCounts = true;
                      _includePieces = true;
                    } else if (val == 'pieces_only') {
                      _includeCounts = false;
                      _includePieces = true;
                    } else {
                      _includeCounts = true;
                      _includePieces = false;
                    }
                  });
                },
              ),
            ),
          ),
          const SizedBox(width: 16),

          // Region Filter
          DropdownButton<String>(
            value: _selectedRegion,
            underline: const SizedBox(),
            items: _regions.map((r) {
              return DropdownMenuItem<String>(
                value: r,
                child: Text(r, style: const TextStyle(fontSize: 12)),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedRegion = val;
                  _selectedZone = 'All Zones';
                });
                _loadData();
              }
            },
          ),
          const SizedBox(width: 16),

          // Zone Filter
          if (_reportResult != null) ...[
            DropdownButton<String>(
              value: _selectedZone,
              underline: const SizedBox(),
              items: [
                'All Zones',
                ..._reportResult!.zoneGroups.map((g) => g.zoneName).toSet()
              ].map((z) {
                return DropdownMenuItem<String>(
                  value: z,
                  child: Text(z, style: const TextStyle(fontSize: 12)),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedZone = val);
                }
              },
            ),
            const SizedBox(width: 16),
          ],

          // Search Field
          Expanded(
            child: SizedBox(
              height: 36,
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search school name...',
                  hintStyle: const TextStyle(fontSize: 12),
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  filled: true,
                  fillColor: Colors.grey.shade50,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                ),
                style: const TextStyle(fontSize: 12),
                onChanged: (val) {
                  setState(() => _searchQuery = val.toLowerCase().trim());
                },
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Zone & Regional Abstract Summary Toggle
          InkWell(
            onTap: () {
              setState(() => _showZoneRegionSummary = !_showZoneRegionSummary);
            },
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: _showZoneRegionSummary ? const Color(0xFFEEF2FF) : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: _showZoneRegionSummary ? Colors.indigo.shade300 : Colors.grey.shade300,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _showZoneRegionSummary ? Icons.check_box : Icons.check_box_outline_blank,
                    size: 16,
                    color: _showZoneRegionSummary ? Colors.indigo.shade800 : Colors.grey.shade700,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Zone & Region Abstract',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: _showZoneRegionSummary ? Colors.indigo.shade900 : Colors.grey.shade800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiRow() {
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
            final totSt = res.overallCasteTotalStudents[caste.id] ?? 0;
            final totPcs = res.overallCasteTotalPieces[caste.id] ?? 0;
            final isSc = caste.code.toUpperCase().contains('SC');
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 12.0),
                child: _buildKpiItem(
                  '${caste.name} (${caste.code})',
                  '$totPcs pcs ($totSt students)',
                  Icons.groups,
                  isSc ? Colors.amber.shade800 : Colors.indigo,
                ),
              ),
            );
          }),
          Expanded(
            child: _buildKpiItem(
              'Total Requirement (Pieces)',
              '${res.totalPieces} pcs',
              Icons.inventory_2,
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

  double _calculateTotalTableWidth(
    SchoolWisePiecesRequirementReportResult res,
    List<DynamicPieceColumnDefinition> dynCols,
  ) {
    double w = 45.0 + 200.0 + 120.0 + 240.0;
    for (var c in dynCols) {
      w += c.columnWidth;
    }
    return w;
  }

  List<_PieceTableRowItem> _buildFlatRowList(
    SchoolWisePiecesRequirementReportResult res,
    String searchQuery,
  ) {
    final List<_PieceTableRowItem> items = [];

    final visibleGroups = res.zoneGroups.where((group) {
      if (_selectedZone != 'All Zones' &&
          group.zoneName.toUpperCase().trim() != _selectedZone.toUpperCase().trim()) {
        return false;
      }
      return true;
    }).toList();

    for (int gIdx = 0; gIdx < visibleGroups.length; gIdx++) {
      final group = visibleGroups[gIdx];

      final filteredSchools = searchQuery.isEmpty
          ? group.schools
          : group.schools
              .where((s) =>
                  s.schoolName.toLowerCase().contains(searchQuery) ||
                  s.udiseCode.toLowerCase().contains(searchQuery))
              .toList();

      if (filteredSchools.isEmpty && searchQuery.isNotEmpty) {
        continue;
      }

      // 1. Zone Banner
      items.add(_PieceTableRowItem.zoneBanner(
        group: group,
        schoolCount: filteredSchools.length,
      ));

      // 2. School Rows
      for (int i = 0; i < filteredSchools.length; i++) {
        items.add(_PieceTableRowItem.school(
          group: group,
          school: filteredSchools[i],
          schoolIndex: i + 1,
        ));
      }

      // 3. Zone Subtotal Row
      items.add(_PieceTableRowItem.zoneSubtotal(group: group));

      // 4. Region Directorate Godown Row (inserted right after the last zone of the region!)
      final currentRegion = _resolveRegionName(group);
      final isLastZoneOfRegion = (gIdx == visibleGroups.length - 1) ||
          (_resolveRegionName(visibleGroups[gIdx + 1]) != currentRegion);

      if (isLastZoneOfRegion &&
          (_selectedRegion == 'All Regions' || _selectedRegion == currentRegion)) {
        final godownStockMap = res.getRegionalStockMap(currentRegion);
        items.add(_PieceTableRowItem.directorateGodown(
          regionName: currentRegion,
          godownStocks: godownStockMap,
        ));
      }
    }

    // 4. Overall Grand Total Row
    if (items.isNotEmpty) {
      items.add(const _PieceTableRowItem.grandTotal());
    }

    // 5. Zone-wise & Regional Abstract Summary (Below State Grand Total)
    if (_showZoneRegionSummary && items.isNotEmpty) {
      items.add(const _PieceTableRowItem.summarySectionBanner());

      // Group visible zones by Region
      final Map<String, List<DynamicZonePieceGroup>> zonesByRegion = {};
      for (var group in res.zoneGroups) {
        if (_selectedZone != 'All Zones' &&
            group.zoneName.toUpperCase().trim() != _selectedZone.toUpperCase().trim()) {
          continue;
        }
        String reg = group.regionName.trim();
        if (reg.isEmpty) {
          final zLower = group.zoneName.toLowerCase();
          if (zLower.contains('karaikal') || zLower.contains('kkl')) {
            reg = 'Karaikal';
          } else if (zLower.contains('mahe')) {
            reg = 'Mahe';
          } else if (zLower.contains('yanam')) {
            reg = 'Yanam';
          } else {
            reg = 'Puducherry';
          }
        }
        zonesByRegion.putIfAbsent(reg, () => []).add(group);
      }

      int zoneIndex = 1;
      for (var entry in zonesByRegion.entries) {
        final regionName = entry.key;
        final regionZones = entry.value;

        for (var z in regionZones) {
          items.add(_PieceTableRowItem.summaryZone(
            group: z,
            zoneIndex: zoneIndex++,
          ));
        }

        // When region's zones finish -> Regional Summary Row + Directorate Godown Buffer Row!
        items.add(_PieceTableRowItem.summaryRegion(
          regionName: regionName,
          regionZones: regionZones,
        ));
        items.add(_PieceTableRowItem.summaryRegionGodownBuffer(
          regionName: regionName,
          regionZones: regionZones,
        ));
      }

      // Final Recap of Abstract (All Regions)
      items.add(const _PieceTableRowItem.summaryStateTotal());
    }

    return items;
  }

  Widget _buildDataTable() {
    final res = _reportResult!;
    final dynCols = res.buildDynamicColumns(
      includeCounts: _includeCounts,
      includePieces: _includePieces,
    );
    final totalWidth = _calculateTotalTableWidth(res, dynCols);
    final flatRows = _buildFlatRowList(res, _searchQuery);

    return HorizontalTableNavWrapper(
      isExpanded: true,
      title: 'Official School-wise ${_selectedType.label} Requirement Indent Statement',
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
                        case _PieceTableRowType.zoneBanner:
                          return _buildZoneBanner(
                            item.group!,
                            item.filteredSchoolCount!,
                            totalWidth,
                          );
                        case _PieceTableRowType.schoolRow:
                          return _buildSchoolRow(
                            item.schoolIndex!,
                            item.group!,
                            item.school!,
                            dynCols,
                          );
                        case _PieceTableRowType.zoneSubtotal:
                          return _buildZoneSubtotalRow(item.group!, dynCols);
                        case _PieceTableRowType.directorateGodown:
                          return _buildDirectorateGodownRow(
                            item.regionName ?? 'Puducherry',
                            item.godownStocks ?? {},
                            dynCols,
                          );
                        case _PieceTableRowType.grandTotal:
                          return _buildOverallGrandTotalRow(dynCols);
                        case _PieceTableRowType.summarySectionBanner:
                          return _buildSummarySectionBanner(totalWidth);
                        case _PieceTableRowType.summaryZoneRow:
                          return _buildSummaryZoneRow(
                            item.schoolIndex ?? 1,
                            item.group!,
                            dynCols,
                          );
                        case _PieceTableRowType.summaryRegionTotal:
                          return _buildSummaryRegionRow(
                            item.regionName ?? 'Region',
                            item.regionZones ?? [],
                            dynCols,
                          );
                        case _PieceTableRowType.summaryRegionGodownBuffer:
                          return _buildSummaryRegionGodownBufferRow(
                            item.regionName ?? 'Region',
                            item.regionZones ?? [],
                            dynCols,
                          );
                        case _PieceTableRowType.summaryStateTotal:
                          return _buildSummaryStateTotalRow(dynCols);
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

  Widget _buildHeaderRows(List<DynamicPieceColumnDefinition> dynCols) {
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
      tier2Spans.add({'title': curTier2, 'width': curTier2Width, 'tier1': dynCols.last.tier1Header});
    }

    const double baseHeaderHeight = 88.0;

    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.primaryNavy,
        border: Border(bottom: BorderSide(color: Colors.black26, width: 1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Base 4 Columns - Vertically Unified Full-Height Headers
          _buildBaseHeaderCell('S.No', width: 45, height: baseHeaderHeight),
          _buildBaseHeaderCell('INSPE (Zone & Head Name)', width: 200, height: baseHeaderHeight),
          _buildBaseHeaderCell('School Type', width: 120, height: baseHeaderHeight),
          _buildBaseHeaderCell('Name of the School', width: 240, height: baseHeaderHeight),

          // Dynamic Headers Column (3 Tiers)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Tier 1: Super Headers (OEBC / SC / Indent / Grand Total Spans)
              Row(
                children: tier1Spans.map((span) {
                  final title = span['title'] as String;
                  final width = span['width'] as double;
                  final isSc = title.toUpperCase().contains('SC');
                  final isGt = title.toUpperCase().contains('GRAND TOTAL');
                  final isIndent = title.toUpperCase().contains('INDENT');
                  final bg = isGt
                      ? const Color(0xFF059669)
                      : (isIndent
                          ? const Color(0xFF8B5CF6)
                          : (isSc ? const Color(0xFFD97706) : const Color(0xFF2563EB)));
                  return _buildHeaderCell(
                    title,
                    width: width,
                    isSuper: true,
                    bgColor: bg,
                  );
                }).toList(),
              ),

              // Tier 2: Standard Headers (Class 1 ... Class 11, Note 1..5, etc.)
              Row(
                children: tier2Spans.map((span) {
                  final title = span['title'] as String;
                  final width = span['width'] as double;
                  final tier1 = span['tier1'] as String? ?? '';
                  final isSc = tier1.toUpperCase().contains('SC');
                  final isGt = tier1.toUpperCase().contains('GRAND TOTAL');
                  final isIndent = tier1.toUpperCase().contains('INDENT');
                  final bg = isGt
                      ? const Color(0xFF047857)
                      : (isIndent
                          ? const Color(0xFF7C3AED)
                          : (isSc ? const Color(0xFFB45309) : const Color(0xFF1D4ED8)));
                  return _buildHeaderCell(
                    title,
                    width: width,
                    bgColor: bg,
                  );
                }).toList(),
              ),

              // Tier 3: Item Specification & Rate Headers
              Row(
                children: dynCols.map((col) {
                  final isSc = col.tier1Header.toUpperCase().contains('SC');
                  final isGt = col.tier1Header.toUpperCase().contains('GRAND TOTAL');
                  final isIndent = col.tier1Header.toUpperCase().contains('INDENT');
                  final bg = isGt
                      ? const Color(0xFF065F46)
                      : (isIndent
                          ? const Color(0xFF6D28D9)
                          : (isSc ? const Color(0xFF92400E) : const Color(0xFF1E40AF)));
                  final text = col.tier0Rate.isNotEmpty && col.tier0Rate != '0'
                      ? '${col.tier3Header}\n(${col.tier0Rate} pc)'
                      : col.tier3Header;
                  return _buildHeaderCell(
                    text,
                    width: col.columnWidth,
                    isItem: true,
                    fontSize: 10,
                    bgColor: bg,
                  );
                }).toList(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBaseHeaderCell(
    String text, {
    required double width,
    required double height,
  }) {
    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AppTheme.primaryNavy,
        border: Border.all(color: Colors.white24, width: 0.5),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildRateCell(String rateText, {required double width}) {
    return Container(
      width: width,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        border: Border.all(color: Colors.white24, width: 0.5),
      ),
      child: Text(
        rateText,
        style: const TextStyle(
          color: Color(0xFF38BDF8),
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildHeaderCell(
    String text, {
    required double width,
    bool isSuper = false,
    bool isItem = false,
    Color? bgColor,
    double fontSize = 11,
  }) {
    return Container(
      width: width,
      height: isSuper ? 30 : (isItem ? 32 : 26),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bgColor,
        border: Border.all(color: Colors.white24, width: 0.5),
      ),
      child: Tooltip(
        message: text,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: isItem ? 9.5 : fontSize,
            fontWeight: isSuper ? FontWeight.bold : FontWeight.w600,
          ),
          maxLines: isItem ? 2 : 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _buildZoneBanner(
    DynamicZonePieceGroup group,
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
    DynamicZonePieceGroup group,
    DynamicSchoolPieceRow s,
    List<DynamicPieceColumnDefinition> dynCols,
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
            final isIndent = col.type == DynamicPieceColumnType.indentSummary;
            final isCount = col.type == DynamicPieceColumnType.studentCount;
            Color? bg;
            if (isGt) {
              bg = const Color(0xFF10B981).withOpacity(0.12);
            } else if (isIndent) {
              bg = const Color(0xFFF3E8FF);
            } else if (isSc) {
              bg = isCount ? const Color(0xFFFFFBEB) : const Color(0xFFFEF3C7);
            } else {
              bg = isCount ? const Color(0xFFF0F9FF) : null;
            }
            return _buildDataCell(
              col.getSchoolDisplayValue(s),
              width: col.columnWidth,
              isBold: col.type == DynamicPieceColumnType.casteTotal ||
                  col.type == DynamicPieceColumnType.grandTotal ||
                  isIndent,
              bgColor: bg,
              fontSize: 10,
            );
          }),
        ],
      ),
    );
  }

  Widget _buildZoneSubtotalRow(
    DynamicZonePieceGroup group,
    List<DynamicPieceColumnDefinition> dynCols,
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
            final isIndent = col.type == DynamicPieceColumnType.indentSummary;
            Color? bg;
            if (isGt) {
              bg = const Color(0xFF10B981).withOpacity(0.20);
            } else if (isIndent) {
              bg = const Color(0xFFE9D5FF);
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

  Widget _buildDirectorateGodownRow(
    String regionName,
    Map<int, double> godownStocks,
    List<DynamicPieceColumnDefinition> dynCols,
  ) {
    final customName =
        _directorateNames[regionName] ?? 'DIRECTORATE OF ${regionName.toUpperCase()}';
    final totalGodownPieces =
        godownStocks.values.fold<double>(0.0, (sum, val) => sum + val);

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFFAF5FF),
        border: Border(
          top: BorderSide(color: Color(0xFF8B5CF6), width: 1.5),
          bottom: BorderSide(color: Color(0xFF8B5CF6), width: 1.5),
        ),
      ),
      child: Row(
        children: [
          _buildDataCell('🏛️', width: 45, fontSize: 13),
          _buildDataCell(
            'CENTRAL GODOWN\n($regionName Region)',
            width: 200,
            isBold: true,
            fontSize: 10,
            textColor: const Color(0xFF6B21A8),
          ),
          _buildDataCell(
            'Godown Reserve',
            width: 120,
            isBold: true,
            fontSize: 10,
            textColor: const Color(0xFF7C3AED),
          ),
          Container(
            width: 240,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            alignment: Alignment.centerLeft,
            child: InkWell(
              onTap: () => _showEditDirectorateNameDialog(regionName),
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        customName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                          color: Color(0xFF581C87),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.edit_note, size: 16, color: Color(0xFF7C3AED)),
                  ],
                ),
              ),
            ),
          ),
          ...dynCols.map((col) {
            final isGt = col.tier1Header.toUpperCase().contains('GRAND TOTAL');
            final isIndent = col.type == DynamicPieceColumnType.indentSummary;

            String displayVal = '-';
            Color? bg;
            Color? textCol;

            if (isGt) {
              bg = const Color(0xFFD1FAE5);
              textCol = const Color(0xFF065F46);
              displayVal = totalGodownPieces > 0
                  ? totalGodownPieces.round().toString()
                  : '-';
            } else if (isIndent) {
              bg = const Color(0xFFEDE9FE);
              textCol = const Color(0xFF581C87);
              if (col.itemId != null) {
                final pcs = godownStocks[col.itemId] ?? 0.0;
                displayVal = pcs > 0 ? pcs.round().toString() : '-';
              }
            }

            return _buildDataCell(
              displayVal,
              width: col.columnWidth,
              isBold: isGt || isIndent,
              bgColor: bg,
              textColor: textCol,
              fontSize: 10,
            );
          }),
        ],
      ),
    );
  }

  Widget _buildOverallGrandTotalRow(List<DynamicPieceColumnDefinition> dynCols) {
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

  Widget _buildSummarySectionBanner(double totalWidth) {
    return Container(
      width: totalWidth,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        border: Border(
          top: BorderSide(color: Color(0xFF38BDF8), width: 3),
          bottom: BorderSide(color: Color(0xFF38BDF8), width: 1.5),
        ),
      ),
      child: const Row(
        children: [
          Icon(Icons.analytics_outlined, color: Color(0xFF38BDF8), size: 18),
          SizedBox(width: 10),
          Text(
            'STATUTORY ZONE-WISE & REGION-WISE ABSTRACT SUMMARY MATRIX (STUDENTS & PIECES)',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 12.5,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryZoneRow(
    int zoneIndex,
    DynamicZonePieceGroup group,
    List<DynamicPieceColumnDefinition> dynCols,
  ) {
    final isEven = zoneIndex.isEven;
    return Container(
      color: isEven ? const Color(0xFFF8FAFC) : Colors.white,
      child: Row(
        children: [
          _buildDataCell('$zoneIndex', width: 45, isBold: true, fontSize: 11),
          _buildDataCell(
            group.zoneName,
            width: 200,
            isBold: true,
            align: Alignment.centerLeft,
            fontSize: 11,
          ),
          _buildDataCell(
            group.regionName.isNotEmpty ? group.regionName : 'Zone Level',
            width: 120,
            fontSize: 11,
            align: Alignment.center,
          ),
          _buildDataCell(
            '${group.schools.length} Schools • ${group.zoneGrandTotalStudents} Students',
            width: 240,
            align: Alignment.centerLeft,
            fontSize: 10.5,
          ),
          ...dynCols.map((col) {
            final isSc = col.tier1Header.toUpperCase().contains('SC');
            final isGt = col.tier1Header.toUpperCase().contains('GRAND TOTAL');
            Color? bg;
            if (isGt) {
              bg = const Color(0xFF10B981).withValues(alpha: 0.12);
            } else if (isSc) {
              bg = const Color(0xFFFEF3C7);
            } else {
              bg = const Color(0xFFE0F2FE);
            }
            return _buildDataCell(
              col.getZoneDisplayValue(group),
              width: col.columnWidth,
              isBold: false,
              bgColor: bg,
              fontSize: 10,
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSummaryRegionRow(
    String regionName,
    List<DynamicZonePieceGroup> regionZones,
    List<DynamicPieceColumnDefinition> dynCols,
  ) {
    final totalSchools = regionZones.fold<int>(0, (a, b) => a + b.schools.length);
    final totalStudents = regionZones.fold<int>(0, (a, b) => a + b.zoneGrandTotalStudents);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2FF),
        border: Border(
          top: BorderSide(color: Colors.indigo.shade300, width: 1.5),
          bottom: BorderSide(color: Colors.indigo.shade300, width: 1.5),
        ),
      ),
      child: Row(
        children: [
          _buildDataCell(
            '★',
            width: 45,
            isBold: true,
            textColor: Colors.indigo.shade900,
            fontSize: 12,
          ),
          _buildDataCell(
            'REGION TOTAL: ${regionName.toUpperCase()}',
            width: 200,
            isBold: true,
            align: Alignment.centerLeft,
            textColor: Colors.indigo.shade900,
            fontSize: 11.5,
          ),
          _buildDataCell(
            '${regionZones.length} Zones',
            width: 120,
            isBold: true,
            textColor: Colors.indigo.shade900,
            fontSize: 11,
          ),
          _buildDataCell(
            '$totalSchools Schools • $totalStudents Students ($regionName Total)',
            width: 240,
            isBold: true,
            align: Alignment.centerLeft,
            textColor: Colors.indigo.shade900,
            fontSize: 11,
          ),
          ...dynCols.map((col) {
            int sum = 0;
            for (var z in regionZones) {
              final raw = col.getZoneRawValue(z);
              if (raw is num) {
                sum += raw.toInt();
              }
            }
            final isSc = col.tier1Header.toUpperCase().contains('SC');
            final isGt = col.tier1Header.toUpperCase().contains('GRAND TOTAL');
            Color bg;
            if (isGt) {
              bg = const Color(0xFF10B981).withValues(alpha: 0.25);
            } else if (isSc) {
              bg = const Color(0xFFFDE68A);
            } else {
              bg = const Color(0xFFBFDBFE);
            }
            return _buildDataCell(
              sum > 0 ? '$sum' : '-',
              width: col.columnWidth,
              isBold: true,
              bgColor: bg,
              textColor: Colors.indigo.shade900,
              fontSize: 10.5,
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSummaryRegionGodownBufferRow(
    String regionName,
    List<DynamicZonePieceGroup> regionZones,
    List<DynamicPieceColumnDefinition> dynCols,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFEF9C3),
        border: Border(
          bottom: BorderSide(color: Colors.amber.shade600, width: 1.5),
        ),
      ),
      child: Row(
        children: [
          _buildDataCell(
            '🏛️',
            width: 45,
            isBold: true,
            fontSize: 12,
          ),
          _buildDataCell(
            'DIRECTORATE GODOWN',
            width: 200,
            isBold: true,
            align: Alignment.centerLeft,
            textColor: Colors.brown.shade900,
            fontSize: 11.5,
          ),
          _buildDataCell(
            'Buffer Reserve',
            width: 120,
            isBold: true,
            textColor: Colors.brown.shade900,
            fontSize: 11,
          ),
          _buildDataCell(
            'Contingency Buffer (+3.0%) for ${regionName.toUpperCase()}',
            width: 240,
            isBold: true,
            align: Alignment.centerLeft,
            textColor: Colors.brown.shade800,
            fontSize: 10.5,
          ),
          ...dynCols.map((col) {
            int sum = 0;
            for (var z in regionZones) {
              final raw = col.getZoneRawValue(z);
              if (raw is num) {
                sum += raw.toInt();
              }
            }
            final buf = (sum * 0.03).round();
            return _buildDataCell(
              buf > 0 ? '+$buf' : '-',
              width: col.columnWidth,
              isBold: true,
              bgColor: const Color(0xFFFEF08A),
              textColor: Colors.brown.shade900,
              fontSize: 10.5,
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSummaryStateTotalRow(List<DynamicPieceColumnDefinition> dynCols) {
    final res = _reportResult!;
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF1E1B4B),
        border: Border(
          top: BorderSide(color: Color(0xFF6366F1), width: 2),
          bottom: BorderSide(color: Color(0xFF6366F1), width: 2),
        ),
      ),
      child: Row(
        children: [
          _buildDataCell('##', width: 45, textColor: Colors.white, isBold: true),
          _buildDataCell(
            'ALL REGIONS ABSTRACT TOTAL',
            width: 200,
            isBold: true,
            textColor: Colors.white,
            fontSize: 11.5,
          ),
          _buildDataCell(
            '${res.zoneGroups.length} Zones',
            width: 120,
            isBold: true,
            textColor: Colors.white,
            fontSize: 11,
          ),
          _buildDataCell(
            '${res.totalSchools} Schools • ${res.totalBeneficiaries} Beneficiaries',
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
              bgColor: const Color(0xFF312E81),
              fontSize: 10.5,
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
