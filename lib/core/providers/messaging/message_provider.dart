import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../data/datasources/abstract/messaging/message_datasource_contract.dart';
import '../../../data/datasources/remote/message_remote_datasource.dart';
import '../../../data/repository/message_repository_impl.dart';
import '../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../../domain/entity/messaging/message_attachment_entity.dart';
import '../../../domain/entity/messaging/message_entity.dart';
import '../../../domain/repository/messaging/message_repository.dart';
import '../../../domain/usecases/messaging/message_usecases.dart';
import '../../abstract/failure.dart';
import '../../services/audio_recording_service.dart';
import '../../services/chat_sounds.dart';
import '../../services/document_file_service.dart';
import '../auth/auth_provider.dart';
import '../../../domain/repository/media/media_repository.dart';
import '../media/media_provider.dart';
import '../realtime/realtime_provider.dart';
import '../realtime/push_provider.dart';
import 'support_provider.dart';
import 'thread_snapshot_store.dart';
import '../request/api_provider.dart';

part 'message_provider.g.dart';

// ── Infrastructure ──────────────────────────────────────────────────────────

@riverpod
MessageDataSourceContract messageDataSource(Ref ref) =>
    MessageRemoteDataSource(ref.watch(apiClientProvider));

@riverpod
MessageRepository messageRepository(Ref ref) =>
    MessageRepositoryImpl(ref.watch(messageDataSourceProvider));

// ── Use cases ───────────────────────────────────────────────────────────────

@riverpod
FetchMessagesUseCase fetchMessagesUseCase(Ref ref) =>
    FetchMessagesUseCase(ref.watch(messageRepositoryProvider));

@riverpod
SendMessageUseCase sendMessageUseCase(Ref ref) =>
    SendMessageUseCase(ref.watch(messageRepositoryProvider));

@riverpod
MarkReadUseCase markReadUseCase(Ref ref) =>
    MarkReadUseCase(ref.watch(messageRepositoryProvider));

// ── Notifier ────────────────────────────────────────────────────────────────

/// Ce qu'un fil peut être.
///
/// « Non participant » est un **état**, pas un échec. Le représenter par une
/// exception le faisait retenter indéfiniment par Riverpod, avec son backoff
/// exponentiel : le fil repassait en chargement toutes les quelques secondes et
/// l'écran restait bloqué sur son indicateur, sans jamais afficher le motif.
sealed class ThreadState {
  const ThreadState();
}

/// Le fil est accessible.
class ThreadMessages extends ThreadState {
  const ThreadMessages(
    this.messages, {
    this.syncError,
    this.catchingUp = false,
  });
  final String? syncError;
  final List<MessageEntity> messages;

  /// Shown from the local copy while the server is asked for news. Cleared
  /// by the first update published after it.
  final bool catchingUp;
}

/// Le dossier n'a pas été pris en charge : l'API refuse la lecture.
class ThreadLocked extends ThreadState {
  const ThreadLocked();
}

/// The conversation a forwarded message is taken from. Its files are only
/// brought to the device when their turn comes.
abstract interface class OutgoingSource {
  /// Throws when the message may not leave any more: edited, deleted, or the
  /// destination was closed meanwhile.
  void check();

  /// The file at [index], on the device.
  Future<String> file(int index);

  /// The server kept it as [messageId].
  Future<void> sent(String messageId);

  /// It could not leave: its bubble offers to try again.
  void failed();

  /// Nothing will be asked any more.
  void close();
}

/// One outgoing message waiting in the thread's outbox: a plain text (no
/// [paths]) or a batch of attachments.
///
/// It is shown at once as a pending bubble, then sent in order; a failure
/// leaves it in place, marked failed, for a retry or a discard.
class OutgoingAttachment {
  OutgoingAttachment({
    this.source,
    required this.id,
    required this.paths,
    required this.type,
    required this.content,
    this.replyTo,
    this.details = const [],
  });
  final String id;
  final List<String> paths;
  final MessageType type;
  final String content;
  final String? replyTo;

  /// Local name, size and MIME type of each file, shown by the pending bubble
  /// (a document tile needs its name before any server metadata exists).
  final List<MessageAttachmentEntity> details;
  final Map<String, String> mediaIds = {};

  /// Where a forwarded message comes from; null for what was written here.
  final OutgoingSource? source;

  /// Position of the pending bubble in the thread.
  DateTime queuedAt = DateTime.now();

  /// Upload progress between 0 and 1, listened to by the pending bubble.
  ///
  /// A listenable rather than thread state: rebuilding the whole thread on
  /// every progress tick would make scrolling stutter during the upload.
  final ValueNotifier<double> progress = ValueNotifier(0);
}

/// A thread that failed to load shows its error and a retry button at once.
///
/// Riverpod's default automatic retry kept the state loading through its
/// exponential backoff: with no local copy to show, the screen stayed on a
/// spinner for minutes while the network was down.
Duration? _noThreadRetry(int retryCount, Object error) => null;

