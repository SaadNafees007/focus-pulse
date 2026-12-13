import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/providers/app_providers.dart';
import '../models/place_model.dart';
import '../models/review_model.dart';
import '../services/location_service.dart';
import '../services/places_service.dart';

class PlacesState {
  const PlacesState({
    this.loading = false,
    this.places = const [],
    this.selectedCategory = 'All',
    this.searchQuery = '',
    this.position,
    this.locationError,
    this.apiError,
  });

  final bool loading;
  final List<PlaceModel> places;
  final String selectedCategory;
  final String searchQuery;
  final Position? position;
  final LocationOutcome? locationError;
  final String? apiError;

  List<PlaceModel> get filteredPlaces {
    final q = searchQuery.trim().toLowerCase();
    return places.where((p) {
      final matchesCat =
          selectedCategory == 'All' || p.category == selectedCategory;
      final matchesQuery = q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.address.toLowerCase().contains(q);
      return matchesCat && matchesQuery;
    }).toList();
  }

  PlacesState copyWith({
    bool? loading,
    List<PlaceModel>? places,
    String? selectedCategory,
    String? searchQuery,
    Position? position,
    LocationOutcome? locationError,
    String? apiError,
    bool clearErrors = false,
  }) {
    return PlacesState(
      loading: loading ?? this.loading,
      places: places ?? this.places,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      searchQuery: searchQuery ?? this.searchQuery,
      position: position ?? this.position,
      locationError:
          clearErrors ? null : (locationError ?? this.locationError),
      apiError: clearErrors ? null : (apiError ?? this.apiError),
    );
  }
}

class PlacesNotifier extends StateNotifier<PlacesState> {
  PlacesNotifier(this._locationService, this._placesService)
      : super(const PlacesState());

  final LocationService _locationService;
  final PlacesService _placesService;

  Future<void> loadNearby({String? category}) async {
    final cat = category ?? state.selectedCategory;
    state = state.copyWith(
      loading: true,
      selectedCategory: cat,
      clearErrors: true,
    );

    final loc = await _locationService.getCurrentPosition();
    if (!loc.isSuccess) {
      state = state.copyWith(loading: false, locationError: loc);
      return;
    }

    try {
      final results = await _placesService.fetchNearbyPlaces(
        latitude: loc.position!.latitude,
        longitude: loc.position!.longitude,
        category: cat,
      );
      state = state.copyWith(
        loading: false,
        position: loc.position,
        places: results,
      );
    } on PlacesApiException catch (e) {
      state = state.copyWith(
        loading: false,
        position: loc.position,
        apiError: e.message,
      );
    } catch (e) {
      state = state.copyWith(
        loading: false,
        position: loc.position,
        apiError: 'Unexpected error: $e',
      );
    }
  }

  Future<void> loadWithCoordinates(
    double latitude,
    double longitude, {
    String? category,
  }) async {
    final cat = category ?? state.selectedCategory;
    state = state.copyWith(
      loading: true,
      selectedCategory: cat,
      clearErrors: true,
    );
    try {
      final results = await _placesService.fetchNearbyPlaces(
        latitude: latitude,
        longitude: longitude,
        category: cat,
      );
      state = state.copyWith(loading: false, places: results);
    } on PlacesApiException catch (e) {
      state = state.copyWith(loading: false, apiError: e.message);
    } catch (e) {
      state = state.copyWith(loading: false, apiError: 'Unexpected error: $e');
    }
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void resetFilters() {
    state = state.copyWith(selectedCategory: 'All', searchQuery: '');
    loadNearby(category: 'All');
  }
}

final locationServiceProvider = Provider((_) => LocationService());
final placesApiServiceProvider = Provider((_) => PlacesService());

final placesProvider =
    StateNotifierProvider<PlacesNotifier, PlacesState>((ref) {
  return PlacesNotifier(
    ref.read(locationServiceProvider),
    ref.read(placesApiServiceProvider),
  );
});

final favouritesListProvider = StreamProvider<List<PlaceModel>>((ref) {
  final uid = ref.watch(userProvider).uid;
  const cacheKey = 'fp_favs_offline_v1';
  if (uid.isEmpty) {
    return Stream.fromFuture(() async {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(cacheKey);
      if (raw == null || raw.isEmpty) return <PlaceModel>[];
      return (jsonDecode(raw) as List)
          .whereType<Map<String, dynamic>>()
          .map(PlaceModel.fromJson)
          .toList();
    }());
  }
  return FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .collection('favourites')
      .snapshots(includeMetadataChanges: true)
      .map((snap) {
    final list = snap.docs
        .map((d) => PlaceModel.fromJson({...d.data(), 'placeId': d.id}))
        .toList();
    SharedPreferences.getInstance().then((prefs) {
      prefs.setString(cacheKey, jsonEncode(list.map((e) => e.toJson()).toList()));
    });
    return list;
  });
});

class PlaceActions {
  const PlaceActions._();
  static const _uuid = Uuid();

  static Future<void> toggleFavourite({
    required String uid,
    required PlaceModel place,
    required bool isCurrentlyFavourite,
  }) async {
    if (uid.isEmpty) return;
    final ref = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('favourites')
        .doc(place.placeId);
    if (isCurrentlyFavourite) {
      await ref.delete();
    } else {
      await ref.set({
        ...place.toJson(),
        'savedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  static Future<void> submitReview({
    required String uid,
    required String userName,
    required String placeId,
    required String placeName,
    required int rating,
    required String comment,
  }) async {
    final reviewId = _uuid.v4();
    final payload = {
      'reviewId': reviewId,
      'uid': uid,
      'userName': userName.trim().isEmpty ? 'Student' : userName.trim(),
      'placeId': placeId,
      'placeName': placeName,
      'rating': rating,
      'comment': comment.trim(),
      'createdAt': FieldValue.serverTimestamp(),
      'isFlagged': false,
    };

    final fs = FirebaseFirestore.instance;
    final batch = fs.batch();
    batch.set(
      fs.collection('places').doc(placeId).collection('reviews').doc(reviewId),
      payload,
    );
    batch.set(fs.collection('all_reviews').doc(reviewId), payload);
    await batch.commit();
  }

  static Future<void> setReviewFlagged({
    required ReviewModel review,
    required bool flagged,
  }) async {
    final fs = FirebaseFirestore.instance;
    final batch = fs.batch();
    batch.update(
      fs.collection('all_reviews').doc(review.reviewId),
      {'isFlagged': flagged},
    );
    batch.update(
      fs
          .collection('places')
          .doc(review.placeId)
          .collection('reviews')
          .doc(review.reviewId),
      {'isFlagged': flagged},
    );
    await batch.commit();
  }

  static Future<void> deleteReview(ReviewModel review) async {
    final fs = FirebaseFirestore.instance;
    final batch = fs.batch();
    batch.delete(fs.collection('all_reviews').doc(review.reviewId));
    batch.delete(
      fs
          .collection('places')
          .doc(review.placeId)
          .collection('reviews')
          .doc(review.reviewId),
    );
    await batch.commit();
  }
}
