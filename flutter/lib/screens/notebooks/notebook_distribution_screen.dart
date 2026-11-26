import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../repositories/notebook_repository.dart';
import '../../repositories/school_repository.dart';
import '../../repositories/student_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/distribution_template_dialog.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/notebook_section_stepper_header.dart';

class NotebookDistributionScreen extends StatefulWidget {
  final String? fixedType; // 'Cursive' or 'Exercise' or null
  const NotebookDistributionScreen({super.key, this.fixedType});

  @override
  State<NotebookDistributionScreen> createState() =>
      _NotebookDistributionScreenState();
}

class _NotebookDistributionScreenState
    extends State<NotebookDistributionScreen> {
  final NotebookRepository _repo = NotebookRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();
  final StudentRepository _studentRepo = StudentRepository();
  final ExcelService _excelService = ExcelService();

  List<NotebookDistributionModel> _distributions = [];
  List<NotebookDistributionModel> _allDistributions = [];
  List<SchoolItem> _schools = [];
  List<NotebookItemModel> _items = [];
  int? _activeAyId;
  String _activeAyName = '';
  bool _isLoading = true;
  String _searchQuery = '';
  String _streamFilter = 'All Streams';

  static const List<String> _streamOptions = [
    'All Streams',
    'Class 11',
    'Class 11 (Acc)',
    'Class 12',
    'Class 12 (Acc)',
  ];

  String _typeFilter = 'All'; // 'All', 'Exercise', 'Cursive'

  @override
  void initState() {
    super.initState();
    if (widget.fixedType != null) {
      _typeFilter = widget.fixedType!;
    }
    _loadData();
  }

  List<AcademicYear> _ayList = [];

  Future<void> _loadData([int? ayId]) async {
    setState(() => _isLoading = true);
    final ays = await _ayRepo.getAllAcademicYears();
    _ayList = ays;
    AcademicYear? ay;
    if (ayId != null) {
      ay = ays.where((y) => y.id == ayId).firstOrNull;
    }
    ay ??= await _ayRepo.getActiveAcademicYear() ?? ays.firstOrNull;
    final schools = await _schoolRepo.getSchools();
    final items = await _repo.getNotebookItems();

    if (ay != null) {
      _activeAyId = ay.id;
      _activeAyName = ay.name;
      final dists = await _repo.getNotebookDistributions(
        academicYearId: ay.id,
      );
      final schoolSeen = <int>{};
      final uniqueSchools = schools.where((s) {
        return (s.cursiveNotebookEnabled || s.exerciseNotebookEnabled) && schoolSeen.add(s.id);
      }).toList();
      final itemSeen = <int>{};
      final uniqueItems = items.where((i) => itemSeen.add(i.id)).toList();

      setState(() {
        _allDistributions = dists;
        _distributions = _applySearch(dists);
        _schools = uniqueSchools;
        _items = uniqueItems;
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
    }
  }

  List<NotebookDistributionModel> _applySearch(List<NotebookDistributionModel> source) {
    var result = source;
    // Type filter
    if (_typeFilter != 'All') {
      final tf = _typeFilter.toLowerCase();
      result = result.where((d) => d.notebookType.toLowerCase().contains(tf)).toList();
    }
    // Stream filter — match against notebookName (e.g. 'Class 11 Exercise Notebook')
    if (_streamFilter != 'All Streams') {
      final sf = _streamFilter.toLowerCase();
      result = result.where((d) {
        return d.notebookName.toLowerCase().contains(sf);
      }).toList();
    }
    // Search
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      result = result.where((d) {
        if (d.schoolName.toLowerCase().contains(q)) return true;
        if (d.notebookName.toLowerCase().contains(q)) return true;
        if (d.notebookType.toLowerCase().contains(q)) return true;
        return false;
      }).toList();
    }
    return result;
  }

  void _showAddDistributionDialog([NotebookDistributionModel? existing]) {
    int? selectedSchoolId =
        existing?.schoolId ?? (_schools.isNotEmpty ? _schools.first.id : null);
    List<int> selectedItemIds = existing != null
        ? [existing.notebookItemId]
        : _items.map((i) => i.id).toList();

    int allocationMode = 0; // 0: Uniform, 1: Item-Specific, 2: Caste-Wise (SC/OEBC)

    final targetController = TextEditingController(
      text: existing != null ? existing.targetQuantity.toString() : '0',
    );
    final oldStockController = TextEditingController(
      text: existing != null ? existing.oldStock.toString() : '0',
    );
    final distController = TextEditingController(
      text: existing != null ? existing.distributedQuantity.toString() : '0',
    );

    final Map<int, TextEditingController> itemTargetControllers = {};
    final Map<int, TextEditingController> itemOldStockControllers = {};
    final Map<int, TextEditingController> itemDistControllers = {};

    final Map<int, TextEditingController> itemScTargetControllers = {};
    final Map<int, TextEditingController> itemScStockControllers = {};
    final Map<int, TextEditingController> itemScDistControllers = {};

    final Map<int, TextEditingController> itemOebcTargetControllers = {};
    final Map<int, TextEditingController> itemOebcStockControllers = {};
    final Map<int, TextEditingController> itemOebcDistControllers = {};

    for (var item in _items) {
      final existingRecord = _distributions.where((d) => d.schoolId == selectedSchoolId && d.notebookItemId == item.id).firstOrNull;
      final existingTgt = existing?.notebookItemId == item.id ? existing!.targetQuantity : (existingRecord?.targetQuantity ?? 0);
      final existingOld = existing?.notebookItemId == item.id ? existing!.oldStock : (existingRecord?.oldStock ?? 0);
      final existingDist = existing?.notebookItemId == item.id ? existing!.distributedQuantity : (existingRecord?.distributedQuantity ?? 0);

      final existingSc = existing?.notebookItemId == item.id ? existing!.scBeneficiaries : (existingRecord?.scBeneficiaries ?? (existingTgt * 0.3).round());
      final existingOebc = existing?.notebookItemId == item.id ? existing!.oebcBeneficiaries : (existingRecord?.oebcBeneficiaries ?? (existingTgt - existingSc));

      itemTargetControllers[item.id] = TextEditingController(text: existingTgt.toString());
      itemOldStockControllers[item.id] = TextEditingController(text: existingOld.toString());
      itemDistControllers[item.id] = TextEditingController(text: existingDist.toString());

      itemScTargetControllers[item.id] = TextEditingController(text: existingSc.toString());
      itemScStockControllers[item.id] = TextEditingController(text: '0');
      itemScDistControllers[item.id] = TextEditingController(text: (existingDist * 0.3).round().toString());

      itemOebcTargetControllers[item.id] = TextEditingController(text: existingOebc.toString());
      itemOebcStockControllers[item.id] = TextEditingController(text: '0');
      itemOebcDistControllers[item.id] = TextEditingController(text: (existingDist - (existingDist * 0.3).round()).toString());
    }

    List<StudentCountRow> schoolCensusRows = [];
    bool isCensusLoading = false;
    int totalBoysCount = 0;
    int totalGirlsCount = 0;
    int totalCensusDemand = 0;
    int totalScBoys = 0;
    int totalScGirls = 0;
    int totalOebcBoys = 0;
    int totalOebcGirls = 0;

    if (_schools.isEmpty || _items.isEmpty || _activeAyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No notebook-participating schools found for this session.'),
        ),
      );
      return;
    }

    Future<void> fetchClassWiseCensus(int schoolId, void Function(void Function()) setDialogState) async {
      setDialogState(() => isCensusLoading = true);
      try {
        final rows = await _studentRepo.getStudentCountsForSchool(
          schoolId: schoolId,
          academicYearId: _activeAyId!,
        );
        final casteCats = await _studentRepo.getCasteCategories();

        final targetSchool = _schools.where((s) => s.id == schoolId).firstOrNull;
        String? nbClasses;
        if (widget.fixedType == 'Cursive') {
          nbClasses = targetSchool?.cursiveNotebookClasses?.trim();
        } else if (widget.fixedType == 'Exercise') {
          nbClasses = targetSchool?.exerciseNotebookClasses?.trim();
        } else {
          final c1 = targetSchool?.cursiveNotebookClasses?.trim() ?? '';
          final c2 = targetSchool?.exerciseNotebookClasses?.trim() ?? '';
          nbClasses = c1.isNotEmpty ? (c2.isNotEmpty ? '$c1, $c2' : c1) : c2;
        }

        final allowedClasses = (nbClasses != null && nbClasses.isNotEmpty && nbClasses.toLowerCase() != 'all')
            ? nbClasses.split(',').map((c) => c.trim().toLowerCase()).toSet()
            : null;

        final activeRows = allowedClasses != null
            ? rows.where((r) {
                final rName = r.className.toLowerCase();
                if (allowedClasses.contains(rName)) return true;
                if ((rName == 'class 11' || rName == '11' || rName == 'xi') &&
                    allowedClasses.any((c) => c.contains('11'))) return true;
                if ((rName == 'class 12' || rName == '12' || rName == 'xii') &&
                    allowedClasses.any((c) => c.contains('12'))) return true;
                return false;
              }).toList()
            : rows;

        int totalB = 0;
        int totalG = 0;
        int total = 0;
        int scB = 0;
        int scG = 0;
        int oebcB = 0;
        int oebcG = 0;

        for (var r in activeRows) {
          totalB += r.boysCount.toInt();
          totalG += r.girlsCount.toInt();
          total += r.totalStudents.toInt();

          for (var entry in r.casteCounts.entries) {
            final catId = entry.key;
            final cat = casteCats.where((c) => c.id == catId).firstOrNull;
            final isSc = cat != null && (cat.code.toUpperCase() == 'SC' || cat.name.toUpperCase().contains('SCHEDULED'));
            final b = (entry.value['boys'] as num? ?? 0).toInt();
            final g = (entry.value['girls'] as num? ?? 0).toInt();
            if (isSc) {
              scB += b;
              scG += g;
            } else {
              oebcB += b;
              oebcG += g;
            }
          }
        }

        setDialogState(() {
          schoolCensusRows = rows;
          totalBoysCount = totalB;
          totalGirlsCount = totalG;
          totalCensusDemand = total;
          totalScBoys = scB;
          totalScGirls = scG;
          totalOebcBoys = oebcB;
          totalOebcGirls = oebcG;
          isCensusLoading = false;

          if (existing == null) {
            targetController.text = total > 0 ? total.toString() : '100';
            final oldStock = int.tryParse(oldStockController.text) ?? 0;
            final netDispatch = (total - oldStock) > 0 ? (total - oldStock) : 0;
            distController.text = netDispatch > 0 ? netDispatch.toString() : targetController.text;

            final schoolRegion = targetSchool?.regionName ?? '';

            bool isRegionEligible(String? elecRegs, String rName) {
              final r = (elecRegs ?? 'All Regions').trim();
              if (r.isEmpty || r.toLowerCase().contains('all')) return true;
              final rLower = rName.toLowerCase().trim();
              final norm = r.toLowerCase();
              if (rLower.contains('puducherry') || rLower.contains('pondicherry')) {
                return norm.contains('puducherry') || norm.contains('pondicherry') || norm.contains('pdy');
              }
              if (rLower.contains('karaikal')) return norm.contains('karaikal') || norm.contains('kkl');
              if (rLower.contains('mahe')) return norm.contains('mahe') || norm.contains('mah');
              if (rLower.contains('yanam')) return norm.contains('yanam') || norm.contains('ynm');
              return norm.contains(rLower);
            }

            Map<String, int> getNbRegionCounts(NotebookItemModel nb, String rName) {
              if (nb.electiveRegionCounts != null && nb.electiveRegionCounts!.isNotEmpty) {
                try {
                  final decoded = jsonDecode(nb.electiveRegionCounts!);
                  if (decoded is Map) {
                    final rLower = rName.toLowerCase().trim();
                    for (var entry in decoded.entries) {
                      final kLower = entry.key.toString().toLowerCase().trim();
                      final matches = (rLower.contains('puducherry') && (kLower.contains('puducherry') || kLower.contains('pondicherry'))) ||
                          (rLower.contains('karaikal') && kLower.contains('karaikal')) ||
                          (rLower.contains('mahe') && kLower.contains('mahe')) ||
                          (rLower.contains('yanam') && kLower.contains('yanam')) ||
                          kLower == rLower;
                      if (matches && entry.value is Map) {
                        final v = entry.value as Map;
                        return {
                          'class_11': (v['class_11'] as num? ?? v['11'] as num? ?? 0).toInt(),
                          'class_11_acc': (v['class_11_acc'] as num? ?? v['11_acc'] as num? ?? 0).toInt(),
                          'class_12': (v['class_12'] as num? ?? v['12'] as num? ?? 0).toInt(),
                          'class_12_acc': (v['class_12_acc'] as num? ?? v['12_acc'] as num? ?? 0).toInt(),
                        };
                      }
                    }
                  }
                } catch (_) {}
              }
              return {
                'class_11': nb.class11Count,
                'class_11_acc': nb.class11AccCount,
                'class_12': nb.class12Count,
                'class_12_acc': nb.class12AccCount,
              };
            }

            for (var item in _items) {
              if (item.isElective && !isRegionEligible(item.electiveRegions, schoolRegion)) {
                itemTargetControllers[item.id]?.text = '0';
                itemDistControllers[item.id]?.text = '0';
                itemScTargetControllers[item.id]?.text = '0';
                itemScDistControllers[item.id]?.text = '0';
                itemOebcTargetControllers[item.id]?.text = '0';
                itemOebcDistControllers[item.id]?.text = '0';
                continue;
              }

              final itemClassId = item.classLevelId;
              final itemApp = (item.applicableClasses ?? '').toLowerCase();
              final itemClass = item.className.toLowerCase();
              final matchingRows = activeRows.where((r) {
                if (r.classLevelId == itemClassId) return true;
                final rName = r.className.toLowerCase();
                if (itemApp.contains(rName)) return true;
                if ((itemClass.contains('11') || itemApp.contains('11')) &&
                    (rName == 'class 11' || rName == '11' || rName == 'xi')) return true;
                if ((itemClass.contains('12') || itemApp.contains('12')) &&
                    (rName == 'class 12' || rName == '12' || rName == 'xii')) return true;
                return false;
              }).toList();

              int bTotal = 0;
              int bSc = 0;
              int bOebc = 0;
              for (var r in matchingRows) {
                bTotal += r.totalStudents.toInt();
                for (var entry in r.casteCounts.entries) {
                  final catId = entry.key;
                  final cat = casteCats.where((c) => c.id == catId).firstOrNull;
                  final isScCat = cat != null && (cat.code.toUpperCase() == 'SC' || cat.name.toUpperCase().contains('SCHEDULED'));
                  final sum = ((entry.value['boys'] as num? ?? 0) + (entry.value['girls'] as num? ?? 0)).toInt();
                  if (isScCat) bSc += sum; else bOebc += sum;
                }
              }

              final isC11 = itemClass.contains('11') || itemApp.contains('11');
              final isC12 = itemClass.contains('12') || itemApp.contains('12');
              final isAcc = item.name.toLowerCase().contains('accountan') ||
                  item.rulingType.toLowerCase().contains('accountan') ||
                  item.name.toLowerCase().contains('acc') ||
                  item.rulingType.toLowerCase().contains('acc') ||
                  itemClass.contains('acc') ||
                  itemApp.contains('acc');
              final isDiary = item.name.toLowerCase().contains('diary') || item.rulingType.toLowerCase().contains('diary');

              final regCounts = getNbRegionCounts(item, schoolRegion);
              final rC11 = regCounts['class_11'] ?? item.class11Count;
              final rC11Acc = regCounts['class_11_acc'] ?? item.class11AccCount;
              final rC12 = regCounts['class_12'] ?? item.class12Count;
              final rC12Acc = regCounts['class_12_acc'] ?? item.class12AccCount;

              int itemDemand = bTotal;
              int scDemand = bSc;
              int oebcDemand = bOebc;

              if (isC11 && (rC11 > 0 || rC11Acc > 0) && !isDiary) {
                final tot = rC11 + rC11Acc;
                final ratio = isAcc ? (rC11Acc / tot) : (rC11 / tot);
                itemDemand = (bTotal * ratio).round();
                scDemand = (bSc * ratio).round();
                oebcDemand = (bOebc * ratio).round();
              } else if (isC12 && (rC12 > 0 || rC12Acc > 0) && !isDiary) {
                final tot = rC12 + rC12Acc;
                final ratio = isAcc ? (rC12Acc / tot) : (rC12 / tot);
                itemDemand = (bTotal * ratio).round();
                scDemand = (bSc * ratio).round();
                oebcDemand = (bOebc * ratio).round();
              }

              final oldStk = int.tryParse(itemOldStockControllers[item.id]?.text ?? '') ?? 0;
              final net = (itemDemand - oldStk) > 0 ? (itemDemand - oldStk) : 0;
              itemTargetControllers[item.id]?.text = itemDemand.toString();
              itemDistControllers[item.id]?.text = net.toString();
              itemScTargetControllers[item.id]?.text = scDemand.toString();
              itemScDistControllers[item.id]?.text = scDemand.toString();
              itemOebcTargetControllers[item.id]?.text = oebcDemand.toString();
              itemOebcDistControllers[item.id]?.text = oebcDemand.toString();
            }
          }
        });
      } catch (_) {
        setDialogState(() => isCensusLoading = false);
      }
    }

    bool isItemsExpanded = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (selectedSchoolId != null && schoolCensusRows.isEmpty && !isCensusLoading) {
              fetchClassWiseCensus(selectedSchoolId!, setDialogState);
            }
          });

          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.book, color: AppTheme.primaryNavy),
                const SizedBox(width: 8),
                Text(
                  existing == null
                      ? 'Log / Batch Log Notebook Distribution'
                      : 'Edit Distribution Entry',
                ),
              ],
            ),
            content: SizedBox(
              width: 640,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Warehouse inventory tracking banner
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.blue.shade200),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.warehouse, color: Colors.blue, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Central Warehouse Inventory: Live Stock Allocation & Tracking Active',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.blue,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Target School Search & Selection (Code / Name)*',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                    const SizedBox(height: 4),
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: selectedSchoolId,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search, size: 18),
                        hintText: 'Search by UDISE Code or School Name...',
                      ),
                      items: _schools
                          .map(
                            (s) => DropdownMenuItem(
                              value: s.id,
                              child: Text(
                                '${s.name} (${s.udiseCode})',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() {
                            selectedSchoolId = val;
                            schoolCensusRows = [];
                          });
                          fetchClassWiseCensus(val, setDialogState);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    // Live Class-Wise Census Summary Card
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.groups, size: 16, color: AppTheme.primaryNavy),
                                  SizedBox(width: 6),
                                  Text(
                                    'Class-Wise Student Census Demand',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: AppTheme.primaryNavy,
                                    ),
                                  ),
                                ],
                              ),
                              if (isCensusLoading)
                                const SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppTheme.successGreen.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'Total: $totalCensusDemand (SC: ${totalScBoys + totalScGirls}, OEBC: ${totalOebcBoys + totalOebcGirls})',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.successGreen,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (schoolCensusRows.isEmpty && !isCensusLoading)
                            const Text(
                              'No student census logged for this school yet.',
                              style: TextStyle(fontSize: 11, color: Colors.grey),
                            )
                          else
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: schoolCensusRows
                                  .where((r) => r.totalStudents > 0)
                                  .map(
                                    (r) => Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(color: Colors.grey.shade300),
                                      ),
                                      child: Text(
                                        '${r.className}: ${r.totalStudents} Students',
                                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // 3-Option Quantity Allocation Mode Selector
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.indigo.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.indigo.shade200),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: ChoiceChip(
                              label: const Center(
                                child: Text(
                                  '1. Uniform All Items',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ),
                              selected: allocationMode == 0,
                              selectedColor: AppTheme.primaryNavy,
                              labelStyle: TextStyle(color: allocationMode == 0 ? Colors.white : Colors.indigo.shade900),
                              onSelected: (_) => setDialogState(() => allocationMode = 0),
                            ),
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: ChoiceChip(
                              label: const Center(
                                child: Text(
                                  '2. Item-Specific',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ),
                              selected: allocationMode == 1,
                              selectedColor: AppTheme.primaryNavy,
                              labelStyle: TextStyle(color: allocationMode == 1 ? Colors.white : Colors.indigo.shade900),
                              onSelected: (_) => setDialogState(() => allocationMode = 1),
                            ),
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: ChoiceChip(
                              label: const Center(
                                child: Text(
                                  '3. Distribute Caste-Wise',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ),
                              selected: allocationMode == 2,
                              selectedColor: AppTheme.primaryNavy,
                              labelStyle: TextStyle(color: allocationMode == 2 ? Colors.white : Colors.indigo.shade900),
                              onSelected: (_) => setDialogState(() => allocationMode = 2),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Notebook Items Selection Header with Expand/Collapse Arrow
                    InkWell(
                      onTap: () => setDialogState(() => isItemsExpanded = !isItemsExpanded),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.indigo.shade50.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.indigo.shade100),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  isItemsExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                                  color: AppTheme.primaryNavy,
                                  size: 22,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Notebook Items Selection (${selectedItemIds.length}/${_items.length} selected)',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: AppTheme.primaryNavy,
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                TextButton(
                                  onPressed: () => setDialogState(
                                    () => selectedItemIds = _items.map((i) => i.id).toList(),
                                  ),
                                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                  child: const Text(
                                    'Choose All Items',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => setDialogState(() => selectedItemIds = []),
                                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                  child: const Text('Clear', style: TextStyle(fontSize: 11, color: Colors.red)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (isItemsExpanded) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: _items.map((item) {
                          final isSelected = selectedItemIds.contains(item.id);
                          return FilterChip(
                            label: Text(
                              '${item.name} (${item.code})',
                              style: TextStyle(fontSize: 11, color: isSelected ? Colors.white : Colors.black87),
                            ),
                            selected: isSelected,
                            selectedColor: AppTheme.primaryNavy,
                            checkmarkColor: Colors.white,
                            visualDensity: VisualDensity.compact,
                            onSelected: (val) {
                              setDialogState(() {
                                if (val) {
                                  selectedItemIds.add(item.id);
                                } else {
                                  selectedItemIds.remove(item.id);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (allocationMode == 0) ...[
                      TextField(
                        controller: targetController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Target Required Notebooks (Demand)*',
                          helperText: 'Auto-derived from class-wise student census',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: distController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Newly Dispatched Notebooks*',
                          helperText: 'Direct fulfillment from central warehouse inventory',
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                    ] else if (allocationMode == 1) ...[
                      const Text(
                        'Item-Specific Quantities Breakdown:',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primaryNavy),
                      ),
                      const SizedBox(height: 8),
                      ..._items.where((i) => selectedItemIds.contains(i.id)).map((item) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.indigo.shade100),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryNavy,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      item.name,
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text('(${item.code})', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.indigo.shade50,
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: Colors.indigo.shade200),
                                    ),
                                    child: Text(
                                      'All Students ($totalCensusDemand Total)',
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.indigo.shade800),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: itemTargetControllers[item.id],
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(labelText: 'Target Demand', isDense: true),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: itemDistControllers[item.id],
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(labelText: 'Dispatched Notebooks', isDense: true),
                                      onChanged: (_) => setDialogState(() {}),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
                    ] else ...[
                      const Text(
                        'Caste-Wise Allocation Breakdown (SC vs OEBC Category):',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primaryNavy),
                      ),
                      const SizedBox(height: 8),
                      ..._items.where((i) => selectedItemIds.contains(i.id)).map((item) {
                        final scT = int.tryParse(itemScTargetControllers[item.id]?.text ?? '') ?? 0;
                        final scD = int.tryParse(itemScDistControllers[item.id]?.text ?? '') ?? 0;
                        final oebcT = int.tryParse(itemOebcTargetControllers[item.id]?.text ?? '') ?? 0;
                        final oebcD = int.tryParse(itemOebcDistControllers[item.id]?.text ?? '') ?? 0;
                        final totalTgt = scT + oebcT;
                        final totalDist = scD + oebcD;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.purple.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.purple.shade800,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      item.name,
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text('(${item.code})', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                  const Spacer(),
                                  Text(
                                    'Combined Total: $totalTgt Demand | $totalDist Dispatched',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.purple),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade50,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.blue.shade200),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.star, size: 12, color: Colors.blue.shade800),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Scheduled Caste (SC) Beneficiaries Allocation',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.blue.shade900,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: itemScTargetControllers[item.id],
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(labelText: 'SC Target', isDense: true),
                                            onChanged: (_) => setDialogState(() {}),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: TextField(
                                            controller: itemScDistControllers[item.id],
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(labelText: 'SC Dispatched', isDense: true),
                                            onChanged: (_) => setDialogState(() {}),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.orange.shade50,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.orange.shade200),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.star, size: 12, color: Colors.orange.shade800),
                                        const SizedBox(width: 4),
                                        Text(
                                          'OEBC / General Category Beneficiaries Allocation',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.orange.shade900,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: itemOebcTargetControllers[item.id],
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(labelText: 'OEBC Target', isDense: true),
                                            onChanged: (_) => setDialogState(() {}),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: TextField(
                                            controller: itemOebcDistControllers[item.id],
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(labelText: 'OEBC Dispatched', isDense: true),
                                            onChanged: (_) => setDialogState(() {}),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.check_circle_outline, size: 16),
                onPressed: () async {
                  if (selectedSchoolId == null || selectedItemIds.isEmpty) return;

                  if (allocationMode == 0) {
                    final target = int.tryParse(targetController.text.trim()) ?? 0;
                    final oldStock = int.tryParse(oldStockController.text.trim()) ?? 0;
                    final dist = int.tryParse(distController.text.trim()) ?? 0;
                    final sc = (target * 0.3).round();
                    final oebc = target - sc;

                    for (var itemId in selectedItemIds) {
                      await _repo.saveNotebookDistribution(
                        academicYearId: _activeAyId!,
                        schoolId: selectedSchoolId!,
                        notebookItemId: itemId,
                        scBeneficiaries: sc,
                        oebcBeneficiaries: oebc,
                        oldStock: oldStock,
                        distributedQuantity: dist,
                      );
                    }
                    if (mounted) Navigator.pop(ctx);
                    _loadData();
                  } else if (allocationMode == 1) {
                    for (var itemId in selectedItemIds) {
                      final tgt = int.tryParse(itemTargetControllers[itemId]?.text ?? '') ?? 0;
                      final ostk = int.tryParse(itemOldStockControllers[itemId]?.text ?? '') ?? 0;
                      final d = int.tryParse(itemDistControllers[itemId]?.text ?? '') ?? 0;
                      final sc = (tgt * 0.3).round();
                      final oebc = tgt - sc;

                      await _repo.saveNotebookDistribution(
                        academicYearId: _activeAyId!,
                        schoolId: selectedSchoolId!,
                        notebookItemId: itemId,
                        scBeneficiaries: sc,
                        oebcBeneficiaries: oebc,
                        oldStock: ostk,
                        distributedQuantity: d,
                      );
                    }
                    if (mounted) Navigator.pop(ctx);
                    _loadData();
                  } else {
                    for (var itemId in selectedItemIds) {
                      final scT = int.tryParse(itemScTargetControllers[itemId]?.text ?? '') ?? 0;
                      final scS = int.tryParse(itemScStockControllers[itemId]?.text ?? '') ?? 0;
                      final scD = int.tryParse(itemScDistControllers[itemId]?.text ?? '') ?? 0;

                      final oebcT = int.tryParse(itemOebcTargetControllers[itemId]?.text ?? '') ?? 0;
                      final oebcS = int.tryParse(itemOebcStockControllers[itemId]?.text ?? '') ?? 0;
                      final oebcD = int.tryParse(itemOebcDistControllers[itemId]?.text ?? '') ?? 0;

                      final totalStk = scS + oebcS;
                      final totalDist = scD + oebcD;

                      await _repo.saveNotebookDistribution(
                        academicYearId: _activeAyId!,
                        schoolId: selectedSchoolId!,
                        notebookItemId: itemId,
                        scBeneficiaries: scT,
                        oebcBeneficiaries: oebcT,
                        oldStock: totalStk,
                        distributedQuantity: totalDist,
                      );
                    }
                    if (mounted) Navigator.pop(ctx);
                    _loadData();
                  }
                },
                label: Text(existing == null ? 'Save Entry' : 'Update Entry'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showDeleteDialog(NotebookDistributionModel item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning, color: Colors.red),
            SizedBox(width: 10),
            Text('Confirm Delete'),
          ],
        ),
        content: Text(
          'Delete distribution record for ${item.schoolName} (${item.notebookName})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _repo.deleteNotebookDistribution(item.id);
              if (mounted) Navigator.pop(ctx);
              _loadData();
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.fixedType != null
        ? '${widget.fixedType} Notebook Distribution Registry'
        : 'Notebook Distribution Registry';

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const NotebookSectionStepperHeader(
              activeTab: AppTab.notebookDistribution,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.primaryNavy,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.menu_book, color: Colors.white),
                  const SizedBox(width: 12),
                  Text(
                    'Session: $_activeAyName • $title',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ExcelActionToolbar(
              title: widget.fixedType != null
                  ? '${widget.fixedType} Distribution Excel Operations'
                  : 'Notebook Distribution Excel Operations',
              onGenerateTemplate: () async {
                final mode = await DistributionTemplateDialog.show(
                  context,
                  title: 'Download Notebook Distribution Template',
                  schemeName: 'Notebooks',
                );
                if (mode == null) return '';
                return await _excelService.generateNotebookDistributionsTemplate(
                  typeFilter: widget.fixedType,
                  allocationMode: mode,
                );
              },
              onImportExcel: (path) =>
                  _excelService.importNotebookDistributionsFromExcel(path),
              onExportData: () =>
                  _excelService.exportNotebookDistributionsToExcel(),
              onRefresh: _loadData,
            ),
            const SizedBox(height: 8),
            // Scheme Type & Stream Filter Chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  const Icon(Icons.collections_bookmark_outlined, size: 14, color: AppTheme.primaryNavy),
                  const SizedBox(width: 6),
                  const Text('Scheme:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy)),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: Text('All Types', style: TextStyle(fontSize: 11, color: _typeFilter == 'All' ? Colors.white : null)),
                    selected: _typeFilter == 'All',
                    onSelected: (_) => setState(() {
                      _typeFilter = 'All';
                      _distributions = _applySearch(_allDistributions);
                    }),
                    selectedColor: AppTheme.primaryNavy,
                    checkmarkColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: Text('📘 Exercise', style: TextStyle(fontSize: 11, color: _typeFilter == 'Exercise' ? Colors.white : null)),
                    selected: _typeFilter == 'Exercise',
                    onSelected: (_) => setState(() {
                      _typeFilter = 'Exercise';
                      _distributions = _applySearch(_allDistributions);
                    }),
                    selectedColor: const Color(0xFF0284C7),
                    checkmarkColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: Text('✍️ Cursive', style: TextStyle(fontSize: 11, color: _typeFilter == 'Cursive' ? Colors.white : null)),
                    selected: _typeFilter == 'Cursive',
                    onSelected: (_) => setState(() {
                      _typeFilter = 'Cursive';
                      _distributions = _applySearch(_allDistributions);
                    }),
                    selectedColor: const Color(0xFF0D9488),
                    checkmarkColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  const SizedBox(width: 16),
                  const Icon(Icons.layers_outlined, size: 14, color: Colors.grey),
                  const SizedBox(width: 6),
                  const Text('Stream:', style: TextStyle(fontSize: 11, color: Colors.grey)),
                  const SizedBox(width: 6),
                  ..._streamOptions.map((opt) {
                    final isSelected = _streamFilter == opt;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(opt, style: TextStyle(fontSize: 11, color: isSelected ? Colors.white : null)),
                        selected: isSelected,
                        onSelected: (_) => setState(() {
                          _streamFilter = opt;
                          _distributions = _applySearch(_allDistributions);
                        }),
                        selectedColor: AppTheme.primaryNavy,
                        checkmarkColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppDataTable<NotebookDistributionModel>(
              isLoading: _isLoading,
              data: _distributions,
              shrinkWrap: true,
              minTableHeight: 480,
              dataRowMinHeight: 58,
              dataRowMaxHeight: 76,
              headingRowHeight: 50,
              searchHint: 'Search by school, notebook title...',
              onSearchChanged: (q) => setState(() {
                _searchQuery = q;
                _distributions = _applySearch(_allDistributions);
              }),
              headerAction: ElevatedButton.icon(
                onPressed: () => _showAddDistributionDialog(),
                icon: const Icon(Icons.add),
                label: const Text('Log Notebook Distribution'),
              ),
              columns: [
                AppDataTableColumn<NotebookDistributionModel>(
                  label: 'S.No',
                  builder: (item) => Text(
                    '${_distributions.indexOf(item) + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ),
                AppDataTableColumn<NotebookDistributionModel>(
                  label: 'Scheme / Type',
                  builder: (item) {
                    final isCur = item.notebookType.toLowerCase().contains('cursive');
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: isCur ? const Color(0xFFDCFCE7) : const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: isCur ? const Color(0xFF86EFAC) : const Color(0xFFBAE6FD)),
                      ),
                      child: Text(
                        isCur ? '✍️ CURSIVE' : '📘 EXERCISE',
                        style: TextStyle(
                          color: isCur ? const Color(0xFF166534) : const Color(0xFF0369A1),
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    );
                  },
                ),
                AppDataTableColumn<NotebookDistributionModel>(
                  label: 'School Name',
                  builder: (item) => Text(
                    item.schoolName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn<NotebookDistributionModel>(
                  label: 'Notebook Item',
                  builder: (item) => Text(
                    item.notebookName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
                AppDataTableColumn<NotebookDistributionModel>(
                  label: 'Target Demand',
                  isNumeric: true,
                  builder: (item) => Text('${item.targetQuantity} books'),
                ),
                AppDataTableColumn<NotebookDistributionModel>(
                  label: 'Net Demand',
                  isNumeric: true,
                  builder: (item) => Text(
                    '${item.netProcurementQuantity} books',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.indigo,
                    ),
                  ),
                ),
                AppDataTableColumn<NotebookDistributionModel>(
                  label: 'Pending Balance',
                  isNumeric: true,
                  builder: (item) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: item.pendingQuantity > 0
                          ? Colors.red.shade50
                          : Colors.green.shade50,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '${item.pendingQuantity} books',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: item.pendingQuantity > 0
                            ? Colors.red.shade800
                            : Colors.green.shade800,
                      ),
                    ),
                  ),
                ),
                AppDataTableColumn<NotebookDistributionModel>(
                  label: 'Actions',
                  builder: (item) => Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.edit,
                          color: Colors.indigo,
                          size: 18,
                        ),
                        tooltip: 'Edit Entry',
                        onPressed: () => _showAddDistributionDialog(item),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete,
                          color: Colors.red,
                          size: 18,
                        ),
                        tooltip: 'Delete Entry',
                        onPressed: () => _showDeleteDialog(item),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const NotebookSectionFooterNav(
              currentTab: AppTab.notebookDistribution,
            ),
          ],
        ),
      ),
    );
  }
}
