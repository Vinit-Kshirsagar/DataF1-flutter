import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/constants/app_colors.dart';
import 'telemetry_chart.dart';

class SeriesStats {
  final String label;
  final Color color;
  final double min;
  final double avg;
  final double max;

  const SeriesStats({
    required this.label,
    required this.color,
    required this.min,
    required this.avg,
    required this.max,
  });
}

List<SeriesStats> statsFor(List<TelemetrySeries> series) {
  final out = <SeriesStats>[];
  for (final s in series) {
    if (s.points.isEmpty) continue;
    var minV = s.points.first.y;
    var maxV = s.points.first.y;
    var sum = 0.0;
    for (final p in s.points) {
      if (p.y < minV) minV = p.y;
      if (p.y > maxV) maxV = p.y;
      sum += p.y;
    }
    out.add(SeriesStats(
      label: s.label,
      color: s.color,
      min: minV,
      avg: sum / s.points.length,
      max: maxV,
    ));
  }
  return out;
}

String formatTelemetryValue(String metric, double value) {
  if (metric == 'lap_time') {
    final mins = value ~/ 60;
    final secs = value % 60;
    if (mins > 0) return '$mins:${secs.toStringAsFixed(3).padLeft(6, '0')}';
    return secs.toStringAsFixed(3);
  }
  return value.toStringAsFixed(metric == 'top_speed' || metric == 'speed' ? 1 : 1);
}

class TelemetryReadout extends StatelessWidget {
  final List<TelemetrySeries> series;
  final String metric;
  final String unit;

  const TelemetryReadout({
    super.key,
    required this.series,
    required this.metric,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    final rows = statsFor(series);
    if (rows.isEmpty) return const SizedBox.shrink();
    final lowLabel = metric == 'lap_time' ? 'FAST' : 'LOW';
    final highLabel = metric == 'lap_time' ? 'SLOW' : 'PEAK';

    return Row(
      children: [
        for (final row in rows)
          Expanded(
            child: Container(
              margin: EdgeInsets.only(right: row == rows.last ? 0 : 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: row.color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          row.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.barlow(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _pair(highLabel, formatTelemetryValue(metric, row.max)),
                  _pair('AVG', formatTelemetryValue(metric, row.avg)),
                  _pair(lowLabel, formatTelemetryValue(metric, row.min)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _pair(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Text(
              label,
              style: GoogleFonts.barlow(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AppColors.textMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              '$value $unit',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.barlow(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
