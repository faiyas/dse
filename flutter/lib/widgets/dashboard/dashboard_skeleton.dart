import 'package:flutter/material.dart';

class DashboardSkeleton extends StatefulWidget {
  final int kpiCount;
  final int chartCount;

  const DashboardSkeleton({
    super.key,
    this.kpiCount = 4,
    this.chartCount = 2,
  });

  @override
  State<DashboardSkeleton> createState() => _DashboardSkeletonState();
}

class _DashboardSkeletonState extends State<DashboardSkeleton>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _anim = Tween<double>(begin: 0.3, end: 0.7).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Widget _buildBox({required double height, double width = double.infinity, double radius = 8}) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, child) {
        return Container(
          height: height,
          width: width,
          decoration: BoxDecoration(
            color: Colors.grey.shade300.withValues(alpha: _anim.value),
            borderRadius: BorderRadius.circular(radius),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Skeleton
          _buildBox(height: 100, radius: 12),
          const SizedBox(height: 16),
          // Filter Bar Skeleton
          _buildBox(height: 50, radius: 10),
          const SizedBox(height: 20),
          // KPI Grid Skeleton
          Row(
            children: List.generate(
              widget.kpiCount,
              (index) => Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: index < widget.kpiCount - 1 ? 12 : 0),
                  child: _buildBox(height: 110, radius: 10),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          // Charts Skeleton
          Row(
            children: List.generate(
              widget.chartCount,
              (index) => Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: index < widget.chartCount - 1 ? 14 : 0),
                  child: _buildBox(height: 260, radius: 10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
