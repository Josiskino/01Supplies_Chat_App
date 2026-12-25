import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'whatsapp_repository.dart';

/// Changes each time the WhatsApp data does: a reader that watches it, then
/// reads the repository, is always up to date.
final whatsAppChangesProvider =
    NotifierProvider.autoDispose<WhatsAppChanges, int>(WhatsAppChanges.new);

class WhatsAppChanges extends Notifier<int> {
  @override
  int build() {
    final repository = ref.watch(whatsAppRepositoryProvider);
    void changed() => state++;
    repository?.addListener(changed);
    ref.onDispose(() => repository?.removeListener(changed));
    return 0;
  }
}
