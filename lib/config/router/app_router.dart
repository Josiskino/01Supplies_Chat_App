import '../../presentation/pages/whatsapp/whatsapp_inbox.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/auth_gate.dart';
import '../../core/constants/app_ui_route.dart';
import '../../core/providers/auth/auth_status_provider.dart';
import '../../core/providers/navigation/main_tab_provider.dart';
import '../../core/providers/splash_completed_provider.dart';
import '../../presentation/widgets/profile_photo/profile_photo_viewer.dart';
import '../../presentation/main/main_page.dart';
import '../../presentation/main/nav_destinations.dart';
import '../../presentation/pages/auth/login_screen.dart';
import '../../presentation/pages/auth/splash_screen.dart';
import '../../presentation/pages/call/call_screen.dart';
import '../../presentation/pages/conversation_detail/conversation_detail_screen.dart';
import '../../presentation/pages/conversation_detail/forward_messages_screen.dart';
import '../../presentation/pages/conversation_detail/contact_info_screen.dart';
import '../../presentation/pages/conversation_detail/message_info_screen.dart';
import '../../presentation/pages/conversation_detail/thread_media.dart';
import '../../presentation/pages/conversation_detail/photo_draft/photo_draft_screen.dart';
import '../../presentation/pages/settings/settings_screen.dart';
import '../../presentation/pages/search/search_screen.dart';
import '../../presentation/widgets/photo/image_viewer_widget.dart';

/// `Listenable` qui réveille GoRouter quand l'état dont dépend le `redirect`
/// change.
///
/// GoRouter ne réévalue pas ses redirections sur un rebuild Riverpod : sans ce
/// pont, une déconnexion laisserait l'utilisateur sur un écran protégé.
class RouterNotifier extends ChangeNotifier {
  RouterNotifier(this._ref) {
    _ref.listen(authStatusProvider, (_, _) => notifyListeners());
    // Sans cette écoute, la fin de l'animation du splash ne relancerait aucun
    // redirect et l'app resterait bloquée sur l'écran de démarrage.
    _ref.listen(splashCompletedProvider, (_, _) => notifyListeners());
  }

  final Ref _ref;
}

final routerNotifierProvider = Provider<RouterNotifier>((ref) {
  final notifier = RouterNotifier(ref);
  ref.onDispose(notifier.dispose);
  return notifier;
});

