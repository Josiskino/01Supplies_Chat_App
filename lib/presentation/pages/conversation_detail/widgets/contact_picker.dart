import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/providers/directory/directory_provider.dart';
import '../../../../core/providers/directory/shareable_contacts_provider.dart';
import '../../../../core/utils/chat_contact_message.dart';
import '../../../../core/utils/localization_helper.dart';
import '../../../../domain/entity/directory/contact_directory.dart';
import '../../../../domain/entity/directory/directory_contact_entity.dart';
import '../../../desktop/widgets/presence_avatar.dart';
import '../../../widgets/contacts/alphabet_index.dart';
import '../../../widgets/contacts/contact_kind_chip.dart';
import '../../../widgets/search/custom_search_bar.dart';

/// Asks which contact to send, then shows the card before it leaves: a number
/// sent to a customer cannot be taken back. `null` when nothing was chosen.
Future<ChatContact?> showContactPicker(BuildContext context) =>
    showModalBottomSheet<ChatContact>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(
        maxWidth: 640,
        maxHeight: MediaQuery.sizeOf(context).height * .92,
      ),
      builder: (_) => const ContactPicker(),
    );

List<String> _numbers(DirectoryContactEntity contact) => [
  for (final phone in contact.phones)
    if (ContactDirectory.phoneKey(phone) != null) ChatContact.phoneLabel(phone),
];

String _name(DirectoryContactEntity contact) =>
    contact.name.trim().isEmpty ? _numbers(contact).first : contact.name.trim();

/// The directory from A to Z, one row per person.
class ContactPicker extends ConsumerStatefulWidget {
  const ContactPicker({super.key});

  @override
  ConsumerState<ContactPicker> createState() => _ContactPickerState();
}

class _ContactPickerState extends ConsumerState<ContactPicker> {
  final _scroll = ScrollController();
  String _query = '';
  ContactKind? _kind;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      ref.read(directoryAccountsProvider.notifier).refreshIfStale();
      ref.read(directorySourcesProvider.notifier).refreshIfStale();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _choose(DirectoryContactEntity contact) async {
    FocusScope.of(context).unfocus();
    final card = await showModalBottomSheet<ChatContact>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (_) => _ContactPreview(contact: contact),
    );
    if (card != null && mounted) Navigator.of(context).pop(card);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final directory = ref.watch(shareableContactsProvider);
    final kind = _kind;
    final contacts = [
      for (final contact in ContactDirectory.filter(
        directory.contacts,
        query: _query,
      ))
        if (kind == null || contact.kinds.contains(kind)) contact,
    ];
    final failed = kind == null
        ? directory.unavailable.isNotEmpty
        : directory.unavailable.contains(kind);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          Text(
            l10n.contactCardTitle,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: DesignTokens.spaceM),
          CustomSearchBar(
            hintText: l10n.contactsSearchHint,
            onChanged: (query) {
              setState(() => _query = query);
              _toTop();
            },
          ),
          _KindFilter(
            selected: kind,
            onChanged: (value) {
              setState(() => _kind = value);
              _toTop();
            },
          ),
          SizedBox(
            height: 2,
            child: directory.isLoading
                ? const LinearProgressIndicator(minHeight: 2)
                : null,
          ),
          if (failed && !directory.isLoading)
            TextButton.icon(
              onPressed: () {
                ref.invalidate(directoryAccountsProvider);
                ref.read(directorySourcesProvider.notifier).refresh();
              },
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(
                '${l10n.contactsPartialNotice([for (final kind in directory.unavailable) contactKindLabel(l10n, kind)].join(', '))} · ${l10n.retry}',
              ),
            ),
          Expanded(
            child: contacts.isEmpty
                ? Center(
                    child: directory.isLoading
                        ? const CircularProgressIndicator()
                        : Text(
                            _query.trim().isEmpty
                                ? l10n.composeToolsNoContact
                                : l10n.contactsNoResultTitle,
                          ),
                  )
                : _AlphabeticalList(
                    contacts: contacts,
                    controller: _scroll,
                    // A search is already short, and its keyboard leaves no
                    // room for the letters.
                    showIndex: _query.trim().isEmpty,
                    onTap: _choose,
                  ),
          ),
        ],
      ),
    );
  }
}

class _KindFilter extends StatelessWidget {
  const _KindFilter({required this.selected, required this.onChanged});

