import 'package:flutter_test/flutter_test.dart';
import 'package:focusforge/core/utils/haversine.dart';

void main() {
  group('Haversine', () {
    test('returns 0 for identical coordinates', () {
      final d = Haversine.distanceKm(
        lat1: 37.7749,
        lon1: -122.4194,
        lat2: 37.7749,
        lon2: -122.4194,
      );
      expect(d, 0.0);
    });

    test('computes known distance between London and Paris (~343.5 km)', () {
      final d = Haversine.distanceKm(
        lat1: 51.5074,
        lon1: -0.1278,
        lat2: 48.8566,
        lon2: 2.3522,
      );
      expect(d, closeTo(343.5, 2.0));
    });

    test('formats meters under 1 km and kilometers at or above 1 km', () {
      expect(Haversine.formatDistanceKm(0.35), '350 m');
      expect(Haversine.formatDistanceKm(0.85), '850 m');
      expect(Haversine.formatDistanceKm(1.42), '1.4 km');
    });
  });
}
