// `get` builds GetMaterialApp on package:flutter/material.dart, which Flutter has deprecated in favour of
// package:material_ui. The two are separate copies of Material, so they must not be mixed by accident:
// this is the one file that names the old library on purpose.
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart' as legacy;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openreader/core/presentation/theme/app_theme.dart';

/// Gives everything below [GetMaterialApp] the `material_ui` theme, localizations and snackbar messenger.
///
/// The widgets of the app, and of universal_document_viewer, are `material_ui` widgets, and they look for
/// `material_ui`'s [Theme], [MaterialLocalizations] and [ScaffoldMessenger]. GetMaterialApp only provides
/// the old library's, so this wraps its navigator (its `builder`) with the new ones. It shows [light] or
/// [dark] as GetMaterialApp's own theme does (so light, dark, system and `Get.changeThemeMode` all agree).
/// Put it in `GetMaterialApp.builder`; routes, dialogs, bottom sheets and snackbars are all below it.
class MaterialUiHost extends StatelessWidget {
  const MaterialUiHost({
    super.key,
    required this.light,
    required this.dark,
    required this.child,
  });

  final ThemeData light;
  final ThemeData dark;
  final Widget child;

  /// The old library's ThemeData for the same colours, for the few widgets `get` builds itself
  /// (its snackbars), which look for it.
  static legacy.ThemeData legacyTheme(ThemeData theme) => legacy.ThemeData(
    useMaterial3: true,
    colorScheme: legacy.ColorScheme.fromSeed(
      seedColor: theme.colorScheme.primary,
      brightness: theme.brightness,
    ),
  );

  /// The old library's ThemeMode with the same name.
  static legacy.ThemeMode legacyMode(ThemeMode mode) =>
      legacy.ThemeMode.values.byName(mode.name);

  @override
  Widget build(BuildContext context) {
    // The theme GetMaterialApp resolved (its light or dark one, by the theme mode and the platform).
    final dark = legacy.Theme.of(context).brightness == Brightness.dark;
    return Localizations.override(
      context: context,
      // Material's strings only: the old delegates GetMaterialApp already has cover Cupertino and widgets.
      delegates: const [GlobalMaterialLocalizations.delegate],
      child: AnimatedTheme(
        data: dark ? this.dark : light,
        // Bar style for screens without an AppBar (the AppBar theme sets the same one).
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppTheme.systemBars(isDark: dark),
          child: ScaffoldMessenger(child: child),
        ),
      ),
    );
  }
}
