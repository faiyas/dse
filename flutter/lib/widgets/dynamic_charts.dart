import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../core/app_theme.dart';
import '../services/statistics_print_service.dart';

class ChartSegment {
  final String label;
  final double value;
  final Color color;

  ChartSegment({
    required this.label,
    required this.value,
    required this.color,
  });
}

Future<Uint8List?> captureWidgetPng(GlobalKey key) async {
  try {
    RenderRepaintBoundary? boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary != null) {
      ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    }
  } catch (e) {
    debugPrint('Chart capture note: $e');
  }
  return null;
}

// -------------------------------------------------------------
// 1. DYNAMIC DONUT CHART
// -------------------------------------------------------------
class DynamicDonutChart extends StatefulWidget {
  final String title;
  final String centerText;
  final String centerSubtext;
  final List<ChartSegment> segments;
  final double height;

  const DynamicDonutChart({
    super.key,
    required this.title,
    required this.centerText,
    required this.centerSubtext,
    required this.segments,
    this.height = 220,
  });

  StatisticsPrintPayload buildPrintPayload({Uint8List? imageBytes}) {
    final total = segments.fold(0.0, (sum, item) => sum + item.value);
    return StatisticsPrintPayload(
      title: title,
      subtitle: 'Directorate of School Education, Puducherry • Graphical Breakdown Analytics',
      academicYearName: 'Active Session',
      modeName: 'Visual Chart Statistics',
      kpis: [
        StatisticMetricItem(
          label: centerSubtext.isNotEmpty ? centerSubtext : 'Total Metric',
          value: centerText.isNotEmpty ? centerText : StatisticsPrintService.formatNumber(total.toInt()),
          subtitle: 'Consolidated Total',
        ),
      ],
      tableHeaders: const ['Category / Segment', 'Value', 'Percentage Share'],
      tableRows: segments.map((seg) {
        final pct = total > 0 ? (seg.value / total * 100).toStringAsFixed(1) : '0.0';
        return [
          seg.label,
          StatisticsPrintService.formatNumber(seg.value.toInt()),
          '$pct%',
        ];
      }).toList(),
      grandTotalRow: [
        'TOTAL',
        StatisticsPrintService.formatNumber(total.toInt()),
        '100.0%',
      ],
      chartImageBytes: imageBytes,
    );
  }

  @override
  State<DynamicDonutChart> createState() => _DynamicDonutChartState();
}

class _DynamicDonutChartState extends State<DynamicDonutChart> {
  final GlobalKey _chartKey = GlobalKey();

