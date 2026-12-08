import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../data/telemetry_models.dart';

class TurnMark {
  final double distance;
  final String label;

  const TurnMark({required this.distance, required this.label});
}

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
  final bool scrollable;
  final List<TurnMark> turns;

  const TelemetryChart({
    super.key,
    required this.series,
    required this.metric,
    required this.metricUnit,
    this.height = 280.0,
    this.scrollable = true,
    this.turns = const [],
  });

  @override
  State<TelemetryChart> createState() => _TelemetryChartState();
}

class _TelemetryChartState extends State<TelemetryChart> {
  static const double _yAxisWidth = 52.0;
  static const double _xAxisHeight = 46.0;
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
        ? (primaryLen * 28.0).clamp(480.0, 5200.0)
        : (screenW * 3.4).clamp(720.0, 6400.0);
    final plotHeight = widget.height + _xAxisHeight;

    final plotPainter = _TelemetryPlotPainter(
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
      turns: _isLapBased ? const [] : widget.turns,
    );

    Widget paintBox(double width) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => _updateScrub(d.localPosition.dx, width, minX, maxX),
        onLongPressStart: (d) => _updateScrub(d.localPosition.dx, width, minX, maxX),
        onLongPressMoveUpdate: (d) =>
            _updateScrub(d.localPosition.dx, width, minX, maxX),
        onHorizontalDragStart: widget.scrollable
            ? null
            : (d) => _updateScrub(d.localPosition.dx, width, minX, maxX),
        onHorizontalDragUpdate: widget.scrollable
            ? null
            : (d) => _updateScrub(d.localPosition.dx, width, minX, maxX),
        child: SizedBox(
          width: width,
          height: plotHeight,
          child: CustomPaint(painter: plotPainter),
        ),
      );
    }

    final Widget plot = widget.scrollable
        ? SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: paintBox(chartWidth),
          )
        : LayoutBuilder(
            builder: (context, constraints) => paintBox(constraints.maxWidth),
          );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              children: [
                Text(
                  '${_metricTitle(widget.metric)} · ${widget.metricUnit}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
                const Spacer(),
                Flexible(
                  child: Text(
                    widget.series.map((s) => s.label).join('   '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: Color(0xFFAAAAAA),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_scrubX != null)
            _ScrubReadout(
              x: _scrubX!,
              series: widget.series,
              metric: widget.metric,
              unit: widget.metricUnit,
              isLapBased: _isLapBased,
              turns: widget.turns,
              onClear: () => setState(() => _scrubX = null),
            ),
          if (widget.series.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  for (final s in widget.series)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 14,
                          height: 3,
                          decoration: BoxDecoration(
                            color: s.color,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          s.label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          SizedBox(
            height: plotHeight,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                      child: CustomPaint(
                        painter: _YAxisPainter(
                          minY: effectiveMinY,
                          maxY: effectiveMaxY,
                          metric: widget.metric,
                          unit: widget.metricUnit,
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: plot),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _metricTitle(String metric) {
    switch (metric) {
      case 'throttle':
        return 'Throttle';
      case 'brake':
        return 'Brake';
      case 'speed':
        return 'Speed';
      case 'lap_time':
        return 'Lap time';
      case 'top_speed':
        return 'Top speed';
      default:
        return metric;
    }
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

class _ScrubReadout extends StatelessWidget {
  final double x;
  final List<TelemetrySeries> series;
  final String metric;
  final String unit;
  final bool isLapBased;
  final List<TurnMark> turns;
  final VoidCallback onClear;

  const _ScrubReadout({
    required this.x,
    required this.series,
    required this.metric,
    required this.unit,
    required this.isLapBased,
    required this.turns,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final turn = _nearestTurn(turns, x);
    final place = isLapBased
        ? 'Lap ${x.round()}'
        : turn == null
            ? _placeLabel(x)
            : '${turn.label} · ${_placeLabel(x)}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 8, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF141414),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.primaryBorder),
        ),
        child: Row(
          children: [
            Text(
              place,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  for (final s in series)
                    if (_nearest(s.points, x) != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: s.color, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${s.label}  ${_formatY(_nearest(s.points, x)!.y)} $unit',
                            style: const TextStyle(
                              color: Color(0xFFE8E8E8),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                ],
              ),
            ),
            GestureDetector(
              onTap: onClear,
              child: const Icon(Icons.close, size: 16, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  DataPoint? _nearest(List<DataPoint> points, double target) {
    if (points.isEmpty) return null;
    var best = points.first;
    var bestDist = (best.x - target).abs();
    for (final p in points) {
      final d = (p.x - target).abs();
      if (d < bestDist) {
        best = p;
        bestDist = d;
      }
    }
    return best;
  }

  TurnMark? _nearestTurn(List<TurnMark> turns, double metres) {
    TurnMark? best;
    var bestDist = 70.0;
    for (final turn in turns) {
      final d = (turn.distance - metres).abs();
      if (d < bestDist) {
        best = turn;
        bestDist = d;
      }
    }
    return best;
  }

  String _placeLabel(double metres) {
    if (metres >= 1000) return '${(metres / 1000).toStringAsFixed(2)} km';
    return '${metres.round()} m';
  }

  String _formatY(double v) {
    if (metric == 'lap_time') {
      final mins = v ~/ 60;
      final secs = v % 60;
      if (mins > 0) return '$mins:${secs.toStringAsFixed(3).padLeft(6, '0')}';
      return secs.toStringAsFixed(3);
    }
    return v.toStringAsFixed(1);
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
  final List<TurnMark> turns;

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
    this.turns = const [],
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
      ..color = const Color(0xFF2E2E2E)
      ..strokeWidth = 1.0;
    const hCount = 6;
    for (int i = 0; i <= hCount; i++) {
      final y = topPad + (plotH * i / hCount);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + plotW, y), hGridPaint);
    }

    final vGridPaint = Paint()
      ..color = const Color(0xFF262626)
      ..strokeWidth = 0.8;
    final xTicks = _xTicks(minX, maxX, isLapBased);
    final xSpanLabel = maxX - minX;
    final turnBands = <(double, double)>[];
    for (final turn in turns) {
      if (turn.distance < minX - 1 || turn.distance > maxX + 1) continue;
      final px = mapX(turn.distance);
      canvas.drawLine(
        Offset(px, topPad),
        Offset(px, topPad + plotH),
        Paint()
          ..color = AppColors.primary.withValues(alpha: 0.35)
          ..strokeWidth = 1,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: turn.label,
          style: const TextStyle(
            color: AppColors.primary,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      final labelX = (px - tp.width / 2).clamp(0.0, size.width - tp.width);
      if (turnBands.any((band) => labelX < band.$2 + 4 && labelX + tp.width > band.$1 - 4)) {
        continue;
      }
      tp.paint(canvas, Offset(labelX, topPad + plotH + 2));
      turnBands.add((labelX, labelX + tp.width));
    }

    double lastLabelRight = -1000;
    for (final xVal in xTicks) {
      final px = mapX(xVal);
      canvas.drawLine(Offset(px, topPad), Offset(px, topPad + plotH), vGridPaint);

      final label = _formatX(xVal, xSpanLabel, isLapBased);
      final tp = TextPainter(
        text: TextSpan(text: label, style: _axisTextStyle),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      final labelX = (px - tp.width / 2).clamp(0.0, size.width - tp.width);
      if (labelX < lastLabelRight + 8) continue;
      if (turnBands.any((band) => labelX < band.$2 + 2 && labelX + tp.width > band.$1 - 2)) {
        continue;
      }
      tp.paint(canvas, Offset(labelX, topPad + plotH + 16));
      lastLabelRight = labelX + tp.width;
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

      final marked = _extremePoint(s.points, lowest: metric == 'lap_time');
      if (marked != null) {
        final center = Offset(mapX(marked.x), mapY(marked.y));
        canvas.drawCircle(center, 5, Paint()..color = const Color(0xFF141414));
        canvas.drawCircle(center, 4, Paint()..color = s.color);
        canvas.drawCircle(
          center,
          4,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }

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

      final lines = <String>[
        isLapBased
            ? 'Lap ${scrubX!.round()}'
            : _formatX(scrubX!, maxX - minX, false),
      ];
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

  String _formatX(double x, double span, bool lapBased) {
    if (lapBased) return 'L${x.round()}';
    if (span <= 80) return '${x.toStringAsFixed(1)} m';
    if (span <= 800) return '${x.round()} m';
    if (x >= 1000 || span >= 2000) {
      final km = x / 1000;
      return '${km.toStringAsFixed(km >= 10 ? 1 : 2)} km';
    }
    return '${x.round()} m';
  }

  List<double> _xTicks(double start, double end, bool lapBased) {
    if (end <= start) return [start];
    if (lapBased) {
      final span = end - start;
      final step = span <= 14 ? 1.0 : (span <= 32 ? 2.0 : 5.0);
      final out = <double>[];
      var v = (start / step).ceil() * step;
      while (v <= end + 0.01 && out.length < 16) {
        out.add(v);
        v += step;
      }
      return out.isEmpty ? [start, end] : out;
    }
    final raw = (end - start) / 8;
    final pow10 = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final err = raw / pow10;
    final nice = err < 1.5 ? 1.0 : (err < 3.5 ? 2.0 : (err < 7.5 ? 5.0 : 10.0));
    final step = nice * pow10;
    final out = <double>[];
    var v = (start / step).ceil() * step;
    while (v <= end + step * 0.01 && out.length < 12) {
      out.add(v);
      v += step;
    }
    return out.length < 2 ? [start, end] : out;
  }

  DataPoint? _extremePoint(List<DataPoint> points, {required bool lowest}) {
    DataPoint? best;
    for (final p in points) {
      if (best == null || (lowest ? p.y < best.y : p.y > best.y)) best = p;
    }
    return best;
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
      old.scrubX != scrubX ||
      old.turns != turns;
}

class _YAxisPainter extends CustomPainter {
  final double minY;
  final double maxY;
  final String metric;
  final String unit;

  static const _textStyle = TextStyle(
    color: Color(0xFFAAAAAA),
    fontSize: 10,
    fontWeight: FontWeight.w500,
  );

  const _YAxisPainter({
    required this.minY,
    required this.maxY,
    required this.metric,
    required this.unit,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const labelCount = 6;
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
      old.minY != minY || old.maxY != maxY || old.metric != metric || old.unit != unit;
}
