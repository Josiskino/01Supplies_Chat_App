import 'whatsapp_updates.dart';
import 'dart:async';
import 'package:dio/dio.dart' show CancelToken;
import '../../data/models/messaging/message_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../abstract/api_client_interface.dart';
import '../constants/api_constant.dart';
import '../constants/api_endpoints_urls.dart';
import '../utils/api_types.dart';
import '../providers/request/api_provider.dart';
import '../providers/auth/auth_provider.dart';
import '../../domain/entity/messaging/conversation_list_entry.dart';
import '../../domain/entity/messaging/message_attachment_entity.dart';
import '../../domain/entity/messaging/message_entity.dart';
import '../providers/media/media_provider.dart';
import '../providers/messaging/support_provider.dart';
import '../providers/messaging/thread_snapshot_store.dart';
import '../providers/realtime/realtime_provider.dart';
import '../providers/auth/auth_status_provider.dart';
import '../auth/auth_gate.dart';
import '../utils/app_logger.dart';
import '../utils/chat_location_message.dart';
import '../utils/document_attachment_policy.dart';
import '../utils/video_attachment_policy.dart';
import 'chat_image_cache.dart';
import 'document_file_service.dart';
import 'pusher_service.dart';

class ConversationRealtimeEvent {
  ConversationRealtimeEvent(
    this.conversationId,
    this.eventName,
    Map<String, dynamic> payload,
  ) : data = normalize(payload);
  final String conversationId;
  final String eventName;
  final Map<String, dynamic> data;

  MessageEntity? get newMessage {
    if (eventName != 'message.new' ||
        (data['messageId'] ?? data['id']) is! String ||
        data['content'] is! String ||
        data['type'] is! String ||
        DateTime.tryParse(data['createdAt']?.toString() ?? '') == null) {
      return null;
    }
    final message = MessageModel.fromJson({
      ...data,
      'conversationId': conversationId,
    }).toEntity();
    return message.id.isEmpty || message.senderId.isEmpty ? null : message;
  }

  static Map<String, dynamic> normalize(Map<String, dynamic> payload) {
    var data = payload;
    for (var i = 0; i < 3; i++) {
      final inner = data['data'] is Map ? data['data'] : data['message'];
      if (inner is! Map) {
        break;
      }
      data = Map<String, dynamic>.from(inner);
    }
    return data;
  }
}

class ConversationTyping {
  const ConversationTyping(this.conversationId, this.users);
  final String conversationId;
  final Map<String, String> users;
}

class ConversationPresence {
  const ConversationPresence(this.conversationId, this.members);
  final String conversationId;

  /// Presence means this conversation is open, never global user availability.
  final Map<String, Map<String, dynamic>> members;
}

/// Account-scoped subscriptions. Background and visible-thread ownership are
/// independent, so rebuilding a thread never drops the background channel.
class MessageEventsService with WidgetsBindingObserver {
  MessageEventsService(
    this._ref, {
    PusherService? pusher,
    this.queueRefreshInterval = const Duration(seconds: 60),
  }) : _pusher = pusher ?? PusherService() {
    WidgetsBinding.instance.addObserver(this);
    _connectionSubscription = _pusher.connectionStates.listen(
      _connectionChanged,
    );
    _ref.listen(
      authStatusProvider,
      (_, _) => _sessionChanged(),
      fireImmediately: true,
    );
    _ref.listen(currentUserProvider, (_, _) => _sessionChanged());
  }
  final Ref _ref;
  final PusherService _pusher;
  final Duration queueRefreshInterval;
  final _logger = AppLogger();

