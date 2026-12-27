import '../auth/user_entity.dart';
import '../auth/user_role.dart';
import '../messaging/conversation_list_entry.dart';
import 'directory_contact_entity.dart';
import 'directory_store_entity.dart';

/// Pure merge, sort and filter rules of the contacts directory.
///
/// Kept free of Flutter and Riverpod so every rule is unit-tested on plain
/// values: the directory joins four independently paginated sources, and a
/// duplicate or a missing row is only visible to the agent scrolling the list.
abstract final class ContactDirectory {
  /// Digits that identify a phone number regardless of its formatting.
  ///
  /// The same number is stored as `+228 90 12 34 56`, `0022890123456` or
  /// `90123456` depending on the account's age. The last eight digits are the
  /// subscriber number in Togo and stay identical across those forms; numbers
  /// too short to be meaningful are ignored rather than merged by accident.
  static String? phoneKey(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8) return null;
    return digits.substring(digits.length - 8);
  }

  /// A driver or vendor account as a directory row.
  static DirectoryContactEntity fromUser(UserEntity user, ContactKind kind) {
    final kinds = <ContactKind>{kind};
    final roles = {if (user.role != null) user.role!, ...user.roles};
    if (roles.contains(UserRole.delivery)) kinds.add(ContactKind.driver);
    if (roles.contains(UserRole.vendor)) kinds.add(ContactKind.vendor);
    return DirectoryContactEntity(
      key: user.id,
      userId: user.id.isEmpty ? null : user.id,
      name: _nameOf(user),
      kinds: kinds,
      phones: user.phones,
      email: _realEmail(user.email),
      avatarUrl: user.avatarUrl,
    );
  }

  /// A client account as a directory row. Nearly every account also holds the
  /// client role, so a driver or a vendor keeps that label only.
  static DirectoryContactEntity fromClient(UserEntity user) {
    final contact = fromUser(user, ContactKind.client);
    if (contact.kinds.length == 1) return contact;
    return DirectoryContactEntity(
      key: contact.key,
      userId: contact.userId,
      name: contact.name,
      kinds: {...contact.kinds}..remove(ContactKind.client),
      phones: contact.phones,
      email: contact.email,
      avatarUrl: contact.avatarUrl,
    );
  }

  /// Someone who writes to the team on WhatsApp, or `null` without a number:
  /// WhatsApp can hide it behind a username.
  static DirectoryContactEntity? fromWhatsApp({
    required String conversation,
    required String? name,
    required String? phone,
  }) {
    final digits = phone?.replaceAll(RegExp(r'\D'), '') ?? '';
    if (digits.length < 8) return null;
    final known = name?.trim() ?? '';
    return DirectoryContactEntity(
      key: 'whatsapp:$conversation',
      // Without a name, Wattisend gives the number instead.
      name: _numberOnly.hasMatch(known) ? '' : known,
      kinds: const {ContactKind.wattisend},
      phones: ['+$digits'],
    );
  }

  static final _numberOnly = RegExp(r'^[+0-9() .-]+$');

  static const _teamRoles = {
    UserRole.admin,
    UserRole.support,
    UserRole.superAdmin,
  };

  static bool isTeam(UserEntity user) =>
      {?user.role, ...user.roles}.any(_teamRoles.contains);

  /// Everyone whose contact card can be sent to somebody: a name or a number
  /// to show, a number to call, nobody of the [team].
  ///
  /// The numbers of the team count too: a colleague who wrote on WhatsApp, or
  /// opened a store, is still a colleague.
  static List<DirectoryContactEntity> shareable(
    Iterable<DirectoryContactEntity> rows, {
    Iterable<UserEntity> team = const [],
  }) {
    final ids = {for (final user in team) user.id};
    final phones = {
      for (final user in team)
        for (final phone in user.phones) ?phoneKey(phone),
    };
    final merged = merge([
      for (final row in rows)
        if (!ids.contains(row.userId) &&
            !row.phones.any((phone) => phones.contains(phoneKey(phone))))
          row,
    ]);
    return [
      for (final row in merged)
        if (row.phones.any((phone) => phoneKey(phone) != null)) row,
    ];
  }

  /// The letter [name] is filed under, `#` when it starts with anything else.
  static String initial(String name) {
    final text = normalize(name.trim());
    if (text.isEmpty) return '#';
    final code = text.codeUnitAt(0);
    return code >= 0x61 && code <= 0x7a ? text[0].toUpperCase() : '#';
  }

  /// What has no letter first (a number without a name, then a name that
  /// starts with a sign), then A to Z, accent- and case-blind.
  static List<DirectoryContactEntity> alphabetical(
    Iterable<DirectoryContactEntity> rows,
  ) {
    final keyed = [
      for (final row in rows)
        (
          row: row,
          text: row.name.trim().isEmpty
              ? row.phones.join()
              : normalize(row.name.trim()),
          at: initial(row.name),
        ),
    ];
    keyed.sort((a, b) {
      if (a.at != b.at) {
        if (a.at == '#') return -1;
        if (b.at == '#') return 1;
      }
      final byName = a.text.compareTo(b.text);
      return byName != 0 ? byName : a.row.key.compareTo(b.row.key);
    });
    return [for (final item in keyed) item.row];
  }

  /// A store as a directory row, attached to its owner's account when known.
  static DirectoryContactEntity fromStore(DirectoryStoreEntity store) {
    final ownerId = store.ownerId?.isNotEmpty == true ? store.ownerId : null;
    final ownerName = store.ownerName?.trim() ?? '';
    return DirectoryContactEntity(
      key: ownerId ?? 'store:${store.id}',
      userId: ownerId,
      name: ownerName.isNotEmpty ? ownerName : store.name,
      kinds: const {ContactKind.vendor},
      phones: [...store.ownerPhones, ...store.contactPhones],
      storeNames: [if (store.name.trim().isNotEmpty) store.name.trim()],
      email: _realEmail(store.ownerEmail ?? store.contactEmail),
      avatarUrl: store.ownerAvatarUrl ?? store.logoUrl,
    );
  }

  /// A conversation of the inbox as a directory row, or `null` when its peer
  /// is a colleague or cannot be identified.
  ///
  /// A support request whose author's role did not resolve still comes from
  /// outside the team (clients, drivers and vendors open tickets; agents do
  /// not), so it counts as a client rather than being dropped.
  static DirectoryContactEntity? fromInteraction(ConversationListEntry entry) {
    final kind = switch (entry.peerRole) {
      UserRole.client => ContactKind.client,
      UserRole.delivery => ContactKind.driver,
      UserRole.vendor => ContactKind.vendor,
      null when entry.isSupport || entry.ticketId != null => ContactKind.client,
      _ => null,
    };
    if (kind == null) return null;
    final peerId = entry.peerId?.isNotEmpty == true ? entry.peerId : null;
    return DirectoryContactEntity(
      key: peerId ?? 'conversation:${entry.conversationId}',
      userId: peerId,
      name: entry.title,
      kinds: {kind},
      avatarUrl: entry.avatarUrl,
      lastInteractionAt: entry.date,
      conversationId: entry.conversationId,
    );
  }

  /// Merges rows that designate the same person: same account id, or a
  /// shared phone number. The merge is transitive, so an account matched by
  /// id to a store and by phone to a conversation yields one row.
  ///
  /// Earlier rows win for the name and avatar: callers pass account rows
  /// before stores and conversations, whose names are less reliable.
  static List<DirectoryContactEntity> merge(
    Iterable<DirectoryContactEntity> rows,
  ) {
    final list = rows.toList();
    final parent = List<int>.generate(list.length, (i) => i);
    int find(int i) {
      while (parent[i] != i) {
        parent[i] = parent[parent[i]];
        i = parent[i];
      }
      return i;
    }

    void union(int a, int b) {
      final ra = find(a);
      final rb = find(b);
      if (ra == rb) return;
      // The lower index stays the root, so the group keeps the order and the
      // priority of its first row.
      if (ra < rb) {
        parent[rb] = ra;
      } else {
        parent[ra] = rb;
      }
    }

    final owners = <String, int>{};
    for (var i = 0; i < list.length; i++) {
      final row = list[i];
      final keys = <String>[
        'key:${row.key}',
        if (row.userId != null) 'key:${row.userId}',
        for (final phone in row.phones)
          if (phoneKey(phone) case final key?) 'phone:$key',
      ];
      for (final key in keys) {
        final owner = owners[key];
        if (owner == null) {
          owners[key] = i;
        } else {
          union(owner, i);
        }
      }
    }

    final groups = <int, List<DirectoryContactEntity>>{};
    for (var i = 0; i < list.length; i++) {
      (groups[find(i)] ??= []).add(list[i]);
    }
    return [for (final group in groups.values) _fold(group)];
  }

  static DirectoryContactEntity _fold(List<DirectoryContactEntity> group) {
    if (group.length == 1) return group.single;
    final userId = group.map((r) => r.userId).nonNulls.firstOrNull;
    final name = group
        .map((r) => r.name.trim())
        .firstWhere((n) => n.isNotEmpty, orElse: () => '');
    final phones = <String>[];
    final phoneKeys = <String>{};
    for (final phone in group.expand((r) => r.phones)) {
      final key = phoneKey(phone) ?? phone;
      if (phoneKeys.add(key)) phones.add(phone);
    }
    DirectoryContactEntity? latest;
    for (final row in group) {
      final at = row.lastInteractionAt;
      if (at == null) continue;
      if (latest == null || at.isAfter(latest.lastInteractionAt!)) {
        latest = row;
      }
    }
    return DirectoryContactEntity(
      key: userId ?? group.first.key,
      userId: userId,
      name: name,
      kinds: {for (final row in group) ...row.kinds},
      phones: phones,
      storeNames: {for (final row in group) ...row.storeNames}.toList(),
      email: group.map((r) => r.email).nonNulls.firstOrNull,
      avatarUrl: group.map((r) => r.avatarUrl).nonNulls.firstOrNull,
      lastInteractionAt: latest?.lastInteractionAt,
      conversationId: latest?.conversationId,
    );
  }

  /// Recent interaction first, then alphabetical (accent- and case-blind).
  static List<DirectoryContactEntity> sort(
    Iterable<DirectoryContactEntity> rows,
  ) {
    final sorted = rows.toList();
    sorted.sort((a, b) {
      final at = a.lastInteractionAt;
      final bt = b.lastInteractionAt;
      if (at != null && bt != null) {
        final byDate = bt.compareTo(at);
        if (byDate != 0) return byDate;
      } else if (at != null) {
        return -1;
      } else if (bt != null) {
        return 1;
      }
      final byName = normalize(a.name).compareTo(normalize(b.name));
      return byName != 0 ? byName : a.key.compareTo(b.key);
    });
    return sorted;
  }

  /// Rows matching [filter] and [query] (name, phone, store name, email).
  ///
  /// A query made of digits is also compared digit-to-digit, so `90 12`
  /// finds `+228 90123456`.
  static List<DirectoryContactEntity> filter(
    List<DirectoryContactEntity> rows, {
    ContactFilter filter = ContactFilter.all,
    String query = '',
  }) {
    final kind = filter.kind;
    final text = normalize(query.trim());
    final digits = query.replaceAll(RegExp(r'\D'), '');
    final digitQuery =
        digits.length >= 2 && !RegExp(r'[a-zA-Z]').hasMatch(query)
        ? digits
        : null;
    return rows.where((row) {
      if (kind != null && !row.kinds.contains(kind)) return false;
      if (text.isEmpty) return true;
      final haystack = normalize(
        [row.name, ...row.storeNames, ...row.phones, ?row.email].join(' '),
      );
      if (haystack.contains(text)) return true;
      if (digitQuery == null) return false;
      return row.phones.any(
        (p) => p.replaceAll(RegExp(r'\D'), '').contains(digitQuery),
      );
    }).toList();
  }

  /// Lower-case text without the accents used in French names.
  static String normalize(String value) {
    const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ';
    const to = 'aaaaaaceeeeiiiinooooouuuuyyoa';
    final buffer = StringBuffer();
    for (final rune in value.toLowerCase().runes) {
      final char = String.fromCharCode(rune);
      final index = from.indexOf(char);
      buffer.write(index >= 0 ? to[index] : char);
    }
    return buffer.toString();
  }

  static String _nameOf(UserEntity user) {
    final full = '${user.firstName} ${user.lastName}'.trim();
    if (full.isNotEmpty) return full;
    return _realEmail(user.email) ?? '';
  }

  /// Accounts created by phone carry a generated placeholder address
  /// (`phone_<digits>_<key>@01supplies.com`), and deleted accounts an
  /// anonymized one: both are noise in a directory. Same patterns as the
  /// backend's `placeholderEmail.util.ts`.
  static String? _realEmail(String? email) {
    final value = email?.trim() ?? '';
    if (value.isEmpty || !value.contains('@')) return null;
    if (_placeholderEmail.hasMatch(value.toLowerCase())) return null;
    return value;
  }

  static final _placeholderEmail = RegExp(
    r'^(phone_\d+_[0-9a-f]+|deleted-acc-[0-9a-f]+-[0-9a-f]+)@01supplies\.com$',
  );
}
