class CaptureLocation {
  const CaptureLocation({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    this.isEstimate = false,
  });

  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final bool isEstimate;

  static CaptureLocation? fromValues(
    Object? lat,
    Object? lng,
    Object? accuracy, {
    bool isEstimate = false,
  }) {
    if (lat is! num ||
        lng is! num ||
        accuracy is! num ||
        !lat.isFinite ||
        lat.abs() > 90 ||
        !lng.isFinite ||
        lng.abs() > 180 ||
        !accuracy.isFinite ||
        accuracy < 0) {
      return null;
    }
    return CaptureLocation(
      latitude: lat.toDouble(),
      longitude: lng.toDouble(),
      accuracyMeters: accuracy.toDouble(),
      isEstimate: isEstimate,
    );
  }
}
