import "dart:async";
import "package:flutter_riverpod/flutter_riverpod.dart";

final whatsappUpdatesProvider = Provider((ref) {
  final updates = WhatsAppUpdates();
  ref.onDispose(() => unawaited(updates.changes.close()));
  return updates;
});

class WhatsAppUpdates {
  final changes = StreamController<String>.broadcast();
  final visible = <Object, String>{};
  bool showing(String id) => visible.containsValue(id);
}
