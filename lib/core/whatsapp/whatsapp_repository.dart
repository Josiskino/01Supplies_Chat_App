import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entity/messaging/conversation_list_entry.dart';
import '../../flavors.dart';
import '../providers/auth/auth_provider.dart';
import '../providers/realtime/push_provider.dart';
import '../services/audio_recording_service.dart';
import '../services/chat_sounds.dart';
import '../services/wattisend_session.dart';
import '../services/whatsapp_updates.dart';
import '../utils/api_types.dart';
import 'whatsapp_holder.dart';
import 'whatsapp_stickers.dart';
import 'whatsapp_store.dart';

/// Longest wait for a message whose announcement was lost, for example when the
/// phone moves from Wi-Fi to mobile data. Null leaves only the announcements.
final whatsAppPollProvider = Provider<Duration?>(
  (_) => const Duration(seconds: 20),
);

final whatsAppRepositoryProvider = Provider.autoDispose<WhatsAppRepository?>((
  ref,
) {
  final owner = ref.watch(currentUserProvider.select((user) => user?.id));
  if (owner == null || !FlavorConfig.whatsappEnabled) return null;
  final repository = WhatsAppRepository(
    owner: owner,
    store: ref.watch(whatsAppStoreProvider),
    updates: ref.watch(whatsappUpdatesProvider),
    pollEvery: ref.watch(whatsAppPollProvider),
    session: () => ref.mounted ? ref.read(wattisendSessionProvider) : null,
    reconnect: () {
      if (ref.mounted) ref.invalidate(wattisendSessionProvider);
    },
    onSeen: (thread, messages) {
      if (!ref.mounted) return;
      unawaited(
        ref
            .read(pushNotificationsProvider)
            .clearConversation(
              '${ConversationListEntry.whatsAppPrefix}$thread',
              messages,
            ),
      );
    },
  );
  ref.listen(
    whatsappPermissionsProvider,
    (_, access) => repository.accessChanged(access),
    fireImmediately: true,
  );
  ref.onDispose(repository.dispose);
  return repository;
});

/// The WhatsApp conversations of the signed-in agent.
///
/// Screens read the device: a conversation is painted at once from what is
/// stored, and the server is only asked again when it announced a change.
/// What the agent sends shows immediately and leaves in the background.
class WhatsAppRepository extends ChangeNotifier {
  WhatsAppRepository({
    required this.owner,
    required WhatsAppStore store,
    required WhatsAppUpdates updates,
    required WattisendSession? Function() session,
    required VoidCallback reconnect,
    this.onSeen,
    Duration? pollEvery,
  }) : _store = store,
       _session = session,
       _reconnect = reconnect {
    _data = store.peek(owner) ?? WhatsAppSnapshot();
    _ready = store.peek(owner) == null ? _restore() : Future.value();
    _changes = updates.changes.stream.listen(_changed);
    _lifecycle = AppLifecycleListener(
      onShow: () => unawaited(_session()?.wake()),
      onResume: () => _changed('*'),
    );
    if (pollEvery != null) {
      _poll = Timer.periodic(pollEvery, (_) => _check());
    }
  }

  final String owner;
  final WhatsAppStore _store;
  final WattisendSession? Function() _session;
  final VoidCallback _reconnect;

  /// The agent looked at a conversation: its notification has no use any more.
  final void Function(String thread, List<String> messages)? onSeen;
  late WhatsAppSnapshot _data;
  late Future<void> _ready;
  late final StreamSubscription<String> _changes;
  late final AppLifecycleListener _lifecycle;
  bool _disposed = false;

  Timer? _debounce;
  Timer? _retry;
  Timer? _poll;
  int _refusals = 0;
  final _timers = <Timer>{};

  /// Conversations on screen, kept up to date as they change.
  final _open = <String>[];

  /// Conversations to read again when they are next opened.
  final _stale = <String>{};
  final _closed = <String>{};

  /// The favourite stickers of the agent.
  late final stickers = WhatsAppStickers(
    owner: owner,
    store: _store,
    session: _session,
  );

  List<WhatsAppRow> get conversations => _data.conversations;
  bool get hasMore => _data.next != null;

  /// Everyone who writes to the team, as far as [readEveryone] went.
  List<WhatsAppRow> get everyone {
    final ids = {for (final row in _data.conversations) row['id']};
    return [
      ..._data.conversations,
      for (final row in _data.older)
        if (!ids.contains(row['id'])) row,
    ];
  }

  /// Something can be shown, even without a connection.
  bool get hasContent => _data.conversations.isNotEmpty || _loaded;
  bool _loaded = false;

  /// The last exchange with the server failed for a passing reason.
  bool get offline => _offline;
  bool _offline = false;

