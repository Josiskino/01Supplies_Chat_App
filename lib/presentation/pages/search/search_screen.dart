import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_ui_route.dart';
import '../../../core/platform/platform_ui.dart';
import '../../../core/platform/platform_ui_provider.dart';
import '../../../core/providers/messaging/inbox_tools_provider.dart';
import '../../../core/providers/messaging/message_provider.dart';
import '../../../core/providers/messaging/support_provider.dart';
import '../../../core/providers/messaging/thread_marks_provider.dart';
import '../../../core/providers/messaging/thread_snapshot_store.dart';
import '../../../core/utils/chat_link.dart';
import '../../../core/utils/chat_location_message.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../../domain/entity/messaging/message_attachment_entity.dart';
import '../../../domain/entity/messaging/message_entity.dart';
import '../../widgets/section_app_bar_title.dart';
import '../../widgets/search/custom_search_bar.dart';

enum MessageFilter {
  all,
  chats,
  media,
  photos,
  videos,
  documents,
  links,
  voice,
  locations,
  stars;

  String label(AppLocalizations l) => switch (this) {
    all => l.threadToolsAll,
    chats => l.threadToolsChats,
    media => l.threadToolsMedia,
    photos => l.threadToolsPhotos,
    videos => l.threadToolsVideos,
    documents => l.threadToolsDocuments,
    links => l.threadToolsLinks,
    voice => l.threadToolsVoice,
    locations => l.threadToolsLocations,
    stars => l.threadToolsFavorites,
  };

  bool accepts(MessageEntity m, {bool starred = false}) {
    if (m.isDeleted ||
        m.isFailed ||
        m.isPending ||
        m.type == MessageType.system) {
      return false;
    }
    return switch (this) {
      all => true,
      chats => false,
      stars => starred,
      photos =>
        m.type == MessageType.image ||
            m.attachmentDetails.any((a) => a.isImage),
      videos => m.attachmentDetails.any((a) => a.kind == AttachmentKind.video),
      documents =>
        m.type == MessageType.file &&
            (m.attachmentDetails.isEmpty ||
                m.attachmentDetails.any(
                  (a) => a.kind == AttachmentKind.document,
                )),
      voice =>
        m.type == MessageType.audio ||
            m.attachmentDetails.any((a) => a.kind == AttachmentKind.audio),
      locations =>
        ChatLocation.isLocationMessage(m.content) ||
            ChatLink.extract(
              m.content,
            ).any((a) => GoogleMapsLink.matches(a.uri)),
      links => ChatLink.extract(m.content).isNotEmpty,
      media =>
        m.type != MessageType.text ||
            m.hasAttachments ||
            ChatLink.extract(m.content).isNotEmpty,
    };
  }
}

String messagePreview(MessageEntity m, AppLocalizations l) {
  if (ChatLocation.isLocationMessage(m.content)) return l.chatLocationTitle;
  if (m.type == MessageType.audio) return l.threadToolsVoice;
  if (m.content.trim().isNotEmpty) {
    return m.content.trim().replaceAll(RegExp(r'\s+'), ' ');
  }
  return m.attachmentDetails.firstOrNull?.displayName ??
      (m.type == MessageType.image
          ? l.threadToolsPhotos
          : l.threadToolsDocuments);
}

