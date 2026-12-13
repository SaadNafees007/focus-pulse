import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

import '../models/place_model.dart';
import '../utils/haversine.dart';

class PlacesApiException implements Exception {
  const PlacesApiException(this.message, {this.isNetwork = false});
  final String message;
  final bool isNetwork;

  @override
  String toString() => message;
}

class PlacesService {
  PlacesService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const String _googleApiKey =
      String.fromEnvironment('PLACES_API_KEY', defaultValue: '');

  Future<List<PlaceModel>> fetchNearbyPlaces({
    required double latitude,
    required double longitude,
    String category = 'All',
    double radiusMeters = 10000,
  }) async {
    if (_googleApiKey.trim().isNotEmpty) {
      return _fetchFromGooglePlaces(
        latitude: latitude,
        longitude: longitude,
        category: category,
        radiusMeters: radiusMeters,
      );
    }
    return _fetchFromOverpass(
      latitude: latitude,
      longitude: longitude,
      category: category,
      radiusMeters: radiusMeters.toInt(),
    );
  }

  Future<List<PlaceModel>> _fetchFromGooglePlaces({
    required double latitude,
    required double longitude,
    required String category,
    required double radiusMeters,
  }) async {
    final includedTypes = switch (category) {
      'Libraries' => ['library'],
      'Study Centres' => ['university', 'school', 'community_center'],
      'Cafés' => ['cafe', 'coffee_shop'],
      _ => ['library', 'cafe', 'university'],
    };

    try {
      final res = await _client
          .post(
            Uri.parse('https://places.googleapis.com/v1/places:searchNearby'),
            headers: {
              'Content-Type': 'application/json',
              'X-Goog-Api-Key': _googleApiKey,
              'X-Goog-FieldMask':
                  'places.id,places.displayName,places.formattedAddress,places.location,places.rating,places.currentOpeningHours.openNow,places.nationalPhoneNumber,places.websiteUri,places.types',
            },
            body: jsonEncode({
              'includedTypes': includedTypes,
              'maxResultCount': 20,
              'locationRestriction': {
                'circle': {
                  'center': {'latitude': latitude, 'longitude': longitude},
                  'radius': radiusMeters,
                },
              },
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 429) {
        throw const PlacesApiException(
          'Places API rate limit reached. Please try again shortly.',
        );
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw PlacesApiException('Places API error (${res.statusCode}).');
      }

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final raw = data['places'] as List<dynamic>? ?? const [];
      final list = <PlaceModel>[];

      for (final item in raw) {
        if (item is! Map<String, dynamic>) continue;
        final id = item['id'] as String? ?? '';
        final name = (item['displayName'] as Map<String, dynamic>?)?['text']
                as String? ??
            '';
        final loc = item['location'] as Map<String, dynamic>?;
        final lat = (loc?['latitude'] as num?)?.toDouble();
        final lon = (loc?['longitude'] as num?)?.toDouble();
        if (id.isEmpty || name.isEmpty || lat == null || lon == null) continue;

        final types =
            (item['types'] as List<dynamic>?)?.cast<String>() ?? const [];
        final dist = Haversine.distanceKm(
          lat1: latitude,
          lon1: longitude,
          lat2: lat,
          lon2: lon,
        );

        list.add(
          PlaceModel(
            placeId: id,
            name: name,
            address: item['formattedAddress'] as String? ?? '',
            category: _inferCategory(types, category),
            latitude: lat,
            longitude: lon,
            rating: (item['rating'] as num?)?.toDouble(),
            openNow: (item['currentOpeningHours']
                as Map<String, dynamic>?)?['openNow'] as bool?,
            phoneOrWebsite: (item['nationalPhoneNumber'] as String?) ??
                (item['websiteUri'] as String?),
            distanceKm: dist,
          ),
        );
      }

      list.sort(
        (a, b) => (a.distanceKm ?? double.infinity)
            .compareTo(b.distanceKm ?? double.infinity),
      );
      return list;
    } on TimeoutException {
      throw const PlacesApiException(
        'Network timeout while loading study places.',
        isNetwork: true,
      );
    } on PlacesApiException {
      rethrow;
    } catch (e) {
      throw PlacesApiException(
        'Network error while fetching places: $e',
        isNetwork: true,
      );
    }
  }

  Future<List<PlaceModel>> _fetchFromOverpass({
    required double latitude,
    required double longitude,
    required String category,
    required int radiusMeters,
  }) async {
    final amenityFilter = switch (category) {
      'Libraries' => '["amenity"="library"]',
      'Study Centres' => '["amenity"~"university|college|school|community_centre"]',
      'Cafés' => '["amenity"="cafe"]',
      _ => '["amenity"~"library|cafe|university|college"]',
    };

    final query = '''
[out:json][timeout:15];
(
  node$amenityFilter(around:$radiusMeters,$latitude,$longitude);
  way$amenityFilter(around:$radiusMeters,$latitude,$longitude);
);
out center 25;
''';

    try {
      final res = await _client
          .post(
            Uri.parse('https://overpass-api.de/api/interpreter'),
            body: {'data': query},
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 429) {
        throw const PlacesApiException(
          'Overpass API rate limit reached. Please try again shortly.',
        );
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw PlacesApiException('Places API error (${res.statusCode}).');
      }

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final elements = data['elements'] as List<dynamic>? ?? const [];
      final list = <PlaceModel>[];

      for (final el in elements) {
        if (el is! Map<String, dynamic>) continue;
        final tags = el['tags'] as Map<String, dynamic>? ?? const {};
        final name = tags['name'] as String? ?? '';
        if (name.isEmpty) continue;

        final center = el['center'] as Map<String, dynamic>?;
        final lat = (el['lat'] as num?)?.toDouble() ??
            (center?['lat'] as num?)?.toDouble();
        final lon = (el['lon'] as num?)?.toDouble() ??
            (center?['lon'] as num?)?.toDouble();
        if (lat == null || lon == null) continue;

        final amenity = tags['amenity'] as String? ?? '';
        final cat = switch (amenity) {
          'library' => 'Libraries',
          'cafe' => 'Cafés',
          _ => 'Study Centres',
        };

        final street = tags['addr:street'] as String? ?? '';
        final house = tags['addr:housenumber'] as String? ?? '';
        final city = tags['addr:city'] as String? ?? '';
        final addressParts = [
          if (house.isNotEmpty || street.isNotEmpty) '$house $street'.trim(),
          if (city.isNotEmpty) city,
        ];

        final dist = Haversine.distanceKm(
          lat1: latitude,
          lon1: longitude,
          lat2: lat,
          lon2: lon,
        );

        list.add(
          PlaceModel(
            placeId: 'osm_${el['id']}',
            name: name,
            address: addressParts.isEmpty
                ? 'Nearby $cat'
                : addressParts.join(', '),
            category: cat,
            latitude: lat,
            longitude: lon,
            phoneOrWebsite:
                (tags['phone'] as String?) ?? (tags['website'] as String?),
            distanceKm: dist,
          ),
        );
      }

      list.sort(
        (a, b) => (a.distanceKm ?? double.infinity)
            .compareTo(b.distanceKm ?? double.infinity),
      );
      return list;
    } on TimeoutException {
      throw const PlacesApiException(
        'Network timeout while loading study places.',
        isNetwork: true,
      );
    } on PlacesApiException {
      rethrow;
    } catch (e) {
      throw PlacesApiException(
        'Network error while fetching places: $e',
        isNetwork: true,
      );
    }
  }

  String _inferCategory(List<String> types, String fallback) {
    if (types.contains('library')) return 'Libraries';
    if (types.contains('cafe') || types.contains('coffee_shop')) return 'Cafés';
    if (types.contains('university') ||
        types.contains('school') ||
        types.contains('community_center')) {
      return 'Study Centres';
    }
    return fallback == 'All' ? 'Study Centres' : fallback;
  }
}
