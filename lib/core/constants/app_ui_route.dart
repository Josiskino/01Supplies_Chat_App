/// Chemins des routes GoRouter.
///
/// Source unique de vérité : aucune chaîne de route ne doit être écrite en dur
/// ailleurs, sous peine de divergence silencieuse entre le routeur et l'AuthGate.
class AppUiRoute {
  AppUiRoute._();

  // ── Amorçage & authentification ───────────────────────────────────────────
  static const String splash = '/';
  static const String login = '/login';

  // ── Coquille principale (navigation adaptative) ───────────────────────────
  static const String main = '/main';

  // ── Onglets ───────────────────────────────────────────────────────────────
  // Les onglets ne sont pas des routes : ils vivent dans un IndexedStack piloté
  // par `mainTabProvider`. Ces constantes servent aux liens profonds et aux
  // redirections qui doivent viser un onglet précis.
  static const String conversations = '/main/conversations';
  static const String requests = '/main/requests';
  static const String contacts = '/main/contacts';
  static const String profile = '/main/profile';

  // ── Écrans hors coquille ──────────────────────────────────────────────────
  /// Fil de discussion. Le segment `:id` porte l'identifiant de conversation.
  static const String conversationDetail = '/conversation/:id';

  /// Construit le chemin d'une conversation donnée.
  static String conversationDetailPath(String id) => '/conversation/$id';

  /// Appel de groupe en cours.
  static const String call = '/call';

  static const String search = '/search';
  static const String settings = '/settings';
  static const String imageViewer = '/image-viewer';
  static const String forwardMessages = '/forward-messages';
  static const String photoDraft = '/photo-draft';

  /// Delivery details of one message (`extra`: `MessageInfoArgs`).
  static const String messageInfo = '/message-info';

  /// Profile of the person on the other side of a thread (`extra`:
  /// `ContactInfoArgs`).
  static const String contactInfo = '/contact-info';

  /// Every photo, video, document and link of a thread (`extra`:
  /// `ThreadMediaArgs`).
  static const String threadMedia = '/thread-media';

  /// Full-screen profile photo of a chat participant (`extra`: the map
  /// built by `ProfilePhotoViewerArgs.toExtra`).
  static const String profilePhotoViewer = '/profile-photo';
}
