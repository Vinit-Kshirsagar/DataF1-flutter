import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../data/telemetry_models.dart';

class TelemetrySeries {
  final String label;
  final Color color;
  final List<DataPoint> points;

  const TelemetrySeries({
    required this.label,
    required this.color,
    required this.points,
  });
}

/// High-performance CustomPainter telemetry chart supporting 1 or 2 series,
/// fixed Y-axis, smooth horizontal scrolling, and tap/long-press scrubbing.
class TelemetryChart extends StatefulWidget {
  final List<TelemetrySeries> series;
  final String metric;
  final String metricUnit;
  final double height;

  const TelemetryChart({
    super.key,
    required this.series,
    required this.metric,
    required this.metricUnit,
    this.height = 260.0,
  });

  @override
  State<TelemetryChart> createState() => _TelemetryChartState();
}

class _TelemetryChartState extends State<TelemetryChart> {
  static const double _yAxisWidth = 52.0;
  static const double _xAxisHeight = 28.0;
  static const double _topPad = 12.0;
  static const double _rightPad = 16.0;
  static const double _leftPad = 8.0;

  double? _scrubX;

  @override
  void didUpdateWidget(covariant TelemetryChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.metric != widget.metric || oldWidget.series != widget.series) {
      _scrubX = null;
    }
  }

  bool get _isLapBased =>
      widget.metric == 'lap_time' || widget.metric == 'top_speed';

  @override
  Widget build(BuildContext context) {
    final allPoints = widget.series.expand((s) => s.points).toList();
    if (allPoints.isEmpty) {
      return const SizedBox.shrink();
    }

    double minY = allPoints.first.y;
    double maxY = allPoints.first.y;
    double minX = allPoints.first.x;
    double maxX = allPoints.first.x;
    for (final p in allPoints) {
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
    }
    if (maxX <= minX) maxX = minX + 1.0;

    final yRange = maxY - minY;
    final yPadding = yRange < 10 ? 5.0 : yRange * 0.12;
    final effectiveMinY = (minY - yPadding).clamp(0.0, double.infinity);
    final effectiveMaxY = maxY + yPadding;

    final screenW = MediaQuery.of(context).size.width;
    final primaryLen =
        widget.series.first.points.isNotEmpty ? widget.series.first.points.length : 1;
    final chartWidth = _isLapBased
        ? (primaryLen * 22.0).clamp(400.0, 4000.0)
        : (screenW * 3.0).clamp(600.0, 6000.0);

    return Container(
      height: widget.height + _xAxisHeight,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Fixed Y-axis
            Container(
              width: _yAxisWidth,
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(
                  right: BorderSide(color: AppColors.cardBorder, width: 1),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.only(
                  top: _topPad,
                  bottom: _xAxisHeight + 4,
                ),
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _YAxisPainter(
                      minY: effectiveMinY,
                      maxY: effectiveMaxY,
                      metric: widget.metric,
                    ),
                  ),
                ),
              ),
            ),
            // Scrollable plot area
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _updateScrub(d.localPosition.dx, chartWidth, minX, maxX),
                  onTapUp: (_) => setState(() => _scrubX = null),
                  onLongPressStart: (d) => _updateScrub(d.localPosition.dx, chartWidth, minX, maxX),
                  onLongPressMoveUpdate: (d) =>
                      _updateScrub(d.localPosition.dx, chartWidth, minX, maxX),
                  onLongPressEnd: (_) => setState(() => _scrubX = null),
                  child: SizedBox(
                    width: chartWidth,
                    height: widget.height + _xAxisHeight,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _TelemetryPlotPainter(
                          series: widget.series,
                          minX: minX,
                          maxX: maxX,
                          minY: effectiveMinY,
                          maxY: effectiveMaxY,
                          isLapBased: _isLapBased,
                          metric: widget.metric,
                          metricUnit: widget.metricUnit,
                          topPad: _topPad,
                          bottomPad: _xAxisHeight,
                          leftPad: _leftPad,
                          rightPad: _rightPad,
                          scrubX: _scrubX,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _updateScrub(double dx, double chartWidth, double minX, double maxX) {
    final plotW = chartWidth - _leftPad - _rightPad;
    if (plotW <= 0) return;
    final t = ((dx - _leftPad) / plotW).clamp(0.0, 1.0);
    setState(() {
      _scrubX = minX + t * (maxX - minX);
    });
  }
}

class _TelemetryPlotPainter extends CustomPainter {
  final List<TelemetrySeries> series;
  final double minX;
  final double maxX;
  final double minY;
  final double maxY;
  final bool isLapBased;
  final String metric;
  final String metricUnit;
  final double topPad;
  final double bottomPad;
  final double leftPad;
  final double rightPad;
  final double? scrubX;

  static const _axisTextStyle = TextStyle(
    color: Color(0xFF999999),
    fontSize: 10,
    fontWeight: FontWeight.w500,
  );

  static const _tooltipStyle = TextStyle(
    color: Colors.white,
    fontSize: 11,
    fontWeight: FontWeight.w600,
  );

  const _TelemetryPlotPainter({
    required this.series,
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
    required this.isLapBased,
    required this.metric,
    required this.metricUnit,
    required this.topPad,
    required this.bottomPad,
    required this.leftPad,
    required this.rightPad,
    required this.scrubX,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = size.width - leftPad - rightPad;
    final plotH = size.height - topPad - bottomPad;
    if (plotW <= 0 || plotH <= 0) return;

    final xSpan = maxX - minX;
    final ySpan = (maxY - minY) == 0 ? 1.0 : (maxY - minY);

    double mapX(double x) => leftPad + ((x - minX) / xSpan) * plotW;
    double mapY(double y) => topPad + plotH - ((y - minY) / ySpan) * plotH;

    // 1. Horizontal & vertical grid lines
    final hGridPaint = Paint()
      ..color = const Color(0xFF252525)
      ..strokeWidth = 1.0;
    const hCount = 5;
    for (int i = 0; i <= hCount; i++) {
      final y = topPad + (plotH * i / hCount);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + plotW, y), hGridPaint);
    }

    final vGridPaint = Paint()
      ..color = const Color(0xFF1E1E1E)
      ..strokeWidth = 0.6;
    final tickCount = isLapBased ? math.min(12, series.first.points.length) : 10;
    for (int i = 0; i <= tickCount; i++) {
      final frac = i / math.max(1, tickCount);
      final xVal = minX + xSpan * frac;
      final px = mapX(xVal);
      canvas.drawLine(Offset(px, topPad), Offset(px, topPad + plotH), vGridPaint);

      final label = isLapBased ? 'L${xVal.round()}' : '${xVal.round()}m';
      final tp = TextPainter(
        text: TextSpan(text: label, style: _axisTextStyle),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      final labelX = (px - tp.width / 2).clamp(0.0, size.width - tp.width);
      tp.paint(canvas, Offset(labelX, topPad + plotH + 6));
    }

    // 2. Plot each series
    for (int sIdx = 0; sIdx < series.length; sIdx++) {
      final s = series[sIdx];
      if (s.points.isEmpty) continue;

      final path = Path();
      final fillPath = Path();
      for (int i = 0; i < s.points.length; i++) {
        final px = mapX(s.points[i].x);
        final py = mapY(s.points[i].y);
        if (i == 0) {
          path.moveTo(px, py);
          fillPath.moveTo(px, topPad + plotH);
          fillPath.lineTo(px, py);
        } else {
          path.lineTo(px, py);
          fillPath.lineTo(px, py);
        }
      }

      if (series.length == 1) {
        final lastX = mapX(s.points.last.x);
        fillPath.lineTo(lastX, topPad + plotH);
        fillPath.close();

        final fillPaint = Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, topPad),
            Offset(0, topPad + plotH),
            [
              s.color.withValues(alpha: 0.20),
              s.color.withValues(alpha: 0.02),
            ],
          );
        canvas.drawPath(fillPath, fillPaint);
      }

      final strokePaint = Paint()
        ..color = s.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = isLapBased ? 2.4 : 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, strokePaint);

      if (isLapBased) {
        final dotFill = Paint()..color = s.color;
        final dotStroke = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4;
        for (final p in s.points) {
          final center = Offset(mapX(p.x), mapY(p.y));
          canvas.drawCircle(center, 3.2, dotFill);
          canvas.drawCircle(center, 3.2, dotStroke);
        }
      }
    }

    // 3. Scrubbing crosshair + tooltip
    if (scrubX != null) {
      final sx = mapX(scrubX!);
      final guidePaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..strokeWidth = 1.0;
      canvas.drawLine(Offset(sx, topPad), Offset(sx, topPad + plotH), guidePaint);

      final lines = <String>[];
      for (final s in series) {
        final nearest = _nearestPoint(s.points, scrubX!);
        if (nearest != null) {
          final nx = mapX(nearest.x);
          final ny = mapY(nearest.y);
          canvas.drawCircle(Offset(nx, ny), 4.5, Paint()..color = s.color);
          canvas.drawCircle(
            Offset(nx, ny),
            4.5,
            Paint()
              ..color = Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5,
          );
          final prefix = series.length > 1 ? '${s.label}: ' : '';
          lines.add('$prefix${_formatVal(nearest.y)} $metricUnit');
        }
      }

      if (lines.isNotEmpty) {
        final tooltipText = lines.join('\n');
        final tp = TextPainter(
          text: TextSpan(text: tooltipText, style: _tooltipStyle),
          textDirection: ui.TextDirection.ltr,
        )..layout();
        const padH = 8.0;
        const padV = 6.0;
        final boxW = tp.width + padH * 2;
        final boxH = tp.height + padV * 2;
        final boxX = (sx - boxW / 2).clamp(leftPad, size.width - boxW - 4);
        final boxY = topPad + 4;
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(boxX, boxY, boxW, boxH),
          const Radius.circular(6),
        );
        canvas.drawRRect(rect, Paint()..color = const Color(0xE6141414));
        canvas.drawRRect(
          rect,
          Paint()
            ..color = AppColors.primaryBorder
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
        tp.paint(canvas, Offset(boxX + padH, boxY + padV));
      }
    }
  }

  DataPoint? _nearestPoint(List<DataPoint> points, double targetX) {
    if (points.isEmpty) return null;
    int lo = 0;
    int hi = points.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (points[mid].x < targetX) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo > 0 && (points[lo - 1].x - targetX).abs() < (points[lo].x - targetX).abs()) {
      return points[lo - 1];
    }
    return points[lo];
  }

  String _formatVal(double v) {
    if (metric == 'lap_time') {
      final m = (v ~/ 60).toInt();
      final s = v % 60;
      return m > 0
          ? '$m:${s.toStringAsFixed(3).padLeft(6, '0')}'
          : s.toStringAsFixed(3);
    }
    return v.toStringAsFixed(1);
  }

  @override
  bool shouldRepaint(covariant _TelemetryPlotPainter old) =>
      old.series != series ||
      old.minX != minX ||
      old.maxX != maxX ||
      old.minY != minY ||
      old.maxY != maxY ||
      old.metric != metric ||
      old.scrubX != scrubX;
}

