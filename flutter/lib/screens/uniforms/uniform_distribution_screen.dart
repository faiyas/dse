import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/academic_year_repository.dart';
import '../../repositories/school_repository.dart';
import '../../repositories/student_repository.dart';
import '../../repositories/uniform_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/distribution_template_dialog.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/uniform_section_stepper_header.dart';

class UniformDistributionScreen extends StatefulWidget {
  const UniformDistributionScreen({super.key});

  @override
  State<UniformDistributionScreen> createState() =>
      _UniformDistributionScreenState();
}

class _UniformDistributionScreenState extends State<UniformDistributionScreen> {
  final UniformRepository _repo = UniformRepository();
  final SchoolRepository _schoolRepo = SchoolRepository();
  final AcademicYearRepository _ayRepo = AcademicYearRepository();
  final StudentRepository _studentRepo = StudentRepository();
  final ExcelService _excelService = ExcelService();

  List<UniformDistributionModel> _distributions = [];
  List<UniformDistributionModel> _allDistributions = [];
  List<SchoolItem> _schools = [];
  List<UniformItemModel> _items = [];
  int? _activeAyId;
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  List<AcademicYear> _ayList = [];
  Map<int, String> _itemGenderMap = {};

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
    final items = await _repo.getUniformItems();
    final genderMap = await _repo.getUniformItemGenderMap();

