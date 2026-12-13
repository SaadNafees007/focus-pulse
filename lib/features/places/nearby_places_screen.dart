import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../app/router.dart';
import '../../core/models/study_place.dart';
import '../../core/providers/focus_pulse_providers.dart';
import '../../core/services/places_service.dart';
import '../../core/utils/haversine.dart';

class NearbyPlacesScreen extends ConsumerStatefulWidget {
  const NearbyPlacesScreen({super.key});

  @override
  ConsumerState<NearbyPlacesScreen> createState() => _NearbyPlacesScreenState();
}

class _NearbyPlacesScreenState extends ConsumerState<NearbyPlacesScreen> {
  final _searchController = TextEditingController();
  PlaceCategory _selectedCategory = PlaceCategory.all;
  bool _mapView = false;
  bool _loading = true;
  String? _errorMessage;
  LocationStatus? _locationStatus;
  Position? _position;
  List<StudyPlace> _places = const [];

  @override
  void initState() {
    super.initState();
    _loadPlaces();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPlaces() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    final service = ref.read(placesServiceProvider);
    final loc = await service.getCurrentLocation();
    if (!mounted) return;

    if (!loc.isOk) {
      setState(() {
        _loading = false;
        _locationStatus = loc.status;
        _errorMessage = loc.message ?? 'Location unavailable.';
      });
      return;
    }

    _position = loc.position;
    _locationStatus = loc.status;

    try {
      final results = await service.searchNearby(
        latitude: loc.position!.latitude,
        longitude: loc.position!.longitude,
        category: _selectedCategory,
        keyword: _searchController.text,
      );
      if (!mounted) return;
      setState(() {
        _places = results;
        _loading = false;
      });
    } on PlacesException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = 'Failed to load study places: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nearby Study Places'),
        actions: [
          IconButton(
            tooltip: 'My Favourites',
            icon: const Icon(Icons.bookmark_outline),
            onPressed: () => context.pushNamed(AppRoutes.favourites),
          ),
          IconButton(
            tooltip: _mapView ? 'List view' : 'Map view',
            icon: Icon(_mapView ? Icons.view_list : Icons.map_outlined),
            onPressed: () => setState(() => _mapView = !_mapView),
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
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _loadPlaces(),
                decoration: InputDecoration(
                  hintText: 'Search libraries, cafés, study centres...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            _loadPlaces();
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
                itemCount: PlaceCategory.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final cat = PlaceCategory.values[index];
                  final selected = cat == _selectedCategory;
                  return FilterChip(
                    label: Text(cat.label),
                    selected: selected,
                    onSelected: (_) {
                      setState(() => _selectedCategory = cat);
                      _loadPlaces();
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _buildBody(cs)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ColorScheme cs) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.location_off_outlined, size: 48, color: cs.error),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                children: [
                  FilledButton.icon(
                    onPressed: _loadPlaces,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                  if (_locationStatus == LocationStatus.permanentlyDenied)
                    OutlinedButton(
                      onPressed: Geolocator.openAppSettings,
                      child: const Text('Open Settings'),
                    ),
                  if (_locationStatus == LocationStatus.serviceDisabled)
                    OutlinedButton(
                      onPressed: Geolocator.openLocationSettings,
                      child: const Text('Enable GPS'),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (_places.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off, size: 48, color: cs.onSurfaceVariant),
              const SizedBox(height: 12),
              const Text(
                'No study places found nearby for this filter.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _loadPlaces,
                child: const Text('Refresh'),
              ),
            ],
          ),
        ),
      );
    }

    if (_mapView && _position != null) {
      final markers = _places
          .map(
            (p) => Marker(
              markerId: MarkerId(p.placeId),
              position: LatLng(p.latitude, p.longitude),
              infoWindow: InfoWindow(
                title: p.name,
                snippet: p.distanceKm != null
                    ? Haversine.formatDistanceKm(p.distanceKm!)
                    : p.address,
                onTap: () => context.pushNamed(
                  AppRoutes.placeDetails,
                  extra: p,
                ),
              ),
            ),
          )
          .toSet();

      return GoogleMap(
        initialCameraPosition: CameraPosition(
          target: LatLng(_position!.latitude, _position!.longitude),
          zoom: 14,
        ),
        myLocationEnabled: true,
        markers: markers,
      );
    }

    return RefreshIndicator(
      onRefresh: _loadPlaces,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: _places.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final place = _places[index];
          return Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: CircleAvatar(
                backgroundColor: cs.primaryContainer,
                child: Icon(
                  _iconForCategory(place.category),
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
                      Text(place.category.label),
                      if (place.distanceKm != null) ...[
                        const Text(' • '),
                        Text(Haversine.formatDistanceKm(place.distanceKm!)),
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
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.pushNamed(
                AppRoutes.placeDetails,
                extra: place,
              ),
            ),
          );
        },
      ),
    );
  }

  IconData _iconForCategory(PlaceCategory cat) {
    return switch (cat) {
      PlaceCategory.libraries => Icons.local_library_outlined,
      PlaceCategory.cafes => Icons.local_cafe_outlined,
      PlaceCategory.studyCentres => Icons.school_outlined,
      PlaceCategory.all => Icons.place_outlined,
    };
  }
}
