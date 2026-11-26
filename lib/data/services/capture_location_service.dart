import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/capture_location.dart';

class CaptureLocationService {
  static const _channel = MethodChannel('kahoy_scan/capture_location');

  Future<void> prepare() => _send('prepare');

  Future<void> cancel() => _send('cancel');

  Future<void> _send(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    try {
      switch (defaultTargetPlatform) {
        case TargetPlatform.android:
          return (await Permission.locationWhenInUse.request()).isGranted;
        case TargetPlatform.iOS:
          return await _channel.invokeMethod<bool>('requestPermission') ??
              false;
        default:
          return false;
      }
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<CaptureLocation?> read({bool atShutter = false}) async {
    try {
      final fix = await _channel
          .invokeMapMethod<String, Object>('read', {'atShutter': atShutter})
          .timeout(Duration(seconds: atShutter ? 14 : 62));
      if (fix == null) return null;
      final isEstimate = fix['isEstimate'] == true;
      if (atShutter && isEstimate) return null;
      return CaptureLocation.fromValues(
        fix['latitude'],
        fix['longitude'],
        fix['accuracyMeters'],
        isEstimate: isEstimate,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    } on TimeoutException {
      return null;
    }
  }
}
