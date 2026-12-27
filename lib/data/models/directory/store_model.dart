import '../../../domain/entity/directory/directory_store_entity.dart';

/// A store as returned by `GET /stores` (back-office listing).
///
/// Only the fields the directory uses are read. `owner` is embedded by the
/// store service for back-office readers; `ownerId` is kept even when the
/// owner lookup failed.
class StoreModel {
  const StoreModel({
    required this.id,
    required this.name,
    this.ownerId,
    this.owner,
    this.contactPhones = const [],
    this.contactEmail,
    this.logoUrl,
  });

  final String id;
  final String name;
  final String? ownerId;
  final Map<String, dynamic>? owner;
  final List<String> contactPhones;
  final String? contactEmail;
  final String? logoUrl;

  factory StoreModel.fromJson(Map<String, dynamic> json) {
    final contact = json['contact'];
    final media = json['media'];
    final owner = json['owner'];
    final ownerId =
        _string(json['ownerId']) ??
        (owner is Map ? _string(owner['id'] ?? owner['_id']) : null);
    return StoreModel(
      id: _string(json['id'] ?? json['_id']) ?? '',
      name: _string(json['name']) ?? '',
      ownerId: ownerId,
      owner: owner is Map ? owner.cast<String, dynamic>() : null,
      contactPhones: contact is Map ? _phones(contact['phone']) : const [],
      contactEmail: contact is Map ? _string(contact['email']) : null,
      logoUrl: media is Map ? _url(media['logo']) : null,
    );
  }

  DirectoryStoreEntity toEntity() {
    final o = owner;
    final ownerName = o == null
        ? null
        : '${_string(o['firstName']) ?? ''} ${_string(o['lastName']) ?? ''}'
              .trim();
    return DirectoryStoreEntity(
      id: id,
      name: name,
      ownerId: ownerId,
      ownerName: ownerName == null || ownerName.isEmpty ? null : ownerName,
      ownerEmail: o == null ? null : _string(o['email']),
      ownerAvatarUrl: o == null ? null : _url(o['avatar']),
      ownerPhones: o == null ? const [] : _phones(o['phone']),
      contactPhones: contactPhones,
      contactEmail: contactEmail,
      logoUrl: logoUrl,
    );
  }

  static String? _string(Object? value) {
    if (value == null) return null;
    final s = value.toString().trim();
    return s.isEmpty ? null : s;
  }

  /// Media fields are either a URL or a media object, depending on the age of
  /// the store.
  static String? _url(Object? value) {
    if (value is String) return value.trim().isEmpty ? null : value.trim();
    if (value is Map) {
      return _string(
        value['url'] ?? value['secureUrl'] ?? value['snapshotUrl'],
      );
    }
    return null;
  }

  static List<String> _phones(Object? raw) {
    final values = raw is List ? raw : [raw];
    return values
        .map((e) {
          if (e is String) return e.trim();
          if (e is Map) return (e['number'] ?? e['value'] ?? '').toString();
          return '';
        })
        .where((s) => s.isNotEmpty)
        .toList();
  }
}

/// One page of `GET /stores`: `data` is the list, `meta` the pagination
/// (`{total, totalPages, page, limit}`).
class StorePageModel {
  const StorePageModel({required this.stores, required this.pages});

  final List<StoreModel> stores;

  /// Total number of pages, or `null` when the API sent no usable `meta`.
  final int? pages;
}
