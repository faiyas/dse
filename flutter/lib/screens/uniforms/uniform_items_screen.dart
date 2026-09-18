import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../providers/navigation_provider.dart';
import '../../repositories/master_dropdown_repository.dart';
import '../../repositories/uniform_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/excel_action_toolbar.dart';
import '../../widgets/uniform_section_stepper_header.dart';

class UniformItemsScreen extends StatefulWidget {
  const UniformItemsScreen({super.key});

  @override
  State<UniformItemsScreen> createState() => _UniformItemsScreenState();
}

class _UniformItemsScreenState extends State<UniformItemsScreen> {
  final UniformRepository _repo = UniformRepository();
  final MasterDropdownRepository _masterRepo = MasterDropdownRepository();
  final ExcelService _excelService = ExcelService();

  List<UniformItemModel> _items = [];
  bool _isLoading = true;
  String _selectedCategory = 'All'; // 'All', 'Garment', 'Shoe', 'Bag'
  String _searchQuery = '';

  List<String> _unitOptions = [];

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  Future<void> _loadItems() async {
    setState(() => _isLoading = true);
    final data = await _repo.getUniformItems();
    final dbUnits = await _masterRepo.getOptionValues('MeasurementUnit', activeOnly: true);
    setState(() {
      _items = data;
      _unitOptions = dbUnits.toSet().toList();
      _isLoading = false;
    });
  }

