import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/services/chat_sounds.dart';
import 'package:supplies_chat_app/core/services/wattisend_session.dart';
import 'package:supplies_chat_app/core/services/whatsapp_updates.dart';
import 'package:supplies_chat_app/core/utils/api_types.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_repository.dart';
import 'package:supplies_chat_app/core/whatsapp/whatsapp_store.dart';
import 'package:supplies_chat_app/domain/entity/messaging/message_entity.dart';
import 'package:supplies_chat_app/presentation/pages/whatsapp/whatsapp_message_view.dart';
import 'package:supplies_chat_app/presentation/shared/models/conversation_view_data.dart';

import '../helpers/recorded_sounds.dart';

/// Wattisend as the app sees it: one customer, whose messages are [messages].
class FakeSession implements WattisendSession {
  final calls = <String>[];
  final sent = <ConnectJson>[];
  bool online = true;
  bool allowed = true;
  int? refuse;

  /// Holds the downloads until it completes.
  Completer<void>? downloading;
  String lastAt = '2026-12-12T10:00:00Z';
  int unread = 1;
  ConnectJson? holder;
  List<ConnectJson> messages = [
    {
      'id': 'photo',
      'direction': 'inbound',
      'type': 'image',
      'text': null,
      'at': '2026-12-12T10:00:00Z',
      'media': {'ready': true, 'mime_type': 'image/jpeg', 'size': 3},
    },
    {
      'id': 'first',
      'direction': 'inbound',
      'type': 'text',
      'text': 'Bonjour',
      'at': '2026-12-12T09:59:00Z',
    },
  ];

  @override
  bool temporarilyUnavailable = false;

  @override
  Set<String> permissions = const {'read', 'send'};

  /// How long the server takes to answer.
  Duration delay = Duration.zero;

  @override
  bool allows(String operation, {bool attachment = false}) => allowed;

  @override
  Future<ApiResult<ConnectJson>> request(
    String path, {
    ConnectJson? data,
    String? cursor,
    ConnectJson? query,
  }) async {
    calls.add(path);
    if (!online) return const ApiError(message: 'offline');
    if (data != null) {
      sent.add(data);
      if (refuse case final status?) {
        return ApiError(message: 'refused', statusCode: status);
      }
      final id = 'server-${sent.length}';
      if (data['operation'] == 'send') {
        lastAt = '2026-12-12T11:00:00Z';
        messages = [
          {
            'id': id,
            'direction': 'outbound',
            'type': (data['attachment'] as Map?)?['type'] ?? 'text',
            'text': data['text'],
            'status': 'pending',
            'at': '2026-12-12T11:00:00Z',
            if (data['attachment'] != null)
              'media': {'ready': true, 'filename': 'devis.pdf'},
          },
          ...messages,
        ];
      }
      return ApiSuccess(data: {'message_id': id}, statusCode: 200);
    }
    final known = lastAt;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return ApiSuccess(
      statusCode: 200,
      data: path == 'conversations'
          ? {
              'items': [
                {'id': 'a', 'name': 'Afi', 'unread': unread, 'last_at': known},
              ],
            }
          : {
              'mine': holder == null,
              'holder': ?holder,
              'can_reply': true,
              'attachments': true,
              'window_open': true,
              'items': messages,
            },
    );
  }

  @override
  Future<ApiResult<ConnectJson>> upload(
    String thread, {
    required String path,
    required String type,
    required String filename,
    void Function(double progress)? onProgress,
  }) async {
    calls.add('upload:$type:$filename');
    onProgress?.call(1);
    return const ApiSuccess(data: {'asset_id': 'asset'}, statusCode: 200);
  }

  @override
  Future<bool> download(
    String thread,
    String message,
    String target, {
    void Function(double progress)? onProgress,
  }) async {
    calls.add('download:$message');
    await downloading?.future;
    await File(target).writeAsBytes([1, 2, 3]);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late FakeSession session;
  late WhatsAppUpdates updates;
  final open = <WhatsAppRepository>[];

  WhatsAppStore store() => WhatsAppStore(root: () async => root);

  /// The app as just started: nothing in memory, only what is on the device.
  WhatsAppRepository start(
    WhatsAppStore store, {
    bool access = true,
    Duration? pollEvery,
    void Function(String, List<String>)? onSeen,
  }) {
    final repository = WhatsAppRepository(
      owner: 'agent',
      store: store,
      updates: updates,
      session: () => session,
      reconnect: () {},
      pollEvery: pollEvery,
      onSeen: onSeen,
    );
    open.add(repository);
    if (access) repository.accessChanged(const AsyncData({'read', 'send'}));
    return repository;
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 400));

