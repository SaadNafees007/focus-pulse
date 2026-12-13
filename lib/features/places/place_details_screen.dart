import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/models/study_place.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/focus_pulse_providers.dart';
import '../../core/services/reviews_service.dart';
import '../../core/utils/haversine.dart';

class PlaceDetailsScreen extends ConsumerStatefulWidget {
  const PlaceDetailsScreen({super.key, required this.place});

  final StudyPlace place;

  @override
  ConsumerState<PlaceDetailsScreen> createState() => _PlaceDetailsScreenState();
}

class _PlaceDetailsScreenState extends ConsumerState<PlaceDetailsScreen> {
  final _reviewController = TextEditingController();
  int _rating = 5;
  bool _submitting = false;

  @override
  void dispose() {
    _reviewController.dispose();
    super.dispose();
  }

  Future<void> _submitReview() async {
    final user = ref.read(userProvider);
    final uid = user.uid;
    final name = user.displayName;

    setState(() => _submitting = true);
    try {
      await ref.read(reviewsServiceProvider).submitReview(
            placeId: widget.place.placeId,
            uid: uid,
            authorName: name,
            rating: _rating,
            comment: _reviewController.text,
          );
      if (!mounted) return;
      _reviewController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Review submitted!')),
      );
    } on ReviewValidationException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not submit review: $e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final place = widget.place;
    final favs = ref.watch(favouritesStreamProvider).valueOrNull ?? const [];
    final isFav = favs.any((p) => p.placeId == place.placeId);
    final uid = ref.watch(userProvider).uid;
    final reviewsStream =
        ref.watch(reviewsServiceProvider).watchReviews(place.placeId);

    return Scaffold(
      appBar: AppBar(
        title: Text(place.name),
        actions: [
          IconButton(
            tooltip: isFav ? 'Remove favourite' : 'Add favourite',
            icon: Icon(isFav ? Icons.bookmark : Icons.bookmark_border),
            onPressed: () async {
              final svc = ref.read(favouritesServiceProvider);
              if (isFav) {
                await svc.removeFavourite(uid, place.placeId);
              } else {
                await svc.addFavourite(uid, place);
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    if (place.address.isNotEmpty)
                      Text(
                        place.address,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Chip(label: Text(place.category.label)),
                        if (place.distanceKm != null)
                          Chip(
                            label: Text(
                              Haversine.formatDistanceKm(place.distanceKm!),
                            ),
                          ),
                        if (place.rating != null)
                          Chip(
                            avatar: const Icon(
                              Icons.star,
                              size: 16,
                              color: Colors.amber,
                            ),
                            label: Text(place.rating!.toStringAsFixed(1)),
                          ),
                        if (place.openNow != null)
                          Chip(
                            label: Text(
                              place.openNow! ? 'Open now' : 'Closed',
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 180,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: GoogleMap(
                  initialCameraPosition: CameraPosition(
                    target: LatLng(place.latitude, place.longitude),
                    zoom: 15,
                  ),
                  markers: {
                    Marker(
                      markerId: MarkerId(place.placeId),
                      position: LatLng(place.latitude, place.longitude),
                    ),
                  },
                  liteModeEnabled: true,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Write a Review',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Row(
              children: List.generate(5, (i) {
                final star = i + 1;
                return IconButton(
                  onPressed: () => setState(() => _rating = star),
                  icon: Icon(
                    star <= _rating ? Icons.star : Icons.star_border,
                    color: Colors.amber,
                  ),
                );
              }),
            ),
            TextField(
              controller: _reviewController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Share your study experience (min 5 characters)...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _submitting ? null : _submitReview,
              child: _submitting
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Submit Review'),
            ),
            const SizedBox(height: 20),
            Text(
              'Student Reviews',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            StreamBuilder<List<PlaceReview>>(
              stream: reviewsStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final reviews = snapshot.data ?? const [];
                if (reviews.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('No reviews yet. Be the first to review!'),
                  );
                }
                return Column(
                  children: reviews
                      .map(
                        (r) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            title: Row(
                              children: [
                                Expanded(child: Text(r.authorName)),
                                const Icon(
                                  Icons.star,
                                  size: 16,
                                  color: Colors.amber,
                                ),
                                Text(' ${r.rating}'),
                              ],
                            ),
                            subtitle: Text(r.comment),
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
