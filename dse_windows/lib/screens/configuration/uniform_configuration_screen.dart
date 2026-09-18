import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/supply_data_provider.dart';

class UniformConfigurationScreen extends StatefulWidget {
  const UniformConfigurationScreen({super.key});

  @override
  State<UniformConfigurationScreen> createState() => _UniformConfigurationScreenState();
}

class _UniformConfigurationScreenState extends State<UniformConfigurationScreen> {

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<SupplyDataProvider>(context, listen: false);
      provider.loadClassLevels();
      provider.loadUniforms();
      provider.loadUniformConfigs();
    });
  }

  void _showConfigDialog(int classId, int genderId, [UniformConfiguration? config]) {
    final isEditing = config != null;
    final meterController = TextEditingController(text: config?.meter.toString() ?? '');
    
    int? selectedItemId = config?.itemId;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return ContentDialog(
              title: Text(isEditing ? 'Edit Uniform Config' : 'Configure Uniform Requirement'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InfoLabel(
                      label: 'Uniform Item',
                      child: Consumer<SupplyDataProvider>(
                        builder: (context, provider, child) {
                          final items = provider.uniforms.where((u) {
                            final itemGender = provider.genders.firstWhere((g) => g['id'] == u.genderTypeId, orElse: () => {'name': ''})['name'];
                            final targetGender = provider.genders.firstWhere((g) => g['id'] == genderId, orElse: () => {'name': ''})['name'];
                            return itemGender == 'Both' || itemGender == targetGender;
                          }).toList();
                          
                          return ComboBox<int>(
                            isExpanded: true,
                            placeholder: const Text('Select Uniform Item'),
                            value: selectedItemId,
                            items: items.map((u) {
                              return ComboBoxItem<int>(
                                value: u.id,
                                child: Text(u.name),
                              );
                            }).toList(),
                            onChanged: (val) => setStateDialog(() => selectedItemId = val),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    InfoLabel(
                      label: 'Required Meters',
                      child: TextBox(
                        controller: meterController,
                        placeholder: 'e.g. 1.25',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                if (isEditing)
                  Button(
                    onPressed: () {
                      Provider.of<SupplyDataProvider>(context, listen: false).deleteUniformConfig(config.id!);
                      Navigator.pop(context);
                    },
                    style: ButtonStyle(foregroundColor: WidgetStatePropertyAll(Colors.red)),
                    child: const Text('Remove'),
                  ),
                const Spacer(),
                Button(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    if (selectedItemId == null || meterController.text.isEmpty) {
                      return; // Validation fails
                    }
                    final newConfig = UniformConfiguration(
                      id: config?.id,
                      classLevelId: classId,
                      genderId: genderId,
                      itemId: selectedItemId!,
                      meter: double.tryParse(meterController.text) ?? 0.0,
                    );
                    
                    Provider.of<SupplyDataProvider>(context, listen: false).saveUniformConfig(newConfig);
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

  @override
  Widget build(BuildContext context) {
    return ScaffoldPage.scrollable(
      header: const PageHeader(
        title: Text('Uniform Configuration'),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Uniform Configuration',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1f2937)),
              ),
              const SizedBox(height: 4),
              const Text(
                'Set up required cloth measurements (meters) class-wise and gender-wise.',
                style: TextStyle(fontSize: 14, color: Color(0xFF6b7280)),
              ),
              const SizedBox(height: 16),

              // Mock File Import Bar
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.grey[300]!, style: BorderStyle.solid),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  children: [
                    Button(
                      child: const Row(
                        children: [
                          Icon(FluentIcons.download, size: 12),
                          SizedBox(width: 8),
                          Text('Download Uniform Configurations Template'),
                        ],
                      ),
                      onPressed: () {},
                    ),
                    const SizedBox(width: 12),
                    Button(
                      child: const Row(
                        children: [
                          Icon(FluentIcons.document, size: 12),
                          SizedBox(width: 8),
                          Text('Choose Excel file...'),
                        ],
                      ),
                      onPressed: () {},
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Configuration Accordion List
              Consumer<SupplyDataProvider>(
                builder: (context, provider, child) {
                  if (provider.isLoading) {
                    return const Padding(padding: EdgeInsets.all(32), child: Center(child: ProgressRing()));
                  }

                  if (provider.classLevels.isEmpty) {
                    return const Center(child: Text('No class levels defined.'));
                  }

                  final boysGender = provider.genders.firstWhere((g) => g['name'] == 'Boys', orElse: () => {'id': -1});
                  final girlsGender = provider.genders.firstWhere((g) => g['name'] == 'Girls', orElse: () => {'id': -1});

                  return Column(
                    children: provider.classLevels.map((cl) {
                      
                      // Config for this class
                      final boysConfigs = provider.uniformConfigs.where((c) => c.classLevelId == cl.id && c.genderId == boysGender['id']).toList();
                      final girlsConfigs = provider.uniformConfigs.where((c) => c.classLevelId == cl.id && c.genderId == girlsGender['id']).toList();

                      return Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey[200]!),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 8, offset: const Offset(0, 2))
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
                              child: Text(cl.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            ),
                            const Divider(),
                            Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Row(
                                children: [
                                  // BOYS CONFIG
                                  Expanded(
                                    child: _GenderConfigBox(
                                      title: 'Boys Uniform Configuration',
                                      configs: boysConfigs,
                                      provider: provider,
                                      color: const Color(0xFF3b82f6),
                                      onConfigure: () => _showConfigDialog(cl.id!, boysGender['id'] as int, boysConfigs.isNotEmpty ? boysConfigs.first : null),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  // GIRLS CONFIG
                                  Expanded(
                                    child: _GenderConfigBox(
                                      title: 'Girls Uniform Configuration',
                                      configs: girlsConfigs,
                                      provider: provider,
                                      color: const Color(0xFFec4899),
                                      onConfigure: () => _showConfigDialog(cl.id!, girlsGender['id'] as int, girlsConfigs.isNotEmpty ? girlsConfigs.first : null),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          ],
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ],
    );
  }
}

class _GenderConfigBox extends StatelessWidget {
  final String title;
  final List<UniformConfiguration> configs;
  final SupplyDataProvider provider;
  final Color color;
  final VoidCallback onConfigure;

  const _GenderConfigBox({
    required this.title,
    required this.configs,
    required this.provider,
    required this.color,
    required this.onConfigure,
  });

  @override
  Widget build(BuildContext context) {
    final isConfigured = configs.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: color.withValues(alpha: 0.3),
          style: BorderStyle.solid,
          // Dashed border effect would typically require a custom painter, using solid for simplicity
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: color, fontSize: 13)),
              const SizedBox(height: 8),
              if (isConfigured) ...[
                for (var c in configs)
                  Text('\${provider.uniforms.firstWhere((u) => u.id == c.itemId).name}: \${c.meter} M',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF374151))),
              ] else
                const Text('Not Configured', style: TextStyle(fontSize: 12, color: Color(0xFF9ca3af), fontStyle: FontStyle.italic)),
            ],
          ),
          Button(
            onPressed: onConfigure,
            child: const Row(
              children: [
                Icon(FluentIcons.settings, size: 12),
                SizedBox(width: 6),
                Text('Configure'),
              ],
            ),
          )
        ],
      ),
    );
  }
}
