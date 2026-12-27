import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth/auth_provider.dart';
import '../storage/chat_storage.dart';

typedef WhatsAppRow = Map<String, dynamic>;

/// Outlives the screens. What an account stored leaves the device with it.
final whatsAppStoreProvider = Provider<WhatsAppStore>((ref) {
  final store = WhatsAppStore();
  ref.listen(currentUserProvider, (previous, next) {
    if (previous != null && previous.id != next?.id) store.purge(previous.id);
  });
  return store;
});

/// Everything one account sees of WhatsApp, as last known on this device.
class WhatsAppSnapshot {
  List<WhatsAppRow> conversations = [];
  String? next;

  /// Conversations older than [conversations], read for the contacts only and
  /// never written to the device.
  List<WhatsAppRow> older = [];

  /// Finished calls, from the latest, and the cursor of the older ones.
  List<WhatsAppRow> calls = [];
  String? nextCalls;

  /// The last message of each conversation already read on this device.
  Map<String, String> seen = {};

  /// The unread total Wattisend gave when it was read.
  Map<String, int> counts = {};
  final Map<String, WhatsAppThreadSnapshot> threads = {};

  /// Files on the device, by message.
  final Map<String, String> files = {};

  /// Null until the device answered: files then stay out of the disk.
  String? mediaFolder;
}

/// One conversation: its messages from the newest to the oldest, and what the
/// server said of it.
class WhatsAppThreadSnapshot {
  WhatsAppThreadSnapshot({
    this.items = const [],
    this.info = const {},
    this.next,
    this.syncedAt,
  });

  factory WhatsAppThreadSnapshot.fromJson(WhatsAppRow json) =>
      WhatsAppThreadSnapshot(
        items: (json['items'] as List).cast<WhatsAppRow>().toList(),
        info: json['info'] as WhatsAppRow? ?? const {},
        next: json['next'] as String?,
        syncedAt: json['syncedAt'] as String?,
      );

  List<WhatsAppRow> items;
  WhatsAppRow info;

  /// Cursor of the messages older than the stored ones.
  String? next;

  /// `last_at` of the conversation when it was last read from the server.
  String? syncedAt;

  WhatsAppRow toJson() => {
    'items': items,
    'info': info,
    'next': next,
    'syncedAt': syncedAt,
  };
}

/// Keeps the WhatsApp conversations of each account on the device, next to
/// the 01 Chat threads, so that they open without waiting for the network.
///
/// A device that cannot store anything only loses the memory between two
/// launches: no failure here reaches the screens.
class WhatsAppStore {
  WhatsAppStore({Future<Directory> Function()? root})
    : _root = root ?? chatStorageRoot;

  final Future<Directory> Function() _root;
  Future<void> _pending = Future<void>.value();

  /// Accounts already read, to paint their first frame when a screen reopens.
  final _memory = <String, WhatsAppSnapshot>{};

  WhatsAppSnapshot? peek(String owner) => _memory[owner];

  Future<Directory> _folder(String owner) async => Directory(
    '${(await _root()).path}/whatsapp_v1/${base64Url.encode(utf8.encode(owner))}',
  );

  /// One disk operation at a time: a purge never races a late write.
  Future<void> _run(Future<void> Function() operation) =>
      _pending = _pending.then((_) async {
        try {
          await operation();
        } catch (_) {
          // The conversations stay available in memory.
        }
      });