  final ContactKind? selected;
  final ValueChanged<ContactKind?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    String label(ContactKind? kind) => switch (kind) {
      null => l10n.contactsFilterAll,
      ContactKind.client => l10n.contactsFilterClients,
      ContactKind.driver => l10n.contactsFilterDrivers,
      ContactKind.vendor => l10n.contactsFilterVendors,
      ContactKind.wattisend => l10n.contactsKindWattisend,
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          for (final kind in const [
            null,
            ContactKind.client,
            ContactKind.driver,
            ContactKind.vendor,
            ContactKind.wattisend,
          ])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Semantics(
                button: true,
                selected: kind == selected,
                child: Material(
                  key: ValueKey('contact-picker-${kind?.name ?? 'all'}'),
                  color: kind == selected ? colors.primary : Colors.transparent,
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: kind == selected
                          ? colors.primary
                          : colors.onSurface.withValues(alpha: 0.16),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onChanged(kind),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      child: Text(
                        label(kind),
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: kind == selected
                              ? colors.onPrimary
                              : colors.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Rows and letters have a fixed height, so that a letter leads exactly to
/// its section without building everything above it.
class _AlphabeticalList extends StatelessWidget {
  const _AlphabeticalList({
    required this.contacts,
    required this.controller,
    required this.showIndex,
    required this.onTap,
  });

  final List<DirectoryContactEntity> contacts;
  final ScrollController controller;
  final bool showIndex;
  final ValueChanged<DirectoryContactEntity> onTap;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final rowExtent = 28 + scaler.scale(38);
    final headerExtent = 12 + scaler.scale(16);
    // A letter, or a contact.
    final items = <Object>[];
    final sections = <String, double>{};
    var offset = 0.0;
    for (final contact in contacts) {
      final letter = ContactDirectory.initial(contact.name);
      if (!sections.containsKey(letter)) {
        sections[letter] = offset;
        items.add(letter);
        offset += headerExtent;
      }
      items.add(contact);
      offset += rowExtent;
    }
    final theme = Theme.of(context);
    final list = ListView.builder(
      controller: controller,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      itemCount: items.length,
      itemExtentBuilder: (index, _) => index >= items.length
          ? null
          : items[index] is String
          ? headerExtent
          : rowExtent,
      itemBuilder: (context, index) => switch (items[index]) {
        final DirectoryContactEntity contact => _PickerRow(
          key: ValueKey(contact.key),
          contact: contact,
          endInset: showIndex ? AlphabetIndex.width : DesignTokens.spaceL,
          onTap: () => onTap(contact),
        ),
        final letter => Container(
          key: ValueKey('contact-section-$letter'),
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsets.symmetric(horizontal: DesignTokens.spaceL),
          color: theme.colorScheme.onSurface.withValues(alpha: 0.05),
          child: Text(
            '$letter',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: DesignTokens.getTextColorWithOpacity(context, 0.6),
            ),
          ),
        ),
      },
    );
    if (!showIndex) return list;
    return Stack(
      children: [
        list,
        PositionedDirectional(
          top: 0,
          bottom: MediaQuery.paddingOf(context).bottom,
          end: 0,
          child: AlphabetIndex(
            available: sections.keys.toSet(),
            onLetter: (letter) {
              if (!controller.hasClients) return;
              final position = controller.position;
              controller.jumpTo(
                sections[letter]!.clamp(0.0, position.maxScrollExtent),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    super.key,
    required this.contact,
    required this.endInset,
    required this.onTap,
  });

  final DirectoryContactEntity contact;
  final double endInset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final numbers = _numbers(contact);
    final named = contact.name.trim().isNotEmpty;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: DesignTokens.spaceL,
          end: endInset,
        ),
        child: Row(
          children: [
            PresenceAvatar(
              name: _name(contact),
              avatarUrl: contact.avatarUrl,
              size: 44,
            ),
            const SizedBox(width: DesignTokens.spaceM),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _name(contact),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: 16,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (named || numbers.length > 1)
                    Text(
                      numbers.length > 1
                          ? LocalizationHelper.of(
                              context,
                            ).contactCardNumbers(numbers.length)
                          : numbers.single,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        height: 1.35,
                        color: DesignTokens.getTextColorWithOpacity(
                          context,
                          0.58,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: DesignTokens.spaceS),
            _Kinds(contact),
          ],
        ),
      ),
    );
  }
}

class _Kinds extends StatelessWidget {
  const _Kinds(this.contact, {this.direction = Axis.vertical});

  final DirectoryContactEntity contact;
  final Axis direction;

  @override
  Widget build(BuildContext context) => Flex(
    direction: direction,
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    spacing: 4,
    children: [
      for (final kind in ContactKind.values)
        if (contact.kinds.contains(kind)) ContactKindChip(kind: kind),
    ],
  );
}

/// The card as it is about to leave, with the number to send when the person
/// has several.
class _ContactPreview extends StatefulWidget {
  const _ContactPreview({required this.contact});

  final DirectoryContactEntity contact;

  @override
  State<_ContactPreview> createState() => _ContactPreviewState();
}

class _ContactPreviewState extends State<_ContactPreview> {
  late final _all = _numbers(widget.contact);
  late String _number = _all.first;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final muted = DesignTokens.getTextColorWithOpacity(context, 0.58);
    final name = _name(widget.contact);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PresenceAvatar(
              name: name,
              avatarUrl: widget.contact.avatarUrl,
              size: 76,
            ),
            const SizedBox(height: DesignTokens.spaceM),
            Text(
              name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (_all.length == 1 && name != _number)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _number,
                  style: theme.textTheme.bodyLarge?.copyWith(color: muted),
                ),
              ),
            const SizedBox(height: DesignTokens.spaceS),
            _Kinds(widget.contact, direction: Axis.horizontal),
            if (_all.length > 1) ...[
              const SizedBox(height: DesignTokens.spaceL),
              Text(
                l10n.contactCardChooseNumber,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
              RadioGroup<String>(
                groupValue: _number,
                onChanged: (value) => setState(() => _number = value!),
                child: Column(
                  children: [
                    for (final number in _all)
                      RadioListTile<String>(
                        value: number,
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(number, style: theme.textTheme.bodyLarge),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: DesignTokens.spaceL),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => Navigator.of(context).pop(
                  ChatContact(
                    name: ChatContact.cleanName(name),
                    phones: [_number],
                  ),
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                icon: const Icon(Icons.send_rounded, size: 19),
                label: Text(l10n.chatLocationSend),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
