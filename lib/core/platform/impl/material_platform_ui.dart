import 'package:flutter/material.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../presentation/main/widgets/custom_bottom_nav_bar.dart';
import '../../../presentation/main/widgets/custom_bottom_nav_bar_item.dart';
import '../../../presentation/main/widgets/custom_nav_rail.dart';
import '../app_platform.dart';
import '../anchored_menu.dart';
import '../platform_ui.dart';

/// Rendu Material, cible Android.
///
/// Sert aussi de base à `DesktopPlatformUi`, qui n'en surcharge que ce qui
/// diverge réellement.
class MaterialPlatformUi implements PlatformUi {
  const MaterialPlatformUi();

  @override
  AppPlatform get platform => AppPlatform.android;

  @override
  PlatformShell get shell => const MaterialShell();

  @override
  PlatformControls get controls => const MaterialControls();

  @override
  PlatformOverlays get overlays => const MaterialOverlays();

  @override
  PlatformMotion get motion => const MaterialMotion();
}

class MaterialShell implements PlatformShell {
  const MaterialShell();

  @override
  Widget buildShell({
    Key? key,
    required PlatformLayout layout,
    required Widget body,
    required List<PlatformDestination> destinations,
    required int selectedIndex,
    required ValueChanged<int> onSelected,
    Color? backgroundColor,
  }) {
    final items = destinations.map(toBarItem).toList();

    if (layout.usesLateralNavigation) {
      return Scaffold(
        key: key,
        backgroundColor: backgroundColor,
        body: Row(
          children: [
            CustomNavRail(
              selectedTab: selectedIndex,
              children: items,
              onTap: onSelected,
              extended: layout.isExpanded,
            ),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      key: key,
      backgroundColor: backgroundColor,
      body: body,
      bottomNavigationBar: CustomBottomAppBar(
        selectedTab: selectedIndex,
        children: items,
        onTap: onSelected,
      ),
    );
  }

  @override
  Widget buildPage({
    Key? key,
    required String title,
    required Widget body,
    Widget? titleWidget,
    PlatformAction? leadingAction,
    List<PlatformAction> actions = const [],
    Color? backgroundColor,
    bool resizeToAvoidBottomInset = true,
  }) {
    return Scaffold(
      key: key,
      backgroundColor: backgroundColor,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      appBar: AppBar(
        leading: leadingAction == null
            ? null
            : Builder(
                builder: (context) => IconButton(
                  tooltip: leadingAction.label,
                  icon: Icon(
                    leadingAction.icon,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  onPressed: leadingAction.onPressed,
                ),
              ),
        title: titleWidget ?? Text(title),
        actions: [
          for (final action in actions)
            IconButton(
              icon: Icon(action.icon, color: Colors.grey),
              tooltip: action.label,
              onPressed: action.onPressed,
            ),
        ],
      ),
      body: body,
    );
  }

  /// Protégé pour que l'implémentation desktop réutilise la conversion.
  @protected
  CustomBottomAppBarItem toBarItem(PlatformDestination d) {
    return CustomBottomAppBarItem(
      icon: d.icon,
      selectedIcon: d.selectedIcon,
      text: d.label,
      badgeCount: d.badgeCount,
      itemKey: d.key,
    );
  }
}

class MaterialControls implements PlatformControls {
  const MaterialControls();

  @override
  Widget switchToggle({
    Key? key,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return Switch(key: key, value: value, onChanged: onChanged);
  }

  @override
  Widget textField({
    Key? key,
    TextEditingController? controller,
    String? label,
    String? placeholder,
    Widget? prefixIcon,
    Widget? suffixIcon,
    bool obscureText = false,
    TextInputType? keyboardType,
    Iterable<String>? autofillHints,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      key: key,
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label,
        hintText: placeholder,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
      ),
    );
  }

  @override
  Widget primaryButton({
    Key? key,
    required Widget child,
    required VoidCallback? onPressed,
  }) {
    return ElevatedButton(key: key, onPressed: onPressed, child: child);
  }

  @override
  Widget progressIndicator({Key? key, Color? color, double? size}) {
    final indicator = CircularProgressIndicator(
      key: key,
      strokeWidth: 2,
      color: color,
    );
    if (size == null) return indicator;
    return SizedBox(width: size, height: size, child: indicator);
  }

  @override
  Widget refreshableScrollView({
    Key? key,
    required Future<void> Function() onRefresh,
    required List<Widget> slivers,
    ScrollController? controller,
    String? restorationId,
  }) {
    return RefreshIndicator(
      key: key,
      onRefresh: onRefresh,
      child: CustomScrollView(
        controller: controller,
        restorationId: restorationId,
        // A short or empty list must still accept the pull.
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: slivers,
      ),
    );
  }

  @override
  Widget reversedRefresh({
    Key? key,
    required Future<void> Function() onRefresh,
    required Widget child,
  }) {
    // `RefreshIndicator` supports `reverse: true` natively: for an upward
    // axis it arms when `extentAfter == 0`, i.e. at the visual top, and
    // paints its spinner there.
    return RefreshIndicator(key: key, onRefresh: onRefresh, child: child);
  }
}

class MaterialOverlays implements PlatformOverlays {
  @override
  Future<int?> pickOption({
    required BuildContext context,
    required String title,
    required List<String> labels,
    List<IconData>? leadingIcons,
    int? selectedIndex,
  }) {
    // Feuille modale : la réponse de Material à la même question, avec la coche
    // à droite plutôt qu'au centre.
    return showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Text(
                title,
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            for (var i = 0; i < labels.length; i++)
              ListTile(
                leading: leadingIcons == null
                    ? null
                    : Icon(
                        leadingIcons[i],
                        color: Theme.of(
                          sheetContext,
                        ).colorScheme.onSurfaceVariant,
                      ),
                title: Text(labels[i]),
                trailing: i == selectedIndex ? const Icon(Icons.check) : null,
                onTap: () => Navigator.of(sheetContext).pop(i),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  const MaterialOverlays();

  @override
  Future<bool?> confirm({
    required BuildContext context,
    required String title,
    required String message,
    required String confirmLabel,
    required String cancelLabel,
    bool isDestructive = false,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: isDestructive
                ? TextButton.styleFrom(
                    foregroundColor: Theme.of(dialogContext).colorScheme.error,
                  )
                : null,
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }

  @override
  void notify({
    required BuildContext context,
    required String message,
    bool isError = false,
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  }) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? Colors.redAccent : null,
          margin: const EdgeInsets.all(DesignTokens.spaceL),
          duration: duration ?? const Duration(milliseconds: 4000),
          // An action snackbar otherwise stays until dismissed when
          // accessibility navigation is on.
          persist: false,
          action: actionLabel != null && onAction != null
              ? SnackBarAction(label: actionLabel, onPressed: onAction)
              : null,
        ),
      );
  }

  @override
  Future<void> anchoredMenu({
    required BuildContext anchor,
    required List<PlatformMenuAction> actions,
  }) => showAnchoredMenu(anchor: anchor, actions: actions);

  @override
  Widget contextMenu({
    Key? key,
    required Widget child,
    required List<PlatformMenuAction> actions,
  }) {
    return _MaterialContextMenu(key: key, actions: actions, child: child);
  }
}

/// Menu Material ancré au point de contact.
///
/// `showMenu` exige une position en coordonnées écran : on capture donc le point
/// du geste. Un menu centré paraîtrait détaché de l'élément touché.
class _MaterialContextMenu extends StatefulWidget {
  const _MaterialContextMenu({
    super.key,
    required this.child,
    required this.actions,
  });

  final Widget child;
  final List<PlatformMenuAction> actions;

  @override
  State<_MaterialContextMenu> createState() => _MaterialContextMenuState();
}

class _MaterialContextMenuState extends State<_MaterialContextMenu> {
  Offset _tapPosition = Offset.zero;

  void _storePosition(Offset position) => _tapPosition = position;

  Future<void> _show() async {
    final overlay = Overlay.of(context).context.findRenderObject();
    if (overlay is! RenderBox) return;

    final selected = await showMenu<PlatformMenuAction>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromPoints(_tapPosition, _tapPosition),
        Offset.zero & overlay.size,
      ),
      items: [
        for (final action in widget.actions)
          PopupMenuItem<PlatformMenuAction>(
            value: action,
            child: Row(
              children: [
                if (action.icon != null) ...[
                  Icon(
                    action.icon,
                    size: DesignTokens.iconS,
                    color: action.isDestructive
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                  const SizedBox(width: DesignTokens.spaceM),
                ],
                Expanded(
                  child: Text(
                    action.label,
                    style: action.isDestructive
                        ? TextStyle(color: Theme.of(context).colorScheme.error)
                        : null,
                  ),
                ),
                if (action.isSelected)
                  const Icon(Icons.check, size: DesignTokens.iconS),
              ],
            ),
          ),
      ],
    );

    selected?.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (details) => _storePosition(details.globalPosition),
      onLongPress: _show,
      // Clic droit : le geste attendu sur desktop, où l'appui long n'existe pas.
      onSecondaryTapDown: (details) {
        _storePosition(details.globalPosition);
        _show();
      },
      child: widget.child,
    );
  }
}

class MaterialMotion implements PlatformMotion {
  const MaterialMotion();

  @override
  Duration get pageTransitionDuration => DesignTokens.durationSlow;

  @override
  Widget buildPageTransition({
    required BuildContext context,
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
  }) {
    // Fondu + légère montée : la transition Material canonique.
    final curved = CurvedAnimation(
      parent: animation,
      curve: DesignTokens.curveEmphasized,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
