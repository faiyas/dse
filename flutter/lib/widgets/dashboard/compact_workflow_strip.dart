import 'package:flutter/material.dart';
import '../../core/app_theme.dart';

class WorkflowStepItem {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  const WorkflowStepItem({
    required this.label,
    required this.icon,
    this.onTap,
  });
}

class CompactWorkflowStrip extends StatelessWidget {
  final List<WorkflowStepItem> steps;
  final int activeIndex;
  final String schemeName;

  const CompactWorkflowStrip({
    super.key,
    required this.steps,
    required this.activeIndex,
    this.schemeName = 'Scheme Pipeline',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppTheme.borderLight, width: 1),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                schemeName.toUpperCase(),
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryDarkNavy,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            const SizedBox(width: 8),
            for (int i = 0; i < steps.length; i++) ...[
              if (i > 0)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(Icons.chevron_right, size: 14, color: AppTheme.borderLight),
                ),
              _buildStepItem(steps[i], i == activeIndex, i < activeIndex, i + 1),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStepItem(WorkflowStepItem step, bool isActive, bool isPast, int stepNumber) {
    final textColor = isActive
        ? AppTheme.primaryNavy
        : (isPast ? AppTheme.textMain : AppTheme.textMuted);

    final bgColor = isActive
        ? AppTheme.primaryNavy.withValues(alpha: 0.1)
        : (isPast ? Colors.green.shade50 : Colors.transparent);

    final borderColor = isActive
        ? AppTheme.primaryNavy.withValues(alpha: 0.4)
        : (isPast ? Colors.green.shade200 : Colors.transparent);

    return InkWell(
      onTap: step.onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 15,
              height: 15,
              decoration: BoxDecoration(
                color: isActive
                    ? AppTheme.primaryNavy
                    : (isPast ? AppTheme.successGreen : Colors.grey.shade300),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: isPast
                    ? const Icon(Icons.check, size: 10, color: Colors.white)
                    : Text(
                        '$stepNumber',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: isActive ? Colors.white : Colors.black87,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(step.icon, size: 13, color: textColor),
            const SizedBox(width: 4),
            Text(
              step.label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
