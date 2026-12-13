import 'dart:math' as math;

/// Utility for calculating great-circle distances using the Haversine formula.
class Haversine {
  const Haversine._();

  /// Mean Earth radius in kilometers as specified in the SRS.
  static const double earthRadiusKm = 6371.0;

  /// Calculates the distance in kilometers between two coordinates.
  static double distanceKm({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);
    final rLat1 = _toRadians(lat1);
    final rLat2 = _toRadians(lat2);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rLat1) *
            math.cos(rLat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  /// Calculates the distance in meters between two coordinates.
  static double distanceMeters({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    return distanceKm(lat1: lat1, lon1: lon1, lat2: lat2, lon2: lon2) * 1000.0;
  }

  /// Formats a distance in kilometers for display (e.g. "350 m", "1.4 km").
  static String formatDistanceKm(double km) {
    if (km < 1.0) {
      final meters = (km * 1000).round();
      return '$meters m';
    }
    return '${km.toStringAsFixed(1)} km';
  }

  static double _toRadians(double degrees) => degrees * math.pi / 180.0;
}