  List<UniformItemModel> get _displayedItems {
    List<UniformItemModel> list = _selectedCategory == 'All'
        ? _items
        : _items.where((i) => i.itemType.toLowerCase() == _selectedCategory.toLowerCase()).toList();
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((i) {
        if (i.code.toLowerCase().contains(q)) return true;
        if (i.name.toLowerCase().contains(q)) return true;
        if (i.itemType.toLowerCase().contains(q)) return true;
        if ((i.unit).toLowerCase().contains(q)) return true;
        return false;
      }).toList();
    }
    return list;
  }

  void _showUniformItemDialog([UniformItemModel? existing, String defaultItemType = 'Garment']) {
    String currentType = existing?.itemType ?? defaultItemType;
    final nameController = TextEditingController(text: existing?.name ?? '');
    final codeController = TextEditingController(text: existing?.code ?? '');
    final rateController = TextEditingController(
      text: existing != null && existing.ratePerMeter > 0
          ? existing.ratePerMeter.toStringAsFixed(2)
          : '',
    );
    final descController = TextEditingController(
      text: existing?.description ?? '',
    );

    String defaultUnitForType(String type) {
      if (type.toLowerCase() == 'shoe') return 'Pairs';
      if (type.toLowerCase() == 'bag') return 'Pieces';
      return 'Meters';
    }

    String unit = existing?.unit ?? defaultUnitForType(currentType);

    List<String> getAvailableUnits(String type) {
      if (type.toLowerCase() == 'shoe') return ['Pairs'];
      if (type.toLowerCase() == 'bag') return ['Pieces'];
      final gList = _unitOptions.where((u) => u != 'Pairs' && u != 'Pieces').toList();
      if (!gList.contains('Meters')) gList.insert(0, 'Meters');
      return gList;
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          String typeTitle = currentType.toLowerCase() == 'shoe'
              ? 'Shoe Item'
              : currentType.toLowerCase() == 'bag'
                  ? 'School Bag Item'
                  : 'Garment Item';
          String nameLabel = currentType.toLowerCase() == 'shoe'
              ? 'Shoe Model / Name* (e.g. Black Leather Shoes)'
              : currentType.toLowerCase() == 'bag'
                  ? 'School Bag Model / Name* (e.g. Standard School Bag)'
                  : 'Garment Name* (e.g. Half Sleeve Shirt)';
          String codeLabel = currentType.toLowerCase() == 'shoe'
              ? 'Shoe Code* (e.g. SHOE_BLACK)'
              : currentType.toLowerCase() == 'bag'
                  ? 'Bag Code* (e.g. BAG_STD)'
                  : 'Garment Code* (e.g. UNI_SHIRT)';
          String rateLabel = currentType.toLowerCase() == 'shoe'
              ? 'Price / Pair (₹)*'
              : currentType.toLowerCase() == 'bag'
                  ? 'Price / Bag (₹)*'
                  : 'Rate / Metre (₹)*';

          final currentUnits = getAvailableUnits(currentType);
          if (!currentUnits.contains(unit)) {
            unit = currentUnits.first;
          }

          return AlertDialog(
            title: Row(
              children: [
                Icon(
                  currentType.toLowerCase() == 'shoe'
                      ? Icons.snowshoeing_outlined
                      : currentType.toLowerCase() == 'bag'
                          ? Icons.backpack_outlined
                          : Icons.dry_cleaning,
                  color: currentType.toLowerCase() == 'shoe'
                      ? Colors.brown
                      : currentType.toLowerCase() == 'bag'
                          ? Colors.teal
                          : AppTheme.primaryNavy,
                ),
                const SizedBox(width: 10),
                Text(existing == null ? 'Add $typeTitle Master' : 'Edit $typeTitle'),
              ],
            ),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Item Type Selector
                    if (existing == null) ...[
                      Row(
                        children: [
                          const Text(
                            'Item Category:',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          const SizedBox(width: 12),
                          SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(
                                value: 'Garment',
                                label: Text('👔 Garment'),
                              ),
                              ButtonSegment(
                                value: 'Shoe',
                                label: Text('👞 Shoe'),
                              ),
                              ButtonSegment(
                                value: 'Bag',
                                label: Text('🎒 Bag'),
                              ),
                            ],
                            selected: {currentType},
                            onSelectionChanged: (newVal) {
                              setDialogState(() {
                                currentType = newVal.first;
                                unit = defaultUnitForType(currentType);
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],

                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: nameLabel,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: codeController,
                      decoration: InputDecoration(
                        labelText: codeLabel,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            value: currentUnits.contains(unit) ? unit : currentUnits.first,
                            decoration: InputDecoration(
                              labelText: 'Measurement Unit',
                              hintText: 'Select unit',
                              border: const OutlineInputBorder(),
                              helperText: currentType.toLowerCase() == 'shoe'
                                  ? 'Fixed for footwear'
                                  : currentType.toLowerCase() == 'bag'
                                      ? 'Fixed for school bags'
                                      : 'Fabric measurement',
                            ),
                            items: [
                              ...currentUnits.map(
                                (u) => DropdownMenuItem(value: u, child: Text(u)),
                              ),
                              if (currentType.toLowerCase() == 'garment')
                                const DropdownMenuItem(
                                  value: '__ADD_NEW__',
                                  child: Text('➕ Add Custom Unit...'),
                                ),
                            ],
                            onChanged: (val) async {
                              if (val == '__ADD_NEW__') {
                                final newU = await _promptCustomValue(
                                  'Custom Measurement Unit',
                                  'e.g. Sets / Metres',
                                );
                                if (newU != null && newU.isNotEmpty) {
                                  await _masterRepo.addOption('MeasurementUnit', newU);
                                  setState(() => _unitOptions.add(newU));
                                  setDialogState(() {
                                    unit = newU;
                                  });
                                }
                              } else if (val != null) {
                                setDialogState(() => unit = val);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: rateController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: rateLabel,
                              hintText: currentType.toLowerCase() == 'shoe'
                                  ? 'e.g. 350.00'
                                  : currentType.toLowerCase() == 'bag'
                                      ? 'e.g. 450.00'
                                      : 'e.g. 61.81',
                              prefixText: '₹ ',
                              border: const OutlineInputBorder(),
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
                        labelText: 'Description (Optional)',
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
                  backgroundColor: currentType == 'Shoe'
                      ? Colors.brown
                      : currentType == 'Bag'
                          ? Colors.teal
                          : AppTheme.primaryNavy,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final name = nameController.text.trim();
                  final code = codeController.text.trim().toUpperCase();
                  final rate = double.tryParse(rateController.text.trim()) ?? 0.0;
                  if (name.isNotEmpty && code.isNotEmpty) {
                    if (existing == null) {
                      await _repo.addUniformItem(
                        code: code,
                        name: name,
                        unit: unit ?? defaultUnitForType(currentType),
                        description: descController.text.trim().isEmpty
                            ? null
                            : descController.text.trim(),
                        ratePerMeter: rate,
                        itemType: currentType,
                      );
                    } else {
                      await _repo.updateUniformItem(
                        id: existing.id,
                        code: code,
                        name: name,
                        unit: unit ?? defaultUnitForType(currentType),
                        description: descController.text.trim().isEmpty
                            ? null
                            : descController.text.trim(),
                        ratePerMeter: rate,
                        itemType: currentType,
                      );
                    }
                    if (mounted) Navigator.pop(ctx);
                    _loadItems();
                  }
                },
                child: Text(existing == null ? 'Save $typeTitle' : 'Update Item'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<String?> _promptCustomValue(String title, String hint) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add $title'),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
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

  void _showDeleteDialog(UniformItemModel item) {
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
        content: Text('Delete item "${item.name}" (${item.code})?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _repo.deleteUniformItem(item.id);
              if (mounted) Navigator.pop(ctx);
              _loadItems();
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayed = _displayedItems;
    final garmentCount = _items.where((i) => i.isGarment).length;
    final shoeCount = _items.where((i) => i.isShoe).length;
    final bagCount = _items.where((i) => i.isBag).length;

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const UniformSectionStepperHeader(activeTab: AppTab.uniformItems),
            const SizedBox(height: 12),
            ExcelActionToolbar(
              title: 'Uniform, Shoe & Bag Master Excel Operations',
              onGenerateTemplate: () =>
                  _excelService.generateUniformItemsTemplate(),
              onImportExcel: (path) =>
                  _excelService.importUniformItemsFromExcel(path),
              onExportData: () => _excelService.exportUniformItemsToExcel(),
              onRefresh: _loadItems,
            ),
            const SizedBox(height: 12),

            // Category Tabs Filter Row
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Row(
                children: [
                  const Icon(Icons.filter_alt_outlined, color: AppTheme.primaryNavy, size: 20),
                  const SizedBox(width: 10),
                  const Text(
                    'Item Category Filter:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.primaryNavy),
                  ),
                  const SizedBox(width: 14),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilterChip(
                        label: Text('All Items (${_items.length})'),
                        selected: _selectedCategory == 'All',
                        onSelected: (sel) => setState(() => _selectedCategory = 'All'),
                        selectedColor: AppTheme.primaryNavy,
                        labelStyle: TextStyle(
                          color: _selectedCategory == 'All' ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      FilterChip(
                        avatar: const Text('👔', style: TextStyle(fontSize: 13)),
                        label: Text('Garments ($garmentCount)'),
                        selected: _selectedCategory == 'Garment',
                        onSelected: (sel) => setState(() => _selectedCategory = 'Garment'),
                        selectedColor: Colors.indigo,
                        labelStyle: TextStyle(
                          color: _selectedCategory == 'Garment' ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      FilterChip(
                        avatar: const Text('👞', style: TextStyle(fontSize: 13)),
                        label: Text('Shoes ($shoeCount)'),
                        selected: _selectedCategory == 'Shoe',
                        onSelected: (sel) => setState(() => _selectedCategory = 'Shoe'),
                        selectedColor: Colors.brown,
                        labelStyle: TextStyle(
                          color: _selectedCategory == 'Shoe' ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      FilterChip(
                        avatar: const Text('🎒', style: TextStyle(fontSize: 13)),
                        label: Text('School Bags ($bagCount)'),
                        selected: _selectedCategory == 'Bag',
                        onSelected: (sel) => setState(() => _selectedCategory = 'Bag'),
                        selectedColor: Colors.teal,
                        labelStyle: TextStyle(
                          color: _selectedCategory == 'Bag' ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            AppDataTable<UniformItemModel>(
              isLoading: _isLoading,
              data: displayed,
              shrinkWrap: true,
              minTableHeight: 480,
              dataRowMinHeight: 58,
              dataRowMaxHeight: 76,
              headingRowHeight: 50,
              searchHint: 'Search item code, garment name, shoe, bag...',
              onSearchChanged: (q) => setState(() => _searchQuery = q),
              itemType: 'Catalogue Item',
              onBulkDelete: (items) async {
                await _repo.bulkDeleteUniformItems(items.map((i) => i.id).toList());
                await _loadItems();
              },
              headerAction: Row(
                children: [
                  ElevatedButton.icon(
                    onPressed: () => _showUniformItemDialog(null, 'Garment'),
                    icon: const Icon(Icons.dry_cleaning, size: 16),
                    label: const Text('+ Add Garment'),
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryNavy, foregroundColor: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () => _showUniformItemDialog(null, 'Shoe'),
                    icon: const Icon(Icons.snowshoeing_outlined, size: 16),
                    label: const Text('+ Add Shoe'),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.brown, foregroundColor: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () => _showUniformItemDialog(null, 'Bag'),
                    icon: const Icon(Icons.backpack_outlined, size: 16),
                    label: const Text('+ Add School Bag'),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white),
                  ),
                ],
              ),
              columns: [
                AppDataTableColumn<UniformItemModel>(
                  label: 'S.No',
                  builder: (item) => Text(
                    '${displayed.indexOf(item) + 1}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ),
                AppDataTableColumn<UniformItemModel>(
                  label: 'Category',
                  builder: (item) {
                    Color badgeColor = Colors.indigo;
                    IconData icon = Icons.dry_cleaning;
                    String label = 'Garment';
                    if (item.isShoe) {
                      badgeColor = Colors.brown;
                      icon = Icons.snowshoeing_outlined;
                      label = 'Shoe';
                    } else if (item.isBag) {
                      badgeColor = Colors.teal;
                      icon = Icons.backpack_outlined;
                      label = 'Bag';
                    }
                    return Chip(
                      avatar: Icon(icon, color: badgeColor, size: 14),
                      label: Text(
                        label,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: badgeColor),
                      ),
                      backgroundColor: badgeColor.withValues(alpha: 0.08),
                      visualDensity: VisualDensity.compact,
                    );
                  },
                ),
                AppDataTableColumn<UniformItemModel>(
                  label: 'Code',
                  builder: (item) => Text(
                    item.code,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ),
                AppDataTableColumn<UniformItemModel>(
                  label: 'Item Name',
                  builder: (item) => Text(
                    item.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                AppDataTableColumn<UniformItemModel>(
                  label: 'Unit',
                  builder: (item) => Chip(
                    label: Text(
                      item.unit,
                      style: const TextStyle(fontSize: 11),
                    ),
                    backgroundColor: Colors.indigo.withValues(alpha: 0.08),
                  ),
                ),
                AppDataTableColumn<UniformItemModel>(
                  label: 'Price / Rate',
                  isNumeric: true,
                  builder: (item) {
                    String suffix = item.isShoe ? '/ pair' : item.isBag ? '/ bag' : '/ m';
                    return Text(
                      item.ratePerMeter > 0
                          ? '₹ ${item.ratePerMeter.toStringAsFixed(2)} $suffix'
                          : '—',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.successGreen,
                      ),
                    );
                  },
                ),
                AppDataTableColumn<UniformItemModel>(
                  label: 'Description',
                  builder: (item) => Text(
                    item.description ?? '—',
                    style: const TextStyle(color: AppTheme.textMuted),
                  ),
                ),
                AppDataTableColumn<UniformItemModel>(
                  label: 'Actions',
                  builder: (item) => Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.edit,
                          color: Colors.indigo,
                          size: 18,
                        ),
                        tooltip: 'Edit Item',
                        onPressed: () => _showUniformItemDialog(item, item.itemType),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete,
                          color: Colors.red,
                          size: 18,
                        ),
                        tooltip: 'Delete Item',
                        onPressed: () => _showDeleteDialog(item),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const UniformSectionFooterNav(currentTab: AppTab.uniformItems),
          ],
        ),
      ),
    );
  }
}
