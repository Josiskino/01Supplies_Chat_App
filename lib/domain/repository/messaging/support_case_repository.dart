import 'package:fpdart/fpdart.dart';

import '../../../core/abstract/failure.dart';
import '../../entity/auth/user_entity.dart';
import '../../entity/auth/user_role.dart';
import '../../entity/messaging/support_ticket_entity.dart';

/// Data safe to expose for the order explicitly linked to this ticket.
typedef SupportOrder = ({
  String? number,
  String? status,
  num? total,
  String? currency,
  List<({String name, int? quantity})> items,
});

abstract interface class SupportCaseRepository {
  Future<Either<Failure, SupportTicketEntity>> get(String id);
  Future<Either<Failure, SupportTicketEntity>> changeStatus(
    String id,
    TicketStatus status,
  );
  Future<Either<Failure, SupportTicketEntity>> assign(
    String id,
    String agentId,
  );
  Future<Either<Failure, SupportOrder>> order(SupportTicketEntity ticket);
}

/// Role eligibility only. The API enforces the effective permissions of the
/// signed-in account, including any individual revocations.
class SupportCaseAccess {
  const SupportCaseAccess(this.actor);

  final UserEntity actor;
  bool get admin =>
      actor.role == UserRole.admin || actor.role == UserRole.superAdmin;
  bool get canUpdate => admin || actor.role == UserRole.support;
  bool canClose(SupportTicketEntity ticket) =>
      admin ||
      (actor.role == UserRole.support && ticket.assigneeId == actor.id);

  List<UserRole> get colleagueRoles => [
    if (admin) ...[UserRole.support, UserRole.admin],
    if (actor.role == UserRole.superAdmin) UserRole.superAdmin,
  ];

  bool canAssignTo(SupportTicketEntity ticket, UserEntity colleague) {
    if (!admin ||
        !ticket.status.isActive ||
        colleague.id.isEmpty ||
        colleague.id == actor.id ||
        colleague.id == ticket.assigneeId) {
      return false;
    }
    final roles = {...colleague.roles, ?colleague.role};
    if (roles.contains(UserRole.superAdmin) &&
        actor.role != UserRole.superAdmin) {
      return false;
    }
    return roles.any(colleagueRoles.contains);
  }
}
