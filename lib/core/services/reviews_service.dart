import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../models/study_place.dart';

class ReviewValidationException implements Exception {
  const ReviewValidationException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Manages place ratings and reviews at `places/{placeId}/reviews/{reviewId}`.
class ReviewsService {
  ReviewsService({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  static const _uuid = Uuid();

  CollectionReference<Map<String, dynamic>>? _reviewsCol(String placeId) {
    if (_firestore == null || placeId.isEmpty) return null;
    return _firestore.collection('places').doc(placeId).collection('reviews');
  }

  Stream<List<PlaceReview>> watchReviews(String placeId) {
    final col = _reviewsCol(placeId);
    if (col == null) return const Stream.empty();
    return col
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => PlaceReview.fromFirestore(d.id, d.data()))
              .toList(),
        );
  }

  Future<void> submitReview({
    required String placeId,
    required String uid,
    required String authorName,
    required int rating,
    required String comment,
  }) async {
    if (uid.isEmpty) {
      throw const ReviewValidationException('Please sign in to post a review.');
    }
    if (rating < 1 || rating > 5) {
      throw const ReviewValidationException('Rating must be between 1 and 5.');
    }
    final trimmed = comment.trim();
    if (trimmed.isEmpty) {
      throw const ReviewValidationException('Please enter a review comment.');
    }
    if (trimmed.length < 5) {
      throw const ReviewValidationException(
        'Review must be at least 5 characters long.',
      );
    }

    final col = _reviewsCol(placeId);
    if (col == null) {
      throw const ReviewValidationException('Reviews service unavailable.');
    }

    final reviewId = _uuid.v4();
    await col.doc(reviewId).set({
      'placeId': placeId,
      'uid': uid,
      'authorName': authorName.trim().isEmpty ? 'Student' : authorName.trim(),
      'rating': rating,
      'comment': trimmed,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}