/// The thread of one conversation.
///
/// ## Access is not a given
///
/// An admin who has not taken the ticket is **not a participant**: the API
/// answers "Not a participant in this conversation". That is the normal
/// state of a ticket waiting in the queue, and the screen must offer to take
/// it.
@Riverpod(retry: _noThreadRetry)
class Thread extends _$Thread {
  final Map<String, OutgoingAttachment> _outgoing = {};

  /// Operations waiting for, or holding, the outbox. A queued message can be
  /// neither retried nor discarded until its attempt settles.
  final Set<String> _queued = {};

  /// Tail of the outbox: messages leave one after another, in the order they
  /// were written, whatever the time a claim or an upload takes.
  Future<void> _outbox = Future<void>.value();
  bool _refreshing = false;
  Completer<void>? _refreshDone;

  /// Messages deleted while this thread is followed, and when.
  final Map<String, DateTime> _deleted = {};
  final Set<String> _historyIds = {};
  void Function()? _releaseRetries;
  bool _refreshAgain = false;
  bool _reading = false;
  String? _readFingerprint;
  String? _owner;
  int _generation = 0;
  bool hasMore = true;
  bool loadingOlder = false;

  bool _current(String? owner, int generation) =>
      ref.mounted &&
      _generation == generation &&
      ref.read(currentUserIdProvider) == owner;

  List<MessageEntity> get _messages => switch (state.value) {
    ThreadMessages(:final messages) => messages,
    _ => const <MessageEntity>[],
  };

  @override
  FutureOr<ThreadState> build(String conversationId) {
    final owner = ref.watch(currentUserIdProvider);
    final generation = ++_generation;
    _owner = owner;
    for (final operation in _outgoing.values) {
      operation.source?.close();
      if (operation.type == MessageType.audio && operation.source == null) {
        for (final path in operation.paths) {
          unawaited(deleteTemporaryVoiceRecording(path));
        }
      }
    }
    _outgoing.clear();
    _queued.clear();
    _outbox = Future<void>.value();
    _deleted.clear();
    _historyIds.clear();
    _releaseRetries?.call();
    _releaseRetries = null;
    _readFingerprint = null;
    hasMore = true;
    final store = ref.read(threadSnapshotStoreProvider);
    // A snapshot already in memory opens the thread synchronously: the first
    // frame carries its messages, with no loading state to paint a spinner
    // over the opening transition.
    final warm = owner == null ? null : store.peek(owner, conversationId);
    if (warm != null && warm.messages.isNotEmpty) {
      return _openCached(warm, owner, generation);
    }
    return _openCold(store, owner, generation);
  }

  /// Like a native messenger, a thread already seen opens on its local copy
  /// at once, whatever its age. The network only catches up in the
  /// background: waiting for it here put a spinner in front of a thread read
  /// seconds earlier, and kept it there for as long as the request hung. A
  /// revoked access still ends in [ThreadLocked]: the catch-up receives the
  /// same 403 as a cold fetch would.
  ThreadState _openCached(
    ThreadSnapshot snapshot,
    String? owner,
    int generation,
  ) {
    final entry = ref
        .read(supportQueueProvider)
        .value
        ?.where((item) => item.conversationId == conversationId)
        .firstOrNull;
    hasMore = snapshot.hasMore;
    _readFingerprint = snapshot.readId;
    final catchingUp = !isThreadSnapshotCurrent(
      snapshot,
      entry: entry,
      owner: owner,
    );
    if (catchingUp) {
      unawaited(
        Future<void>(() async {
          if (_current(owner, generation)) await refresh();
        }),
      );
    }
    return _attach(
      snapshot.messages,
      owner,
      generation,
      catchingUp: catchingUp,
    );
  }