  /// Conversation events that can change an inbox row (order, preview,
  /// existence). `message.new` is also applied locally at once through
  /// `recordActivity`; the refetch only confirms it.
  static const _inboxEvents = {
    'message.new',
    'message.updated',
    'message.deleted',
    'conversation.updated',
  };
  Timer? _queueRefreshTimer;
  bool _disposed = false;
  int _generation = 0;
  String? _account;
  Future<void> _sessionWork = Future.value();
  Future<void> _prefetchWork = Future.value();
  CancelToken _prefetchCancellation = CancelToken();
  int _pendingPrefetches = 0;
  ProviderSubscription<AsyncValue<List<ConversationListEntry>>>?
  _queueSubscription;
  StreamSubscription<RealtimeConnectionState>? _connectionSubscription;
  final Set<String> _background = {};
  final Set<String> _denied = {};
  final Map<String, int> _foreground = {};
  final Map<String, Map<String, PusherEventHandler>> _bindings = {};
  final Map<String, Map<String, PusherEventHandler>> _presenceBindings = {};
  final Map<String, Map<String, Map<String, dynamic>>> _members = {};
  final Map<String, Timer> _typingIdle = {};
  final Map<String, DateTime> _typingSent = {};
  final Map<String, Set<String>> _pendingDelivered = {};
  final Map<String, int> _deliveryRetries = {};
  Timer? _deliveryTimer;
  bool _delivering = false;
  final _threadEvents = StreamController<String>.broadcast();
  final _events = StreamController<ConversationRealtimeEvent>.broadcast();
  final _presence = StreamController<ConversationPresence>.broadcast();
  final _incoming = StreamController<IncomingMessage>.broadcast();
  final _incomingSeen = <String>{};

  /// IDs of `message.new` events already received through the socket. A push
  /// for one of them needs no catch-up fetch.
  final _socketMessages = <String>{};

  /// Conversation channels confirmed at least once in this session. A later
  /// confirmation is a resubscription after a reconnect, whose gap may hide
  /// messages.
  final _confirmed = <String>{};
  final _catchUp = StreamController<String>.broadcast();
  final _typingChanges = StreamController<ConversationTyping>.broadcast();
  final Map<String, Map<String, String>> _typers = {};
  final Map<String, Map<String, Timer>> _typerTimers = {};
  Stream<ConversationTyping> get typingChanges => _typingChanges.stream;
  Map<String, String> typingSnapshot(String id) =>
      Map.unmodifiable(_typers[id] ?? {});
  Map<String, Map<String, dynamic>> presenceSnapshot(String id) =>
      Map.unmodifiable(_members[id] ?? {});
  Stream<String> get threadChanges => _threadEvents.stream;
  Stream<ConversationRealtimeEvent> get conversationEvents => _events.stream;
  Stream<ConversationPresence> get presenceChanges => _presence.stream;
  Stream<IncomingMessage> get incomingMessages => _incoming.stream;
  Stream<String> get catchUpConversations => _catchUp.stream;
  Stream<RealtimeConnectionState> get connectionStates =>
      _pusher.connectionStates;
  bool get isForeground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  static const _subscriptionSucceeded =
      'pusher_internal:subscription_succeeded';
  static const _convEvents = [
    _subscriptionSucceeded,
    'message.new',
    'message.updated',
    'message.deleted',
    'message.delivered',
    'message.read',
    'message.reaction',
    'conversation.updated',
    'client-typing',
  ];

  static bool canWatch(ConversationListEntry entry, String me) =>
      entry.ticketId == null || entry.assigneeId == me;

