import 'package:flutter/material.dart';
import '../../core/app_theme.dart';

enum EmptyStateType { noData, zeroDemand, zeroDispatches, error }

class DashboardEmptyState extends StatelessWidget {
  final EmptyStateType type;
  final String? customTitle;
  final String? customMessage;
  final VoidCallback? onRetry;
  final IconData? customIcon;

  const DashboardEmptyState({
    super.key,
    this.type = EmptyStateType.noData,
    this.customTitle,
    this.customMessage,
    this.onRetry,
    this.customIcon,
  });

  String _getTitle() {
    if (customTitle != null) return customTitle!;
    switch (type) {
      case EmptyStateType.zeroDemand:
        return 'No Demand Registered';
      case EmptyStateType.zeroDispatches:
        return 'No Dispatches Recorded';
      case EmptyStateType.error:
        return 'Unable to Load Analytics';
      case EmptyStateType.noData:
        return 'No Data Available';
    }
  }

  String _getMessage() {
    if (customMessage != null) return customMessage!;
    switch (type) {
      case EmptyStateType.zeroDemand:
        return 'There are currently no active requirements or demand entries for the selected filter parameters.';
      case EmptyStateType.zeroDispatches:
        return 'No materials have been dispatched to schools yet under the selected scope.';
      case EmptyStateType.error:
        return 'An error occurred while compiling analytics data. Please refresh or check database connectivity.';
      case EmptyStateType.noData:
        return 'No matching records found for the selected academic year, region, or class filters.';
    }
  }

  IconData _getIcon() {
    if (customIcon != null) return customIcon!;
    switch (type) {
      case EmptyStateType.zeroDemand:
        return Icons.assignment_late_outlined;
      case EmptyStateType.zeroDispatches:
        return Icons.local_shipping_outlined;
      case EmptyStateType.error:
        return Icons.error_outline_rounded;
      case EmptyStateType.noData:
        return Icons.folder_open_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isError = type == EmptyStateType.error;
    final iconColor = isError ? AppTheme.errorRed : AppTheme.textMuted;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(_getIcon(), size: 36, color: iconColor),
            ),
            const SizedBox(height: 14),
            Text(
              _getTitle(),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppTheme.textMain,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Text(
                _getMessage(),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMuted,
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 14),
                label: const Text('Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryNavy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