  Future<WhatsAppSnapshot> load(String owner) async {
    final known = _memory[owner];
    if (known != null) return known;
    final snapshot = WhatsAppSnapshot();
    await _run(() async {
      final folder = await _folder(owner);
      final media = Directory('${folder.path}/media');
      await media.create(recursive: true);
      snapshot.mediaFolder = media.path;
      await for (final file in media.list()) {
        final name = file.uri.pathSegments.last;
        if (file is File && !name.endsWith('.part')) {
          snapshot.files[name.split('.').first] = file.path;
        }
      }
      final inbox = await _read(File('${folder.path}/inbox.json'));
      if (inbox == null) return;
      snapshot.conversations = (inbox['items'] as List)
          .cast<WhatsAppRow>()
          .toList();
      snapshot.next = inbox['next'] as String?;
      snapshot.calls = (inbox['calls'] as List? ?? const [])
          .cast<WhatsAppRow>()
          .toList();
      snapshot.nextCalls = inbox['nextCalls'] as String?;
      snapshot.seen = (inbox['seen'] as Map).cast<String, String>();
      // Absent from what earlier versions stored.
      snapshot.counts = Map<String, int>.of(
        (inbox['counts'] as Map? ?? const {}).cast<String, int>(),
      );
      for (final row in snapshot.conversations) {
        final id = row['id'] as String;
        final json = await _read(File('${folder.path}/threads/$id.json'));
        if (json == null) continue;
        snapshot.threads[id] = WhatsAppThreadSnapshot.fromJson(json);
      }
    });
    return _memory.putIfAbsent(owner, () => snapshot);
  }

  /// A folder of the account that leaves the device with it; null when the
  /// device cannot store anything.
  Future<String?> folder(String owner, String name) async {
    String? path;
    await _run(() async {
      final folder = Directory('${(await _folder(owner)).path}/$name');
      await folder.create(recursive: true);
      path = folder.path;
    });
    return path;
  }

  static Future<WhatsAppRow?> _read(File file) async {
    try {
      return jsonDecode(await file.readAsString()) as WhatsAppRow;
    } catch (_) {
      // Absent, or cut short by a full disk: fetched again.
      return null;
    }
  }

  Future<void> saveInbox(String owner) => _write(
    owner,
    'inbox.json',
    (snapshot) => {
      'items': snapshot.conversations,
      'next': snapshot.next,
      'seen': snapshot.seen,
      'counts': snapshot.counts,
      'calls': snapshot.calls,
      'nextCalls': snapshot.nextCalls,
    },
  );

  Future<void> saveThread(String owner, String thread) => _write(
    owner,
    'threads/$thread.json',
    (snapshot) => snapshot.threads[thread]?.toJson(),
  );

  Future<void> _write(
    String owner,
    String name,
    WhatsAppRow? Function(WhatsAppSnapshot) content,
  ) => _run(() async {
    final snapshot = _memory[owner];
    // Purged since: nothing of this account may come back.
    if (snapshot == null) return;
    final json = content(snapshot);
    if (json == null) return;
    final file = File('${(await _folder(owner)).path}/$name');
    await file.parent.create(recursive: true);
    final partial = File('${file.path}.part');
    await partial.writeAsString(jsonEncode(json));
    await partial.rename(file.path);
  });

  /// Forgets one conversation the account no longer sees.
  Future<void> remove(String owner, String thread) {
    final snapshot = _memory[owner];
    final removed = snapshot?.threads.remove(thread);
    final files = [
      for (final item in removed?.items ?? const <WhatsAppRow>[])
        ?snapshot?.files.remove(item['id']),
    ];
    return _run(() async {
      final file = File('${(await _folder(owner)).path}/threads/$thread.json');
      if (await file.exists()) await file.delete();
      for (final path in files) {
        final media = File(path);
        if (await media.exists()) await media.delete();
      }
    });
  }

  /// Deletes a file that arrived after its account left.
  static Future<void> discard(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // Already gone with its folder.
    }
  }

  /// Leaves nothing of [owner] on the device: signed out, or access removed.
  Future<void> purge(String owner) {
    _memory.remove(owner);
    return _run(() async {
      final folder = await _folder(owner);
      for (var attempt = 0; await folder.exists(); attempt++) {
        try {
          await folder.delete(recursive: true);
        } on FileSystemException {
          // A file landed while the folder was being emptied.
          if (attempt == 4) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }
    });
  }
}
