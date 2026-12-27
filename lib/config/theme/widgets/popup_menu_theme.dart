import 'package:flutter/material.dart';

import '../app_colors.dart';

/// Menus opened from a "more" button, a long press or a selector.
///
/// A white card with rounded corners and a soft shadow, plain text items:
/// the theme's surface colour is a grey, and the default menu painted with it
/// read as a disabled panel rather than a menu.
class TPopupMenuTheme {
  TPopupMenuTheme._();

  static const _shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(16)),
  );

  static const _padding = EdgeInsets.symmetric(vertical: 8);

  static PopupMenuThemeData light = PopupMenuThemeData(
    color: Colors.white,
    surfaceTintColor: Colors.transparent,
    elevation: 6,
    shadowColor: Colors.black.withValues(alpha: 0.28),
    shape: _shape,
    menuPadding: _padding,
    textStyle: const TextStyle(
      fontSize: 16,
      height: 1.25,
      fontWeight: FontWeight.w400,
      color: AppColors.onSurfaceColorLight,
    ),
    labelTextStyle: const WidgetStatePropertyAll(
      TextStyle(
        fontSize: 16,
        height: 1.25,
        fontWeight: FontWeight.w400,
        color: AppColors.onSurfaceColorLight,
      ),
    ),
  );

  static PopupMenuThemeData dark = PopupMenuThemeData(
    color: const Color(0xFF2C2C2A),
    surfaceTintColor: Colors.transparent,
    elevation: 6,
    shadowColor: Colors.black.withValues(alpha: 0.5),
    shape: _shape,
    menuPadding: _padding,
    textStyle: const TextStyle(
      fontSize: 16,
      height: 1.25,
      fontWeight: FontWeight.w400,
      color: AppColors.onSurfaceColorDark,
    ),
    labelTextStyle: const WidgetStatePropertyAll(
      TextStyle(
        fontSize: 16,
        height: 1.25,
        fontWeight: FontWeight.w400,
        color: AppColors.onSurfaceColorDark,
      ),
    ),
  );
}
