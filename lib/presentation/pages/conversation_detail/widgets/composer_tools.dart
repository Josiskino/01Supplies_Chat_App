import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/providers/directory/directory_provider.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../../domain/entity/directory/contact_directory.dart';
import '../../../widgets/search/custom_search_bar.dart';

/// Apply an insertion to the selection captured before a sheet took focus.
TextEditingValue insertDraft(
  TextEditingValue value,
  String text, {
  bool wrap = false,
}) {
  final selection = value.selection;
  final start = selection.isValid ? selection.start : value.text.length;
  final end = selection.isValid ? selection.end : start;
  final selected = value.text.substring(start, end);
  final inserted = wrap ? '$text$selected$text' : text;
  return TextEditingValue(
    text: value.text.replaceRange(start, end, inserted),
    selection: TextSelection.collapsed(
      offset:
          start + (wrap && selected.isEmpty ? text.length : inserted.length),
    ),
  );
}

List<({String command, String body})> _replies(AppLocalizations l10n) => [
  (command: l10n.composeToolsHelloKey, body: l10n.composeToolsHello),
  (command: l10n.composeToolsOrderKey, body: l10n.composeToolsOrder),
  (command: l10n.composeToolsAddressKey, body: l10n.composeToolsAddress),
  (command: l10n.composeToolsDelayKey, body: l10n.composeToolsDelay),
  (command: l10n.composeToolsThanksKey, body: l10n.composeToolsThanks),
];

/// A command is only recognized at the beginning of a draft or a new line.
/// A URL, a fraction or an ordinary sentence can never trigger this menu.
class ComposerSuggestions extends StatelessWidget {
  const ComposerSuggestions({
    super.key,
    required this.value,
    required this.onPick,
  });

  final TextEditingValue value;
  final ValueChanged<TextEditingValue> onPick;

  @override
  Widget build(BuildContext context) {
    final text = value.text;
    final start = text.lastIndexOf('\n') + 1;
    final query = text.substring(start).toLowerCase();
    if (!query.startsWith('/') ||
        (value.selection.isValid && value.selection.start != text.length)) {
      return const SizedBox.shrink();
    }
    final l10n = LocalizationHelper.of(context);
    final replies = _replies(
      l10n,
    ).where((reply) => reply.command.startsWith(query)).toList();
    if (replies.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final available = (media.size.height - media.viewInsets.bottom).clamp(
      0,
      800,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: available * 0.30),
      child: ListView.builder(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: replies.length,
        itemBuilder: (context, index) {
          final reply = replies[index];
          return ListTile(
            dense: true,
            title: Text(
              reply.command,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            subtitle: Text(
              reply.body,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => onPick(
              insertDraft(
                value.copyWith(
                  selection: TextSelection(
                    baseOffset: start,
                    extentOffset: text.length,
                  ),
                ),
                reply.body,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Only the explicitly chosen contact detail is inserted. Sending remains
/// a separate action, so no other phone number or private note is shared.
class ComposerContactSheet extends ConsumerStatefulWidget {
  const ComposerContactSheet({super.key});

  @override
  ConsumerState<ComposerContactSheet> createState() =>
      _ComposerContactSheetState();
}

class _ComposerContactSheetState extends ConsumerState<ComposerContactSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final directory = ref.watch(contactDirectoryProvider);
    final contacts = ContactDirectory.filter(directory.contacts, query: _query);
    final rows = [
      for (final contact in contacts)
        for (final detail in {...contact.phones, ?contact.email})
          if (detail.trim().isNotEmpty)
            (name: contact.name, detail: detail.trim()),
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          children: [
            CustomSearchBar(
              hintText: l10n.contactsSearchHint,
              onChanged: (query) => setState(() => _query = query),
            ),
            Padding(
              padding: const EdgeInsets.all(DesignTokens.spaceM),
              child: Text(
                l10n.composeToolsContactHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: directory.isLoading
                          ? const CircularProgressIndicator()
                          : directory.unavailable.isNotEmpty
                          ? TextButton(
                              onPressed: () => ref
                                  .read(directorySourcesProvider.notifier)
                                  .refresh(),
                              child: Text(l10n.retry),
                            )
                          : Text(l10n.composeToolsNoContact),
                    )
                  : ListView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        return ListTile(
                          leading: Icon(
                            row.detail.contains('@')
                                ? Icons.alternate_email
                                : Icons.phone_outlined,
                          ),
                          title: Text(
                            row.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(row.detail),
                          onTap: () => Navigator.of(
                            context,
                          ).pop('${row.name}\n${row.detail}'),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
