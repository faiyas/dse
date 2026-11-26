import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/app_theme.dart';
import '../../../providers/navigation_provider.dart';
import '../../../repositories/academic_year_repository.dart';
import '../../../repositories/school_repository.dart';
import '../../../repositories/student_repository.dart';
import '../../../repositories/textbook_repository.dart';
import '../../../services/excel_service.dart';
import '../../../widgets/app_data_table.dart';
import '../../../widgets/distribution_template_dialog.dart';
import '../../../widgets/excel_action_toolbar.dart';
import '../../../widgets/ncert_section_stepper_header.dart';

class NcertDistributionScreen extends StatefulWidget {
  const NcertDistributionScreen({super.key});

  @override
  State<NcertDistributionScreen> createState() =>
      _NcertDistributionScreenState();
}

class _NcertDistributionScreenState extends State<NcertDistributionScreen> {
  final TextbookRepository _repo = TextbookRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();
  final StudentRepository _studentRepo = StudentRepository();
  final ExcelService _excelService = ExcelService();

  List<TextbookDistributionModel> _distributions = [];
  List<TextbookDistributionModel> _allDistributions = [];
  List<SchoolItem> _schools = [];
  List<TextbookItemModel> _books = [];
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

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final ays = await _ayRepo.getAllAcademicYears();
    final ay = await _ayRepo.getActiveAcademicYear() ?? ays.firstOrNull;
    final schools = await _schoolRepo.getSchools();
    final books = await _repo.getTextbooks(
      syllabusFilter: 'NCERT',
      includeCrossSyllabusForNcert: true,
    );

    if (ay != null) {
      _activeAyId = ay.id;
      _activeAyName = ay.name;
      final dists = await _repo.getTextbookDistributions(
        academicYearId: ay.id,
        syllabusFilter: 'NCERT',
        includeCrossSyllabusForNcert: true,
      );
      setState(() {
        _allDistributions = dists;
        _distributions = _applySearch(dists);
        _schools = schools.where((s) => s.ncertEnabled).toList();
        _books = books;
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
    }
  }

  List<TextbookDistributionModel> _applySearch(List<TextbookDistributionModel> source) {
    var result = source;
    // Stream filter
    if (_streamFilter != 'All Streams') {
      final sf = _streamFilter.toLowerCase();
      result = result.where((d) {
        return (d.className ?? '').toLowerCase().contains(sf);
      }).toList();
    }
    // Text search
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      result = result.where((d) {
        if (d.schoolName.toLowerCase().contains(q)) return true;
        if (d.textbookName.toLowerCase().contains(q)) return true;
        if ((d.className ?? '').toLowerCase().contains(q)) return true;
        return false;
      }).toList();
    }
    return result;
  }

