import 'package:cloud_firestore/cloud_firestore.dart';

class ReviewModel {
  const ReviewModel({
    required this.reviewId,
    required this.uid,
    required this.userName,
    required this.placeId,
    required this.placeName,
    required this.rating,
    required this.comment,
    required this.createdAt,
    this.isFlagged = false,
  });

  final String reviewId;
  final String uid;
  final String userName;
  final String placeId;
  final String placeName;
  final int rating;
  final String comment;
  final DateTime createdAt;
  final bool isFlagged;

  Map<String, dynamic> toFirestore() => {
        'reviewId': reviewId,
        'uid': uid,
        'userName': userName,
        'placeId': placeId,
        'placeName': placeName,
        'rating': rating,
        'comment': comment,
        'createdAt': Timestamp.fromDate(createdAt),
        'isFlagged': isFlagged,
      };

  factory ReviewModel.fromFirestore(String id, Map<String, dynamic> data) {
    final ts = data['createdAt'];
    final date = ts is Timestamp ? ts.toDate() : DateTime.now();
    return ReviewModel(
      reviewId: id,
      uid: data['uid'] as String? ?? '',
      userName: data['userName'] as String? ?? 'Student',
      placeId: data['placeId'] as String? ?? '',
      placeName: data['placeName'] as String? ?? 'Study Place',
      rating: (data['rating'] as num?)?.toInt() ?? 5,
      comment: data['comment'] as String? ?? '',
      createdAt: date,
      isFlagged: data['isFlagged'] as bool? ?? false,
    );
  }
}
