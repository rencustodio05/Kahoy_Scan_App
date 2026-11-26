import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kahoy_scan/data/models/capture_location.dart';
import 'package:kahoy_scan/data/models/scan_history.dart';
import 'package:kahoy_scan/data/store/kahoy_store.dart';
import 'package:kahoy_scan/features/map/scan_map_screen.dart';

void main() {
  testWidgets(
    'saved scans from different cities appear on the map and offline list',
    (tester) async {
      final date = DateTime(2026, 3, 8, 9, 15);
      const fix = CaptureLocation(
        latitude: 7.066233,
        longitude: 125.609442,
        accuracyMeters: 8.2,
      );
      for (final (id, confidence, location) in [
        ('first', 0.92, fix),
        ('second', 0.85, fix),
        ('unlocated', 0.75, null),
        (
          'manila',
          0.78,
          const CaptureLocation(
            latitude: 14.599512,
            longitude: 120.984222,
            accuracyMeters: 9,
          ),
        ),
      ]) {
        await KahoyStore.instance.addScan(
          ScanHistory(
            id: id,
            imagePath: '',
            confidenceScore: confidence,
            timestamp: date,
            location: location,
          ),
        );
      }

      await tester.pumpWidget(
        MaterialApp(
          home: ScanMapScreen(
            initialScanId: 'first',
            tileProvider: _EmptyTiles(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('3 saved locations'), findsOneWidget);
      expect(find.text('Locations'), findsOneWidget);
      final markers = tester
          .widget<MarkerLayer>(find.byType(MarkerLayer))
          .markers;
      expect(
        markers.map((marker) => marker.key),
        unorderedEquals([
          const ValueKey('first'),
          const ValueKey('second'),
          const ValueKey('manila'),
        ]),
      );

      await tester.tap(find.byTooltip('2 scans here').last);
      await tester.pumpAndSettle();
      expect(find.text('92% confidence'), findsOneWidget);
      expect(find.text('85% confidence'), findsOneWidget);
      expect(find.text('Estimated accuracy ±9 m'), findsNWidgets(2));

      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saved locations'));
      await tester.pumpAndSettle();

      expect(find.text('7.066233, 125.609442'), findsNWidgets(2));
      expect(find.text('14.599512, 120.984222'), findsOneWidget);
      expect(find.text('75% confidence'), findsNothing);
    },
  );
}

class _EmptyTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(TileProvider.transparentImage);
}
