import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../config/theme/apple_type.dart';
import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/services/chat_link_preview_service.dart';
import '../../../../core/services/link_preview_store.dart';
import '../../../../core/utils/chat_link.dart';

@visibleForTesting
ChatLinkPreviewService chatLinkPreviewService = ChatLinkPreviewService(
  store: LinkPreviewStore(),
);

@visibleForTesting
Future<bool> Function(Uri) chatLinkLauncher = (uri) async {
  if (GoogleMapsLink.matches(uri)) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      const channel = MethodChannel('com.zeroonesupplies.chat/maps');
      try {
        final opened = await channel.invokeMethod<bool>(
          'openGoogleMaps',
          uri.toString(),
        );
        if (opened == true) return true;
      } on PlatformException {
        // Continue with the platform's URL handler.
      } on MissingPluginException {
        // The platform channel is not registered on older hosts.
      }
    }
    try {
      if (await launchUrl(
        uri,
        mode: LaunchMode.externalNonBrowserApplication,
      )) {
        return true;
      }
    } on Exception {
      // The platform may not support requesting an app specifically.
    }
  }
  return launchUrl(uri, mode: LaunchMode.externalApplication);
};

Future<void> openChatLink(BuildContext context, Uri uri) async {
  try {
    if (await chatLinkLauncher(uri)) return;
  } on Exception {
    // Use the same feedback for an unavailable application and a failed launch.
  }
  if (!context.mounted) return;
  final l10n = AppLocalizations.of(context);
  if (l10n == null) return;
  ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(l10n.chatLinkOpenFailed)));
}

/// A new URL gets a new state, so a slow response cannot replace a newer draft.
class ChatLinkPreview extends StatefulWidget {
  ChatLinkPreview({required this.uri, this.compact = false})
    : super(key: ValueKey((uri, compact)));

  final Uri uri;
  final bool compact;

  @override
  State<ChatLinkPreview> createState() => _ChatLinkPreviewState();
}

class _ChatLinkPreviewState extends State<ChatLinkPreview> {
  Timer? _debounce;
  ChatPreviewData? _data;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    final cached = chatLinkPreviewService.peek(widget.uri);
    if (cached.isCached) {
      _data = cached.data;
      return;
    }
    if (widget.compact) {
      _debounce = Timer(const Duration(milliseconds: 350), () {
        setState(() => _loading = true);
        _load();
      });
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final data = await chatLinkPreviewService.load(widget.uri);
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null && !_loading) return const SizedBox.shrink();

    final colors = Theme.of(context).colorScheme;
    final compact = widget.compact;
    final isMap = data?.isMap ?? GoogleMapsLink.matches(widget.uri);
    final title =
        data?.title ??
        (isMap ? AppLocalizations.of(context)?.chatGoogleMaps : null);
    final point = data?.point;
    final subtitle = point != null
        ? '${point.$1}, ${point.$2}'
        : data?.description;
    final hasImage = data?.image != null;
    final logo = data?.isLogo ?? false;
    final details = Padding(
      padding: isMap
          ? const EdgeInsets.symmetric(horizontal: 6, vertical: 5)
          : const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null)
            Text(
              title,
              maxLines: compact || isMap ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: AppleType.subheadline.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
          if (subtitle != null && (!compact || isMap || title == null))
            Text(
              subtitle,
              maxLines: compact || isMap ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: AppleType.footnote.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          if (!isMap || title == null || subtitle == null)
            Row(
              children: [
                Icon(
                  isMap ? Icons.location_on_outlined : Icons.link,
                  size: 15,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    widget.uri.host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppleType.caption1.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );

    return Padding(
      padding: compact
          ? const EdgeInsets.fromLTRB(4, 6, 4, 0)
          : EdgeInsets.zero,
      child: Material(
        color: compact ? colors.surfaceContainerLow : colors.surface,
        borderRadius: BorderRadius.circular(compact ? 12 : 16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openChatLink(context, data?.mapUri ?? widget.uri),
          child: compact || logo
              ? Row(
                  children: [
                    if (_loading)
                      const SizedBox.square(
                        dimension: 54,
                        child: Center(
                          child: SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    else if (hasImage && logo)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: SizedBox.square(
                          dimension: compact ? 42 : 56,
                          child: _image(data!),
                        ),
                      )
                    else if (hasImage)
                      SizedBox(
                        width: isMap ? 84 : 72,
                        height: isMap ? 52 : 72,
                        child: _image(data!),
                      ),
                    Expanded(child: details),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasImage)
                      if (isMap)
                        LayoutBuilder(
                          builder: (context, constraints) => SizedBox(
                            width: constraints.maxWidth,
                            height: (constraints.maxWidth / 2.45).clamp(
                              84.0,
                              136.0,
                            ),
                            child: _image(data!),
                          ),
                        )
                      else
                        AspectRatio(aspectRatio: 1.91, child: _image(data!)),
                    details,
                  ],
                ),
        ),
      ),
    );
  }

  Widget _image(ChatPreviewData data) {
    final markerSize = widget.compact ? 18.0 : 28.0;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.memory(
          data.image!,
          cacheWidth: widget.compact || data.isLogo ? 192 : 768,
          fit: data.isLogo ? BoxFit.contain : BoxFit.cover,
          errorBuilder: (_, _, _) =>
              Icon(data.isMap ? Icons.map_outlined : Icons.link),
        ),
        if (data.isMap && data.point != null)
          Center(
            child: Transform.translate(
              offset: Offset(0, -markerSize / 2),
              child: Icon(
                Icons.location_on,
                color: Colors.red.shade700,
                size: markerSize,
                shadows: const [Shadow(color: Colors.white, blurRadius: 4)],
              ),
            ),
          ),
      ],
    );
  }
}
