import 'package:cloud_firestore/cloud_firestore.dart';

enum PlaceCategory {
  all('All'),
  libraries('Libraries'),
  studyCentres('Study Centres'),
  cafes('Cafés');

  const PlaceCategory(this.label);
  final String label;

  static PlaceCategory fromString(String? value) {
    return PlaceCategory.values.firstWhere(
      (e) => e.name == value || e.label == value,
      orElse: () => PlaceCategory.studyCentres,
    );
  }
}

class StudyPlace {
  const StudyPlace({
    required this.placeId,
    required this.name,
    required this.address,
    required this.category,
    required this.latitude,
    required this.longitude,
    this.rating,
    this.openNow,
    this.distanceKm,
  });

  final String placeId;
  final String name;
  final String address;
  final PlaceCategory category;
  final double latitude;
  final double longitude;
  final double? rating;
  final bool? openNow;
  final double? distanceKm;

  StudyPlace copyWith({double? distanceKm}) {
    return StudyPlace(
      placeId: placeId,
      name: name,
      address: address,
      category: category,
      latitude: latitude,
      longitude: longitude,
      rating: rating,
      openNow: openNow,
      distanceKm: distanceKm ?? this.distanceKm,
    );
  }

  Map<String, dynamic> toJson() => {
        'placeId': placeId,
        'name': name,
        'address': address,
        'category': category.name,
        'latitude': latitude,
        'longitude': longitude,
        if (rating != null) 'rating': rating,
        if (openNow != null) 'openNow': openNow,
        if (distanceKm != null) 'distanceKm': distanceKm,
      };

  factory StudyPlace.fromJson(Map<String, dynamic> json) {
    return StudyPlace(
      placeId: json['placeId'] as String? ?? '',
      name: json['name'] as String? ?? 'Unknown Place',
      address: json['address'] as String? ?? '',
      category: PlaceCategory.fromString(json['category'] as String?),
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      rating: (json['rating'] as num?)?.toDouble(),
      openNow: json['openNow'] as bool?,
      distanceKm: (json['distanceKm'] as num?)?.toDouble(),
    );
  }
}

class PlaceReview {
  const PlaceReview({
    required this.reviewId,
    required this.placeId,
    required this.uid,
    required this.authorName,
    required this.rating,
    required this.comment,
    required this.createdAt,
  });

  final String reviewId;
  final String placeId;
  final String uid;
  final String authorName;
  final int rating;
  final String comment;
  final DateTime createdAt;

  Map<String, dynamic> toFirestore() => {
        'placeId': placeId,
        'uid': uid,
        'authorName': authorName,
        'rating': rating,
        'comment': comment,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  factory PlaceReview.fromFirestore(
    String id,
    Map<String, dynamic> data,
  ) {
    final ts = data['createdAt'];
    final date = ts is Timestamp ? ts.toDate() : DateTime.now();
    return PlaceReview(
      reviewId: id,
      placeId: data['placeId'] as String? ?? '',
      uid: data['uid'] as String? ?? '',
      authorName: data['authorName'] as String? ?? 'Student',
      rating: (data['rating'] as num?)?.toInt() ?? 5,
      comment: data['comment'] as String? ?? '',
      createdAt: date,
    );
  }
}
