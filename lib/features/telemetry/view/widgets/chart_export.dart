import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/constants/app_colors.dart';
import 'telemetry_chart.dart';
import 'telemetry_readout.dart';

/// Renders the full lap into a PNG and opens the share sheet.
Future<void> exportTelemetryPng({
  required BuildContext context,
  required String title,
  required String subtitle,
  required List<TelemetrySeries> series,
  required String metric,
  required String metricUnit,
  List<TurnMark> turns = const [],
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;

  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null || !box.hasSize
      ? null
      : box.localToGlobal(Offset.zero) & box.size;

  messenger?.showSnackBar(
    const SnackBar(
      duration: Duration(seconds: 1),
      content: Text('Preparing image…'),
    ),
  );

  final key = GlobalKey();
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -2400,
      top: 0,
      child: RepaintBoundary(
        key: key,
        child: Material(
          color: AppColors.background,
          child: SizedBox(
            width: 440,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: 'DATA',
                          style: GoogleFonts.barlowCondensed(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            color: Colors.white,
                          ),
                        ),
                        TextSpan(
                          text: 'F1',
                          style: GoogleFonts.barlowCondensed(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    title,
                    style: GoogleFonts.barlowCondensed(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      fontStyle: FontStyle.italic,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: GoogleFonts.barlow(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TelemetryReadout(
                    series: series,
                    metric: metric,
                    unit: metricUnit,
                  ),
                  const SizedBox(height: 10),
                  TelemetryChart(
                    series: series,
                    metric: metric,
                    metricUnit: metricUnit,
                    height: 240,
                    scrollable: false,
                    turns: turns,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  overlay.insert(entry);
  try {
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await WidgetsBinding.instance.endOfFrame;
    final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) {
      throw StateError('Graph was not ready to export');
    }
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw StateError('Could not encode the image');

    final dir = await getTemporaryDirectory();
    final safe = title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    final file = File('${dir.path}/dataf1_$safe.png');
    await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);

    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'image/png', name: 'dataf1_$safe.png')],
      sharePositionOrigin: origin,
    );
  } catch (e) {
    messenger?.showSnackBar(
      const SnackBar(content: Text('Could not export the graph')),
    );
  } finally {
    entry.remove();
  }
}
