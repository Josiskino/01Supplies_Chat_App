import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../utils/app_logger.dart';
import '../utils/chat_location_message.dart';

/// Device positioning calls used by [CurrentLocationService]; replaceable in
/// tests.
abstract interface class LocationSource {
  Future<bool> isServiceEnabled();
  Future<LocationPermission> checkPermission();
  Future<LocationPermission> requestPermission();
  Future<Position> currentPosition(LocationSettings settings);
  Future<Position?> lastKnownPosition();
  Future<bool> openAppSettings();
  Future<bool> openLocationSettings();
}

class GeolocatorLocationSource implements LocationSource {
  const GeolocatorLocationSource();

  @override
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();
  @override
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();
  @override
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();
  @override
  Future<Position> currentPosition(LocationSettings settings) =>
      Geolocator.getCurrentPosition(locationSettings: settings);
  @override
  Future<Position?> lastKnownPosition() => Geolocator.getLastKnownPosition();
  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();
  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}

/// Why no position could be obtained.
enum LocationFailureReason {
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  unavailable,
}

sealed class CurrentLocationResult {
  const CurrentLocationResult();
}

class LocationFound extends CurrentLocationResult {
  const LocationFound(this.location, {required this.accuracyMeters});

  final ChatLocation location;
  final double accuracyMeters;
}

class LocationFailure extends CurrentLocationResult {
  const LocationFailure(this.reason);

  final LocationFailureReason reason;
}

/// One-shot current position, for the "send my location" chat action.
class CurrentLocationService {
  CurrentLocationService({
    LocationSource source = const GeolocatorLocationSource(),
    TargetPlatform? platform,
    this.timeLimit = const Duration(seconds: 20),
  }) : _source = source,
       _platform = platform ?? defaultTargetPlatform;

  final LocationSource _source;
  final TargetPlatform _platform;
  final Duration timeLimit;
  final AppLogger _logger = AppLogger();

  /// Set once the native plugin turned out to be missing (a binary built
  /// before the plugin was added, updated by an over-the-air patch).
  bool _pluginMissing = false;

  /// Platforms where geolocator ships an implementation in this app.
  static const Set<TargetPlatform> supportedPlatforms = {
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.macOS,
    TargetPlatform.windows,
  };

  /// Whether the action can be offered at all.
  bool get isAvailable =>
      !_pluginMissing && supportedPlatforms.contains(_platform);

  Future<CurrentLocationResult> locate() async {
    if (!isAvailable) {
      return const LocationFailure(LocationFailureReason.unavailable);
    }
    try {
      if (!await _source.isServiceEnabled()) {
        return const LocationFailure(LocationFailureReason.serviceDisabled);
      }
      var permission = await _source.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await _source.requestPermission();
      }
      switch (permission) {
        case LocationPermission.denied:
          return const LocationFailure(LocationFailureReason.permissionDenied);
        case LocationPermission.deniedForever:
          return const LocationFailure(
            LocationFailureReason.permissionDeniedForever,
          );
        case LocationPermission.unableToDetermine:
          return const LocationFailure(LocationFailureReason.unavailable);
        case LocationPermission.whileInUse:
        case LocationPermission.always:
          break;
      }

      Position? position;
      try {
        position = await _source.currentPosition(
          LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: timeLimit,
          ),
        );
      } on TimeoutException {
        position = await _lastKnown();
      } on LocationServiceDisabledException {
        return const LocationFailure(LocationFailureReason.serviceDisabled);
      }
      if (position == null ||
          !ChatLocation.isValid(position.latitude, position.longitude)) {
        return const LocationFailure(LocationFailureReason.unavailable);
      }
      return LocationFound(
        ChatLocation(
          latitude: position.latitude,
          longitude: position.longitude,
        ),
        accuracyMeters: position.accuracy,
      );
    } on MissingPluginException catch (e) {
      _pluginMissing = true;
      _logger.warning(
        'Location plugin missing',
        feature: 'ShareLocation',
        error: e,
      );
      return const LocationFailure(LocationFailureReason.unavailable);
    } on PermissionDeniedException {
      return const LocationFailure(LocationFailureReason.permissionDenied);
    } catch (e, st) {
      _logger.error(
        'Getting the current location failed',
        feature: 'ShareLocation',
        error: e,
        stackTrace: st,
      );
      return const LocationFailure(LocationFailureReason.unavailable);
    }
  }

  Future<Position?> _lastKnown() async {
    try {
      return await _source.lastKnownPosition();
    } catch (_) {
      // Not implemented on every platform.
      return null;
    }
  }

  Future<void> openSettingsFor(LocationFailureReason reason) async {
    try {
      if (reason == LocationFailureReason.serviceDisabled) {
        await _source.openLocationSettings();
      } else {
        await _source.openAppSettings();
      }
    } catch (e) {
      _logger.warning(
        'Opening the location settings failed',
        feature: 'ShareLocation',
        error: e,
      );
    }
  }
}
