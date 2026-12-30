import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/utils/localization_helper.dart';
import '../../shared/models/conversation_view_data.dart';

/// A customer is waiting for a person: the only thing this yellow ever says,
/// here as in Wattisend.
const waitingFill = Color(0xFFFFC02E);
const onWaiting = Color(0xFF2B1B00);

Color waitingInk(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFFD98A)
    : const Color(0xFF7A4B00);

String waitLabel(AppLocalizations l10n, DateTime since) {
  final minutes = math.max(0, DateTime.now().difference(since).inMinutes);
  return switch (minutes) {
    < 60 => l10n.waitingMinutes(minutes),
    < 1440 => l10n.waitingHours(minutes ~/ 60),
    _ => l10n.waitingDays(minutes ~/ 1440),
  };
}

/// Builds again every half minute: a wait gets longer without anything coming
/// from the server.
class _Passing extends StatefulWidget {
  const _Passing({required this.builder});

  final WidgetBuilder builder;

  @override
  State<_Passing> createState() => _PassingState();
}

class _PassingState extends State<_Passing> {
  late final Timer _clock = Timer.periodic(
    const Duration(seconds: 30),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// In the place of the hour, on the row of a customer nobody answers.
class WaitingLabel extends StatelessWidget {
  const WaitingLabel({super.key, required this.since, required this.style});

  final DateTime since;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => _Passing(
    builder: (context) {
      final l10n = LocalizationHelper.of(context);
      final wait = waitLabel(l10n, since);
      return Semantics(
        label: l10n.waitingSemantics(wait),
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: waitingFill,
            borderRadius: BorderRadius.all(Radius.circular(99)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.back_hand_outlined,
                  size: 12,
                  color: onWaiting,
                ),
                const SizedBox(width: 4),
                Text(
                  wait,
                  maxLines: 1,
                  style: style.copyWith(
                    color: onWaiting,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// The customers the assistant left to the team, pinned above the list: a card
/// leaves only once somebody has taken the conversation.
class WaitingCustomers extends StatelessWidget {
  const WaitingCustomers({
    super.key,
    required this.customers,
    required this.onOpen,
  });

  /// The longest wait first.
  final List<ConversationListItemData> customers;
  final ValueChanged<ConversationListItemData> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Padding(
        padding: const EdgeInsets.only(bottom: DesignTokens.spaceM),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.spaceL,
                vertical: DesignTokens.spaceS,
              ),
              child: Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  l10n.waitingCustomers(customers.length),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: waitingInk(context),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            LayoutBuilder(
              builder: (context, box) {
                final full = box.maxWidth - DesignTokens.spaceL * 2;
                // The next card shows its edge: there is more to the right.
                final width = customers.length == 1
                    ? full
                    : math.min(full * .82, 340.0);
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: DesignTokens.spaceL,
                  ),
                  child: Row(
                    spacing: DesignTokens.spaceS,
                    children: [
                      for (final customer in customers)
                        SizedBox(
                          key: ValueKey('waiting-${customer.id}'),
                          width: width,
                          child: _WaitingCard(
                            customer: customer,
                            onOpen: () => onOpen(customer),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _WaitingCard extends StatelessWidget {
  const _WaitingCard({required this.customer, required this.onOpen});

  final ConversationListItemData customer;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final l10n = LocalizationHelper.of(context);
    return Material(
      color: waitingFill,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(DesignTokens.spaceL),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: DesignTokens.spaceXs,
            children: [
              Row(
                spacing: DesignTokens.spaceS,
                children: [
                  Expanded(
                    child: Text(
                      customer.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.titleLarge?.copyWith(
                        color: onWaiting,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  _Passing(
                    builder: (_) => Text(
                      waitLabel(l10n, customer.waitingSince!),
                      style: theme.titleSmall?.copyWith(
                        color: onWaiting,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                spacing: DesignTokens.spaceM,
                children: [
                  Expanded(
                    child: Text(
                      customer.preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.bodyMedium?.copyWith(color: onWaiting),
                    ),
                  ),
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.all(Radius.circular(99)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: DesignTokens.spaceS,
                      ),
                      child: Text(
                        l10n.waitingAnswer,
                        style: theme.labelLarge?.copyWith(
                          color: onWaiting,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
