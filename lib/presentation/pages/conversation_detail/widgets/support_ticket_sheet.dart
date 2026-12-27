import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax/iconsax.dart';
import 'package:intl/intl.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/abstract/failure.dart';
import '../../../../core/platform/platform_ui_provider.dart';
import '../../../../core/providers/auth/auth_provider.dart';
import '../../../../core/providers/directory/directory_provider.dart';
import '../../../../core/providers/messaging/support_case_provider.dart';
import '../../../../core/providers/messaging/support_provider.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../../domain/entity/auth/user_entity.dart';
import '../../../../domain/entity/auth/user_role.dart';
import '../../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../../../domain/entity/messaging/support_ticket_entity.dart';
import '../../../../domain/repository/messaging/support_case_repository.dart';
import '../../../../domain/usecases/directory/directory_usecases.dart';
import '../../../widgets/search/custom_search_bar.dart';

Future<void> showSupportTicketSheet(
  BuildContext context,
  ConversationListEntry entry,
) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _TicketSheet(entry: entry),
);

String _status(AppLocalizations l, TicketStatus status) => switch (status) {
  TicketStatus.open => l.supportCaseOpen,
  TicketStatus.inProgress => l.supportCaseInProgress,
  TicketStatus.resolved => l.supportCaseResolved,
  TicketStatus.closed => l.supportCaseClosed,
};

class _TicketSheet extends ConsumerStatefulWidget {
  const _TicketSheet({required this.entry});
  final ConversationListEntry entry;

  @override
  ConsumerState<_TicketSheet> createState() => _TicketSheetState();
}

class _TicketSheetState extends ConsumerState<_TicketSheet> {
  late final String? _owner;
  SupportTicketEntity? _ticket;
  SupportOrder? _order;
  List<UserEntity>? _agents;
  String _query = '';
  bool _busy = false;
  String? _error;
  AppLocalizations get _l => LocalizationHelper.of(context);
  SupportCaseRepository get _repo => ref.read(supportCaseRepositoryProvider);
  SupportCaseAccess? get _access {
    final actor = ref.read(currentUserProvider);
    return actor == null || actor.id != _owner
        ? null
        : SupportCaseAccess(actor);
  }

  @override
  void initState() {
    super.initState();
    _owner = ref.read(currentUserProvider)?.id;
    _load();
  }

  bool _valid(SupportTicketEntity? ticket) =>
      ticket != null &&
      ticket.id == widget.entry.ticketId &&
      ticket.conversationId == widget.entry.conversationId;

  String _reason(Failure? failure, String fallback) =>
      failure is ForbiddenFailure || failure is AuthFailure
      ? _l.supportCaseDenied
      : fallback;

  void _start() => setState(() {
    _busy = true;
    _error = null;
  });

  Future<void> _load() async {
    final id = widget.entry.ticketId;
    if (id == null || id.isEmpty || _access?.canUpdate != true) return;
    _start();
    final result = await _repo.get(id);
    if (!mounted) return;
    final ticket = result.getRight().toNullable();
    setState(() {
      _busy = false;
      _order = null;
      _ticket = _valid(ticket) ? ticket : null;
      if (_ticket == null) {
        _error = _reason(
          result.getLeft().toNullable(),
          _l.supportCaseUnavailable,
        );
      }
    });
  }

