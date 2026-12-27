import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../services/wattisend_session.dart';
import '../utils/api_types.dart';
import 'whatsapp_store.dart';

/// A sticker the agent kept to send it again.
class WhatsAppSticker {
  const WhatsAppSticker(this.id, this.hashes);

  static WhatsAppSticker? parse(Object? json) => switch (json) {
    {'id': final String id, 'hashes': final List<dynamic> hashes} =>
      WhatsAppSticker(id, hashes.whereType<String>().toSet()),
    _ => null,
  };

  /// Names the file to send in Wattisend.
  final String id;

  /// SHA-256 of the files that are this sticker, to recognise a received one.
  final Set<String> hashes;

  ConnectJson toJson() => {'id': id, 'hashes': hashes.toList()};
}

/// The favourites of the signed-in agent. Wattisend keeps them, so that they
/// follow the agent; the device has a copy that shows at once.
class WhatsAppStickers extends ChangeNotifier {
  WhatsAppStickers({
    required this.owner,
    required WhatsAppStore store,
    required WattisendSession? Function() session,
  }) : _store = store,
       _session = session;

  final String owner;
  final WhatsAppStore _store;
  final WattisendSession? Function() _session;

  List<WhatsAppSticker> items = const [];

  /// The list came from the server or the device at least once.
  bool loaded = false;

  /// The last reading failed.
  bool failed = false;

  final _files = <String, String>{};
  String? _folder;
  bool _disposed = false;

  /// How many times the agent changed the list.
  int _changes = 0;

  /// Changes when the account lost its access: late answers are dropped.
  Object _access = Object();

  /// Where the sticker is on the device, once it is there.
  String? file(WhatsAppSticker sticker) => _files[sticker.id];

  /// The favourite that is the picture at [path].
  Future<WhatsAppSticker?> find(String path) async {
    try {
      final hash = sha256.convert(await File(path).readAsBytes()).toString();
      return items.where((item) => item.hashes.contains(hash)).firstOrNull;
    } on FileSystemException {
      return null;
    }
  }

  void forget() {
    _access = Object();
    items = const [];
    _files.clear();
    _folder = null;
    _restoring = null;
    loaded = failed = false;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void>? _loading;
  Future<void> load() =>
      _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> _load() async {
    final access = _access;
    bool gone() => _disposed || !identical(access, _access);
    await restore();
    if (gone()) return;
    final changes = _changes;
    final result = await _session()?.stickers();
    if (gone()) return;
    final rows = result?.data?['items'];
    failed = rows is! List;
    // A list read before the agent changed it is already out of date.
    if (rows is List && changes == _changes) {
      loaded = true;
      items = [for (final row in rows) ?WhatsAppSticker.parse(row)];
      unawaited(_save());
    }
    _notify();
    await _fetch(gone);
  }

  Future<void>? _restoring;

  /// Reads what the device has, without waiting for the network.
  Future<void> restore() => _restoring ??= _restore();

  Future<void> _restore() async {
    final access = _access;
    bool gone() => _disposed || !identical(access, _access);
    final folder = await _store.folder(owner, 'stickers');
    if (gone() || folder == null) return;
    _folder = folder;
    try {
      final rows = jsonDecode(await File('$folder/index.json').readAsString());
      final known = [
        for (final row in rows as List) ?WhatsAppSticker.parse(row),
      ];
      final files = <String, String>{
        for (final item in known)
          if (await File('$folder/${item.id}.webp').exists())
            item.id: '$folder/${item.id}.webp',
      };
      if (gone()) return;
      _files.addAll(files);
      items = known;
      loaded = true;
      _notify();
    } catch (_) {
      // Nothing stored yet, or cut short: the server has the list.
    }
  }

  Future<void> _saving = Future.value();
  Future<void> _save() => _saving = _saving.then((_) => _write());

  Future<void> _write() async {
    final folder = _folder;
    if (folder == null) return;
    try {
      final partial = File('$folder/index.json.part');
      await partial.writeAsString(jsonEncode(items));
      await partial.rename('$folder/index.json');
      if (folder != _folder) await WhatsAppStore.discard('$folder/index.json');
    } on FileSystemException {
      // Read again from the server next time.
    }
  }

  /// A few at a time: a full shelf must not saturate a slow network.
  Future<void> _fetch(bool Function() gone) async {
    final folder = _folder;
    if (folder == null) return;
    final waiting = [
      for (final item in items)
        if (!_files.containsKey(item.id)) item.id,
    ];
    Future<void> worker() async {
      while (waiting.isNotEmpty && !gone()) {
        final id = waiting.removeAt(0);
        final target = '$folder/$id.webp';
        try {
          final done =
              await _session()?.downloadSticker(id, '$target.part') ?? false;
          if (!done || gone()) {
            await WhatsAppStore.discard('$target.part');
            continue;
          }
          await File('$target.part').rename(target);
          if (gone()) {
            await WhatsAppStore.discard(target);
            continue;
          }
          _files[id] = target;
          _notify();
        } on FileSystemException {
          // Asked again when the stickers are next opened.
        }
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) worker()]);
  }

  /// Keeps the sticker of a message. Returns why it could not, or null.
  Future<String?> keep(String thread, String message) =>
      _add(_session()?.keepSticker(thread, message));

  /// Makes a sticker from the picture at [path].
  Future<String?> create(String path) => _add(_session()?.createSticker(path));

  Future<String?> _add(Future<ApiResult<ConnectJson>>? answer) async {
    final access = _access;
    bool gone() => _disposed || !identical(access, _access);
    final result = await answer;
    if (gone()) return null;
    final sticker = WhatsAppSticker.parse(result?.data);
    if (sticker == null) return _refusal(result);
    _changes++;
    items = [
      sticker,
      for (final item in items)
        if (item.id != sticker.id) item,
    ];
    _notify();
    unawaited(_save());
    unawaited(_fetch(gone));
    return null;
  }

  Future<String?> remove(WhatsAppSticker sticker) async {
    final access = _access;
    final result = await _session()?.removeSticker(sticker.id);
    if (_disposed || !identical(access, _access)) return null;
    if (result is! ApiSuccess<ConnectJson>) return _refusal(result);
    _changes++;
    items = [
      for (final item in items)
        if (item.id != sticker.id) item,
    ];
    final path = _files.remove(sticker.id);
    _notify();
    unawaited(_save());
    if (path != null) {
      unawaited(File(path).delete().then<void>((_) {}, onError: (_) {}));
    }
    return null;
  }

  static String _refusal(ApiResult<ConnectJson>? result) {
    final error = result is ApiError<ConnectJson> ? result : null;
    final reasons = error?.rawData?['errors'];
    if (reasons is Map && reasons['code'] == 'STICKER_LIMIT_REACHED') {
      return 'Vous avez déjà 200 stickers favoris. Retirez-en un d’abord.';
    }
    return switch (error?.statusCode) {
      403 => 'Vous n’avez pas le droit d’envoyer des stickers.',
      404 => 'Ce sticker n’est plus disponible.',
      413 || 422 => 'WhatsApp n’accepte pas ce sticker.',
      _ => 'Connexion interrompue. Réessayez.',
    };
  }
}
