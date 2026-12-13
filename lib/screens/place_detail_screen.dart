import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers/app_providers.dart';
import '../models/place_model.dart';
import '../models/review_model.dart';
import '../providers/places_provider.dart';
import '../utils/haversine.dart';

class PlaceDetailScreen extends ConsumerStatefulWidget {
  const PlaceDetailScreen({super.key, required this.place});
  final PlaceModel place;

  @override
  ConsumerState<PlaceDetailScreen> createState() => _PlaceDetailScreenState();
}

class _PlaceDetailScreenState extends ConsumerState<PlaceDetailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _commentController = TextEditingController();
  int _selectedRating = 0;
  bool _submitting = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_selectedRating < 1 || _selectedRating > 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a star rating (1–5).')),
      );
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final user = ref.read(userProvider);
    setState(() => _submitting = true);
    try {
      await PlaceActions.submitReview(
        uid: user.uid,
        userName: user.displayName,
        placeId: widget.place.placeId,
        placeName: widget.place.name,
        rating: _selectedRating,
        comment: _commentController.text,
      );
      if (!mounted) return;
      _commentController.clear();
      setState(() => _selectedRating = 0);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Review submitted!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to submit review: $e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final place = widget.place;
    final favs = ref.watch(favouritesListProvider).valueOrNull ?? const [];
    final isFav = favs.any((f) => f.placeId == place.placeId);
    final uid = ref.watch(userProvider).uid;

    final reviewsStream = FirebaseFirestore.instance
        .collection('places')
        .doc(place.placeId)
        .collection('reviews')
        .orderBy('createdAt', descending: true)
        .snapshots();

    return Scaffold(
      appBar: AppBar(
        title: Text(place.name),
        actions: [
          IconButton(
            tooltip: isFav ? 'Remove Favourite' : 'Save Favourite',
            icon: Icon(isFav ? Icons.bookmark : Icons.bookmark_border),
            onPressed: () => PlaceActions.toggleFavourite(
              uid: uid,
              place: place,
              isCurrentlyFavourite: isFav,
            ),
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
                    if (place.address.isNotEmpty) Text(place.address),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Chip(label: Text(place.category)),
                        if (place.distanceKm != null)
                          Chip(
                            label: Text(
                              Haversine.formatDistance(place.distanceKm!),
                            ),
                          ),
                        if (place.openNow != null)
                          Chip(
                            label: Text(
                              place.openNow! ? 'Open now' : 'Closed',
                            ),
                          ),
                        if (place.phoneOrWebsite != null)
                          Chip(label: Text(place.phoneOrWebsite!)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Submit Review',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: List.generate(5, (i) {
                      final star = i + 1;
                      return IconButton(
                        onPressed: () => setState(() => _selectedRating = star),
                        icon: Icon(
                          star <= _selectedRating
                              ? Icons.star
                              : Icons.star_border,
                          color: Colors.amber,
                        ),
                      );
                    }),
                  ),
                  TextFormField(
                    controller: _commentController,
                    maxLines: 3,
                    validator: (v) {
                      final t = (v ?? '').trim();
                      if (t.isEmpty) return 'Please enter a review comment.';
                      if (t.length < 5) {
                        return 'Review must be at least 5 characters.';
                      }
                      return null;
                    },
                    decoration: const InputDecoration(
                      hintText: 'Write your review (min 5 characters)...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: _submitting ? null : _submit,
                    child: _submitting
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Submit Review'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: reviewsStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snapshot.data?.docs ?? const [];
                final reviews = docs
                    .map((d) => ReviewModel.fromFirestore(d.id, d.data()))
                    .toList();
                final avg = reviews.isEmpty
                    ? null
                    : reviews.map((r) => r.rating).reduce((a, b) => a + b) /
                        reviews.length;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'User Reviews (${reviews.length})',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (avg != null) ...[
                          const Spacer(),
                          const Icon(Icons.star, size: 18, color: Colors.amber),
                          Text(' ${avg.toStringAsFixed(1)}'),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (reviews.isEmpty)
                      const Text('No reviews yet. Be the first to review!')
                    else
                      ...reviews.map(
                        (r) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            title: Row(
                              children: [
                                Expanded(child: Text(r.userName)),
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
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
