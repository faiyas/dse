import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/navigation_provider.dart';
import 'dashboard/compact_workflow_strip.dart';

class UniformStepInfo {
  final int stepNumber;
  final AppTab tab;
  final String title;
  final String subtitle;
  final IconData icon;

  const UniformStepInfo({
    required this.stepNumber,
    required this.tab,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}

class UniformSectionStepperHeader extends StatelessWidget {
  final AppTab activeTab;

  const UniformSectionStepperHeader({super.key, required this.activeTab});

  static const List<UniformStepInfo> steps = [
    UniformStepInfo(
      stepNumber: 1,
      tab: AppTab.uniformItems,
      title: 'Catalog',
      subtitle: 'Garments, Shoes & Bags',
      icon: Icons.dry_cleaning_outlined,
    ),
    UniformStepInfo(
      stepNumber: 2,
      tab: AppTab.uniformConfigs,
      title: 'Cloth Config',
      subtitle: 'Class & Gender Fabric Meters',
      icon: Icons.straighten_outlined,
    ),
    UniformStepInfo(
      stepNumber: 3,
      tab: AppTab.tailoringCosts,
      title: 'Stitching Rates',
      subtitle: 'Stitching Rate per Garment',
      icon: Icons.content_cut_outlined,
    ),
    UniformStepInfo(
      stepNumber: 4,
      tab: AppTab.uniformStock,
      title: 'Warehouse Stock',
      subtitle: 'Old & Inward Inventory',
      icon: Icons.warehouse_outlined,
    ),
    UniformStepInfo(
      stepNumber: 5,
      tab: AppTab.uniformDistribution,
      title: 'Distribution',
      subtitle: 'School Issue & Balance',
      icon: Icons.local_shipping_outlined,
    ),
    UniformStepInfo(
      stepNumber: 6,
      tab: AppTab.uniformDashboard,
      title: 'Analytics',
      subtitle: 'Garment, Shoe & Bag Summary',
      icon: Icons.analytics_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final nav = Provider.of<NavigationProvider>(context, listen: false);
    final activeIndex = steps.indexWhere((s) => s.tab == activeTab);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: CompactWorkflowStrip(
        schemeName: 'Uniforms Scheme',
        activeIndex: activeIndex >= 0 ? activeIndex : 0,
        steps: steps.map((s) {
          return WorkflowStepItem(
            label: s.title,
            icon: s.icon,
            onTap: () => nav.setTab(s.tab),
          );
        }).toList(),
      ),
    );
  }
}

class UniformSectionFooterNav extends StatelessWidget {
  final AppTab currentTab;

  const UniformSectionFooterNav({super.key, required this.currentTab});

  @override
  Widget build(BuildContext context) {
    final nav = Provider.of<NavigationProvider>(context, listen: false);
    final currentIndex = UniformSectionStepperHeader.steps.indexWhere(
      (s) => s.tab == currentTab,
    );

    if (currentIndex == -1) return const SizedBox.shrink();

    final prevStep = currentIndex > 0
        ? UniformSectionStepperHeader.steps[currentIndex - 1]
        : null;
    final nextStep = currentIndex < UniformSectionStepperHeader.steps.length - 1
        ? UniformSectionStepperHeader.steps[currentIndex + 1]
        : null;

    return Container(
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (prevStep != null)
            OutlinedButton.icon(
              onPressed: () => nav.setTab(prevStep.tab),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: Text('Step ${prevStep.stepNumber}: ${prevStep.title}'),
            )
          else
            const SizedBox.shrink(),

          Text(
            'Uniform Workflow Step ${currentIndex + 1} of ${UniformSectionStepperHeader.steps.length}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AppTheme.textMuted,
            ),
          ),

          if (nextStep != null)
            ElevatedButton.icon(
              onPressed: () => nav.setTab(nextStep.tab),
              icon: const Icon(Icons.arrow_forward, size: 16),
              label: Text('Step ${nextStep.stepNumber}: ${nextStep.title}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryNavy,
              ),
            )
          else
            ElevatedButton.icon(
              onPressed: () => nav.setTab(AppTab.uniformItems),
              icon: const Icon(Icons.replay, size: 16),
              label: const Text('Restart Step 1: Uniform Items Catalog'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.successGreen,
              ),
            ),
        ],
      ),
    );
  }
}