  Future<ThreadState> _openCold(
    ThreadSnapshotStore store,
    String? owner,
    int generation,
  ) async {
    final snapshot = owner == null
        ? null
        : await store.load(owner, conversationId);
    if (!_current(owner, generation)) return const ThreadMessages([]);
    if (snapshot != null && snapshot.messages.isNotEmpty) {
      return _openCached(snapshot, owner, generation);
    }
    final fetchStartedAt = DateTime.now();
    final result = await ref
        .read(messageRepositoryProvider)
        .fetchMessages(FetchMessagesParams(conversationId: conversationId));
    if (!_current(owner, generation)) return const ThreadMessages([]);
    if (result.isLeft()) {
      final failure = result.getLeft().toNullable()!;
      if (failure is ForbiddenFailure) {
        if (owner != null) unawaited(store.remove(owner, conversationId));
        return const ThreadLocked();
      }
      throw Exception(failure.message);
    }
    final page = result.getRight().toNullable()!;
    final boundary = page.isEmpty
        ? null
        : page.reduce((a, b) => a.sentAt.isBefore(b.sentAt) ? a : b).sentAt;
    final refreshedCache = owner == null
        ? null
        : await store.load(owner, conversationId);
    if (!_current(owner, generation)) return const ThreadMessages([]);
    final older =
        page.length >= 50 &&
            boundary != null &&
            refreshedCache?.validatedAt != null
        ? refreshedCache!.messages
              .where((m) => m.sentAt.isBefore(boundary))
              .toList()
        : const <MessageEntity>[];
    final live = (refreshedCache?.messages ?? const <MessageEntity>[])
        .where((m) => m.sentAt.isAfter(fetchStartedAt))
        .toList();
    final messages = _merge(older, [...live, ...page]);
    hasMore =
        page.length >= 50 &&
        (older.isEmpty || (refreshedCache?.hasMore ?? true));
    _readFingerprint = refreshedCache?.readId;
    if (owner != null) {
      unawaited(
        store.save(
          owner,
          conversationId,
          messages,
          hasMore: hasMore,
          validatedAt: fetchStartedAt,
        ),
      );
    }
    return _attach(messages, owner, generation, catchingUp: false);
  }

  /// Subscribes the thread to realtime changes and publishes its messages.
  ThreadState _attach(
    List<MessageEntity> messages,
    String? owner,
    int generation, {
    required bool catchingUp,
  }) {
    _historyIds.addAll(messages.map((m) => m.id));
    final events = ref.read(messageEventsProvider);
    unawaited(events.watchConversation(conversationId));
    ref.onDispose(() => unawaited(events.unwatchConversation(conversationId)));
    final sub = events.threadChanges.listen((id) {
      if (id == conversationId && _current(owner, generation)) {
        unawaited(refresh());
      }
    });
    ref.onDispose(sub.cancel);
    final receipts = events.conversationEvents.listen((event) {
      if (event.conversationId != conversationId ||
          !_current(owner, generation) ||
          state.value is ThreadLocked) {
        return;
      }
      final incoming = event.newMessage;
      if (incoming != null) {
        final existing = _messages
            .where((m) => m.id == incoming.id)
            .firstOrNull;
        if (existing != null) return;
        final sender = _messages.reversed
            .where((m) => m.senderId == incoming.senderId && m.sender != null)
            .firstOrNull
            ?.sender;
        final reply = _messages
            .where((m) => m.id == incoming.replyToId)
            .firstOrNull;
        _historyIds.add(incoming.id);
        final echoed = incoming.senderId == owner
            ? _failedEchoOf(incoming)
            : null;
        if (echoed != null) {
          _forget(echoed);
          _releaseIfIdle();
        }
        _publish(
          _merge(_messages.where((m) => m.id != echoed).toList(), [
            incoming.copyWith(
              sender: sender,
              replyToContent: reply?.content,
              replyToAuthor: reply?.sender?.displayName,
            ),
          ]),
        );
        return;
      }
      final delivery = switch (event.eventName) {
        'message.read' => MessageDelivery.read,
        'message.delivered' => MessageDelivery.delivered,
        _ => null,
      };
      if (event.eventName == 'message.updated' ||
          event.eventName == 'message.reaction') {
        final id = (event.data['messageId'] ?? event.data['id'])?.toString();
        if (id != null) unawaited(_refreshMessage(id));
        return;
      }
      if (event.eventName == 'message.deleted') {
        final id = (event.data['messageId'] ?? event.data['id'])?.toString();
        if (id != null) {
          _deleted[id] =
              DateTime.tryParse(
                event.data['deletedAt']?.toString() ?? '',
              )?.toLocal() ??
              DateTime.now();
          _publish(_merge(_messages, const []));
        }
        return;
      }
      if (delivery == null || event.data['userId'] == owner) return;
      final raw = event.data['messageIds'];
      final ids = raw is List ? raw.whereType<String>().toSet() : <String>{};
      if (ids.isEmpty) return;
      _publish(
        _messages
            .map(
              (m) =>
                  m.senderId == owner &&
                      ids.contains(m.id) &&
                      delivery.index > m.delivery.index
                  ? m.copyWith(delivery: delivery)
                  : m,
            )
            .toList(),
      );
    });
    ref.onDispose(receipts.cancel);
    return ThreadMessages(_merge(const [], messages), catchingUp: catchingUp);
  }

  void _publish(List<MessageEntity> messages, {DateTime? validatedAt}) {
    state = AsyncData(ThreadMessages(messages));
    final owner = _owner;
    if (owner == null || !ref.mounted) return;
    unawaited(
      ref
          .read(threadSnapshotStoreProvider)
          .save(
            owner,
            conversationId,
            messages,
            hasMore: hasMore,
            validatedAt: validatedAt,
          ),
    );
  }