  void _sessionChanged() {
    if (_disposed) {
      return;
    }
    final next = _ref.read(authStatusProvider) == AuthGateStatus.authenticated
        ? _ref.read(currentUserProvider)?.id
        : null;
    if (next == _account) {
      return;
    }
    _account = next;
    final generation = ++_generation;
    _queueSubscription?.close();
    _queueSubscription = null;
    _clearLocal();
    // Fence native callbacks immediately, then serialize the next connection.
    final disconnect = _pusher.disconnect();
    _sessionWork = _sessionWork
        .then((_) async {
          await disconnect;
          if (!_current(generation) || next == null) {
            return;
          }
          final client = _ref.read(apiClientProvider);
          await _pusher.connect(
            apiKey: ApiConstant.pusherAppKey,
            cluster: ApiConstant.pusherCluster,
            authorizer: (channel, socket) async {
              if (!_current(generation)) {
                return null;
              }
              final result = await client.request<Map<String, dynamic>>(
                path: ApiConstant.pusherAuthPath.replaceFirst(
                  RegExp(r'^/'),
                  '',
                ),
                method: HttpMethod.post,
                data: {'socket_id': socket, 'channel_name': channel},
                fromJson: (json) => json.containsKey('auth')
                    ? json
                    : Map<String, dynamic>.from(json['data'] as Map? ?? json),
              );
              if (!_current(generation)) {
                return null;
              }
              return switch (result) {
                ApiSuccess(data: final data) => data,
                _ => null,
              };
            },
          );
          if (!_current(generation)) {
            return;
          }
          for (final event in [
            'conversation.created',
            'support.ticket.updated',
            'notification',
          ]) {
            await _pusher.bindEvent(
              channelName: 'private-user-$next',
              eventName: event,
              handler: (payload) {
                if (_current(generation)) {
                  if (event == 'notification') handleNotification(payload);
                  requestSupportQueueRefresh(_ref);
                }
              },
            );
          }
          if (!_current(generation)) {
            return;
          }
          _queueSubscription = _ref
              .listen<AsyncValue<List<ConversationListEntry>>>(
                supportQueueProvider,
                (_, value) {
                  final entries = value.value;
                  if (_current(generation) && entries != null) {
                    unawaited(_syncQueue(entries, generation));
                  }
                },
                fireImmediately: true,
              );
          if (queueRefreshInterval > Duration.zero) {
            _queueRefreshTimer = Timer.periodic(queueRefreshInterval, (_) {
              if (_current(generation) &&
                  isForeground &&
                  !_ref.read(supportQueueProvider).isLoading) {
                requestSupportQueueRefresh(_ref);
              }
            });
          }
        })
        .catchError((Object _) {
          /* A later session can still start after failure. */
        });
  }

  bool _current(int generation) =>
      !_disposed && _ref.mounted && generation == _generation;
  Future<void> _syncQueue(
    List<ConversationListEntry> entries,
    int generation,
  ) async {
    final me = _account;
    if (me == null) {
      return;
    }
    final wanted = entries
        .where((e) => canWatch(e, me))
        .map((e) => e.conversationId)
        .where((id) => id.isNotEmpty)
        .toSet();
    _denied
      ..clear()
      ..addAll(
        entries
            .where((entry) => !canWatch(entry, me))
            .map((entry) => entry.conversationId),
      );
    final removed = _background.difference(wanted);
    final snapshots = _ref.read(threadSnapshotStoreProvider);
    _background
      ..clear()
      ..addAll(wanted);
    for (final id in _denied.toList()) {
      unawaited(snapshots.remove(me, id));
      _clearTypers(id);
      await setTyping(id, isTyping: false);
      await _unbindPresence(id);
      if (!_current(generation)) {
        return;
      }
      await _release(id);
    }
    for (final id in removed) {
      if (!_current(generation)) {
        return;
      }
      await _release(id);
    }
    for (final id in wanted) {
      if (!_current(generation)) {
        return;
      }
      if (_background.contains(id)) {
        await _bind(id, generation);
        if (_current(generation) && _foreground.containsKey(id)) {
          await _bindPresence(id, generation);
        }
      }
    }
  }

  Future<void> _bind(String id, int generation) async {
    if (_bindings.containsKey(id) || !_current(generation)) {
      return;
    }
    final handlers = <String, PusherEventHandler>{};
    _bindings[id] = handlers;
    for (final event in _convEvents) {
      void handler(Map<String, dynamic> data) {
        if (_current(generation)) {
          _onConversationEvent(id, event, data);
        }
      }

      handlers[event] = handler;
      await _pusher.bindEvent(
        channelName: 'private-conversation-$id',
        eventName: event,
        handler: handler,
      );
      if (!_current(generation) || !identical(_bindings[id], handlers)) {
        return;
      }
    }
  }

  Future<void> watchConversation(String conversationId) async {
    if (_disposed || _account == null || conversationId.isEmpty) {
      return;
    }
    _foreground.update(conversationId, (v) => v + 1, ifAbsent: () => 1);
    if (_denied.contains(conversationId)) {
      return;
    }
    final generation = _generation;
    await _bind(conversationId, generation);
    if (_current(generation) && _foreground.containsKey(conversationId)) {
      await _bindPresence(conversationId, generation);
    }
  }

