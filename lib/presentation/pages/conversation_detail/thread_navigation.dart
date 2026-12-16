part of 'conversation_detail_screen.dart';

/// Navigation is based on message IDs, not pixel offsets or the sender's name.
/// The list is reversed: offset zero is the newest end.
mixin _ThreadNavigation on ConsumerState<ConversationDetailScreen> {
  final _scroll = ScrollController();
  final Map<String, GlobalKey> _messageKeys = {};
  String? _highlighted;
  String? _firstUnread;
  int _unreadCount = 0;
  int _newCount = 0;
  bool _initialPositionSet = false;
  bool _away = false;
  bool _loadingOlder = false;
  bool _olderError = false;
  bool _seeking = false;
  int _navigation = 0;
  String? _lastSeenId;
  SearchSelection? _results;
  Timer? _highlightTimer;

  void _disposeNavigation() {
    _highlightTimer?.cancel();
    _scroll.dispose();
  }

  List<MessageEntity> get _currentMessages {
    final value = ref.read(threadProvider(widget.conversationId)).value;
    return value is ThreadMessages ? value.messages : const [];
  }

  bool _reachedLatest = false;

  bool _isIncoming(MessageEntity message, String? owner) =>
      !message.isMine(owner) &&
      !message.isDeleted &&
      message.type != MessageType.system;

  void _trackMessages(List<MessageEntity> source, String? owner, int unread) {
    if (source.isEmpty) return;
    if (!_initialPositionSet) {
      _initialPositionSet = true;
      _lastSeenId = source.last.id;
      final target = widget.initialMessageId;
      if (unread > 0 || target != null) {
        _seeking = true;
        final token = ++_navigation;
        final through = source.last.id;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && token == _navigation) {
            _openAtUnread(owner, unread, through, token, target);
          }
        });
      }
      return;
    }
    if (_lastSeenId == source.last.id) return;
    final previous = source.lastIndexWhere((m) => m.id == _lastSeenId);
    _lastSeenId = source.last.id;
    if (previous < 0 || !_away || _seeking) return;
    final arrivals = source
        .skip(previous + 1)
        .where((m) => _isIncoming(m, owner))
        .toList();
    if (arrivals.isEmpty) return;
    _keepReadingPosition();
    _newCount += arrivals.length;
    if (_firstUnread == null || _reachedLatest) {
      _firstUnread = arrivals.first.id;
      _unreadCount = 0;
      _reachedLatest = false;
    }
    _unreadCount += arrivals.length;
  }

  Future<void> _openAtUnread(
    String? owner,
    int unread,
    String through,
    int token,
    String? target,
  ) async {
    if (unread > 0) {
      // Ignore arrivals received while older pages were being fetched.
      for (var page = 0; mounted && token == _navigation; page++) {
        final messages = _currentMessages;
        final end = messages.lastIndexWhere((m) => m.id == through);
        final incoming = messages
            .sublist(0, end + 1)
            .reversed
            .where((m) => _isIncoming(m, owner))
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
      await _scrollToMessage(id, highlight: target != null);
    } else {
      setState(() => _seeking = false);
    }
  }

  // A reversed list prepends incoming bubbles at offset zero. Preserve a
  // visible row's actual coordinate, including variable-height files and text.
  void _keepReadingPosition() {
    if (!_scroll.hasClients || _scroll.position.isScrollingNotifier.value) {
      return;
    }
    final offset = _scroll.offset;
    final token = _navigation;
    final height = MediaQuery.sizeOf(context).height;
    for (final key in _messageKeys.values) {
      final box = key.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top < 0 || top >= height) continue;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            token != _navigation ||
            !_scroll.hasClients ||
            _scroll.offset != offset ||
            _scroll.position.isScrollingNotifier.value) {
          return;
        }
        final next = key.currentContext?.findRenderObject();
        if (next is! RenderBox || !next.attached || !next.hasSize) return;
        final delta = top - next.localToGlobal(Offset.zero).dy;
        if (delta.isFinite && delta.abs() > 0.5) {
          _scroll.jumpTo(
            (offset + delta).clamp(0.0, _scroll.position.maxScrollExtent),
          );
        }
      });
      return;
    }
  }

  void _onThreadScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return;
    final away = n.metrics.extentBefore > 80;
    final older =
        n is ScrollUpdateNotification &&
        (n.scrollDelta ?? 0) > 0 &&
        n.metrics.extentAfter < 180;
    if (n is ScrollStartNotification && n.dragDetails != null && _seeking) {
      _navigation++;
      _seeking = false;
    }
    if (away == _away && !older) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final away = _scroll.position.extentBefore > 80;
      if (away != _away) {
        setState(() {
          _away = away;
          if (!away) _newCount = 0;
        });
      }
      if (older &&
          !_seeking &&
          !_olderError &&
          _scroll.position.extentAfter < 180) {
        _loadOlder();
      }
    });
  }

  Future<bool> _loadOlder() async {
    final notifier = ref.read(threadProvider(widget.conversationId).notifier);
    if (!notifier.hasMore || _loadingOlder || notifier.loadingOlder) {
      return false;
    }
    final first = _currentMessages.firstOrNull?.id;
    if (first == null) return false;
    setState(() {
      _loadingOlder = true;
      _olderError = false;
    });
    var advanced = false;
    try {
      await notifier.loadOlder();
      if (!mounted) return false;
      advanced = _currentMessages.firstOrNull?.id != first;
      _olderError = !advanced && notifier.hasMore;
    } catch (_) {
      _olderError = true;
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
    return advanced;
  }

  Future<void> _scrollToMessage(String id, {bool highlight = true}) async {
    final token = ++_navigation;
    _seeking = true;
    final l = LocalizationHelper.of(context);
    bool active() => mounted && token == _navigation;
    try {
      // Keep requests bounded when a quote references a removed message.
      for (
        var page = 0;
        page < 12 && active() && !_currentMessages.any((m) => m.id == id);
        page++
      ) {
        if (!await _loadOlder()) break;
      }
      if (!active()) return;
      final messages = _currentMessages;
      final target = messages.indexWhere((m) => m.id == id);
      if (target >= 0) {
        // Lay out a distant row lazily. Each jump narrows the visible range
        // even with photos and variable-height paragraphs in between.
        double lower = 0;
        double? upper;
        for (var attempt = 0; attempt < 30 && active(); attempt++) {
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted || !active() || !_scroll.hasClients) return;
          final anchor = _messageKeys[id]?.currentContext;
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
              _away = _scroll.position.extentBefore > 80;
              if (highlight) _highlighted = id;
            });
            if (highlight) {
              _highlightTimer?.cancel();
              _highlightTimer = Timer(const Duration(milliseconds: 1500), () {
                if (mounted) setState(() => _highlighted = null);
              });
            }
            return;
          }
          final pos = _scroll.position;
          final first = messages.indexWhere(
            (m) => _messageKeys[m.id]?.currentContext != null,
          );
          final last = messages.lastIndexWhere(
            (m) => _messageKeys[m.id]?.currentContext != null,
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
          _scroll.jumpTo(next.clamp(0.0, pos.maxScrollExtent));
        }
      }
      if (mounted && active()) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(l.threadToolsMissing)));
      }
    } finally {
      if (active()) setState(() => _seeking = false);
    }
  }

  Future<void> _find([MessageFilter filter = MessageFilter.all]) async {
    FocusScope.of(context).unfocus();
    final selection = await context.push<SearchSelection>(
      Uri(
        path: AppUiRoute.search,
        queryParameters: {
          'thread': widget.conversationId,
          'filter': filter.name,
        },
      ).toString(),
    );
    if (selection == null || !mounted) return;
    _selectHit(selection.ids, selection.index);
  }

  void _selectHit(List<String> ids, int index) {
    setState(() => _results = (ids: ids, index: index));
    _scrollToMessage(ids[index]);
  }

  Widget _hitBar(SearchSelection results, AppLocalizations l) {
    final index = results.index;
    final ids = results.ids;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Row(
        children: [
          IconButton(
            onPressed: () => setState(() => _results = null),
            tooltip: l.cancel,
            icon: const Icon(Icons.close),
          ),
          Expanded(
            child: Text(
              '${index + 1} / ${ids.length}',
              textAlign: TextAlign.center,
            ),
          ),
          IconButton(
            onPressed: index + 1 < ids.length
                ? () => _selectHit(ids, index + 1)
                : null,
            tooltip: l.threadToolsPrevious,
            icon: const Icon(Icons.keyboard_arrow_up),
          ),
          IconButton(
            onPressed: index > 0 ? () => _selectHit(ids, index - 1) : null,
            tooltip: l.threadToolsNext,
            icon: const Icon(Icons.keyboard_arrow_down),
          ),
          IconButton(
            onPressed: () => _find(),
            tooltip: l.threadToolsSearch,
            icon: const Icon(Icons.search),
          ),
        ],
      ),
    );
  }

  Widget _withUnreadMarker(
    MessageEntity entity,
    Widget child,
    AppLocalizations l,
  ) {
    if (entity.id != _firstUnread) return child;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Divider(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: .16),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  '${l.threadToolsUnread} · $_unreadCount',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
              Expanded(
                child: Divider(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: .16),
                ),
              ),
            ],
          ),
        ),
        child,
      ],
    );
  }

  List<Widget> _navigationControls(AppLocalizations l) => [
    if (_loadingOlder || _olderError || _seeking)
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
        child: Material(
          shape: const CircleBorder(),
          color: Theme.of(context).colorScheme.surface.withValues(alpha: .72),
          surfaceTintColor: Colors.transparent,
          elevation: 2,
          shadowColor: Colors.black.withValues(alpha: .18),
          child: Badge(
            isLabelVisible: _newCount > 0,
            label: Text(_newCount > 99 ? '99+' : '$_newCount'),
            backgroundColor: Theme.of(context).colorScheme.primary,
            textColor: Theme.of(context).colorScheme.onPrimary,
            child: IconButton(
              tooltip: l.threadToolsBottom,
              icon: const Icon(Icons.keyboard_arrow_down_rounded),
              onPressed: () {
                _navigation++;
                _seeking = false;
                if (_scroll.hasClients) {
                  _scroll.animateTo(
                    0,
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                  );
                }
              },
            ),
          ),
        ),
      ),
  ];
}
