import 'dart:convert';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../domain/entity/directory/directory_contact_entity.dart';
import '../../abstract/local_storage_interface.dart';
import '../../services/local_storage/shared_preferences_storage.dart';

part 'contact_directory_cache.g.dart';

/// Remote directory sources that are cached between launches.
enum DirectorySource { drivers, vendors, stores }

/// Last directory loaded from the API, per account and per source.
///
/// Drivers, vendors and stores take several paginated calls; the cached copy
/// paints the Contacts tab at once on launch while they refresh.
abstract interface class ContactDirectoryCache {
  Future<Map<DirectorySource, List<DirectoryContactEntity>>> load(
    String userId,
  );

  Future<void> save(
    String userId,
    Map<DirectorySource, List<DirectoryContactEntity>> sources,
  );
}

class PreferencesContactDirectoryCache implements ContactDirectoryCache {
  PreferencesContactDirectoryCache(this._storage);

  final LocalStorageInterface _storage;

  static String keyFor(String userId) => 'contact_directory_v1_$userId';

  @override
  Future<Map<DirectorySource, List<DirectoryContactEntity>>> load(
    String userId,
  ) async {
    try {
      final raw = await _storage.getString(keyFor(userId));
      if (raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      return {
        for (final source in DirectorySource.values)
          if (decoded[source.name] case final List items)
            source: [
              for (final item in items)
                if (item is Map)
                  ?DirectoryContactEntity.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
            ],
      };
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<void> save(
    String userId,
    Map<DirectorySource, List<DirectoryContactEntity>> sources,
  ) async {
    try {
      await _storage.setString(
        keyFor(userId),
        jsonEncode({
          for (final entry in sources.entries)
            entry.key.name: [for (final c in entry.value) c.toJson()],
        }),
      );
    } catch (_) {
      // Best effort: the cache only speeds up the next launch.
    }
  }
}

/// Keeps the cache for the lifetime of the process only (tests).
class InMemoryContactDirectoryCache implements ContactDirectoryCache {
  final _byUser =
      <String, Map<DirectorySource, List<DirectoryContactEntity>>>{};

  @override
  Future<Map<DirectorySource, List<DirectoryContactEntity>>> load(
    String userId,
  ) async => {...?_byUser[userId]};

  @override
  Future<void> save(
    String userId,
    Map<DirectorySource, List<DirectoryContactEntity>> sources,
  ) async {
    _byUser[userId] = {...sources};
  }
}

@Riverpod(keepAlive: true)
ContactDirectoryCache contactDirectoryCache(Ref ref) =>
    PreferencesContactDirectoryCache(SharedPreferencesStorage());
