import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/constants/app_colors.dart';
import '../../data/telemetry_repository.dart';
import 'chart_export.dart';
import 'telemetry_chart.dart';
import 'telemetry_readout.dart';

class WindowRequest {
  final int year;
  final int round;
  final String session;
  final String driver;
  final String metric;
  final int lapNumber;
  final Color color;

  const WindowRequest({
    required this.year,
    required this.round,
    required this.session,
    required this.driver,
    required this.metric,
    required this.color,
    this.lapNumber = 0,
  });
}

/// Chart plus a lap-section control. A chosen stretch is resampled on the
/// server so the trace is finer than the full-lap view, and that view exports.
class FocusedGraph extends StatefulWidget {
  final List<TelemetrySeries> series;
  final String metric;
  final String metricUnit;
  final String exportTitle;
  final String exportSubtitle;
  final List<WindowRequest> requests;
  final List<TurnMark> turns;
  final int? cornerToken;
  final double? cornerStart;
  final double? cornerEnd;

  const FocusedGraph({
    super.key,
    required this.series,
    required this.metric,
    required this.metricUnit,
    required this.exportTitle,
    required this.exportSubtitle,
    this.requests = const [],
    this.turns = const [],
    this.cornerToken,
    this.cornerStart,
    this.cornerEnd,
  });

  @override
  State<FocusedGraph> createState() => _FocusedGraphState();
}

class _FocusedGraphState extends State<FocusedGraph> {
  double? _start;
  double? _end;
  List<TelemetrySeries>? _detail;
  int _token = 0;
  bool _loading = false;

  bool get _distance =>
      widget.metric != 'lap_time' && widget.metric != 'top_speed';

  @override
  void didUpdateWidget(covariant FocusedGraph oldWidget) {
    super.didUpdateWidget(oldWidget);
    final seriesChanged =
        oldWidget.metric != widget.metric || oldWidget.series != widget.series;
    final cornerChanged = widget.cornerToken != oldWidget.cornerToken;
    if (seriesChanged || cornerChanged) {
      _detail = null;
      _loading = widget.cornerStart != null;
      if (widget.cornerStart != null && widget.cornerEnd != null) {
        _start = widget.cornerStart;
        _end = widget.cornerEnd;
        final start = widget.cornerStart!;
        final end = widget.cornerEnd!;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _start == start && _end == end) {
            _loadDetail(start, end);
          }
        });
      } else {
        _start = null;
        _end = null;
      }
    }
  }

  (double, double)? get _bounds {
    double? minX;
    double? maxX;
    for (final s in widget.series) {
      for (final p in s.points) {
        minX = minX == null || p.x < minX ? p.x : minX;
        maxX = maxX == null || p.x > maxX ? p.x : maxX;
      }
    }
    if (minX == null || maxX == null || maxX <= minX) return null;
    return (minX, maxX);
  }

  List<TelemetrySeries> _clip(double start, double end) {
    return [
      for (final s in widget.series)
        TelemetrySeries(
          label: s.label,
          color: s.color,
          points: s.points.where((p) => p.x >= start && p.x <= end).toList(),
        ),
    ];
  }

  Future<void> _loadDetail(double start, double end) async {
    if (widget.requests.isEmpty) return;
    final token = ++_token;
    setState(() => _loading = true);
    try {
      final repo = TelemetryRepository();
      final loaded = <TelemetrySeries>[];
      for (final request in widget.requests) {
        final points = await repo.getWindowPoints(
          year: request.year,
          round: request.round,
          session: request.session,
          driver: request.driver,
          metric: request.metric,
          lapNumber: request.lapNumber,
          start: start,
          end: end,
        );
        loaded.add(TelemetrySeries(
          label: request.driver,
          color: request.color,
          points: points,
        ));
      }
      if (!mounted || token != _token) return;
      setState(() {
        _detail = loaded;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || token != _token) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bounds = _bounds;
    final active = _start != null && _end != null;
    final shown = active
        ? (_detail ?? _clip(_start!, _end!))
        : widget.series;
    final usable = shown.any((s) => s.points.length >= 2) ? shown : widget.series;
    final rangeLabel = active ? _rangeLabel(_start!, _end!) : 'Full lap';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (bounds != null) _controls(bounds),
        const SizedBox(height: 8),
        TelemetryReadout(
          series: usable,
          metric: widget.metric,
          unit: widget.metricUnit,
        ),
        const SizedBox(height: 10),
        Stack(
          children: [
            TelemetryChart(
              series: usable,
              metric: widget.metric,
              metricUnit: widget.metricUnit,
              height: active ? 300 : 280,
              scrollable: !active,
              turns: widget.turns,
            ),
            if (_loading)
              const Positioned(
                right: 10,
                top: 8,
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: AppColors.primary,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(
              active ? Icons.straighten : Icons.touch_app_outlined,
              size: 12,
              color: AppColors.textMuted,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                active ? rangeLabel : 'TAP THE LINE TO READ A POINT',
                style: GoogleFonts.barlow(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: AppColors.textMuted,
                ),
              ),
            ),
            _ExportButton(
              onPressed: () => exportTelemetryPng(
                context: context,
                title: widget.exportTitle,
                subtitle: '${widget.exportSubtitle} · $rangeLabel',
                series: usable,
                metric: widget.metric,
                metricUnit: widget.metricUnit,
                turns: widget.turns,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _controls((double, double) bounds) {
    final start = (_start ?? bounds.$1).clamp(bounds.$1, bounds.$2);
    final end = (_end ?? bounds.$2).clamp(start, bounds.$2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _distance ? 'LAP WINDOW' : 'LAPS',
          style: GoogleFonts.barlow(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
            color: AppColors.textSecondary,
          ),
        ),
        RangeSlider(
          values: RangeValues(start, end),
          min: bounds.$1,
          max: bounds.$2,
          activeColor: AppColors.primary,
          inactiveColor: AppColors.cardBorder,
          onChanged: (values) {
            setState(() {
              _start = values.start;
              _end = values.end;
              _detail = null;
            });
          },
          onChangeEnd: (values) {
            final span = bounds.$2 - bounds.$1;
            if (values.end - values.start >= span * 0.98) {
              setState(() {
                _start = null;
                _end = null;
                _detail = null;
                _loading = false;
              });
              return;
            }
            _loadDetail(values.start, values.end);
          },
        ),
      ],
    );
  }

  String _rangeLabel(double start, double end) {
    if (!_distance) {
      return 'Laps ${start.round()}–${end.round()}';
    }
    String one(double v) {
      if (v >= 1000) return '${(v / 1000).toStringAsFixed(2)} km';
      return '${v.round()} m';
    }
    return '${one(start)} – ${one(end)}';
  }
}

class _ExportButton extends StatelessWidget {
  final VoidCallback onPressed;
  const _ExportButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.primaryBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.ios_share, size: 14, color: AppColors.primary),
            const SizedBox(width: 6),
            Text(
              'EXPORT PNG',
              style: GoogleFonts.barlow(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
