import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/messaging/message_model.dart';
import '../../../domain/entity/messaging/message_entity.dart';
import '../../storage/chat_storage.dart';

final threadSnapshotStoreProvider = Provider<ThreadSnapshotStore>(
  (_) => ThreadSnapshotStore(),
);

class ThreadSnapshot {
  const ThreadSnapshot(
    this.messages,
    this.validatedAt,
    this.hasMore,
    this.readId,
  );

  final List<MessageEntity> messages;
  final DateTime? validatedAt;
  final bool hasMore;
  final String? readId;
}

/// The local history of every thread opened on this device, per account.
///
/// A thread is fetched from the server once, the first time it is opened.
/// From then on everything it receives is added here, by the open thread or
/// by the realtime events of the inbox, and older pages read while scrolling
/// up are kept too: nothing is trimmed, so that the thread opens from the
/// device and the server is only asked for what is missing.
class ThreadSnapshotStore {
  ThreadSnapshotStore({Future<Directory> Function()? root})
    : _root = root ?? _permanentRoot;

  static const _folder = 'chat_threads_v1';

  static Future<Directory> _permanentRoot() async {
    final root = await chatStorageRoot();
    await adoptLegacyFolder(root, _folder);
    return root;
  }

  /// Threads held in memory, to open in their first frame. The disk keeps
  /// them all.
  static const _memoryThreads = 60;
  final Future<Directory> Function() _root;
  Future<void> _pending = Future<void>.value();

  /// Resolved once, so that [peek] can name a file without awaiting.
  Directory? _rootDirectory;

  /// Snapshots already read or written, keyed by file path, most recent last.
  ///
  /// A thread opened from here is painted in its very first frame. Read from
  /// disk, even a fast load leaves a frame without messages, and the screen
  /// showed a spinner during the opening transition of a thread seen seconds
  /// earlier.
  final Map<String, ThreadSnapshot> _memory = {};

  static String scope(String value) => base64Url.encode(utf8.encode(value));

  static String playbackScope(String owner, String thread) =>
      '${scope(owner)}.${scope(thread)}';

  Future<File> _file(String owner, String thread) async {
    final root = _rootDirectory ??= await _root();
    return File(_path(root, owner, thread));
  }

  static String _path(Directory root, String owner, String thread) =>
      '${root.path}/$_folder/${scope(owner)}/${scope(thread)}.json';

  /// The snapshot of a thread, if this session already read or wrote it.
  ///
  /// Synchronous on purpose: it lets a thread open without a loading frame.
  /// A null answer only means "not in memory"; [load] still checks the disk.
  ThreadSnapshot? peek(String owner, String thread) {
    final root = _rootDirectory;
    if (root == null) return null;
    return _memory[_path(root, owner, thread)];
  }

  void _remember(String path, ThreadSnapshot? snapshot) {
    _memory.remove(path);
    if (snapshot == null) return;
    _memory[path] = snapshot;
    while (_memory.length > _memoryThreads) {
      _memory.remove(_memory.keys.first);
    }
  }

  Future<T?> _run<T>(Future<T> Function() operation) {
    final result = _pending.then((_) async {
      try {
        return await operation();
      } catch (_) {
        return null;
      }
    });
    _pending = result.then<void>((_) {});
    return result;
  }

  Future<ThreadSnapshot?> _read(File file) async {
    if (!await file.exists()) {
      _remember(file.path, null);
      return null;
    }
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    final messages = (json['messages'] as List)
        .cast<Map<String, dynamic>>()
        .map((item) => MessageModel.fromJson(item).toEntity())
        .toList();
    final snapshot = ThreadSnapshot(
      messages,
      DateTime.tryParse(json['validatedAt']?.toString() ?? ''),
      json['hasMore'] == true,
      json['readId'] as String?,
    );
    _remember(file.path, snapshot);
    return snapshot;
  }

  Future<ThreadSnapshot?> load(String owner, String thread) =>
      _run<ThreadSnapshot?>(() async => _read(await _file(owner, thread)));

  Future<void> save(
    String owner,
    String thread,
    List<MessageEntity> messages, {
    required bool hasMore,
    DateTime? validatedAt,
  }) async {
    await _run(() async {
      final file = await _file(owner, thread);
      final previous = await _read(file);
      final confirmed = messages
          .where((m) => !m.isPending && !m.isFailed)
          .toList();
      if (previous == null && validatedAt == null) return;
      await _write(
        file,
        ThreadSnapshot(
          confirmed,
          validatedAt ?? previous?.validatedAt,
          hasMore,
          previous?.readId,
        ),
      );
    });
  }

  Future<void> append(String owner, MessageEntity message) =>
      _update(owner, message.conversationId, (snapshot) {
        if (snapshot.messages.any((m) => m.id == message.id)) return null;
        final messages = [...snapshot.messages, message]..sort(compareMessages);
        return ThreadSnapshot(
          messages,
          snapshot.validatedAt,
          snapshot.hasMore,
          snapshot.readId,
        );
      }, createIfMissing: true);

  Future<void> markRead(String owner, String thread, String id) => _update(
    owner,
    thread,
    (s) => ThreadSnapshot(s.messages, s.validatedAt, s.hasMore, id),
  );

  Future<void> expire(String owner, String thread) => _update(
    owner,
    thread,
    (s) => ThreadSnapshot(s.messages, null, s.hasMore, s.readId),
  );

  Future<void> remove(String owner, String thread) async {
    await _run(() async {
      final file = await _file(owner, thread);
      _remember(file.path, null);
      if (await file.exists()) await file.delete();
    });
  }

  Future<void> _update(
    String owner,
    String thread,
    ThreadSnapshot? Function(ThreadSnapshot) update, {
    bool createIfMissing = false,
  }) async {
    await _run(() async {
      final file = await _file(owner, thread);
      final snapshot = await _read(file);
      if (snapshot == null && !createIfMissing) return;
      final next = update(
        snapshot ?? const ThreadSnapshot([], null, true, null),
      );
      if (next == null) return;
      await _write(file, next);
    });
  }

  static int compareMessages(MessageEntity a, MessageEntity b) {
    final time = a.sentAt.compareTo(b.sentAt);
    return time == 0 ? a.id.compareTo(b.id) : time;
  }

  Future<void> _write(File file, ThreadSnapshot snapshot) async {
    await file.parent.create(recursive: true);
    final partial = File('${file.path}.part');
    await partial.writeAsString(
      jsonEncode({
        'validatedAt': snapshot.validatedAt?.toUtc().toIso8601String(),
        'hasMore': snapshot.hasMore,
        'readId': snapshot.readId,
        'messages': [
          for (final message in snapshot.messages)
            MessageModel.toSnapshot(message),
        ],
      }),
    );
    await partial.rename(file.path);
    _remember(file.path, snapshot);
  }
}
