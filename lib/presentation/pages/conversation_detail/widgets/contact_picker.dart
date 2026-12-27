import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../../widgets/profile_photo/tappable_avatar.dart';
import '../../../widgets/search/custom_search_bar.dart';

/// Asks which contacts to send, then shows them before they leave: a number
/// sent to a customer cannot be taken back. `null` when nothing was chosen.
Future<List<ChatContact>?> showContactPicker(BuildContext context) =>
    showModalBottomSheet<List<ChatContact>>(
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

/// The directory from A to Z, one row per person. A tap shows one card, a long
/// press starts picking several.
class ContactPicker extends ConsumerStatefulWidget {
  const ContactPicker({super.key});

  @override
  ConsumerState<ContactPicker> createState() => _ContactPickerState();
}

class _ContactPickerState extends ConsumerState<ContactPicker> {
  final _scroll = ScrollController();
  String _query = '';
  ContactKind? _kind;

  /// Kept while searching and filtering, in the order they were picked.
  final _selected = <String, DirectoryContactEntity>{};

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

  void _toggle(DirectoryContactEntity contact) => setState(() {
    if (_selected.remove(contact.key) == null) {
      _selected[contact.key] = contact;
    }
  });

  void _startSelection(DirectoryContactEntity contact) {
    HapticFeedback.mediumImpact();
    _toggle(contact);
  }

  Future<void> _review(List<DirectoryContactEntity> contacts) async {
    FocusScope.of(context).unfocus();
    final cards = await showModalBottomSheet<List<ChatContact>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (_) => contacts.length == 1
          ? _ContactPreview(contact: contacts.single)
          : _ContactsReview(contacts: contacts),
    );
    if (cards != null && mounted) Navigator.of(context).pop(cards);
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
          _PickerTitle(
            selected: _selected.length,
            onCancel: () => setState(_selected.clear),
          ),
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
                    selected: _selected.isEmpty ? null : _selected.keys.toSet(),
                    onTap: (contact) => _selected.isEmpty
                        ? _review([contact])
                        : _toggle(contact),
                    onLongPress: (contact) => _selected.isEmpty
                        ? _startSelection(contact)
                        : _toggle(contact),
                  ),
          ),
          if (_selected.isNotEmpty)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: _SendButton(
                  label: l10n.contactCardSendCount(_selected.length),
                  onPressed: () => _review(_selected.values.toList()),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PickerTitle extends StatelessWidget {
  const _PickerTitle({required this.selected, required this.onCancel});

  final int selected;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    return SizedBox(
      width: double.infinity,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(
            selected == 0
                ? l10n.contactCardTitle
                : l10n.contactCardSelected(selected),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (selected > 0)
            PositionedDirectional(
              start: 6,
              child: IconButton(
                tooltip: l10n.cancel,
                onPressed: onCancel,
                icon: Icon(Icons.close, color: theme.colorScheme.onSurface),
              ),
            ),
        ],
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
    icon: const Icon(Icons.send_rounded, size: 19),
    label: Text(label),
  );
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
class _AlphabeticalList extends StatefulWidget {
  const _AlphabeticalList({
    required this.contacts,
    required this.controller,
    required this.showIndex,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final List<DirectoryContactEntity> contacts;
  final ScrollController controller;
  final bool showIndex;

  /// Keys of the picked contacts, null when nobody is being picked.
  final Set<String>? selected;
  final ValueChanged<DirectoryContactEntity> onTap;
  final ValueChanged<DirectoryContactEntity> onLongPress;

  @override
  State<_AlphabeticalList> createState() => _AlphabeticalListState();
}

class _AlphabeticalListState extends State<_AlphabeticalList> {
  /// The letter touched last and where it led. The last sections cannot reach
  /// the top of the list: the touched letter still is the current one.
  (String, double)? _touched;

  void _goTo(String letter, double offset) {
    final controller = widget.controller;
    if (!controller.hasClients) return;
    final target = offset.clamp(0.0, controller.position.maxScrollExtent);
    _touched = (letter, target);
    controller.jumpTo(target);
    // Already there, the list does not move and would not say so.
    setState(() {});
  }

  String? _current(Map<String, double> sections) {
    if (sections.isEmpty) return null;
    final controller = widget.controller;
    if (!controller.hasClients) return sections.keys.first;
    final offset = controller.offset;
    if (_touched case (
      final letter,
      final at,
    ) when at == offset && sections.containsKey(letter)) {
      return letter;
    }
    final position = controller.position;
    if (position.hasContentDimensions &&
        position.maxScrollExtent > 0 &&
        offset >= position.maxScrollExtent) {
      return sections.keys.last;
    }
    return sections.entries
            .where((section) => section.value <= offset + 1)
            .lastOrNull
            ?.key ??
        sections.keys.first;
  }

  @override
  Widget build(BuildContext context) {
    final contacts = widget.contacts;
    final controller = widget.controller;
    final showIndex = widget.showIndex;
    final selected = widget.selected;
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
          selected: selected?.contains(contact.key),
          onTap: () => widget.onTap(contact),
          onLongPress: () => widget.onLongPress(contact),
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
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => AlphabetIndex(
              available: sections.keys.toSet(),
              current: _current(sections),
              onLetter: (letter) => _goTo(letter, sections[letter]!),
            ),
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
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final DirectoryContactEntity contact;
  final double endInset;

  /// Null when nobody is being picked.
  final bool? selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final numbers = _numbers(contact);
    final named = contact.name.trim().isNotEmpty;
    final picked = selected == true;
    return Semantics(
      selected: selected,
      child: Material(
        color: picked
            ? theme.colorScheme.primary.withValues(alpha: 0.10)
            : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              start: DesignTokens.spaceL,
              end: endInset,
            ),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _Photo(contact, size: 44, enabled: selected == null),
                    if (picked)
                      PositionedDirectional(
                        end: -3,
                        bottom: -3,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: theme.colorScheme.surface,
                          ),
                          child: Icon(
                            Icons.check_circle,
                            size: 20,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                  ],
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
        ),
      ),
    );
  }
}

/// The avatar of a contact. Touching it shows the photo full screen, when
/// there is one; the initials answer like the rest of the row.
class _Photo extends StatelessWidget {
  const _Photo(this.contact, {required this.size, this.enabled = true});

  final DirectoryContactEntity contact;
  final double size;
  final bool enabled;

  @override
  Widget build(BuildContext context) => TappableAvatar(
    photoUrl: contact.avatarUrl,
    name: _name(contact),
    heroTag: 'profile-photo:contact-$size:${contact.key}',
    enabled: enabled,
    child: PresenceAvatar(
      name: _name(contact),
      avatarUrl: contact.avatarUrl,
      size: size,
    ),
  );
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
            _Photo(widget.contact, size: 76),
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
            _SendButton(
              label: l10n.chatLocationSend,
              onPressed: () =>
                  Navigator.of(context).pop([_card(widget.contact, _number)]),
            ),
          ],
        ),
      ),
    );
  }
}

