import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_ui_route.dart';
import '../../../core/services/chat_sounds.dart';
import '../../../core/utils/localization_helper.dart';
import '../search/search_screen.dart';
import 'widgets/thread_bars.dart';

/// A message as navigation needs it.
typedef ThreadItem = ({String id, bool incoming});

/// Navigation is based on message IDs, not pixel offsets or the sender's name.
/// The list is reversed: offset zero is the newest end.
///
/// Shared by the 01 Chat threads and the WhatsApp ones: opening at the first
/// unread message, jumping to a message, search results, older pages and the
/// way back to the newest message.
mixin ThreadNavigation<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  /// The conversation on screen.
  String get threadId;

  /// The message to open at, when the thread was opened for it.
  String? get openingMessageId;

  /// The messages loaded, from the oldest.
  List<ThreadItem> get threadItems;

  bool get hasOlder;

  /// Older messages are already on their way.
  bool get readingOlder;
  Future<void> readOlder();

  final threadScroll = ScrollController();
  final Map<String, GlobalKey> messageKeys = {};
  String? highlighted;
  String? _firstUnread;
  int _unreadCount = 0;
  int _newCount = 0;
  bool initialPositionSet = false;
  bool _away = false;
  bool _loadingOlder = false;
  bool _olderError = false;
  bool seeking = false;
  int _navigation = 0;
  String? _lastSeenId;
  String? _lastIncomingId;
  SearchSelection? searchHits;
  Timer? _highlightTimer;

  void disposeNavigation() {
    _highlightTimer?.cancel();
    threadScroll.dispose();
  }

  bool reachedLatest = false;

  void trackMessages(int unread) {
    final source = threadItems;
    if (source.isEmpty) return;
    _announceArrival(source);
    if (!initialPositionSet) {
      initialPositionSet = true;
      _lastSeenId = source.last.id;
      final target = openingMessageId;
      if (unread > 0 || target != null) {
        seeking = true;
        final token = ++_navigation;
        final through = source.last.id;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && token == _navigation) {
            _openAtUnread(unread, through, token, target);
          }
        });
      }
      return;
    }
    if (_lastSeenId == source.last.id) return;
    final previous = source.lastIndexWhere((m) => m.id == _lastSeenId);
    _lastSeenId = source.last.id;
    if (previous < 0 || !_away || seeking) return;
    final arrivals = source
        .skip(previous + 1)
        .where((m) => m.incoming)
        .toList();
    if (arrivals.isEmpty) return;
    _keepReadingPosition();
    _newCount += arrivals.length;
    if (_firstUnread == null || reachedLatest) {
      _firstUnread = arrivals.first.id;
      _unreadCount = 0;
      reachedLatest = false;
    }
    _unreadCount += arrivals.length;
  }

  /// Sounds when a message of the contact is added at the newest end. Followed
  /// apart from [_lastSeenId], which a message still being sent can hold.
  void _announceArrival(List<ThreadItem> source) {
    final latest = source.lastIndexWhere((m) => m.incoming);
    if (latest < 0 || source[latest].id == _lastIncomingId) return;
    final previous = _lastIncomingId;
    _lastIncomingId = source[latest].id;
    // Opening the thread, or a first page read again from elsewhere.
    if (!initialPositionSet) return;
    final added = previous == null
        // Older pages also bring messages, but never at the end.
        ? latest == source.length - 1
        : source.take(latest).any((m) => m.id == previous);
    if (added) ChatSounds.shared.play(ChatSound.received);
  }

  Future<void> _openAtUnread(
    int unread,
    String through,
    int token,
    String? target,
  ) async {
    if (unread > 0) {
      // Ignore arrivals received while older pages were being fetched.
      for (var page = 0; mounted && token == _navigation; page++) {
        final messages = threadItems;
        final end = messages.lastIndexWhere((m) => m.id == through);
        final incoming = messages
            .sublist(0, end + 1)
            .reversed
            .where((m) => m.incoming)
            .take(unread)
            .toList();
        if (incoming.length < unread &&
            end >= 0 &&
            page < 12 &&
            target == null &&
            await _loadOlder()) {
          continue;
        }
        if (!mounted || token != _navigation) return;
        setState(() {
          _firstUnread = incoming.lastOrNull?.id;
          _unreadCount = incoming.length;
        });
        break;
      }
    }
    if (!mounted || token != _navigation) return;
    final id = target ?? _firstUnread;
    if (id != null) {
      await scrollToMessage(id, highlight: target != null);
    } else {
      setState(() => seeking = false);
    }
  }

  // A reversed list prepends incoming bubbles at offset zero. Preserve a
  // visible row's actual coordinate, including variable-height files and text.
  void _keepReadingPosition() {
    if (!threadScroll.hasClients ||
        threadScroll.position.isScrollingNotifier.value) {
      return;
    }
    final offset = threadScroll.offset;
    final token = _navigation;
    final height = MediaQuery.sizeOf(context).height;
    for (final key in messageKeys.values) {
      final box = key.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top < 0 || top >= height) continue;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            token != _navigation ||
            !threadScroll.hasClients ||
            threadScroll.offset != offset ||
            threadScroll.position.isScrollingNotifier.value) {
          return;
        }
        final next = key.currentContext?.findRenderObject();
        if (next is! RenderBox || !next.attached || !next.hasSize) return;
        final delta = top - next.localToGlobal(Offset.zero).dy;
        if (delta.isFinite && delta.abs() > 0.5) {
          threadScroll.jumpTo(
            (offset + delta).clamp(0.0, threadScroll.position.maxScrollExtent),
          );
        }
      });
      return;
    }
  }

  void onThreadScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return;
    final away = n.metrics.extentBefore > 80;
    final older =
        n is ScrollUpdateNotification &&
        (n.scrollDelta ?? 0) > 0 &&
        n.metrics.extentAfter < 180;
    if (n is ScrollStartNotification && n.dragDetails != null && seeking) {
      _navigation++;
      seeking = false;
    }
    if (away == _away && !older) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !threadScroll.hasClients) return;
      final away = threadScroll.position.extentBefore > 80;
      if (away != _away) {
        setState(() {
          _away = away;
          if (!away) _newCount = 0;
        });
      }
      if (older &&
          !seeking &&
          !_olderError &&
          threadScroll.position.extentAfter < 180) {
        _loadOlder();
      }
    });
  }

  Future<bool> _loadOlder() async {
    if (!hasOlder || _loadingOlder || readingOlder) return false;
    final first = threadItems.firstOrNull?.id;
    if (first == null) return false;
    setState(() {
      _loadingOlder = true;
      _olderError = false;
    });
    var advanced = false;
    try {
      await readOlder();
      if (!mounted) return false;
      advanced = threadItems.firstOrNull?.id != first;
      _olderError = !advanced && hasOlder;
    } catch (_) {
      _olderError = true;
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
    return advanced;
  }

  Future<void> scrollToMessage(String id, {bool highlight = true}) async {
    final token = ++_navigation;
    seeking = true;
    final l = LocalizationHelper.of(context);
    bool active() => mounted && token == _navigation;
    try {
      // Keep requests bounded when a quote references a removed message.
      for (
        var page = 0;
        page < 12 && active() && !threadItems.any((m) => m.id == id);
        page++
      ) {
        if (!await _loadOlder()) break;
      }
      if (!active()) return;
      final messages = threadItems;
      final target = messages.indexWhere((m) => m.id == id);
      if (target >= 0) {
        // Lay out a distant row lazily. Each jump narrows the visible range
        // even with photos and variable-height paragraphs in between.
        double lower = 0;
        double? upper;
        for (var attempt = 0; attempt < 30 && active(); attempt++) {
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted || !active() || !threadScroll.hasClients) return;
          final anchor = messageKeys[id]?.currentContext;
          if (anchor != null && anchor.mounted) {
            await Scrollable.ensureVisible(
              anchor,
              duration: !highlight || MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              alignment: highlight ? 0.5 : 0.85,
            );
            if (!active()) return;
            setState(() {
              _away = threadScroll.position.extentBefore > 80;
              if (highlight) highlighted = id;
            });
            if (highlight) {
              _highlightTimer?.cancel();
              _highlightTimer = Timer(const Duration(milliseconds: 1500), () {
                if (mounted) setState(() => highlighted = null);
              });
            }
            return;
          }
          final pos = threadScroll.position;
          final first = messages.indexWhere(
            (m) => messageKeys[m.id]?.currentContext != null,
          );
          final last = messages.lastIndexWhere(
            (m) => messageKeys[m.id]?.currentContext != null,
          );
          if (first < 0 || pos.maxScrollExtent <= 0) break;
          if (target < first) {
            lower = pos.pixels;
          } else if (target > last) {
            upper = pos.pixels;
          } else {
            break;
          }
          final high = upper ?? pos.maxScrollExtent;
          final next = upper == null && target == 0 ? high : (lower + high) / 2;
          if ((next - pos.pixels).abs() < 0.5) break;
          threadScroll.jumpTo(next.clamp(0.0, pos.maxScrollExtent));
        }
      }
      if (mounted && active()) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(l.threadToolsMissing)));
      }
    } finally {
      if (active()) setState(() => seeking = false);
    }
  }

  Future<void> findInThread([MessageFilter filter = MessageFilter.all]) async {
    FocusScope.of(context).unfocus();
    final selection = await context.push<SearchSelection>(
      Uri(
        path: AppUiRoute.search,
        queryParameters: {'thread': threadId, 'filter': filter.name},
      ).toString(),
    );
    if (selection == null || !mounted) return;
    _selectHit(selection.ids, selection.index);
  }

  void _selectHit(List<String> ids, int index) {
    setState(() => searchHits = (ids: ids, index: index));
    scrollToMessage(ids[index]);
  }

  Widget hitBar(SearchSelection results) => SearchHitBar(
    index: results.index,
    count: results.ids.length,
    onSelect: (index) => _selectHit(results.ids, index),
    onSearch: findInThread,
    onClose: () => setState(() => searchHits = null),
  );

  Widget withUnreadMarker(String id, Widget child) {
    if (id != _firstUnread) return child;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        UnreadDivider(count: _unreadCount),
        child,
      ],
    );
  }

  List<Widget> navigationControls(AppLocalizations l) => [
    if (_loadingOlder || _olderError || seeking)
      Positioned(
        top: 4,
        left: 0,
        right: 0,
        child: Center(
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            shape: const StadiumBorder(),
            elevation: 2,
            child: _olderError
                ? TextButton(
                    onPressed: _loadOlder,
                    child: Text(l.threadToolsHistoryError),
                  )
                : const Padding(
                    padding: EdgeInsets.all(10),
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
          ),
        ),
      ),
    if (_away)
      Positioned(
        right: 14,
        bottom: 12,
        child: JumpToLatestButton(
          newCount: _newCount,
          onPressed: () {
            _navigation++;
            seeking = false;
            if (threadScroll.hasClients) {
              threadScroll.animateTo(
                0,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
              );
            }
          },
        ),
      ),
  ];
}