  Future<void> unwatchConversation(String conversationId) async {
    final count = _foreground[conversationId] ?? 0;
    if (count > 1) {
      _foreground[conversationId] = count - 1;
      return;
    }
    _foreground.remove(conversationId);
    final presence = _unbindPresence(conversationId);
    final release = _release(conversationId);
    _clearTypers(conversationId);
    await setTyping(conversationId, isTyping: false);
    await presence;
    await release;
  }

  Future<void> _release(String id) async {
    if (!_denied.contains(id) &&
        (_background.contains(id) || _foreground.containsKey(id))) {
      return;
    }
    final handlers = _bindings.remove(id);
    _confirmed.remove(id);
    if (handlers == null) {
      return;
    }
    for (final entry in handlers.entries.toList()) {
      await _pusher.unbindEvent(
        channelName: 'private-conversation-$id',
        eventName: entry.key,
        handler: entry.value,
      );
    }
  }

  void _onConversationEvent(
    String id,
    String name,
    Map<String, dynamic> payload,
  ) {
    if (name == _subscriptionSucceeded) {
      // Messages sent while the channel was down never reach the socket. The
      // connection-level catch-up runs before the channel authorization ends,
      // so the thread is refetched again once the subscription is back.
      if (!_confirmed.add(id)) {
        _logger.debug('Resubscribed to $id, catching up', feature: 'Realtime');
        _catchUp.add(id);
        _requireCatchUp(id);
      }
      return;
    }
    final event = ConversationRealtimeEvent(id, name, payload);
    final message = event.newMessage;
    final account = _account;
    if (account != null && !_denied.contains(id)) {
      final snapshots = _ref.read(threadSnapshotStoreProvider);
      if (message != null) {
        unawaited(snapshots.append(account, message));
        if (!_socketMessages.contains(message.id)) {
          _prefetchMedia(account, message);
        }
      } else if (name == 'message.updated' ||
          name == 'message.deleted' ||
          name == 'message.reaction' ||
          name == 'message.read' ||
          name == 'message.delivered') {
        if (!_foreground.containsKey(id)) {
          unawaited(snapshots.expire(account, id));
        }
      }
    }
    _events.add(event);
    if (name == 'client-typing') {
      _remoteTyping(id, event.data);
      return;
    }
    if (name == 'message.new') {
      _remember(
        _socketMessages,
        (event.data['messageId'] ?? event.data['id'])?.toString(),
      );
      _removeTyper(id, event.data['senderId']?.toString());
      _queueDelivered(id, event.data);
      _ref
          .read(supportQueueProvider.notifier)
          .recordActivity(
            message ??
                MessageModel.fromJson({
                  ...event.data,
                  'conversationId': id,
                }).toEntity(),
            received:
                !(isForeground && id == _ref.read(visibleConversationProvider)),
          );
    }
    if ((name == 'message.new' && message == null) ||
        name == 'conversation.updated') {
      _requireCatchUp(id);
    }
    // Receipts and reactions only change the open thread. Refetching the
    // whole inbox for each of them spent the API budget (100 list calls per
    // user per 15 min) and locked the inbox for the rest of the window.
    if (_inboxEvents.contains(name)) requestSupportQueueRefresh(_ref);
    if (name != 'message.new' ||
        (isForeground && id == _ref.read(visibleConversationProvider))) {
      return;
    }
    final data = event.data;
    final sender = data['sender'];
    final senderId =
        data['senderId']?.toString() ??
        (sender is Map ? sender['id']?.toString() : null);
    if (senderId == _account) {
      return;
    }
    final author = sender is Map
        ? '${sender['firstName'] ?? ''} ${sender['lastName'] ?? ''}'.trim()
        : '';
    final content = data['content']?.toString() ?? '';
    _emitIncoming(
      data['messageId']?.toString() ?? data['id']?.toString(),
      IncomingMessage(
        conversationId: id,
        author: author.isEmpty ? 'Nouveau message' : author,
        preview: ChatLocation.isLocationMessage(content)
            ? '${ChatLocation.marker} ${ChatLocation.label}'
            : content.isNotEmpty
            ? content
            : switch (data['type']) {
                'audio' => '🎤 Note vocale',
                'image' => '📷 Photo',
                'file' => '📎 Fichier',
                _ => '',
              },
      ),
    );
  }

