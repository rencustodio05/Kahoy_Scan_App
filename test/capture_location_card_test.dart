import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kahoy_scan/data/models/capture_location.dart';
import 'package:kahoy_scan/widgets/capture_location_card.dart';

void main() {
  testWidgets('shows saved coordinates and estimated accuracy', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CaptureLocationCard(
            location: CaptureLocation(
              latitude: 14.599512,
              longitude: 120.984222,
              accuracyMeters: 8.2,
            ),
          ),
        ),
      ),
    );

    expect(
      find.text('Latitude 14.599512\nLongitude 120.984222'),
      findsOneWidget,
    );
    expect(find.text('Phone location'), findsOneWidget);
    expect(find.text('Estimated accuracy ±9 m'), findsOneWidget);
  });

  testWidgets('shows a fallback when a photo has no location', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CaptureLocationCard(location: null)),
      ),
    );

    expect(
      find.text('No phone location was recorded for this scan.'),
      findsOneWidget,
    );
    expect(find.byType(SelectableText), findsNothing);
  });
}
