import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../database/database_helper.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/master_dropdown_repository.dart';
import '../../repositories/notebook_repository.dart';
import '../../repositories/student_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/notebook_section_stepper_header.dart';

class _RegionCountEntry {
  String region;
  final TextEditingController class11Controller;
  final TextEditingController class11AccController;
  final TextEditingController class12Controller;
  final TextEditingController class12AccController;

  _RegionCountEntry({
    required this.region,
    String c11 = '',
    String c11Acc = '',
    String c12 = '',
    String c12Acc = '',
  }) : class11Controller = TextEditingController(text: c11),
       class11AccController = TextEditingController(text: c11Acc),
       class12Controller = TextEditingController(text: c12),
       class12AccController = TextEditingController(text: c12Acc);
}

class NotebookMasterScreen extends StatefulWidget {
  final String? fixedType; // 'Cursive' or 'Exercise' or null
  const NotebookMasterScreen({super.key, this.fixedType});

  @override
  State<NotebookMasterScreen> createState() => _NotebookMasterScreenState();
}

class _NotebookMasterScreenState extends State<NotebookMasterScreen> {
  final NotebookRepository _repo = NotebookRepository();
  final StudentRepository _studentRepo = StudentRepository();
  final MasterDropdownRepository _masterRepo = MasterDropdownRepository();
  final ExcelService _excelService = ExcelService();

  List<NotebookItemModel> _items = [];
  List<ClassLevelItem> _classLevels = [];
  Map<String, Map<String, int>> _regionalClassCensus = {};
  bool _isLoading = true;
  String _searchQuery = '';
  String _typeFilter = 'All Types';
  String _classFilter = 'All Classes';
  String _rulingFilter = 'All Ruling Types';

