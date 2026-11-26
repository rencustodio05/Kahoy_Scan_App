import 'dart:async';

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:kahoy_scan/data/models/capture_location.dart';
import 'package:kahoy_scan/data/models/scan_history.dart';
import 'package:kahoy_scan/data/services/capture_location_service.dart';
import 'package:kahoy_scan/data/services/classification_result.dart';
import 'package:kahoy_scan/data/services/image_capture_service.dart';
import 'package:kahoy_scan/data/store/kahoy_store.dart';
import 'package:kahoy_scan/features/scan/analyzing_screen.dart';
import 'package:kahoy_scan/features/scan/capture_screen.dart';
import 'package:kahoy_scan/features/scan/low_confidence_screen.dart';
import 'package:kahoy_scan/features/scan/result_screen.dart';

const _asset = 'assets/images/capture_viewfinder.png';
const _channel = MethodChannel('kahoy_scan/capture_location');
const _latitude = 14.599512;
const _longitude = 120.984222;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Scan Again returns to the existing camera route', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigator, home: const Scaffold()),
    );
    navigator.currentState!.push<void>(CaptureScreen.route());
    await tester.pumpAndSettle();
    final captureState = tester.state(find.byType(CaptureScreen));

    navigator.currentState!.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(
          image: const AssetImage(_asset),
          result: const ClassificationResult(
            commonName: 'Narra',
            scientificName: 'Pterocarpus indicus',
            confidence: .85,
            others: [],
            note: '',
          ),
          scan: ScanHistory(
            id: 'scan-again',
            imagePath: '',
            confidenceScore: .85,
            timestamp: DateTime(2026, 3, 8),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Scan Again'));
    await tester.tap(find.text('Scan Again'));
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(CaptureScreen)), same(captureState));
  });

  test('device location estimates are available only for the map', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      _channel,
      (_) async => {
        'latitude': _latitude,
        'longitude': _longitude,
        'accuracyMeters': 40.0,
        'isEstimate': true,
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));

    final service = CaptureLocationService();
    expect((await service.read())?.isEstimate, isTrue);
    expect(await service.read(atShutter: true), isNull);
  });

  test('shutter captures the photo while the GPS request is pending', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final fix = Completer<Map<String, double>>();
    final shutterPressed = Completer<void>();
    final calls = <String>[];
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call.method);
      if (call.method == 'requestPermission') return true;
      expect(call.arguments, {'atShutter': true});
      return fix.future;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(_channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    final bytes = (await rootBundle.load(_asset)).buffer.asUint8List();
    final pendingPhoto = ImageCaptureService().captureAtShutter(() async {
      shutterPressed.complete();
      return XFile.fromData(bytes, name: 'bark.png');
    });

    await shutterPressed.future;
    expect(calls, ['requestPermission', 'read']);
    fix.complete({
      'latitude': _latitude,
      'longitude': _longitude,
      'accuracyMeters': 8.2,
    });

    final photo = await pendingPhoto;
    expect(photo.capturedAt, isNotNull);
    expect(photo.location?.latitude, _latitude);
    expect(photo.location?.longitude, _longitude);
  });

  for (final confidence in [0.69, 0.70]) {
    testWidgets('scan saves captured GPS at $confidence confidence', (
      tester,
    ) async {
      final capturedAt = DateTime(2026, 3, 8, 9, 15);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call.method);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));

      await tester.pumpWidget(
        MaterialApp(
          home: AnalyzingScreen(
            image: const AssetImage(_asset),
            photoBytes: Uint8List(0),
            capturedAt: capturedAt,
            location: const CaptureLocation(
              latitude: _latitude,
              longitude: _longitude,
              accuracyMeters: 8.2,
            ),
            classify: (_) async => ClassificationResult(
              commonName: 'Narra',
              scientificName: 'Pterocarpus indicus',
              confidence: confidence,
              others: const [],
              note: '',
            ),
            savePhoto: (_) async => '',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(calls, isEmpty);
      expect(
        find.byType(confidence < .7 ? LowConfidenceScreen : ResultScreen),
        findsOneWidget,
      );
      expect(find.text('Phone location'), findsOneWidget);
      expect(find.text('View on Map'), findsOneWidget);
      final savedScan = KahoyStore.instance.scans.singleWhere(
        (scan) => scan.confidenceScore == confidence,
      );
      expect(savedScan.timestamp, capturedAt);
      expect(savedScan.location?.latitude, _latitude);
      expect(savedScan.location?.longitude, _longitude);
    });
  }
}
