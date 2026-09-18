import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/master_data_provider.dart';

class SchoolManagementScreen extends StatefulWidget {
  const SchoolManagementScreen({super.key});

  @override
  State<SchoolManagementScreen> createState() => _SchoolManagementScreenState();
}

class _SchoolManagementScreenState extends State<SchoolManagementScreen> {
  final List<String> schoolTypes = [
    'Primary', 'Middle', 'High', 'Higher Secondary'
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<MasterDataProvider>(context, listen: false);
      provider.loadZones();
      provider.loadSchools();
    });
  }

  void _showSchoolDialog([School? school]) {
    final isEditing = school != null;
    final nameController = TextEditingController(text: school?.name ?? '');
    final udiseController = TextEditingController(text: school?.udiseCode ?? '');
    final villageController = TextEditingController(text: school?.village ?? '');
    final addressController = TextEditingController(text: school?.address ?? '');
    
    int? selectedZoneId = school?.zoneId;
    String? selectedSchoolType = school?.schoolType;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return ContentDialog(
              title: Text(isEditing ? 'Edit School' : 'Add New School'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InfoLabel(
                      label: 'Zone',
                      child: Consumer<MasterDataProvider>(
                        builder: (context, provider, child) {
                          return ComboBox<int>(
                            isExpanded: true,
                            placeholder: const Text('Select a Zone'),
                            value: selectedZoneId,
                            items: provider.zones.map((z) {
                              return ComboBoxItem<int>(
                                value: z.id,
                                child: Text('\${z.name} (\${z.code})'),
                              );
                            }).toList(),
                            onChanged: (val) => setStateDialog(() => selectedZoneId = val),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'School Name',
                      child: TextBox(
                        controller: nameController,
                        placeholder: 'e.g. Govt Primary School',
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'UDISE Code',
                      child: TextBox(
                        controller: udiseController,
                        placeholder: 'e.g. 3314... ',
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'School Type',
                      child: ComboBox<String>(
                        isExpanded: true,
                        placeholder: const Text('Select School Type'),
                        value: selectedSchoolType,
                        items: schoolTypes.map((t) {
                          return ComboBoxItem<String>(
                            value: t,
                            child: Text(t),
                          );
                        }).toList(),
                        onChanged: (val) => setStateDialog(() => selectedSchoolType = val),
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Village (Optional)',
                      child: TextBox(
                        controller: villageController,
                        placeholder: 'Village name',
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Address (Optional)',
                      child: TextBox(
                        controller: addressController,
                        placeholder: 'Full address',
                        maxLines: 2,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                Button(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    if (nameController.text.isEmpty || 
                        udiseController.text.isEmpty || 
                        selectedZoneId == null ||
                        selectedSchoolType == null) {
                      return; // Validation fails
                    }
                    final newSchool = School(
                      id: school?.id,
                      name: nameController.text,
                      udiseCode: udiseController.text,
                      zoneId: selectedZoneId!,
                      schoolType: selectedSchoolType!,
                      village: villageController.text.isNotEmpty ? villageController.text : null,
                      address: addressController.text.isNotEmpty ? addressController.text : null,
                    );
                    
                    final provider = Provider.of<MasterDataProvider>(context, listen: false);
                    if (isEditing) {
                      provider.updateSchool(newSchool);
                    } else {
                      provider.addSchool(newSchool);
                    }
                    Navigator.pop(context);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          }
        );
      },
    );
  }

  void _confirmDelete(int id) {
    showDialog(
      context: context,
      builder: (context) => ContentDialog(
        title: const Text('Confirm Delete'),
        content: const Text('Are you sure you want to delete this school?'),
        actions: [
          Button(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(Colors.red)),
            onPressed: () {
              Provider.of<MasterDataProvider>(context, listen: false).deleteSchool(id);
              Navigator.pop(context);
            },
            child: const Text('Delete'),
          ),
        ],
      )
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldPage(
      header: PageHeader(
        title: const Text('School Management'),
        commandBar: FilledButton(
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(FluentIcons.add),
              SizedBox(width: 8),
              Text('Add School'),
            ],
          ),
          onPressed: () => _showSchoolDialog(),
        ),
      ),
      content: Consumer<MasterDataProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading) {
            return const Center(child: ProgressRing());
          }

          if (provider.schools.isEmpty) {
            return const Center(child: Text('No schools found. Click Add School to create one.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: provider.schools.length,
            itemBuilder: (context, index) {
              final school = provider.schools[index];
              final zone = provider.zones.where((z) => z.id == school.zoneId).firstOrNull;
              
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const Icon(FluentIcons.education, size: 32),
                  title: Text('\${school.name} (UDISE: \${school.udiseCode})'),
                  subtitle: Text("Type: \${school.schoolType} | Zone: \${zone?.name ?? 'Unknown'}"),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(FluentIcons.edit),
                        onPressed: () => _showSchoolDialog(school),
                      ),
                      IconButton(
                        icon: Icon(FluentIcons.delete, color: Colors.red),
                        onPressed: () => _confirmDelete(school.id!),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