  /// Downloads what [message] carries as soon as it arrives, so that it opens
  /// from the device like the rest of the thread: photos into the permanent
  /// photo store, videos, voice notes and documents into the file store.
  void _prefetchMedia(String account, MessageEntity message) {
    if (message.senderId == account || !isForeground) return;
    final generation = _generation;
    final cancellation = _prefetchCancellation;
    for (final file in message.attachmentDetails) {
      if (_pendingPrefetches >= 12) return;
      final limit = switch (file.kind) {
        AttachmentKind.image => DocumentAttachmentPolicy.maxBytes,
        AttachmentKind.document => DocumentAttachmentPolicy.maxBytes,
        AttachmentKind.video ||
        AttachmentKind.audio => VideoAttachmentPolicy.maxBytes,
      };
      if (file.unavailable ||
          DocumentFileService.isLocal(file.url) ||
          (file.size ?? 0) > limit ||
          (file.kind != AttachmentKind.image && (file.size ?? 0) <= 0)) {
        continue;
      }
      _pendingPrefetches++;
      _prefetchWork = _prefetchWork.then((_) async {
        try {
          if (!_current(generation) ||
              !isForeground ||
              _denied.contains(message.conversationId)) {
            return;
          }
          if (file.kind == AttachmentKind.image) {
            await ChatImageCache.keep(file.url);
            return;
          }
          await _ref
              .read(documentFileServiceProvider)
              .obtain(
                source: file.url,
                fileName: file.displayName,
                mediaId: file.mediaId,
                expectedSize: file.size,
                // Documents are opened, not played: the thread looks them up
                // without a playback scope.
                playbackScope: file.kind == AttachmentKind.document
                    ? null
                    : ThreadSnapshotStore.playbackScope(
                        account,
                        message.conversationId,
                      ),
                cancelToken: cancellation,
              );
        } catch (_) {
          // The thread can try again with an updated URL.
        } finally {
          if (identical(cancellation, _prefetchCancellation)) {
            _pendingPrefetches--;
          }
        }
      });
    }
  }

  /// Account notifications also reach support observers who cannot subscribe
  /// to the private conversation until they claim it. Share deduplication with
  /// conversation events and FCM so a single message produces one banner.
  ///
  /// The backend triggers the Pusher event before it queues the push, so a
  /// push for a message the socket has not delivered means the socket missed
  /// it (half-open after an iOS suspension, channel not subscribed, observer
  /// without channel access). The thread is then refetched at once instead of
  /// waiting for a reconnect, and a push from FCM ([viaPush]) also probes the
  /// socket.
  void handleNotification(
    Map<String, dynamic> payload, {
    bool viaPush = false,
  }) {
    if (_disposed || _account == null || !isForeground) return;
    final data = ConversationRealtimeEvent.normalize(payload);
    if (data['type'] != 'message.new') return;
    final id = data['conversationId']?.toString();
    if (id == null || id.isEmpty || data['senderId'] == _account) {
      return;
    }
    final messageId = data['messageId']?.toString();
    if (id.startsWith('wa:')) {
      final updates = _ref.read(whatsappUpdatesProvider);
      updates.changes.add(id);
      if (updates.showing(id)) {
        _rememberIncoming(messageId);
        return;
      }
    } else if (messageId == null || !_socketMessages.contains(messageId)) {
      _logger.debug(
        'Message $messageId not seen on the socket, catching up $id',
        feature: 'Realtime',
      );
      if (viaPush) _pusher.ensureAlive();
      _requireCatchUp(id);
    }
    if (id == _ref.read(visibleConversationProvider)) {
      return;
    }
    final observer = data['visibility'] == 'observer';
    final name = data['senderName']?.toString().trim() ?? '';
    _emitIncoming(
      data['messageId']?.toString(),
      IncomingMessage(
        conversationId: id,
        author: observer
            ? 'Nouveau message support'
            : (name.isEmpty ? 'Nouveau message' : name),
        preview: observer
            ? 'Un client a envoyé un nouveau message au support.'
            : (data['preview'] ??
                      data['body'] ??
                      data['content'] ??
                      'Vous avez reçu un nouveau message.')
                  .toString(),
      ),
    );
  }

