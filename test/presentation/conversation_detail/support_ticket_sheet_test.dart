import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/core/abstract/api_client_interface.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/core/platform/app_platform.dart';
import 'package:supplies_chat_app/core/platform/platform_ui_provider.dart';
import 'package:supplies_chat_app/core/providers/auth/auth_provider.dart';
import 'package:supplies_chat_app/core/providers/request/api_provider.dart';
import 'package:supplies_chat_app/core/utils/api_types.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_entity.dart';
import 'package:supplies_chat_app/domain/entity/auth/user_role.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/presentation/pages/conversation_detail/widgets/support_ticket_sheet.dart';

import '../../helpers/test_environment.dart';

class _Api implements ApiClientInterface {
  final calls = <String>[];
  String status = 'open';
  String? assigned;
  String customer = 'buyer';
  bool denyWrites = false;
  bool otherThread = false;
  Object? lastBody;
  Map<String, dynamic>? directoryQuery;

  @override
  Future<ApiResult<T>> request<T>({
    String? baseUrl,
    required String path,
    required HttpMethod method,
    required JsonParser<T> fromJson,
    Object? data,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    String? dataKey,
    List<MetadataConfig> metadataConfigs = const [],
    JsonParser<dynamic>? itemFromJson,
    List<String>? listPath,
  }) async {
    calls.add('${method.value} $path');
    if (method != HttpMethod.get) {
      lastBody = data;
      if (denyWrites) return const ApiError(message: 'Denied', statusCode: 403);
    }
    ApiResult<T> send(Map<String, dynamic> response) =>
        ApiSuccess(data: fromJson(response), statusCode: 200);
    if (path == 'users') {
      directoryQuery = queryParameters;
      return send({
        'total': 4,
        'pages': 1,
        'users': [
          {'id': 'me', 'firstName': 'Self', 'role': 'admin'},
          {'id': 'agent', 'firstName': 'Awa', 'role': 'support'},
          {'id': 'other', 'firstName': 'Buyer', 'role': 'client'},
          {
            'id': 'privileged',
            'firstName': 'Boss',
            'role': ['admin', 'super-admin'],
          },
        ],
      });
    }
    if (path == 'orders/order') {
      return send({
        'id': 'order',
        'customer': {'id': customer},
        'orderNumber': '01-TEST',
        'status': 'in_transit',
        'currency': 'XOF',
        'total': 1800,
        'items': [
          {'name': 'Rice', 'quantity': 2},
        ],
      });
    }
    if (method == HttpMethod.patch) status = (data as Map)['status'] as String;
    if (path.endsWith('/close')) status = 'closed';
    if (path.endsWith('/assign')) {
      assigned = (data as Map)['agentId'] as String;
      status = 'in_progress';
    }
    return send({
      'id': 'ticket',
      'conversationId': otherThread ? 'other' : 'thread',
      'user': {'id': 'buyer'},
      'status': status,
      'subject': 'Missing items',
      'description': 'Order details',
      'assignedTo': assigned,
      if (assigned != null)
        'assignedAgent': {'id': assigned, 'firstName': 'Awa'},
      'orderId': 'order',
      'orderNumber': '01-TEST',
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(setUpTestEnvironment);
  late _Api api;
  setUp(() {
    api = _Api();
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester tester, {
    UserRole role = UserRole.admin,
  }) async {
    tester.view.physicalSize = const Size(375, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPlatformProvider.overrideWithValue(AppPlatform.android),
          currentUserProvider.overrideWithValue(
            UserEntity(
              id: 'me',
              firstName: 'Me',
              lastName: '',
              email: '',
              role: role,
            ),
          ),
          apiClientProvider.overrideWithValue(api),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('fr'),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                child: const Text('Ticket'),
                onPressed: () => showSupportTicketSheet(
                  context,
                  ConversationListEntry(
                    conversationId: 'thread',
                    ticketId: 'ticket',
                    title: 'Client',
                    preview: '',
                    date: DateTime.utc(2026),
                    isSupport: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Ticket'));
  }

  testWidgets(
    'loads linked order only on request and confirms status updates',
    (tester) async {
      await open(tester);
      expect(api.calls, ['GET messaging/support/ticket']);
      expect(find.text('Commande 01-TEST'), findsOneWidget);
      await tap(tester, find.text('Voir la commande'));
      expect(api.calls.last, 'GET orders/order');
      expect(find.text('En livraison'), findsOneWidget);
      expect(find.text('2 × Rice'), findsOneWidget);
      await tap(tester, find.byTooltip('Changer le statut'));
      await tap(tester, find.text('Résolu'));
      await tap(tester, find.text('Annuler'));
      expect(api.calls, hasLength(2));
      await tap(tester, find.byTooltip('Changer le statut'));
      await tap(tester, find.text('Résolu'));
      await tap(tester, find.text('Confirmer'));
      expect(api.calls.last, 'PATCH messaging/support/ticket');
      expect(api.lastBody, {'status': 'resolved'});
      expect(find.text('Résolu'), findsOneWidget);
      await tap(tester, find.byTooltip('Changer le statut'));
      await tap(tester, find.text('Clos'));
      await tap(tester, find.text('Confirmer'));
      expect(api.calls.last, 'POST messaging/support/ticket/close');
      expect(api.lastBody, isNull);
    },
  );

  testWidgets(
    'assignment excludes self, clients and higher roles and rechecks ownership',
    (tester) async {
      await open(tester);
      await tap(tester, find.text('Attribuer à un collègue'));
      expect(api.directoryQuery?['role'], ['support', 'admin']);
      expect(find.text('Self'), findsNothing);
      expect(find.text('Boss'), findsNothing);
      expect(find.text('Buyer'), findsNothing);
      await tap(tester, find.text('Awa'));
      expect(find.textContaining('seule responsable'), findsOneWidget);
      expect(api.calls.any((v) => v.startsWith('POST')), isFalse);
      await tap(tester, find.text('Attribuer'));
      expect(api.calls.last, 'POST messaging/support/ticket/assign');
      expect(api.lastBody, {'agentId': 'agent'});
      expect(find.text('Awa'), findsOneWidget);
      expect(find.text('En cours'), findsOneWidget);
    },
  );

  testWidgets(
    'support cannot assign or close an unowned ticket, server rejection is honored',
    (tester) async {
      api.denyWrites = true;
      await open(tester, role: UserRole.support);
      expect(find.text('Attribuer à un collègue'), findsNothing);
      await tap(tester, find.byTooltip('Changer le statut'));
      expect(find.text('Clos'), findsNothing);
      await tap(tester, find.text('Résolu'));
      await tap(tester, find.text('Confirmer'));
      expect(find.text('Ouvert'), findsOneWidget);
      expect(find.textContaining('droits nécessaires'), findsOneWidget);
    },
  );

  testWidgets(
    'stale confirmation never transfers a ticket claimed by someone else',
    (tester) async {
      await open(tester);
      await tap(tester, find.text('Attribuer à un collègue'));
      await tap(tester, find.text('Awa'));
      api.assigned = 'different-agent';
      await tap(tester, find.text('Attribuer'));
      expect(api.calls.any((v) => v.startsWith('POST')), isFalse);
      expect(find.textContaining('dossier a changé'), findsOneWidget);
    },
  );

  testWidgets('a mismatched customer cannot expose order details', (
    tester,
  ) async {
    api.customer = 'another';
    await open(tester);
    await tap(tester, find.text('Voir la commande'));
    expect(find.textContaining('Rice'), findsNothing);
    expect(find.textContaining('commande indisponibles'), findsOneWidget);
  });

  testWidgets('a mismatched ticket cannot expose another conversation', (
    tester,
  ) async {
    api.otherThread = true;
    await open(tester);
    expect(find.text('Missing items'), findsNothing);
    expect(
      find.textContaining('Impossible de charger le dossier'),
      findsOneWidget,
    );
  });
}