  void _showAddDistributionDialog([TextbookDistributionModel? existing]) {
    int? selectedSchoolId =
        existing?.schoolId ?? (_schools.isNotEmpty ? _schools.first.id : null);
    List<int> selectedBookIds = existing != null
        ? [existing.textbookId]
        : _books.map((b) => b.id).toList();

    int allocationMode = 0; // 0: All Titles, 1: Title-Specific, 2: Distribute Caste-Wise

    final targetController = TextEditingController(
      text: existing != null ? (existing.scBeneficiaries + existing.oebcBeneficiaries).toString() : '100',
    );
    final scController = TextEditingController(
      text: existing != null ? existing.scBeneficiaries.toString() : '50',
    );
    final oebcController = TextEditingController(
      text: existing != null ? existing.oebcBeneficiaries.toString() : '50',
    );
    final distController = TextEditingController(
      text: existing != null ? existing.distributedQuantity.toString() : '100',
    );

    final Map<int, TextEditingController> itemTargetControllers = {};
    final Map<int, TextEditingController> itemDistControllers = {};
    final Map<int, TextEditingController> itemScTargetControllers = {};
    final Map<int, TextEditingController> itemScDistControllers = {};
    final Map<int, TextEditingController> itemOebcTargetControllers = {};
    final Map<int, TextEditingController> itemOebcDistControllers = {};

    for (var book in _books) {
      final existingRecord = _distributions.where((d) => d.schoolId == selectedSchoolId && d.textbookId == book.id).firstOrNull;
      final existingTgt = existing?.textbookId == book.id ? (existing!.scBeneficiaries + existing.oebcBeneficiaries) : ((existingRecord?.scBeneficiaries ?? 0) + (existingRecord?.oebcBeneficiaries ?? 0));
      final existingDist = existing?.textbookId == book.id ? existing!.distributedQuantity : (existingRecord?.distributedQuantity ?? 0);
      final existingSc = existing?.textbookId == book.id ? existing!.scBeneficiaries : (existingRecord?.scBeneficiaries ?? (existingTgt * 0.3).round());
      final existingOebc = existing?.textbookId == book.id ? existing!.oebcBeneficiaries : (existingRecord?.oebcBeneficiaries ?? (existingTgt - existingSc));

      itemTargetControllers[book.id] = TextEditingController(text: existingTgt.toString());
      itemDistControllers[book.id] = TextEditingController(text: existingDist.toString());
      itemScTargetControllers[book.id] = TextEditingController(text: existingSc.toString());
      itemScDistControllers[book.id] = TextEditingController(text: existingSc.toString());
      itemOebcTargetControllers[book.id] = TextEditingController(text: existingOebc.toString());
      itemOebcDistControllers[book.id] = TextEditingController(text: existingOebc.toString());
    }

    List<StudentCountRow> schoolCensusRows = [];
    bool isCensusLoading = false;
    int totalBoysCount = 0;
    int totalGirlsCount = 0;
    int totalCensusDemand = 0;
    int totalScCount = 0;
    int totalOebcCount = 0;

    if (_schools.isEmpty || _books.isEmpty || _activeAyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Schools, NCERT books, and active session must be set.'),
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
        final nClasses = targetSchool?.ncertClasses?.trim();
        final allowedClasses = (nClasses != null && nClasses.isNotEmpty && nClasses.toLowerCase() != 'all')
            ? nClasses.split(',').map((c) => c.trim().toLowerCase()).toSet()
            : null;

        final activeRows = allowedClasses != null
            ? rows.where((r) => allowedClasses.contains(r.className.toLowerCase())).toList()
            : rows;

        int totalB = 0;
        int totalG = 0;
        int total = 0;
        int sc = 0;
        int oebc = 0;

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
              sc += (b + g);
            } else {
              oebc += (b + g);
            }
          }
        }

        setDialogState(() {
          schoolCensusRows = activeRows;
          totalBoysCount = totalB;
          totalGirlsCount = totalG;
          totalCensusDemand = total;
          totalScCount = sc;
          totalOebcCount = oebc;
          isCensusLoading = false;

          if (existing == null) {
            targetController.text = total > 0 ? total.toString() : '100';
            scController.text = sc > 0 ? sc.toString() : (int.parse(targetController.text) * 0.3).round().toString();
            oebcController.text = oebc > 0 ? oebc.toString() : (int.parse(targetController.text) - int.parse(scController.text)).toString();
            distController.text = targetController.text;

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

            Map<String, int> getTbRegionCounts(TextbookItemModel b, String rName) {
              if (b.electiveRegionCounts != null && b.electiveRegionCounts!.isNotEmpty) {
                try {
                  final decoded = jsonDecode(b.electiveRegionCounts!);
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
                'class_11': b.class11Count,
                'class_11_acc': b.class11AccCount,
                'class_12': b.class12Count,
                'class_12_acc': b.class12AccCount,
              };
            }

            for (var book in _books) {
              int itemDemand = 0;
              int itemSc = 0;
              int itemOebc = 0;

              if (book.isElective && !isRegionEligible(book.electiveRegions, schoolRegion)) {
                itemDemand = 0;
                itemSc = 0;
                itemOebc = 0;
              } else {
                final bClassId = book.classLevelId;
                final bApp = (book.applicableClasses ?? '').toLowerCase();
                final bName = book.className.toLowerCase();
                final matchingRows = rows.where((r) {
                  if (r.classLevelId == bClassId) return true;
                  final rName = r.className.toLowerCase();
                  if (bApp.contains(rName)) return true;
                  if ((bName.contains('11') || bApp.contains('11')) &&
                      (rName == 'class 11' || rName == '11' || rName == 'xi')) return true;
                  if ((bName.contains('12') || bApp.contains('12')) &&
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

                final isC11 = bName.contains('11') || bApp.contains('11');
                final isC12 = bName.contains('12') || bApp.contains('12');
                final isAcc = book.name.toLowerCase().contains('accountan') ||
                    book.subject.toLowerCase().contains('accountan') ||
                    bName.contains('acc') ||
                    bApp.contains('acc');

                final regCounts = getTbRegionCounts(book, schoolRegion);
                final rC11 = regCounts['class_11'] ?? book.class11Count;
                final rC11Acc = regCounts['class_11_acc'] ?? book.class11AccCount;
                final rC12 = regCounts['class_12'] ?? book.class12Count;
                final rC12Acc = regCounts['class_12_acc'] ?? book.class12AccCount;

                if (isC11 && (rC11 > 0 || rC11Acc > 0)) {
                  final tot = rC11 + rC11Acc;
                  final ratio = isAcc ? (rC11Acc / tot) : (rC11 / tot);
                  itemDemand = (bTotal * ratio).round();
                  itemSc = (bSc * ratio).round();
                  itemOebc = (bOebc * ratio).round();
                } else if (isC12 && (rC12 > 0 || rC12Acc > 0)) {
                  final tot = rC12 + rC12Acc;
                  final ratio = isAcc ? (rC12Acc / tot) : (rC12 / tot);
                  itemDemand = (bTotal * ratio).round();
                  itemSc = (bSc * ratio).round();
                  itemOebc = (bOebc * ratio).round();
                } else {
                  itemDemand = bTotal;
                  itemSc = bSc;
                  itemOebc = bOebc;
                }
              }

              itemTargetControllers[book.id]?.text = itemDemand.toString();
              itemDistControllers[book.id]?.text = itemDemand.toString();
              itemScTargetControllers[book.id]?.text = itemSc.toString();
              itemScDistControllers[book.id]?.text = itemSc.toString();
              itemOebcTargetControllers[book.id]?.text = itemOebc.toString();
              itemOebcDistControllers[book.id]?.text = itemOebc.toString();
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
            if (schoolCensusRows.isEmpty && !isCensusLoading && selectedSchoolId != null) {
              fetchClassWiseCensus(selectedSchoolId!, setDialogState);
            }
          });

          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.menu_book, color: AppTheme.primaryNavy),
                const SizedBox(width: 10),
                Text(
                  existing == null
                      ? 'Log / Batch Log NCERT Distribution'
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

                    // Target School Selector
                    const Text(
                      'Target School Search & Selection (Code / Name)*',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<int>(
                      initialValue: selectedSchoolId,
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search, size: 18),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: _schools
                          .map(
                            (s) => DropdownMenuItem(
                              value: s.id,
                              child: Text(
                                '${s.name} (${s.udiseCode})',
                                overflow: TextOverflow.ellipsis,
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

                    // Class-Wise Student Census Demand banner
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Row(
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
                            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                          else
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppTheme.successGreen.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'Total: $totalCensusDemand (SC: $totalScCount, OEBC: $totalOebcCount)',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.successGreen,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Allocation Mode Segments
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => setDialogState(() => allocationMode = 0),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: allocationMode == 0 ? AppTheme.primaryNavy : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '1. Textbook All Items',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: allocationMode == 0 ? Colors.white : AppTheme.textMain,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              onTap: () => setDialogState(() => allocationMode = 1),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: allocationMode == 1 ? AppTheme.primaryNavy : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '2. Item-Specific',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: allocationMode == 1 ? Colors.white : AppTheme.textMain,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              onTap: () => setDialogState(() => allocationMode = 2),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: allocationMode == 2 ? AppTheme.primaryNavy : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '3. Distribute Caste-Wise',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: allocationMode == 2 ? Colors.white : AppTheme.textMain,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Textbook Items Selection Header with Expand/Collapse Arrow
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
                                  'Textbook Items Selection (${selectedBookIds.length}/${_books.length} selected)',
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
                                  onPressed: () => setDialogState(() => selectedBookIds = _books.map((b) => b.id).toList()),
                                  child: const Text('Choose All Items', style: TextStyle(fontSize: 11)),
                                ),
                                TextButton(
                                  onPressed: () => setDialogState(() => selectedBookIds.clear()),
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
                        runSpacing: 6,
                        children: _books.map((b) {
                          final isSelected = selectedBookIds.contains(b.id);
                          final isCross = b.isCrossSyllabusEligible || b.syllabus.contains('Samacheer');
                          return FilterChip(
                            label: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${b.name} (${b.code})',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isSelected ? Colors.white : Colors.black87,
                                  ),
                                ),
                                if (isCross) ...[
                                  const SizedBox(width: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: Colors.amber.shade200,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                    child: Text(
                                      'SAMACHEER',
                                      style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            selected: isSelected,
                            selectedColor: AppTheme.primaryNavy,
                            checkmarkColor: Colors.white,
                            onSelected: (val) {
                              setDialogState(() {
                                if (val) selectedBookIds.add(b.id); else selectedBookIds.remove(b.id);
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 14),

                    // Inputs based on Allocation Mode
                    if (allocationMode == 0) ...[
                      TextField(
                        controller: targetController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Target Required Copies (Demand)*',
                          helperText: 'Auto-derived from class-wise student census',
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: distController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Newly Dispatched Copies*',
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
                      ..._books.where((b) => selectedBookIds.contains(b.id)).map((book) {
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
                                      book.name,
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text('(${book.code})', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                  const Spacer(),
                                  Text(
                                    '${book.className}',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.indigo),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: itemTargetControllers[book.id],
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(labelText: 'Target Demand', isDense: true),
                                      onChanged: (_) => setDialogState(() {}),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: itemDistControllers[book.id],
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(labelText: 'Newly Dispatched', isDense: true),
                                      onChanged: (_) => setDialogState(() {}),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
                    ] else if (allocationMode == 2) ...[
                      const Text(
                        'Caste-Wise Beneficiaries Distribution (SC & OEBC/General):',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primaryNavy),
                      ),
                      const SizedBox(height: 8),
                      ..._books.where((b) => selectedBookIds.contains(b.id)).map((book) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.teal.shade100),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${book.name} (${book.code}) - ${book.className}',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.primaryNavy),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: itemScDistControllers[book.id],
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(labelText: 'SC Dispatched', isDense: true),
                                      onChanged: (_) => setDialogState(() {}),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: itemOebcDistControllers[book.id],
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(labelText: 'OEBC Dispatched', isDense: true),
                                      onChanged: (_) => setDialogState(() {}),
                                    ),
                                  ),
                                ],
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
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryNavy),
                onPressed: () async {
                  if (selectedSchoolId == null || selectedBookIds.isEmpty) return;

                  if (allocationMode == 0) {
                    final target = int.tryParse(targetController.text.trim()) ?? 0;
                    final dist = int.tryParse(distController.text.trim()) ?? 0;
                    final sc = (target * 0.3).round();
                    final oebc = target - sc;

                    for (var bookId in selectedBookIds) {
                      final book = _books.where((b) => b.id == bookId).firstOrNull;
                      final isCross = (book?.syllabus.contains('Samacheer') ?? false) || (book?.isCrossSyllabusEligible ?? false);
                      await _repo.saveTextbookDistribution(
                        academicYearId: _activeAyId!,
                        schoolId: selectedSchoolId!,
                        textbookId: bookId,
                        scBeneficiaries: sc,
                        oebcBeneficiaries: oebc,
                        oldStock: 0,
                        distributedQuantity: dist,
                        crossSyllabus: isCross,
                      );
                    }
                  } else if (allocationMode == 1) {
                    for (var bookId in selectedBookIds) {
                      final tgt = int.tryParse(itemTargetControllers[bookId]?.text ?? '') ?? 0;
                      final dist = int.tryParse(itemDistControllers[bookId]?.text ?? '') ?? 0;
                      final sc = (tgt * 0.3).round();
                      final oebc = tgt - sc;
                      final book = _books.where((b) => b.id == bookId).firstOrNull;
                      final isCross = (book?.syllabus.contains('Samacheer') ?? false) || (book?.isCrossSyllabusEligible ?? false);

                      await _repo.saveTextbookDistribution(
                        academicYearId: _activeAyId!,
                        schoolId: selectedSchoolId!,
                        textbookId: bookId,
                        scBeneficiaries: sc,
                        oebcBeneficiaries: oebc,
                        oldStock: 0,
                        distributedQuantity: dist,
                        crossSyllabus: isCross,
                      );
                    }
                  } else if (allocationMode == 2) {
                    for (var bookId in selectedBookIds) {
                      final sc = int.tryParse(itemScDistControllers[bookId]?.text ?? '') ?? 0;
                      final oebc = int.tryParse(itemOebcDistControllers[bookId]?.text ?? '') ?? 0;
                      final dist = sc + oebc;
                      final book = _books.where((b) => b.id == bookId).firstOrNull;
                      final isCross = (book?.syllabus.contains('Samacheer') ?? false) || (book?.isCrossSyllabusEligible ?? false);

                      await _repo.saveTextbookDistribution(
                        academicYearId: _activeAyId!,
                        schoolId: selectedSchoolId!,
                        textbookId: bookId,
                        scBeneficiaries: sc,
                        oebcBeneficiaries: oebc,
                        oldStock: 0,
                        distributedQuantity: dist,
                        crossSyllabus: isCross,
                      );
                    }
                  }

                  if (mounted) Navigator.pop(ctx);
                  _loadData();
                },
                label: const Text('Save & Auto-Allocate'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showDeleteDialog(TextbookDistributionModel dist) {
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
          'Delete NCERT distribution record for "${dist.schoolName}" - ${dist.textbookName}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _repo.deleteTextbookDistribution(dist.id);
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
    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const NcertSectionStepperHeader(
              activeTab: AppTab.ncertDistribution,
            ),
            const SizedBox(height: 12),
            ExcelActionToolbar(
              title: 'NCERT Distribution Excel Operations',
              onGenerateTemplate: () async {
                final mode = await DistributionTemplateDialog.show(
                  context,
                  title: 'Download NCERT Distribution Template',
                  schemeName: 'NCERT Textbooks',
                );
                if (mode == null) return '';
                return await _excelService.generateTextbookDistributionsTemplate(
                  syllabusFilter: 'NCERT',
                  allocationMode: mode,
                );
              },
              onImportExcel: (path) =>
                  _excelService.importTextbookDistributionsFromExcel(path),
              onExportData: () =>
                  _excelService.exportTextbookDistributionsToExcel(syllabusFilter: 'NCERT'),
              onRefresh: _loadData,
              onGenerateVocationalTemplate: () =>
                  _excelService.generateVocationalRequirementsTemplate(),
              onImportVocationalExcel: (path) =>
                  _excelService.importVocationalRequirementsFromExcel(
                    path,
                    academicYearId: _activeAyId,
                  ),
            ),
            const SizedBox(height: 8),
            // Stream filter chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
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
            AppDataTable<TextbookDistributionModel>(
              isLoading: _isLoading,
              data: _distributions,
              shrinkWrap: true,
              minTableHeight: 480,
              dataRowMinHeight: 58,
              dataRowMaxHeight: 76,
              headingRowHeight: 50,
              searchHint: 'Search school name, NCERT book title...',
              onSearchChanged: (q) => setState(() {
                _searchQuery = q;
                _distributions = _applySearch(_allDistributions);
              }),
              headerAction: ElevatedButton.icon(
                onPressed: () => _showAddDistributionDialog(),
                icon: const Icon(Icons.add),
                label: const Text('Log / Batch Log Distribution'),
              ),
              columns: [
                AppDataTableColumn<TextbookDistributionModel>(
                  label: 'S.No',
                  builder: (d) => Text(
                    '${_distributions.indexOf(d) + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ),
                AppDataTableColumn<TextbookDistributionModel>(
                  label: 'School Name',
                  builder: (d) => Text(
                    d.schoolName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
                AppDataTableColumn<TextbookDistributionModel>(
                  label: 'Book Title',
                  builder: (d) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Text(
                            d.textbookName,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          if (d.crossSyllabus || d.syllabus == 'Samacheer') ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade100,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: Colors.amber.shade700),
                              ),
                              child: Text(
                                'SAMACHEER - LANGUAGE',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        'Syllabus: ${d.syllabus} • Rate: ₹ ${d.rate.toStringAsFixed(2)}',
                        style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
                AppDataTableColumn<TextbookDistributionModel>(
                  label: 'Target Demand',
                  builder: (d) => Text(
                    '${d.targetQuantity} copies',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn<TextbookDistributionModel>(
                  label: 'Distributed / Delivered',
                  builder: (d) => Text(
                    '${d.distributedQuantity} copies',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.successGreen,
                    ),
                  ),
                ),
                AppDataTableColumn<TextbookDistributionModel>(
                  label: 'Pending Balance',
                  builder: (d) {
                    final pending = d.pendingQuantity;
                    return Chip(
                      label: Text(
                        '$pending copies pending',
                        style: TextStyle(
                          fontSize: 11,
                          color: pending > 0 ? Colors.white : Colors.black87,
                        ),
                      ),
                      backgroundColor: pending > 0
                          ? Colors.red
                          : Colors.green.shade100,
                    );
                  },
                ),
                AppDataTableColumn<TextbookDistributionModel>(
                  label: 'Actions',
                  builder: (d) => Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.edit,
                          color: Colors.indigo,
                          size: 18,
                        ),
                        tooltip: 'Edit Record',
                        onPressed: () => _showAddDistributionDialog(d),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete,
                          color: Colors.red,
                          size: 18,
                        ),
                        tooltip: 'Delete Record',
                        onPressed: () => _showDeleteDialog(d),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const NcertSectionFooterNav(
              currentTab: AppTab.ncertDistribution,
            ),
          ],
        ),
      ),
    );
  }
}
