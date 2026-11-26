import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/capture_location.dart';
import '../models/captured_photo.dart';
import 'capture_location_service.dart';

enum CapturePermission { camera, gallery }

class CaptureDeniedException implements Exception {
  const CaptureDeniedException(this.message);

  final String message;
}

class ImageCaptureService {
  ImageCaptureService({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;
  final _locationService = CaptureLocationService();
  Future<bool>? _pendingLocationPermission;
  int _locationSession = 0;

  Future<void> prepareLocation() async {
    final session = ++_locationSession;
    if (await _requestLocationPermission() && session == _locationSession) {
      await _locationService.prepare();
    }
  }

  Future<void> cancelLocation() {
    _locationSession++;
    return _locationService.cancel();
  }

  Future<bool> _requestLocationPermission() =>
      _pendingLocationPermission ??= _locationService
          .requestPermission()
          .whenComplete(() => _pendingLocationPermission = null);

  Future<CapturedPhoto?> takePhoto() async {
    await _ensurePermission(CapturePermission.camera);
    final canReadLocation = await _requestLocationPermission();
    final file = await _pick(ImageSource.camera, CapturePermission.camera);
    if (file == null) return null;
    final capturedAt = DateTime.now();
    final location = canReadLocation
        ? await _locationService.read(atShutter: true)
        : null;
    return _fromXFile(file, capturedAt: capturedAt, location: location);
  }

  Future<CapturedPhoto> captureAtShutter(
    Future<XFile> Function() takePicture,
  ) async {
    final canReadLocation = await _requestLocationPermission();
    final capturedAt = DateTime.now();
    final location = canReadLocation
        ? _locationService.read(atShutter: true)
        : null;
    try {
      final file = await takePicture();
      return await _fromXFile(
        file,
        capturedAt: capturedAt,
        location: await location,
      );
    } catch (_) {
      if (location != null) await _locationService.cancel();
      rethrow;
    }
  }

  Future<CapturedPhoto?> pickFromGallery() async {
    final file = await _pick(ImageSource.gallery, CapturePermission.gallery);
    return file == null ? null : _fromXFile(file);
  }

  Future<XFile?> _pick(ImageSource source, CapturePermission permission) async {
    try {
      return await _picker.pickImage(source: source, imageQuality: 95);
    } on PlatformException catch (error) {
      if (_isAccessDenied(error)) {
        throw CaptureDeniedException(_deniedMessage(permission));
      }
      rethrow;
    }
  }

  Future<void> _ensurePermission(CapturePermission permission) async {
    if (kIsWeb) return;
    // The iOS picker handles its own camera and photo library permissions.
    if (defaultTargetPlatform != TargetPlatform.android ||
        permission != CapturePermission.camera) {
      return;
    }

    final status = await Permission.camera.request();
    if (status.isGranted) return;
    throw CaptureDeniedException(_deniedMessage(permission));
  }

  bool _isAccessDenied(PlatformException error) {
    const deniedCodes = {
      'camera_access_denied',
      'photo_access_denied',
      'camera_access_restricted',
      'photo_access_restricted',
    };
    return deniedCodes.contains(error.code);
  }

  String _deniedMessage(CapturePermission permission) {
    return permission == CapturePermission.camera
        ? 'Camera permission is required to scan bark.'
        : 'Photo library permission is required to choose a bark image.';
  }

  Future<CapturedPhoto> _fromXFile(
    XFile file, {
    DateTime? capturedAt,
    CaptureLocation? location,
  }) async {
    final bytes = await file.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      return CapturedPhoto(
        bytes: bytes,
        fileName: file.name.isEmpty ? 'Bark_Scan.jpg' : file.name,
        byteSize: bytes.length,
        width: image.width,
        height: image.height,
        capturedAt: capturedAt,
        location: location,
      );
    } finally {
      image.dispose();
      codec.dispose();
    }
  }
}