  static void _remember(Set<String> ids, String? id) {
    if (id == null || id.isEmpty || !ids.add(id)) return;
    if (ids.length > 256) ids.remove(ids.first);
  }

  bool _rememberIncoming(String? messageId) {
    if (messageId == null || messageId.isEmpty) return true;
    if (!_incomingSeen.add(messageId)) return false;
    if (_incomingSeen.length > 256) _incomingSeen.remove(_incomingSeen.first);
    return true;
  }

  void _emitIncoming(String? messageId, IncomingMessage message) {
    if (!_rememberIncoming(messageId)) return;
    _incoming.add(message);
  }

  void _queueDelivered(String conversationId, Map<String, dynamic> data) {
    if (_account == null ||
        _denied.contains(conversationId) ||
        (isForeground && _foreground.containsKey(conversationId))) {
      return;
    }
    final sender = data['senderId']?.toString();
    final id = (data['messageId'] ?? data['id'])?.toString();
    if (sender == null || sender == _account || id == null || id.isEmpty) {
      return;
    }
    _pendingDelivered.putIfAbsent(conversationId, () => {}).add(id);
    _scheduleDelivery(const Duration(milliseconds: 250));
  }

  void _scheduleDelivery(Duration delay) {
    if (_deliveryTimer?.isActive ?? false) {
      return;
    }
    final generation = _generation;
    _deliveryTimer = Timer(delay, () => unawaited(_flushDelivered(generation)));
  }

  Future<void> _flushDelivered(int generation) async {
    if (!_current(generation) || _delivering) {
      return;
    }
    _delivering = true;
    final client = _ref.read(apiClientProvider);
    var retry = false;
    try {
      for (final conversation in _pendingDelivered.keys.toList()) {
        if (!_current(generation)) {
          return;
        }
        if (_denied.contains(conversation) ||
            !_bindings.containsKey(conversation)) {
          _pendingDelivered.remove(conversation);
          continue;
        }
        final pending = _pendingDelivered.remove(conversation)!;
        final ids = pending.toList();
        for (var offset = 0; offset < ids.length; offset += 100) {
          if (!_current(generation) || _denied.contains(conversation)) {
            return;
          }
          final batch = ids.sublist(
            offset,
            (offset + 100).clamp(0, ids.length),
          );
          var success = false;
          var forbidden = false;
          try {
            final result = await client.request<bool>(
              path: ApiEndpoints.markDelivered(conversation),
              method: HttpMethod.post,
              data: {'messageIds': batch},
              fromJson: (_) => true,
            );
            success = result is ApiSuccess<bool>;
            forbidden =
                result is ApiError<bool> &&
                (result.statusCode == 403 || result.statusCode == 404);
          } catch (_) {
            /* Keep explicit IDs for a bounded retry or reconnect. */
          }
          if (!_current(generation)) {
            return;
          }
          if (!success && !forbidden) {
            _pendingDelivered.putIfAbsent(conversation, () => {}).addAll(batch);
            final count = _deliveryRetries.update(
              conversation,
              (value) => value + 1,
              ifAbsent: () => 1,
            );
            retry = retry || count <= 3;
          } else if (success) {
            _deliveryRetries.remove(conversation);
          }
        }
      }
    } finally {
      if (_current(generation)) {
        _delivering = false;
        // Messages can arrive while a batch is in flight. Drain those too,
        // without restarting exhausted retries until the next reconnect.
        if (_pendingDelivered.keys.any(
          (id) => (_deliveryRetries[id] ?? 0) <= 3,
        )) {
          _scheduleDelivery(
            retry
                ? const Duration(seconds: 2)
                : const Duration(milliseconds: 250),
          );
        }
      }
    }
  }