  /// Finished WhatsApp calls the agent may see, from the latest.
  List<WhatsAppRow> get calls => _data.calls;
  bool get hasMoreCalls => _data.nextCalls != null;

  /// Customers calling now, that this agent may answer. Never stored: a call
  /// of the last session does not ring.
  List<WhatsAppRow> get ringing => _ringing;
  List<WhatsAppRow> _ringing = const [];

  /// Customers the assistant left to the team and nobody took, the longest
  /// wait first. They may be older than the pages already read.
  List<WhatsAppRow> get waiting {
    final known = {for (final row in _data.conversations) row['id']};
    return [
      ..._data.conversations.where(WhatsAppHolder.isWaiting),
      ..._waiting.where((row) => !known.contains(row['id'])),
    ]..sort((a, b) => _compare(a['last_at'], b['last_at']));
  }

  List<WhatsAppRow> _waiting = const [];

  /// A customer called and nobody answered.
  static bool isMissedCall(WhatsAppRow call) =>
      call['direction'] == 'inbound' &&
      call['answered_at'] == null &&
      call['state'] != 'declined';

  WhatsAppThreadSnapshot? thread(String id) => _data.threads[id];
  WhatsAppRow? conversation(String id) => _data.conversations
      .followedBy(_waiting)
      .where((row) => row['id'] == id)
      .firstOrNull;

  /// The account cannot read this conversation any more.
  bool isClosed(String id) => _closed.contains(id);

  /// What arrived since the agent last looked. Wattisend keeps the total of
  /// the team: what this agent saw of it is taken away.
  int unread(WhatsAppRow row) {
    final total = row['unread'] as int? ?? 0;
    if (row['last_at'] != null && _data.seen[row['id']] == row['last_at']) {
      return 0;
    }
    final seen = _data.counts[row['id']] ?? 0;
    // A smaller total was emptied in between: all of it is new.
    return total > seen ? total - seen : total;
  }

  bool allows(String operation, {bool attachment = false}) =>
      _session()?.allows(operation, attachment: attachment) == true;

  Future<ApiResult<ConnectJson>> request(
    String path, {
    ConnectJson? data,
    ConnectJson? query,
  }) async =>
      await _session()?.request(path, data: data, query: query) ??
      const ApiError(message: 'Accès indisponible', statusCode: 403);

