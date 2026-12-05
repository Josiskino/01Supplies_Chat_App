import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supplies_chat_app/core/abstract/failure.dart';
import 'package:supplies_chat_app/core/constants/app_ui_route.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/platform/app_platform.dart';
import 'package:supplies_chat_app/core/platform/platform_ui_provider.dart';
import 'package:supplies_chat_app/core/providers/directory/directory_provider.dart';
import 'package:supplies_chat_app/core/providers/messaging/support_provider.dart';
import 'package:supplies_chat_app/domain/entity/directory/directory_contact_entity.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/presentation/pages/contacts/contacts_screen.dart';

import '../../helpers/test_environment.dart';

class _Sources extends DirectorySources {
  _Sources(this.value);
  final DirectorySourcesState value;
  int refreshes = 0;

  @override
  DirectorySourcesState build() => value;

  @override
  Future<void> refresh() async => refreshes++;

  @override
  Future<void> refreshIfStale() async {}
}

class _Queue extends SupportQueue {
  @override
  Future<List<ConversationListEntry>> build() async => [
    ConversationListEntry(
      conversationId: 'conv-client',
      title: 'Séna Client',
      preview: 'Bonjour',
      date: DateTime(2026, 12, 4),
      peerId: 'client-1',
      peerRole: null,
      isSupport: true,
    ),
  ];
}

const _driver = DirectoryContactEntity(
  key: 'driver-1',
  userId: 'driver-1',
  name: 'Kodjo Livreur',
  kinds: {ContactKind.driver},
  phones: ['+228 90 12 34 56'],
);

const _vendor = DirectoryContactEntity(
  key: 'vendor-1',
  userId: 'vendor-1',
  name: 'Afi Vendeuse',
  kinds: {ContactKind.vendor},
  storeNames: ['Boutique Élégance'],
);

Future<GoRouter> _pump(
  WidgetTester tester, {
  required DirectorySourcesState sources,
}) async {
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const ContactsScreen()),
      GoRoute(
        path: AppUiRoute.conversationDetail,
        builder: (_, state) => Text('thread ${state.pathParameters['id']}'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appPlatformProvider.overrideWithValue(AppPlatform.android),
        directorySourcesProvider.overrideWith(() => _Sources(sources)),
        supportQueueProvider.overrideWith(_Queue.new),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('fr'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  setUpAll(setUpTestEnvironment);

  const loaded = DirectorySourcesState({
    DirectorySource.drivers: DirectorySourceState(
      contacts: [_driver],
      hasData: true,
    ),
    DirectorySource.vendors: DirectorySourceState(
      contacts: [_vendor],
      hasData: true,
    ),
    DirectorySource.stores: DirectorySourceState(hasData: true),
  });

  testWidgets('lists every source with role chips, filters and searches', (
    tester,
  ) async {
    await _pump(tester, sources: loaded);

    // Recent interaction first, then alphabetical.
    final names = ['Séna Client', 'Afi Vendeuse', 'Kodjo Livreur'];
    final ys = [for (final n in names) tester.getTopLeft(find.text(n)).dy];
    expect(ys, orderedEquals([...ys]..sort()));
    expect(find.text('Livreur'), findsOneWidget);
    expect(find.text('Vendeur'), findsOneWidget);
    expect(find.text('Client'), findsOneWidget);
    expect(find.text('Boutique Élégance'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('contacts-filter-drivers')));
    await tester.pumpAndSettle();
    expect(find.text('Kodjo Livreur'), findsOneWidget);
    expect(find.text('Afi Vendeuse'), findsNothing);
    expect(find.text('Séna Client'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('contacts-filter-all')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'elegance');
    await tester.pumpAndSettle();
    expect(find.text('Afi Vendeuse'), findsOneWidget);
    expect(find.text('Kodjo Livreur'), findsNothing);

    await tester.enterText(find.byType(TextField).first, '9012');
    await tester.pumpAndSettle();
    expect(find.text('Kodjo Livreur'), findsOneWidget);
    expect(find.text('Afi Vendeuse'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a contact with a conversation opens it', (tester) async {
    await _pump(tester, sources: loaded);
    await tester.tap(find.text('Séna Client'));
    await tester.pumpAndSettle();
    expect(find.text('thread conv-client'), findsOneWidget);
  });

  testWidgets('an unavailable source is announced, not shown as empty', (
    tester,
  ) async {
    await _pump(
      tester,
      sources: DirectorySourcesState({
        DirectorySource.drivers: DirectorySourceState(
          failure: ForbiddenFailure('denied'),
        ),
        DirectorySource.vendors: const DirectorySourceState(
          contacts: [_vendor],
          hasData: true,
        ),
        DirectorySource.stores: const DirectorySourceState(hasData: true),
      }),
    );
    expect(find.textContaining('Indisponible pour le moment'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('contacts-filter-drivers')));
    await tester.pumpAndSettle();
    expect(find.text('Liste indisponible'), findsOneWidget);
  });
}
