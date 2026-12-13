import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/focus_pulse_providers.dart';
import '../../core/utils/haversine.dart';

class FavouritesScreen extends ConsumerWidget {
  const FavouritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favsAsync = ref.watch(favouritesStreamProvider);
    final uid = ref.watch(userProvider).uid;

    return Scaffold(
      appBar: AppBar(title: const Text('My Favourites')),
      body: SafeArea(
        child: favsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Could not load favourites: $e'),
            ),
          ),
          data: (places) {
            if (places.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No favourite study places yet. Bookmark places from Nearby Places for offline access.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: places.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final place = places[index];
                return Card(
                  child: ListTile(
                    title: Text(place.name),
                    subtitle: Text(
                      [
                        place.category.label,
                        if (place.distanceKm != null)
                          Haversine.formatDistanceKm(place.distanceKm!),
                      ].join(' • '),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Remove favourite',
                      onPressed: () => ref
                          .read(favouritesServiceProvider)
                          .removeFavourite(uid, place.placeId),
                    ),
                    onTap: () => context.pushNamed(
                      AppRoutes.placeDetails,
                      extra: place,
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
