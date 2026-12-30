import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/whatsapp/whatsapp_call.dart';
import '../../../core/whatsapp/whatsapp_incoming.dart';
import '../../../core/whatsapp/whatsapp_store.dart';
import '../../desktop/widgets/presence_avatar.dart';
import '../../widgets/common/push_navigation.dart';
import '../calls/widgets/agent_call_widgets.dart';
import 'whatsapp_call_screen.dart';

/// Shows, over any screen, the customers who call on WhatsApp, and opens the
/// call once it is answered, here or from the phone.
class WhatsAppIncomingHost extends ConsumerStatefulWidget {
  const WhatsAppIncomingHost({
    super.key,
    required this.router,
    required this.child,
  });

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<WhatsAppIncomingHost> createState() =>
      _WhatsAppIncomingHostState();
}

class _WhatsAppIncomingHostState extends ConsumerState<WhatsAppIncomingHost> {
  late final WhatsAppIncoming _incoming;

  /// The call whose screen was opened.
  WhatsAppCall? _shown;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _incoming = ref.read(whatsAppIncomingProvider)..addListener(_changed);
    // A cold start leaves the first screen before the call can be shown.
    widget.router.routerDelegate.addListener(_moved);
    scheduleMicrotask(_open);
  }

  @override
  void dispose() {
    _incoming.removeListener(_changed);
    widget.router.routerDelegate.removeListener(_moved);
    super.dispose();
  }

  void _moved() => scheduleMicrotask(_open);

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _open();
  }

  void _open() {
    final call = _incoming.current;
    if (!mounted || call == null || identical(call, _shown)) return;
    final navigator = widget.router.routerDelegate.navigatorKey.currentState;
    if (navigator == null ||
        !canOpenPushedConversation(currentRouterLocation(widget.router))) {
      return;
    }
    _shown = call;
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => WhatsAppCallScreen(
            call: call,
            customer: _incoming.customer,
            owned: false,
          ),
        ),
      ),
    );
  }

  Future<void> _answer(WhatsAppRow call) async {
    if (_asking) return;
    setState(() => _asking = true);
    try {
      final context = widget.router.routerDelegate.navigatorKey.currentContext;
      if (context == null || !await prepareCallMicrophone(context, ref)) return;
      _incoming.answer(
        call['id'] as String,
        name: WhatsAppIncoming.nameOf(call),
      );
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final calls = _incoming.calls;
    return Stack(
      children: [
        widget.child,
        if (calls.isNotEmpty)
          Positioned.fill(
            child: SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // More would hide the screen: the oldest first.
                        for (final call in calls.take(3))
                          Padding(
                            key: ValueKey('whatsapp-call-${call['id']}'),
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _IncomingCall(
                              call: call,
                              onAnswer: _asking ? null : () => _answer(call),
                              onIgnore: () =>
                                  _incoming.ignore(call['id'] as String),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _IncomingCall extends StatelessWidget {
  const _IncomingCall({
    required this.call,
    required this.onAnswer,
    required this.onIgnore,
  });

  final WhatsAppRow call;
  final VoidCallback? onAnswer;
  final VoidCallback onIgnore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = WhatsAppIncoming.nameOf(call);
    final phone = '+${call['phone'] ?? ''}';
    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        color: theme.colorScheme.surfaceContainerHigh,
        elevation: 8,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  PresenceAvatar(name: name, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          name == phone || phone == '+'
                              ? 'Appel WhatsApp'
                              : 'Appel WhatsApp · $phone',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onIgnore,
                      child: const Text('Ignorer'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onAnswer,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1E8E4E),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.call, size: 20),
                      label: const Text('Répondre'),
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
