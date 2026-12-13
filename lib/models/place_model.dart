class PlaceModel {
  const PlaceModel({
    required this.placeId,
    required this.name,
    required this.address,
    required this.category,
    required this.latitude,
    required this.longitude,
    this.rating,
    this.openNow,
    this.phoneOrWebsite,
    this.distanceKm,
  });

  final String placeId;
  final String name;
  final String address;
  final String category; // 'Libraries', 'Study Centres', 'Cafés'
  final double latitude;
  final double longitude;
  final double? rating;
  final bool? openNow;
  final String? phoneOrWebsite;
  final double? distanceKm;

  PlaceModel copyWith({double? distanceKm}) {
    return PlaceModel(
      placeId: placeId,
      name: name,
      address: address,
      category: category,
      latitude: latitude,
      longitude: longitude,
      rating: rating,
      openNow: openNow,
      phoneOrWebsite: phoneOrWebsite,
      distanceKm: distanceKm ?? this.distanceKm,
    );
  }

  Map<String, dynamic> toJson() => {
        'placeId': placeId,
        'name': name,
        'address': address,
        'category': category,
        'latitude': latitude,
        'longitude': longitude,
        if (rating != null) 'rating': rating,
        if (openNow != null) 'openNow': openNow,
        if (phoneOrWebsite != null) 'phoneOrWebsite': phoneOrWebsite,
        if (distanceKm != null) 'distanceKm': distanceKm,
      };

  factory PlaceModel.fromJson(Map<String, dynamic> json) {
    return PlaceModel(
      placeId: json['placeId'] as String? ?? '',
      name: json['name'] as String? ?? 'Unknown Place',
      address: json['address'] as String? ?? '',
      category: json['category'] as String? ?? 'Study Centres',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      rating: (json['rating'] as num?)?.toDouble(),
      openNow: json['openNow'] as bool?,
      phoneOrWebsite: json['phoneOrWebsite'] as String?,
      distanceKm: (json['distanceKm'] as num?)?.toDouble(),
    );
  }
}
