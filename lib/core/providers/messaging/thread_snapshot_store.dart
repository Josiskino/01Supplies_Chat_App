import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../data/models/messaging/message_model.dart';
import '../../../domain/entity/messaging/message_entity.dart';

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

/// A bounded, account-scoped cache for server-confirmed messages.
class ThreadSnapshotStore {
  ThreadSnapshotStore({Future<Directory> Function()? root})
    : _root = root ?? getTemporaryDirectory;

  static const freshness = Duration(minutes: 2);
  static const _maxMessages = 150;
  static const _maxThreads = 60;
  final Future<Directory> Function() _root;
  Future<void> _pending = Future<void>.value();

  static String scope(String value) => base64Url.encode(utf8.encode(value));

  static String playbackScope(String owner, String thread) =>
      '${scope(owner)}.${scope(thread)}';

  Future<File> _file(String owner, String thread) async {
    final root = await _root();
    return File(
      '${root.path}/chat_threads_v1/${scope(owner)}/${scope(thread)}.json',
    );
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
    if (!await file.exists()) return null;
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    final messages = (json['messages'] as List)
        .cast<Map<String, dynamic>>()
        .map((item) => MessageModel.fromJson(item).toEntity())
        .toList();
    return ThreadSnapshot(
      messages,
      DateTime.tryParse(json['validatedAt']?.toString() ?? ''),
      json['hasMore'] == true,
      json['readId'] as String?,
    );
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
      final removed = confirmed.length > _maxMessages;
      await _write(
        file,
        ThreadSnapshot(
          removed
              ? confirmed.sublist(confirmed.length - _maxMessages)
              : confirmed,
          validatedAt ?? previous?.validatedAt,
          hasMore || removed,
          previous?.readId,
        ),
      );
      if (previous == null) await _prune(file);
    });
  }

  Future<void> append(String owner, MessageEntity message) =>
      _update(owner, message.conversationId, (snapshot) {
        if (snapshot.messages.any((m) => m.id == message.id)) return null;
        final messages = [...snapshot.messages, message]..sort(compareMessages);
        final removed = messages.length > _maxMessages;
        return ThreadSnapshot(
          removed ? messages.sublist(messages.length - _maxMessages) : messages,
          snapshot.validatedAt,
          snapshot.hasMore || removed,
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
      if (snapshot == null) await _prune(file);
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
  }

  Future<void> _prune(File newest) async {
    final files = await newest.parent
        .list()
        .where(
          (item) =>
              item is File &&
              item.path.endsWith('.json') &&
              item.path != newest.path,
        )
        .cast<File>()
        .toList();
    if (files.length < _maxThreads) return;
    final dated = await Future.wait([
      for (final file in files)
        file.lastModified().then((time) => (file, time)),
    ]);
    dated.sort((a, b) => b.$2.compareTo(a.$2));
    for (final (file, _) in dated.skip(_maxThreads - 1)) {
      await file.delete();
    }
  }
}
