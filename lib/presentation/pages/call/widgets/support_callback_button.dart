import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supplies_calls/support.dart';

import '../../../../core/calls/agent_calls.dart';
import '../../../../core/constants/app_ui_route.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../calls/widgets/agent_call_widgets.dart';

/// Whether this account may call the customer of a support thread back.
bool supportCallbackAvailable(WidgetRef ref, {required bool eligible}) =>
    eligible &&
    ref.watch(supportCallsEnabledProvider) &&
    ref.watch(agentCallsProvider.select((s) => s.callsEnabled));

/// [supportCallbackAvailable] for a callback, outside of a build: the
/// current value is read once, without listening.
bool supportCallbackAvailableNow(WidgetRef ref, {required bool eligible}) =>
    eligible &&
    ref.read(supportCallsEnabledProvider) &&
    ref.read(agentCallsProvider).callsEnabled;

/// Calls the customer of [conversationId] back, then opens the call screen.
///
/// An ongoing call is shown again rather than replaced.
Future<void> startSupportCallback(
  BuildContext context,
  WidgetRef ref,
  String conversationId,
) async {
  final calls = ref.read(agentCallsProvider);
  final router = GoRouter.of(context);
  if (calls.active?.isActive != true) {
    if (!await prepareCallMicrophone(context, ref)) return;
    unawaited(ref.read(agentCallActionsProvider).callback(conversationId));
  }
  unawaited(router.push(AppUiRoute.call));
}

class SupportCallbackButton extends ConsumerWidget {
  const SupportCallbackButton({
    required this.conversationId,
    required this.eligible,
    super.key,
  });
  final String conversationId;
  final bool eligible;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!supportCallbackAvailable(ref, eligible: eligible)) {
      return const SizedBox.shrink();
    }
    return IconButton(
      tooltip: LocalizationHelper.of(context).callCallbackTooltip,
      icon: const Icon(Icons.phone_outlined),
      onPressed: () => startSupportCallback(context, ref, conversationId),
    );
  }
}