  List<NotebookItemModel> get _filteredItems {
    return _items.where((n) {
      if (_typeFilter != 'All Types' &&
          n.type.toLowerCase().trim() != _typeFilter.toLowerCase().trim()) {
        return false;
      }
      if (_classFilter != 'All Classes') {
        final cFilter = _classFilter.toLowerCase().trim();
        final cName = n.className.toLowerCase().trim();
        final appClasses = (n.applicableClasses ?? '').toLowerCase().trim();
        if (cName != cFilter && !appClasses.contains(cFilter)) {
          return false;
        }
      }
      if (_rulingFilter != 'All Ruling Types' &&
          n.rulingType.toLowerCase().trim() !=
              _rulingFilter.toLowerCase().trim()) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase().trim();
        final matchCode = n.code.toLowerCase().contains(q);
        final matchName = n.name.toLowerCase().contains(q);
        final matchType = n.type.toLowerCase().contains(q);
        final matchRuling = n.rulingType.toLowerCase().contains(q);
        final matchClass = n.displayClassName.toLowerCase().contains(q);
        if (!matchCode &&
            !matchName &&
            !matchType &&
            !matchRuling &&
            !matchClass) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  // Dynamic Dropdown Lists
  final List<String> _typeOptions = [
    'Cursive',
    'Exercise',
    'Practical',
    'Journal',
  ];
  List<String> _rulingOptions = [];
  final List<int> _pageOptions = [80, 120, 192, 200, 240, 300];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final clData = await _studentRepo.getClassLevels();
    final itemsData = await _repo.getNotebookItems(
      typeFilter: widget.fixedType,
      searchQuery: _searchQuery,
    );
    final dbRuling = await _masterRepo.getOptionValues(
      'RulingType',
      activeOnly: true,
    );

    // Load regional student census for Class 11 and Class 12 to validate stream tallies
    final db = await DatabaseHelper.instance.database;
    final res = await db.rawQuery('''
      SELECT UPPER(TRIM(r.name)) as reg, cl.name as cl, SUM(sc.boys_count + sc.girls_count) as tot
      FROM student_counts sc
      JOIN schools s ON sc.school_id = s.id
      JOIN zones z ON s.zone_id = z.id
      JOIN regions r ON z.region_id = r.id
      JOIN class_levels cl ON sc.class_level_id = cl.id
      GROUP BY r.name, cl.name
    ''');
    Map<String, Map<String, int>> census = {};
    for (var row in res) {
      final reg = row['reg'] as String? ?? '';
      final cl = (row['cl'] as String? ?? '').toLowerCase();
      final tot = (row['tot'] as num? ?? 0).toInt();
      census.putIfAbsent(reg, () => {'11': 0, '12': 0});
      if (cl.contains('11')) {
        census[reg]!['11'] = (census[reg]!['11'] ?? 0) + tot;
      } else if (cl.contains('12')) {
        census[reg]!['12'] = (census[reg]!['12'] ?? 0) + tot;
      }
    }

    setState(() {
      _classLevels = clData;
      _items = itemsData;
      _rulingOptions = dbRuling.toSet().toList();
      _regionalClassCensus = census;
      _isLoading = false;
    });
  }

  void _showNotebookDialog([NotebookItemModel? existing]) {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final codeController = TextEditingController(text: existing?.code ?? '');
    final rateController = TextEditingController(
      text: existing != null ? existing.rate.toString() : '',
    );
    final applicableClassesController = TextEditingController(
      text: existing?.applicableClasses ?? existing?.className ?? 'Class 1',
    );

    int? selectedClassId =
        existing?.classLevelId ??
        (_classLevels.isNotEmpty ? _classLevels.first.id : null);
    String type = existing?.type ?? (widget.fixedType ?? 'Exercise');
    String? rulingType =
        existing?.rulingType ??
        (_rulingOptions.isNotEmpty ? _rulingOptions.first : null);
    int pageCount = existing?.pageCount ?? 80;

    bool isElective =
        existing?.isElective ??
        (applicableClassesController.text.contains('11') ||
            applicableClassesController.text.contains('12'));

    const allAvailableRegions = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];
    final List<_RegionCountEntry> regionEntries = [];
    final parsedMap = existing?.parsedElectiveRegionCounts ?? {};
    if (parsedMap.isNotEmpty) {
      parsedMap.forEach((r, counts) {
        final c11 = counts['class_11'] ?? 0;
        final c11Acc = counts['class_11_acc'] ?? 0;
        final c12 = counts['class_12'] ?? 0;
        final c12Acc = counts['class_12_acc'] ?? 0;
        final stdRegion = allAvailableRegions.firstWhere(
          (ar) => ar.toLowerCase() == r.trim().toLowerCase(),
          orElse: () => r.trim(),
        );
        regionEntries.add(
          _RegionCountEntry(
            region: stdRegion,
            c11: c11 > 0 ? '$c11' : '',
            c11Acc: c11Acc > 0 ? '$c11Acc' : '',
            c12: c12 > 0 ? '$c12' : '',
            c12Acc: c12Acc > 0 ? '$c12Acc' : '',
          ),
        );
      });
    } else if (isElective &&
        ((existing?.class11Count ?? 0) > 0 ||
            (existing?.class11AccCount ?? 0) > 0 ||
            (existing?.class12Count ?? 0) > 0 ||
            (existing?.class12AccCount ?? 0) > 0)) {
      final rawReg =
          (existing?.electiveRegions != null &&
              existing!.electiveRegions != 'All Regions' &&
              existing.electiveRegions.isNotEmpty)
          ? existing.electiveRegions.split(',').first.trim()
          : 'Puducherry';
      final reg = allAvailableRegions.firstWhere(
        (ar) => ar.toLowerCase() == rawReg.toLowerCase(),
        orElse: () => 'Puducherry',
      );
      final c11 = existing?.class11Count ?? 0;
      final c11Acc = existing?.class11AccCount ?? 0;
      final c12 = existing?.class12Count ?? 0;
      final c12Acc = existing?.class12AccCount ?? 0;
      regionEntries.add(
        _RegionCountEntry(
          region: reg,
          c11: c11 > 0 ? '$c11' : '',
          c11Acc: c11Acc > 0 ? '$c11Acc' : '',
          c12: c12 > 0 ? '$c12' : '',
          c12Acc: c12Acc > 0 ? '$c12Acc' : '',
        ),
      );
    }
    if (isElective && regionEntries.isEmpty) {
      regionEntries.add(_RegionCountEntry(region: 'Puducherry'));
    }

    if (!_typeOptions.contains(type)) _typeOptions.add(type);
    if (rulingType != null && !_rulingOptions.contains(rulingType))
      _rulingOptions.add(rulingType);
    if (!_pageOptions.contains(pageCount)) _pageOptions.add(pageCount);

    if (_classLevels.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Class levels must be initialized first.'),
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            existing == null
                ? 'Add Notebook Catalog Entry'
                : 'Edit Notebook Catalog Entry',
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 580,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText:
                          'Notebook Name* (e.g. English Cursive Four Line)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: codeController,
                    decoration: const InputDecoration(
                      labelText: 'Notebook Code* (e.g. NB_ENG_4L)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: applicableClassesController,
                    decoration: InputDecoration(
                      labelText: isElective
                          ? 'Applicable Classes (e.g. Class 11, Class 11 (Acc), Class 12, Class 12 (Acc))'
                          : 'Applicable Classes (e.g. Class 1, Class 2 or Class 6)',
                      helperText: isElective
                          ? 'Comma-separated; automatically synchronized with stream enrollments'
                          : 'Comma-separated for multi-class notebooks',
                      prefixIcon: const Icon(Icons.school, size: 16),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _typeOptions.contains(type)
                              ? type
                              : _typeOptions.first,
                          decoration: const InputDecoration(
                            labelText: 'Notebook Type',
                          ),
                          items: [
                            ..._typeOptions.map(
                              (t) => DropdownMenuItem(value: t, child: Text(t)),
                            ),
                            const DropdownMenuItem(
                              value: '__ADD_NEW__',
                              child: Text('➕ Add Custom Type...'),
                            ),
                          ],
                          onChanged: (val) async {
                            if (val == '__ADD_NEW__') {
                              final newT = await _promptCustomValue(
                                'Add New Notebook Type',
                                'Type Name',
                              );
                              if (newT != null && newT.isNotEmpty) {
                                setDialogState(() {
                                  if (!_typeOptions.contains(newT))
                                    _typeOptions.add(newT);
                                  type = newT;
                                });
                              }
                            } else if (val != null) {
                              setDialogState(() => type = val);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value:
                              rulingType != null &&
                                  _rulingOptions.contains(rulingType)
                              ? rulingType
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Ruling Type',
                            hintText: 'Select Ruling',
                          ),
                          items: [
                            ..._rulingOptions.map(
                              (r) => DropdownMenuItem(value: r, child: Text(r)),
                            ),
                            const DropdownMenuItem(
                              value: '__ADD_NEW__',
                              child: Text('➕ Add Custom Ruling...'),
                            ),
                          ],
                          onChanged: (val) async {
                            if (val == '__ADD_NEW__') {
                              final newR = await _promptCustomValue(
                                'Add New Ruling Type',
                                'Ruling Name',
                              );
                              if (newR != null && newR.isNotEmpty) {
                                await _masterRepo.addOption('RulingType', newR);
                                setState(() => _rulingOptions.add(newR));
                                setDialogState(() {
                                  rulingType = newR;
                                });
                              }
                            } else if (val != null) {
                              setDialogState(() => rulingType = val);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: _pageOptions.contains(pageCount)
                              ? pageCount
                              : _pageOptions.first,
                          decoration: const InputDecoration(
                            labelText: 'Page Count',
                          ),
                          items: [
                            ..._pageOptions.map(
                              (p) => DropdownMenuItem(
                                value: p,
                                child: Text('$p Pages'),
                              ),
                            ),
                            const DropdownMenuItem(
                              value: -1,
                              child: Text('➕ Add Custom Pages...'),
                            ),
                          ],
                          onChanged: (val) async {
                            if (val == -1) {
                              final newPStr = await _promptCustomValue(
                                'Add Custom Page Count',
                                'Page Number',
                              );
                              if (newPStr != null) {
                                final newP = int.tryParse(newPStr);
                                if (newP != null && newP > 0) {
                                  setDialogState(() {
                                    if (!_pageOptions.contains(newP))
                                      _pageOptions.add(newP);
                                    pageCount = newP;
                                  });
                                }
                              }
                            } else if (val != null) {
                              setDialogState(() => pageCount = val);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: rateController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Unit Price (₹)*',
                            prefixIcon: Icon(Icons.currency_rupee, size: 16),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    value: isElective,
                    title: const Text(
                      'Higher Secondary Stream Specific Notebook (Class 11 / 12)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: const Text(
                      'Enables dedicated regional student counts for Class 11, Class 11 (Acc), Class 12, and Class 12 (Acc)',
                      style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                    ),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (val) {
                      setDialogState(() {
                        isElective = val ?? false;
                        if (isElective) {
                          applicableClassesController.text =
                              'Class 11, Class 12';
                          if (regionEntries.isEmpty) {
                            regionEntries.add(
                              _RegionCountEntry(region: 'Puducherry'),
                            );
                          }
                        }
                      });
                    },
                  ),
                  if (isElective) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blueGrey.shade50.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.blueGrey.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on,
                                size: 16,
                                color: AppTheme.primaryNavy,
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'Stream Enrolled Student Counts per Region (Tallied with Census)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryNavy,
                                ),
                              ),
                              const Spacer(),
                              if (regionEntries.length < 4)
                                OutlinedButton.icon(
                                  onPressed: () {
                                    final usedRegions = regionEntries
                                        .map((e) => e.region)
                                        .toSet();
                                    final nextRegion = allAvailableRegions
                                        .firstWhere(
                                          (r) => !usedRegions.contains(r),
                                          orElse: () => 'Puducherry',
                                        );
                                    setDialogState(() {
                                      regionEntries.add(
                                        _RegionCountEntry(region: nextRegion),
                                      );
                                    });
                                  },
                                  icon: const Icon(Icons.add, size: 14),
                                  label: const Text(
                                    'Add Region',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (regionEntries.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'No regions added yet. Click "+ Add Region" to configure stream counts.',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontStyle: FontStyle.italic,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            )
                          else
                            ...regionEntries.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final item = entry.value;
                              final regKey = item.region.toUpperCase().trim();
                              final max11 =
                                  _regionalClassCensus[regKey]?['11'] ?? 0;
                              final max12 =
                                  _regionalClassCensus[regKey]?['12'] ?? 0;
                              final c11Val =
                                  int.tryParse(
                                    item.class11Controller.text.trim(),
                                  ) ??
                                  0;
                              final c11AccVal =
                                  int.tryParse(
                                    item.class11AccController.text.trim(),
                                  ) ??
                                  0;
                              final c12Val =
                                  int.tryParse(
                                    item.class12Controller.text.trim(),
                                  ) ??
                                  0;
                              final c12AccVal =
                                  int.tryParse(
                                    item.class12AccController.text.trim(),
                                  ) ??
                                  0;
                              final tot11 = c11Val + c11AccVal;
                              final tot12 = c12Val + c12AccVal;
                              final bool exceeds11 = max11 > 0 && tot11 > max11;
                              final bool exceeds12 = max12 > 0 && tot12 > max12;

                              final remaining11Gen = max11 > 0
                                  ? (max11 - c11AccVal).clamp(0, max11)
                                  : 0;
                              final remaining11Acc = max11 > 0
                                  ? (max11 - c11Val).clamp(0, max11)
                                  : 0;
                              final remaining12Gen = max12 > 0
                                  ? (max12 - c12AccVal).clamp(0, max12)
                                  : 0;
                              final remaining12Acc = max12 > 0
                                  ? (max12 - c12Val).clamp(0, max12)
                                  : 0;

                              final helper11Gen = max11 > 0
                                  ? 'Census: $max11 | Eligible: $remaining11Gen'
                                  : null;
                              final helper11Acc = max11 > 0
                                  ? 'Census: $max11 | Eligible: $remaining11Acc'
                                  : null;

                              final helper12Gen = max12 > 0
                                  ? 'Census: $max12 | Eligible: $remaining12Gen'
                                  : null;
                              final helper12Acc = max12 > 0
                                  ? 'Census: $max12 | Eligible: $remaining12Acc'
                                  : null;

                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: (exceeds11 || exceeds12)
                                        ? Colors.red.shade400
                                        : Colors.grey.shade300,
                                    width: (exceeds11 || exceeds12) ? 1.5 : 1.0,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        SizedBox(
                                          width: 150,
                                          child: DropdownButtonFormField<String>(
                                            isExpanded: true,
                                            value: allAvailableRegions
                                                .firstWhere(
                                                  (ar) =>
                                                      ar.toLowerCase() ==
                                                      item.region
                                                          .trim()
                                                          .toLowerCase(),
                                                  orElse: () => 'Puducherry',
                                                ),
                                            decoration: const InputDecoration(
                                              labelText: 'Region',
                                              isDense: true,
                                              contentPadding:
                                                  EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 8,
                                                  ),
                                            ),
                                            items: allAvailableRegions.map((r) {
                                              final isAlreadyUsed =
                                                  regionEntries.any(
                                                    (e) =>
                                                        e != item &&
                                                        e.region
                                                                .trim()
                                                                .toLowerCase() ==
                                                            r.toLowerCase(),
                                                  );
                                              return DropdownMenuItem(
                                                value: r,
                                                enabled: !isAlreadyUsed,
                                                child: Text(
                                                  r,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: isAlreadyUsed
                                                        ? Colors.grey
                                                        : Colors.black87,
                                                  ),
                                                ),
                                              );
                                            }).toList(),
                                            onChanged: (val) {
                                              if (val != null) {
                                                setDialogState(
                                                  () => item.region = val,
                                                );
                                              }
                                            },
                                          ),
                                        ),
                                        const Spacer(),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 18,
                                            color: Colors.redAccent,
                                          ),
                                          tooltip: 'Remove ${item.region}',
                                          onPressed: () {
                                            setDialogState(() {
                                              regionEntries.removeAt(idx);
                                            });
                                          },
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    // Row 1: Class 11 General & Class 11 Acc
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: item.class11Controller,
                                            keyboardType: TextInputType.number,
                                            onChanged: (_) =>
                                                setDialogState(() {}),
                                            decoration: InputDecoration(
                                              labelText:
                                                  'Class 11 (General) Enrolled',
                                              helperText: helper11Gen,
                                              errorText: exceeds11
                                                  ? 'Gen + Acc exceeds census ($tot11 > $max11)'
                                                  : null,
                                              hintText: '0',
                                              isDense: true,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 8,
                                                  ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: TextField(
                                            controller:
                                                item.class11AccController,
                                            keyboardType: TextInputType.number,
                                            onChanged: (_) =>
                                                setDialogState(() {}),
                                            decoration: InputDecoration(
                                              labelText:
                                                  'Class 11 (Acc) Enrolled',
                                              helperText: helper11Acc,
                                              errorText: exceeds11
                                                  ? 'Gen + Acc exceeds census ($tot11 > $max11)'
                                                  : null,
                                              hintText: '0',
                                              isDense: true,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 8,
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    // Row 2: Class 12 General & Class 12 Acc
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: item.class12Controller,
                                            keyboardType: TextInputType.number,
                                            onChanged: (_) =>
                                                setDialogState(() {}),
                                            decoration: InputDecoration(
                                              labelText:
                                                  'Class 12 (General) Enrolled',
                                              helperText: helper12Gen,
                                              errorText: exceeds12
                                                  ? 'Gen + Acc exceeds census ($tot12 > $max12)'
                                                  : null,
                                              hintText: '0',
                                              isDense: true,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 8,
                                                  ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: TextField(
                                            controller:
                                                item.class12AccController,
                                            keyboardType: TextInputType.number,
                                            onChanged: (_) =>
                                                setDialogState(() {}),
                                            decoration: InputDecoration(
                                              labelText:
                                                  'Class 12 (Acc) Enrolled',
                                              helperText: helper12Acc,
                                              errorText: exceeds12
                                                  ? 'Gen + Acc exceeds census ($tot12 > $max12)'
                                                  : null,
                                              hintText: '0',
                                              isDense: true,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 8,
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (exceeds11 || exceeds12) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        '⚠️ Tally Error: Enrolled count (General + Acc) cannot exceed total student strength for ${item.region}.',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.red.shade700,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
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
            ElevatedButton(
              onPressed: () async {
                final name = nameController.text.trim();
                final code = codeController.text.trim().toUpperCase();
                final rate = double.tryParse(rateController.text.trim()) ?? 0.0;
                final stock = existing?.totalStock ?? 0;

                Map<String, Map<String, int>> electiveRegionCountsMap = {};
                int totalC11 = 0;
                int totalC11Acc = 0;
                int totalC12 = 0;
                int totalC12Acc = 0;
                final List<String> activeRegions = [];

                if (isElective) {
                  for (var item in regionEntries) {
                    final regKey = item.region.toUpperCase().trim();
                    final max11 = _regionalClassCensus[regKey]?['11'] ?? 0;
                    final max12 = _regionalClassCensus[regKey]?['12'] ?? 0;
                    final c11 =
                        int.tryParse(item.class11Controller.text.trim()) ?? 0;
                    final c11Acc =
                        int.tryParse(item.class11AccController.text.trim()) ??
                        0;
                    final c12 =
                        int.tryParse(item.class12Controller.text.trim()) ?? 0;
                    final c12Acc =
                        int.tryParse(item.class12AccController.text.trim()) ??
                        0;

                    if (c11 < 0 || c11Acc < 0 || c12 < 0 || c12Acc < 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Regional student counts must be non-negative integers.',
                          ),
                        ),
                      );
                      return;
                    }

                    final tot11 = c11 + c11Acc;
                    final tot12 = c12 + c12Acc;

                    if (max11 > 0 && tot11 > max11) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Tally Error: ${item.region} Class 11 total ($tot11) cannot exceed total student strength ($max11).',
                          ),
                          backgroundColor: Colors.red.shade700,
                        ),
                      );
                      return;
                    }

                    if (max12 > 0 && tot12 > max12) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Tally Error: ${item.region} Class 12 total ($tot12) cannot exceed total student strength ($max12).',
                          ),
                          backgroundColor: Colors.red.shade700,
                        ),
                      );
                      return;
                    }

                    if (c11 > 0 || c11Acc > 0 || c12 > 0 || c12Acc > 0) {
                      final stdRegion = allAvailableRegions.firstWhere(
                        (ar) =>
                            ar.toLowerCase() ==
                            item.region.trim().toLowerCase(),
                        orElse: () => item.region.trim(),
                      );
                      electiveRegionCountsMap[stdRegion] = {
                        'class_11': c11,
                        'class_11_acc': c11Acc,
                        'class_12': c12,
                        'class_12_acc': c12Acc,
                      };
                      activeRegions.add(stdRegion);
                      totalC11 += c11;
                      totalC11Acc += c11Acc;
                      totalC12 += c12;
                      totalC12Acc += c12Acc;
                    }
                  }
                }

                String appClassesStr = applicableClassesController.text.trim();
                if (isElective) {
                  final List<String> hsClasses = [];
                  if (totalC11 > 0) hsClasses.add('Class 11');
                  if (totalC11Acc > 0) hsClasses.add('Class 11 (Acc)');
                  if (totalC12 > 0) hsClasses.add('Class 12');
                  if (totalC12Acc > 0) hsClasses.add('Class 12 (Acc)');
                  if (hsClasses.isEmpty) {
                    if (appClassesStr.toLowerCase().contains('acc')) {
                      hsClasses.addAll(['Class 11 (Acc)', 'Class 12 (Acc)']);
                    } else {
                      hsClasses.addAll([
                        'Class 11',
                        'Class 11 (Acc)',
                        'Class 12',
                        'Class 12 (Acc)',
                      ]);
                    }
                  }
                  final nonHs = appClassesStr
                      .split(',')
                      .map((c) => c.trim())
                      .where(
                        (c) =>
                            c.isNotEmpty &&
                            !c.contains('11') &&
                            !c.contains('12'),
                      )
                      .toList();
                  appClassesStr = [...nonHs, ...hsClasses].join(', ');
                }
                final electiveRegionCountsJson =
                    isElective && electiveRegionCountsMap.isNotEmpty
                    ? jsonEncode(electiveRegionCountsMap)
                    : null;
                final electiveRegionsStr =
                    isElective && activeRegions.isNotEmpty
                    ? activeRegions.join(', ')
                    : 'All Regions';

                final rawClassNames = appClassesStr
                    .split(',')
                    .map((c) => c.trim().toLowerCase())
                    .where((c) => c.isNotEmpty)
                    .toList();

                final List<int> matchedClassIds = [];
                for (var rcn in rawClassNames) {
                  final match = _classLevels
                      .where((cl) => cl.name.trim().toLowerCase() == rcn)
                      .firstOrNull;
                  if (match != null && !matchedClassIds.contains(match.id)) {
                    matchedClassIds.add(match.id);
                  }
                }

                final primaryClassId = matchedClassIds.isNotEmpty
                    ? matchedClassIds.first
                    : (_classLevels.isNotEmpty ? _classLevels.first.id : 0);

                if (name.isNotEmpty && code.isNotEmpty) {
                  if (existing == null) {
                    await _repo.addNotebookItem(
                      name: name,
                      code: code,
                      type: type,
                      classLevelId: primaryClassId,
                      rulingType: rulingType ?? 'Unruled',
                      pageCount: pageCount,
                      rate: rate,
                      totalStock: stock,
                      applicableClasses: appClassesStr.isNotEmpty
                          ? appClassesStr
                          : null,
                      classLevelIds: matchedClassIds.isNotEmpty
                          ? matchedClassIds
                          : [primaryClassId],
                      isElective: isElective,
                      class11Count: totalC11,
                      class11AccCount: totalC11Acc,
                      class12Count: totalC12,
                      class12AccCount: totalC12Acc,
                      electiveRegions: electiveRegionsStr,
                      electiveRegionCounts: electiveRegionCountsJson,
                    );
                  } else {
                    await _repo.updateNotebookItem(
                      id: existing.id,
                      name: name,
                      code: code,
                      type: type,
                      classLevelId: primaryClassId,
                      rulingType: rulingType ?? 'Unruled',
                      pageCount: pageCount,
                      rate: rate,
                      totalStock: stock,
                      applicableClasses: appClassesStr.isNotEmpty
                          ? appClassesStr
                          : null,
                      classLevelIds: matchedClassIds.isNotEmpty
                          ? matchedClassIds
                          : [primaryClassId],
                      isElective: isElective,
                      class11Count: totalC11,
                      class11AccCount: totalC11Acc,
                      class12Count: totalC12,
                      class12AccCount: totalC12Acc,
                      electiveRegions: electiveRegionsStr,
                      electiveRegionCounts: electiveRegionCountsJson,
                    );
                  }
                  if (mounted) Navigator.pop(ctx);
                  _loadData();
                }
              },
              child: Text(existing == null ? 'Save Entry' : 'Update Entry'),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _promptCustomValue(String title, String fieldLabel) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(labelText: fieldLabel),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _showDeleteDialog(NotebookItemModel item) {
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
          'Are you sure you want to delete "${item.name}" (${item.code})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _repo.deleteNotebookItem(item.id);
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
        ? '${widget.fixedType} Notebook Catalog'
        : 'Notebook Catalog Master';

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const NotebookSectionStepperHeader(
              activeTab: AppTab.notebookMaster,
            ),
            const SizedBox(height: 12),
            ExcelActionToolbar(
              title: '$title Excel Operations',
              onGenerateTemplate: () =>
                  _excelService.generateNotebooksTemplate(),
              onImportExcel: (path) =>
                  _excelService.importNotebooksFromExcel(path),
              onExportData: () => _excelService.exportNotebooksToExcel(
                typeFilter: widget.fixedType,
              ),
              onRefresh: _loadData,
            ),
            const SizedBox(height: 12),
            AppDataTable<NotebookItemModel>(
              isLoading: _isLoading,
              data: _filteredItems,
              shrinkWrap: true,
              minTableHeight: 480,
              dataRowMinHeight: 58,
              dataRowMaxHeight: 76,
              headingRowHeight: 50,
              searchHint: 'Search notebook name, code, ruling...',
              onSearchChanged: (query) {
                setState(() => _searchQuery = query);
              },
              filterWidgets: [
                if (widget.fixedType == null)
                  Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _typeFilter,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMain,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'All Types',
                            child: Text('All Types'),
                          ),
                          DropdownMenuItem(
                            value: 'Cursive',
                            child: Text('Cursive'),
                          ),
                          DropdownMenuItem(
                            value: 'Exercise',
                            child: Text('Exercise'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _typeFilter = val);
                        },
                      ),
                    ),
                  ),
                Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _classFilter,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMain,
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: 'All Classes',
                          child: Text('All Classes'),
                        ),
                        ..._classLevels.map(
                          (c) => DropdownMenuItem(
                            value: c.name,
                            child: Text(c.name),
                          ),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _classFilter = val);
                      },
                    ),
                  ),
                ),
                Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _rulingFilter,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMain,
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: 'All Ruling Types',
                          child: Text('All Ruling Types'),
                        ),
                        ..._rulingOptions.map(
                          (r) => DropdownMenuItem(value: r, child: Text(r)),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _rulingFilter = val);
                      },
                    ),
                  ),
                ),
              ],
              itemType: 'Notebook Item',
              onBulkDelete: (items) async {
                await _repo.bulkDeleteNotebookItems(
                  items.map((i) => i.id).toList(),
                );
                await _loadData();
              },
              headerAction: ElevatedButton.icon(
                onPressed: () => _showNotebookDialog(),
                icon: const Icon(Icons.add),
                label: const Text('Add Notebook Entry'),
              ),
              columns: [
                AppDataTableColumn<NotebookItemModel>(
                  label: 'S.No',
                  builder: (item) => Text(
                    '${_items.indexOf(item) + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ),
                AppDataTableColumn<NotebookItemModel>(
                  label: 'Item Code',
                  builder: (item) => Text(
                    item.code,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
                AppDataTableColumn<NotebookItemModel>(
                  label: 'Notebook Name',
                  builder: (item) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${item.rulingType} • ${item.pageCount} Pages',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                AppDataTableColumn<NotebookItemModel>(
                  label: 'Type & Class',
                  builder: (item) => Row(
                    children: [
                      Chip(
                        label: Text(
                          item.type,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        backgroundColor: item.type == 'Cursive'
                            ? Colors.purple.shade700
                            : AppTheme.primaryNavy,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          item.displayClassName,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 2,
                        ),
                      ),
                    ],
                  ),
                ),
                AppDataTableColumn<NotebookItemModel>(
                  label: 'Unit Price (₹)',
                  isNumeric: true,
                  builder: (item) => Text(
                    '₹ ${item.rate.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.successGreen,
                    ),
                  ),
                ),
                AppDataTableColumn<NotebookItemModel>(
                  label: 'Central Stock',
                  isNumeric: true,
                  builder: (item) => Text(
                    '${item.totalStock} units',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn<NotebookItemModel>(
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
                        onPressed: () => _showNotebookDialog(item),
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
            const NotebookSectionFooterNav(currentTab: AppTab.notebookMaster),
          ],
        ),
      ),
    );
  }
}
