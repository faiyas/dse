import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../utils/dashboard_formatters.dart';

class ProcurementMetricItem {
  final String label;
  final String value;
  final String? subtitle;
  final Color? color;
  final IconData? icon;

  const ProcurementMetricItem({
    required this.label,
    required this.value,
    this.subtitle,
    this.color,
    this.icon,
  });
}

class ProcurementPerformanceCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final double requiredDemand;
  final double availableStock;
  final double dispatchedUnits;
  final double pendingUnits;
  final String unit;
  final double fulfillmentPercent;
  final String? decisionMessage;
  final List<ProcurementMetricItem>? extraMetrics;
  final Color? accentColor;

  const ProcurementPerformanceCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.requiredDemand,
    required this.availableStock,
    required this.dispatchedUnits,
    required this.pendingUnits,
    this.unit = 'units',
    required this.fulfillmentPercent,
    this.decisionMessage,
    this.extraMetrics,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final themeAccent = accentColor ?? AppTheme.primaryNavy;
    final isComplete = fulfillmentPercent >= 100.0;
    final statusColor = isComplete
        ? AppTheme.successGreen
        : (fulfillmentPercent >= 50.0 ? Colors.indigo : AppTheme.accentAmber);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppTheme.borderLight, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: const BoxDecoration(
              color: Color(0xFFF1F5F9),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(8),
                topRight: Radius.circular(8),
              ),
              border: Border(bottom: BorderSide(color: AppTheme.borderLight, width: 1)),
            ),
            child: Row(
              children: [
                Icon(Icons.precision_manufacturing_outlined, size: 16, color: themeAccent),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryDarkNavy,
                          letterSpacing: 0.5,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    isComplete ? '100% FULFILLED' : '${fulfillmentPercent.toStringAsFixed(1)}% FULFILLMENT',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Main Metric Columns & Progress Meter
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    _buildStatColumn('REQUIRED DEMAND', DashboardFormatters.formatCompact(requiredDemand), '$unit needed', Colors.blue.shade900, Icons.assignment_outlined),
                    _buildDivider(),
                    _buildStatColumn('AVAILABLE STOCK', DashboardFormatters.formatCompact(availableStock), '$unit opening', Colors.amber.shade900, Icons.inventory_2_outlined),
                    _buildDivider(),
                    _buildStatColumn('DISPATCHED TO DATE', DashboardFormatters.formatCompact(dispatchedUnits), '$unit delivered', AppTheme.successGreen, Icons.local_shipping_outlined),
                    _buildDivider(),
                    _buildStatColumn('PENDING DEFICIT', DashboardFormatters.formatCompact(pendingUnits), '$unit balance', pendingUnits > 0 ? AppTheme.errorRed : AppTheme.successGreen, Icons.pending_actions_outlined),
                  ],
                ),
                const SizedBox(height: 12),
                // Linear fulfillment progress bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (fulfillmentPercent / 100.0).clamp(0.0, 1.0),
                    minHeight: 7,
                    backgroundColor: const Color(0xFFE2E8F0),
                    valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                  ),
                ),
                if (decisionMessage != null && decisionMessage!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, size: 13, color: themeAccent),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            decisionMessage!,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppTheme.textMain),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatColumn(String label, String value, String sub, Color color, IconData icon) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.textMuted, letterSpacing: 0.3),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color, letterSpacing: 0.1),
          ),
          Text(
            sub,
            style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildDivider() {
    return Container(
      height: 36,
      width: 1,
      color: AppTheme.borderLight,
      margin: const EdgeInsets.symmetric(horizontal: 10),
    );
  }
}
