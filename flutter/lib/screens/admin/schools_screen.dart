import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../repositories/school_repository.dart';
import '../../repositories/student_repository.dart';
import '../../repositories/zone_repository.dart';
import '../../services/excel_service.dart';
import '../../widgets/app_data_table.dart';
import '../../widgets/dashboard/dashboard_header.dart';
import '../../widgets/excel_action_toolbar.dart';

class SchoolsScreen extends StatefulWidget {
  const SchoolsScreen({super.key});

  @override
  State<SchoolsScreen> createState() => _SchoolsScreenState();
}

class _SchoolsScreenState extends State<SchoolsScreen> {
  final SchoolRepository _schoolRepo = SchoolRepository();
  final ZoneRepository _zoneRepo = ZoneRepository();
  final StudentRepository _studentRepo = StudentRepository();
  final ExcelService _excelService = ExcelService();

  List<SchoolItem> _schools = [];
  List<ZoneItem> _zones = [];
  List<ClassLevelItem> _classLevels = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _regionFilter = 'All Regions';
  String _zoneFilter = 'All Zones';
  String _statusFilter = 'All Statuses';
  String _mgmtFilter = 'All Management Types';

  List<String> get _regionOptions {
    final set = <String>{'All Regions'};
    for (var z in _zones) {
      if (z.regionName.isNotEmpty) {
        set.add(z.regionName);
      }
    }
    return set.toList();
  }

  List<String> get _zoneOptions {
    final set = <String>{'All Zones'};
    for (var z in _zones) {
      if (_regionFilter == 'All Regions' || z.regionName == _regionFilter) {
        set.add(z.name);
      }
    }
    return set.toList();
  }

