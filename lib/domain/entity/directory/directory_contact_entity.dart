/// What a person is to the logistics team. A contact can hold several kinds:
/// a vendor who also orders as a client shows both chips.
enum ContactKind {
  driver('driver'),
  vendor('vendor'),
  client('client'),

  /// Writes to the team on WhatsApp, through Wattisend.
  wattisend('wattisend');

  const ContactKind(this.wireName);

  /// Stable name used by the local cache.
  final String wireName;

  static ContactKind? fromWire(Object? value) {
    for (final kind in values) {
      if (kind.wireName == value) return kind;
    }
    return null;
  }
}

/// Filter offered above the directory.
enum ContactFilter {
  all,
  drivers,
  vendors,
  clients;

  /// Kind a contact must hold to pass the filter; `null` lets everyone in.
  ContactKind? get kind => switch (this) {
    ContactFilter.all => null,
    ContactFilter.drivers => ContactKind.driver,
    ContactFilter.vendors => ContactKind.vendor,
    ContactFilter.clients => ContactKind.client,
  };
}

/// One row of the merged directory.
///
/// Built from several sources (driver accounts, vendor accounts, stores,
/// conversations) and merged by account id or phone number, so the same
/// person never appears twice.
class DirectoryContactEntity {
  const DirectoryContactEntity({
    required this.key,
    required this.name,
    this.userId,
    this.kinds = const {},
    this.phones = const [],
    this.storeNames = const [],
    this.email,
    this.avatarUrl,
    this.lastInteractionAt,
    this.conversationId,
  });

  /// Identity of the row: the account id, or a source-specific fallback
  /// (`store:<id>`, `conversation:<id>`) for a contact without an account id.
  final String key;

  final String name;

  /// Account id, required to start a direct conversation.
  final String? userId;

  final Set<ContactKind> kinds;
  final List<String> phones;

  /// Stores owned by this contact (vendors only).
  final List<String> storeNames;

  final String? email;
  final String? avatarUrl;

  /// Date of the latest conversation activity with this contact, if any.
  final DateTime? lastInteractionAt;

  /// Most recent existing conversation with this contact, opened on tap
  /// instead of creating a new one.
  final String? conversationId;

  bool get canOpenConversation =>
      conversationId != null || (userId?.isNotEmpty ?? false);

  Map<String, Object?> toJson() => {
    'key': key,
    'name': name,
    'userId': userId,
    'kinds': [for (final k in kinds) k.wireName],
    'phones': phones,
    'storeNames': storeNames,
    'email': email,
    'avatarUrl': avatarUrl,
    'lastInteractionAt': lastInteractionAt?.toUtc().toIso8601String(),
    'conversationId': conversationId,
  };

  /// Reads a cached contact; `null` when the entry is unusable.
  static DirectoryContactEntity? fromJson(Map<String, dynamic> json) {
    final key = json['key'];
    final name = json['name'];
    if (key is! String || key.isEmpty || name is! String) return null;
    List<String> strings(Object? raw) =>
        raw is List ? raw.whereType<String>().toList() : const [];
    final kinds = json['kinds'];
    return DirectoryContactEntity(
      key: key,
      name: name,
      userId: json['userId'] as String?,
      kinds: {if (kinds is List) ...kinds.map(ContactKind.fromWire).nonNulls},
      phones: strings(json['phones']),
      storeNames: strings(json['storeNames']),
      email: json['email'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
      lastInteractionAt: DateTime.tryParse(
        '${json['lastInteractionAt']}',
      )?.toLocal(),
      conversationId: json['conversationId'] as String?,
    );
  }
}
