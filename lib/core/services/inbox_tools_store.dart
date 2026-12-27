import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Device-local inbox preferences. The background push isolate also reads
/// this store, independently of the UI's Riverpod container.
class InboxToolsStore {
  const InboxToolsStore();

  String _key(String owner) => 'chat_inbox_tools_v1_$owner';

  Future<Map<String, dynamic>> read(String owner, {bool reload = false}) async {
    final prefs = await SharedPreferences.getInstance();
    if (reload) await prefs.reload();
    final raw = prefs.getString(_key(owner));
    if (raw == null) return {};
    try {
      final value = jsonDecode(raw);
      return value is Map<String, dynamic> ? value : {};
    } on FormatException {
      return {};
    }
  }

  Future<bool> write(String owner, Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.setString(_key(owner), jsonEncode(data));
  }

  Future<bool> isMuted(String owner, String? id) async {
    if (id == null || id.isEmpty) return false;
    final muted = (await read(owner, reload: true))['muted'];
    return muted is List && muted.contains(id);
  }
}
