import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../services/location_service.dart';

class PlacesStateView extends StatelessWidget {
  const PlacesStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.primaryLabel,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  factory PlacesStateView.fromLocationError(
    LocationOutcome outcome, {
    required VoidCallback onRetry,
  }) {
    switch (outcome.errorType) {
      case LocationErrorType.serviceDisabled:
        return PlacesStateView(
          icon: Icons.gps_off_rounded,
          title: 'Location Services Disabled',
          message: outcome.message ?? 'Please enable GPS to discover study places.',
          primaryLabel: 'Enable Location',
          onPrimary: Geolocator.openLocationSettings,
          secondaryLabel: 'Retry',
          onSecondary: onRetry,
        );
      case LocationErrorType.permissionDeniedForever:
        return PlacesStateView(
          icon: Icons.location_disabled_rounded,
          title: 'Permission Permanently Denied',
          message: outcome.message ??
              'Location permission is permanently denied. Open App Settings to grant it.',
          primaryLabel: 'Open App Settings',
          onPrimary: Geolocator.openAppSettings,
          secondaryLabel: 'Retry',
          onSecondary: onRetry,
        );
      case LocationErrorType.permissionDenied:
        return PlacesStateView(
          icon: Icons.location_off_rounded,
          title: 'Location Permission Required',
          message: outcome.message ??
              'Grant location permission to find libraries, cafés, and study centres near you.',
          primaryLabel: 'Grant Permission',
          onPrimary: onRetry,
        );
      default:
        return PlacesStateView(
          icon: Icons.wifi_off_rounded,
          title: 'Location Unavailable',
          message: outcome.message ?? 'Could not determine your location.',
          primaryLabel: 'Retry',
          onPrimary: onRetry,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: cs.primary),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (primaryLabel != null && onPrimary != null) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton(
                    onPressed: onPrimary,
                    child: Text(primaryLabel!),
                  ),
                  if (secondaryLabel != null && onSecondary != null)
                    OutlinedButton(
                      onPressed: onSecondary,
                      child: Text(secondaryLabel!),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
