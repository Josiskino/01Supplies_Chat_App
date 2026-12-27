import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/whatsapp/whatsapp_repository.dart';
import '../../../core/whatsapp/whatsapp_stickers.dart';
import '../conversation_detail/photo_draft/photo_markup.dart';
import '../conversation_detail/widgets/sticker_message.dart';

/// A sticker of the conversation, to keep it or to forget it. Returns what
/// was done.
Future<String?> showWhatsAppSticker(
  BuildContext context,
  WhatsAppRepository repository, {
  required String thread,
  required String message,
  required String path,
}) => showModalBottomSheet<String>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (_) => _StickerCard(
    repository: repository,
    thread: thread,
    message: message,
    path: path,
  ),
);

/// The favourite stickers of the agent, under the message field.
class WhatsAppStickerPanel extends StatefulWidget {
  const WhatsAppStickerPanel({
    super.key,
    required this.stickers,
    required this.onPick,
  });

  final WhatsAppStickers stickers;
  final ValueChanged<WhatsAppSticker> onPick;

  @override
  State<WhatsAppStickerPanel> createState() => _StickerPanelState();
}

class _StickerPanelState extends State<WhatsAppStickerPanel> {
  bool _creating = false;
  String? _error;

  /// The favourite whose removal is offered.
  String? _removing;

  @override
  void initState() {
    super.initState();
    unawaited(widget.stickers.load());
  }

  Future<void> _create() async {
    if (_creating) return;
    setState(() => _error = null);
    File? picture;
    String? error;
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null || !mounted) return;
      setState(() => _creating = true);
      picture = await _picture(picked.path);
      error = await widget.stickers.create(picture.path);
    } catch (_) {
      error = 'Impossible de lire cette image.';
    } finally {
      unawaited(picture?.delete().then<void>((_) {}, onError: (_) {}));
      if (mounted) {
        setState(() {
          _creating = false;
          _error = error;
        });
      }
    }
  }

  /// Upright, and no larger than a sticker needs.
  static Future<File> _picture(String path) async {
    final image = await loadDraftImage(path, maxSide: 768);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final folder = await getTemporaryDirectory();
      final file = File(
        '${folder.path}/sticker_${DateTime.now().microsecondsSinceEpoch}.png',
      );
      return await file.writeAsBytes(data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  }

  Future<void> _remove(WhatsAppSticker sticker) async {
    final error = await widget.stickers.remove(sticker);
    if (!mounted) return;
    setState(() {
      _removing = null;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: DesignTokens.getTextColorWithOpacity(context, .6),
    );
    return ListenableBuilder(
      listenable: widget.stickers,
      builder: (context, _) {
        final stickers = widget.stickers;
        final items = stickers.items;
        final note =
            _error ??
            (stickers.failed
                ? 'Connexion interrompue. Réessayez.'
                : stickers.loaded && items.isEmpty
                ? 'Touchez un sticker reçu pour l’ajouter ici, ou créez-en un avec une photo.'
                : null);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (note != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    Expanded(child: Text(note, style: muted)),
                    if (stickers.failed && _error == null)
                      TextButton(
                        onPressed: stickers.load,
                        child: const Text('Réessayer'),
                      ),
                  ],
                ),
              ),
            if (!stickers.loaded && !stickers.failed)
              const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 88,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemCount: items.length + 1,
                itemBuilder: (context, index) => index == 0
                    ? _CreateTile(busy: _creating, onTap: _create)
                    : _tile(items[index - 1]),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _tile(WhatsAppSticker sticker) {
    final path = widget.stickers.file(sticker);
    final removing = _removing == sticker.id;
    return InkWell(
      key: ValueKey(sticker.id),
      borderRadius: BorderRadius.circular(12),
      onTap: removing
          ? () => setState(() => _removing = null)
          : path == null
          ? null
          : () => widget.onPick(sticker),
      onLongPress: () => setState(() => _removing = sticker.id),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: const EdgeInsets.all(6),
            child: Opacity(
              opacity: removing ? .4 : 1,
              child: StickerImage(path: path),
            ),
          ),
          if (removing)
            Center(
              child: IconButton.filled(
                tooltip: 'Retirer des favoris',
                onPressed: () => _remove(sticker),
                icon: const Icon(Icons.delete_outline),
              ),
            ),
        ],
      ),
    );
  }
}

class _CreateTile extends StatelessWidget {
  const _CreateTile({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = DesignTokens.getTextColorWithOpacity(context, .6);
    return Material(
      color: DesignTokens.getSubtleBackground(context, opacity: .06),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : onTap,
        // Large text shrinks rather than leaving the tile.
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (busy)
                  const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Icon(Icons.add_photo_alternate_outlined, color: color),
                const SizedBox(height: 4),
                Text(
                  'Créer un\nsticker',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: color, height: 1.15),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StickerCard extends StatefulWidget {
  const _StickerCard({
    required this.repository,
    required this.thread,
    required this.message,
    required this.path,
  });

  final WhatsAppRepository repository;
  final String thread;
  final String message;
  final String path;

  @override
  State<_StickerCard> createState() => _StickerCardState();
}

class _StickerCardState extends State<_StickerCard> {
  WhatsAppSticker? _favourite;
  bool _busy = false;
  String? _error;

  late final WhatsAppStickers _stickers = widget.repository.stickers;

  @override
  void initState() {
    super.initState();
    _stickers.addListener(_look);
    unawaited(_stickers.restore().then((_) => _look()));
    unawaited(_stickers.load());
  }

  @override
  void dispose() {
    _stickers.removeListener(_look);
    super.dispose();
  }

  Future<void> _look() async {
    final favourite = await _stickers.find(widget.path);
    if (mounted && !_busy) setState(() => _favourite = favourite);
  }

  Future<void> _change() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final favourite = _favourite;
    final error = favourite == null
        ? await _stickers.keep(widget.thread, widget.message)
        : await _stickers.remove(favourite);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(
        favourite == null
            ? 'Sticker ajouté aux favoris.'
            : 'Sticker retiré des favoris.',
      );
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final allowed = widget.repository.allows('send', attachment: true);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: StickerImage(path: widget.path, size: 220)),
            const SizedBox(height: 16),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  error,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (allowed)
              FilledButton.icon(
                onPressed: _busy ? null : _change,
                icon: Icon(
                  _favourite == null
                      ? Icons.star_outline_rounded
                      : Icons.star_rounded,
                ),
                label: Text(
                  _favourite == null
                      ? 'Ajouter aux favoris'
                      : 'Retirer des favoris',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