    if (ay != null) {
      _activeAyId = ay.id;
      final dists = await _repo.getUniformDistributions(academicYearId: ay.id);
      final schoolSeen = <int>{};
      final uniqueSchools = schools.where((s) => s.uniformEnabled && schoolSeen.add(s.id)).toList();
      final itemSeen = <int>{};
      final uniqueItems = items.where((i) => itemSeen.add(i.id)).toList();

      setState(() {
        _allDistributions = dists;
        _distributions = _applySearch(dists);
        _schools = uniqueSchools;
        _items = uniqueItems;
        _itemGenderMap = genderMap;
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
    }
  }

  List<UniformDistributionModel> _applySearch(List<UniformDistributionModel> source) {
    if (_searchQuery.isEmpty) return source;
    final q = _searchQuery.toLowerCase();
    return source.where((d) {
      if (d.schoolName.toLowerCase().contains(q)) return true;
      if (d.uniformItemName.toLowerCase().contains(q)) return true;
      return false;
    }).toList();
  }

  String _getItemGenderDynamic(UniformItemModel item) {
    final dbGender = _itemGenderMap[item.id];
    if (dbGender != null && dbGender != 'Unisex') {
      return dbGender;
    }
    final nameLower = item.name.toLowerCase();
    final codeLower = item.code.toLowerCase();
    final descLower = (item.description ?? '').toLowerCase();

    if (nameLower.contains('girl') || codeLower.contains('girl') || descLower.contains('girl')) {
      return 'Girls';
    }
    if (nameLower.contains('boy') || codeLower.contains('boy') || descLower.contains('boy')) {
      return 'Boys';
    }
    return 'Unisex';
  }

  void _showAddDistributionDialog([UniformDistributionModel? existing]) {
    int? selectedSchoolId =
        existing?.schoolId ?? (_schools.isNotEmpty ? _schools.first.id : null);
    List<int> selectedItemIds = existing != null
        ? [existing.uniformItemId]
        : _items.map((i) => i.id).toList();

    int allocationMode = 0; // 0: Uniform, 1: Item-Specific, 2: Caste-Wise (SC/OEBC)

    final targetController = TextEditingController(
      text: existing != null ? existing.targetQty.toString() : '0',
    );
    final oldStockController = TextEditingController(
      text: existing != null ? existing.oldStock.toString() : '0',
    );
    final distController = TextEditingController(
      text: existing != null ? existing.distributedQty.toString() : '0',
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
      final itemDistRecord = _distributions.where((d) => d.schoolId == selectedSchoolId && d.uniformItemId == item.id).firstOrNull;
      final existingTgt = existing?.uniformItemId == item.id ? existing!.targetQty : (itemDistRecord?.targetQty ?? 0);
      final existingOld = existing?.uniformItemId == item.id ? existing!.oldStock : (itemDistRecord?.oldStock ?? 0);
      final existingDist = existing?.uniformItemId == item.id ? existing!.distributedQty : (itemDistRecord?.distributedQty ?? 0);

      itemTargetControllers[item.id] = TextEditingController(text: existingTgt.toString());
      itemOldStockControllers[item.id] = TextEditingController(text: existingOld.toString());
      itemDistControllers[item.id] = TextEditingController(text: existingDist.toString());

      final scTgt = (existingTgt * 0.3).round();
      final oebcTgt = existingTgt - scTgt;
      final scDist = (existingDist * 0.3).round();
      final oebcDist = existingDist - scDist;

      itemScTargetControllers[item.id] = TextEditingController(text: scTgt.toString());
      itemScStockControllers[item.id] = TextEditingController(text: '0');
      itemScDistControllers[item.id] = TextEditingController(text: scDist.toString());

      itemOebcTargetControllers[item.id] = TextEditingController(text: oebcTgt.toString());
      itemOebcStockControllers[item.id] = TextEditingController(text: '0');
      itemOebcDistControllers[item.id] = TextEditingController(text: oebcDist.toString());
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

    int getItemTargetDemand(UniformItemModel item, int boys, int girls, int total) {
      final gender = _getItemGenderDynamic(item);
      if (gender == 'Girls') return girls;
      if (gender == 'Boys') return boys;
      return total;
    }

    String getItemGenderSubtitle(UniformItemModel item, int boys, int girls, int total) {
      final gender = _getItemGenderDynamic(item);
      if (gender == 'Girls') return 'Girls Only ($girls Girls)';
      if (gender == 'Boys') return 'Boys Only ($boys Boys)';
      return 'Unisex / All ($total Total)';
    }

    String getItemCasteBreakdownText(UniformItemModel item, int scB, int scG, int oebcB, int oebcG) {
      final gender = _getItemGenderDynamic(item);
      if (gender == 'Girls') {
        return 'Caste Splitting (Girls): SC Girls: $scG | OEBC Girls: $oebcG (Total Girls: ${scG + oebcG})';
      } else if (gender == 'Boys') {
        return 'Caste Splitting (Boys): SC Boys: $scB | OEBC Boys: $oebcB (Total Boys: ${scB + oebcB})';
      } else {
        return 'Caste Splitting (Unisex): SC: ${scB + scG} (B:$scB, G:$scG) | OEBC: ${oebcB + oebcG} (B:$oebcB, G:$oebcG)';
      }
    }

    if (_schools.isEmpty || _items.isEmpty || _activeAyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No uniform-participating schools found for this session.'),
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
        final uClasses = targetSchool?.uniformClasses?.trim();
        final allowedClasses = (uClasses != null && uClasses.isNotEmpty && uClasses.toLowerCase() != 'all')
            ? uClasses.split(',').map((c) => c.trim().toLowerCase()).toSet()
            : null;

        final activeRows = allowedClasses != null
            ? rows.where((r) => allowedClasses.contains(r.className.toLowerCase())).toList()
            : rows;

        int totalB = 0;
        int totalG = 0;
        int total = 0;
        int scB = 0;
        int scG = 0;
        int oebcB = 0;
        int oebcG = 0;

        for (var r in activeRows) {
          totalB += r.boysCount;
          totalG += r.girlsCount;
          total += r.totalStudents;

          for (var entry in r.casteCounts.entries) {
            final catId = entry.key;
            final cat = casteCats.where((c) => c.id == catId).firstOrNull;
            final isSc = cat != null && (cat.code.toUpperCase() == 'SC' || cat.name.toUpperCase().contains('SCHEDULED'));
            final b = entry.value['boys'] ?? 0;
            final g = entry.value['girls'] ?? 0;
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
          schoolCensusRows = activeRows;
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

            for (var item in _items) {
              final itemDemand = getItemTargetDemand(item, totalB, totalG, total);
              final oldStk = int.tryParse(itemOldStockControllers[item.id]?.text ?? '') ?? 0;
              final net = (itemDemand - oldStk) > 0 ? (itemDemand - oldStk) : 0;
              itemTargetControllers[item.id]?.text = itemDemand.toString();
              itemDistControllers[item.id]?.text = net.toString();

              final gender = _getItemGenderDynamic(item);
              final isGirls = gender == 'Girls';
              final isBoys = gender == 'Boys';

              final scDemand = isGirls ? scG : (isBoys ? scB : (scB + scG));
              final oebcDemand = isGirls ? oebcG : (isBoys ? oebcB : (oebcB + oebcG));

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
            if (selectedSchoolId != null && schoolCensusRows.isEmpty && !isCensusLoading && existing == null) {
              fetchClassWiseCensus(selectedSchoolId!, setDialogState);
            }
          });

          final selectedSchool = _schools.where((s) => s.id == selectedSchoolId).firstOrNull;

          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.inventory_2, color: AppTheme.primaryNavy),
                const SizedBox(width: 8),
                Text(
                  existing == null
                      ? 'Log / Batch Log Uniform Distribution'
                      : 'Edit Distribution Record',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 620,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(6),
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
                                color: Colors.blue,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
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
                                    color: AppTheme.successGreen.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'Total: $totalCensusDemand (Boys: $totalBoysCount, Girls: $totalGirlsCount)',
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
                                        '${r.className}: ${r.totalStudents} (B:${r.boysCount}, G:${r.girlsCount})',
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
                    // Garment Items Selection Header with Expand/Collapse Arrow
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
                                  'Garment Items Selection (${selectedItemIds.length}/${_items.length} selected)',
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
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text(
                                    'Choose All Items',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => setDialogState(() => selectedItemIds = []),
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text(
                                    'Clear',
                                    style: TextStyle(fontSize: 11, color: Colors.red),
                                  ),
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
                              item.name,
                              style: TextStyle(
                                fontSize: 11,
                                color: isSelected ? Colors.white : Colors.black87,
                              ),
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
                          labelText: 'Target Required Sets (Demand)*',
                          helperText: 'Auto-derived from class-wise student census',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: distController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Newly Dispatched & Distributed Sets*',
                          helperText: 'Direct fulfillment from central warehouse',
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
                        final subtitle = getItemGenderSubtitle(item, totalBoysCount, totalGirlsCount, totalCensusDemand);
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
                                      subtitle,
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
                                      decoration: const InputDecoration(
                                        labelText: 'Target Demand',
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: itemDistControllers[item.id],
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        labelText: 'Dispatched Sets',
                                        isDense: true,
                                      ),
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
                      // Allocation Mode 2: Caste-Wise Allocation Breakdown (SC vs OEBC)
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
                              const SizedBox(height: 10),
                              // SC Category Sub-Card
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
                                    const Text(
                                      '🔹 Scheduled Caste (SC) Beneficiaries Allocation',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.blue),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: itemScTargetControllers[item.id],
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(labelText: 'SC Target', isDense: true),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: TextField(
                                            controller: itemScDistControllers[item.id],
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(labelText: 'SC Dispatched', isDense: true),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              // OEBC Category Sub-Card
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
                                    const Text(
                                      '🔸 OEBC / General Category Beneficiaries Allocation',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.orange),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: itemOebcTargetControllers[item.id],
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(labelText: 'OEBC Target', isDense: true),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: TextField(
                                            controller: itemOebcDistControllers[item.id],
                                            keyboardType: TextInputType.number,
                                            decoration: const InputDecoration(labelText: 'OEBC Dispatched', isDense: true),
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
                    final selectedItemNames = _items
                        .where((i) => selectedItemIds.contains(i.id))
                        .map((i) => i.name)
                        .join(', ');
                    final totalAllocated = oldStock + dist;
                    final deficit = target - totalAllocated;

                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (cctx) => AlertDialog(
                        title: Row(
                          children: [
                            Icon(
                              deficit > 0 ? Icons.warning_amber_rounded : Icons.inventory,
                              color: deficit > 0 ? Colors.amber.shade800 : AppTheme.primaryNavy,
                            ),
                            const SizedBox(width: 8),
                            const Text('Confirm Batch Uniform Allocation'),
                          ],
                        ),
                        content: SizedBox(
                          width: 460,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Target School: ${selectedSchool?.name ?? ''} (${selectedSchool?.udiseCode ?? ''})',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 6),
                              Text('Selected Items: $selectedItemNames'),
                              const Divider(height: 16),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Class-Wise Census Total:'),
                                  Text('$totalCensusDemand Students', style: const TextStyle(fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Target Required Demand:'),
                                  Text('$target Sets', style: const TextStyle(fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Opening Stock at School:'),
                                  Text('$oldStock Sets', style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Newly Dispatched & Allocated:'),
                                  Text(
                                    '$dist Sets',
                                    style: const TextStyle(color: AppTheme.successGreen, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                              if (deficit > 0) ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.red.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: Colors.red.shade300),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.error_outline, color: Colors.red, size: 20),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '⚠️ STOCK SHORTAGE WARNING: Total allocation ($totalAllocated sets) is $deficit sets short of required demand ($target sets). $deficit sets will remain PENDING.',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.red,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(cctx, false),
                            child: const Text('Cancel'),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: deficit > 0 ? Colors.amber.shade800 : AppTheme.primaryNavy,
                            ),
                            onPressed: () => Navigator.pop(cctx, true),
                            child: Text(deficit > 0 ? 'Proceed Despite Shortage' : 'Confirm & Save'),
                          ),
                        ],
                      ),
                    );

                    if (confirmed == true) {
                      for (var itemId in selectedItemIds) {
                        await _repo.saveUniformDistribution(
                          academicYearId: _activeAyId!,
                          schoolId: selectedSchoolId!,
                          uniformItemId: itemId,
                          targetQty: target,
                          oldStock: oldStock,
                          distributedQty: dist,
                        );
                      }
                      if (mounted) Navigator.pop(ctx);
                      _loadData();
                    }
                  } else if (allocationMode == 1) {
                    // Item-Specific Confirmation
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (cctx) => AlertDialog(
                        title: const Row(
                          children: [
                            Icon(Icons.checklist_rtl, color: AppTheme.primaryNavy),
                            SizedBox(width: 8),
                            Text('Confirm Item-Specific Quantities Allocation'),
                          ],
                        ),
                        content: SizedBox(
                          width: 480,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Target School: ${selectedSchool?.name ?? ''} (${selectedSchool?.udiseCode ?? ''})',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              const Divider(height: 16),
                              ..._items.where((i) => selectedItemIds.contains(i.id)).map((item) {
                                final tgt = int.tryParse(itemTargetControllers[item.id]?.text ?? '') ?? 0;
                                final ostk = int.tryParse(itemOldStockControllers[item.id]?.text ?? '') ?? 0;
                                final d = int.tryParse(itemDistControllers[item.id]?.text ?? '') ?? 0;
                                final def = tgt - (ostk + d);
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.name,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                        ),
                                      ),
                                      Text(
                                        'Tgt: $tgt | Stock: $ostk | Dist: $d ${def > 0 ? "(Deficit: $def)" : ""}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: def > 0 ? Colors.red : AppTheme.successGreen,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(cctx, false),
                            child: const Text('Cancel'),
                          ),
                          ElevatedButton(
                            onPressed: () => Navigator.pop(cctx, true),
                            child: const Text('Confirm & Save All Items'),
                          ),
                        ],
                      ),
                    );

                    if (confirmed == true) {
                      for (var itemId in selectedItemIds) {
                        final tgt = int.tryParse(itemTargetControllers[itemId]?.text ?? '') ?? 0;
                        final ostk = int.tryParse(itemOldStockControllers[itemId]?.text ?? '') ?? 0;
                        final d = int.tryParse(itemDistControllers[itemId]?.text ?? '') ?? 0;

                        await _repo.saveUniformDistribution(
                          academicYearId: _activeAyId!,
                          schoolId: selectedSchoolId!,
                          uniformItemId: itemId,
                          targetQty: tgt,
                          oldStock: ostk,
                          distributedQty: d,
                        );
                      }
                      if (mounted) Navigator.pop(ctx);
                      _loadData();
                    }
                  } else {
                    // Caste-Wise Allocation Confirmation
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (cctx) => AlertDialog(
                        title: const Row(
                          children: [
                            Icon(Icons.pie_chart, color: Colors.purple),
                            SizedBox(width: 8),
                            Text('Confirm Caste-Wise Allocation (SC vs OEBC)'),
                          ],
                        ),
                        content: SizedBox(
                          width: 520,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Target School: ${selectedSchool?.name ?? ''} (${selectedSchool?.udiseCode ?? ''})',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              const Divider(height: 16),
                              ..._items.where((i) => selectedItemIds.contains(i.id)).map((item) {
                                final scT = int.tryParse(itemScTargetControllers[item.id]?.text ?? '') ?? 0;
                                final scD = int.tryParse(itemScDistControllers[item.id]?.text ?? '') ?? 0;
                                final oebcT = int.tryParse(itemOebcTargetControllers[item.id]?.text ?? '') ?? 0;
                                final oebcD = int.tryParse(itemOebcDistControllers[item.id]?.text ?? '') ?? 0;
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(item.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text('SC Category: $scD / $scT sets', style: const TextStyle(fontSize: 11, color: Colors.blue)),
                                          Text('OEBC Category: $oebcD / $oebcT sets', style: const TextStyle(fontSize: 11, color: Colors.orange)),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(cctx, false),
                            child: const Text('Cancel'),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.purple.shade800),
                            onPressed: () => Navigator.pop(cctx, true),
                            child: const Text('Confirm & Save Caste Allocation'),
                          ),
                        ],
                      ),
                    );

                    if (confirmed == true) {
                      for (var itemId in selectedItemIds) {
                        final scT = int.tryParse(itemScTargetControllers[itemId]?.text ?? '') ?? 0;
                        final scS = int.tryParse(itemScStockControllers[itemId]?.text ?? '') ?? 0;
                        final scD = int.tryParse(itemScDistControllers[itemId]?.text ?? '') ?? 0;

                        final oebcT = int.tryParse(itemOebcTargetControllers[itemId]?.text ?? '') ?? 0;
                        final oebcS = int.tryParse(itemOebcStockControllers[itemId]?.text ?? '') ?? 0;
                        final oebcD = int.tryParse(itemOebcDistControllers[itemId]?.text ?? '') ?? 0;

                        final totalTgt = scT + oebcT;
                        final totalStk = scS + oebcS;
                        final totalDist = scD + oebcD;

                        await _repo.saveUniformDistribution(
                          academicYearId: _activeAyId!,
                          schoolId: selectedSchoolId!,
                          uniformItemId: itemId,
                          targetQty: totalTgt,
                          oldStock: totalStk,
                          distributedQty: totalDist,
                        );
                      }
                      if (mounted) Navigator.pop(ctx);
                      _loadData();
                    }
                  }
                },
                label: Text(
                  existing == null ? 'Save & Auto-Allocate' : 'Update Record',
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showDeleteDialog(UniformDistributionModel dist) {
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
          'Delete distribution record for "${dist.schoolName}" - ${dist.uniformItemName}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _repo.deleteUniformDistribution(dist.id);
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
            const UniformSectionStepperHeader(
              activeTab: AppTab.uniformDistribution,
            ),
            const SizedBox(height: 12),
            ExcelActionToolbar(
              title: 'Uniform Distribution Excel Operations',
              onGenerateTemplate: () async {
                final mode = await DistributionTemplateDialog.show(
                  context,
                  title: 'Download Uniform Distribution Template',
                  schemeName: 'Uniforms',
                );
                if (mode == null) return '';
                return await _excelService.generateUniformDistributionsTemplate(
                  allocationMode: mode,
                );
              },
              onImportExcel: (path) =>
                  _excelService.importUniformDistributionsFromExcel(path),
              onExportData: () =>
                  _excelService.exportUniformDistributionsToExcel(),
              onRefresh: _loadData,
            ),
            const SizedBox(height: 12),
            AppDataTable<UniformDistributionModel>(
              isLoading: _isLoading,
              data: _distributions,
              shrinkWrap: true,
              minTableHeight: 480,
              dataRowMinHeight: 58,
              dataRowMaxHeight: 76,
              headingRowHeight: 50,
              searchHint: 'Search school name, uniform item, shoe, bag...',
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
                AppDataTableColumn<UniformDistributionModel>(
                  label: 'S.No',
                  builder: (d) => Text(
                    '${_distributions.indexOf(d) + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ),
                AppDataTableColumn<UniformDistributionModel>(
                  label: 'School Name',
                  builder: (d) => Text(
                    d.schoolName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
                AppDataTableColumn<UniformDistributionModel>(
                  label: 'Item Name',
                  builder: (d) => Text(
                    d.uniformItemName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn<UniformDistributionModel>(
                  label: 'Target Demand',
                  builder: (d) => Text(
                    '${d.targetQty} units',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn<UniformDistributionModel>(
                  label: 'Distributed / Delivered',
                  builder: (d) => Text(
                    '${d.distributedQty} units',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.successGreen,
                    ),
                  ),
                ),
                AppDataTableColumn<UniformDistributionModel>(
                  label: 'Pending Balance',
                  builder: (d) {
                    final pending = d.pendingQty;
                    return Chip(
                      label: Text(
                        '$pending sets pending',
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
                AppDataTableColumn<UniformDistributionModel>(
                  label: 'Actions',
                  builder: (d) => Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.edit,
                          color: Colors.indigo,
                          size: 18,
                        ),
                        tooltip: 'Edit Distribution',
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
            const UniformSectionFooterNav(
              currentTab: AppTab.uniformDistribution,
            ),
          ],
        ),
      ),
    );
  }
}
