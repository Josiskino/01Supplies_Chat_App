import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../../domain/repository/messaging/message_repository.dart';
import '../../services/inbox_tools_store.dart';
import '../realtime/realtime_provider.dart';
import 'message_provider.dart';
import 'support_provider.dart';

final inboxToolsProvider = NotifierProvider<InboxTools, InboxToolsState>(
  InboxTools.new,
);

class InboxToolsState {
  const InboxToolsState({
    this.muted = const {},
    this.archived = const {},
    this.unread = const {},
    this.removedThrough = const {},
  });

  final Set<String> muted;
  final Set<String> archived;
  final Set<String> unread;
  final Map<String, int> removedThrough;

  bool isHidden(ConversationListEntry entry) {
    final through = removedThrough[entry.conversationId];
    return through != null && entry.date.microsecondsSinceEpoch <= through;
  }

  bool isUnread(ConversationListEntry entry) =>
      entry.unreadCount > 0 || unread.contains(entry.conversationId);

  factory InboxToolsState.fromJson(Map<String, dynamic> json) {
    Set<String> ids(String key) {
      final values = json[key];
      return values is List ? values.whereType<String>().toSet() : {};
    }

    final removed = json['removedThrough'];
    return InboxToolsState(
      muted: ids('muted'),
      archived: ids('archived'),
      unread: ids('unread'),
      removedThrough: {
        if (removed is Map<String, dynamic>)
          for (final item in removed.entries)
            if (item.value is int) item.key: item.value as int,
      },
    );
  }

  Map<String, dynamic> toJson() => {
    'muted': muted.toList(),
    'archived': archived.toList(),
    'unread': unread.toList(),
    'removedThrough': removedThrough,
  };
}

class InboxTools extends Notifier<InboxToolsState> {
  static const _store = InboxToolsStore();
  Future<void> _pending = Future.value();
  String? _owner;
  Future<void> get ready => _pending;
  int _generation = 0;

  @override
  InboxToolsState build() {
    final owner = _owner = ref.watch(currentUserIdProvider);
    final generation = ++_generation;
    _pending = _pending.then((_) async {
      if (owner == null || owner.isEmpty) return;
      try {
        final saved = await _store.read(owner);
        if (ref.mounted && _generation == generation) {
          state = InboxToolsState.fromJson(saved);
        }
      } catch (_) {
        // The inbox must stay usable if storage is unavailable.
      }
    });
    ref.listen(visibleConversationProvider, (_, id) {
      if (id != null) unawaited(clearReminder(id));
    });
    return const InboxToolsState();
  }

  Future<bool> allowsBanner(String id) async {
    final generation = _generation;
    await ready;
    return ref.mounted &&
        generation == _generation &&
        !state.muted.contains(id);
  }

  Future<void> clearReminder(String id) async {
    final generation = _generation;
    await ready;
    if (ref.mounted && generation == _generation && state.unread.contains(id)) {
      await setUnread([id], false);
    }
  }

  /// Clear the local reminder separately from the server's read receipt.
  /// Viewing an unassigned support ticket must never implicitly claim it.
  Future<bool> markRead(Iterable<ConversationListEntry> entries) async {
    final generation = _generation;
    final me = _owner;
    if (me == null || me.isEmpty) return false;
    final targets = entries.toList();
    final success = await setUnread(
      targets.map((e) => e.conversationId),
      false,
    );
    if (!success || !ref.mounted || generation != _generation) return false;

    Future<bool> acknowledge(ConversationListEntry entry) async {
      if (!ref.mounted || generation != _generation) return false;
      if (entry.unreadCount == 0) return true;
      final id = entry.conversationId;
      if (!(entry.isSupport || entry.ticketId != null) ||
          entry.assigneeId == me) {
        try {
          final result = await ref
              .read(markReadUseCaseProvider)
              .call(MarkReadParams(id));
          if (result.isLeft()) return false;
        } catch (_) {
          return false;
        }
      }
      if (!ref.mounted || generation != _generation) return false;
      final current = ref
          .read(supportQueueProvider)
          .value
          ?.where((candidate) => candidate.conversationId == id)
          .firstOrNull;
      if (current != null && !current.date.isAfter(entry.date)) {
        ref
            .read(supportQueueProvider.notifier)
            .markConversationRead(id, through: entry.date);
      }
      return true;
    }

    var complete = true;
    for (var i = 0; i < targets.length; i += 4) {
      final batch = targets.skip(i).take(4).map(acknowledge);
      if ((await Future.wait(batch)).contains(false)) complete = false;
    }
    return complete;
  }

  Future<bool> setMuted(Iterable<String> ids, bool value) =>
      _toggle('muted', ids, value);

  Future<bool> setArchived(Iterable<String> ids, bool value) =>
      _toggle('archived', ids, value);

  Future<bool> setUnread(Iterable<String> ids, bool value) =>
      _toggle('unread', ids, value);

  Future<bool> _toggle(String key, Iterable<String> ids, bool value) {
    final targets = ids.toSet();
    return _update((data) {
      final set = (data[key] as List<String>).toSet();
      if (value) {
        set.addAll(targets);
      } else {
        set.removeAll(targets);
      }
      data[key] = set.toList();
    });
  }

  Future<bool> remove(Iterable<ConversationListEntry> entries) {
    final targets = {
      for (final entry in entries)
        entry.conversationId: entry.date.microsecondsSinceEpoch,
    };
    return _update((data) {
      for (final key in ['unread', 'archived', 'muted']) {
        (data[key] as List<String>).removeWhere(targets.containsKey);
      }
      data['removedThrough'] = {...state.removedThrough, ...targets};
    });
  }

  Future<bool> _update(void Function(Map<String, dynamic>) change) {
    final owner = _owner;
    final generation = _generation;
    if (owner == null || owner.isEmpty) return Future.value(false);
    final result = _pending.then((_) async {
      if (!ref.mounted || generation != _generation) return false;
      try {
        final data = state.toJson();
        change(data);
        if (!await _store.write(owner, data)) return false;
        if (!ref.mounted || generation != _generation) return false;
        state = InboxToolsState.fromJson(data);
        return true;
      } catch (_) {
        return false;
      }
    });
    _pending = result.then((_) {});
    return result;
  }
}
