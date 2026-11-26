import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kahoy_scan/data/models/capture_location.dart';
import 'package:kahoy_scan/data/models/scan_history.dart';
import 'package:kahoy_scan/data/store/kahoy_store.dart';
import 'package:kahoy_scan/main.dart';

void main() {
  testWidgets(
    'Collection bookmarks follow scans through History and deletion',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 720);
      tester.platformDispatcher.textScaleFactorTestValue = 1.2;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final store = KahoyStore.instance;
      const photo = 'assets/images/bark_narra.png';
      final older = ScanHistory(
        id: 'older',
        imagePath: photo,
        confidenceScore: .91,
        timestamp: DateTime(2026, 3, 8, 9, 15),
      );
      final recent = ScanHistory(
        id: 'recent',
        imagePath: photo,
        confidenceScore: .83,
        timestamp: DateTime(2026, 3, 9, 14, 30),
        location: const CaptureLocation(
          latitude: 7.066233,
          longitude: 125.609442,
          accuracyMeters: 10,
        ),
      );
      await store.addScan(older);
      await store.addScan(recent);
      expect(store.collectionScans, isEmpty);
      await tester.pumpWidget(const KahoyScanApp());
      await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Collection'), 180);
      await tester.tap(find.text('Collection'));
      await tester.pumpAndSettle();
      expect(find.text('No saved scans yet'), findsOneWidget);
      await tester.tap(find.text('Browse Scan History'));
      await tester.pumpAndSettle();
      expect(find.text('Scan History'), findsOneWidget);
      expect(find.byTooltip('Save to Collection'), findsNWidgets(2));

      await tester.tap(find.byTooltip('Save to Collection').first);
      await tester.pumpAndSettle();
      expect(find.text('Saved to Collection'), findsOneWidget);
      expect(store.isInCollection('recent'), isTrue);
      final saved = await Future.wait([
        store.setCollectionSaved('older', saved: true),
        store.setCollectionSaved('older', saved: true),
      ]);
      expect(saved, [true, false]);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Remove from Collection'), findsNWidgets(2));

      await tester.tap(find.byTooltip('Open Collection'));
      await tester.pumpAndSettle();
      expect(find.text('2 saved scans'), findsOneWidget);
      expect(find.text('GPS 7.066233, 125.609442'), findsOneWidget);
      expect(find.text('Mar 9, 2026 · 2:30 PM'), findsOneWidget);
      final first = find.text('83% confidence');
      final second = find.text('91% confidence');
      expect(
        tester.getTopLeft(first).dy,
        lessThan(tester.getTopLeft(second).dy),
      );

      await tester.tap(find.byTooltip('Sort saved scans'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Oldest'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(first).dy,
        greaterThan(tester.getTopLeft(second).dy),
      );
      await tester.enterText(find.byType(TextField), 'absent species');
      await tester.pumpAndSettle();
      expect(find.text('0 of 2 saved scans'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Remove from Collection').first);
      await tester.pumpAndSettle();
      expect(find.text('1 saved scan'), findsOneWidget);
      expect(store.scans, hasLength(2));
      expect(store.isInCollection('older'), isFalse);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Clear history'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(store.scans, isEmpty);
      expect(store.collectionScans.single, same(recent));

      await tester.tap(find.byTooltip('Open Collection'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('83% confidence'));
      await tester.pumpAndSettle();
      expect(find.text('Scan Detail'), findsOneWidget);
      expect(find.byTooltip('Remove from Collection'), findsOneWidget);
      expect(find.text('Phone location'), findsOneWidget);
    },
  );
}
