import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../services/current_location_service.dart';

part 'location_provider.g.dart';

// ── Infrastructure ──────────────────────────────────────────────────────────

/// Kept alive: it remembers a missing native plugin for the whole session.
@Riverpod(keepAlive: true)
CurrentLocationService currentLocationService(Ref ref) =>
    CurrentLocationService();
