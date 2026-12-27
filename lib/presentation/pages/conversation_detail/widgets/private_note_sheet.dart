import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../core/providers/messaging/thread_snapshot_store.dart';
import '../../../../core/utils/localization_helper.dart';

/// A separate encrypted editor. Notes never enter the message composer, draft
/// store, forwarding pipeline, cloud search or push previews.
class PrivateNoteSheet extends StatefulWidget {
  const PrivateNoteSheet({
    super.key,
    required this.owner,
    required this.thread,
  });
  final String owner;
  final String thread;

  @override
  State<PrivateNoteSheet> createState() => _PrivateNoteSheetState();
}

class _PrivateNoteSheetState extends State<PrivateNoteSheet> {
  static const _storage = FlutterSecureStorage();
  final _text = TextEditingController();
  String get _key =>
      'chat_note_v1.${ThreadSnapshotStore.playbackScope(widget.owner, widget.thread)}';
  bool _loading = true;
  bool _saving = false;
  bool _error = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final value = await _storage.read(key: _key);
      if (!mounted) return;
      _text.text = value ?? '';
      setState(() => _loading = false);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _save() async {
    if (_saving || _loading) return;
    setState(() => _saving = true);
    try {
      final value = _text.text.trim();
      if (value.isEmpty) {
        await _storage.delete(key: _key);
      } else {
        await _storage.write(key: _key, value: value);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = LocalizationHelper.of(context);
    final t = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.threadToolsNote, style: t.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(l.threadToolsPrivate, style: t.textTheme.bodySmall),
            const SizedBox(height: 14),
            if (_error)
              Text(
                l.threadToolsSaveFailed,
                style: TextStyle(color: t.colorScheme.error),
              ),
            if (_loading && !_error) const LinearProgressIndicator(),
            if (!_loading) ...[
              TextField(
                controller: _text,
                autofocus: true,
                enabled: !_saving,
                minLines: 3,
                maxLines: 7,
                maxLength: 2000,
                decoration: InputDecoration(
                  hintText: l.threadToolsNote,
                  border: const OutlineInputBorder(),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Text(l.cancel),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.lock_outline, size: 16),
                    label: Text(l.threadToolsSave),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