  Future<void> _restore() async {
    final data = await _store.load(owner);
    if (_disposed) return;
    _data = data;
    for (final thread in data.threads.values) {
      for (final row in thread.items) {
        // The app was closed while this left: sending it again is safe, the
        // server recognises the same request.
        if (row['local'] == 'sending') row['local'] = 'failed';
      }
    }
    _stale.addAll(data.threads.keys);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _retry?.cancel();
    _poll?.cancel();
    for (final timer in _timers) {
      timer.cancel();
    }
    for (final progress in _progress.values) {
      progress.dispose();
    }
    _lifecycle.dispose();
    stickers.dispose();
    unawaited(_changes.cancel());
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ─────────────────────────────── Access ───────────────────────────────

  void accessChanged(AsyncValue<Set<String>> access) {
    final permissions = access.value;
    final session = _session();
    if (permissions == null || access.isLoading || session == null) return;
    _retry?.cancel();
    if (permissions.contains('read')) {
      _refusals = 0;
      if (!_loaded || _offline) unawaited(refresh());
    } else if (session.temporarilyUnavailable) {
      // What is stored stays readable until the connection is back.
      _offline = true;
      // Most cuts last a few seconds: try soon, then less and less often.
      _retry = Timer(
        Duration(seconds: math.min(30, 2 << math.min(_refusals++, 4))),
        _reconnect,
      );
    } else {
      _forgetAll();
    }
    scheduleMicrotask(_notify);
  }

  void _forgetAll() {
    unawaited(_store.purge(owner));
    stickers.forget();
    _data = WhatsAppSnapshot();
    _ringing = const [];
    _waiting = const [];
    _loaded = false;
    _stale.clear();
    _queue.clear();
    // An empty device, ready if the access comes back.
    _ready = _restore();
  }

  void retry() {
    _retry?.cancel();
    if (_session()?.temporarilyUnavailable == true) {
      _reconnect();
    } else {
      unawaited(refresh());
    }
  }

  // ─────────────────────────────── Reading ──────────────────────────────

  void _changed(String id) {
    _stale.addAll(
      id == '*' || !id.startsWith('wa:')
          ? _data.threads.keys
          : [id.substring(3)],
    );
    if (_debounce?.isActive == true) return;
    _debounce = Timer(const Duration(milliseconds: 30), () {
      // What is on screen comes first, on the connection already open.
      for (final thread in {..._open}) {
        if (_stale.contains(thread)) unawaited(sync(thread));
      }
      // An answer already on its way may predate this change: ask again after.
      _refreshAgain = _refreshing != null;
      unawaited(refresh());
    });
  }

  void open(String id) {
    _open.add(id);
    if (_stale.contains(id) || thread(id) == null) unawaited(sync(id));
  }

  void close(String id) => _open.remove(id);

  /// Looks for what was not announced, only while the app is in front.
  Future<void> _check() async {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    if (_session()?.permissions.contains('read') != true) return;
    await refresh();
    if (_disposed) return;
    for (final id in {..._open}) {
      final lastAt = conversation(id)?['last_at'];
      if (lastAt != null && thread(id)?.syncedAt != lastAt) unawaited(sync(id));
    }
  }

  Future<void>? _refreshing;
  bool _refreshAgain = false;
  Future<void> refresh() => _refreshing ??= _refresh().whenComplete(() {
    _refreshing = null;
    if (!_refreshAgain || _disposed) return;
    _refreshAgain = false;
    unawaited(refresh());
  });

  Future<void> _refresh() async {
    await _ready;
    final page = await _page('conversations');
    if (page == null) return;
    final rows = (page['items'] as List).cast<WhatsAppRow>().toList();
    final ids = rows.map((row) => row['id']).toSet();
    final next = page['next_cursor'] as String?;
    final last = _date(rows.lastOrNull?['last_at']);
    final known = _data.conversations.any((row) => ids.contains(row['id']));
    // Older pages already read stay. A conversation that should be on this
    // one and is not was taken away from the agent.
    final older = next == null || last == null
        ? <WhatsAppRow>[]
        : _data.conversations
              .where(
                (row) =>
                    !ids.contains(row['id']) &&
                    _date(row['last_at'])?.isAfter(last) != true,
              )
              .toList();
    final kept = {...ids, for (final row in older) row['id']};
    for (final row in _data.conversations) {
      final id = row['id'] as String;
      if (!kept.contains(id)) unawaited(_store.remove(owner, id));
    }
    _data.conversations = [...rows, ...older];
    for (final row in rows) {
      final total = row['unread'] as int? ?? 0;
      _data.counts.update(
        row['id'] as String,
        (seen) => math.min(seen, total),
        ifAbsent: () => 0,
      );
    }
    if (older.isEmpty || !known) _data.next = next;
    _keepCalls(page['calls']);
    _ringing = (page['ringing'] as List? ?? const [])
        .cast<WhatsAppRow>()
        .toList();
    // Absent from the answers of an earlier Wattisend.
    _waiting = (page['waiting'] as List? ?? const [])
        .cast<WhatsAppRow>()
        .toList();
    _loaded = true;
    unawaited(_store.saveInbox(owner));
    _notify();
    for (final row in rows) {
      final id = row['id'] as String;
      if (!_open.contains(id) &&
          (thread(id) == null || thread(id)!.syncedAt != row['last_at'])) {
        _queue.add(id);
      }
    }
    _drain();
  }

  /// The latest calls come with the conversations. Older ones already read
  /// stay below them.
  void _keepCalls(Object? page) {
    if (page is! Map) return;
    final fresh = (page['items'] as List).cast<WhatsAppRow>().toList();
    final next = page['next_cursor'] as String?;
    final ids = fresh.map((call) => call['id']).toSet();
    final joined = _data.calls.any((call) => ids.contains(call['id']));
    final older = [
      if (next != null && joined)
        for (final call in _data.calls)
          if (!ids.contains(call['id']) &&
              _compare(call['at'], fresh.last['at']) <= 0)
            call,
    ];
    _data.calls = [...fresh, ...older];
    if (older.isEmpty) _data.nextCalls = next;
  }

  Future<void>? _readingCalls;
  Future<void> moreCalls() =>
      _readingCalls ??= _moreCalls().whenComplete(() => _readingCalls = null);

  Future<void> _moreCalls() async {
    final cursor = _data.nextCalls;
    if (cursor == null) return;
    final page = await _page('calls', cursor: cursor);
    if (page == null || _data.nextCalls != cursor) return;
    final ids = _data.calls.map((call) => call['id']).toSet();
    _data.calls = [
      ..._data.calls,
      ...(page['items'] as List).cast<WhatsAppRow>().where(
        (call) => !ids.contains(call['id']),
      ),
    ];
    _data.nextCalls = page['next_cursor'] as String?;
    unawaited(_store.saveInbox(owner));
    _notify();
  }

  Future<void> more() async {
    final cursor = _data.next;
    if (cursor == null) return;
    final page = await _page('conversations', cursor: cursor);
    if (page == null) return;
    final rows = (page['items'] as List).cast<WhatsAppRow>().toList();
    final ids = rows.map((row) => row['id']).toSet();
    _data.conversations = [
      ..._data.conversations.where((row) => !ids.contains(row['id'])),
      ...rows,
    ]..sort((a, b) => _compare(b['last_at'], a['last_at']));
    _data.next = page['next_cursor'] as String?;
    unawaited(_store.saveInbox(owner));
    _notify();
  }

  /// Pages of [readEveryone]: a cursor that never ends must not keep reading.
  static const _maxPages = 100;

  Future<void>? _readingEveryone;

  /// Reads the conversations the inbox did not reach yet, for the contacts.
  /// The inbox itself does not grow: it would slow down for nothing.
  Future<void> readEveryone() => _readingEveryone ??= _readEveryone()
      .whenComplete(() => _readingEveryone = null);

  Future<void> _readEveryone() async {
    await _ready;
    if (!_loaded) await refresh();
    final data = _data;
    final rows = <WhatsAppRow>[];
    var cursor = data.next;
    for (var i = 0; cursor != null && i < _maxPages; i++) {
      final page = await _page('conversations', cursor: cursor);
      if (page == null) break;
      rows.addAll((page['items'] as List).cast<WhatsAppRow>());
      cursor = page['next_cursor'] as String?;
    }
    if (_disposed || !identical(data, _data) || rows.isEmpty) return;
    data.older = rows;
    _notify();
  }

  /// Conversations read ahead, so that they open with their messages.
  final _queue = <String>{};
  int _readers = 0;

  void _drain() {
    while (_readers < 2 && _queue.isNotEmpty && !_offline) {
      final id = _queue.first;
      _queue.remove(id);
      _readers++;
      unawaited(
        sync(id).whenComplete(() {
          _readers--;
          if (!_disposed) _drain();
        }),
      );
    }
  }

  final _syncs = <String, Future<void>>{};
  final _again = <String>{};

  /// Reads what changed in one conversation.
  Future<void> sync(String id) {
    final running = _syncs[id];
    if (running != null) {
      _again.add(id);
      return running;
    }
    return _syncs[id] = _sync(id).whenComplete(() {
      _syncs.remove(id);
      if (_again.remove(id) && !_disposed) unawaited(sync(id));
    });
  }

  Future<void> _sync(String id) async {
    await _ready;
    final data = _data;
    final lastAt = conversation(id)?['last_at'] as String?;
    var page = await _page('conversations/$id/messages', thread: id);
    if (page == null) return;
    final info = {...page}
      ..remove('items')
      ..remove('next_cursor');
    final fresh = (page['items'] as List).cast<WhatsAppRow>().toList();
    final stored = data.threads[id]?.items ?? const <WhatsAppRow>[];
    final known = {
      for (final row in stored)
        if (row['local'] == null) row['id'],
    };
    bool joined() =>
        known.isEmpty || fresh.any((row) => known.contains(row['id']));
    var next = page['next_cursor'] as String?;
    for (var round = 0; round < 5 && next != null && !joined(); round++) {
      page = await _page(
        'conversations/$id/messages',
        thread: id,
        cursor: next,
      );
      if (page == null) return;
      fresh.addAll((page['items'] as List).cast<WhatsAppRow>());
      next = page['next_cursor'] as String?;
    }
    if (_disposed || !identical(data, _data)) return;

    // Read again: a message may have left while the server answered.
    final before = data.threads[id];
    final ids = fresh.map((row) => row['id']).toSet();
    final last = _date(fresh.lastOrNull?['at']);
    final older = [
      if (joined() && last != null)
        for (final row in before?.items ?? const <WhatsAppRow>[])
          if (row['local'] == null &&
              !ids.contains(row['id']) &&
              _date(row['at'])?.isAfter(last) != true)
            row,
    ];
    final items = [...fresh, ...older];
    for (final row in (before?.items ?? const <WhatsAppRow>[]).reversed) {
      if (row['local'] != null) _place(items, row);
    }
    data.threads[id] = WhatsAppThreadSnapshot(
      items: items,
      info: info,
      next: older.isEmpty ? next : before?.next,
      syncedAt: lastAt,
    );
    conversation(id)?['mine'] = info['mine'];
    _closed.remove(id);
    _stale.remove(id);
    unawaited(_store.saveThread(owner, id));
    _notify();
    _fetchFiles(id, fresh);
  }

  /// Puts a message that has not reached the server at its time.
  static void _place(List<WhatsAppRow> items, WhatsAppRow row) {
    final index = items.indexWhere(
      (other) => _compare(other['at'], row['at']) <= 0,
    );
    items.insert(index < 0 ? items.length : index, row);
  }

  /// Older messages, when the reader reaches the top of what is stored.
  Future<void> older(String id) async {
    final snapshot = thread(id);
    final cursor = snapshot?.next;
    if (snapshot == null || cursor == null) return;
    final page = await _page(
      'conversations/$id/messages',
      thread: id,
      cursor: cursor,
    );
    final current = thread(id);
    if (page == null || current == null || current.next != cursor) return;
    final ids = current.items.map((row) => row['id']).toSet();
    current.items = [
      ...current.items,
      ...(page['items'] as List).cast<WhatsAppRow>().where(
        (row) => !ids.contains(row['id']),
      ),
    ];
    current.next = page['next_cursor'] as String?;
    unawaited(_store.saveThread(owner, id));
    _notify();
  }

  Future<ConnectJson?> _page(
    String path, {
    String? thread,
    String? cursor,
  }) async {
    final data = _data;
    final session = _session();
    if (session == null) return null;
    final result = await session.request(
      path,
      cursor: cursor,
      query: thread == null ? null : const {'images': 'none'},
    );
    if (_disposed || !identical(data, _data)) return null;
    if (result is ApiError<ConnectJson>) {
      if (thread != null && const {403, 404}.contains(result.statusCode)) {
        _closed.add(thread);
        _data.conversations = [
          for (final row in _data.conversations)
            if (row['id'] != thread) row,
        ];
        unawaited(_store.remove(owner, thread));
        unawaited(_store.saveInbox(owner));
      } else {
        _offline = true;
      }
      _notify();
      return null;
    }
    if (_offline) {
      _offline = false;
      _notify();
    }
    return result.data;
  }

  static DateTime? _date(Object? value) =>
      DateTime.tryParse(value?.toString() ?? '');
  static int _compare(Object? a, Object? b) =>
      (_date(a) ?? DateTime(0)).compareTo(_date(b) ?? DateTime(0));

  // ──────────────────────────────── Files ───────────────────────────────

  final _downloads = <String, Future<String?>>{};
  final _attempts = <String, int>{};

  /// Where the file of a message is on the device, if it is there.
  String? file(String message) => _data.files[message];

  /// Pictures and voice notes come with the conversation; documents and
  /// videos wait for a tap.
  void _fetchFiles(String id, List<WhatsAppRow> rows) {
    const light = {'image', 'sticker', 'voice', 'audio'};
    var waiting = false;
    for (final row in rows.take(20)) {
      final media = row['media'];
      if (media is! Map) continue;
      if (media['ready'] == true) {
        if (light.contains(row['type']) && file(row['id'] as String) == null) {
          unawaited(_download(id, row, automatic: true));
        }
      } else {
        final at = _date(row['at']);
        waiting |=
            at != null && DateTime.now().difference(at).inMinutes.abs() < 10;
      }
    }
    // Wattisend is still fetching a file from WhatsApp: look again shortly.
    final attempt = _attempts[id] ?? 0;
    if (!waiting) {
      _attempts.remove(id);
    } else if (attempt < 5) {
      _attempts[id] = attempt + 1;
      late final Timer timer;
      timer = Timer(Duration(seconds: 3 << attempt), () {
        _timers.remove(timer);
        unawaited(sync(id));
      });
      _timers.add(timer);
    }
  }

  Future<String?> obtain(
    String thread,
    WhatsAppRow row, {
    void Function(double progress)? onProgress,
  }) => _download(thread, row, onProgress: onProgress);

  int _automatic = 0;

  Future<String?> _download(
    String thread,
    WhatsAppRow row, {
    void Function(double progress)? onProgress,
    bool automatic = false,
  }) async {
    final id = row['id'] as String;
    final known = file(id);
    if (known != null) return known;
    final running = _downloads[id];
    if (running != null) return running;
    final download = _fetch(thread, row, onProgress, automatic);
    _downloads[id] = download;
    try {
      return await download;
    } finally {
      unawaited(_downloads.remove(id));
    }
  }

  Future<String?> _fetch(
    String thread,
    WhatsAppRow row,
    void Function(double progress)? onProgress,
    bool automatic,
  ) async {
    final id = row['id'] as String;
    final data = _data;
    final folder = data.mediaFolder;
    if (folder == null) return null;
    // A few at a time: opening a list must not saturate a slow network.
    while (automatic && _automatic >= 3) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (_disposed) return null;
    }
    if (automatic) _automatic++;
    try {
      final target = '$folder/$id.${_extension(row)}';
      final partial = File('$target.part');
      final done =
          await _session()?.download(
            thread,
            id,
            partial.path,
            onProgress: onProgress,
          ) ??
          false;
      bool gone() => _disposed || !identical(data, _data);
      if (!done || gone()) {
        await WhatsAppStore.discard(partial.path);
        return null;
      }
      await partial.rename(target);
      if (gone()) {
        await WhatsAppStore.discard(target);
        return null;
      }
      data.files[id] = target;
      _notify();
      return target;
    } on FileSystemException {
      return null;
    } finally {
      if (automatic) _automatic--;
    }
  }

