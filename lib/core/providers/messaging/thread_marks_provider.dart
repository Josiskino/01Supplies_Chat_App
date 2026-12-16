import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../utils/preferences.dart';
import 'message_provider.dart';
import 'thread_snapshot_store.dart';

/// Personal markers contain IDs only. They never change another agent's view.
class ThreadMarks {
  const ThreadMarks({
    this.pinned,
    this.stars = const {},
    this.forwarded = const {},
  });
  final String? pinned;
  final Set<String> stars;
  final Set<String> forwarded;

  static ThreadMarks decode(String raw) {
    if (raw.isEmpty) return const ThreadMarks();
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return ThreadMarks(
        pinned: json['pin'] as String?,
        stars: (json['stars'] as List).whereType<String>().toSet(),
        forwarded: (json['forwarded'] as List).whereType<String>().toSet(),
      );
    } catch (_) {
      return const ThreadMarks();
    }
  }

  String encode() => jsonEncode({
    'pin': pinned,
    'stars': stars.toList(),
    'forwarded': forwarded.toList(),
  });
}

final threadMarksProvider =
    NotifierProvider.family<ThreadMarksController, ThreadMarks, String>(
      ThreadMarksController.new,
    );

class ThreadMarksController extends Notifier<ThreadMarks> {
  ThreadMarksController(this.id);
  final String id;
  Future<void> _ready = Future.value();
  String? _key;
  int _generation = 0;

  @override
  ThreadMarks build() {
    final user = ref.watch(currentUserIdProvider);
    final generation = ++_generation;
    _key = user == null || user.isEmpty
        ? null
        : 'thread_marks_v1.${ThreadSnapshotStore.playbackScope(user, id)}';
    if (_key case final key?) {
      _ready = SharedPreferencesHelper.getValue(key)
          .then((raw) {
            if (ref.mounted && generation == _generation) {
              state = ThreadMarks.decode(raw);
            }
          })
          .catchError((Object _) {});
    }
    return const ThreadMarks();
  }

  Future<bool> _update(ThreadMarks Function(ThreadMarks) transform) {
    final key = _key;
    final generation = _generation;
    if (key == null) return Future.value(false);
    final result = _ready.then((_) async {
      if (!ref.mounted || _generation != generation) return false;
      final next = transform(state);
      try {
        final ok = await SharedPreferencesHelper.setValue(key, next.encode());
        if (!ref.mounted || _generation != generation || !ok) return false;
        state = next;
        return true;
      } catch (_) {
        return false;
      }
    });
    _ready = result.then<void>((_) {});
    return result;
  }

  Future<bool> pin(String? message) => _update(
    (s) => ThreadMarks(pinned: message, stars: s.stars, forwarded: s.forwarded),
  );
  Future<bool> toggleStar(String message) => _update((s) {
    final stars = {...s.stars};
    if (!stars.remove(message)) stars.add(message);
    return ThreadMarks(pinned: s.pinned, stars: stars, forwarded: s.forwarded);
  });
  Future<bool> markForwarded(String messageId) => _update(
    (s) => ThreadMarks(
      pinned: s.pinned,
      stars: s.stars,
      forwarded: {...s.forwarded, messageId},
    ),
  );
}
