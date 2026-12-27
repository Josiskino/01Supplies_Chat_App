import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:iconsax/iconsax.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/constants/app_ui_route.dart';
import '../../../core/platform/platform_ui_provider.dart';
import '../../../core/providers/directory/directory_provider.dart';
import '../../../core/providers/messaging/support_provider.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../domain/entity/directory/contact_directory.dart';
import '../../../domain/entity/directory/directory_contact_entity.dart';
import '../../../domain/repository/messaging/support_repository.dart';
import '../../desktop/widgets/presence_avatar.dart';
import '../../widgets/common/empty_state_widget.dart';
import '../../widgets/common/platform_page.dart';
import '../../widgets/common/platform_refresh.dart';
import '../../widgets/search/custom_search_bar.dart';

/// Merged directory of drivers, vendors (accounts and stores) and the
/// clients who interacted with the team. See `contactDirectoryProvider`.
class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen>
    with RestorationMixin {
  final TextEditingController _searchController = TextEditingController();
  final _restoredQuery = RestorableString('');
  final _restoredFilter = RestorableInt(0);
  late final AppLifecycleListener _lifecycle;

  String get _query => _restoredQuery.value;
  set _query(String value) => _restoredQuery.value = value;

  ContactFilter get _filter =>
      ContactFilter.values[_restoredFilter.value.clamp(
        0,
        ContactFilter.values.length - 1,
      )];
  set _filter(ContactFilter value) => _restoredFilter.value = value.index;

  /// Contact whose conversation is being opened: creating it goes through the
  /// network, and an inert row gets tapped a second time.
  String? _opening;

  @override
  String get restorationId => 'chat-contacts';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_restoredQuery, 'query');
    registerForRestoration(_restoredFilter, 'filter');
    _searchController.text = _restoredQuery.value;
  }

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () =>
          ref.read(directorySourcesProvider.notifier).refreshIfStale(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _searchController.dispose();
    _restoredQuery.dispose();
    _restoredFilter.dispose();
    super.dispose();
  }

  Future<void> _refresh() {
    // The inbox refresh is coalesced and rate-limit aware; it updates the
    // clients part of the directory when it lands.
    ref.read(supportQueueProvider.notifier).requestRefresh();
    return ref.read(directorySourcesProvider.notifier).refresh();
  }

  /// Opens the latest existing conversation with this contact, or the
  /// direct conversation with their account (the API returns the existing
  /// direct conversation instead of creating a second one).
  Future<void> _open(DirectoryContactEntity contact) async {
    final l10n = LocalizationHelper.of(context);
    final existing = contact.conversationId;
    if (existing != null) {
      context.push(
        AppUiRoute.conversationDetailPath(existing),
        extra: {'contactName': contact.name},
      );
      return;
    }
    final userId = contact.userId;
    if (userId == null || userId.isEmpty) {
      ref
          .read(platformUiProvider)
          .overlays
          .notify(context: context, message: l10n.contactsNoAccount);
      return;
    }

    setState(() => _opening = contact.key);
    final result = await ref
        .read(openDirectConversationUseCaseProvider)
        .call(OpenDirectParams(userId));
    if (!mounted) return;
    setState(() => _opening = null);

    result.match(
      (failure) => ref
          .read(platformUiProvider)
          .overlays
          .notify(context: context, message: failure.message, isError: true),
      (conversation) => context.push(
        AppUiRoute.conversationDetailPath(conversation.id),
        extra: {'contactName': contact.name},
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final directory = ref.watch(contactDirectoryProvider);
    final visible = ContactDirectory.filter(
      directory.contacts,
      filter: _filter,
      query: _query,
    );
    final filterKind = _filter.kind;
    final unavailableHere = filterKind == null
        ? directory.unavailable.length == ContactKind.values.length
        : directory.unavailable.contains(filterKind);

    return PlatformPage(
      title: l10n.contactsTitle,
      body: PlatformRefreshScrollView(
        onRefresh: _refresh,
        restorationId: 'chat-contacts-scroll',
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(
                top: DesignTokens.spaceM,
                bottom: DesignTokens.spaceXs,
              ),
              child: CustomSearchBar(
                controller: _searchController,
                hintText: l10n.contactsSearchHint,
                onChanged: (value) => setState(() => _query = value),
                onSubmitted: (value) => setState(() => _query = value),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _FilterTabs(
              selected: _filter,
              onChanged: (value) => setState(() => _filter = value),
            ),
          ),
          if (directory.unavailable.isNotEmpty && !unavailableHere)
            SliverToBoxAdapter(
              child: _UnavailableNotice(kinds: directory.unavailable),
            ),
          if (directory.isLoading)
            const SliverToBoxAdapter(
              child: LinearProgressIndicator(minHeight: 2),
            ),
          ..._buildBody(context, visible, directory, unavailableHere),
        ],
      ),
    );
  }

  List<Widget> _buildBody(
    BuildContext context,
    List<DirectoryContactEntity> contacts,
    ContactDirectoryView directory,
    bool unavailableHere,
  ) {
    final l10n = LocalizationHelper.of(context);
    if (contacts.isEmpty) {
      if (directory.isLoading && directory.contacts.isEmpty) {
        return const [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CircularProgressIndicator()),
          ),
        ];
      }
      final (icon, title, message) = unavailableHere
          ? (
              Iconsax.cloud_cross,
              l10n.contactsUnavailableTitle,
              l10n.contactsUnavailableMessage,
            )
          : _query.trim().isNotEmpty
          ? (
              Iconsax.search_normal,
              l10n.contactsNoResultTitle,
              l10n.contactsNoResultMessage,
            )
          : (
              Iconsax.profile_2user,
              l10n.contactsEmptyTitle,
              l10n.contactsEmptyMessage,
            );
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyStateWidget(icon: icon, title: title, message: message),
        ),
      ];
    }

    return [
      SliverPadding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.paddingOf(context).bottom + DesignTokens.spaceM,
        ),
        sliver: SliverList.separated(
          itemCount: contacts.length,
          separatorBuilder: (context, index) => Divider(
            height: DesignTokens.borderWidthThin,
            thickness: DesignTokens.borderWidthThin,
            indent: DesignTokens.spaceL + DesignTokens.avatarL + 14,
            color: DesignTokens.getBorderColor(
              Theme.of(context).brightness == Brightness.dark,
              opacity: 0.10,
            ),
          ),
          itemBuilder: (context, index) {
            final contact = contacts[index];
            return _ContactRow(
              key: ValueKey(contact.key),
              contact: contact,
              isOpening: _opening == contact.key,
              onTap: () => _open(contact),
            );
          },
        ),
      ),
    ];
  }
}

