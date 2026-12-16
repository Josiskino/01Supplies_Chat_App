import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:supplies_chat_app/core/utils/chat_location_message.dart';

/// Opens a URI in an external application; replaceable in tests.
typedef ChatLocationUriLauncher = Future<bool> Function(Uri uri);

Future<bool> _defaultLauncher(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Launcher used by [openChatLocationInMaps].
@visibleForTesting
ChatLocationUriLauncher chatLocationUriLauncher = _defaultLauncher;

/// Opens [location] in a map application: the platform map first (`geo:` on
/// Android, Apple Maps on iOS/macOS), the Google Maps web link otherwise.
/// Returns false when nothing could be opened.
Future<bool> openChatLocationInMaps(ChatLocation location) async {
  for (final uri in location.mapsLaunchUris(defaultTargetPlatform)) {
    try {
      if (await chatLocationUriLauncher(uri)) return true;
    } catch (_) {
      // No handler for this scheme: try the next one.
    }
  }
  return false;
}

/// WhatsApp-like location card shown inside a chat bubble: a map styled tile
/// with a pin, the "Position" title, the coordinates and the [meta] row
/// (time and ticks).
///
/// The tile is drawn locally (no map tiles, no API key, no network): it only
/// suggests a map, deterministic for a given position.
class ChatLocationCard extends StatelessWidget {
  const ChatLocationCard({
    required this.location,
    required this.title,
    required this.textColor,
    required this.metaColor,
    this.meta,
    this.onTap,
    this.onLongPress,
    this.width = 240,
    super.key,
  });

  final ChatLocation location;

  /// Localised "Position" title.
  final String title;
  final Color textColor;
  final Color metaColor;

  /// Time and status ticks, placed at the bottom right.
  final Widget? meta;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double width;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: onTap != null,
      label: '$title, ${location.coordinatesText}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: ChatLocationMapTile(
                  location: location,
                  dark: isDark,
                  height: 120,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                child: Row(
                  children: [
                    Icon(
                      Icons.location_on_rounded,
                      size: 16,
                      color: textColor.withValues(alpha: 0.85),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (location.normalizedAddress case final address?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 2, 6, 0),
                  child: Text(
                    address,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: textColor, fontSize: 13),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 2, 6, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(
                        location.coordinatesText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: metaColor,
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    if (meta != null) ...[const SizedBox(width: 8), meta!],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Map styled tile with a pin in the middle.
class ChatLocationMapTile extends StatelessWidget {
  const ChatLocationMapTile({
    required this.location,
    required this.dark,
    this.height = 120,
    super.key,
  });

  final ChatLocation location;
  final bool dark;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: ChatLocationTilePainter(
              seed: Object.hash(location.latitudeText, location.longitudeText),
              dark: dark,
            ),
          ),
          // The pin tip sits on the centre of the tile.
          Align(
            alignment: Alignment.center,
            child: Transform.translate(
              offset: const Offset(0, -14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.location_on,
                    size: 36,
                    color: const Color(0xFFE53935),
                    shadows: [
                      Shadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Paints a small street map look: blocks, a park, water and roads, laid out
/// from [seed] so that two positions do not look the same.
class ChatLocationTilePainter extends CustomPainter {
  ChatLocationTilePainter({required this.seed, required this.dark});

  final int seed;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(seed);
    final ground = dark ? const Color(0xFF242F3E) : const Color(0xFFF1EFE9);
    final park = dark ? const Color(0xFF263C3F) : const Color(0xFFCDE8C5);
    final water = dark ? const Color(0xFF17263C) : const Color(0xFFAAD3F0);
    final road = dark ? const Color(0xFF38414E) : Colors.white;
    final mainRoad = dark ? const Color(0xFF746855) : const Color(0xFFFCE7A8);

    canvas.drawRect(Offset.zero & size, Paint()..color = ground);

    // Park and water patches.
    final parkRect = Rect.fromLTWH(
      random.nextDouble() * size.width * 0.6,
      random.nextDouble() * size.height * 0.5,
      size.width * (0.25 + random.nextDouble() * 0.15),
      size.height * (0.3 + random.nextDouble() * 0.2),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(parkRect, const Radius.circular(6)),
      Paint()..color = park,
    );
    final waterPath = Path()
      ..moveTo(0, size.height * (0.75 + random.nextDouble() * 0.1))
      ..quadraticBezierTo(
        size.width * 0.3,
        size.height * (0.65 + random.nextDouble() * 0.1),
        size.width * 0.55,
        size.height,
      )
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(waterPath, Paint()..color = water);

    // Grid of minor streets.
    final minor = Paint()
      ..color = road
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    var x = random.nextDouble() * 30;
    while (x < size.width) {
      final skew = (random.nextDouble() - 0.5) * 20;
      canvas.drawLine(Offset(x, 0), Offset(x + skew, size.height), minor);
      x += 34 + random.nextDouble() * 26;
    }
    var y = random.nextDouble() * 20;
    while (y < size.height) {
      final skew = (random.nextDouble() - 0.5) * 16;
      canvas.drawLine(Offset(0, y), Offset(size.width, y + skew), minor);
      y += 28 + random.nextDouble() * 20;
    }

    // One main road crossing the tile.
    final major = Paint()
      ..color = mainRoad
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final startY = size.height * (0.2 + random.nextDouble() * 0.6);
    final endY = size.height * (0.2 + random.nextDouble() * 0.6);
    canvas.drawPath(
      Path()
        ..moveTo(-4, startY)
        ..quadraticBezierTo(
          size.width / 2,
          size.height * random.nextDouble(),
          size.width + 4,
          endY,
        ),
      major,
    );

    // Accuracy halo under the pin tip.
    final centre = size.center(Offset.zero);
    canvas.drawCircle(
      centre,
      14,
      Paint()..color = const Color(0xFF1E88E5).withValues(alpha: 0.18),
    );
    canvas.drawOval(
      Rect.fromCenter(center: centre, width: 10, height: 4),
      Paint()..color = Colors.black.withValues(alpha: 0.25),
    );
  }

  @override
  bool shouldRepaint(ChatLocationTilePainter oldDelegate) =>
      oldDelegate.seed != seed || oldDelegate.dark != dark;
}

/// Localised texts of [showChatLocationDetailsSheet].
@immutable
class ChatLocationDetailsStrings {
  const ChatLocationDetailsStrings({
    required this.title,
    required this.latitude,
    required this.longitude,
    required this.copy,
    required this.copied,
    required this.copyCoordinates,
    required this.openInMaps,
    required this.openFailed,
    this.moreActions,
  });

  final String title;
  final String latitude;
  final String longitude;

  /// Tooltip of the copy buttons.
  final String copy;

  /// Feedback once a value is copied.
  final String copied;
  final String copyCoordinates;
  final String openInMaps;
  final String openFailed;

  /// Label of the entry leading back to the message actions; null hides it.
  final String? moreActions;
}

/// Bottom sheet with the latitude and longitude of [location], each one
/// copyable, plus "copy both" and "open in Maps" actions.
///
/// [onMoreActions], when given with [ChatLocationDetailsStrings.moreActions],
/// closes the sheet and opens the regular message actions (reply, react...).
Future<void> showChatLocationDetailsSheet(
  BuildContext context, {
  required ChatLocation location,
  required ChatLocationDetailsStrings strings,
  VoidCallback? onMoreActions,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    // Sized to its content (scrollable) rather than capped at 9/16 of the
    // screen, which would hide the actions on a small phone.
    isScrollControlled: true,
    builder: (sheetContext) => ChatLocationDetailsSheet(
      location: location,
      strings: strings,
      onMoreActions: onMoreActions == null
          ? null
          : () {
              Navigator.of(sheetContext).maybePop();
              onMoreActions();
            },
    ),
  );
}

/// Content of [showChatLocationDetailsSheet].
class ChatLocationDetailsSheet extends StatefulWidget {
  const ChatLocationDetailsSheet({
    required this.location,
    required this.strings,
    this.onMoreActions,
    super.key,
  });

  final ChatLocation location;
  final ChatLocationDetailsStrings strings;
  final VoidCallback? onMoreActions;

  @override
  State<ChatLocationDetailsSheet> createState() =>
      _ChatLocationDetailsSheetState();
}

class _ChatLocationDetailsSheetState extends State<ChatLocationDetailsSheet> {
  /// Which value was just copied ('lat', 'lng' or 'both'), for the feedback.
  String? _copied;
  Timer? _resetCopied;
  bool _openFailed = false;

  @override
  void dispose() {
    _resetCopied?.cancel();
    super.dispose();
  }

  Future<void> _copy(String key, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    setState(() => _copied = key);
    _resetCopied?.cancel();
    _resetCopied = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = null);
    });
  }

  Future<void> _open() async {
    final ok = await openChatLocationInMaps(widget.location);
    if (!mounted) return;
    setState(() => _openFailed = !ok);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = widget.strings;
    final location = widget.location;

    Widget valueRow(String key, String label, String value) {
      final copied = _copied == key;
      return ListTile(
        key: ValueKey('chat-location-$key'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        title: Text(label, style: theme.textTheme.bodySmall),
        subtitle: SelectableText(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        trailing: IconButton(
          tooltip: copied ? s.copied : s.copy,
          icon: Icon(
            copied ? Icons.check_rounded : Icons.copy_rounded,
            color: copied ? Colors.green : null,
          ),
          onPressed: () => _copy(key, value),
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              s.title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ChatLocationMapTile(
                location: location,
                dark: theme.brightness == Brightness.dark,
                height: 140,
              ),
            ),
          ),
          if (location.normalizedAddress case final address?)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Text(address, style: theme.textTheme.bodyMedium),
            ),
          const SizedBox(height: 8),
          valueRow('lat', s.latitude, location.latitudeText),
          valueRow('lng', s.longitude, location.longitudeText),
          ListTile(
            key: const ValueKey('chat-location-copy-both'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            leading: Icon(
              _copied == 'both' ? Icons.check_rounded : Icons.copy_all_rounded,
              color: _copied == 'both' ? Colors.green : null,
            ),
            title: Text(_copied == 'both' ? s.copied : s.copyCoordinates),
            subtitle: Text(location.coordinatesText),
            onTap: () => _copy('both', location.coordinatesText),
          ),
          ListTile(
            key: const ValueKey('chat-location-open'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            leading: Icon(Icons.map_outlined, color: theme.colorScheme.primary),
            title: Text(s.openInMaps),
            subtitle: _openFailed
                ? Text(
                    s.openFailed,
                    style: TextStyle(color: theme.colorScheme.error),
                  )
                : null,
            onTap: _open,
          ),
          if (widget.onMoreActions != null && s.moreActions != null)
            ListTile(
              key: const ValueKey('chat-location-more'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: const Icon(Icons.more_horiz_rounded),
              title: Text(s.moreActions!),
              onTap: widget.onMoreActions,
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
