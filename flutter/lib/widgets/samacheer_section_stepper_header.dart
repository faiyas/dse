import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/navigation_provider.dart';
import 'dashboard/compact_workflow_strip.dart';

class SamacheerStepInfo {
  final int stepNumber;
  final AppTab tab;
  final String title;
  final String subtitle;
  final IconData icon;

  const SamacheerStepInfo({
    required this.stepNumber,
    required this.tab,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}

class SamacheerSectionStepperHeader extends StatelessWidget {
  final AppTab activeTab;

  const SamacheerSectionStepperHeader({super.key, required this.activeTab});

  static const List<SamacheerStepInfo> steps = [
    SamacheerStepInfo(
      stepNumber: 1,
      tab: AppTab.samacheerCatalog,
      title: 'Catalog',
      subtitle: 'Book Master & Price Rates',
      icon: Icons.auto_stories_outlined,
    ),
    SamacheerStepInfo(
      stepNumber: 2,
      tab: AppTab.samacheerConfigs,
      title: 'Specifications',
      subtitle: 'Subject Copies per Class',
      icon: Icons.rule_outlined,
    ),
    SamacheerStepInfo(
      stepNumber: 3,
      tab: AppTab.samacheerStock,
      title: 'Warehouse Stock',
      subtitle: 'Old & Inward Inventory',
      icon: Icons.warehouse_outlined,
    ),
    SamacheerStepInfo(
      stepNumber: 4,
      tab: AppTab.samacheerDistribution,
      title: 'Distribution',
      subtitle: 'School Issues & Balance',
      icon: Icons.local_shipping_outlined,
    ),
    SamacheerStepInfo(
      stepNumber: 5,
      tab: AppTab.samacheerDashboard,
      title: 'Analytics',
      subtitle: 'Summary & Total Cost',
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
        schemeName: 'Samacheer Kalvi',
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

class SamacheerSectionFooterNav extends StatelessWidget {
  final AppTab currentTab;

  const SamacheerSectionFooterNav({super.key, required this.currentTab});

  @override
  Widget build(BuildContext context) {
    final nav = Provider.of<NavigationProvider>(context, listen: false);
    final currentIndex = SamacheerSectionStepperHeader.steps.indexWhere(
      (s) => s.tab == currentTab,
    );

    if (currentIndex == -1) return const SizedBox.shrink();

    final prevStep = currentIndex > 0
        ? SamacheerSectionStepperHeader.steps[currentIndex - 1]
        : null;
    final nextStep =
        currentIndex < SamacheerSectionStepperHeader.steps.length - 1
        ? SamacheerSectionStepperHeader.steps[currentIndex + 1]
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
            'Samacheer Workflow Step ${currentIndex + 1} of ${SamacheerSectionStepperHeader.steps.length}',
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
              style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
            )
          else
            ElevatedButton.icon(
              onPressed: () => nav.setTab(AppTab.samacheerCatalog),
              icon: const Icon(Icons.replay, size: 16),
              label: const Text('Restart Step 1: Samacheer Catalog'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.successGreen,
              ),
            ),
        ],
      ),
    );
  }
}
