import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../utils/dashboard_breakpoints.dart';

class DashboardScaffold extends StatelessWidget {
  final Widget? header;
  final Widget? filterBar;
  final Widget? activeFilterSummary;
  final List<Widget> children;
  final ScrollController? scrollController;
  final EdgeInsetsGeometry? padding;
  final bool isLoading;
  final Widget? loadingWidget;

  const DashboardScaffold({
    super.key,
    this.header,
    this.filterBar,
    this.activeFilterSummary,
    required this.children,
    this.scrollController,
    this.padding,
    this.isLoading = false,
    this.loadingWidget,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading && loadingWidget != null) {
      return Scaffold(
        backgroundColor: AppTheme.bgSlate,
        body: loadingWidget!,
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final pad = padding ?? EdgeInsets.all(DashboardBreakpoints.getPagePadding(constraints.maxWidth));

          return SingleChildScrollView(
            controller: scrollController,
            padding: pad,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (header != null) ...[
                  header!,
                  const SizedBox(height: 16),
                ],
                if (filterBar != null) ...[
                  filterBar!,
                  const SizedBox(height: 12),
                ],
                if (activeFilterSummary != null) ...[
                  activeFilterSummary!,
                  const SizedBox(height: 16),
                ],
                ...children,
                const SizedBox(height: 32),
              ],
            ),
          );
        },
      ),
    );
  }
}
