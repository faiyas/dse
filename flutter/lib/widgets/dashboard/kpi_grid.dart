import 'package:flutter/material.dart';
import '../../utils/dashboard_breakpoints.dart';

class KpiGrid extends StatelessWidget {
  final List<Widget> cards;
  final int? crossAxisCount;
  final double spacing;
  final double childAspectRatio;

  const KpiGrid({
    super.key,
    required this.cards,
    this.crossAxisCount,
    this.spacing = 14.0,
    this.childAspectRatio = 1.9,
  });

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = crossAxisCount ?? DashboardBreakpoints.getKpiColumnCount(constraints.maxWidth);
        // Compute responsive aspect ratio based on width
        double ratio = childAspectRatio;
        if (constraints.maxWidth < 900) {
          ratio = 2.2;
        } else if (constraints.maxWidth < 1300) {
          ratio = 1.85;
        }

        return GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing,
            childAspectRatio: ratio,
          ),
          itemCount: cards.length,
          itemBuilder: (context, index) => cards[index],
        );
      },
    );
  }
}
