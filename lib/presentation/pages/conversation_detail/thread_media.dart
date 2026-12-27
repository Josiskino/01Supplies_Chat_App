import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:iconsax/iconsax.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/constants/app_ui_route.dart';
import '../../../core/platform/platform_ui_provider.dart';
import '../../../core/utils/chat_date_formatter.dart';
import '../../../core/utils/chat_link.dart';
import '../../../core/utils/chat_location_message.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../domain/entity/messaging/message_attachment_entity.dart';
import '../../../domain/entity/messaging/message_entity.dart';
import '../../shared/thread_history.dart';
import '../../widgets/app_network_image.dart';
import '../../widgets/photo/image_source.dart';
import '../search/search_screen.dart';
import 'widgets/attachment_menu.dart';

enum ThreadMediaKind { photo, video, document, link }

/// One shared item of a thread: a picture, a video, a file or a link.
class ThreadMediaItem {
  const ThreadMediaItem({
    required this.message,
    required this.kind,
    required this.label,
    this.url,
  });

  final MessageEntity message;
  final ThreadMediaKind kind;

  /// File name, or the link itself.
  final String label;

  /// Picture or video address; the link for a link.
  final String? url;

  bool get isVisual =>
      kind == ThreadMediaKind.photo || kind == ThreadMediaKind.video;
}

/// What a thread has shared, newest first.
List<ThreadMediaItem> collectThreadMedia(List<MessageEntity> messages) {
  final items = <ThreadMediaItem>[];
  for (final m in messages.reversed) {
    if (!MessageFilter.media.accepts(m)) continue;
    final details = m.attachmentDetails;
    if (details.isEmpty && m.type == MessageType.image) {
      for (final url in m.attachments) {
        items.add(
          ThreadMediaItem(
            message: m,
            kind: ThreadMediaKind.photo,
            label: '',
            url: url,
          ),
        );
      }
    }
    for (final a in details) {
      if (a.unavailable) continue;
      final kind = switch (a.kind) {
        AttachmentKind.image => ThreadMediaKind.photo,
        AttachmentKind.video => ThreadMediaKind.video,
        AttachmentKind.document => ThreadMediaKind.document,
        AttachmentKind.audio => null,
      };
      if (kind == null) continue;
      items.add(
        ThreadMediaItem(
          message: m,
          kind: kind,
          label: a.displayName,
          url: a.url,
        ),
      );
    }
    if (m.type == MessageType.file && details.isEmpty) {
      items.add(
        ThreadMediaItem(
          message: m,
          kind: ThreadMediaKind.document,
          label: m.content.trim(),
        ),
      );
    }
    // A shared position is a map link, not a link someone chose to share.
    if (ChatLocation.isLocationMessage(m.content)) continue;
    for (final link in ChatLink.extract(m.content)) {
      items.add(
        ThreadMediaItem(
          message: m,
          kind: ThreadMediaKind.link,
          label: link.label,
          url: link.uri.toString(),
        ),
      );
    }
  }
  return items;
}

/// Opens the photo viewer on [item], among the other photos of [items].
void openThreadPhoto(
  BuildContext context,
  List<ThreadMediaItem> items,
  ThreadMediaItem item,
) {
  final photos = [
    for (final i in items)
      if (i.kind == ThreadMediaKind.photo && i.url != null) i.url!,
  ];
  final index = photos.indexOf(item.url ?? '');
  context.push(
    AppUiRoute.imageViewer,
    extra: {
      'images': photos,
      'initialIndex': index < 0 ? 0 : index,
      'downloadable': true,
    },
  );
}

class ThreadMediaArgs {
  const ThreadMediaArgs({required this.conversationId});
  final String conversationId;
}

enum _Filter { media, photos, videos, documents, links }

/// Every photo, video, document and link of a thread, grouped by period.
///
/// A photo opens in the viewer; any other item closes the screen with the id
/// of its message, for the thread to scroll to it.
class ThreadMediaScreen extends ConsumerStatefulWidget {
  const ThreadMediaScreen({super.key, required this.args});

  final ThreadMediaArgs args;

  @override
  ConsumerState<ThreadMediaScreen> createState() => _ThreadMediaScreenState();
}

class _ThreadMediaScreenState extends ConsumerState<ThreadMediaScreen> {
  var _filter = _Filter.media;
  bool _loadingOlder = false;

  String get _id => widget.args.conversationId;

  bool _accepts(ThreadMediaItem item) => switch (_filter) {
    _Filter.media => item.isVisual,
    _Filter.photos => item.kind == ThreadMediaKind.photo,
    _Filter.videos => item.kind == ThreadMediaKind.video,
    _Filter.documents => item.kind == ThreadMediaKind.document,
    _Filter.links => item.kind == ThreadMediaKind.link,
  };

  String _label(_Filter filter) {
    final l = LocalizationHelper.of(context);
    return switch (filter) {
      _Filter.media => l.mediaFilterAll,
      _Filter.photos => l.threadToolsPhotos,
      _Filter.videos => l.threadToolsVideos,
      _Filter.documents => l.mediaFilterDocs,
      _Filter.links => l.threadToolsLinks,
    };
  }