  List<SchoolItem> get _filteredSchools {
    return _schools.where((s) {
      if (_regionFilter != 'All Regions' && s.regionName != _regionFilter) {
        return false;
      }
      if (_zoneFilter != 'All Zones' && s.zoneName != _zoneFilter) {
        return false;
      }
      if (_statusFilter != 'All Statuses' && s.status != _statusFilter) {
        return false;
      }
      if (_mgmtFilter != 'All Management Types') {
        if (_mgmtFilter.contains('Aided')) {
          if (s.managementType != 'Government-Aided' && s.managementType != 'Govt Aided') {
            return false;
          }
        } else if (s.managementType != _mgmtFilter) {
          return false;
        }
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchName = s.name.toLowerCase().contains(q);
        final matchCode = s.udiseCode.toLowerCase().contains(q);
        final matchZone = s.zoneName.toLowerCase().contains(q);
        final matchAddr = (s.address ?? '').toLowerCase().contains(q);
        if (!matchName && !matchCode && !matchZone && !matchAddr) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final sData = await _schoolRepo.getSchools(searchQuery: _searchQuery);
    final zData = await _zoneRepo.getZones();
    final cData = await _studentRepo.getClassLevels();
    setState(() {
      _schools = sData;
      _zones = zData;
      _classLevels = cData;
      _isLoading = false;
    });
  }

  List<String> _parseClasses(String? csvStr) {
    if (csvStr == null || csvStr.trim().isEmpty || csvStr == 'All') {
      return _classLevels.map((c) => c.name).toList();
    }
    return csvStr
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  String _formatClassesToCsv(List<String> selected) {
    if (selected.isEmpty) return '';
    return selected.join(', ');
  }

  void _showSchoolDialog([SchoolItem? existing]) {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final udiseController = TextEditingController(
      text: existing != null
          ? existing.udiseCode
          : '33${DateTime.now().millisecondsSinceEpoch.toString().substring(4)}',
    );
    final pincodeController = TextEditingController(
      text: existing?.address ?? '',
    );
    final hmController = TextEditingController(
      text: existing?.headmasterName ?? '',
    );
    final phoneController = TextEditingController(text: existing?.phone ?? '');

    int? selectedZoneId =
        existing?.zoneId ?? (_zones.isNotEmpty ? _zones.first.id : null);
    String status = existing?.status ?? 'Active';
    String selectedManagementType = existing?.managementType ?? 'Government';

    final allAvailableClasses = _classLevels.isNotEmpty
        ? _classLevels.map((c) => c.name).toList()
        : [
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

    // 1. Uniform
    bool uEnable = existing?.uniformEnabled ?? true;
    List<String> uSelected = existing != null
        ? _parseClasses(existing.uniformClasses)
        : List.from(allAvailableClasses);

    // 2. NCERT Textbooks
    bool nEnable = existing?.ncertEnabled ?? true;
    List<String> nSelected = existing != null
        ? _parseClasses(existing.ncertClasses)
        : List.from(allAvailableClasses);

    // 3. Samacheer Textbooks
    bool sEnable = existing?.samacheerEnabled ?? true;
    List<String> sSelected = existing != null
        ? _parseClasses(existing.samacheerClasses)
        : List.from(allAvailableClasses);

    // 4. Cursive Notebooks
    bool cursEnable = existing?.cursiveNotebookEnabled ?? true;
    List<String> cursSelected = existing != null
        ? _parseClasses(existing.cursiveNotebookClasses)
        : List.from(allAvailableClasses);

    // 5. Exercise Notebooks
    bool exeEnable = existing?.exerciseNotebookEnabled ?? true;
    List<String> exeSelected = existing != null
        ? _parseClasses(existing.exerciseNotebookClasses)
        : List.from(allAvailableClasses);

    if (_zones.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'At least one Sub-District Zone must be configured first.',
          ),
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
                ? 'Add School Directory Entry'
                : 'Edit School Directory Entry',
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 620,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<int>(
                    value: _zones.any((z) => z.id == selectedZoneId)
                        ? selectedZoneId
                        : (_zones.isNotEmpty ? _zones.first.id : null),
                    decoration: const InputDecoration(
                      labelText: 'Sub-District Zone* (Mandatory)',
                    ),
                    items: _zones
                        .map(
                          (z) => DropdownMenuItem(
                            value: z.id,
                            child: Text(z.name),
                          ),
                        )
                        .toList(),
                    onChanged: (val) =>
                        setDialogState(() => selectedZoneId = val),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'School Name* (Mandatory)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedManagementType.toLowerCase().contains('aided')
                        ? 'Government-Aided'
                        : 'Government',
                    decoration: const InputDecoration(
                      labelText: 'School Management Type*',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'Government',
                        child: Text('Government'),
                      ),
                      DropdownMenuItem(
                        value: 'Government-Aided',
                        child: Text('Government-Aided'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedManagementType = val);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: udiseController,
                    decoration: const InputDecoration(
                      labelText: 'UDISE Code (Optional)',
                      helperText: 'Auto-generated if left blank',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: hmController,
                          decoration: const InputDecoration(
                            labelText: 'Headmaster Name (Optional)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: phoneController,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Phone No. (Optional)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pincodeController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Pincode (Optional)',
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Active Scheme Benefits & Multiple Class Selection',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                  const Text(
                    'Select enabled schemes and choose multiple covered class levels for each benefit:',
                    style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                  ),
                  const Divider(height: 16),

                  // Scheme 1: Uniform
                  _buildMultiSelectSchemeRow(
                    title: 'Uniform Scheme (2-Set Multiplier)',
                    enabled: uEnable,
                    allClasses: allAvailableClasses,
                    selectedClasses: uSelected,
                    color: Colors.indigo,
                    onToggle: (v) => setDialogState(() => uEnable = v),
                    onSelectionChanged: (updated) =>
                        setDialogState(() => uSelected = updated),
                  ),
                  const SizedBox(height: 12),

                  // Scheme 2: NCERT
                  _buildMultiSelectSchemeRow(
                    title: 'NCERT Textbooks Scheme',
                    enabled: nEnable,
                    allClasses: allAvailableClasses,
                    selectedClasses: nSelected,
                    color: Colors.teal,
                    onToggle: (v) => setDialogState(() => nEnable = v),
                    onSelectionChanged: (updated) =>
                        setDialogState(() => nSelected = updated),
                  ),
                  const SizedBox(height: 12),

                  // Scheme 3: Samacheer
                  _buildMultiSelectSchemeRow(
                    title: 'Samacheer Kalvi Textbooks Scheme',
                    enabled: sEnable,
                    allClasses: allAvailableClasses,
                    selectedClasses: sSelected,
                    color: Colors.amber.shade900,
                    onToggle: (v) => setDialogState(() => sEnable = v),
                    onSelectionChanged: (updated) =>
                        setDialogState(() => sSelected = updated),
                  ),
                  const SizedBox(height: 12),

                  // Scheme 4: Cursive Notebooks
                  _buildMultiSelectSchemeRow(
                    title: 'Cursive Notebooks Scheme',
                    enabled: cursEnable,
                    allClasses: allAvailableClasses,
                    selectedClasses: cursSelected,
                    color: Colors.purple,
                    onToggle: (v) => setDialogState(() => cursEnable = v),
                    onSelectionChanged: (updated) =>
                        setDialogState(() => cursSelected = updated),
                  ),
                  const SizedBox(height: 12),

                  // Scheme 5: Exercise Notebooks
                  _buildMultiSelectSchemeRow(
                    title: 'Exercise Notebooks Scheme',
                    enabled: exeEnable,
                    allClasses: allAvailableClasses,
                    selectedClasses: exeSelected,
                    color: Colors.deepOrange,
                    onToggle: (v) => setDialogState(() => exeEnable = v),
                    onSelectionChanged: (updated) =>
                        setDialogState(() => exeSelected = updated),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            Row(
              children: [
                if (existing != null)
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showDeleteDialog(existing);
                    },
                    icon: const Icon(Icons.delete_outline, color: Colors.red, size: 16),
                    label: const Text('Delete School', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () async {
                    final name = nameController.text.trim();
                    String udise = udiseController.text.trim();
                    if (udise.isEmpty) {
                      udise =
                          '33${DateTime.now().millisecondsSinceEpoch.toString().substring(4)}';
                    }

                    if (name.isNotEmpty && selectedZoneId != null) {
                      if (existing == null) {
                        await _schoolRepo.addSchool(
                          zoneId: selectedZoneId!,
                          name: name,
                          udiseCode: udise,
                          address: pincodeController.text.trim().isEmpty
                              ? null
                              : pincodeController.text.trim(),
                          headmasterName: hmController.text.trim().isEmpty
                              ? null
                              : hmController.text.trim(),
                          phone: phoneController.text.trim().isEmpty
                              ? null
                              : phoneController.text.trim(),
                          status: status,
                          managementType: selectedManagementType,
                          uniformEnabled: uEnable,
                          uniformClasses: _formatClassesToCsv(uSelected),
                          ncertEnabled: nEnable,
                          ncertClasses: _formatClassesToCsv(nSelected),
                          samacheerEnabled: sEnable,
                          samacheerClasses: _formatClassesToCsv(sSelected),
                          cursiveNotebookEnabled: cursEnable,
                          cursiveNotebookClasses: _formatClassesToCsv(cursSelected),
                          exerciseNotebookEnabled: exeEnable,
                          exerciseNotebookClasses: _formatClassesToCsv(exeSelected),
                        );
                      } else {
                        await _schoolRepo.updateSchool(
                          id: existing.id,
                          zoneId: selectedZoneId!,
                          name: name,
                          udiseCode: udise,
                          address: pincodeController.text.trim().isEmpty
                              ? null
                              : pincodeController.text.trim(),
                          headmasterName: hmController.text.trim().isEmpty
                              ? null
                              : hmController.text.trim(),
                          phone: phoneController.text.trim().isEmpty
                              ? null
                              : phoneController.text.trim(),
                          status: status,
                          managementType: selectedManagementType,
                          uniformEnabled: uEnable,
                          uniformClasses: _formatClassesToCsv(uSelected),
                          ncertEnabled: nEnable,
                          ncertClasses: _formatClassesToCsv(nSelected),
                          samacheerEnabled: sEnable,
                          samacheerClasses: _formatClassesToCsv(sSelected),
                          cursiveNotebookEnabled: cursEnable,
                          cursiveNotebookClasses: _formatClassesToCsv(cursSelected),
                          exerciseNotebookEnabled: exeEnable,
                          exerciseNotebookClasses: _formatClassesToCsv(exeSelected),
                        );
                      }
                      if (mounted) Navigator.pop(ctx);
                      _loadData();
                    }
                  },
                  child: Text(existing == null ? 'Save School' : 'Update School'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMultiSelectSchemeRow({
    required String title,
    required bool enabled,
    required List<String> allClasses,
    required List<String> selectedClasses,
    required Color color,
    required ValueChanged<bool> onToggle,
    required ValueChanged<List<String>> onSelectionChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: enabled ? color.withValues(alpha: 0.05) : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: enabled ? color.withValues(alpha: 0.3) : Colors.grey.shade300,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Checkbox(
                value: enabled,
                activeColor: color,
                onChanged: (v) => onToggle(v ?? false),
              ),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: enabled ? AppTheme.primaryNavy : Colors.grey,
                  ),
                ),
              ),
              if (enabled) ...[
                TextButton(
                  onPressed: () => onSelectionChanged(List.from(allClasses)),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text(
                    'Select All',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
                TextButton(
                  onPressed: () => onSelectionChanged([]),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text(
                    'Clear',
                    style: TextStyle(fontSize: 11, color: Colors.red),
                  ),
                ),
              ],
            ],
          ),
          if (enabled) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: allClasses.map((className) {
                  final isSelected = selectedClasses.contains(className);
                  return FilterChip(
                    label: Text(
                      className,
                      style: TextStyle(
                        fontSize: 11,
                        color: isSelected ? Colors.white : Colors.black87,
                      ),
                    ),
                    selected: isSelected,
                    selectedColor: color,
                    checkmarkColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                    onSelected: (selected) {
                      final updated = List<String>.from(selectedClasses);
                      if (selected) {
                        updated.add(className);
                      } else {
                        updated.remove(className);
                      }
                      onSelectionChanged(updated);
                    },
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showDeleteDialog(SchoolItem item) {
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
        content: Text('Delete school "${item.name}" (${item.udiseCode})?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _schoolRepo.deleteSchool(item.id);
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
            DashboardHeader(
              title: 'Schools & Benefits Directory Master',
              subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • PUDUCHERRY REGISTERED INSTITUTIONS',
              contextText: '${_schools.length} Total Registered Institutions (${_filteredSchools.length} Filtered)',
              statusBadgeText: 'LIVE STATE DIRECTORY',
              statusBadgeColor: AppTheme.successGreen,
              leadingIcon: const Icon(Icons.school_outlined, color: Colors.white, size: 24),
              actions: [
                ElevatedButton.icon(
                  onPressed: () => _showSchoolDialog(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add School'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryGold,
                    foregroundColor: AppTheme.primaryDarkNavy,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ExcelActionToolbar(
              title: 'School Directory Excel Operations',
              onGenerateTemplate: () => _excelService.generateSchoolsTemplate(),
              onImportExcel: (path) =>
                  _excelService.importSchoolsFromExcel(path),
              onExportData: () => _excelService.exportSchoolsToExcel(),
              onRefresh: _loadData,
            ),
            const SizedBox(height: 12),
            AppDataTable<SchoolItem>(
              isLoading: _isLoading,
              data: _filteredSchools,
              shrinkWrap: true,
              minTableHeight: 480,
              dataRowMinHeight: 58,
              dataRowMaxHeight: 76,
              headingRowHeight: 50,
              searchHint: 'Search by name, code, village...',
              onSearchChanged: (query) {
                setState(() => _searchQuery = query);
              },
              filterWidgets: [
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
                      value: _regionOptions.contains(_regionFilter)
                          ? _regionFilter
                          : _regionOptions.first,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMain,
                      ),
                      items: _regionOptions
                          .map(
                            (r) => DropdownMenuItem(value: r, child: Text(r)),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _regionFilter = val;
                            _zoneFilter = 'All Zones';
                          });
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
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
                      value: _zoneOptions.contains(_zoneFilter)
                          ? _zoneFilter
                          : _zoneOptions.first,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMain,
                      ),
                      items: _zoneOptions
                          .map(
                            (z) => DropdownMenuItem(value: z, child: Text(z)),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _zoneFilter = val);
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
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
                        value: _mgmtFilter,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMain,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'All Management Types',
                            child: Text('All Management Types'),
                          ),
                          DropdownMenuItem(
                            value: 'Government',
                            child: Text('Government'),
                          ),
                          DropdownMenuItem(
                            value: 'Government-Aided',
                            child: Text('Government-Aided'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _mgmtFilter = val);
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
                        value: _statusFilter,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMain,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'All Statuses',
                            child: Text('All Statuses'),
                          ),
                          DropdownMenuItem(
                            value: 'Active',
                            child: Text('Active'),
                          ),
                          DropdownMenuItem(
                            value: 'Inactive',
                            child: Text('Inactive'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _statusFilter = val);
                        },
                      ),
                    ),
                  ),
                ],
                itemType: 'School',
                onBulkDelete: (items) async {
                  await _schoolRepo.bulkDeleteSchools(items.map((i) => i.id).toList());
                  await _loadData();
                },
                columns: [
                  AppDataTableColumn<SchoolItem>(
                    label: 'S.No',
                    builder: (item) => Text(
                      '${_filteredSchools.indexOf(item) + 1}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ),
                  AppDataTableColumn<SchoolItem>(
                    label: 'UDISE Code',
                    builder: (item) => Text(
                      item.udiseCode,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                  ),
                  AppDataTableColumn<SchoolItem>(
                    label: 'School Name',
                    builder: (item) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          item.name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          children: [
                            if (item.headmasterName != null &&
                                item.headmasterName!.isNotEmpty)
                              Text(
                                'HM: ${item.headmasterName}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: item.managementType.contains('Aided')
                                    ? Colors.amber.shade50
                                    : Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: item.managementType.contains('Aided')
                                      ? Colors.amber.shade300
                                      : Colors.blue.shade200,
                                ),
                              ),
                              child: Text(
                                item.managementType,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: item.managementType.contains('Aided')
                                      ? Colors.amber.shade900
                                      : Colors.blue.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  AppDataTableColumn<SchoolItem>(
                    label: 'Zone / Region',
                    builder: (item) => Text(
                      '${item.zoneName}\n(${item.regionName})',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  AppDataTableColumn<SchoolItem>(
                    label: 'Active Scheme Scope & Selected Classes',
                    builder: (item) => Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        if (item.uniformEnabled)
                          _schemeBadge(
                            'UNI (${item.uniformClasses ?? "All"})',
                            Colors.indigo,
                          ),
                        if (item.ncertEnabled)
                          _schemeBadge(
                            'NCERT (${item.ncertClasses ?? "All"})',
                            Colors.teal,
                          ),
                        if (item.samacheerEnabled)
                          _schemeBadge(
                            'SAM (${item.samacheerClasses ?? "All"})',
                            Colors.amber.shade900,
                          ),
                        if (item.cursiveNotebookEnabled)
                          _schemeBadge(
                            'CURSIVE (${item.cursiveNotebookClasses ?? "All"})',
                            Colors.purple,
                          ),
                        if (item.exerciseNotebookEnabled)
                          _schemeBadge(
                            'EXERCISE (${item.exerciseNotebookClasses ?? "All"})',
                            Colors.deepOrange,
                          ),
                      ],
                    ),
                  ),
                  AppDataTableColumn<SchoolItem>(
                    label: 'Actions',
                    builder: (item) => Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.edit,
                            color: Colors.indigo,
                            size: 18,
                          ),
                          tooltip: 'Edit School',
                          onPressed: () => _showSchoolDialog(item),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete,
                            color: Colors.red,
                            size: 18,
                          ),
                          tooltip: 'Delete School',
                          onPressed: () => _showDeleteDialog(item),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
  }

  Widget _schemeBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}