typedef SearchSelection = ({List<String> ids, int index});
typedef _Hit = ({
  String name,
  String thread,
  MessageEntity? message,
  String text,
});

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({
    super.key,
    this.conversationId,
    this.initialFilter = MessageFilter.all,
  });
  final String? conversationId;
  final MessageFilter initialFilter;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late var _filter = widget.initialFilter;
  String _query = '';
  DateTime? _date;
  bool _loading = false;
  bool _error = false;
  final _cached = <String, List<MessageEntity>>{};
  String? _loadedOwner;

  Set<String> _eligible = const {};
  int _cacheGeneration = 0;

  void _syncScope(String? owner, List<ConversationListEntry> entries) {
    // Recheck assignment while the screen is open. The queue may still show
    // a support ticket after its history has been handed to a colleague.
    final allowed = <String>{
      if (owner != null && owner.isNotEmpty)
        for (final e in entries)
          if (e.ticketId == null ? !e.isSupport : e.assigneeId == owner)
            e.conversationId,
    };
    if (owner == _loadedOwner && setEquals(allowed, _eligible)) return;
    if (owner != _loadedOwner) _cached.clear();
    _loadedOwner = owner;
    _eligible = allowed;
    final generation = ++_cacheGeneration;
    _cached.removeWhere((id, _) => !allowed.contains(id));
    final pending = allowed.difference(_cached.keys.toSet());
    _loading = pending.isNotEmpty;
    if (owner == null || !_loading) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _cacheGeneration) {
        _readCache(owner, pending, generation);
      }
    });
  }

  Future<void> _readCache(String owner, Set<String> ids, int generation) async {
    final store = ref.read(threadSnapshotStoreProvider);
    final result = <String, List<MessageEntity>>{};
    for (final id in ids) {
      if (!mounted || generation != _cacheGeneration) return;
      final snapshot = await store.load(owner, id);
      if (snapshot != null && snapshot.validatedAt != null) {
        result[id] = snapshot.messages;
      }
    }
    if (mounted && generation == _cacheGeneration) {
      setState(() {
        _cached.addAll(result);
        _loading = false;
      });
    }
  }

  Future<void> _older() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = false;
    });
    final provider = threadProvider(widget.conversationId!);
    try {
      final notifier = ref.read(provider.notifier);
      final before = ref.read(provider).value;
      await notifier.loadOlder();
      if (!mounted) return;
      final after = ref.read(provider).value;
      _error =
          notifier.hasMore &&
          before is ThreadMessages &&
          after is ThreadMessages &&
          before.messages.firstOrNull?.id == after.messages.firstOrNull?.id;
    } catch (_) {
      _error = true;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDay() async {
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      initialDate: _date ?? DateTime.now(),
      lastDate: DateTime.now(),
    );
    if (date != null && mounted) {
      setState(() {
        if (_filter == MessageFilter.chats) _filter = MessageFilter.all;
        _date = date;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = LocalizationHelper.of(context);
    final id = widget.conversationId;
    final owner = ref.watch(currentUserIdProvider);
    final queue = ref.watch(supportQueueProvider);
    final tools = ref.watch(inboxToolsProvider);
    final entries = (queue.value ?? const <ConversationListEntry>[])
        .where((e) => !tools.isHidden(e))
        .toList();
    if (id == null) _syncScope(owner, entries);
    final hits = <_Hit>[];
    final query = _query.toLowerCase().trim();
    void addMessages(
      String thread,
      String name,
      List<MessageEntity> messages,
      Set<String> stars,
    ) {
      for (final m in messages.reversed) {
        if (!_filter.accepts(m, starred: stars.contains(m.id))) continue;
        if (_date != null && !DateUtils.isSameDay(m.sentAt.toLocal(), _date)) {
          continue;
        }
        if (query.isNotEmpty &&
            ![
              m.content,
              m.authorName,
              ...m.attachmentDetails.map((a) => a.displayName),
            ].join(' ').toLowerCase().contains(query)) {
          continue;
        }
        hits.add((
          name: name,
          thread: thread,
          message: m,
          text: messagePreview(m, l),
        ));
      }
    }

    var more = false;
    if (id != null) {
      final state = ref.watch(threadProvider(id)).value;
      final marks = ref.watch(threadMarksProvider(id));
      if (state is ThreadMessages) {
        addMessages(id, '', state.messages, marks.stars);
        more =
            state.messages.isNotEmpty &&
            ref.read(threadProvider(id).notifier).hasMore;
      }
    } else {
      for (final e in entries) {
        final key = e.conversationId;
        if ((_filter == MessageFilter.all || _filter == MessageFilter.chats) &&
            _date == null &&
            [
              e.title,
              e.preview,
              e.orderNumber ?? '',
              e.peerRoleLabel ?? '',
            ].join(' ').toLowerCase().contains(query)) {
          hits.add((
            name: e.title,
            thread: key,
            message: null,
            text: e.preview,
          ));
        }
        if (_filter == MessageFilter.all && query.isEmpty && _date == null) {
          continue;
        }
        if (_cached[key] case final messages?) {
          addMessages(key, e.title, messages, const {});
        }
      }
      hits.sort((a, b) {
        if (a.message == null && b.message == null) {
          return a.name.compareTo(b.name);
        }
        if (a.message == null) return -1;
        if (b.message == null) return 1;
        return b.message!.sentAt.compareTo(a.message!.sentAt);
      });
    }
    final filters = MessageFilter.values.where(
      (f) =>
          (id != null || f != MessageFilter.stars) &&
          (id == null || f != MessageFilter.chats) &&
          (f != MessageFilter.media ||
              widget.initialFilter == MessageFilter.media),
    );
    final dates = MaterialLocalizations.of(context);
    final title = l.threadToolsSearch;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ref
        .watch(platformUiProvider)
        .shell
        .buildPage(
          title: title,
          titleWidget: SectionAppBarTitle(title: title),
          actions: [
            PlatformAction(
              icon: Icons.calendar_month_outlined,
              sfSymbol: 'calendar',
              label: l.threadToolsDate,
              onPressed: _pickDay,
            ),
          ],
          body: Material(
            color: Colors.transparent,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  CustomSearchBar(
                    hintText: id == null
                        ? l.inboxSearchHint
                        : l.threadToolsFind,
                    onChanged: (q) => setState(() => _query = q),
                  ),
                  SizedBox(
                    height: 58,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        if (_date case final day?)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: InputChip(
                              label: Text(dates.formatCompactDate(day)),
                              onDeleted: () => setState(() => _date = null),
                            ),
                          ),
                        for (final f in filters)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(f.label(l)),
                              labelStyle: theme.textTheme.labelMedium?.copyWith(
                                color: _filter == f
                                    ? colors.primary
                                    : colors.onSurface,
                                fontWeight: _filter == f
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                              shape: const StadiumBorder(),
                              side: BorderSide.none,
                              backgroundColor: colors.onSurface.withValues(
                                alpha: .065,
                              ),
                              selectedColor: colors.primary.withValues(
                                alpha: theme.brightness == Brightness.dark
                                    ? .21
                                    : .12,
                              ),
                              showCheckmark: false,
                              selected: _filter == f,
                              onSelected: (_) => setState(() {
                                _filter = f;
                                if (f == MessageFilter.chats) _date = null;
                              }),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (id == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Text(
                        l.threadToolsRecent,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  if (_loading || (id == null && queue.isLoading))
                    const LinearProgressIndicator(),
                  Expanded(
                    child: hits.isEmpty
                        ? Center(child: Text(l.threadToolsEmpty))
                        : ListView.builder(
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            itemCount: hits.length,
                            itemBuilder: (context, index) {
                              final hit = hits[index];
                              final m = hit.message;
                              return ListTile(
                                leading: Icon(
                                  m == null
                                      ? Icons.forum_outlined
                                      : switch (m.type) {
                                          MessageType.audio => Icons.mic_none,
                                          MessageType.image =>
                                            Icons.photo_outlined,
                                          MessageType.file =>
                                            Icons.description_outlined,
                                          _ => Icons.chat_bubble_outline,
                                        },
                                  size: 21,
                                ),
                                title: Text(
                                  id == null ? hit.name : hit.text,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: id == null
                                    ? Text(
                                        hit.text,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      )
                                    : Text(
                                        dates.formatShortDate(
                                          m!.sentAt.toLocal(),
                                        ),
                                      ),
                                trailing: id == null && m != null
                                    ? Text(
                                        dates.formatShortDate(
                                          m.sentAt.toLocal(),
                                        ),
                                        style: Theme.of(
                                          context,
                                        ).textTheme.labelSmall,
                                      )
                                    : null,
                                onTap: () {
                                  if (id == null) {
                                    context.push(
                                      AppUiRoute.conversationDetailPath(
                                        hit.thread,
                                      ),
                                      extra: {
                                        'contactName': hit.name,
                                        'messageId': m?.id,
                                      },
                                    );
                                  } else {
                                    context.pop<SearchSelection>((
                                      ids: [
                                        for (final h in hits) h.message!.id,
                                      ],
                                      index: index,
                                    ));
                                  }
                                },
                              );
                            },
                          ),
                  ),
                  if (more)
                    TextButton.icon(
                      onPressed: _loading ? null : _older,
                      icon: const Icon(Icons.history),
                      label: Text(
                        _error ? l.threadToolsHistoryError : l.threadToolsOlder,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
  }
}
