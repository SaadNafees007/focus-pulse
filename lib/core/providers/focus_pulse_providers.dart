import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/study_place.dart';
import '../services/daily_challenge_service.dart';
import '../services/favourites_service.dart';
import '../services/places_service.dart';
import '../services/reviews_service.dart';
import '../services/session_integrity_service.dart';
import 'app_providers.dart';

final placesServiceProvider = Provider<PlacesService>((ref) {
  return PlacesService();
});

final favouritesServiceProvider = Provider<FavouritesService>((ref) {
  FirebaseFirestore? fs;
  try {
    fs = FirebaseFirestore.instance;
  } catch (_) {}
  return FavouritesService(firestore: fs);
});

final reviewsServiceProvider = Provider<ReviewsService>((ref) {
  FirebaseFirestore? fs;
  try {
    fs = FirebaseFirestore.instance;
  } catch (_) {}
  return ReviewsService(firestore: fs);
});

final dailyChallengeServiceProvider = Provider<DailyChallengeService>((ref) {
  FirebaseFirestore? fs;
  try {
    fs = FirebaseFirestore.instance;
  } catch (_) {}
  return DailyChallengeService(firestore: fs);
});

final sessionIntegrityServiceProvider = Provider<SessionIntegrityService>((ref) {
  FirebaseFirestore? fs;
  try {
    fs = FirebaseFirestore.instance;
  } catch (_) {}
  final service = SessionIntegrityService(firestore: fs);
  ref.onDispose(service.stopObserving);
  return service;
});

final favouritesStreamProvider = StreamProvider<List<StudyPlace>>((ref) {
  final uid = ref.watch(userProvider).uid;
  return ref.watch(favouritesServiceProvider).watchFavourites(uid);
});

final dailyChallengeStreamProvider = StreamProvider<DailyChallenge>((ref) {
  final uid = ref.watch(userProvider).uid;
  return ref.watch(dailyChallengeServiceProvider).watchTodayChallenge(uid);
});
