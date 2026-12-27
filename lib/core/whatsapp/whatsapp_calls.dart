import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'whatsapp_repository.dart';
import 'whatsapp_store.dart';

/// The finished WhatsApp calls of the signed-in agent, for the Calls tab and
/// its badge. Empty without access to WhatsApp.
final whatsAppCallsProvider =
    NotifierProvider.autoDispose<WhatsAppCalls, List<WhatsAppRow>>(
      WhatsAppCalls.new,
    );

class WhatsAppCalls extends Notifier<List<WhatsAppRow>> {
  @override
  List<WhatsAppRow> build() {
    final repository = ref.watch(whatsAppRepositoryProvider);
    if (repository == null) return const [];
    void changed() {
      if (!identical(state, repository.calls)) state = repository.calls;
    }

    repository.addListener(changed);
    ref.onDispose(() => repository.removeListener(changed));
    return repository.calls;
  }

  @override
  bool updateShouldNotify(List<WhatsAppRow> previous, List<WhatsAppRow> next) =>
      !identical(previous, next);
}
