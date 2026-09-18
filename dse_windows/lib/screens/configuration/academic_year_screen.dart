import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../core/database/database_helper.dart';

class AcademicYear {
  final int? id;
  final String name;
  final String startDate;
  final String endDate;
  final bool isActive;

  AcademicYear({
    this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    this.isActive = false,
  });

  factory AcademicYear.fromMap(Map<String, dynamic> m) => AcademicYear(
        id: m['id'] as int?,
        name: m['name'] as String,
        startDate: m['start_date'] as String,
        endDate: m['end_date'] as String,
        isActive: (m['is_active'] as int?) == 1,
      );
}

class AcademicYearScreen extends StatefulWidget {
  const AcademicYearScreen({super.key});

  @override
  State<AcademicYearScreen> createState() => _AcademicYearScreenState();
}

class _AcademicYearScreenState extends State<AcademicYearScreen> {
  List<AcademicYear> _years = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadYears();
  }

  Future<void> _loadYears() async {
    setState(() => _isLoading = true);
    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query('AcademicYear', orderBy: 'start_date DESC');
      setState(() => _years = result.map(AcademicYear.fromMap).toList());
    } catch (e) {
      debugPrint('Error loading academic years: \$e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _setActive(AcademicYear year) async {
    final db = await DatabaseHelper.instance.database;
    await db.update('AcademicYear', {'is_active': 0}); // deactivate all
    await db.update('AcademicYear', {'is_active': 1},
        where: 'id = ?', whereArgs: [year.id]);
    if (mounted) {
      Provider.of<AppProvider>(context, listen: false)
          .setActiveAcademicYear(year.id!, year.name);
    }
    await _loadYears();
  }

  void _showDialog([AcademicYear? year]) {
    final isEditing = year != null;
    final nameCtrl = TextEditingController(text: year?.name ?? '');
    final startCtrl = TextEditingController(text: year?.startDate ?? '');
    final endCtrl = TextEditingController(text: year?.endDate ?? '');

    showDialog(
      context: context,
      builder: (ctx) => ContentDialog(
        title: Text(isEditing ? 'Edit Academic Year' : 'Add Academic Year'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InfoLabel(
                label: 'Name (e.g. 2025-26)',
                child: TextBox(controller: nameCtrl, placeholder: '2025-26')),
            const SizedBox(height: 12),
            InfoLabel(
                label: 'Start Date (YYYY-MM-DD)',
                child: TextBox(controller: startCtrl, placeholder: '2025-06-01')),
            const SizedBox(height: 12),
            InfoLabel(
                label: 'End Date (YYYY-MM-DD)',
                child: TextBox(controller: endCtrl, placeholder: '2026-05-31')),
          ],
        ),
        actions: [
          Button(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (nameCtrl.text.isEmpty) return;
              final db = await DatabaseHelper.instance.database;
              final map = {
                'name': nameCtrl.text.trim(),
                'start_date': startCtrl.text.trim(),
                'end_date': endCtrl.text.trim(),
                'is_active': 0,
              };
              if (isEditing) {
                await db.update('AcademicYear', map,
                    where: 'id = ?', whereArgs: [year.id]);
              } else {
                await db.insert('AcademicYear', map);
              }
              if (ctx.mounted) Navigator.pop(ctx);
              await _loadYears();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(AcademicYear year) {
    showDialog(
      context: context,
      builder: (ctx) => ContentDialog(
        title: const Text('Confirm Delete'),
        content: Text('Delete "${year.name}"? This cannot be undone.'),
        actions: [
          Button(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
            style: ButtonStyle(
                backgroundColor: WidgetStatePropertyAll(Colors.red)),
            onPressed: () async {
              final db = await DatabaseHelper.instance.database;
              await db.delete('AcademicYear',
                  where: 'id = ?', whereArgs: [year.id]);
              if (ctx.mounted) Navigator.pop(ctx);
              await _loadYears();
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldPage(
      header: PageHeader(
        title: const Text('Academic Year Management'),
        commandBar: FilledButton(
          onPressed: () => _showDialog(),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(FluentIcons.add),
              SizedBox(width: 8),
              Text('Add Academic Year'),
            ],
          ),
        ),
      ),
      content: _isLoading
          ? const Center(child: ProgressRing())
          : _years.isEmpty
              ? const Center(
                  child: Text('No academic years found. Click Add to create one.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _years.length,
                  itemBuilder: (_, i) {
                    final y = _years[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: y.isActive
                                    ? const Color(0xFF10b981)
                                    : Colors.grey,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Text(y.name,
                                        style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold)),
                                    if (y.isActive) ...[
                                      const SizedBox(width: 10),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF10b981)
                                              .withValues(alpha: 0.15),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: const Text('ACTIVE',
                                            style: TextStyle(
                                                fontSize: 10,
                                                color: Color(0xFF10b981),
                                                fontWeight: FontWeight.bold)),
                                      ),
                                    ]
                                  ]),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${y.startDate} → ${y.endDate}',
                                    style: const TextStyle(
                                        fontSize: 12, color: Colors.grey),
                                  ),
                                ],
                              ),
                            ),
                            if (!y.isActive)
                              Button(
                                onPressed: () => _setActive(y),
                                child: const Text('Set Active'),
                              ),
                            const SizedBox(width: 8),
                            IconButton(
                                icon: const Icon(FluentIcons.edit),
                                onPressed: () => _showDialog(y)),
                            if (!y.isActive)
                              IconButton(
                                icon: Icon(FluentIcons.delete,
                                    color: Colors.red),
                                onPressed: () => _confirmDelete(y),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