  Future<void> _handlePrintShare() async {
    final imageBytes = await captureWidgetPng(_chartKey);
    final payload = widget.buildPrintPayload(imageBytes: imageBytes);
    if (mounted) {
      StatisticsPrintService.showPrintShareModal(context, payload);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.segments.fold(0.0, (sum, item) => sum + item.value);

    return RepaintBoundary(
      key: _chartKey,
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Print / Share / Export Graph Statistics',
                    child: InkWell(
                      onTap: _handlePrintShare,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryNavy.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppTheme.primaryNavy.withValues(alpha: 0.2)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.print_outlined, size: 13, color: AppTheme.primaryNavy),
                            SizedBox(width: 4),
                            Text(
                              'Print / Share',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryNavy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: widget.height,
                child: Row(
                  children: [
                    // Donut Painter
                    Expanded(
                      flex: 5,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CustomPaint(
                            size: Size(widget.height, widget.height),
                            painter: _DonutChartPainter(
                              segments: widget.segments,
                              total: total,
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.centerText,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryNavy,
                                ),
                              ),
                              Text(
                                widget.centerSubtext,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    // Legend Column
                    Expanded(
                      flex: 6,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: widget.segments.map((seg) {
                          final pct = total > 0
                              ? (seg.value / total * 100).toStringAsFixed(1)
                              : '0';

                          String formattedVal;
                          if (seg.value >= 10000000) {
                            formattedVal = '₹${(seg.value / 10000000).toStringAsFixed(2)} Cr';
                          } else if (seg.value >= 100000) {
                            formattedVal = '₹${(seg.value / 100000).toStringAsFixed(1)} L';
                          } else {
                            formattedVal = '₹${seg.value.toStringAsFixed(0)}';
                          }

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: seg.color,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Tooltip(
                                    message: seg.label,
                                    child: Text(
                                      seg.label,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '$formattedVal ($pct%)',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: seg.color,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final List<ChartSegment> segments;
  final double total;

  _DonutChartPainter({required this.segments, required this.total});

  @override
  void paint(Canvas canvas, Size size) {
    if (total <= 0 || segments.isEmpty) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) / 2 - 10;
    const strokeWidth = 24.0;
    final rect = Rect.fromCircle(center: center, radius: radius);

    double startAngle = -pi / 2;

    for (var seg in segments) {
      final sweepAngle = (seg.value / total) * 2 * pi;
      final paint = Paint()
        ..color = seg.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(rect, startAngle, sweepAngle - 0.05, false, paint);
      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) => true;
}

// -------------------------------------------------------------
// 2. DYNAMIC BAR CHART
// -------------------------------------------------------------
class BarGroup {
  final String label;
  final List<double> values;

  BarGroup({required this.label, required this.values});
}

class DynamicBarChart extends StatefulWidget {
  final String title;
  final List<BarGroup> groups;
  final List<Color> seriesColors;
  final List<String> seriesNames;
  final double height;
  final String unit;

  const DynamicBarChart({
    super.key,
    required this.title,
    required this.groups,
    required this.seriesColors,
    required this.seriesNames,
    this.height = 240,
    this.unit = '',
  });

  String formatBarValue(double val) {
    if (unit == '₹') {
      if (val >= 10000000) return '₹${(val / 10000000).toStringAsFixed(2)} Cr';
      if (val >= 100000) return '₹${(val / 100000).toStringAsFixed(1)} Lakh';
      return '₹${val.toStringAsFixed(0)}';
    }
    if (val >= 1000000) return '${(val / 1000000).toStringAsFixed(2)}M $unit';
    if (val >= 1000) return '${(val / 1000).toStringAsFixed(1)}k $unit';
    return '${val.toStringAsFixed(0)} $unit';
  }

  StatisticsPrintPayload buildPrintPayload({Uint8List? imageBytes}) {
    final rows = <List<String>>[];
    final totals = List<double>.filled(seriesNames.length, 0.0);

    for (var g in groups) {
      final row = [g.label];
      for (int i = 0; i < seriesNames.length; i++) {
        final val = i < g.values.length ? g.values[i] : 0.0;
        totals[i] += val;
        row.add(formatBarValue(val));
      }
      rows.add(row);
    }

    final grandTotal = [
      'CONSOLIDATED TOTAL',
      ...totals.map((t) => formatBarValue(t)),
    ];

    return StatisticsPrintPayload(
      title: title,
      subtitle: 'Directorate of School Education, Puducherry • Comparative Graph Analytics',
      academicYearName: 'Active Session',
      modeName: 'Visual Bar Chart Statistics',
      tableHeaders: ['Group / Timeline', ...seriesNames],
      tableRows: rows,
      grandTotalRow: grandTotal,
      chartImageBytes: imageBytes,
    );
  }

  @override
  State<DynamicBarChart> createState() => _DynamicBarChartState();
}

class _DynamicBarChartState extends State<DynamicBarChart> {
  final GlobalKey _chartKey = GlobalKey();

  Future<void> _handlePrintShare() async {
    final imageBytes = await captureWidgetPng(_chartKey);
    final payload = widget.buildPrintPayload(imageBytes: imageBytes);
    if (mounted) {
      StatisticsPrintService.showPrintShareModal(context, payload);
    }
  }

  @override
  Widget build(BuildContext context) {
    double maxValue = 1.0;
    for (var g in widget.groups) {
      for (var v in g.values) {
        if (v > maxValue) maxValue = v;
      }
    }

    return RepaintBoundary(
      key: _chartKey,
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Print / Share / Export Graph Statistics',
                    child: InkWell(
                      onTap: _handlePrintShare,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryNavy.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppTheme.primaryNavy.withValues(alpha: 0.2)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.print_outlined, size: 13, color: AppTheme.primaryNavy),
                            SizedBox(width: 4),
                            Text(
                              'Print / Share',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryNavy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (widget.seriesNames.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: List.generate(widget.seriesNames.length, (idx) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: widget.seriesColors[idx],
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          widget.seriesNames[idx],
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                height: widget.height,
                child: widget.groups.isEmpty
                    ? Center(
                        child: Text(
                          'No data recorded for this session',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade500,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: widget.groups.map((g) {
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: List.generate(g.values.length, (valIdx) {
                                        final val = g.values[valIdx];
                                        final factor = (val / maxValue).clamp(0.02, 1.0);
                                        final color = widget.seriesColors[valIdx % widget.seriesColors.length];

                                        return Flexible(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 2),
                                            child: Tooltip(
                                              message: '${widget.seriesNames[valIdx]}: ${widget.formatBarValue(val)}',
                                              child: Container(
                                                height: (widget.height - 30) * factor,
                                                decoration: BoxDecoration(
                                                  color: color,
                                                  borderRadius: const BorderRadius.vertical(
                                                    top: Radius.circular(4),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Tooltip(
                                    message: g.label,
                                    child: Text(
                                      g.label,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.textMain,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// 3. DYNAMIC PIE CHART
// -------------------------------------------------------------
class DynamicPieChart extends StatefulWidget {
  final String title;
  final List<ChartSegment> segments;
  final double height;

  const DynamicPieChart({
    super.key,
    required this.title,
    required this.segments,
    this.height = 220,
  });

  StatisticsPrintPayload buildPrintPayload({Uint8List? imageBytes}) {
    final total = segments.fold(0.0, (sum, item) => sum + item.value);
    return StatisticsPrintPayload(
      title: title,
      subtitle: 'Directorate of School Education, Puducherry • Distribution Proportion Analytics',
      academicYearName: 'Active Session',
      modeName: 'Visual Pie Chart Statistics',
      kpis: [
        StatisticMetricItem(
          label: 'Total Distribution Metric',
          value: StatisticsPrintService.formatNumber(total.toInt()),
          subtitle: 'All Segments Combined',
        ),
      ],
      tableHeaders: const ['Segment Category', 'Value Metric', 'Proportion'],
      tableRows: segments.map((seg) {
        final pct = total > 0 ? (seg.value / total * 100).toStringAsFixed(1) : '0.0';
        return [
          seg.label,
          StatisticsPrintService.formatNumber(seg.value.toInt()),
          '$pct%',
        ];
      }).toList(),
      grandTotalRow: [
        'CONSOLIDATED TOTAL',
        StatisticsPrintService.formatNumber(total.toInt()),
        '100.0%',
      ],
      chartImageBytes: imageBytes,
    );
  }

  @override
  State<DynamicPieChart> createState() => _DynamicPieChartState();
}

class _DynamicPieChartState extends State<DynamicPieChart> {
  final GlobalKey _chartKey = GlobalKey();

  Future<void> _handlePrintShare() async {
    final imageBytes = await captureWidgetPng(_chartKey);
    final payload = widget.buildPrintPayload(imageBytes: imageBytes);
    if (mounted) {
      StatisticsPrintService.showPrintShareModal(context, payload);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.segments.fold(0.0, (sum, item) => sum + item.value);

    return RepaintBoundary(
      key: _chartKey,
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Print / Share / Export Graph Statistics',
                    child: InkWell(
                      onTap: _handlePrintShare,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryNavy.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppTheme.primaryNavy.withValues(alpha: 0.2)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.print_outlined, size: 13, color: AppTheme.primaryNavy),
                            SizedBox(width: 4),
                            Text(
                              'Print / Share',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryNavy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: widget.height,
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: CustomPaint(
                        size: Size(widget.height, widget.height),
                        painter: _PieChartPainter(segments: widget.segments, total: total),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 6,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: widget.segments.map((seg) {
                          final pct = total > 0 ? (seg.value / total * 100).toStringAsFixed(1) : '0';
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(color: seg.color, shape: BoxShape.circle),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    seg.label,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ),
                                Text(
                                  '${seg.value.toStringAsFixed(0)} ($pct%)',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: seg.color),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PieChartPainter extends CustomPainter {
  final List<ChartSegment> segments;
  final double total;

  _PieChartPainter({required this.segments, required this.total});

  @override
  void paint(Canvas canvas, Size size) {
    if (total <= 0 || segments.isEmpty) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) / 2 - 10;
    final rect = Rect.fromCircle(center: center, radius: radius);

    double startAngle = -pi / 2;

    for (var seg in segments) {
      final sweepAngle = (seg.value / total) * 2 * pi;
      final paint = Paint()
        ..color = seg.color
        ..style = PaintingStyle.fill;

      canvas.drawArc(rect, startAngle, sweepAngle, true, paint);

      final strokePaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawArc(rect, startAngle, sweepAngle, true, strokePaint);

      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant _PieChartPainter oldDelegate) => true;
}

// -------------------------------------------------------------
// 4. DYNAMIC LINE CHART
// -------------------------------------------------------------
class DynamicLineChart extends StatefulWidget {
  final String title;
  final List<BarGroup> groups;
  final List<Color> seriesColors;
  final List<String> seriesNames;
  final double height;
  final String unit;

  const DynamicLineChart({
    super.key,
    required this.title,
    required this.groups,
    required this.seriesColors,
    required this.seriesNames,
    this.height = 240,
    this.unit = '',
  });

  String formatBarValue(double val) {
    if (unit == '₹') {
      if (val >= 10000000) return '₹${(val / 10000000).toStringAsFixed(2)} Cr';
      if (val >= 100000) return '₹${(val / 100000).toStringAsFixed(1)} Lakh';
      return '₹${val.toStringAsFixed(0)}';
    }
    if (val >= 1000000) return '${(val / 1000000).toStringAsFixed(2)}M $unit';
    if (val >= 1000) return '${(val / 1000).toStringAsFixed(1)}k $unit';
    return '${val.toStringAsFixed(0)} $unit';
  }

  StatisticsPrintPayload buildPrintPayload({Uint8List? imageBytes}) {
    final rows = <List<String>>[];
    for (var g in groups) {
      final row = [g.label];
      for (int i = 0; i < seriesNames.length; i++) {
        final val = i < g.values.length ? g.values[i] : 0.0;
        row.add(formatBarValue(val));
      }
      rows.add(row);
    }

    return StatisticsPrintPayload(
      title: title,
      subtitle: 'Directorate of School Education, Puducherry • Trend Progression Analytics',
      academicYearName: 'Active Session',
      modeName: 'Visual Line Trend Statistics',
      tableHeaders: ['Timeline / Group', ...seriesNames],
      tableRows: rows,
      chartImageBytes: imageBytes,
    );
  }

  @override
  State<DynamicLineChart> createState() => _DynamicLineChartState();
}

class _DynamicLineChartState extends State<DynamicLineChart> {
  final GlobalKey _chartKey = GlobalKey();

  Future<void> _handlePrintShare() async {
    final imageBytes = await captureWidgetPng(_chartKey);
    final payload = widget.buildPrintPayload(imageBytes: imageBytes);
    if (mounted) {
      StatisticsPrintService.showPrintShareModal(context, payload);
    }
  }

  @override
  Widget build(BuildContext context) {
    double maxValue = 1.0;
    for (var g in widget.groups) {
      for (var v in g.values) {
        if (v > maxValue) maxValue = v;
      }
    }

    return RepaintBoundary(
      key: _chartKey,
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Print / Share / Export Graph Statistics',
                    child: InkWell(
                      onTap: _handlePrintShare,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryNavy.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppTheme.primaryNavy.withValues(alpha: 0.2)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.print_outlined, size: 13, color: AppTheme.primaryNavy),
                            SizedBox(width: 4),
                            Text(
                              'Print / Share',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryNavy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (widget.seriesNames.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: List.generate(widget.seriesNames.length, (idx) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: widget.seriesColors[idx % widget.seriesColors.length],
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          widget.seriesNames[idx],
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                      ],
                    );
                  }),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                height: widget.height,
                child: CustomPaint(
                  size: Size(double.infinity, widget.height),
                  painter: _LineChartPainter(
                    groups: widget.groups,
                    seriesColors: widget.seriesColors,
                    seriesNames: widget.seriesNames,
                    maxValue: maxValue,
                    unit: widget.unit,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  final List<BarGroup> groups;
  final List<Color> seriesColors;
  final List<String> seriesNames;
  final double maxValue;
  final String unit;

  _LineChartPainter({
    required this.groups,
    required this.seriesColors,
    required this.seriesNames,
    required this.maxValue,
    required this.unit,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (groups.isEmpty) return;

    final gridPaint = Paint()
      ..color = Colors.grey.shade200
      ..strokeWidth = 1.0;

    const topPadding = 20.0;
    const bottomPadding = 30.0;
    const leftPadding = 40.0;
    const rightPadding = 20.0;

    final chartWidth = size.width - leftPadding - rightPadding;
    final chartHeight = size.height - topPadding - bottomPadding;

    for (int i = 0; i <= 4; i++) {
      final y = topPadding + (chartHeight / 4) * i;
      canvas.drawLine(Offset(leftPadding, y), Offset(size.width - rightPadding, y), gridPaint);
    }

    final seriesCount = seriesNames.length;
    final stepX = groups.length > 1 ? chartWidth / (groups.length - 1) : chartWidth / 2;

    for (int s = 0; s < seriesCount; s++) {
      final color = seriesColors[s % seriesColors.length];
      final linePaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round;

      final dotPaint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;

      final whiteDotPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill;

      Path path = Path();
      List<Offset> points = [];

      for (int g = 0; g < groups.length; g++) {
        final val = s < groups[g].values.length ? groups[g].values[s] : 0.0;
        final normY = maxValue > 0 ? (val / maxValue) : 0.0;
        final x = leftPadding + (groups.length > 1 ? g * stepX : chartWidth / 2);
        final y = topPadding + chartHeight * (1.0 - normY.clamp(0.0, 1.0));

        final pt = Offset(x, y);
        points.add(pt);

        if (g == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }

      canvas.drawPath(path, linePaint);

      for (var pt in points) {
        canvas.drawCircle(pt, 6, dotPaint);
        canvas.drawCircle(pt, 3, whiteDotPaint);
      }
    }

    final textStyle = TextStyle(fontSize: 10, color: Colors.grey.shade700, fontWeight: FontWeight.bold);
    for (int g = 0; g < groups.length; g++) {
      final x = leftPadding + (groups.length > 1 ? g * stepX : chartWidth / 2);
      final textSpan = TextSpan(text: groups[g].label, style: textStyle);
      final textPainter = TextPainter(text: textSpan, textDirection: TextDirection.ltr);
      textPainter.layout();
      textPainter.paint(canvas, Offset(x - textPainter.width / 2, size.height - 20));
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) => true;
}

// -------------------------------------------------------------
// 5. DYNAMIC SCATTER PLOT
// -------------------------------------------------------------
class ScatterPoint {
  final String label;
  final double x;
  final double y;
  final double radius;
  final Color color;
  final String seriesName;

  ScatterPoint({
    required this.label,
    required this.x,
    required this.y,
    this.radius = 8.0,
    required this.color,
    this.seriesName = '',
  });
}

class DynamicScatterPlot extends StatefulWidget {
  final String title;
  final List<ScatterPoint> points;
  final List<String> seriesNames;
  final List<Color> seriesColors;
  final double height;
  final String xLabel;
  final String yLabel;

  const DynamicScatterPlot({
    super.key,
    required this.title,
    required this.points,
    required this.seriesNames,
    required this.seriesColors,
    this.height = 240,
    this.xLabel = 'X Metric',
    this.yLabel = 'Y Metric',
  });

  StatisticsPrintPayload buildPrintPayload({Uint8List? imageBytes}) {
    return StatisticsPrintPayload(
      title: title,
      subtitle: 'Directorate of School Education, Puducherry • 2D Correlation Analytics',
      academicYearName: 'Active Session',
      modeName: 'Visual Scatter Bubble Statistics',
      tableHeaders: ['Data Point / Territory', 'Series Group', xLabel, yLabel],
      tableRows: points.map((p) => [
        p.label,
        p.seriesName,
        p.x.toStringAsFixed(1),
        p.y.toStringAsFixed(1),
      ]).toList(),
      chartImageBytes: imageBytes,
    );
  }

  @override
  State<DynamicScatterPlot> createState() => _DynamicScatterPlotState();
}

class _DynamicScatterPlotState extends State<DynamicScatterPlot> {
  final GlobalKey _chartKey = GlobalKey();

  Future<void> _handlePrintShare() async {
    final imageBytes = await captureWidgetPng(_chartKey);
    final payload = widget.buildPrintPayload(imageBytes: imageBytes);
    if (mounted) {
      StatisticsPrintService.showPrintShareModal(context, payload);
    }
  }

  @override
  Widget build(BuildContext context) {
    double maxX = 1.0;
    double maxY = 1.0;
    for (var p in widget.points) {
      if (p.x > maxX) maxX = p.x;
      if (p.y > maxY) maxY = p.y;
    }

    return RepaintBoundary(
      key: _chartKey,
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryNavy,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Print / Share / Export Graph Statistics',
                    child: InkWell(
                      onTap: _handlePrintShare,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryNavy.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppTheme.primaryNavy.withValues(alpha: 0.2)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.print_outlined, size: 13, color: AppTheme.primaryNavy),
                            SizedBox(width: 4),
                            Text(
                              'Print / Share',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryNavy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (widget.seriesNames.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: List.generate(widget.seriesNames.length, (idx) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: widget.seriesColors[idx % widget.seriesColors.length],
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          widget.seriesNames[idx],
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                      ],
                    );
                  }),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                height: widget.height,
                child: CustomPaint(
                  size: Size(double.infinity, widget.height),
                  painter: _ScatterPlotPainter(
                    points: widget.points,
                    maxX: maxX,
                    maxY: maxY,
                    xLabel: widget.xLabel,
                    yLabel: widget.yLabel,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScatterPlotPainter extends CustomPainter {
  final List<ScatterPoint> points;
  final double maxX;
  final double maxY;
  final String xLabel;
  final String yLabel;

  _ScatterPlotPainter({
    required this.points,
    required this.maxX,
    required this.maxY,
    required this.xLabel,
    required this.yLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = Colors.grey.shade200
      ..strokeWidth = 1.0;

    const topPadding = 20.0;
    const bottomPadding = 30.0;
    const leftPadding = 45.0;
    const rightPadding = 20.0;

    final chartWidth = size.width - leftPadding - rightPadding;
    final chartHeight = size.height - topPadding - bottomPadding;

    for (int i = 0; i <= 4; i++) {
      final y = topPadding + (chartHeight / 4) * i;
      canvas.drawLine(Offset(leftPadding, y), Offset(size.width - rightPadding, y), gridPaint);

      final x = leftPadding + (chartWidth / 4) * i;
      canvas.drawLine(Offset(x, topPadding), Offset(x, size.height - bottomPadding), gridPaint);
    }

    final axisPaint = Paint()
      ..color = Colors.grey.shade500
      ..strokeWidth = 1.5;
    canvas.drawLine(Offset(leftPadding, topPadding), Offset(leftPadding, size.height - bottomPadding), axisPaint);
    canvas.drawLine(Offset(leftPadding, size.height - bottomPadding), Offset(size.width - rightPadding, size.height - bottomPadding), axisPaint);

    for (var p in points) {
      final normX = maxX > 0 ? (p.x / maxX) : 0.0;
      final normY = maxY > 0 ? (p.y / maxY) : 0.0;

      final cx = leftPadding + chartWidth * normX.clamp(0.0, 1.0);
      final cy = topPadding + chartHeight * (1.0 - normY.clamp(0.0, 1.0));

      final bubblePaint = Paint()
        ..color = p.color.withOpacity(0.7)
        ..style = PaintingStyle.fill;

      final borderPaint = Paint()
        ..color = p.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;

      canvas.drawCircle(Offset(cx, cy), p.radius, bubblePaint);
      canvas.drawCircle(Offset(cx, cy), p.radius, borderPaint);

      final textSpan = TextSpan(
        text: p.label,
        style: TextStyle(fontSize: 9, color: p.color, fontWeight: FontWeight.bold),
      );
      final textPainter = TextPainter(text: textSpan, textDirection: TextDirection.ltr);
      textPainter.layout();
      textPainter.paint(canvas, Offset(cx - textPainter.width / 2, cy - p.radius - 12));
    }
  }

  @override
  bool shouldRepaint(covariant _ScatterPlotPainter oldDelegate) => true;
}
