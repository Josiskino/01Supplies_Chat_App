import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax/iconsax.dart';

import '../../../core/calls/agent_calls.dart';
import '../../../core/platform/app_platform.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../core/whatsapp/whatsapp_call.dart';
import '../../../core/whatsapp/whatsapp_incoming.dart';
import '../../../core/whatsapp/whatsapp_phone_calls.dart';
import '../../../core/whatsapp/whatsapp_repository.dart';
import '../../desktop/widgets/presence_avatar.dart';
import '../call/call_screen.dart' show RoundCallButton;
import '../call/widgets/call_backdrop.dart';
import '../calls/widgets/agent_call_widgets.dart';

/// Opens a small window that says whether [customer] can be called, then
/// places the call.
///
/// A customer who has not allowed calls is asked at once: the tap on the
/// phone is the request.
Future<void> startWhatsAppCall(
  BuildContext context,
  WidgetRef ref,
  WhatsAppRepository repository,
  String thread,
  String customer,
) async {
  final call = await showDialog<bool>(
    context: context,
    builder: (_) => _CallDialog(
      repository: repository,
      thread: thread,
      customer: customer,
      busy: ref.read(agentCallsProvider).active != null,
    ),
  );
  if (call != true || !context.mounted) return;
  if (!await prepareCallMicrophone(context, ref) || !context.mounted) return;
  final placed = WhatsAppCall(repository, thread);
  if (ref.read(whatsAppPhoneCallsProvider) case final phone?) {
    CarriedCall(phone, placed, name: customer);
  }
  await Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => WhatsAppCallScreen(call: placed, customer: customer),
    ),
  );
  // The call takes its place in the conversation and in the Calls tab.
  unawaited(repository.sync(thread));
  unawaited(repository.refresh());
}

class _CallDialog extends StatefulWidget {
  const _CallDialog({
    required this.repository,
    required this.thread,
    required this.customer,
    required this.busy,
  });

  final WhatsAppRepository repository;
  final String thread;
  final String customer;

  /// Another 01 Chat call is running.
  final bool busy;

  @override
  State<_CallDialog> createState() => _CallDialogState();
}

class _CallDialogState extends State<_CallDialog> {
  Map<String, dynamic>? _permission;
  String? _message;
  bool _requesting = false;
  bool _requested = false;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    if (widget.busy) {
      _message = 'Un appel est déjà en cours.';
      return;
    }
    if (widget.repository.thread(widget.thread)?.info['mine'] != true) {
      _message = 'Prenez d’abord la main sur la conversation pour appeler.';
      return;
    }
    final result = await widget.repository.request(
      'conversations/${widget.thread}/call-permission',
    );
    if (!mounted) return;
    setState(() {
      _permission = result.data;
      if (_permission == null) {
        _message = 'Vérification impossible. Réessayez dans un instant.';
      } else if (_permission!['reason'] case final String reason) {
        _message = _reason(reason);
      }
    });
    if (_canRequest) await _request();
  }

  bool get _canCall => _message == null && _permission?['can_call'] == true;

  bool get _canRequest =>
      _message == null && !_canCall && _permission?['can_request'] == true;

  static String _reason(String code) => switch (code) {
    'CALL_NOT_ELIGIBLE' =>
      'Les appels ne sont pas encore activés sur ce numéro WhatsApp Business.',
    'CALLING_SIP_ENABLED' =>
      'Ce numéro WhatsApp est déjà relié à un autre système téléphonique.',
    _ => 'Les appels WhatsApp sont indisponibles pour le moment.',
  };

  Future<void> _request() async {
    setState(() => _requesting = true);
    final refusal = await widget.repository.act(
      widget.thread,
      'call_permission',
    );
    if (!mounted) return;
    setState(() {
      _requesting = false;
      _requested = refusal == null;
      _message = refusal == null
          ? 'Demande envoyée. Vous pourrez appeler dès que ${widget.customer} aura accepté dans WhatsApp.'
          : 'La demande n’est pas partie. Réessayez dans un instant.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final permission = _permission;
    final canCall = _canCall;
    final checking = _message == null && permission == null;
    final text =
        _message ??
        (checking
            ? 'Vérification…'
            : canCall
            ? 'Appeler ${widget.customer} sur WhatsApp ?'
            : _requesting
            ? '${widget.customer} n’a pas encore autorisé vos appels. Envoi de la demande…'
            : permission?['status'] == 'pending'
            ? 'Une demande a déjà été envoyée récemment. Vous pourrez appeler dès que ${widget.customer} aura accepté dans WhatsApp.'
            : 'WhatsApp ne permet pas d’appeler ce client pour le moment.');
    return AlertDialog(
      icon: Icon(
        _requested ? Icons.check_circle_outline : Iconsax.call,
        color: theme.colorScheme.primary,
      ),
      title: const Text('Appel WhatsApp'),
      content: Text(text, textAlign: TextAlign.center),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(canCall ? LocalizationHelper.of(context).cancel : 'OK'),
        ),
        if (canCall)
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Appeler'),
          ),
      ],
    );
  }
}