final appRouterProvider = Provider<GoRouter>((ref) {
  final notifier = ref.watch(routerNotifierProvider);

  final router = GoRouter(
    restorationScopeId: '01chat-router',
    initialLocation: AppUiRoute.splash,
    refreshListenable: notifier,
    debugLogDiagnostics: kDebugMode,

    // Toute la décision est déléguée à une fonction pure, testable sans widget
    // tree ni conteneur Riverpod.
    redirect: (context, state) {
      return AuthGate.redirectFor(
        status: ref.read(authStatusProvider),
        location: state.uri.path,
        splashCompleted: ref.read(splashCompletedProvider),
      );
    },

    routes: [
      // Les trois écrans du cycle de session (splash → login → coquille) sont
      // enchaînés par un fondu et non par la transition par défaut. Ce n'est pas
      // une navigation hiérarchique : personne ne « pousse » le login sur le
      // splash, c'est l'état de session qui change sous les pieds de
      // l'utilisateur. Un glissement latéral — ou pire, la bascule sèche du
      // desktop — donne l'impression d'un écran arraché.
      GoRoute(
        path: AppUiRoute.splash,
        pageBuilder: (context, state) => AppPageTransitions.session(
          key: state.pageKey,
          child: const SplashScreen(),
        ),
      ),
      GoRoute(
        path: AppUiRoute.login,
        pageBuilder: (context, state) => AppPageTransitions.session(
          key: state.pageKey,
          child: const LoginScreen(),
        ),
      ),

      // Coquille de navigation. Route **plate**, pas un ShellRoute : les onglets
      // vivent dans un IndexedStack piloté par `mainTabProvider`, ce qui préserve
      // leur état et suit la convention des autres apps du dépôt.
      GoRoute(
        path: AppUiRoute.main,
        pageBuilder: (context, state) => AppPageTransitions.session(
          key: state.pageKey,
          child: const _ProtectedContent(child: MainPage()),
        ),
        routes: [
          // Sous-routes d'onglet : elles n'ont pas d'écran propre, elles ne
          // servent qu'à cibler un onglet depuis un lien profond ou une
          // notification. Le `redirect` sélectionne l'onglet puis renvoie sur la
          // coquille.
          for (final destination in NavDestinations.all)
            GoRoute(
              path: destination.subPath,
              redirect: (context, state) {
                ref.read(mainTabProvider.notifier).select(destination.index);
                return AppUiRoute.main;
              },
            ),
        ],
      ),

      // Appel en cours. Poussé en plein écran plutôt que placé dans la
      // coquille : un appel prend l'écran entier et n'a pas de barre d'onglets.
      GoRoute(
        path: AppUiRoute.call,
        pageBuilder: (context, state) => AppPageTransitions.fadeUp(
          key: state.pageKey,
          child: _ProtectedContent(
            child: CallScreen(title: state.extra as String?),
          ),
        ),
      ),

      GoRoute(
        path: AppUiRoute.search,
        builder: (_, state) => _ProtectedContent(
          child: SearchScreen(
            conversationId: state.uri.queryParameters['thread'],
            initialFilter:
                MessageFilter.values
                    .where((f) => f.name == state.uri.queryParameters['filter'])
                    .firstOrNull ??
                MessageFilter.all,
          ),
        ),
      ),
      GoRoute(
        path: AppUiRoute.settings,
        builder: (context, state) =>
            const _ProtectedContent(child: SettingsScreen()),
      ),

      // Fil de discussion. Poussé sur la pile plutôt que placé dans la coquille :
      // sur mobile, ouvrir une conversation doit masquer la barre d'onglets et
      // offrir un retour, comme dans toutes les messageries.
      GoRoute(
        path: AppUiRoute.conversationDetail,
        builder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          final extra = state.extra as Map<String, dynamic>?;
          if (id.startsWith('wa:')) {
            return _ProtectedContent(
              child: WhatsAppThread(
                thread: id.substring(3),
                name: extra?['contactName'] as String?,
                messageId: extra?['messageId'] as String?,
              ),
            );
          }
          return _ProtectedContent(
            child: ConversationDetailScreen(
              conversationId: state.pathParameters['id'] ?? '',
              contactName: extra?['contactName'] as String?,
              initialMessageId: extra?['messageId'] as String?,
            ),
          );
        },
      ),

      GoRoute(
        path: AppUiRoute.forwardMessages,
        redirect: (_, state) =>
            state.extra is ForwardMessagesArgs ? null : AppUiRoute.main,
        builder: (context, state) => _ProtectedContent(
          child: ForwardMessagesScreen(
            args: state.extra! as ForwardMessagesArgs,
          ),
        ),
      ),
      GoRoute(
        path: AppUiRoute.messageInfo,
        redirect: (_, state) =>
            state.extra is MessageInfoArgs ? null : AppUiRoute.main,
        builder: (context, state) => _ProtectedContent(
          child: MessageInfoScreen(args: state.extra! as MessageInfoArgs),
        ),
      ),
      GoRoute(
        path: AppUiRoute.contactInfo,
        redirect: (_, state) =>
            state.extra is ContactInfoArgs ? null : AppUiRoute.main,
        builder: (context, state) => _ProtectedContent(
          child: ContactInfoScreen(args: state.extra! as ContactInfoArgs),
        ),
      ),
      GoRoute(
        path: AppUiRoute.threadMedia,
        redirect: (_, state) =>
            state.extra is ThreadMediaArgs ? null : AppUiRoute.main,
        builder: (context, state) => _ProtectedContent(
          child: ThreadMediaScreen(args: state.extra! as ThreadMediaArgs),
        ),
      ),
      GoRoute(
        path: AppUiRoute.photoDraft,
        redirect: (_, state) =>
            state.extra is List<String> ? null : AppUiRoute.main,
        builder: (context, state) => _ProtectedContent(
          child: PhotoDraftScreen(paths: state.extra! as List<String>),
        ),
      ),

      // ── Overlay non opaque ──────────────────────────────────────────────
      // Une visionneuse d'image doit laisser voir la page en dessous pendant la
      // transition. `opaque: false` est le seul moyen de l'obtenir avec
      // GoRouter ; c'est aussi le pattern à reprendre pour les futurs overlays
      // de la messagerie (galerie de pièces jointes, aperçu de document).
      GoRoute(
        path: AppUiRoute.profilePhotoViewer,
        pageBuilder: (context, state) => buildProfilePhotoViewerPage(
          state,
          wrap: (child) => _ProtectedContent(child: child),
        ),
      ),
      GoRoute(
        path: AppUiRoute.imageViewer,
        pageBuilder: (context, state) {
          final extra = state.extra as Map<String, dynamic>? ?? const {};
          return CustomTransitionPage<void>(
            key: state.pageKey,
            restorationId: state.pageKey.value,
            opaque: false,
            barrierColor: Colors.black,
            transitionDuration: const Duration(milliseconds: 280),
            reverseTransitionDuration: const Duration(milliseconds: 220),
            child: _ProtectedContent(
              child: ImageViewerWidget(
                // Accepte indifféremment des URL distantes et des chemins de
                // fichiers locaux — utile dès qu'on affichera une pièce jointe
                // avant son envoi.
                imagePaths:
                    (extra['images'] as List?)?.cast<String>() ?? const [],
                initialIndex: extra['initialIndex'] as int? ?? 0,
                downloadable: extra['downloadable'] == true,
              ),
            ),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) =>
                    FadeTransition(opacity: animation, child: child),
          );
        },
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Keep the page and its restoration bucket mounted while account identity is
/// restored, without starting private screens against an empty session.
class _ProtectedContent extends ConsumerWidget {
  const _ProtectedContent({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(authStatusProvider) != AuthGateStatus.authenticated) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return child;
  }
}

/// Transitions réutilisables.
///
/// Reprises de l'app cliente, où elles corrigent des ruptures visuelles réelles.
/// Placées ici pour être appliquées d'emblée aux futurs écrans plutôt que
/// redécouvertes une fois le glissement latéral par défaut jugé gênant.
abstract final class AppPageTransitions {
  /// Fondu + légère montée. Pour un écran qui prolonge celui d'origine (ouvrir
  /// une recherche depuis une barre déjà à l'écran) : un glissement latéral
  /// romprait le lien entre l'élément touché et celui qui apparaît.
  static CustomTransitionPage<T> fadeUp<T>({
    required LocalKey key,
    required Widget child,
  }) {
    return CustomTransitionPage<T>(
      key: key,
      restorationId: key is ValueKey<String> ? key.value : key.toString(),
      child: child,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      transitionsBuilder: (context, animation, secondary, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  /// Bascule de session : splash → login → coquille.
  ///
  /// Fondu accompagné d'une très légère montée d'échelle. La page entrante se
  /// superpose à la sortante, ce qui donne un fondu enchaîné plutôt qu'un
  /// remplacement — l'écran ne se vide jamais.
  ///
  /// Plus longue que les transitions ordinaires (420 ms) : un changement de
  /// session est un moment de rupture, pas un déplacement dans une pile. Trop
  /// courte, elle donne le « clac » que la bascule sèche produisait déjà.
  ///
  /// L'échelle part de 0,98 et non de 0,90 : au-delà de quelques pour cent, le
  /// mouvement se lit comme un zoom et attire l'œil sur la transition elle-même
  /// plutôt que sur l'écran qui arrive.
  static CustomTransitionPage<T> session<T>({
    required LocalKey key,
    required Widget child,
  }) {
    return CustomTransitionPage<T>(
      key: key,
      restorationId: key is ValueKey<String> ? key.value : key.toString(),
      child: child,
      transitionDuration: const Duration(milliseconds: 420),
      reverseTransitionDuration: const Duration(milliseconds: 320),
      transitionsBuilder: (context, animation, secondary, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.98, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  /// Fondu simple, sans déplacement. Pour un contenu plein écran.
  static CustomTransitionPage<T> fade<T>({
    required LocalKey key,
    required Widget child,
  }) {
    return CustomTransitionPage<T>(
      key: key,
      restorationId: key is ValueKey<String> ? key.value : key.toString(),
      child: child,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      transitionsBuilder: (context, animation, secondary, child) =>
          FadeTransition(opacity: animation, child: child),
    );
  }
}
