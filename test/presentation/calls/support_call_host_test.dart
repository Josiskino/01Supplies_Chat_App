import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supplies_chat_app/core/calls/support_call_host.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/providers/auth/auth_provider.dart';
import 'package:supplies_chat_app/flavors.dart';

class _Controller extends SupportCallController {
  @override
  SupportCallState build() =>
      const SupportCallState(identity: 'agent', isAgent: true);

  void update({
    List<SupportCall> offers = const [],
    SupportCall? active,
    bool busy = false,
  }) {
    state = SupportCallState(
      identity: 'agent',
      isAgent: true,
      incoming: offers,
      active: active,
      busy: busy,
    );
  }
}

class _Native implements SupportNativeCalls {
  final dismissed = <String>[];

  @override
  Stream<IncomingAction> get actions => const Stream.empty();

  @override
  Future<void> dismiss(String id) async => dismissed.add(id);

  @override
  Future<void> connected(String id) async {}

  @override
  Future<void> disable() async {}

  @override
  Future<void> enable(String identity) async {}

  @override
  Future<void> synchronize(SupportCall call, String identity) async {}
}

SupportCall _vendorOffer(String id, String name) {
  final now = DateTime.now().toUtc();
  return SupportCall(
    id: id,
    caller: SupportCallActor(id: 'vendor-$id', name: name, role: 'vendor'),
    context: SupportCallContext(
      conversationId: 'conversation-$id',
      reference: 'REF-$id',
      kind: 'delivery',
    ),
    status: SupportCallStatus.ringing,
    createdAt: now,
    expiresAt: now.add(const Duration(minutes: 2)),
    offers: const {'agent'},
  );
}

void main() {
  late _Controller controller;
  late _Native native;
  late GoRouter router;

  setUpAll(() => FlavorConfig.flavor = Flavor.production);

  setUp(() {
    controller = _Controller();
    native = _Native();
    router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const SizedBox())],
    );
  });

  tearDown(() => router.dispose());

  Future<void> mountHost(WidgetTester tester) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(null),
        supportCallControllerProvider.overrideWith(() => controller),
        supportCallNativeProvider.overrideWithValue(native),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SupportCallHost(router: router, child: const Scaffold()),
      ),
    ),
  );

  testWidgets('shows a second vendor call after the first is withdrawn', (
    tester,
  ) async {
    await mountHost(tester);
    controller.update(offers: [_vendorOffer('first', 'First Vendor')]);
    await tester.pump();
    expect(find.text('First Vendor'), findsOneWidget);

    controller.update();
    await tester.pump();
    expect(find.text('First Vendor'), findsNothing);

    controller.update(offers: [_vendorOffer('second', 'Second Vendor')]);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Second Vendor'), findsOneWidget);
  });

  testWidgets('stops native ringing as soon as a vendor offer is withdrawn', (
    tester,
  ) async {
    await mountHost(tester);
    final withdrawn = _vendorOffer('first', 'First Vendor');
    final waiting = _vendorOffer('second', 'Second Vendor');
    controller.update(offers: [withdrawn, waiting], active: withdrawn);
    await tester.pump();

    // The inbox updates before the request for the withdrawn call's outcome.
    controller.update(offers: [waiting], active: withdrawn);
    await tester.pump();
    expect(native.dismissed, ['first']);
    expect(find.text('Second Vendor'), findsOneWidget);
  });

  testWidgets('keeps the native call open when this device answers it', (
    tester,
  ) async {
    await mountHost(tester);
    final offer = _vendorOffer('first', 'First Vendor');
    controller.update(offers: [offer], active: offer);
    await tester.pump();

    controller.update(active: offer, busy: true);
    await tester.pump();
    expect(native.dismissed, isEmpty);

    controller.update(
      active: offer.copyWith(
        status: SupportCallStatus.accepted,
        agentId: 'agent',
        acceptedHere: true,
      ),
    );
    await tester.pump();
    expect(native.dismissed, isEmpty);
  });
}
