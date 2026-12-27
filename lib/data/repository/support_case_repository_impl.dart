import 'package:fpdart/fpdart.dart';

import '../../core/abstract/api_client_interface.dart';
import '../../core/abstract/base_repository.dart';
import '../../core/abstract/failure.dart';
import '../../core/constants/api_endpoints_urls.dart';
import '../../domain/entity/messaging/support_ticket_entity.dart';
import '../../domain/repository/messaging/support_case_repository.dart';
import '../models/messaging/order_reference_parser.dart';
import '../models/messaging/support_ticket_model.dart';

class SupportCaseRepositoryImpl extends BaseRepository
    implements SupportCaseRepository {
  SupportCaseRepositoryImpl(this._client);

  final ApiClientInterface _client;
  String _path(String id) =>
      '${ApiEndpoints.supportQueue}/${Uri.encodeComponent(id)}';

  @override
  Future<Either<Failure, SupportTicketEntity>> get(String id) =>
      _ticket(id, _path(id), HttpMethod.get);

  @override
  Future<Either<Failure, SupportTicketEntity>> changeStatus(
    String id,
    TicketStatus status,
  ) => status == TicketStatus.closed
      ? _ticket(id, '${_path(id)}/close', HttpMethod.post)
      : _ticket(id, _path(id), HttpMethod.patch, {'status': status.wireName});

  @override
  Future<Either<Failure, SupportTicketEntity>> assign(
    String id,
    String agentId,
  ) => _ticket(
    id,
    ApiEndpoints.assignTicket(Uri.encodeComponent(id)),
    HttpMethod.post,
    {'agentId': agentId},
  );

  Future<Either<Failure, SupportTicketEntity>> _ticket(
    String id,
    String path,
    HttpMethod method, [
    Map<String, String>? body,
  ]) => execute(
    () => _client.request<SupportTicketEntity>(
      path: path,
      method: method,
      data: body,
      dataKey: 'data',
      fromJson: (json) {
        if (!TicketStatus.values.any(
          (value) => value.wireName == json['status'],
        )) {
          throw const FormatException('Missing or invalid ticket status');
        }
        final ticket = SupportTicketModel.fromJson(json).toEntity();
        if (ticket.id != id || ticket.conversationId.isEmpty) {
          throw const FormatException('Ticket identity mismatch');
        }
        return ticket;
      },
    ),
  );

  @override
  Future<Either<Failure, SupportOrder>> order(
    SupportTicketEntity ticket,
  ) async {
    final id = ticket.orderId;
    final customer = ticket.author?.id;
    if (id == null || id.isEmpty || customer == null || customer.isEmpty) {
      return Left(NotFoundFailure('Missing order link'));
    }
    return execute(
      () => _client.request<SupportOrder>(
        path: 'orders/${Uri.encodeComponent(id)}',
        method: HttpMethod.get,
        dataKey: 'data',
        fromJson: (json) {
          final buyer = json['customer'];
          if (json['id'] != id || buyer is! Map || buyer['id'] != customer) {
            throw const FormatException('Order does not belong to this ticket');
          }
          final items = json['items'];
          return (
            number: OrderReferenceParser.orderNumber(json),
            status: json['status'] as String?,
            total: json['total'] as num?,
            currency: json['currency'] as String?,
            items: [
              if (items is List)
                for (final item in items.whereType<Map>())
                  if (item['name'] is String &&
                      (item['name'] as String).trim().isNotEmpty)
                    (
                      name: item['name'] as String,
                      quantity: (item['quantity'] as num?)?.toInt(),
                    ),
            ],
          );
        },
      ),
    );
  }
}