  void _remoteTyping(String id, Map<String, dynamic> data) {
    final user = data['userId']?.toString();
    if (user == null || user == _account) {
      return;
    }
    if (data['isTyping'] != true) {
      _removeTyper(id, user);
      return;
    }
    _typers.putIfAbsent(id, () => {})[user] = data['name']?.toString() ?? '';
    final timers = _typerTimers.putIfAbsent(id, () => {});
    timers.remove(user)?.cancel();
    timers[user] = Timer(
      const Duration(seconds: 6),
      () => _removeTyper(id, user),
    );
    _typingChanges.add(ConversationTyping(id, typingSnapshot(id)));
  }

  void _removeTyper(String id, String? user) {
    _typerTimers[id]?.remove(user)?.cancel();
    if (_typers[id]?.remove(user) != null && !_disposed) {
      _typingChanges.add(ConversationTyping(id, typingSnapshot(id)));
    }
  }

  void _clearTypers(String id) {
    for (final timer in _typerTimers.remove(id)?.values ?? <Timer>[]) {
      timer.cancel();
    }
    _typers.remove(id);
    if (!_disposed) {
      _typingChanges.add(ConversationTyping(id, const {}));
    }
  }

  void _connectionChanged(RealtimeConnectionState state) {
    if (state != RealtimeConnectionState.connected) {
      for (final id in _typers.keys.toList()) {
        _clearTypers(id);
      }
      for (final id in _members.keys.toList()) {
        _members[id]?.clear();
        if (!_disposed) {
          _presence.add(ConversationPresence(id, const {}));
        }
      }
    }
    if (_disposed ||
        _account == null ||
        state != RealtimeConnectionState.connected) {
      return;
    }
    _catchUpAll();
  }

  void _catchUpAll() {
    if (_disposed || _account == null) {
      return;
    }
    requestSupportQueueRefresh(_ref);
    if (_pendingDelivered.isNotEmpty) {
      _deliveryRetries.clear();
      _scheduleDelivery(Duration.zero);
    }
    for (final id in _bindings.keys.toList()) {
      _catchUp.add(id);
      _requireCatchUp(id);
    }
  }

