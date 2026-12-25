import 'dart:async';

import 'package:flutter/material.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../core/whatsapp/whatsapp_repository.dart';

typedef _Template = Map<String, dynamic>;

/// Lists the approved templates of the number, then shows the chosen one as
/// the customer will read it before it is sent.
Future<void> showWhatsAppTemplates(
  BuildContext context,
  WhatsAppRepository repository,
  String thread,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => FractionallySizedBox(
    heightFactor: .85,
    child: _TemplateSheet(repository: repository, thread: thread),
  ),
);

class _TemplateSheet extends StatefulWidget {
  const _TemplateSheet({required this.repository, required this.thread});

  final WhatsAppRepository repository;
  final String thread;

  @override
  State<_TemplateSheet> createState() => _TemplateSheetState();
}

class _TemplateSheetState extends State<_TemplateSheet> {
  List<_Template>? _templates;
  String? _error;
  _Template? _chosen;
  final _values = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final controller in _values.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final result = await widget.repository.request(
      'conversations/${widget.thread}/templates',
    );
    if (!mounted) return;
    final items = result.data?['items'];
    setState(() {
      if (items is List) {
        _templates = items.whereType<_Template>().toList();
      } else {
        _error = 'Les modèles de ce numéro sont indisponibles pour le moment.';
      }
    });
  }

  void _choose(_Template template) {
    for (final controller in _values.values) {
      controller.dispose();
    }
    _values.clear();
    for (final name in template['variables'] as List? ?? const []) {
      _values['$name'] = TextEditingController()
        ..addListener(() => setState(() {}));
    }
    setState(() => _chosen = template);
  }

  String? _filled(Object? text) =>
      text?.toString().replaceAllMapped(RegExp(r'\{\{\s*(\w+)\s*\}\}'), (m) {
        final value = _values[m[1]]?.text.trim() ?? '';
        return value.isEmpty ? '{{${m[1]}}}' : value;
      });

  void _send() {
    final template = _chosen!;
    unawaited(
      widget.repository.send(
        widget.thread,
        template: {
          'name': template['name'],
          'language': template['language'],
          if (_values.isNotEmpty)
            'values': {
              for (final entry in _values.entries)
                entry.key: entry.value.text.trim(),
            },
        },
        preview: [
          for (final part in ['header', 'body', 'footer'])
            if (_filled(template[part]) case final text? when text.isNotEmpty)
              text,
        ].join('\n\n'),
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chosen = _chosen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 16, 8),
          child: Row(
            children: [
              if (chosen != null)
                IconButton(
                  tooltip: 'Retour aux modèles',
                  onPressed: () => setState(() => _chosen = null),
                  icon: const Icon(Icons.arrow_back),
                )
              else
                const SizedBox(width: 8),
              Expanded(
                child: Text(
                  chosen == null ? 'Envoyer un modèle' : _title(chosen),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: chosen == null ? _list(theme) : _detail(theme, chosen)),
      ],
    );
  }

  static String _title(_Template template) {
    final name = template['name'].toString().replaceAll('_', ' ').trim();
    return name.isEmpty
        ? 'Modèle'
        : '${name[0].toUpperCase()}${name.substring(1)}';
  }

  Widget _list(ThemeData theme) {
    final templates = _templates;
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(DesignTokens.spaceL),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: DesignTokens.spaceS),
              TextButton(
                onPressed: _load,
                child: Text(LocalizationHelper.of(context).retry),
              ),
            ],
          ),
        ),
      );
    }
    if (templates == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (templates.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(DesignTokens.spaceL),
          child: Text(
            'Aucun modèle approuvé sur ce numéro. Créez-en un dans Wattisend.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: DesignTokens.spaceL),
      itemCount: templates.length,
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 16),
      itemBuilder: (_, index) {
        final template = templates[index];
        final sendable = template['sendable'] == true;
        return ListTile(
          enabled: sendable,
          title: Text(_title(template)),
          subtitle: Text(
            sendable
                ? template['body'].toString()
                : 'À envoyer depuis Wattisend : ce modèle contient une image ou un bouton à compléter.',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Text(
            template['language'].toString(),
            style: theme.textTheme.labelSmall,
          ),
          onTap: () => _choose(template),
        );
      },
    );
  }

  Widget _detail(ThemeData theme, _Template template) {
    final colors = theme.colorScheme;
    final ready = _values.values.every((c) => c.text.trim().isNotEmpty);
    final buttons = (template['buttons'] as List? ?? const [])
        .map((label) => '$label')
        .where((label) => label.isNotEmpty);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      children: [
        for (final MapEntry(:key, :value) in _values.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              key: ValueKey('template-$key'),
              controller: value,
              maxLength: 1024,
              decoration: InputDecoration(
                labelText: int.tryParse(key) == null
                    ? key.replaceAll('_', ' ')
                    : 'Variable $key',
                counterText: '',
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        Text('Aperçu', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.primary,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_filled(template['header']) case final header?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    header,
                    style: TextStyle(
                      color: colors.onPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              Text(
                _filled(template['body']) ?? '',
                style: TextStyle(color: colors.onPrimary, height: 1.4),
              ),
              if (_filled(template['footer']) case final footer?)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    footer,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onPrimary.withValues(alpha: .75),
                    ),
                  ),
                ),
              for (final label in buttons)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Center(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: colors.onPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: ready ? _send : null,
          icon: const Icon(Icons.send_rounded),
          label: const Text('Envoyer le modèle'),
        ),
      ],
    );
  }
}