  List<MessageEntity> _merge(
    List<MessageEntity> current,
    List<MessageEntity> incoming,
  ) {
    final byId = {
      for (final message in current)
        message.id: _deleted.containsKey(message.id) && !message.isDeleted
            ? message.asDeleted(at: _deleted[message.id])
            : message,
    };
    for (final message in incoming) {
      final old = byId[message.id];
      final updated =
          message.isDeleted ||
              _deleted.containsKey(message.id) ||
              old?.isDeleted == true
          // The time first known stays: the server only dates its last change.
          ? message.asDeleted(at: old?.deletedAt ?? _deleted[message.id])
          : message;
      byId[message.id] =
          old != null && old.delivery.index > updated.delivery.index
          ? updated.copyWith(delivery: old.delivery)
          : updated;
    }
    final merged = byId.values.toList()
      ..sort(ThreadSnapshotStore.compareMessages);
    return merged;
  }

  Future<bool> _ensureParticipation(String? owner, int generation) async {
    if (owner == null) return false;
    final snapshot = ref.read(supportQueueProvider);
    final queue = snapshot.isLoading
        ? await ref.read(supportQueueProvider.future)
        : snapshot.value ?? await ref.read(supportQueueProvider.future);
    if (!_current(owner, generation)) return false;
    var entry = queue
        ?.where((e) => e.conversationId == conversationId)
        .firstOrNull;
    if (entry == null) {
      // A direct conversation may have just been created from the directory.
      // Reconcile its authoritative type instead of guessing from absence.
      await ref.read(supportQueueProvider.notifier).refresh();
      if (!_current(owner, generation)) return false;
      entry = ref
          .read(supportQueueProvider)
          .value
          ?.where((e) => e.conversationId == conversationId)
          .firstOrNull;
    }
    if (entry == null) return false;
    if (entry.isSupport && entry.ticketId == null) return false;
    if (entry.ticketId == null || entry.assigneeId == owner) return true;
    final claimed = await ref
        .read(supportQueueProvider.notifier)
        .join(ticketId: entry.ticketId!, agentId: owner);
    // A failed send must never trigger an automatic ownership-stealing retry.
    return claimed && _current(owner, generation);
  }

  String? _lastConfirmedMessageId;
  String? get lastConfirmedMessageId => _lastConfirmedMessageId;

  Future<bool> send(
    String content, {
    String? replyTo,
    MessageType type = MessageType.text,
    List<String> attachmentMediaIds = const [],
  }) async {
    if (content.trim().isEmpty && attachmentMediaIds.isEmpty) {
      return false;
    }
    final owner = _owner;
    final generation = _generation;
    final lease = ref.keepAlive();
    _lastConfirmedMessageId = null;
    try {
      return await _serialize(() async {
        if (!_current(owner, generation)) return false;
        try {
          if (!await _ensureParticipation(owner, generation)) return false;
          return await _transmit(
            content.trim(),
            replyTo: replyTo,
            type: type,
            attachmentMediaIds: attachmentMediaIds,
            owner: owner,
            generation: generation,
          );
        } catch (_) {
          return false;
        }
      });
    } finally {
      lease.close();
    }
  }

  /// Sends a text without making the writer wait.
  ///
  /// The message appears at once as a pending bubble and the call returns
  /// right away, so the composer clears immediately. Claiming a waiting
  /// ticket and the request itself happen in the outbox, in order; a failure
  /// turns the bubble into a failed one offering a retry.
  ///
  /// Waiting for the claim before clearing the field showed a message long
  /// after it was written, and a send whose response was lost left a copy in
  /// the field although the server had kept it.
  bool enqueueText(String content, {String? replyTo}) {
    final text = content.trim();
    if (text.isEmpty || _owner == null || state.value is! ThreadMessages) {
      return false;
    }
    final operation = OutgoingAttachment(
      id: _pendingId(),
      paths: const [],
      type: MessageType.text,
      content: text,
      replyTo: replyTo,
    );
    _outgoing[operation.id] = operation;
    unawaited(_enqueue(operation));
    return true;
  }

  /// Shows a message of another conversation at once, to leave in its turn.
  /// [files] are displayed from where they are until [source] brings them.
  bool enqueueForward(
    MessageEntity message, {
    required List<MessageAttachmentEntity> files,
    required OutgoingSource source,
  }) {
    if (_owner == null || state.value is! ThreadMessages) return false;
    final operation = OutgoingAttachment(
      id: _pendingId(),
      paths: [for (final file in files) file.url],
      type: message.type,
      content: message.content.trim(),
      details: List.unmodifiable(files),
      source: source,
    );
    // Several messages in the same instant keep their order.
    final last = _outgoing.values.lastOrNull?.queuedAt;
    if (last != null && !operation.queuedAt.isAfter(last)) {
      operation.queuedAt = last.add(const Duration(milliseconds: 1));
    }
    _outgoing[operation.id] = operation;
    unawaited(_enqueue(operation));
    return true;
  }