  void _requireCatchUp(String id) {
    final account = _account;
    if (account != null) {
      unawaited(_ref.read(threadSnapshotStoreProvider).expire(account, id));
    }
    _threadEvents.add(id);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // The socket may have died while the app was suspended: probe it now
      // rather than at the next heartbeat, then refetch what may be missing.
      _pusher.ensureAlive();
      _catchUpAll();
      for (final id in _foreground.keys.toList()) {
        unawaited(_bindPresence(id, _generation));
      }
    } else {
      for (final id in _foreground.keys.toList()) {
        unawaited(setTyping(id, isTyping: false));
        unawaited(_unbindPresence(id));
      }
    }
  }

  Future<void> setTyping(
    String conversationId, {
    required bool isTyping,
  }) async {
    if (_disposed || _account == null) {
      return;
    }
    _typingIdle.remove(conversationId)?.cancel();
    if (isTyping &&
        (!isForeground || !_foreground.containsKey(conversationId))) {
      return;
    }
    if (isTyping) {
      _typingIdle[conversationId] = Timer(
        const Duration(seconds: 4),
        () => unawaited(setTyping(conversationId, isTyping: false)),
      );
    }
    final now = DateTime.now();
    final last = _typingSent[conversationId];
    if (isTyping &&
        last != null &&
        now.difference(last) < const Duration(seconds: 3)) {
      return;
    }
    if (!isTyping && last == null) {
      return;
    }
    final generation = _generation;
    final sent = await _pusher.trigger(
      channelName: 'private-conversation-$conversationId',
      eventName: 'client-typing',
      data: {
        'userId': _account,
        'name': _ref.read(currentUserProvider)?.displayName ?? '',
        'isTyping': isTyping,
      },
    );
    if (!_current(generation)) {
      return;
    }
    if (sent && isTyping) {
      _typingSent[conversationId] = now;
    } else if (!isTyping) {
      _typingSent.remove(conversationId);
    }
  }

  Future<void> _bindPresence(String id, int generation) async {
    if (_presenceBindings.containsKey(id) ||
        !isForeground ||
        _denied.contains(id)) {
      return;
    }
    final handlers = <String, PusherEventHandler>{};
    _presenceBindings[id] = handlers;
    for (final event in [
      'pusher_internal:subscription_succeeded',
      'pusher_internal:member_added',
      'pusher_internal:member_removed',
    ]) {
      void handler(Map<String, dynamic> data) {
        if (!_current(generation) ||
            !identical(_presenceBindings[id], handlers)) {
          return;
        }
        final members = _members.putIfAbsent(id, () => {});
        if (event.endsWith('subscription_succeeded')) {
          members.clear();
          final presence = data['presence'];
          final hash = presence is Map ? presence['hash'] : null;
          if (hash is Map) {
            for (final member in hash.entries) {
              members[member.key.toString()] = member.value is Map
                  ? Map<String, dynamic>.from(member.value as Map)
                  : {};
            }
          }
        } else if (event.endsWith('member_added')) {
          final memberId = data['user_id']?.toString();
          if (memberId != null) {
            members[memberId] = data['user_info'] is Map
                ? Map<String, dynamic>.from(data['user_info'] as Map)
                : {};
          }
        } else {
          members.remove(data['user_id']?.toString());
        }
        _presence.add(ConversationPresence(id, Map.unmodifiable(members)));
      }

      handlers[event] = handler;
      await _pusher.bindEvent(
        channelName: 'presence-conversation-$id',
        eventName: event,
        handler: handler,
      );
      if (!_current(generation) ||
          !identical(_presenceBindings[id], handlers)) {
        return;
      }
    }
  }

  Future<void> _unbindPresence(String id) async {
    final handlers = _presenceBindings.remove(id);
    _members.remove(id);
    if (!_disposed) {
      _presence.add(ConversationPresence(id, const {}));
    }
    if (handlers == null) {
      return;
    }
    for (final entry in handlers.entries.toList()) {
      await _pusher.unbindEvent(
        channelName: 'presence-conversation-$id',
        eventName: entry.key,
        handler: entry.value,
      );
    }
  }

  void _clearLocal() {
    _prefetchCancellation.cancel();
    _prefetchCancellation = CancelToken();
    _prefetchWork = Future.value();
    _pendingPrefetches = 0;
    _incomingSeen.clear();
    _socketMessages.clear();
    _confirmed.clear();
    _queueRefreshTimer?.cancel();
    _deliveryTimer?.cancel();
    _pendingDelivered.clear();
    _deliveryRetries.clear();
    _delivering = false;
    for (final id in _members.keys.toList()) {
      if (!_disposed) {
        _presence.add(ConversationPresence(id, const {}));
      }
    }
    for (final id in _typers.keys.toList()) {
      _clearTypers(id);
    }
    for (final timer in _typingIdle.values) {
      timer.cancel();
    }
    _typingIdle.clear();
    _typingSent.clear();
    _denied.clear();
    _background.clear();
    _foreground.clear();
    _bindings.clear();
    _presenceBindings.clear();
    _members.clear();
  }

  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    ++_generation;
    WidgetsBinding.instance.removeObserver(this);
    _queueSubscription?.close();
    unawaited(_connectionSubscription?.cancel());
    _clearLocal();
    unawaited(_pusher.dispose());
    unawaited(_threadEvents.close());
    unawaited(_events.close());
    unawaited(_presence.close());
    unawaited(_incoming.close());
    unawaited(_catchUp.close());
    unawaited(_typingChanges.close());
  }
}

class IncomingMessage {
  const IncomingMessage({
    required this.conversationId,
    required this.author,
    required this.preview,
  });
  final String conversationId;
  final String author;
  final String preview;
}
