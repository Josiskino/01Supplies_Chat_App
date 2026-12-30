/// Who answers the customer now.
enum WhatsAppHolderKind {
  assistant,
  waiting,
  me,
  agent,
  member,
  nobody,
  closed,
}

/// The state of a conversation, as Wattisend tells it: the same for the web
/// and for every phone. Nothing is guessed here.
class WhatsAppHolder {
  const WhatsAppHolder(
    this.kind, {
    this.name,
    this.canTakeOver = false,
    this.canResume = false,
  });

  /// [data] is a conversation of the list or the header of a thread.
  factory WhatsAppHolder.of(Map<String, dynamic>? data) {
    final holder = data?['holder'];
    final mine = data?['mine'] == true;
    final kind = mine
        ? WhatsAppHolderKind.me
        : WhatsAppHolderKind.values
                  .where((k) => holder is Map && k.name == holder['kind'])
                  .firstOrNull ??
              switch (data?['state']) {
                'bot' => WhatsAppHolderKind.assistant,
                'human' => WhatsAppHolderKind.nobody,
                'closed' => WhatsAppHolderKind.closed,
                _ => WhatsAppHolderKind.waiting,
              };
    final name = holder is Map ? holder['name'] : null;
    // What was stored by an earlier version does not say what is allowed.
    final writable = data?['can_reply'] == true;
    return WhatsAppHolder(
      kind,
      name: name is String && name.trim().isNotEmpty ? name.trim() : null,
      canTakeOver: data?['can_take_over'] as bool? ?? (writable && !mine),
      canResume: data?['can_resume'] as bool? ?? (writable && mine),
    );
  }

  /// The assistant left this customer to the team and nobody took the
  /// conversation. Only when Wattisend says so.
  static bool isWaiting(Map<String, dynamic> data) {
    final holder = data['holder'];
    return data['mine'] != true &&
        (holder is Map
            ? holder['kind'] == WhatsAppHolderKind.waiting.name
            : data['state'] == 'waiting_human');
  }

  final WhatsAppHolderKind kind;
  final String? name;
  final bool canTakeOver;
  final bool canResume;

  /// Somebody else has it: taking over takes their place.
  bool get isTaken =>
      kind == WhatsAppHolderKind.agent || kind == WhatsAppHolderKind.member;

  String get _who => name ?? 'Un collègue';

  /// A few words, under the name of the customer and in the list.
  String get label => switch (kind) {
    WhatsAppHolderKind.assistant => 'L’IA répond',
    WhatsAppHolderKind.waiting => 'Attend l’équipe',
    WhatsAppHolderKind.me => 'Vous avez la main',
    WhatsAppHolderKind.agent || WhatsAppHolderKind.member => '$_who a la main',
    WhatsAppHolderKind.nobody => 'Personne n’a la main',
    WhatsAppHolderKind.closed => 'Clôturée',
  };

  /// What it means for the customer, above the buttons.
  String get sentence => switch (kind) {
    WhatsAppHolderKind.assistant => 'L’IA répond à ce client.',
    WhatsAppHolderKind.waiting =>
      'L’IA ne répond plus : ce client attend l’équipe.',
    WhatsAppHolderKind.me => 'Vous avez la main : l’IA ne répond pas.',
    WhatsAppHolderKind.agent => '$_who a la main dans 01 Chat.',
    WhatsAppHolderKind.member => '$_who a la main sur Wattisend.',
    WhatsAppHolderKind.nobody => 'Personne n’a la main, et l’IA ne répond pas.',
    WhatsAppHolderKind.closed => 'Conversation clôturée.',
  };

  String get takeOver => switch (kind) {
    WhatsAppHolderKind.waiting => 'Répondre',
    WhatsAppHolderKind.agent ||
    WhatsAppHolderKind.member => 'Prendre la relève',
    WhatsAppHolderKind.closed => 'Rouvrir',
    _ => 'Prendre la main',
  };
}