ChatContact _card(DirectoryContactEntity contact, String number) =>
    ChatContact(name: ChatContact.cleanName(_name(contact)), phones: [number]);

/// Several cards before they leave: anyone can be taken out, and the number
/// to send is chosen for those who have more than one.
class _ContactsReview extends StatefulWidget {
  const _ContactsReview({required this.contacts});

  final List<DirectoryContactEntity> contacts;

  @override
  State<_ContactsReview> createState() => _ContactsReviewState();
}

class _ContactsReviewState extends State<_ContactsReview> {
  late final _contacts = [...widget.contacts];
  late final _chosen = {
    for (final contact in _contacts) contact.key: _numbers(contact).first,
  };

  void _remove(DirectoryContactEntity contact) {
    if (_contacts.length == 1) return Navigator.of(context).pop();
    setState(() => _contacts.remove(contact));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.contactCardSelected(_contacts.length),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: DesignTokens.spaceS),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final contact in _contacts) _person(context, contact),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
            child: _SendButton(
              label: l10n.contactCardSendCount(_contacts.length),
              onPressed: () => Navigator.of(context).pop([
                for (final contact in _contacts)
                  _card(contact, _chosen[contact.key]!),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _person(BuildContext context, DirectoryContactEntity contact) {
    final l10n = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final muted = DesignTokens.getTextColorWithOpacity(context, 0.58);
    final numbers = _numbers(contact);
    final name = _name(contact);
    return Column(
      key: ValueKey('contact-review-${contact.key}'),
      children: [
        ListTile(
          contentPadding: const EdgeInsetsDirectional.only(start: 20, end: 8),
          leading: _Photo(contact, size: 44),
          title: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: numbers.length > 1
              ? Text(
                  l10n.contactCardChooseNumber,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                )
              : name == numbers.single
              ? null
              : Text(
                  numbers.single,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 13,
                    color: muted,
                  ),
                ),
          trailing: IconButton(
            tooltip: l10n.contactCardRemove(name),
            onPressed: () => _remove(contact),
            icon: Icon(Icons.close, size: 20, color: muted),
          ),
        ),
        if (numbers.length > 1)
          RadioGroup<String>(
            groupValue: _chosen[contact.key],
            onChanged: (value) => setState(() => _chosen[contact.key] = value!),
            child: Column(
              children: [
                for (final number in numbers)
                  RadioListTile<String>(
                    value: number,
                    dense: true,
                    contentPadding: const EdgeInsetsDirectional.only(
                      start: 60,
                      end: 20,
                    ),
                    title: Text(number, style: theme.textTheme.bodyMedium),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