String _kindLabel(AppLocalizations l10n, ContactKind kind) => switch (kind) {
  ContactKind.driver => l10n.contactsKindDriver,
  ContactKind.vendor => l10n.contactsKindVendor,
  ContactKind.client => l10n.contactsKindClient,
};

class _FilterTabs extends StatelessWidget {
  const _FilterTabs({required this.selected, required this.onChanged});

  final ContactFilter selected;
  final ValueChanged<ContactFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = LocalizationHelper.of(context);
    String label(ContactFilter f) => switch (f) {
      ContactFilter.all => l10n.contactsFilterAll,
      ContactFilter.drivers => l10n.contactsFilterDrivers,
      ContactFilter.vendors => l10n.contactsFilterVendors,
      ContactFilter.clients => l10n.contactsFilterClients,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: SizedBox(
        width: double.infinity,
        child: CupertinoSlidingSegmentedControl<ContactFilter>(
          groupValue: selected,
          backgroundColor: theme.brightness == Brightness.dark
              ? theme.colorScheme.surfaceContainerHighest
              : const Color(0xFFECECEC),
          thumbColor: theme.colorScheme.primary,
          padding: const EdgeInsets.all(4),
          onValueChanged: (value) {
            if (value != null) onChanged(value);
          },
          children: {
            for (final f in ContactFilter.values)
              f: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  label(f),
                  key: ValueKey('contacts-filter-${f.name}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: f == selected
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
          },
        ),
      ),
    );
  }
}

/// Says which sources failed while the others are still listed, so a
/// missing driver is not mistaken for a driver who does not exist.
class _UnavailableNotice extends StatelessWidget {
  const _UnavailableNotice({required this.kinds});

  final Set<ContactKind> kinds;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final names = [
      for (final kind in ContactKind.values)
        if (kinds.contains(kind)) _kindLabel(l10n, kind),
    ].join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Icon(Iconsax.cloud_cross, size: 16, color: theme.colorScheme.error),
          const SizedBox(width: DesignTokens.spaceS),
          Expanded(
            child: Text(
              l10n.contactsPartialNotice(names),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    super.key,
    required this.contact,
    required this.onTap,
    this.isOpening = false,
  });

  final DirectoryContactEntity contact;
  final VoidCallback onTap;
  final bool isOpening;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = LocalizationHelper.of(context);
    final muted = DesignTokens.getTextColorWithOpacity(context, 0.58);
    final stores = contact.storeNames
        .where(
          (s) => s.trim().toLowerCase() != contact.name.trim().toLowerCase(),
        )
        .join(' · ');
    final phone = contact.phones.firstOrNull;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isOpening || !contact.canOpenConversation ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DesignTokens.spaceL,
            vertical: DesignTokens.spaceM,
          ),
          child: Row(
            children: [
              PresenceAvatar(
                name: contact.name,
                avatarUrl: contact.avatarUrl,
                size: DesignTokens.avatarL,
              ),
              const SizedBox(width: DesignTokens.spaceM),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      contact.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (stores.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: _Meta(icon: Iconsax.shop, label: stores),
                      ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final kind in ContactKind.values)
                          if (contact.kinds.contains(kind))
                            _KindChip(
                              kind: kind,
                              label: _kindLabel(l10n, kind),
                            ),
                        if (phone != null)
                          _Meta(icon: Iconsax.call, label: phone, color: muted),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: DesignTokens.spaceM),
              SizedBox(
                width: DesignTokens.iconM,
                height: DesignTokens.iconM,
                child: isOpening
                    ? const CircularProgressIndicator(strokeWidth: 2)
                    : Icon(
                        Iconsax.message,
                        size: DesignTokens.iconM,
                        // Grey, like the row's other secondary details: a
                        // brand-coloured icon on every row competed with the
                        // names. An unreachable contact stays fainter.
                        color: contact.canOpenConversation
                            ? muted
                            : DesignTokens.getTextColorWithOpacity(
                                context,
                                0.28,
                              ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({required this.kind, required this.label});

  final ContactKind kind;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (kind) {
      ContactKind.driver => scheme.primary,
      ContactKind.vendor => scheme.tertiary,
      ContactKind.client => Color.lerp(
        scheme.secondary,
        scheme.onSurface,
        0.40,
      )!,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        border: Border.all(
          color: color.withValues(alpha: 0.65),
          width: DesignTokens.borderWidthThin,
        ),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? DesignTokens.getTextColorWithOpacity(context, 0.58);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: c),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c),
          ),
        ),
      ],
    );
  }
}
