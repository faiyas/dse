import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/student_repository.dart';
import '../../repositories/uniform_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/uniform_section_stepper_header.dart';

class UniformConfigScreen extends StatefulWidget {
  const UniformConfigScreen({super.key});

  @override
  State<UniformConfigScreen> createState() => _UniformConfigScreenState();
}

class _UniformConfigScreenState extends State<UniformConfigScreen> {
  final UniformRepository _repo = UniformRepository();
  final StudentRepository _studentRepo = StudentRepository();
  final ExcelService _excelService = ExcelService();

  List<UniformConfigModel> _configs = [];
  List<UniformConfigModel> _allConfigs = [];
  List<ClassLevelItem> _classLevels = [];
  List<UniformItemModel> _items = [];
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final cfgs = await _repo.getUniformConfigurations();
    final cls = await _studentRepo.getClassLevels();
    final items = await _repo.getUniformItems();
    setState(() {
      _allConfigs = cfgs;
      _configs = _applySearch(cfgs);
      _classLevels = cls;
      _items = items;
      _isLoading = false;
    });
  }

  List<UniformConfigModel> _applySearch(List<UniformConfigModel> source) {
    if (_searchQuery.isEmpty) return source;
    final q = _searchQuery.toLowerCase();
    return source.where((c) {
      if (c.className.toLowerCase().contains(q)) return true;
      if (c.gender.toLowerCase().contains(q)) return true;
      if (c.uniformItemName.toLowerCase().contains(q)) return true;
      return false;
    }).toList();
  }

  int? _extractClassNumber(String name) {
    final upper = name.toUpperCase();
    if (upper.contains('LKG') || upper.contains('UKG') || upper.contains('PRE')) {
      return 0;
    }
    final match = RegExp(r'\b(1[0-2]|[1-9])\b').firstMatch(name);
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    final romanMap = {
      'XII': 12, 'XI': 11, 'X': 10, 'IX': 9, 'VIII': 8,
      'VII': 7, 'VI': 6, 'V': 5, 'IV': 4, 'III': 3, 'II': 2, 'I': 1,
    };
    for (var entry in romanMap.entries) {
      if (upper.contains(entry.key)) return entry.value;
    }
    return null;
  }

  Future<void> _showAddEditGarmentDialog({
    UniformItemModel? existing,
    String? initialName,
    ValueChanged<UniformItemModel>? onSaved,
  }) async {
    final nameController = TextEditingController(text: existing?.name ?? initialName ?? '');
    final codeController = TextEditingController(
      text: existing?.code ?? (initialName != null ? initialName.toUpperCase().replaceAll(RegExp(r'\s+'), '_') : ''),
    );
    final typeController = TextEditingController(text: existing?.itemType ?? 'Garment');
    final unitController = TextEditingController(text: existing?.unit ?? 'Meters');
    final rateController = TextEditingController(
      text: existing != null && existing.ratePerMeter > 0 ? existing.ratePerMeter.toStringAsFixed(2) : '0.00',
    );
    final descController = TextEditingController(text: existing?.description ?? '');

    final isEdit = existing != null;
    String selectedType = existing?.itemType ?? 'Garment';
    final standardTypes = ['Garment', 'Suiting', 'Shirting', 'Overcoat', 'Shoe', 'Bag', 'Custom'];
    if (!standardTypes.contains(selectedType)) {
      standardTypes.insert(0, selectedType);
    }

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return AlertDialog(
            title: Row(
              children: [
                Icon(
                  isEdit ? Icons.edit_note : Icons.add_circle_outline,
                  color: AppTheme.primaryNavy,
                ),
                const SizedBox(width: 8),
                Text(isEdit ? 'Edit Garment: ${existing.name}' : 'Add New Garment Item'),
              ],
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Garment / Item Name*',
                        hintText: 'e.g. Shirt Cloth, Chudi Pant, Pant/ Skirt',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: codeController,
                            decoration: const InputDecoration(
                              labelText: 'Item Code*',
                              hintText: 'e.g. SHIRT, BOTTOM, GIRLS_PANT',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: standardTypes.contains(selectedType) ? selectedType : 'Custom',
                            decoration: const InputDecoration(
                              labelText: 'Garment / Item Type*',
                              border: OutlineInputBorder(),
                            ),
                            items: standardTypes
                                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() {
                                  selectedType = val;
                                  if (val != 'Custom') {
                                    typeController.text = val;
                                  }
                                });
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    if (selectedType == 'Custom') ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: typeController,
                        decoration: const InputDecoration(
                          labelText: 'Custom Item Type*',
                          hintText: 'e.g. Winter Wear, Special Uniform',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: unitController,
                            decoration: const InputDecoration(
                              labelText: 'Measurement Unit*',
                              hintText: 'e.g. Meters, Pieces, Pairs',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: rateController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Rate / Unit (₹)',
                              prefixText: '₹ ',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Description / Fabric Note (Optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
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
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryNavy,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final name = nameController.text.trim();
                  final code = codeController.text.trim().toUpperCase();
                  final type = typeController.text.trim().isEmpty ? 'Garment' : typeController.text.trim();
                  final unit = unitController.text.trim().isEmpty ? 'Meters' : unitController.text.trim();
                  final rate = double.tryParse(rateController.text.trim()) ?? 0.0;
                  final desc = descController.text.trim();

                  if (name.isEmpty || code.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Please enter both Garment Name and Item Code.')),
                    );
                    return;
                  }

                  UniformItemModel saved;
                  if (isEdit) {
                    await _repo.updateUniformItem(
                      id: existing.id,
                      name: name,
                      code: code,
                      unit: unit,
                      itemType: type,
                      ratePerMeter: rate,
                      description: desc,
                    );
                    saved = UniformItemModel(
                      id: existing.id,
                      name: name,
                      code: code,
                      unit: unit,
                      itemType: type,
                      ratePerMeter: rate,
                      description: desc,
                    );
                  } else {
                    final newId = await _repo.addUniformItem(
                      name: name,
                      code: code,
                      unit: unit,
                      itemType: type,
                      ratePerMeter: rate,
                      description: desc,
                    );
                    saved = UniformItemModel(
                      id: newId,
                      name: name,
                      code: code,
                      unit: unit,
                      itemType: type,
                      ratePerMeter: rate,
                      description: desc,
                    );
                  }

                  await _loadData();
                  if (mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Garment "$name" (${code}) ${isEdit ? "updated" : "created"} successfully.'),
                        backgroundColor: Colors.green.shade700,
                      ),
                    );
                  }
                  onSaved?.call(saved);
                },
                child: Text(isEdit ? 'Save Changes' : 'Create Garment'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showManageGarmentsDialog({ValueChanged<UniformItemModel>? onSelected}) async {
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return AlertDialog(
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.style, color: AppTheme.primaryNavy),
                    SizedBox(width: 8),
                    Text('Manage Uniform Garments Catalog'),
                  ],
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accentCyan,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () async {
                    await _showAddEditGarmentDialog(
                      existing: null,
                      onSaved: (newItem) {
                        setModalState(() {});
                        onSelected?.call(newItem);
                      },
                    );
                    setModalState(() {});
                  },
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add Garment'),
                ),
              ],
            ),
            content: SizedBox(
              width: 650,
              height: 420,
              child: _items.isEmpty
                  ? const Center(child: Text('No garments found.'))
                  : ListView.separated(
                      itemCount: _items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = _items[index];
                        final usageCount = _allConfigs.where((c) => c.uniformItemId == item.id).length;
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Colors.indigo.shade50,
                            child: Text(
                              '${index + 1}',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primaryNavy, fontSize: 12),
                            ),
                          ),
                          title: Row(
                            children: [
                              Text(item.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade50,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.blue.shade200),
                                ),
                                child: Text(
                                  item.code,
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blue.shade900),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.purple.shade50,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  item.itemType,
                                  style: TextStyle(fontSize: 10, color: Colors.purple.shade900),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            'Unit: ${item.unit} | Rate: ₹${item.ratePerMeter.toStringAsFixed(2)} | In Rules: $usageCount classes',
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit, color: Colors.indigo, size: 18),
                                tooltip: 'Edit Garment',
                                onPressed: () async {
                                  await _showAddEditGarmentDialog(
                                    existing: item,
                                    onSaved: (updated) {
                                      setModalState(() {});
                                      onSelected?.call(updated);
                                    },
                                  );
                                  setModalState(() {});
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete, color: Colors.red, size: 18),
                                tooltip: 'Delete Garment',
                                onPressed: () async {
                                  if (usageCount > 0) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Cannot delete "${item.name}" because it is currently used by $usageCount cloth requirement rules. Reassign or delete those rules first.'),
                                        backgroundColor: Colors.orange.shade800,
                                      ),
                                    );
                                    return;
                                  }
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (c) => AlertDialog(
                                      title: const Text('Delete Garment Item?'),
                                      content: Text('Are you sure you want to delete "${item.name}" (${item.code})?'),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                                          onPressed: () => Navigator.pop(c, true),
                                          child: const Text('Delete'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirm == true) {
                                    await _repo.deleteUniformItem(item.id);
                                    await _loadData();
                                    setModalState(() {});
                                  }
                                },
                              ),
                              if (onSelected != null)
                                IconButton(
                                  icon: const Icon(Icons.check_circle_outline, color: Colors.green),
                                  tooltip: 'Select Garment',
                                  onPressed: () {
                                    onSelected(item);
                                    Navigator.pop(ctx);
                                  },
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showConfigDialog([UniformConfigModel? existing]) {
    final allAvailableClasses = _classLevels;
    List<int> selectedClassIds = existing != null
        ? [existing.classLevelId]
        : _classLevels.map((c) => c.id).toList();
    String gender = existing?.gender ?? 'Boys';
    int? selectedItemId =
        existing?.uniformItemId ?? (_items.isNotEmpty ? _items.first.id : null);
    final meterController = TextEditingController(
      text: existing != null ? existing.meter.toStringAsFixed(2) : '1.00',
    );

    if (_classLevels.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Class levels must be configured first.',
          ),
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final effectiveItemId = (_items.any((i) => i.id == selectedItemId))
              ? selectedItemId
              : (_items.isNotEmpty ? _items.first.id : null);
          final currentItem = _items.firstWhere(
            (i) => i.id == effectiveItemId,
            orElse: () => _items.first,
          );
          final itemNameLower = currentItem.name.toLowerCase();
          final itemCodeLower = currentItem.code.toLowerCase();
          final isOvercoat = itemNameLower.contains('overcoat') || itemCodeLower.contains('overcoat');
          final isShirt = itemNameLower.contains('shirt') || itemCodeLower.contains('shirt');
          final isPantOrChudi = itemNameLower.contains('pant') || itemCodeLower.contains('pant') || itemNameLower.contains('skirt') || itemCodeLower.contains('bottom');

          if (isOvercoat && gender != 'Girls') {
            gender = 'Girls';
          }

          return AlertDialog(
            title: Text(
              existing == null
                  ? 'Add / Batch Configure Fabric Requirement'
                  : 'Edit Fabric Rule',
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 520,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Class Levels Selection:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AppTheme.primaryNavy,
                          ),
                        ),
                        Row(
                          children: [
                            TextButton(
                              onPressed: () => setDialogState(
                                () => selectedClassIds = _classLevels
                                    .where((c) {
                                      if (!isOvercoat) return true;
                                      final cNum = _extractClassNumber(c.name);
                                      return cNum != null && cNum >= 6;
                                    })
                                    .map((c) => c.id)
                                    .toList(),
                              ),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              child: Text(
                                isOvercoat ? 'Choose Senior Classes (6-12)' : 'Choose All Classes',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  setDialogState(() => selectedClassIds = []),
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
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: allAvailableClasses.map((c) {
                        final isSelected = selectedClassIds.contains(c.id);
                        final cNum = _extractClassNumber(c.name);
                        final isClassDisabledForOvercoat = isOvercoat && (cNum == null || cNum < 6);

                        return FilterChip(
                          label: Text(
                            c.name,
                            style: TextStyle(
                              fontSize: 11,
                              color: isClassDisabledForOvercoat
                                  ? Colors.grey.shade400
                                  : (isSelected ? Colors.white : Colors.black87),
                            ),
                          ),
                          selected: isSelected && !isClassDisabledForOvercoat,
                          selectedColor: AppTheme.primaryNavy,
                          disabledColor: Colors.grey.shade200,
                          checkmarkColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                          onSelected: isClassDisabledForOvercoat
                              ? null
                              : (val) {
                                  setDialogState(() {
                                    if (val) {
                                      selectedClassIds.add(c.id);
                                    } else {
                                      selectedClassIds.remove(c.id);
                                    }
                                  });
                                },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    _GarmentTypeableSelector(
                      items: _items,
                      selectedItemId: effectiveItemId,
                      onItemSelected: (item) {
                        setDialogState(() {
                          selectedItemId = item.id;
                          final isOv = item.name.toLowerCase().contains('overcoat') || item.code.toLowerCase().contains('overcoat');
                          if (isOv) {
                            gender = 'Girls';
                            selectedClassIds.removeWhere((id) {
                              final cl = _classLevels.firstWhere((c) => c.id == id, orElse: () => _classLevels.first);
                              final cn = _extractClassNumber(cl.name);
                              return cn != null && cn < 6;
                            });
                          }
                        });
                      },
                      onEditItem: (item) async {
                        await _showAddEditGarmentDialog(
                          existing: item,
                          onSaved: (updated) {
                            setDialogState(() {
                              selectedItemId = updated.id;
                            });
                          },
                        );
                      },
                      onAddNew: (initialName) async {
                        await _showAddEditGarmentDialog(
                          existing: null,
                          initialName: initialName,
                          onSaved: (newItem) {
                            setDialogState(() {
                              selectedItemId = newItem.id;
                            });
                          },
                        );
                      },
                      onManageAll: () async {
                        await _showManageGarmentsDialog(
                          onSelected: (item) {
                            setDialogState(() {
                              selectedItemId = item.id;
                            });
                          },
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: isOvercoat
                          ? 'Girls'
                          : ((['Boys', 'Girls', 'Both'].contains(gender)) ? gender : 'Both'),
                      decoration: const InputDecoration(
                        labelText: 'Target Gender*',
                      ),
                      items: (isOvercoat ? ['Girls'] : ['Boys', 'Girls', 'Both'])
                          .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                          .toList(),
                      onChanged: isOvercoat
                          ? null
                          : (val) => setDialogState(() => gender = val!),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: meterController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Fabric Required Per Set (Meters)*',
                        helperText:
                            'Statutory 2-Set Multiplier will automatically double total fabric requirements.',
                      ),
                    ),
                    if (isOvercoat)
                      Container(
                        margin: const EdgeInsets.only(top: 12),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.purple.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.purple.shade200),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline, size: 18, color: Colors.purple.shade700),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Overcoat Specification: Overcoat is statutory strictly for Senior Girl Students (Class 6 to Class 12). Primary classes (LKG to Class 5) and boys do not wear overcoats.',
                                style: TextStyle(fontSize: 11, color: Colors.purple.shade900, height: 1.3),
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (isShirt)
                      Container(
                        margin: const EdgeInsets.only(top: 12),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline, size: 18, color: Colors.blue.shade700),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Shirting Material: Shirting cloth material is common across Boys and Girls for the chosen classes.',
                                style: TextStyle(fontSize: 11, color: Colors.blue.shade900, height: 1.3),
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (isPantOrChudi)
                      Container(
                        margin: const EdgeInsets.only(top: 12),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.teal.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.teal.shade200),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline, size: 18, color: Colors.teal.shade700),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Suiting Material: Boys Pant, Girls Skirt (Primary), and Girls Chudi Pant (Senior) are manufactured from the identical bottom Suiting Material. In reports and procurement, they are consolidated under Total Suiting.',
                                style: TextStyle(fontSize: 11, color: Colors.teal.shade900, height: 1.3),
                              ),
                            ),
                          ],
                        ),
                      ),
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
                  final meter = double.tryParse(meterController.text.trim());
                  if (meter != null &&
                      selectedItemId != null &&
                      selectedClassIds.isNotEmpty) {
                    final gendersToApply = isOvercoat
                        ? ['Girls']
                        : (gender == 'Both' ? ['Boys', 'Girls'] : [gender]);

                    for (var classId in selectedClassIds) {
                      if (isOvercoat) {
                        final clObj = _classLevels.firstWhere((c) => c.id == classId, orElse: () => _classLevels.first);
                        final cNum = _extractClassNumber(clObj.name);
                        if (cNum != null && cNum < 6) continue;
                      }
                      for (var g in gendersToApply) {
                        await _repo.saveUniformConfiguration(
                          classLevelId: classId,
                          gender: g,
                          uniformItemId: selectedItemId!,
                          meter: meter,
                        );
                      }
                    }
                    if (mounted) Navigator.pop(ctx);
                    _loadData();
                  }
                },
                child: Text(
                  existing == null ? 'Save Fabric Rules' : 'Update Rule',
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showDeleteDialog(UniformConfigModel cfg) {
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
          'Delete cloth configuration rule for "${cfg.className}" - ${cfg.gender} (${cfg.uniformItemName})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _repo.deleteUniformConfiguration(cfg.id);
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
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const UniformSectionStepperHeader(activeTab: AppTab.uniformConfigs),
            const SizedBox(height: 12),
            ExcelActionToolbar(
              title: 'Cloth Configuration Excel Operations',
              onGenerateTemplate: () =>
                  _excelService.generateUniformConfigsTemplate(),
              onImportExcel: (path) =>
                  _excelService.importUniformConfigsFromExcel(path),
              onExportData: () => _excelService.exportUniformConfigsToExcel(),
              onRefresh: _loadData,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: AppDataTable<UniformConfigModel>(
                isLoading: _isLoading,
                data: _configs,
                searchHint: 'Search class, gender, garment...',
                onSearchChanged: (q) => setState(() {
                  _searchQuery = q;
                  _configs = _applySearch(_allConfigs);
                }),
                itemType: 'Cloth Requirement Rule',
                onBulkDelete: (items) async {
                  await _repo.bulkDeleteUniformConfigurations(items.map((i) => i.id).toList());
                  await _loadData();
                },
                headerAction: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _showManageGarmentsDialog(),
                      icon: const Icon(Icons.style_outlined, size: 18),
                      label: const Text('Manage Garment Catalog'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primaryNavy,
                        side: const BorderSide(color: AppTheme.primaryNavy),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: () => _showConfigDialog(),
                      icon: const Icon(Icons.add),
                      label: const Text('Add / Batch Configure Rule'),
                    ),
                  ],
                ),
                columns: [
                  AppDataTableColumn<UniformConfigModel>(
                    label: 'S.No',
                    builder: (cfg) => Text(
                      '${_configs.indexOf(cfg) + 1}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ),
                  AppDataTableColumn<UniformConfigModel>(
                    label: 'Class Level',
                    builder: (cfg) => Text(
                      cfg.className,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                  ),
                  AppDataTableColumn<UniformConfigModel>(
                    label: 'Gender',
                    builder: (cfg) => Chip(
                      label: Text(
                        cfg.gender,
                        style: const TextStyle(fontSize: 11),
                      ),
                      backgroundColor: cfg.gender == 'Boys'
                          ? Colors.blue.withValues(alpha: 0.1)
                          : Colors.pink.withValues(alpha: 0.1),
                    ),
                  ),
                  AppDataTableColumn<UniformConfigModel>(
                    label: 'Garment Item',
                    builder: (cfg) => Text(
                      cfg.uniformItemName,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  AppDataTableColumn<UniformConfigModel>(
                    label: 'Fabric Required Per Set',
                    builder: (cfg) => Text(
                      '${cfg.meter.toStringAsFixed(2)} meters / set',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.indigo,
                      ),
                    ),
                  ),
                  AppDataTableColumn<UniformConfigModel>(
                    label: 'Actions',
                    builder: (cfg) => Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.edit,
                            color: Colors.indigo,
                            size: 18,
                          ),
                          tooltip: 'Edit Rule',
                          onPressed: () => _showConfigDialog(cfg),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete,
                            color: Colors.red,
                            size: 18,
                          ),
                          tooltip: 'Delete Rule',
                          onPressed: () => _showDeleteDialog(cfg),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const UniformSectionFooterNav(currentTab: AppTab.uniformConfigs),
          ],
        ),
      ),
    );
  }
}

class _GarmentTypeableSelector extends StatefulWidget {
  final List<UniformItemModel> items;
  final int? selectedItemId;
  final ValueChanged<UniformItemModel> onItemSelected;
  final ValueChanged<UniformItemModel> onEditItem;
  final ValueChanged<String?> onAddNew;
  final VoidCallback onManageAll;

  const _GarmentTypeableSelector({
    required this.items,
    required this.selectedItemId,
    required this.onItemSelected,
    required this.onEditItem,
    required this.onAddNew,
    required this.onManageAll,
  });

  @override
  State<_GarmentTypeableSelector> createState() => _GarmentTypeableSelectorState();
}

class _GarmentTypeableSelectorState extends State<_GarmentTypeableSelector> {
  late TextEditingController _searchController;
  final FocusNode _focusNode = FocusNode();
  bool _isExpanded = false;

  @override
  void initState() {
    super.initState();
    final cur = _findSelectedItem();
    _searchController = TextEditingController(
      text: cur != null && cur.id != 0 ? '${cur.name} (${cur.code})' : '',
    );
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) {
        setState(() => _isExpanded = true);
      }
    });
  }

  @override
  void didUpdateWidget(covariant _GarmentTypeableSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedItemId != oldWidget.selectedItemId ||
        widget.items != oldWidget.items) {
      final cur = _findSelectedItem();
      if (!_focusNode.hasFocus && cur != null && cur.id != 0) {
        _searchController.text = '${cur.name} (${cur.code})';
      }
    }
  }

  UniformItemModel? _findSelectedItem() {
    if (widget.items.isEmpty) return null;
    return widget.items.firstWhere(
      (i) => i.id == widget.selectedItemId,
      orElse: () => widget.items.first,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  List<UniformItemModel> _filterItems() {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return widget.items;
    final cur = _findSelectedItem();
    if (cur != null && '${cur.name} (${cur.code})'.toLowerCase() == q) {
      return widget.items;
    }
    return widget.items.where((i) {
      return i.name.toLowerCase().contains(q) ||
          i.code.toLowerCase().contains(q) ||
          i.itemType.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final cur = _findSelectedItem();
    final filtered = _filterItems();
    final typedText = _searchController.text.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Text(
              'Uniform Garment Item*',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: AppTheme.primaryNavy,
              ),
            ),
            const Spacer(),
            if (cur != null && cur.id != 0)
              InkWell(
                onTap: () => widget.onEditItem(cur),
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.indigo.shade50,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.indigo.shade200),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.edit, size: 12, color: AppTheme.primaryNavy),
                      SizedBox(width: 4),
                      Text(
                        'Edit Garment',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryNavy,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(width: 6),
            InkWell(
              onTap: () => widget.onAddNew(null),
              borderRadius: BorderRadius.circular(4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.teal.shade200),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add, size: 12, color: Colors.teal),
                    SizedBox(width: 4),
                    Text(
                      '+ Add New',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              onTap: widget.onManageAll,
              borderRadius: BorderRadius.circular(4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.list_alt, size: 12, color: Colors.black87),
                    SizedBox(width: 4),
                    Text(
                      'Manage All',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _searchController,
          focusNode: _focusNode,
          onChanged: (_) {
            setState(() {
              _isExpanded = true;
            });
          },
          decoration: InputDecoration(
            hintText: 'Type to search garment or click to choose...',
            prefixIcon: const Icon(Icons.dry_cleaning_outlined, size: 20, color: AppTheme.primaryNavy),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_searchController.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    tooltip: 'Clear input',
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _isExpanded = true;
                      });
                    },
                  ),
                IconButton(
                  icon: Icon(_isExpanded ? Icons.arrow_drop_up : Icons.arrow_drop_down, color: AppTheme.primaryNavy),
                  tooltip: _isExpanded ? 'Hide Options' : 'Show All Options',
                  onPressed: () {
                    setState(() {
                      _isExpanded = !_isExpanded;
                      if (_isExpanded && !_focusNode.hasFocus) {
                        _focusNode.requestFocus();
                      }
                    });
                  },
                ),
              ],
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppTheme.primaryNavy, width: 1.5),
            ),
          ),
        ),
        if (_isExpanded) ...[
          const SizedBox(height: 4),
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.primaryNavy.withValues(alpha: 0.3)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = filtered[index];
                      final isSelected = item.id == widget.selectedItemId;
                      return InkWell(
                        onTap: () {
                          widget.onItemSelected(item);
                          _searchController.text = '${item.name} (${item.code})';
                          setState(() => _isExpanded = false);
                          _focusNode.unfocus();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          color: isSelected ? Colors.indigo.shade50 : Colors.transparent,
                          child: Row(
                            children: [
                              Icon(
                                isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                                size: 16,
                                color: isSelected ? AppTheme.primaryNavy : Colors.grey.shade400,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${item.name} (${item.code})',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                        color: isSelected ? AppTheme.primaryNavy : Colors.black87,
                                      ),
                                    ),
                                    Text(
                                      'Type: ${item.itemType} | Unit: ${item.unit}',
                                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 16, color: Colors.indigo),
                                tooltip: 'Edit "${item.name}"',
                                onPressed: () => widget.onEditItem(item),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (filtered.isEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        Text(
                          'No garment found matching "$typedText"',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                        ),
                        const SizedBox(height: 8),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.accentCyan,
                            foregroundColor: Colors.white,
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () {
                            setState(() => _isExpanded = false);
                            _focusNode.unfocus();
                            widget.onAddNew(typedText);
                          },
                          icon: const Icon(Icons.add, size: 14),
                          label: Text('Create "$typedText" as Garment'),
                        ),
                      ],
                    ),
                  ),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
                    border: Border(top: BorderSide(color: Colors.grey.shade200)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton.icon(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: () {
                          setState(() => _isExpanded = false);
                          _focusNode.unfocus();
                          widget.onAddNew(null);
                        },
                        icon: const Icon(Icons.add, size: 14, color: Colors.teal),
                        label: const Text(
                          '+ Add Garment Item',
                          style: TextStyle(fontSize: 11, color: Colors.teal, fontWeight: FontWeight.bold),
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: () {
                          setState(() => _isExpanded = false);
                          _focusNode.unfocus();
                          widget.onManageAll();
                        },
                        icon: const Icon(Icons.settings, size: 14, color: AppTheme.primaryNavy),
                        label: const Text(
                          'Manage Catalog',
                          style: TextStyle(fontSize: 11, color: AppTheme.primaryNavy, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
