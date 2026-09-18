import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../../providers/distribution_data_provider.dart';
import '../../../providers/supply_data_provider.dart';
import '../../../providers/app_provider.dart';

/// Reusable school + academic year selector bar shown at top of distribution screens.
class ContextSelectorBar extends StatelessWidget {
  const ContextSelectorBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer2<DistributionDataProvider, AppProvider>(
      builder: (context, dist, app, _) {
        return Card(
          margin: const EdgeInsets.all(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Icon(FluentIcons.education, size: 20),
                const SizedBox(width: 10),
                const Text('School:', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(width: 12),
                Expanded(
                  child: ComboBox<int>(
                    isExpanded: true,
                    placeholder: const Text('Select a School'),
                    value: dist.selectedSchool?.id,
                    items: dist.schools.map((s) {
                      return ComboBoxItem<int>(
                        value: s.id,
                        child: Text('\${s.name} (\${s.udiseCode})'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      final school = dist.schools.firstWhere((s) => s.id == val);
                      dist.selectSchool(school);
                    },
                  ),
                ),
                const SizedBox(width: 24),
                const Icon(FluentIcons.calendar, size: 18),
                const SizedBox(width: 8),
                Text(
                  app.activeAcademicYearName != null
                      ? 'AY: \${app.activeAcademicYearName}'
                      : 'No Academic Year',
                  style: TextStyle(
                    color: app.activeAcademicYearId != null
                        ? FluentTheme.of(context).accentColor
                        : Colors.red,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
