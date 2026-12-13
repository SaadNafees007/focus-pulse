import 'dart:async';
import 'package:geolocator/geolocator.dart';

enum LocationErrorType {
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  timeout,
  unknown,
}

class LocationOutcome {
  const LocationOutcome({
    this.position,
    this.errorType,
    this.message,
  });

  final Position? position;
  final LocationErrorType? errorType;
  final String? message;

  bool get isSuccess => position != null && errorType == null;
}

class LocationService {
  Future<LocationOutcome> getCurrentPosition() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        return const LocationOutcome(
          errorType: LocationErrorType.serviceDisabled,
          message: 'GPS / Location services are disabled. Please enable them.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return const LocationOutcome(
          errorType: LocationErrorType.permissionDenied,
          message: 'Location permission is required to find nearby study places.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        return const LocationOutcome(
          errorType: LocationErrorType.permissionDeniedForever,
          message:
              'Location permission is permanently denied. Please enable it in App Settings.',
        );
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
      return LocationOutcome(position: pos);
    } on TimeoutException {
      return const LocationOutcome(
        errorType: LocationErrorType.timeout,
        message: 'Location request timed out. Please try again.',
      );
    } catch (e) {
      return LocationOutcome(
        errorType: LocationErrorType.unknown,
        message: 'Could not retrieve location: $e',
      );
    }
  }
}
