import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../domain/entity/messaging/conversation_list_entry.dart';
import 'message_provider.dart';
import 'support_provider.dart';
import 'thread_snapshot_store.dart';

part 'thread_prefetch.g.dart';

/// Gets the latest threads of the inbox ready before they are opened.
///
/// A native messenger opens a conversation on messages it already holds. Here
/// a thread was read from disk at every launch before it could be shown, and
/// the opening transition painted a spinner meanwhile. This reads the local
/// history of the most recent entries of the inbox into memory, so that they
/// open in their first frame.
///
/// It never asks the server: a thread is fetched once, when it is first
/// opened, and the messages endpoint is rate limited per account.
class ThreadPrefetcher {
  ThreadPrefetcher({required ThreadSnapshotStore store}) : _store = store;

  /// Entries read into memory, from the most recent. Kept well below the
  /// store's memory bound, so that this never evicts a thread the user opened.
  static const depth = 20;

  final ThreadSnapshotStore _store;

  String? _owner;
  final Set<String> _warmed = {};
  List<ConversationListEntry>? _waiting;
  Future<void>? _running;
  bool _disposed = false;

  /// Completes when the current pass, if any, is over. For tests.
  Future<void> get idle => _running ?? Future<void>.value();

  void consider(String owner, List<ConversationListEntry> entries) {
    if (_disposed) return;
    if (_owner != owner) {
      _owner = owner;
      _warmed.clear();
    }
    _waiting = entries;
    _running ??= _drain().whenComplete(() => _running = null);
  }

  void dispose() => _disposed = true;

  bool _live(String owner) => !_disposed && _owner == owner;

  Future<void> _drain() async {
    while (!_disposed && _waiting != null) {
      final entries = _waiting!;
      _waiting = null;
      final owner = _owner;
      if (owner == null) return;
      final recent = [...entries]..sort((a, b) => b.date.compareTo(a.date));
      for (final entry in recent.take(depth)) {
        if (!_live(owner)) return;
        final id = entry.conversationId;
        if (_store.peek(owner, id) != null || !_warmed.add(id)) continue;
        await _store.load(owner, id);
      }
    }
  }
}

@Riverpod(keepAlive: true)
ThreadPrefetcher threadPrefetcher(Ref ref) {
  final prefetcher = ThreadPrefetcher(
    store: ref.read(threadSnapshotStoreProvider),
  );
  ref.onDispose(prefetcher.dispose);
  ref.listen(supportQueueProvider, (_, next) {
    final entries = next.value;
    final owner = ref.read(currentUserIdProvider);
    if (entries == null || owner == null) return;
    prefetcher.consider(owner, entries);
  }, fireImmediately: true);
  return prefetcher;
}