  static String _extension(WhatsAppRow row) {
    final media = row['media'] as Map?;
    final name = (media?['filename'] ?? row['filename'])?.toString() ?? '';
    final match = RegExp(r'\.([A-Za-z0-9]{1,5})$').firstMatch(name);
    if (match != null) return match[1]!.toLowerCase();
    final mime = media?['mime_type']?.toString().split(';').first;
    return switch (mime) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'image/webp' => 'webp',
      'audio/ogg' => 'ogg',
      'audio/mp4' || 'audio/x-m4a' => 'm4a',
      'audio/mpeg' => 'mp3',
      'audio/aac' => 'aac',
      'audio/amr' => 'amr',
      'video/mp4' => 'mp4',
      'video/3gpp' => '3gp',
      'application/pdf' => 'pdf',
      _ => 'bin',
    };
  }

  // ─────────────────────────────── Sending ──────────────────────────────

  /// Largest file per type accepted by WhatsApp and Wattisend, in bytes.
  static const limits = {
    'image': 5 * 1024 * 1024,
    'video': 16 * 1024 * 1024,
    'audio': 16 * 1024 * 1024,
    'voice': 16 * 1024 * 1024,
    'document': 24 * 1024 * 1024,
    'sticker': 5 * 1024 * 1024,
  };

  final _progress = <String, ValueNotifier<double>>{};
  ValueNotifier<double>? progress(String message) => _progress[message];

  /// Messages of one conversation leave one after the other, in order.
  final _outbox = <String, Future<void>>{};

  /// Shows the message at once and sends it in the background.
  ///
  /// A file at [path] is copied first: the original may be a temporary one.
  /// With [assetId], Wattisend already has it.
  Future<void> send(
    String thread, {
    String text = '',
    String? replyTo,
    String? type,
    String? path,
    String? filename,
    String? assetId,
    ConnectJson? attachment,
    ConnectJson? template,
    String? preview,
    String? reactTo,
    String? emoji,
  }) async {
    final id = const Uuid().v4();
    String? local;
    if (path != null) {
      local = await _keep(id, path, filename ?? path);
      if (type == 'voice' && local != path) {
        await deleteTemporaryVoiceRecording(path);
      }
      if (_disposed) return;
      _data.files[id] = local;
    }
    final kind =
        type ??
        switch (attachment?['type']) {
          'location' => 'location',
          'contact' => 'contacts',
          _ =>
            template != null
                ? 'template'
                : reactTo != null
                ? 'reaction'
                : 'text',
        };
    final row = <String, dynamic>{
      'id': id,
      'local': 'sending',
      'request_id': id,
      'direction': 'outbound',
      'author': 'team',
      // Kept once sent, until the server says it too.
      'sender': {'mine': true},
      'type': kind,
      'text': preview ?? text,
      'reply_to': replyTo,
      'at': DateTime.now().toUtc().toIso8601String(),
      'filename': filename,
      'asset_id': ?assetId,
      if (local != null)
        'media': {
          'ready': true,
          'filename': filename,
          'size': await File(local).length(),
        },
      if (kind == 'location')
        'location': {
          'latitude': attachment!['latitude'],
          'longitude': attachment['longitude'],
        },
      if (kind == 'contacts')
        'contacts': [
          {
            'name': attachment!['name'],
            'phones': [attachment['phone']],
          },
        ],
      if (kind == 'reaction') 'reaction': {'to': reactTo, 'emoji': emoji ?? ''},
      'payload': {
        'operation': template != null
            ? 'template'
            : reactTo != null
            ? 'react'
            : 'send',
        if (template == null && reactTo == null) 'text': text,
        'reply_to': ?(reactTo ?? replyTo),
        if (reactTo != null) 'emoji': emoji ?? '',
        'template': ?template,
        'attachment': ?attachment,
      },
    };
    final snapshot = _data.threads[thread] ??= WhatsAppThreadSnapshot();
    snapshot.items = [row, ...snapshot.items];
    if (local != null) _progress[id] = ValueNotifier(0);
    _notify();
    _announce(kind);
    _deliver(thread, row);
  }

  Future<String> _keep(String id, String path, String name) async {
    final folder = _data.mediaFolder;
    if (folder == null) return path;
    final match = RegExp(r'\.([A-Za-z0-9]{1,5})$').firstMatch(name);
    final target = '$folder/$id.${match?[1]?.toLowerCase() ?? 'bin'}';
    try {
      return (await File(path).copy(target)).path;
    } on FileSystemException {
      return path;
    }
  }

  void retrySend(String thread, String message) {
    final row = _row(thread, message);
    if (row == null || row['local'] != 'failed') return;
    row['local'] = 'sending';
    if (row['media'] != null) _progress[message] ??= ValueNotifier(0);
    _notify();
    _announce(row['type'] as String?);
    _deliver(thread, row);
  }

  void _announce(String? kind) => ChatSounds.shared.play(switch (kind) {
    'voice' => ChatSound.voiceSent,
    'reaction' => ChatSound.reaction,
    _ => ChatSound.sent,
  });

  void discard(String thread, String message) {
    final row = _row(thread, message);
    if (row == null || row['local'] != 'failed') return;
    _data.threads[thread]!.items = [
      for (final other in _data.threads[thread]!.items)
        if (!identical(other, row)) other,
    ];
    final path = _data.files.remove(message);
    if (path != null && path.startsWith('${_data.mediaFolder}/')) {
      unawaited(File(path).delete().then<void>((_) {}, onError: (_) {}));
    }
    unawaited(_store.saveThread(owner, thread));
    _notify();
  }

  WhatsAppRow? _row(String thread, String message) => _data
      .threads[thread]
      ?.items
      .where((row) => row['id'] == message)
      .firstOrNull;

  void _deliver(String thread, WhatsAppRow row) {
    unawaited(_store.saveThread(owner, thread));
    final previous = _outbox[thread] ?? Future<void>.value();
    _outbox[thread] = previous.then((_) async {
      if (_disposed) return;
      final data = _data;
      final result = await _leave(thread, row);
      if (_disposed || !identical(data, _data)) return;
      _settle(thread, row, result);
    });
  }

  Future<ApiResult<ConnectJson>> _leave(String thread, WhatsAppRow row) async {
    try {
      final id = row['id'] as String;
      final payload = {...row['payload'] as Map<String, dynamic>};
      if (row['media'] != null) {
        if (row['asset_id'] == null) {
          final session = _session();
          final uploaded = await session?.upload(
            thread,
            path: file(id)!,
            type: row['type'] as String,
            filename: row['filename'] as String? ?? 'fichier',
            onProgress: (value) => _progress[id]?.value = value,
          );
          if (uploaded is! ApiSuccess<ConnectJson>) {
            return uploaded ?? const ApiError(message: 'Connexion interrompue');
          }
          row['asset_id'] = uploaded.data['asset_id'];
        }
        payload['attachment'] = {
          'type': row['type'],
          'asset_id': row['asset_id'],
        };
      }
      return await request(
        'conversations/$thread/actions',
        data: {...payload, 'request_id': row['request_id']},
      );
    } catch (_) {
      return const ApiError(message: 'Connexion interrompue');
    }
  }

  void _settle(String thread, WhatsAppRow row, ApiResult<ConnectJson> result) {
    final id = row['id'] as String;
    _progress.remove(id)?.dispose();
    if (result is ApiSuccess<ConnectJson>) {
      final sent = result.data['message_id'] as String? ?? id;
      final path = _data.files.remove(id);
      if (path != null) unawaited(_adopt(sent, path));
      final snapshot = _data.threads[thread];
      if (snapshot != null) {
        final arrived = snapshot.items.any((other) => other['id'] == sent);
        if (arrived) {
          // The live update was faster than the answer.
          snapshot.items = [
            for (final other in snapshot.items)
              if (!identical(other, row)) other,
          ];
        } else {
          row
            ..['id'] = sent
            ..['status'] = 'pending'
            ..remove('local')
            ..remove('payload')
            ..remove('asset_id')
            ..remove('request_id');
        }
      }
      unawaited(sync(thread));
      unawaited(refresh());
    } else {
      final error = result as ApiError<ConnectJson>;
      final status = error.statusCode;
      row['local'] = 'failed';
      ChatSounds.shared.play(ChatSound.failed);
      row['error'] = switch (status) {
        409 => 'Une réponse est en cours ou un autre agent a pris la main.',
        413 => 'Fichier trop volumineux pour WhatsApp.',
        422 => 'Message refusé. Vérifiez le contenu et la fenêtre de réponse.',
        403 || 404 => 'Accès retiré ou conversation indisponible.',
        _ => 'Envoi non confirmé. Touchez le message pour réessayer.',
      };
      if (status != null && status >= 400 && status < 500) {
        // Refused for good under this number: a new attempt is a new request.
        row
          ..['request_id'] = const Uuid().v4()
          ..remove('asset_id');
      }
    }
    unawaited(_store.saveThread(owner, thread));
    _notify();
  }

  /// The file sent becomes the one of the message: nothing to download.
  Future<void> _adopt(String message, String path) async {
    final data = _data;
    final dot = path.lastIndexOf('.');
    final target = '${data.mediaFolder}/$message${path.substring(dot)}';
    data.files[message] = path;
    if (!path.startsWith('${data.mediaFolder}/')) return;
    try {
      data.files[message] = (await File(path).rename(target)).path;
      _notify();
    } on FileSystemException {
      // Still readable under its first name until the app restarts.
    }
  }

  // ─────────────────────────────── Actions ──────────────────────────────

  /// Runs [operation] and returns why it was refused, or null.
  Future<String?> act(
    String thread,
    String operation, {
    ConnectJson more = const {},
  }) async {
    final result = await request(
      'conversations/$thread/actions',
      data: {'operation': operation, 'request_id': const Uuid().v4(), ...more},
    );
    if (_disposed) return null;
    final snapshot = this.thread(thread);
    if (result is! ApiError<ConnectJson> &&
        snapshot != null &&
        const {'takeover', 'resume'}.contains(operation)) {
      // Accepted: shown now, the reading below brings the rest.
      final mine = operation == 'takeover';
      snapshot.info = {
        ...snapshot.info,
        'mine': mine,
        'state': mine ? 'human' : 'bot',
        'can_reply': true,
        'holder': {'kind': mine ? 'me' : 'assistant'},
        'can_take_over': !mine,
        'can_resume': mine,
      };
      _notify();
      unawaited(sync(thread));
    } else {
      await sync(thread);
    }
    unawaited(refresh());
    if (result is! ApiError<ConnectJson>) return null;
    return switch (result.statusCode) {
      409 => 'Une réponse est en cours ou quelqu’un d’autre a pris la main.',
      403 || 404 => 'Accès retiré ou conversation indisponible.',
      _ => 'Action non confirmée. Réessayez.',
    };
  }

  final _acknowledged = <String, String>{};
  final _cleared = <String, (String?, String?)>{};
  final _typedAt = <String, DateTime>{};

  /// The conversation is on screen: it is read here, and the customer sees it
  /// once the agent holds the conversation. With [typing], WhatsApp shows
  /// them that an answer is being written.
  void seen(String thread, {bool typing = false}) {
    final row = conversation(thread);
    final at = row?['last_at'] as String?;
    final total = row?['unread'] as int? ?? 0;
    if (at != null &&
        (_data.seen[thread] != at || (_data.counts[thread] ?? 0) != total)) {
      _data.seen[thread] = at;
      _data.counts[thread] = total;
      unawaited(_store.saveInbox(owner));
      scheduleMicrotask(_notify);
    }
    final snapshot = this.thread(thread);
    final info = snapshot?.info ?? const {};
    final received = [
      for (final item in snapshot?.items ?? const <WhatsAppRow>[])
        if (item['direction'] == 'inbound') item['id'] as String,
    ];
    if (!typing && _cleared[thread] != (at, received.firstOrNull)) {
      _cleared[thread] = (at, received.firstOrNull);
      onSeen?.call(thread, received.take(30).toList());
    }
    if (received.isEmpty || !allows('read')) return;
    // Typing belongs to who answers. Reading does not need to take over, but
    // what a colleague holds stays theirs to read.
    if (typing
        ? info['mine'] != true ||
              info['window_open'] != true ||
              info['can_reply'] != true
        : WhatsAppHolder.of(info).isTaken) {
      return;
    }
    final last = received.first;
    final now = DateTime.now();
    if (typing) {
      // WhatsApp shows it for 25 seconds, or until the answer arrives.
      final previous = _typedAt[thread];
      if (previous != null && now.difference(previous).inSeconds < 20) return;
      _typedAt[thread] = now;
    } else if (_acknowledged[thread] == last || total == 0) {
      return;
    }
    _acknowledged[thread] = last;
    unawaited(
      request(
        'conversations/$thread/actions',
        data: {
          'operation': 'read',
          'typing': typing,
          'request_id': const Uuid().v4(),
        },
      ),
    );
  }

  /// When the customer last wrote, to tell that they are around. WhatsApp
  /// does not share who is online.
  DateTime? lastWroteAt(String thread) {
    final at = this
        .thread(thread)
        ?.items
        .where((item) => item['direction'] == 'inbound')
        .firstOrNull?['at'];
    final date = _date(at);
    if (date == null) return null;
    final now = DateTime.now();
    return DateTime.fromMillisecondsSinceEpoch(
      math.min(date.millisecondsSinceEpoch, now.millisecondsSinceEpoch),
    );
  }
}