  test(
    'a message, a voice note and a reaction each have their sound',
    () async {
      final sounds = recordSounds();
      final repository = start(store());
      await settle();
      await repository.send('a', text: 'Bonjour');
      final note = File('${root.path}/note.m4a')..writeAsBytesSync([1]);
      await repository.send('a', type: 'voice', path: note.path);
      await repository.send('a', reactTo: 'first', emoji: '👍');
      expect(sounds, [ChatSound.sent, ChatSound.voiceSent, ChatSound.reaction]);
      await settle();
      session.online = false;
      await repository.send('a', text: 'Encore');
      await settle();
      expect(sounds.skip(3), [ChatSound.sent, ChatSound.failed]);
    },
  );

  /// On a busy machine the disk takes longer than [settle]: waits for the
  /// result itself, and still fails when it never comes.
  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  setUp(() {
    root = Directory.systemTemp.createTempSync('whatsapp');
    session = FakeSession();
    updates = WhatsAppUpdates();
  });
  tearDown(() async {
    for (final repository in open) {
      repository.dispose();
    }
    open.clear();
    await updates.changes.close();
    root.deleteSync(recursive: true);
  });

  test('a stored conversation opens without asking the server', () async {
    start(store());
    await settle();
    expect(
      session.calls,
      containsAllInOrder(['conversations', 'conversations/a/messages']),
    );

    // Restarted without a network.
    session
      ..online = false
      ..calls.clear();
    final repository = start(store(), access: false);
    await settle();
    expect(session.calls, isEmpty);
    expect(repository.conversations.single['name'], 'Afi');
    expect(repository.thread('a')!.items, hasLength(2));
    expect(File(repository.file('photo')!).existsSync(), isTrue);

    session.online = true;
    repository.accessChanged(const AsyncData({'read', 'send'}));
    await settle();
    session.calls.clear();
    repository.open('a');
    await settle();
    // Read once since the restart, then never again until something changes.
    repository
      ..close('a')
      ..open('a');
    await settle();
    expect(
      session.calls.where((call) => call.endsWith('messages')).length,
      lessThanOrEqualTo(1),
    );
    session.calls.clear();
    repository
      ..close('a')
      ..open('a');
    await settle();
    expect(session.calls, isEmpty);
  });

  void receives(String id, String at, int total) {
    session
      ..lastAt = at
      ..unread = total
      ..messages = [
        {'id': id, 'direction': 'inbound', 'type': 'text', 'text': 'cc'},
        ...session.messages,
      ];
    updates.changes.add('*');
  }

  test('reading what the assistant answers empties the count', () async {
    session
      ..unread = 11
      ..holder = {'kind': 'assistant'};
    final cleared = <(String, String)>[];
    final repository = start(
      store(),
      onSeen: (thread, messages) => cleared.add((thread, messages.first)),
    );
    await settle();
    int unread() => repository.unread(repository.conversations.single);
    expect(unread(), 11);
    repository
      ..open('a')
      ..seen('a')
      ..seen('a', typing: true);
    await settle();
    expect(unread(), 0);
    expect(session.sent.map((sent) => (sent['operation'], sent['typing'])), [
      ('read', false),
    ]);
    expect(cleared, [('a', 'photo')]);

    // Emptied by Wattisend: the next message counts for one.
    session.unread = 0;
    await repository.refresh();
    receives('cc', '2026-12-12T10:05:00Z', 1);
    await until(() => unread() == 1);
    receives('cc2', '2026-12-12T10:06:00Z', 2);
    await until(() => unread() == 2);
  });

