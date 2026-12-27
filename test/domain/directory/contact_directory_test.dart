import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_entity.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_role.dart';
import 'package:supplies_chat_app/domain/entity/directory/contact_directory.dart';
import 'package:supplies_chat_app/domain/entity/directory/directory_contact_entity.dart';
import 'package:supplies_chat_app/domain/entity/directory/directory_store_entity.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';

UserEntity _user(
  String id,
  String first, {
  UserRole role = UserRole.delivery,
  List<UserRole> roles = const [],
  List<String> phones = const [],
  String email = '',
}) => UserEntity(
  id: id,
  email: email,
  firstName: first,
  lastName: '',
  role: role,
  roles: roles,
  phones: phones,
);

ConversationListEntry _chat(
  String id, {
  String? peerId,
  UserRole? role = UserRole.client,
  required DateTime date,
  String title = 'Someone',
  bool support = true,
}) => ConversationListEntry(
  conversationId: id,
  title: title,
  preview: '',
  date: date,
  peerId: peerId,
  peerRole: role,
  isSupport: support,
);

void main() {
  group('phoneKey', () {
    test('formats of the same number share a key', () {
      expect(
        ContactDirectory.phoneKey('+228 90 12 34 56'),
        ContactDirectory.phoneKey('0022890123456'),
      );
      expect(
        ContactDirectory.phoneKey('90-12-34-56'),
        ContactDirectory.phoneKey('+22890123456'),
      );
    });

    test('ignores numbers too short to identify anyone', () {
      expect(ContactDirectory.phoneKey('1234'), isNull);
      expect(ContactDirectory.phoneKey(''), isNull);
    });
  });

  group('merge', () {
    test('same account id from several sources becomes one row', () {
      final merged = ContactDirectory.merge([
        ContactDirectory.fromUser(
          _user('u1', 'Kofi', role: UserRole.vendor),
          ContactKind.vendor,
        ),
        ContactDirectory.fromInteraction(
          _chat('c1', peerId: 'u1', date: DateTime(2026, 12, 1)),
        )!,
        ContactDirectory.fromStore(
          const DirectoryStoreEntity(
            id: 's1',
            name: 'Kofi Market',
            ownerId: 'u1',
          ),
        ),
      ]);

      expect(merged, hasLength(1));
      final row = merged.single;
      expect(row.name, 'Kofi');
      expect(row.userId, 'u1');
      expect(row.kinds, {ContactKind.vendor, ContactKind.client});
      expect(row.storeNames, ['Kofi Market']);
      expect(row.conversationId, 'c1');
      expect(row.lastInteractionAt, DateTime(2026, 12, 1));
    });

    test('same phone in different formats merges distinct records', () {
      final merged = ContactDirectory.merge([
        ContactDirectory.fromUser(
          _user('driver', 'Ama', phones: ['+228 90 12 34 56']),
          ContactKind.driver,
        ),
        ContactDirectory.fromStore(
          const DirectoryStoreEntity(
            id: 's1',
            name: 'Chez Ama',
            contactPhones: ['90123456'],
          ),
        ),
      ]);

      expect(merged, hasLength(1));
      expect(merged.single.kinds, {ContactKind.driver, ContactKind.vendor});
      expect(merged.single.phones, ['+228 90 12 34 56']);
      expect(merged.single.name, 'Ama');
    });

    test('merge is transitive across id and phone links', () {
      final merged = ContactDirectory.merge([
        ContactDirectory.fromUser(
          _user('u1', 'Yao', phones: ['+22891000000']),
          ContactKind.driver,
        ),
        // Linked to u1 by phone only.
        ContactDirectory.fromStore(
          const DirectoryStoreEntity(
            id: 's1',
            name: 'Yao Shop',
            ownerId: 'u9',
            contactPhones: ['91000000'],
          ),
        ),
        // Linked to the store by owner id only.
        ContactDirectory.fromInteraction(
          _chat('c9', peerId: 'u9', date: DateTime(2026)),
        )!,
      ]);

      expect(merged, hasLength(1));
      expect(merged.single.kinds, {
        ContactKind.driver,
        ContactKind.vendor,
        ContactKind.client,
      });
    });

    test('every account role becomes a chip', () {
      final row = ContactDirectory.fromUser(
        _user(
          'u1',
          'Esi',
          role: UserRole.client,
          roles: [UserRole.client, UserRole.vendor, UserRole.delivery],
        ),
        ContactKind.vendor,
      );
      expect(row.kinds, {ContactKind.vendor, ContactKind.driver});
    });

    test('keeps the most recent conversation', () {
      final merged = ContactDirectory.merge([
        ContactDirectory.fromInteraction(
          _chat('old', peerId: 'u1', date: DateTime(2026, 1)),
        )!,
        ContactDirectory.fromInteraction(
          _chat('new', peerId: 'u1', date: DateTime(2026, 6)),
        )!,
      ]);
      expect(merged.single.conversationId, 'new');
    });

    test('distinct people stay distinct', () {
      final merged = ContactDirectory.merge([
        ContactDirectory.fromUser(_user('a', 'A'), ContactKind.driver),
        ContactDirectory.fromUser(_user('b', 'B'), ContactKind.driver),
      ]);
      expect(merged, hasLength(2));
    });
  });

  group('fromInteraction', () {
    test('colleagues are not contacts', () {
      expect(
        ContactDirectory.fromInteraction(
          _chat('c', peerId: 'x', role: UserRole.admin, date: DateTime(2026)),
        ),
        isNull,
      );
    });

    test('a support request with an unknown role counts as a client', () {
      final row = ContactDirectory.fromInteraction(
        _chat('c', role: null, date: DateTime(2026)),
      );
      expect(row?.kinds, {ContactKind.client});
      expect(row?.key, 'conversation:c');
      expect(row?.canOpenConversation, isTrue);
    });

    test('a direct conversation with an unknown peer is skipped', () {
      expect(
        ContactDirectory.fromInteraction(
          _chat('c', role: null, support: false, date: DateTime(2026)),
        ),
        isNull,
      );
    });
  });

  test('placeholder emails are dropped', () {
    final row = ContactDirectory.fromUser(
      _user('u', '', email: 'phone_22890123456_ab12cd34@01supplies.com'),
      ContactKind.driver,
    );
    expect(row.email, isNull);
  });

  test('sort: recent interaction first, then alphabetical', () {
    final sorted = ContactDirectory.sort([
      const DirectoryContactEntity(key: '1', name: 'zoé'),
      const DirectoryContactEntity(key: '2', name: 'Émile'),
      DirectoryContactEntity(
        key: '3',
        name: 'Old',
        lastInteractionAt: DateTime(2026, 1),
      ),
      DirectoryContactEntity(
        key: '4',
        name: 'Recent',
        lastInteractionAt: DateTime(2026, 6),
      ),
      const DirectoryContactEntity(key: '5', name: 'adam'),
    ]);
    expect(sorted.map((c) => c.name), [
      'Recent',
      'Old',
      'adam',
      'Émile',
      'zoé',
    ]);
  });

  group('filter', () {
    const rows = [
      DirectoryContactEntity(
        key: 'd',
        name: 'Kodjo Driver',
        kinds: {ContactKind.driver},
        phones: ['+228 90 12 34 56'],
      ),
      DirectoryContactEntity(
        key: 'v',
        name: 'Afi',
        kinds: {ContactKind.vendor, ContactKind.client},
        storeNames: ['Boutique Élégance'],
      ),
      DirectoryContactEntity(
        key: 'c',
        name: 'Séna',
        kinds: {ContactKind.client},
      ),
    ];

    List<String> keys(ContactFilter f, [String q = '']) =>
        ContactDirectory.filter(
          rows,
          filter: f,
          query: q,
        ).map((c) => c.key).toList();

    test('by kind', () {
      expect(keys(ContactFilter.all), ['d', 'v', 'c']);
      expect(keys(ContactFilter.drivers), ['d']);
      expect(keys(ContactFilter.vendors), ['v']);
      expect(keys(ContactFilter.clients), ['v', 'c']);
    });

    test('by name, accent-blind', () {
      expect(keys(ContactFilter.all, 'sena'), ['c']);
    });

    test('by store name', () {
      expect(keys(ContactFilter.all, 'elegance'), ['v']);
    });

    test('by phone, whatever the spacing', () {
      expect(keys(ContactFilter.all, '9012 34'), ['d']);
      expect(keys(ContactFilter.all, '90 12 34 56'), ['d']);
    });

    test('query and kind combine', () {
      expect(keys(ContactFilter.drivers, 'afi'), isEmpty);
    });
  });

  test('cache round trip keeps every field', () {
    final contact = DirectoryContactEntity(
      key: 'u1',
      userId: 'u1',
      name: 'Kofi',
      kinds: const {ContactKind.driver, ContactKind.vendor},
      phones: const ['+22890123456'],
      storeNames: const ['Kofi Market'],
      email: 'kofi@example.com',
      avatarUrl: 'https://example.com/a.png',
      lastInteractionAt: DateTime.utc(2026, 12, 1),
      conversationId: 'c1',
    );
    final back = DirectoryContactEntity.fromJson(contact.toJson())!;
    expect(back.toJson(), contact.toJson());
  });
}