class _YAxisPainter extends CustomPainter {
  final double minY;
  final double maxY;
  final String metric;

  static const _textStyle = TextStyle(
    color: Color(0xFFAAAAAA),
    fontSize: 10,
    fontWeight: FontWeight.w500,
  );

  const _YAxisPainter({
    required this.minY,
    required this.maxY,
    required this.metric,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const labelCount = 5;
    final tickPaint = Paint()
      ..color = const Color(0xFF3A3A3A)
      ..strokeWidth = 1;

    for (int i = 0; i <= labelCount; i++) {
      final fraction = i / labelCount;
      final value = maxY - (maxY - minY) * fraction;
      final y = size.height * fraction;
      final tp = TextPainter(
        text: TextSpan(text: _formatValue(value), style: _textStyle),
        textDirection: ui.TextDirection.ltr,
      )..layout(maxWidth: size.width - 6);
      tp.paint(canvas, Offset(size.width - tp.width - 4, y - tp.height / 2));
      canvas.drawLine(Offset(size.width - 2, y), Offset(size.width, y), tickPaint);
    }
  }

  String _formatValue(double v) {
    if (metric == 'lap_time') {
      final m = (v ~/ 60).toInt();
      final s = v % 60;
      return m > 0 ? '$m:${s.toStringAsFixed(0)}' : s.toStringAsFixed(1);
    }
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}k';
    return v.toStringAsFixed(0);
  }

  @override
  bool shouldRepaint(_YAxisPainter old) =>
      old.minY != minY || old.maxY != maxY || old.metric != metric;
}
