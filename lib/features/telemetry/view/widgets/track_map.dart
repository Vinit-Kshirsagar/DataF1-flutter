import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/constants/app_colors.dart';
import '../../data/track_repository.dart';

class TrackMap extends StatelessWidget {
  final TrackMapData track;
  final int? selectedIndex;
  final ValueChanged<int> onCornerSelected;

  const TrackMap({
    super.key,
    required this.track,
    required this.selectedIndex,
    required this.onCornerSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 260,
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Text(
              'SELECT A TURN',
              style: GoogleFonts.barlow(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.4,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) {
                    final index = _hitCorner(
                      details.localPosition,
                      constraints.biggest,
                    );
                    if (index != null) onCornerSelected(index);
                  },
                  child: CustomPaint(
                    size: Size(constraints.maxWidth, constraints.maxHeight),
                    painter: _TrackPainter(
                      track: track,
                      selectedIndex: selectedIndex,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  int? _hitCorner(Offset local, Size size) {
    final frame = _TrackFrame.from(track, size);
    var best = 36.0;
    int? hit;
    for (var i = 0; i < track.corners.length; i++) {
      final p = frame.map(track.corners[i].x, track.corners[i].y);
      final d = (p - local).distance;
      if (d < best) {
        best = d;
        hit = i;
      }
    }
    return hit;
  }
}

class _TrackFrame {
  final double minX;
  final double minY;
  final double spanX;
  final double spanY;
  final Size size;

  _TrackFrame({
    required this.minX,
    required this.minY,
    required this.spanX,
    required this.spanY,
    required this.size,
  });

  factory _TrackFrame.from(TrackMapData track, Size size) {
    final pts = [
      ...track.outline.map((p) => Offset(p.x, p.y)),
      ...track.corners.map((c) => Offset(c.x, c.y)),
    ];
    if (pts.isEmpty) {
      return _TrackFrame(minX: 0, minY: 0, spanX: 1, spanY: 1, size: size);
    }
    var minX = pts.first.dx;
    var maxX = pts.first.dx;
    var minY = pts.first.dy;
    var maxY = pts.first.dy;
    for (final p in pts) {
      minX = math.min(minX, p.dx);
      maxX = math.max(maxX, p.dx);
      minY = math.min(minY, p.dy);
      maxY = math.max(maxY, p.dy);
    }
    return _TrackFrame(
      minX: minX,
      minY: minY,
      spanX: math.max(1, maxX - minX),
      spanY: math.max(1, maxY - minY),
      size: size,
    );
  }

  Offset map(double x, double y) {
    const pad = 22.0;
    final w = math.max(1.0, size.width - pad * 2);
    final h = math.max(1.0, size.height - pad * 2);
    final sx = w / spanX;
    final sy = h / spanY;
    final scale = math.min(sx, sy);
    final drawnW = spanX * scale;
    final drawnH = spanY * scale;
    final ox = pad + (w - drawnW) / 2;
    final oy = pad + (h - drawnH) / 2;
    return Offset(ox + (x - minX) * scale, oy + (spanY - (y - minY)) * scale);
  }
}

class _TrackPainter extends CustomPainter {
  final TrackMapData track;
  final int? selectedIndex;

  _TrackPainter({required this.track, required this.selectedIndex});

  @override
  void paint(Canvas canvas, Size size) {
    final frame = _TrackFrame.from(track, size);
    if (track.outline.length >= 2) {
      final path = Path();
      final mapped = [
        for (final p in track.outline) frame.map(p.x, p.y),
      ];
      path.moveTo(mapped.first.dx, mapped.first.dy);
      for (final o in mapped.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      if ((mapped.first - mapped.last).distance < 18) path.close();

      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF2C2C2C)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFFC8C8C8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );

      // Start/finish.
      final start = mapped.first;
      canvas.drawLine(
        start + const Offset(-6, -7),
        start + const Offset(6, 7),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }

    final screenPts = [
      for (final c in track.corners) frame.map(c.x, c.y),
    ];
    var cx = 0.0;
    var cy = 0.0;
    if (screenPts.isNotEmpty) {
      for (final p in screenPts) {
        cx += p.dx;
        cy += p.dy;
      }
      cx /= screenPts.length;
      cy /= screenPts.length;
    }

    for (var i = 0; i < track.corners.length; i++) {
      final corner = track.corners[i];
      final o = screenPts[i];
      final selected = i == selectedIndex;
      var dx = o.dx - cx;
      var dy = o.dy - cy;
      final len = math.sqrt(dx * dx + dy * dy);
      if (len > 1) {
        dx /= len;
        dy /= len;
      } else {
        dx = 0;
        dy = -1;
      }
      final labelAt = o + Offset(dx, dy) * (selected ? 18 : 14);

      canvas.drawCircle(o, selected ? 5.5 : 3.5, Paint()..color = Colors.white);
      canvas.drawCircle(
        o,
        selected ? 5.5 : 3.5,
        Paint()
          ..color = selected ? AppColors.primary : const Color(0xFF111111)
          ..style = PaintingStyle.stroke
          ..strokeWidth = selected ? 2 : 1,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: corner.label,
          style: TextStyle(
            color: selected ? Colors.white : const Color(0xFFEDEDED),
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      final box = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: labelAt,
          width: tp.width + 10,
          height: tp.height + 4,
        ),
        const Radius.circular(8),
      );
      canvas.drawRRect(
        box,
        Paint()..color = selected ? AppColors.primary : const Color(0xF0141414),
      );
      canvas.drawRRect(
        box,
        Paint()
          ..color = selected ? Colors.white : const Color(0xFF3A3A3A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      tp.paint(
        canvas,
        labelAt - Offset(tp.width / 2, tp.height / 2),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TrackPainter oldDelegate) =>
      oldDelegate.selectedIndex != selectedIndex || oldDelegate.track != track;
}
