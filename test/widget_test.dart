import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kahoy_scan/main.dart';

void main() {
  testWidgets(
    'Home shows the scan and Locations shortcuts with empty history',
    (WidgetTester tester) async {
      await tester.pumpWidget(const KahoyScanApp());
      await tester.pumpAndSettle();

      expect(find.text('Kahoy Scan'), findsOneWidget);
      expect(find.text('Scan Bark'), findsOneWidget);
      expect(find.text('Species Catalog'), findsOneWidget);
      expect(find.text('Scan History'), findsOneWidget);
      expect(find.text('Locations'), findsNWidgets(2));
      expect(find.text('Collection'), findsOneWidget);
      expect(find.text('Recent Scans'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('No scans yet'), 160);
      expect(find.text('No scans yet'), findsOneWidget);
    },
  );

  testWidgets('Scan Bark opens the capture screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const KahoyScanApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Scan Bark'));
    await tester.pumpAndSettle();

    expect(find.text('Fill the frame with bark'), findsOneWidget);
    expect(find.textContaining('Use good lighting'), findsOneWidget);
  });

  testWidgets('switching tabs preserves the catalog search', (tester) async {
    await tester.pumpWidget(const KahoyScanApp());
    await tester.tap(find.text('Catalog'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Narra');
    await tester.pumpAndSettle();
    expect(find.text('No matching species'), findsOneWidget);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Scan History'), findsOneWidget);
    await tester.tap(find.text('Catalog'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'Narra',
    );
  });

  testWidgets('main navigation fits a narrow phone with enlarged text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 620);
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const KahoyScanApp());
    await tester.pumpAndSettle();

    final bar = find.byType(BottomAppBar);
    final camera = find.byTooltip('Open bark scanner');
    expect(bar, findsOneWidget);
    expect(tester.getCenter(camera).dx, closeTo(tester.getCenter(bar).dx, 1));
    expect(tester.getCenter(camera).dy, lessThan(tester.getCenter(bar).dy));
    await tester.tap(find.text('Catalog'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('No scans yet'), findsOneWidget);
    await tester.tap(camera);
    await tester.pumpAndSettle();
    expect(find.text('Fill the frame with bark'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
