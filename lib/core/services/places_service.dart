import 'dart:async';
import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../models/study_place.dart';
import '../utils/haversine.dart';

enum LocationStatus {
  granted,
  denied,
  permanentlyDenied,
  serviceDisabled,
  timeout,
  unavailable,
}

class LocationResult {
  const LocationResult({
    required this.status,
    this.position,
    this.message,
  });

  final LocationStatus status;
  final Position? position;
  final String? message;

  bool get isOk => status == LocationStatus.granted && position != null;
}

class PlacesException implements Exception {
  const PlacesException(this.message, {this.isQuotaOrNetwork = false});
  final String message;
  final bool isQuotaOrNetwork;

  @override
  String toString() => message;
}

/// Service for location retrieval and Google Places API (New) discovery.
class PlacesService {
  PlacesService({http.Client? client, String? apiKey})
      : _client = client ?? http.Client(),
        _apiKey = apiKey ??
            const String.fromEnvironment('PLACES_API_KEY', defaultValue: '');

  final http.Client _client;
  final String _apiKey;

  bool get hasApiKey => _apiKey.trim().isNotEmpty;

  Future<LocationResult> getCurrentLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const LocationResult(
          status: LocationStatus.serviceDisabled,
          message: 'Location services (GPS) are disabled. Please enable GPS.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return const LocationResult(
          status: LocationStatus.denied,
          message: 'Location permission was denied.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        return const LocationResult(
          status: LocationStatus.permanentlyDenied,
          message:
              'Location permission is permanently denied. Open app settings to grant it.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
      return LocationResult(status: LocationStatus.granted, position: position);
    } on TimeoutException {
      return const LocationResult(
        status: LocationStatus.timeout,
        message: 'Location request timed out. Please try again.',
      );
    } catch (e) {
      return LocationResult(
        status: LocationStatus.unavailable,
        message: 'Unable to determine location: $e',
      );
    }
  }

  /// Searches nearby study places using Google Places API (New).
  Future<List<StudyPlace>> searchNearby({
    required double latitude,
    required double longitude,
    PlaceCategory category = PlaceCategory.all,
    String keyword = '',
    double radiusMeters = 3000,
  }) async {
    if (!hasApiKey) {
      throw const PlacesException(
        'Google Places API key is not configured (--dart-define=PLACES_API_KEY=...).',
      );
    }

    final trimmed = keyword.trim();
    if (trimmed.isNotEmpty) {
      return _searchText(
        query: '$trimmed ${_categoryQuerySuffix(category)}'.trim(),
        latitude: latitude,
        longitude: longitude,
        category: category,
        radiusMeters: radiusMeters,
      );
    }

    final includedTypes = switch (category) {
      PlaceCategory.libraries => ['library'],
      PlaceCategory.studyCentres => ['university', 'school', 'community_center'],
      PlaceCategory.cafes => ['cafe', 'coffee_shop'],
      PlaceCategory.all => ['library', 'cafe', 'university'],
    };

    final uri = Uri.parse(
      'https://places.googleapis.com/v1/places:searchNearby',
    );
    final body = jsonEncode({
      'includedTypes': includedTypes,
      'maxResultCount': 20,
      'locationRestriction': {
        'circle': {
          'center': {'latitude': latitude, 'longitude': longitude},
          'radius': radiusMeters,
        },
      },
    });

    final response = await _postPlaces(uri, body);
    return _parseAndSortPlaces(
      response,
      userLat: latitude,
      userLon: longitude,
      fallbackCategory: category,
    );
  }

  Future<List<StudyPlace>> _searchText({
    required String query,
    required double latitude,
    required double longitude,
    required PlaceCategory category,
    required double radiusMeters,
  }) async {
    final uri = Uri.parse(
      'https://places.googleapis.com/v1/places:searchText',
    );
    final body = jsonEncode({
      'textQuery': query,
      'maxResultCount': 20,
      'locationBias': {
        'circle': {
          'center': {'latitude': latitude, 'longitude': longitude},
          'radius': radiusMeters,
        },
      },
    });

    final response = await _postPlaces(uri, body);
    return _parseAndSortPlaces(
      response,
      userLat: latitude,
      userLon: longitude,
      fallbackCategory: category,
    );
  }

  Future<Map<String, dynamic>> _postPlaces(Uri uri, String body) async {
    try {
      final res = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'X-Goog-Api-Key': _apiKey,
              'X-Goog-FieldMask':
                  'places.id,places.displayName,places.formattedAddress,places.location,places.rating,places.currentOpeningHours.openNow,places.types',
            },
            body: body,
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 429) {
        throw const PlacesException(
          'Places API quota exceeded. Please try again later.',
          isQuotaOrNetwork: true,
        );
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw PlacesException(
          'Places API error (${res.statusCode}).',
          isQuotaOrNetwork: true,
        );
      }
      return jsonDecode(res.body) as Map<String, dynamic>;
    } on PlacesException {
      rethrow;
    } catch (e) {
      throw PlacesException(
        'Network error while fetching places: $e',
        isQuotaOrNetwork: true,
      );
    }
  }

  List<StudyPlace> _parseAndSortPlaces(
    Map<String, dynamic> data, {
    required double userLat,
    required double userLon,
    required PlaceCategory fallbackCategory,
  }) {
    final rawPlaces = data['places'] as List<dynamic>? ?? const [];
    final places = <StudyPlace>[];

    for (final item in rawPlaces) {
      if (item is! Map<String, dynamic>) continue;
      final id = item['id'] as String? ?? '';
      final displayName =
          (item['displayName'] as Map<String, dynamic>?)?['text'] as String? ??
              '';
      final address = item['formattedAddress'] as String? ?? '';
      final loc = item['location'] as Map<String, dynamic>?;
      final lat = (loc?['latitude'] as num?)?.toDouble();
      final lon = (loc?['longitude'] as num?)?.toDouble();
      if (id.isEmpty || displayName.isEmpty || lat == null || lon == null) {
        continue;
      }

      final rating = (item['rating'] as num?)?.toDouble();
      final openNow = (item['currentOpeningHours']
          as Map<String, dynamic>?)?['openNow'] as bool?;
      final types = (item['types'] as List<dynamic>?)?.cast<String>() ?? const [];

      final distanceKm = Haversine.distanceKm(
        lat1: userLat,
        lon1: userLon,
        lat2: lat,
        lon2: lon,
      );

      places.add(
        StudyPlace(
          placeId: id,
          name: displayName,
          address: address,
          category: _inferCategory(types, fallbackCategory),
          latitude: lat,
          longitude: lon,
          rating: rating,
          openNow: openNow,
          distanceKm: distanceKm,
        ),
      );
    }

    places.sort(
      (a, b) => (a.distanceKm ?? double.infinity)
          .compareTo(b.distanceKm ?? double.infinity),
    );
    return places;
  }

  PlaceCategory _inferCategory(
    List<String> types,
    PlaceCategory fallback,
  ) {
    if (types.contains('library')) return PlaceCategory.libraries;
    if (types.contains('cafe') || types.contains('coffee_shop')) {
      return PlaceCategory.cafes;
    }
    if (types.contains('university') ||
        types.contains('school') ||
        types.contains('community_center')) {
      return PlaceCategory.studyCentres;
    }
    return fallback == PlaceCategory.all
        ? PlaceCategory.studyCentres
        : fallback;
  }

  String _categoryQuerySuffix(PlaceCategory category) {
    return switch (category) {
      PlaceCategory.all => 'study',
      PlaceCategory.libraries => 'library',
      PlaceCategory.studyCentres => 'study centre',
      PlaceCategory.cafes => 'cafe',
    };
  }
}
