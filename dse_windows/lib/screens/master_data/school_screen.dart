import 'package:flutter/material.dart';
import '../../core/database/database_helper.dart';

class SchoolScreen extends StatefulWidget {
  const SchoolScreen({super.key});

  @override
  State<SchoolScreen> createState() => _SchoolScreenState();
}

class _SchoolScreenState extends State<SchoolScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _udiseController = TextEditingController();
  int? _selectedZoneId;

  List<Map<String, dynamic>> _schools = [];
  List<Map<String, dynamic>> _zones = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final db = await DatabaseHelper.instance.database;
    final schools = await db.rawQuery('''
      SELECT School.*, Zone.name as zone_name 
      FROM School 
      LEFT JOIN Zone ON School.zone_id = Zone.id
    ''');
    final zones = await db.query('Zone');
    
    setState(() {
      _schools = schools;
      _zones = zones;
    });
  }

  Future<void> _addSchool() async {
    if (_formKey.currentState!.validate() && _selectedZoneId != null) {
      final db = await DatabaseHelper.instance.database;
      
      await db.insert('School', {
        'name': _nameController.text,
        'udise_code': _udiseController.text,
        'zone_id': _selectedZoneId,
      });

      _nameController.clear();
      _udiseController.clear();
      setState(() {
        _selectedZoneId = null;
      });

      await _loadData();
    } else if (_selectedZoneId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a Zone')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Schools Master'),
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
                        const Text('Add New School', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _nameController,
                          decoration: const InputDecoration(labelText: 'School Name', border: OutlineInputBorder()),
                          validator: (value) => value!.isEmpty ? 'Required' : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _udiseController,
                          decoration: const InputDecoration(labelText: 'UDISE Code', border: OutlineInputBorder()),
                          validator: (value) => value!.isEmpty ? 'Required' : null,
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<int>(
                          decoration: const InputDecoration(labelText: 'Zone', border: OutlineInputBorder()),
                          value: _selectedZoneId,
                          items: _zones.map((zone) {
                            return DropdownMenuItem<int>(
                              value: zone['id'] as int,
                              child: Text(zone['name']),
                            );
                          }).toList(),
                          onChanged: (val) {
                            setState(() {
                              _selectedZoneId = val;
                            });
                          },
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _addSchool,
                          child: const Text('Save School'),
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
                  itemCount: _schools.length,
                  itemBuilder: (context, index) {
                    final school = _schools[index];
                    return ListTile(
                      title: Text(school['name']),
                      subtitle: Text("UDISE: \${school['udise_code']} | Zone: \${school['zone_name'] ?? 'Unknown'}"),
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
