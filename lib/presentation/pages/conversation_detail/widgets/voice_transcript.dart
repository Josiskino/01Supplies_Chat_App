import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/utils/localization_helper.dart';

/// Only an explicitly requested transcript is kept, in this cell's memory.
class VoiceTranscript extends StatefulWidget {
  const VoiceTranscript({
    required super.key,
    required this.resolve,
    required this.foreground,
  });
  final Future<String?> Function() resolve;
  final Color foreground;

  @override
  State<VoiceTranscript> createState() => _VoiceTranscriptState();
}

class _VoiceTranscriptState extends State<VoiceTranscript> {
  static const _channel = MethodChannel(
    'com.zeroonesupplies.chat/voice-transcription',
  );
  static int _nextId = 0;
  String? _request;
  String? _language;
  bool _available = false;
  bool _showing = false;
  bool _downloading = false;
  String? _text;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Localizations.localeOf(context).languageCode == 'fr'
        ? 'fr-FR'
        : 'en-US';
    if (language == _language) return;
    _language = language;
    _available = false;
    unawaited(_checkCapability(language));
  }

  Future<void> _checkCapability(String language) async {
    try {
      final ok = await _channel.invokeMethod<bool>('available', {
        'language': language,
      });
      if (mounted && language == _language && ok == true) {
        setState(() => _available = true);
      }
    } on MissingPluginException {
      // Not all engines implement file-only, on-device speech recognition.
    } on PlatformException {
      // The platform's recognizer isn't available for this language.
    }
  }

  Future<bool> _prepareModel(String id, String language) async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    final installed = await _channel.invokeMethod<bool>('installed', {
      'language': language,
    });
    if (!mounted || _request != id) return false;
    if (installed == true) return true;
    final strings = LocalizationHelper.of(context);
    final consent = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.voiceToolsModelTitle),
        content: Text(strings.voiceToolsModelNotice),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(strings.voiceToolsModelDownload),
          ),
        ],
      ),
    );
    if (!mounted || _request != id || consent != true) return false;
    setState(() => _downloading = true);
    final ready = await _channel.invokeMethod<bool>('download', {
      'id': id,
      'language': language,
    });
    if (ready != true) throw StateError('Speech pack unavailable');
    if (!mounted || _request != id) return false;
    setState(() => _downloading = false);
    return true;
  }

  Future<void> _toggle() async {
    if (_request != null) return;
    if (_text != null) {
      setState(() => _showing = !_showing);
      return;
    }
    final id = (++_nextId).toString();
    final language = _language!;
    setState(() => _request = id);
    String? text;
    var declined = false;
    try {
      if (!await _prepareModel(id, language)) {
        declined = true;
      } else if (mounted && _request == id) {
        final file = await widget.resolve();
        if (!mounted || _request != id) return;
        if (file != null && file.startsWith('/')) {
          text = (await _channel.invokeMethod<String>('transcribe', {
            'id': id,
            'language': language,
            'path': file,
          }))?.trim();
        }
      }
    } catch (_) {
      // Never fall back to a cloud recognizer or microphone input.
    }
    if (!mounted || _request != id) return;
    final downloadFailed = _downloading;
    setState(() {
      _request = null;
      _downloading = false;
      _text = text?.isNotEmpty == true ? text : null;
      _showing = _text != null;
    });
    if (_text == null && !declined) {
      final strings = LocalizationHelper.of(context);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            downloadFailed
                ? strings.voiceToolsModelFailed
                : strings.voiceToolsTranscriptFailed,
          ),
        ),
      );
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        setState(() => _available = false);
        unawaited(_checkCapability(language));
      }
    }
  }

  void _abort() {
    final id = _request;
    if (id == null) return;
    unawaited(_cancel(id));
    setState(() {
      _request = null;
      _downloading = false;
    });
  }

  Future<void> _cancel(String id) async {
    try {
      await _channel.invokeMethod<void>('cancel', {'id': id});
    } on MissingPluginException {
      // Detached engine.
    } on PlatformException {
      // The native task might already have finished.
    }
  }

  @override
  void dispose() {
    if (_request case final id?) unawaited(_cancel(id));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_available) return const SizedBox.shrink();
    final strings = LocalizationHelper.of(context);
    final waiting = _request != null;
    final label = _downloading
        ? strings.voiceToolsModelWorking
        : waiting
        ? strings.voiceToolsWorking
        : _text == null
        ? strings.voiceToolsTranscribe
        : _showing
        ? strings.voiceToolsHide
        : strings.voiceToolsShow;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_showing) ...[
          Text(
            strings.voiceToolsTranscriptLabel,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: widget.foreground.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: DesignTokens.spaceXs),
          Text(
            _text!,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: widget.foreground),
          ),
        ],
        Semantics(
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: waiting ? _abort : _toggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: DesignTokens.spaceS,
              ),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: DesignTokens.spaceS,
                children: [
                  if (_downloading)
                    SizedBox.square(
                      dimension: DesignTokens.iconXs,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: widget.foreground,
                      ),
                    ),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: widget.foreground,
                    ),
                  ),
                  if (waiting)
                    Icon(
                      Icons.close,
                      size: DesignTokens.iconXs,
                      semanticLabel: strings.cancel,
                      color: widget.foreground,
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
