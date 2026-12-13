import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers/app_providers.dart';
import '../providers/places_provider.dart';
import '../utils/haversine.dart';
import '../widgets/places_state_view.dart';
import 'place_detail_screen.dart';

class FavouritesScreen extends ConsumerWidget {
  const FavouritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favsAsync = ref.watch(favouritesListProvider);
    final uid = ref.watch(userProvider).uid;

    return Scaffold(
      appBar: AppBar(title: const Text('My Favourites')),
      body: SafeArea(
        child: favsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => PlacesStateView(
            icon: Icons.error_outline,
            title: 'Could Not Load Favourites',
            message: '$e',
          ),
          data: (places) {
            if (places.isEmpty) {
              return const PlacesStateView(
                icon: Icons.bookmark_border_rounded,
                title: 'No Favourites Yet',
                message:
                    'Save study places from Nearby Places to access them offline anytime.',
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
                        place.category,
                        if (place.distanceKm != null)
                          Haversine.formatDistance(place.distanceKm!),
                      ].join(' • '),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => PlaceActions.toggleFavourite(
                        uid: uid,
                        place: place,
                        isCurrentlyFavourite: true,
                      ),
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PlaceDetailScreen(place: place),
                      ),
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