  Future<void> _loadOrder() async {
    final ticket = _ticket;
    if (ticket == null || _busy || _access?.canUpdate != true) return;
    _start();
    final result = await _repo.order(ticket);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _order = result.getRight().toNullable();
      if (_order == null) {
        _error = _reason(
          result.getLeft().toNullable(),
          _l.supportCaseOrderUnavailable,
        );
      }
    });
  }

  Future<void> _pickAgent() async {
    final access = _access;
    final ticket = _ticket;
    if (_busy || access == null || !access.admin || ticket == null) return;
    _start();
    final result = await ref
        .read(fetchAllUsersUseCaseProvider)
        .call(FetchAllUsersParams(roles: access.colleagueRoles));
    if (!mounted) return;
    setState(() {
      _busy = false;
      result.fold(
        (failure) =>
            _error = _reason(failure, _l.supportCaseDirectoryUnavailable),
        (users) {
          _agents =
              users
                  .where(
                    (agent) =>
                        access.canAssignTo(ticket, agent) &&
                        agent.displayName.trim().isNotEmpty,
                  )
                  .toList()
                ..sort(
                  (a, b) => a.displayName.toLowerCase().compareTo(
                    b.displayName.toLowerCase(),
                  ),
                );
          _query = '';
        },
      );
    });
  }

  Future<void> _change({TicketStatus? status, UserEntity? agent}) async {
    final ticket = _ticket;
    final access = _access;
    if (ticket == null || _busy || access == null || !access.canUpdate) return;
    if (agent != null && !access.canAssignTo(ticket, agent)) return;
    if (status == TicketStatus.closed && !access.canClose(ticket)) return;
    final l = _l;
    final confirmed = await ref
        .read(platformUiProvider)
        .overlays
        .confirm(
          context: context,
          title: agent == null ? l.supportCaseChange : l.supportCaseAssign,
          message: agent == null
              ? l.supportCaseChangeBody(_status(l, status!))
              : l.supportCaseAssignBody(agent.displayName),
          confirmLabel: agent == null
              ? l.supportCaseChangeConfirm
              : l.supportCaseAssignConfirm,
          cancelLabel: l.cancel,
          isDestructive: status == TicketStatus.closed,
        );
    if (!mounted || confirmed != true || _access == null) return;
    _start();
    // An agent may have claimed the ticket while the picker was open. Never
    // transfer a newly assigned conversation on the previous confirmation.
    final latest = await _repo.get(ticket.id);
    if (!mounted || _access == null) return;
    final current = latest.getRight().toNullable();
    if (!_valid(current) ||
        current == null ||
        current.assigneeId != ticket.assigneeId ||
        current.status != ticket.status) {
      setState(() {
        _busy = false;
        _agents = null;
        _ticket = _valid(current) ? current : null;
        _order = null;
        _error = _ticket == null
            ? _reason(latest.getLeft().toNullable(), l.supportCaseUnavailable)
            : l.supportCaseStale;
      });
      return;
    }
    final result = agent != null
        ? await _repo.assign(ticket.id, agent.id)
        : await _repo.changeStatus(ticket.id, status!);
    if (!mounted || _access == null) return;
    final saved = result.getRight().toNullable();
    setState(() {
      _busy = false;
      _agents = null;
      if (_valid(saved) && saved != null) {
        _ticket = saved;
        if (saved.orderId != ticket.orderId) _order = null;
      } else {
        _error = _reason(
          result.getLeft().toNullable(),
          l.supportCaseSaveFailed,
        );
      }
    });
    if (ref.exists(supportQueueProvider)) {
      ref.read(supportQueueProvider.notifier).requestRefresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _l;
    final actor = ref.watch(currentUserProvider);
    final access = actor != null && actor.id == _owner
        ? SupportCaseAccess(actor)
        : null;
    final allowed = access != null && access.canUpdate;
    final agents = _agents;
    final theme = Theme.of(context);
    final ticket = _ticket;
    final error = !allowed ? l.supportCaseDenied : _error;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .82,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: DesignTokens.spaceL,
                  end: DesignTokens.spaceS,
                ),
                child: Row(
                  children: [
                    if (agents != null)
                      IconButton(
                        tooltip: l.supportCaseBack,
                        icon: const Icon(Icons.arrow_back),
                        onPressed: _busy
                            ? null
                            : () => setState(() => _agents = null),
                      ),
                    Expanded(
                      child: Text(
                        agents == null
                            ? l.supportCaseTitle
                            : l.supportCaseAssign,
                        style: theme.textTheme.titleLarge,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (agents == null && allowed)
                      IconButton(
                        tooltip: l.supportCaseRefresh,
                        icon: const Icon(Icons.refresh),
                        onPressed: _busy ? null : _load,
                      ),
                    IconButton(
                      tooltip: l.supportCaseClose,
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              if (_busy) const LinearProgressIndicator(),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(DesignTokens.spaceL),
                  children: [
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: DesignTokens.spaceM,
                        ),
                        child: Text(
                          error,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    if (allowed && agents != null)
                      ..._agentPicker(agents)
                    else if (allowed && ticket != null)
                      ..._details(ticket, access)
                    else if (allowed && !_busy && error == null)
                      Text(l.supportCaseUnavailable),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _agentPicker(List<UserEntity> agents) {
    final visible = agents.where(
      (a) => a.displayName.toLowerCase().contains(_query),
    );
    return [
      CustomSearchBar(
        hintText: _l.supportCaseSearch,
        padding: EdgeInsets.zero,
        onChanged: (text) => setState(() => _query = text.trim().toLowerCase()),
      ),
      const SizedBox(height: DesignTokens.spaceS),
      if (visible.isEmpty) Text(_l.supportCaseNoAgent),
      for (final agent in visible)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(agent.displayName),
          subtitle: Text(switch (agent.role) {
            UserRole.superAdmin => _l.supportCaseSuperAdmin,
            UserRole.admin => _l.supportCaseAdmin,
            _ => _l.supportCaseSupport,
          }),
          trailing: const Icon(Icons.chevron_right),
          onTap: _busy ? null : () => _change(agent: agent),
        ),
    ];
  }

  List<Widget> _details(SupportTicketEntity ticket, SupportCaseAccess access) {
    final l = _l;
    final theme = Theme.of(context);
    final assignee = ticket.assigneeName?.trim();
    final number =
        _order?.number ?? ticket.orderNumber ?? widget.entry.orderNumber;
    return [
      if (ticket.subject.isNotEmpty)
        Text(ticket.subject, style: theme.textTheme.titleMedium),
      if (ticket.description.isNotEmpty &&
          ticket.description != ticket.subject) ...[
        const SizedBox(height: DesignTokens.spaceS),
        SelectableText(ticket.description),
      ],
      const SizedBox(height: DesignTokens.spaceM),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Iconsax.task_square),
        title: Text(l.supportCaseStatus),
        subtitle: Text(_status(l, ticket.status)),
        trailing: PopupMenuButton<TicketStatus>(
          tooltip: l.supportCaseChange,
          enabled: !_busy,
          onSelected: (status) => _change(status: status),
          icon: const Icon(Iconsax.edit_2),
          itemBuilder: (context) => [
            for (final status in TicketStatus.values)
              if (status != ticket.status &&
                  (status != TicketStatus.closed || access.canClose(ticket)))
                PopupMenuItem(value: status, child: Text(_status(l, status))),
          ],
        ),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Iconsax.user),
        title: Text(l.supportCaseAssigned),
        subtitle: Text(
          ticket.assigneeId == null
              ? l.inboxTicketUnclaimed
              : ticket.assigneeId == access.actor.id
              ? l.inboxTicketMine
              : assignee?.isNotEmpty == true
              ? assignee!
              : l.inboxTicketAssigned,
        ),
      ),
      if (access.admin && ticket.status.isActive)
        OutlinedButton.icon(
          icon: const Icon(Iconsax.user_add),
          label: Text(l.supportCaseAssign),
          onPressed: _busy ? null : _pickAgent,
        ),
      if (number != null || ticket.orderId != null) ...[
        const Divider(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Iconsax.box),
          title: Text(
            number == null ? l.supportCaseOrder : l.chatOrderNumber(number),
          ),
          subtitle: ticket.orderId != null && _order == null
              ? Text(l.supportCaseOrderDetails)
              : null,
          trailing: ticket.orderId != null && _order == null
              ? const Icon(Icons.expand_more)
              : null,
          onTap: _busy || ticket.orderId == null || _order != null
              ? null
              : _loadOrder,
        ),
        if (_order case final order?) ..._orderDetails(order),
      ],
    ];
  }

  List<Widget> _orderDetails(SupportOrder order) {
    final l = _l;
    final status = switch (order.status) {
      'pending' => l.supportCaseOrderPending,
      'confirmed' => l.supportCaseOrderConfirmed,
      'preparing' => l.supportCaseOrderPreparing,
      'ready' => l.supportCaseOrderReady,
      'picked_up' => l.supportCaseOrderPickedUp,
      'in_transit' => l.supportCaseOrderTransit,
      'delivered' => l.supportCaseOrderDelivered,
      'cancelled' => l.supportCaseOrderCancelled,
      _ => null,
    };
    return [
      if (status != null)
        Text(status, style: Theme.of(context).textTheme.titleSmall),
      for (final item in order.items)
        Text(
          item.quantity == null ? item.name : '${item.quantity} × ${item.name}',
        ),
      if (order.total != null && order.currency != null)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l.supportCaseTotal),
          trailing: Text(
            NumberFormat.simpleCurrency(
              locale: l.localeName,
              name: order.currency,
            ).format(order.total),
          ),
        ),
    ];
  }
}
