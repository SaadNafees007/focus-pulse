import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/study_place.dart';

/// Manages user favourite study places in Firestore (`users/{uid}/favourites/{placeId}`)
/// with SharedPreferences offline caching.
class FavouritesService {
  FavouritesService({
    FirebaseFirestore? firestore,
    SharedPreferences? prefs,
  })  : _firestore = firestore,
        _prefs = prefs;

  final FirebaseFirestore? _firestore;
  final SharedPreferences? _prefs;

  static const _cachePrefix = 'fp_favourites_cache_';

  CollectionReference<Map<String, dynamic>>? _collection(String uid) {
    if (_firestore == null || uid.isEmpty) return null;
    return _firestore.collection('users').doc(uid).collection('favourites');
  }

  Future<List<StudyPlace>> loadCached(String uid) async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    final raw = prefs.getString('$_cachePrefix$uid');
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(StudyPlace.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveCache(String uid, List<StudyPlace> places) async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    final encoded = jsonEncode(places.map((e) => e.toJson()).toList());
    await prefs.setString('$_cachePrefix$uid', encoded);
  }

  Stream<List<StudyPlace>> watchFavourites(String uid) {
    final col = _collection(uid);
    if (col == null) {
      return Stream.fromFuture(loadCached(uid));
    }
    return col.snapshots(includeMetadataChanges: true).map((snap) {
      final places = snap.docs
          .map((d) => StudyPlace.fromJson({...d.data(), 'placeId': d.id}))
          .toList();
      _saveCache(uid, places);
      return places;
    });
  }

  Future<void> addFavourite(String uid, StudyPlace place) async {
    final current = await loadCached(uid);
    final updated = [
      place,
      ...current.where((p) => p.placeId != place.placeId),
    ];
    await _saveCache(uid, updated);

    final col = _collection(uid);
    if (col != null) {
      await col.doc(place.placeId).set({
        ...place.toJson(),
        'savedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> removeFavourite(String uid, String placeId) async {
    final current = await loadCached(uid);
    final updated = current.where((p) => p.placeId != placeId).toList();
    await _saveCache(uid, updated);

    final col = _collection(uid);
    if (col != null) {
      await col.doc(placeId).delete();
    }
  }
}