  test('what an earlier version stored keeps working', () async {
    session
      ..unread = 11
      ..holder = {'kind': 'assistant'};
    start(store());
    await settle();
    final inbox = root
        .listSync(recursive: true)
        .whereType<File>()
        .singleWhere((file) => file.path.endsWith('inbox.json'));
    final stored = jsonDecode(inbox.readAsStringSync()) as Map;
    inbox.writeAsStringSync(jsonEncode({...stored}..remove('counts')));

    final repository = start(store());
    receives('cc', '2026-12-12T10:05:00Z', 12);
    await until(() => repository.conversations.firstOrNull?['unread'] == 12);
    expect(repository.conversations.single['unread'], 12);
    repository
      ..open('a')
      ..seen('a');
    await settle();
    expect(repository.unread(repository.conversations.single), 0);
    expect(session.sent.single['operation'], 'read');
  });

  test('what a colleague holds is not read for them', () async {
    session
      ..unread = 11
      ..holder = {'kind': 'agent', 'name': 'Kofi'};
    final repository = start(store());
    await settle();
    repository
      ..open('a')
      ..seen('a');
    await settle();
    expect(session.sent, isEmpty);
    // The total of the team goes on; the agent only counts what is new.
    receives('cc', '2026-12-12T10:05:00Z', 12);
    await until(() => repository.conversations.single['unread'] == 12);
    expect(repository.unread(repository.conversations.single), 1);
    await settle();
    final restarted = start(store(), access: false);
    await until(() => restarted.conversations.isNotEmpty);
    expect(restarted.unread(restarted.conversations.single), 1);
  });

  test('a live update brings the new message and stores it', () async {
    final repository = start(store());
    await settle();
    repository.open('a');
    session
      ..lastAt = '2026-12-12T10:05:00Z'
      ..messages = [
        {
          'id': 'new',
          'direction': 'inbound',
          'type': 'text',
          'text': 'Toujours là ?',
          'at': '2026-12-12T10:05:00Z',
        },
        ...session.messages,
      ];
    updates.changes.add('*');
    await until(() => repository.thread('a')?.items.first['id'] == 'new');
    expect(repository.thread('a')!.items.first['id'], 'new');
    expect(repository.unread(repository.conversations.single), 1);
    repository.seen('a');
    expect(repository.unread(repository.conversations.single), 0);
    await settle();
    expect(session.sent.single['operation'], 'read');
    expect(
      start(store(), access: false).thread('a'),
      isNull,
      reason: 'read from the disk asynchronously',
    );
    await settle();
    expect(open.last.thread('a')!.items.first['id'], 'new');
  });

  test('a change announced during a read is not lost', () async {
    final repository = start(store());
    await settle();
    session.delay = const Duration(milliseconds: 500);
    updates.changes.add('*');
    await settle();
    // The server is already answering with the previous state.
    session.lastAt = '2026-12-12T10:05:00Z';
    updates.changes.add('*');
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(repository.conversations.single['last_at'], '2026-12-12T10:05:00Z');
  });

  test('a message shows even when its announcement was lost', () async {
    final repository = start(
      store(),
      pollEvery: const Duration(milliseconds: 100),
    );
    await settle();
    repository.open('a');
    session
      ..lastAt = '2026-12-12T10:05:00Z'
      ..messages = [
        {
          'id': 'new',
          'direction': 'inbound',
          'type': 'text',
          'text': 'Vous êtes là ?',
          'at': '2026-12-12T10:05:00Z',
        },
        ...session.messages,
      ];
    await settle();
    await settle();
    expect(repository.conversations.single['last_at'], session.lastAt);
    expect(repository.thread('a')!.items.first['id'], 'new');
  });