/// The call, with the look of the 01 Chat calls.
class WhatsAppCallScreen extends StatefulWidget {
  const WhatsAppCallScreen({
    super.key,
    required this.call,
    required this.customer,
    this.owned = true,
  });

  final WhatsAppCall call;
  final String customer;

  /// The screen starts the call and ends it with itself. An answered call
  /// lives without a screen: it may start on the lock screen.
  final bool owned;

  @override
  State<WhatsAppCallScreen> createState() => _WhatsAppCallScreenState();
}

class _WhatsAppCallScreenState extends State<WhatsAppCallScreen> {
  Timer? _clock;
  bool _leaving = false;
  final _seed = DateTime.now().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    widget.call.addListener(_changed);
    if (widget.owned) {
      unawaited(widget.call.start());
    } else if (widget.call.isOver) {
      scheduleMicrotask(_changed);
    }
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    widget.call.removeListener(_changed);
    if (widget.owned) widget.call.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (!widget.call.isOver || _leaving) return;
    _leaving = true;
    // Long enough to read why it ended.
    Timer(Duration(seconds: widget.call.ending == null ? 0 : 3), () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = LocalizationHelper.of(context);
    final call = widget.call;
    final since = call.connectedAt;
    final elapsed = since == null
        ? Duration.zero
        : DateTime.now().difference(since);
    final clock =
        '${elapsed.inMinutes.toString().padLeft(2, '0')}:${(elapsed.inSeconds % 60).toString().padLeft(2, '0')}';
    final status = switch (call.phase) {
      WhatsAppCallPhase.preparing =>
        call.incoming ? l.callConnecting : l.callPlacing,
      WhatsAppCallPhase.ringing => l.callStatusRinging,
      WhatsAppCallPhase.connecting => l.callConnecting,
      WhatsAppCallPhase.active => clock,
      WhatsAppCallPhase.ended => call.ending ?? 'Appel terminé.',
    };
    return PopScope(
      canPop: call.isOver,
      child: Theme(
        data: ThemeData.dark(),
        child: Scaffold(
          backgroundColor: const Color(0xFF07070A),
          body: CallBackdrop(
            seed: _seed,
            child: SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PresenceAvatar(name: widget.customer, size: 112),
                          const SizedBox(height: 24),
                          Text(
                            widget.customer,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'WhatsApp',
                            style: TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 16),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32),
                            child: Text(
                              status,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!call.isOver)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RoundCallButton(
                            icon: call.muted ? Icons.mic_off : Icons.mic,
                            label: call.muted ? l.callUnmute : l.callMute,
                            selected: call.muted,
                            onPressed: call.toggleMuted,
                          ),
                          RoundCallButton(
                            icon: Icons.call_end,
                            label: l.callHangUp,
                            color: Colors.red,
                            size: 72,
                            onPressed: call.hangUp,
                          ),
                          if (!AppPlatform.current.isDesktop)
                            RoundCallButton(
                              icon: call.speaker
                                  ? Icons.volume_up
                                  : Icons.hearing,
                              label: call.speaker
                                  ? l.callEarpiece
                                  : l.callSpeaker,
                              selected: call.speaker,
                              onPressed: call.toggleSpeaker,
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
