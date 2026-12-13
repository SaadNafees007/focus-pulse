import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers/app_providers.dart';
import '../providers/places_provider.dart';
import '../utils/haversine.dart';
import '../widgets/places_state_view.dart';
import 'admin_reviews_screen.dart';
import 'favourites_screen.dart';
import 'place_detail_screen.dart';

class PlacesScreen extends ConsumerStatefulWidget {
  const PlacesScreen({super.key});

  @override
  ConsumerState<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends ConsumerState<PlacesScreen> {
  final _searchController = TextEditingController();
  static const _categories = ['All', 'Libraries', 'Study Centres', 'Cafés'];

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(placesProvider.notifier).loadNearby());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(placesProvider);
    final favs = ref.watch(favouritesListProvider).valueOrNull ?? const [];
    final uid = ref.watch(userProvider).uid;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nearby Study Places'),
        actions: [
          IconButton(
            tooltip: 'My Favourites',
            icon: const Icon(Icons.bookmark_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const FavouritesScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Admin Review Moderation',
            icon: const Icon(Icons.admin_panel_settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminReviewsScreen()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (v) =>
                    ref.read(placesProvider.notifier).setSearchQuery(v),
                decoration: InputDecoration(
                  hintText: 'Search libraries, cafés, study centres...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            ref
                                .read(placesProvider.notifier)
                                .setSearchQuery('');
                          },
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final cat = _categories[index];
                  return FilterChip(
                    label: Text(cat),
                    selected: state.selectedCategory == cat,
                    onSelected: (_) => ref
                        .read(placesProvider.notifier)
                        .loadNearby(category: cat),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _buildBody(context, state, favs, uid, cs)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    PlacesState state,
    List favs,
    String uid,
    ColorScheme cs,
  ) {
    if (state.loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.locationError != null) {
      return PlacesStateView(
        icon: Icons.location_off_rounded,
        title: 'Location Unavailable',
        message: state.locationError!.message ??
            'Could not determine your location. Retry or use a default city.',
        primaryLabel: 'Retry',
        onPrimary: () => ref.read(placesProvider.notifier).loadNearby(),
        secondaryLabel: 'Use Default Location',
        onSecondary: () => ref
            .read(placesProvider.notifier)
            .loadWithCoordinates(24.8607, 67.0011),
      );
    }

    if (state.apiError != null) {
      return PlacesStateView(
        icon: Icons.cloud_off_rounded,
        title: 'Could Not Load Places',
        message: state.apiError!,
        primaryLabel: 'Try Again',
        onPrimary: () => ref.read(placesProvider.notifier).loadNearby(),
      );
    }

    final filtered = state.filteredPlaces;
    if (filtered.isEmpty) {
      return PlacesStateView(
        icon: Icons.search_off_rounded,
        title: 'No Study Places Found',
        message: 'Try clearing your search or selecting a different category.',
        primaryLabel: 'Reset Filters',
        onPrimary: () {
          _searchController.clear();
          ref.read(placesProvider.notifier).resetFilters();
        },
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(placesProvider.notifier).loadNearby(),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: filtered.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final place = filtered[index];
          final isFav = favs.any((f) => f.placeId == place.placeId);
          return Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: CircleAvatar(
                backgroundColor: cs.primaryContainer,
                child: Icon(
                  place.category == 'Libraries'
                      ? Icons.local_library_outlined
                      : place.category == 'Cafés'
                          ? Icons.local_cafe_outlined
                          : Icons.school_outlined,
                  color: cs.onPrimaryContainer,
                ),
              ),
              title: Text(
                place.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (place.address.isNotEmpty)
                    Text(
                      place.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(place.category),
                      if (place.distanceKm != null) ...[
                        const Text(' • '),
                        Text(Haversine.formatDistance(place.distanceKm!)),
                      ],
                      if (place.rating != null) ...[
                        const Text(' • '),
                        const Icon(Icons.star, size: 14, color: Colors.amber),
                        Text(' ${place.rating!.toStringAsFixed(1)}'),
                      ],
                    ],
                  ),
                ],
              ),
              trailing: IconButton(
                icon: Icon(
                  isFav ? Icons.bookmark : Icons.bookmark_border,
                  color: isFav ? cs.primary : null,
                ),
                onPressed: () => PlaceActions.toggleFavourite(
                  uid: uid,
                  place: place,
                  isCurrentlyFavourite: isFav,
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
      ),
    );
  }
}