  /// Period heading of a date, from the most recent.
  String _period(DateTime date, DateTime now) {
    final l = LocalizationHelper.of(context);
    final days = DateUtils.dateOnly(now).difference(DateUtils.dateOnly(date));
    if (days.inDays < 7) return l.mediaRecent;
    if (days.inDays < 14) return l.mediaLastWeek;
    if (date.year == now.year && date.month == now.month) {
      return l.mediaThisMonth;
    }
    final month = MaterialLocalizations.of(context).formatMonthYear(date);
    return month.isEmpty ? month : month[0].toUpperCase() + month.substring(1);
  }

  Future<void> _older() async {
    setState(() => _loadingOlder = true);
    try {
      await readOlderMessages(ref, _id);
    } catch (_) {
      // The button stays, for another try.
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final messages =
        ref.watch(threadHistoryProvider(_id)) ?? const <MessageEntity>[];
    final all = collectThreadMedia(messages);
    final shown = all.where(_accepts).toList();
    final more = messages.isNotEmpty && hasOlderMessages(ref, _id);
    final now = DateTime.now();
    final sections = <String, List<ThreadMediaItem>>{};
    for (final item in shown) {
      sections
          .putIfAbsent(_period(item.message.sentAt.toLocal(), now), () => [])
          .add(item);
    }
    final muted = DesignTokens.getTextColorWithOpacity(context, 0.55);
    final grid =
        _filter == _Filter.media ||
        _filter == _Filter.photos ||
        _filter == _Filter.videos;
    return ref
        .watch(platformUiProvider)
        .shell
        .buildPage(
          title: l.mediaTitle,
          body: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 60,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    children: [
                      for (final f in _Filter.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _Chip(
                            label: _label(f),
                            selected: f == _filter,
                            onTap: () => setState(() => _filter = f),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (shown.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        l.mediaEmpty,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: muted,
                        ),
                      ),
                    ),
                  ),
                ),
              for (final section in sections.entries) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Text(
                      section.key.toUpperCase(),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: muted,
                        fontWeight: FontWeight.w600,
                        letterSpacing: .6,
                      ),
                    ),
                  ),
                ),
                if (grid)
                  SliverGrid.count(
                    crossAxisCount: 3,
                    mainAxisSpacing: 2,
                    crossAxisSpacing: 2,
                    children: [
                      for (final item in section.value)
                        ThreadMediaTile(
                          item: item,
                          onTap: () => item.kind == ThreadMediaKind.photo
                              ? openThreadPhoto(context, all, item)
                              : context.pop(item.message.id),
                        ),
                    ],
                  )
                else
                  SliverList.list(
                    children: [
                      for (final item in section.value)
                        _FileTile(
                          item: item,
                          onTap: () => context.pop(item.message.id),
                        ),
                    ],
                  ),
              ],
              if (more)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: _loadingOlder
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : TextButton(
                              onPressed: _older,
                              child: Text(l.mediaLoadOlder),
                            ),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        );
  }
}

/// A square thumbnail: the picture itself, or a dark tile with a play mark.
class ThreadMediaTile extends StatelessWidget {
  const ThreadMediaTile({super.key, required this.item, required this.onTap});

  final ThreadMediaItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final placeholder = DesignTokens.getSubtleBackground(context, opacity: .08);
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (item.kind == ThreadMediaKind.photo)
            ColoredBox(
              color: placeholder,
              // A WhatsApp picture is a file of the device.
              child: item.url?.startsWith('/') == true
                  ? Image(
                      image: ResizeImage.resizeIfNeeded(
                        360,
                        null,
                        imageProviderFor(item.url!),
                      ),
                      fit: BoxFit.cover,
                      errorBuilder: (context, _, _) => Icon(
                        Icons.image_outlined,
                        size: 22,
                        color: DesignTokens.getTextColorWithOpacity(
                          context,
                          0.45,
                        ),
                      ),
                    )
                  : AppNetworkImage(
                      url: item.url,
                      durable: true,
                      fit: BoxFit.cover,
                      cacheWidth: 360,
                      errorIconSize: 22,
                    ),
            )
          else
            const ColoredBox(color: Color(0xFF2B2B2B)),
          if (item.kind == ThreadMediaKind.video)
            const Center(
              child: Icon(
                Icons.play_circle_fill_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
        ],
      ),
    );
  }
}

class _FileTile extends StatelessWidget {
  const _FileTile({required this.item, required this.onTap});

  final ThreadMediaItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = DesignTokens.getTextColorWithOpacity(context, 0.55);
    final link = item.kind == ThreadMediaKind.link;
    final color = link ? AttachmentColors.contact : AttachmentColors.document;
    final at = item.message.sentAt.toLocal();
    final host = link ? Uri.tryParse(item.url ?? '')?.host : null;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: color.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          link ? Iconsax.link_2 : Iconsax.document_text,
          color: color,
          size: 22,
        ),
      ),
      title: Text(
        host == null || host.isEmpty ? item.label : host,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w500,
          color: theme.colorScheme.onSurface,
        ),
      ),
      subtitle: Text(
        link
            ? item.label
            : '${ChatDateFormatter.dayLabel(at)}, '
                  '${ChatDateFormatter.timeLabel(at)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(color: muted),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: selected
          ? colors.primary.withValues(alpha: .1)
          : Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected
              ? Colors.transparent
              : colors.onSurface.withValues(alpha: .16),
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: selected ? colors.primary : colors.onSurface,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