  test('a file is sent in the background and never downloaded back', () async {
    final repository = start(store());
    await settle();
    final source = File('${root.path}/devis.pdf')..writeAsBytesSync([7, 7]);
    unawaited(
      repository.send(
        'a',
        text: 'Le devis',
        type: 'document',
        path: source.path,
        filename: 'devis.pdf',
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await settle();
    expect(session.calls, contains('upload:document:devis.pdf'));
    expect(session.sent.single['attachment'], {
      'type': 'document',
      'asset_id': 'asset',
    });
    final row = repository.thread('a')!.items.first;
    expect(row['id'], 'server-1');
    expect(row['local'], isNull);
    expect(File(repository.file('server-1')!).readAsBytesSync(), [7, 7]);
    expect(session.calls, isNot(contains('download:server-1')));
  });

  test('a message that could not leave stays and can be sent again', () async {
    final repository = start(store());
    await settle();
    session.online = false;
    await repository.send('a', text: 'Bonjour Afi', replyTo: 'first');
    expect(repository.thread('a')!.items.first['local'], 'sending');
    await settle();
    final row = repository.thread('a')!.items.first;
    expect(row['local'], 'failed');
    // Still there after a restart, with the same request number.
    final again = start(store(), access: false);
    await settle();
    final stored = again.thread('a')!.items.first;
    expect(stored['request_id'], row['request_id']);
    session.online = true;
    again.retrySend('a', stored['id'] as String);
    await settle();
    expect(session.sent.single['request_id'], row['request_id']);
    expect(session.sent.single['reply_to'], 'first');
    expect(again.thread('a')!.items.where((r) => r['local'] != null), isEmpty);

    session.refuse = 422;
    await again.send('a', text: 'Refusé');
    await settle();
    final refused = again.thread('a')!.items.first;
    expect(refused['error'], startsWith('Message refusé'));
    again.discard('a', refused['id'] as String);
    expect(again.thread('a')!.items.first['id'], 'server-1');
  });

  test('losing access leaves nothing on the device, an outage does', () async {
    final repository = start(store());
    await settle();
    session.temporarilyUnavailable = true;
    repository.accessChanged(const AsyncData({}));
    expect(repository.offline, isTrue);
    expect(repository.conversations, isNotEmpty);
    session.temporarilyUnavailable = false;
    repository.accessChanged(const AsyncData({}));
    expect(repository.conversations, isEmpty);
    List<String> left() => [
      for (final file in root.listSync(recursive: true).whereType<File>())
        file.path,
    ];
    await settle();
    await until(() => left().isEmpty);
    // Nothing may be written back afterwards either.
    await settle();
    expect(left(), isEmpty);
  });

  test('a file that arrives as the access goes leaves nothing', () async {
    session.downloading = Completer();
    final repository = start(store());
    await settle();
    expect(session.calls, contains('download:photo'));
    repository.accessChanged(const AsyncData({}));
    await settle();
    session.downloading!.complete();
    await settle();
    expect(root.listSync(recursive: true).whereType<File>(), isEmpty);
  });

  test('messages use the 01 Chat bubbles', () async {
    session.messages = [
      {
        'id': 'r',
        'direction': 'inbound',
        'type': 'reaction',
        'at': '2026-12-12T10:06:00Z',
        'reaction': {'to': 'video', 'emoji': '👍'},
      },
      {
        'id': 'video',
        'direction': 'outbound',
        'type': 'video',
        'status': 'read',
        'at': '2026-12-12T10:05:00Z',
        'media': {'ready': true, 'mime_type': 'video/mp4', 'size': 9},
      },
      {
        'id': 'voice',
        'direction': 'inbound',
        'type': 'voice',
        'at': '2026-12-12T10:04:00Z',
        'media': {'ready': true, 'mime_type': 'audio/ogg'},
      },
      {
        'id': 'place',
        'direction': 'inbound',
        'type': 'location',
        'at': '2026-12-12T10:03:00Z',
        'location': {'latitude': 6.13, 'longitude': 1.22, 'label': 'Lomé'},
      },
      {
        'id': 'card',
        'direction': 'inbound',
        'type': 'contacts',
        'at': '2026-12-12T10:02:00Z',
        'contacts': [
          {
            'name': 'Kossi',
            'phones': ['+22890000001'],
          },
        ],
      },
    ];
    final repository = start(store());
    await settle();
    final view = WhatsAppMessageView(
      repository: repository,
      thread: 'a',
      customer: 'Afi',
    );
    final messages = {
      for (final row in view.rows) row['id']: view.message(row),
    };
    expect(messages.keys, ['video', 'voice', 'place', 'card']);
    expect(messages['video']!.reaction, '👍');
    expect(messages['video']!.documents.single.isVideo, isTrue);
    expect(messages['video']!.status, MessageStatus.read);
    expect(messages['voice']!.isVoice, isTrue);
    expect(messages['voice']!.voice!.source, repository.file('voice'));
    expect(messages['place']!.location!.address, 'Lomé');
    expect(messages['card']!.text, contains('Kossi\n+22890000001'));
    final voice = view.entity(
      view.rows.firstWhere((row) => row['id'] == 'voice'),
      path: repository.file('voice'),
    );
    expect(voice.type, MessageType.audio);
    expect(voice.attachmentDetails.single.extension, 'ogg');
  });
}
