import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dataf1/app.dart';
import 'package:dataf1/features/telemetry/data/telemetry_models.dart';
import 'package:dataf1/features/telemetry/view/widgets/telemetry_chart.dart';

void main() {
  testWidgets('App launches', (WidgetTester tester) async {
    await tester.pumpWidget(const DataF1App());
    expect(find.byType(DataF1App), findsOneWidget);
  });

  testWidgets('TelemetryChart renders single and comparison series without errors',
      (WidgetTester tester) async {
    final pts1 = List.generate(
      100,
      (i) => DataPoint(x: i * 50.0, y: (i % 10) * 10.0),
    );
    final pts2 = List.generate(
      100,
      (i) => DataPoint(x: i * 50.0, y: ((i + 3) % 10) * 10.0),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TelemetryChart(
            series: [
              TelemetrySeries(label: 'VER', color: Colors.blue, points: pts1),
              TelemetrySeries(label: 'NOR', color: Colors.orange, points: pts2),
            ],
            metric: 'throttle',
            metricUnit: '%',
          ),
        ),
      ),
    );

    expect(find.byType(TelemetryChart), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });
}
