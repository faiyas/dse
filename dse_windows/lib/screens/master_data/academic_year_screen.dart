import 'package:flutter/material.dart';
import '../../core/database/database_helper.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';

class AcademicYearScreen extends StatefulWidget {
  const AcademicYearScreen({super.key});

  @override
  State<AcademicYearScreen> createState() => _AcademicYearScreenState();
}

class _AcademicYearScreenState extends State<AcademicYearScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _startDateController = TextEditingController();
  final _endDateController = TextEditingController();
  bool _isActive = true;

  List<Map<String, dynamic>> _academicYears = [];

  @override
  void initState() {
    super.initState();
    _loadAcademicYears();
  }

  Future<void> _loadAcademicYears() async {
    final db = await DatabaseHelper.instance.database;
    final years = await db.query('AcademicYear');
    setState(() {
      _academicYears = years;
    });
  }

  Future<void> _addAcademicYear() async {
    if (_formKey.currentState!.validate()) {
      final db = await DatabaseHelper.instance.database;
      
      // If new one is active, deactivate others
      if (_isActive) {
        await db.update('AcademicYear', {'is_active': 0});
      }

      await db.insert('AcademicYear', {
        'name': _nameController.text,
        'start_date': _startDateController.text,
        'end_date': _endDateController.text,
        'is_active': _isActive ? 1 : 0,
      });

      _nameController.clear();
      _startDateController.clear();
      _endDateController.clear();
      setState(() {
        _isActive = true;
      });

      await _loadAcademicYears();
      
      if (mounted && _isActive) {
        Provider.of<AppProvider>(context, listen: false).loadInitialData();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Academic Years'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Form Section
            Expanded(
              flex: 1,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Add New Academic Year', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _nameController,
                          decoration: const InputDecoration(labelText: 'Name (e.g. 2024-2025)', border: OutlineInputBorder()),
                          validator: (value) => value!.isEmpty ? 'Required' : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _startDateController,
                          decoration: const InputDecoration(labelText: 'Start Date (YYYY-MM-DD)', border: OutlineInputBorder()),
                          validator: (value) => value!.isEmpty ? 'Required' : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _endDateController,
                          decoration: const InputDecoration(labelText: 'End Date (YYYY-MM-DD)', border: OutlineInputBorder()),
                          validator: (value) => value!.isEmpty ? 'Required' : null,
                        ),
                        const SizedBox(height: 16),
                        SwitchListTile(
                          title: const Text('Is Active'),
                          value: _isActive,
                          onChanged: (val) => setState(() => _isActive = val),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _addAcademicYear,
                          child: const Text('Save'),
                        )
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            // List Section
            Expanded(
              flex: 2,
              child: Card(
                child: ListView.builder(
                  itemCount: _academicYears.length,
                  itemBuilder: (context, index) {
                    final year = _academicYears[index];
                    return ListTile(
                      title: Text(year['name']),
                      subtitle: Text("\${year['start_date']} to \${year['end_date']}"),
                      trailing: year['is_active'] == 1 
                        ? const Chip(label: Text('Active', style: TextStyle(color: Colors.white)), backgroundColor: Colors.green)
                        : const SizedBox.shrink(),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