  int _sequence = 0;
  String _pendingId() =>
      'pending-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';

  OutgoingAttachment? _forget(String id) {
    final operation = _outgoing.remove(id);
    operation?.progress.dispose();
    operation?.source?.close();
    return operation;
  }

  Future<T> _serialize<T>(Future<T> Function() task) {
    final run = _outbox.then((_) => task());
    _outbox = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  /// Shows [operation] as pending, then sends it after the ones before it.
  Future<bool> _enqueue(OutgoingAttachment operation) {
    final owner = _owner;
    final generation = _generation;
    _queued.add(operation.id);
    _releaseRetries ??= ref.keepAlive().close;
    state = AsyncData(
      ThreadMessages(_merge(_messages, [_pendingOf(operation, owner)])),
    );
    final voice =
        operation.type == MessageType.audio && operation.source == null;
    ChatSounds.shared.play(voice ? ChatSound.voiceSent : ChatSound.sent);
    return _serialize(() async {
      try {
        if (!_current(owner, generation) ||
            !_outgoing.containsKey(operation.id)) {
          return false;
        }
        return await _sendAttachment(operation);
      } finally {
        _queued.remove(operation.id);
      }
    });
  }

  MessageEntity _pendingOf(OutgoingAttachment operation, String? owner) =>
      MessageEntity(
        id: operation.id,
        conversationId: conversationId,
        senderId: owner ?? '',
        sender: ref.read(currentUserProvider),
        content: operation.content,
        type: operation.type,
        delivery: MessageDelivery.sent,
        sentAt: operation.queuedAt,
        attachments: operation.paths,
        attachmentDetails: operation.details,
        replyToId: operation.replyTo,
        isPending: true,
      );

  /// The failed text bubble a confirmed message of this user repeats.
  ///
  /// A send whose response was lost is reported as failed although the
  /// server kept it: once the message comes back, the failed copy goes.
  String? _failedEchoOf(MessageEntity confirmed) {
    final content = confirmed.content.trim();
    if (content.isEmpty || confirmed.type != MessageType.text) return null;
    for (final operation in _outgoing.values) {
      if (operation.paths.isEmpty &&
          !_queued.contains(operation.id) &&
          operation.content == content &&
          operation.replyTo == confirmed.replyToId &&
          // An older message with the same words is not this one; the margin
          // absorbs a server clock slightly behind the device.
          !confirmed.sentAt.isBefore(
            operation.queuedAt.subtract(const Duration(minutes: 2)),
          )) {
        return operation.id;
      }
    }
    return null;
  }

  void _releaseIfIdle() {
    if (_outgoing.isEmpty) {
      _releaseRetries?.call();
      _releaseRetries = null;
    }
  }

  Future<bool> _transmit(
    String content, {
    String? replyTo,
    required MessageType type,
    required List<String> attachmentMediaIds,
    required String? owner,
    required int generation,
  }) async {
    final result = await ref
        .read(sendMessageUseCaseProvider)
        .call(
          SendMessageParams(
            conversationId: conversationId,
            content: content,
            replyTo: replyTo,
            type: type,
            attachmentMediaIds: attachmentMediaIds,
          ),
        );
    if (!_current(owner, generation)) return false;
    if (result.isLeft()) {
      requestSupportQueueRefresh(ref);
      return false;
    }
    final message = result.getRight().toNullable()!;
    _lastConfirmedMessageId = message.id;
    _publish(_merge(_messages, [message]));
    ref.read(supportQueueProvider.notifier).recordActivity(message);
    requestSupportQueueRefresh(ref);
    return true;
  }

  Future<void> markRead() async {
    if (_reading || _messages.isEmpty) return;
    final confirmed = _messages.where((m) => !m.isPending && !m.isFailed);
    ref
        .read(supportQueueProvider.notifier)
        .markConversationRead(
          conversationId,
          through: confirmed.isEmpty ? null : confirmed.last.sentAt,
        );
    final owner = _owner;
    final generation = _generation;
    final incoming = _messages.where(
      (m) => m.senderId != owner && !m.isPending && !m.isFailed,
    );
    final fingerprint = incoming.lastOrNull?.id;
    if (fingerprint == null || fingerprint == _readFingerprint) return;
    _reading = true;
    try {
      await ref
          .read(pushNotificationsProvider)
          .markMessagesRead(incoming.map((m) => m.id));
      if (!_current(owner, generation)) return;
      // Reading a support thread is allowed before claiming; acknowledgements are not.
      final entry = ref
          .read(supportQueueProvider)
          .value
          ?.where((e) => e.conversationId == conversationId)
          .firstOrNull;
      if (entry?.ticketId != null && entry?.assigneeId != owner) return;
      // Acknowledge the whole conversation, not only the loaded window. The
      // server's unread count covers every message without this user's read
      // receipt, including history older than the first page and messages
      // posted before a claim: listing only loaded ids left those unread
      // forever, and the badge came back on every restart.
      final result = await ref
          .read(markReadUseCaseProvider)
          .call(MarkReadParams(conversationId));
      if (!_current(owner, generation) || result.isLeft()) return;
      if (_current(owner, generation)) {
        _readFingerprint = fingerprint;
        if (owner != null) {
          unawaited(
            ref
                .read(threadSnapshotStoreProvider)
                .markRead(owner, conversationId, fingerprint),
          );
        }
        requestSupportQueueRefresh(ref);
      }
    } finally {
      _reading = false;
    }
  }

  /// Upload progress of a pending attachment message, if any.
  ValueListenable<double>? uploadProgress(String messageId) =>
      _outgoing[messageId]?.progress;

  Future<bool> sendAttachments({
    required List<String> filePaths,
    required MessageType type,
    String content = '',
    String? replyTo,
    List<MessageAttachmentEntity> details = const [],
  }) async {
    if (filePaths.isEmpty || filePaths.length > 10) return false;
    final operation = OutgoingAttachment(
      id: _pendingId(),
      paths: List.unmodifiable(filePaths),
      type: type,
      content: content,
      replyTo: replyTo,
      details: List.unmodifiable(details),
    );
    _outgoing[operation.id] = operation;
    return _enqueue(operation);
  }

  Future<void> discardAttachment(String id) async {
    if (_queued.contains(id)) return;
    final operation = _forget(id);
    if (operation == null) return;
    _releaseIfIdle();
    state = AsyncData(
      ThreadMessages(_messages.where((m) => m.id != id).toList()),
    );
    if (operation.type == MessageType.audio && operation.source == null) {
      for (final path in operation.paths) {
        await deleteTemporaryVoiceRecording(path);
      }
    }
  }

  Future<bool> retryAttachment(String id) async {
    final operation = _outgoing[id];
    if (operation == null || _queued.contains(id)) return false;
    operation.queuedAt = DateTime.now();
    return _enqueue(operation);
  }

  Future<bool> _sendAttachment(OutgoingAttachment operation) async {
    final owner = _owner;
    final generation = _generation;
    final lease = ref.keepAlive();
    // A retry resumes after the files that already reached the server.
    operation.progress.value = operation.paths.isEmpty
        ? 0
        : operation.mediaIds.length / operation.paths.length;
    final pending = _pendingOf(operation, owner);
    state = AsyncData(ThreadMessages(_merge(_messages, [pending])));
    bool sent = false;
    final source = operation.source;
    try {
      source?.check();
      if (!await _ensureParticipation(owner, generation)) return false;
      final count = operation.paths.length;
      for (final (index, path) in operation.paths.indexed) {
        if (operation.mediaIds.containsKey(path)) continue;
        final isVideo =
            index < operation.details.length &&
            operation.details[index].kind == AttachmentKind.video;
        void reportProgress(int sent, int total) {
          if (total <= 0 || !_current(owner, generation)) return;
          final fraction = sent / total * (isVideo ? 0.9 : 1);
          operation.progress.value = ((index + fraction) / count).clamp(
            0.0,
            1.0,
          );
        }

        final file = await source?.file(index) ?? path;
        if (!_current(owner, generation)) return false;
        source?.check();
        final String? mediaId;
        if (isVideo) {
          mediaId = await ref
              .read(privateVideoUploadProvider)
              .upload(
                file,
                idempotencyKey: '$conversationId-${operation.id}-$index',
                isActive: () => _current(owner, generation),
                onProgress: reportProgress,
              );
        } else {
          final upload = await ref
              .read(uploadMediaUseCaseProvider)
              .call(UploadMediaParams(file, onProgress: reportProgress));
          mediaId = upload.getRight().toNullable()?.id;
        }
        if (!_current(owner, generation)) return false;
        if (mediaId == null || mediaId.isEmpty) return false;
        operation.mediaIds[path] = mediaId;
        operation.progress.value = (index + 1) / count;
      }
      // Files may take long enough for the original to be deleted.
      source?.check();
      sent = await _transmit(
        operation.content,
        replyTo: operation.replyTo,
        type: operation.type,
        attachmentMediaIds: operation.paths
            .map((p) => operation.mediaIds[p]!)
            .toList(),
        owner: owner,
        generation: generation,
      );
      if (_lastConfirmedMessageId case final id? when sent) {
        unawaited(source?.sent(id));
      }
      return sent;
    } catch (_) {
      return false;
    } finally {
      if (_current(owner, generation)) {
        final retained = _messages.where((m) => m.id != operation.id).toList();
        if (sent) {
          _forget(operation.id);
          for (final path in operation.paths) {
            if (operation.type == MessageType.audio &&
                operation.source == null) {
              unawaited(deleteTemporaryVoiceRecording(path));
            }
          }
        } else {
          retained.add(pending.copyWith(isPending: false, isFailed: true));
          source?.failed();
          ChatSounds.shared.play(ChatSound.failed);
        }
        state = AsyncData(ThreadMessages(_merge(const [], retained)));
      }
      if (_outgoing.isEmpty) {
        _releaseIfIdle();
      } else if (_current(owner, generation)) {
        _releaseRetries ??= ref.keepAlive().close;
      }
      lease.close();
    }
  }

  /// Fresh signed URL for one attachment, renewed through its media id.
  Future<String?> refreshAttachmentUrl(String mediaId) async {
    final owner = _owner;
    final generation = _generation;
    final result = await ref.read(mediaRepositoryProvider).getById(mediaId);
    if (!_current(owner, generation)) return null;
    final direct = result.getRight().toNullable()?.url;
    if (direct?.isNotEmpty == true) return direct;
    final message = _messages
        .where((m) => m.attachmentMediaIds.contains(mediaId))
        .firstOrNull;
    if (message == null) return null;
    await _refreshMessage(message.id);
    if (!_current(owner, generation)) return null;
    final refreshed = _messages.where((m) => m.id == message.id).firstOrNull;
    return refreshed?.attachmentDetails
        .where((item) => item.mediaId == mediaId && !item.unavailable)
        .firstOrNull
        ?.url;
  }

  /// Fetches [messageId] again, for fresh signed links to its attachments.
  Future<void> refreshMessageAttachments(String messageId) =>
      _refreshMessage(messageId);

  Future<String?> refreshVoiceSource(String messageId) async {
    final owner = _owner;
    final generation = _generation;
    final message = _messages.where((m) => m.id == messageId).firstOrNull;
    final mediaId = message?.attachmentMediaIds.firstOrNull;
    if (mediaId != null) {
      return refreshAttachmentUrl(mediaId);
    }
    await _refreshMessage(messageId);
    if (!_current(owner, generation)) return null;
    return _messages
        .where((m) => m.id == messageId)
        .firstOrNull
        ?.attachments
        .firstOrNull;
  }

  String? get playbackScope {
    final owner = _owner;
    if (owner == null) return null;
    return ThreadSnapshotStore.playbackScope(owner, conversationId);
  }

  Future<String?> cachedVoiceSource(String messageId, String source) async {
    final owner = _owner;
    final generation = _generation;
    final scope = playbackScope;
    if (scope == null || DocumentFileService.isLocal(source)) return source;
    final message = _messages.where((m) => m.id == messageId).firstOrNull;
    if (message == null) return null;
    final attachment = message.attachmentDetails
        .where((a) => a.url == source)
        .firstOrNull;
    final file = await ref
        .read(documentFileServiceProvider)
        .obtain(
          source: source,
          fileName:
              attachment?.displayName ??
              MessageAttachmentEntity(url: source).displayName,
          mediaId:
              attachment?.mediaId ?? message.attachmentMediaIds.firstOrNull,
          expectedSize: attachment?.size,
          playbackScope: scope,
          renewUrl: () => refreshVoiceSource(messageId),
        );
    return _current(owner, generation) ? file.path : null;
  }

  Future<bool> react(String messageId, String emoji) => _mutate(
    (repository) => repository.react(messageId, emoji),
    targetId: messageId,
  );

  Future<bool> edit(String messageId, String content) => _mutate(
    (repository) => repository.edit(messageId, content),
    targetId: messageId,
  );

  Future<bool> delete(String messageId) async {
    final owner = _owner;
    final generation = _generation;
    final result = await ref.read(messageRepositoryProvider).delete(messageId);
    if (!_current(owner, generation) || result.isLeft()) return false;
    _deleted[messageId] = DateTime.now();
    _publish(_merge(_messages, const []));
    requestSupportQueueRefresh(ref);
    return true;
  }

  Future<bool> _mutate(
    Future<dynamic> Function(MessageRepository) action, {
    String? targetId,
  }) async {
    final owner = _owner;
    final generation = _generation;
    try {
      final result = await action(ref.read(messageRepositoryProvider));
      if (!_current(owner, generation) || !result.isRight()) return false;
      if (targetId != null) {
        await _refreshMessage(targetId);
      } else {
        await refresh();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _refreshMessage(String id) async {
    final message = _messages.where((m) => m.id == id).firstOrNull;
    if (message == null) return;
    final owner = _owner;
    final generation = _generation;
    final result = await ref
        .read(fetchMessagesUseCaseProvider)
        .call(
          FetchMessagesParams(
            conversationId: conversationId,
            limit: 100,
            before: message.sentAt
                .toUtc()
                .add(const Duration(milliseconds: 1))
                .toIso8601String(),
          ),
        );
    if (!_current(owner, generation)) return;
    result.match((_) {}, (page) {
      final target = page.where((m) => m.id == id).toList();
      if (target.isNotEmpty) {
        _publish(_merge(_messages, target));
      }
    });
  }

  Future<void> loadOlder() async {
    if (loadingOlder || !hasMore || _messages.isEmpty) return;
    final owner = _owner;
    final generation = _generation;
    loadingOlder = true;
    try {
      final oldest = _messages
          .where((m) => !m.isPending && !m.isFailed)
          .firstOrNull;
      if (oldest == null) return;
      final result = await ref
          .read(fetchMessagesUseCaseProvider)
          .call(
            FetchMessagesParams(
              conversationId: conversationId,
              before: oldest.sentAt.toUtc().toIso8601String(),
            ),
          );
      if (!_current(owner, generation)) return;
      result.match((_) {}, (messages) {
        hasMore = messages.length >= 50;
        _publish(_merge(_messages, messages));
      });
    } finally {
      loadingOlder = false;
    }
  }

  Future<void> refresh() async {
    if (_refreshing) {
      _refreshAgain = true;
      await _refreshDone?.future;
      return;
    }
    final owner = _owner;
    final generation = _generation;
    _refreshing = true;
    final completion = Completer<void>();
    _refreshDone = completion;
    try {
      do {
        _refreshAgain = false;
        final startedAt = DateTime.now();
        final known = Set<String>.of(_historyIds);
        var collected = <MessageEntity>[];
        String? cursor;
        var failed = false;
        var reachedStart = false;
        while (true) {
          final result = await ref
              .read(fetchMessagesUseCaseProvider)
              .call(
                FetchMessagesParams(
                  conversationId: conversationId,
                  before: cursor,
                ),
              );
          if (!_current(owner, generation)) return;
          if (result.isLeft()) {
            if (result.getLeft().toNullable() is ForbiddenFailure) {
              if (owner != null) {
                unawaited(
                  ref
                      .read(threadSnapshotStoreProvider)
                      .remove(owner, conversationId),
                );
              }
              state = const AsyncData(ThreadLocked());
              return;
            }
            failed = true;
            break;
          }
          final page = result.getRight().toNullable()!;
          reachedStart = page.length < 50;
          collected = _merge(collected, page);
          if (reachedStart ||
              known.isEmpty ||
              page.any((m) => known.contains(m.id))) {
            break;
          }
          final oldest = page.first.sentAt.toUtc();
          if (cursor != null && !oldest.isBefore(DateTime.parse(cursor))) {
            failed = true;
            break;
          }
          cursor = oldest.toIso8601String();
        }
        if (failed) {
          state = AsyncData(
            ThreadMessages(
              _messages,
              syncError: 'Actualisation impossible. Réessayez.',
            ),
          );
        } else {
          _historyIds.addAll(collected.map((m) => m.id));
          final first = collected.firstOrNull?.sentAt;
          final returnedIds = collected.map((message) => message.id).toSet();
          final retained = _messages
              .where(
                (message) =>
                    message.isPending ||
                    message.isFailed ||
                    !known.contains(message.id) ||
                    returnedIds.contains(message.id) ||
                    (!reachedStart &&
                        (first == null || message.sentAt.isBefore(first))),
              )
              .toList();
          if (reachedStart) hasMore = false;
          final echoes = {
            for (final message in collected)
              if (message.senderId == owner) ?_failedEchoOf(message),
          };
          for (final id in echoes) {
            _forget(id);
          }
          if (echoes.isNotEmpty) _releaseIfIdle();
          _publish(
            _merge(
              retained.where((m) => !echoes.contains(m.id)).toList(),
              collected,
            ),
            validatedAt: startedAt,
          );
        }
      } while (_refreshAgain && _current(owner, generation));
    } finally {
      _refreshing = false;
      completion.complete();
      if (identical(_refreshDone, completion)) _refreshDone = null;
    }
  }
}

/// Whether a cached thread can be shown without asking the server for news.
///
/// The cache is always shown: this only decides if a background catch-up is
/// needed. The local copy is kept up to date by the realtime events of the
/// inbox, so its age alone is no reason to ask the server again: only an
/// inbox entry reporting activity later than the copy's last message is, or
/// a copy that was never confirmed by the server, or a thread missing from
/// the inbox. Going back and forth between the inbox and a thread costs no
/// request.
@visibleForTesting
bool isThreadSnapshotCurrent(
  ThreadSnapshot snapshot, {
  required ConversationListEntry? entry,
  required String? owner,
}) {
  final validatedAt = snapshot.validatedAt;
  if (entry == null || validatedAt == null) return false;
  final readable = entry.ticketId == null
      ? !entry.isSupport
      : entry.assigneeId == owner;
  final latest = snapshot.messages.lastOrNull?.sentAt ?? validatedAt;
  return readable && !entry.date.isAfter(latest);
}

/// Identifiant du compte connecté, pour distinguer ses propres bulles.
@riverpod
String? currentUserId(Ref ref) => ref.watch(currentUserProvider)?.id;
