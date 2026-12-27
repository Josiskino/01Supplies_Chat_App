import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supplies_chat_app/core/services/current_location_service.dart';

class _FakeSource implements LocationSource {
  bool serviceEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission afterRequest = LocationPermission.whileInUse;
  Object? currentError;
  Position? lastKnown;
  int requests = 0;
  int appSettings = 0;
  int locationSettings = 0;

  @override
  Future<bool> isServiceEnabled() async => serviceEnabled;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async {
    requests++;
    return afterRequest;
  }

  @override
  Future<Position> currentPosition(LocationSettings settings) async {
    if (currentError != null) throw currentError!;
    return _position(4.05, 9.76, 12);
  }

  @override
  Future<Position?> lastKnownPosition() async => lastKnown;
  @override
  Future<bool> openAppSettings() async {
    appSettings++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettings++;
    return true;
  }
}

Position _position(double lat, double lng, double accuracy) => Position(
  latitude: lat,
  longitude: lng,
  timestamp: DateTime(2026),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  late _FakeSource source;
  CurrentLocationService service({
    TargetPlatform platform = TargetPlatform.android,
  }) => CurrentLocationService(source: source, platform: platform);

  setUp(() => source = _FakeSource());

  test('returns the position and its accuracy', () async {
    final result = await service().locate();
    expect(result, isA<LocationFound>());
    final found = result as LocationFound;
    expect(found.location.latitude, 4.05);
    expect(found.location.longitude, 9.76);
    expect(found.accuracyMeters, 12);
  });

  test('location services off', () async {
    source.serviceEnabled = false;
    final result = await service().locate();
    expect(
      (result as LocationFailure).reason,
      LocationFailureReason.serviceDisabled,
    );
  });

  test('asks once, then reports a refusal', () async {
    source
      ..permission = LocationPermission.denied
      ..afterRequest = LocationPermission.denied;
    final result = await service().locate();
    expect(source.requests, 1);
    expect(
      (result as LocationFailure).reason,
      LocationFailureReason.permissionDenied,
    );
  });

  test('permanent refusal is not asked again', () async {
    source.permission = LocationPermission.deniedForever;
    final result = await service().locate();
    expect(source.requests, 0);
    expect(
      (result as LocationFailure).reason,
      LocationFailureReason.permissionDeniedForever,
    );
  });

  test('falls back to the last known position on timeout', () async {
    source
      ..currentError = TimeoutException('slow')
      ..lastKnown = _position(1, 2, 80);
    final found = await service().locate() as LocationFound;
    expect(found.location.latitude, 1);
    expect(found.accuracyMeters, 80);
  });

  test('timeout without a last known position is unavailable', () async {
    source.currentError = TimeoutException('slow');
    final result = await service().locate();
    expect(
      (result as LocationFailure).reason,
      LocationFailureReason.unavailable,
    );
  });

  test('a missing native plugin hides the action afterwards', () async {
    source.currentError = MissingPluginException('no plugin');
    final s = service();
    expect(s.isAvailable, isTrue);
    final result = await s.locate();
    expect(
      (result as LocationFailure).reason,
      LocationFailureReason.unavailable,
    );
    expect(s.isAvailable, isFalse);
  });

  test('unsupported platforms do not offer the action', () {
    expect(service(platform: TargetPlatform.linux).isAvailable, isFalse);
    for (final p in [
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.macOS,
      TargetPlatform.windows,
    ]) {
      expect(service(platform: p).isAvailable, isTrue);
    }
  });

  test('settings shortcut matches the failure', () async {
    final s = service();
    await s.openSettingsFor(LocationFailureReason.serviceDisabled);
    await s.openSettingsFor(LocationFailureReason.permissionDeniedForever);
    expect(source.locationSettings, 1);
    expect(source.appSettings, 1);
  });
}
