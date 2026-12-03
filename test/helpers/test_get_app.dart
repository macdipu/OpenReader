// The old library's types appear here on purpose: GetMaterialApp is built on it (see MaterialUiHost).
// ignore_for_file: deprecated_member_use

import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openreader/app/views/material_ui_host.dart';

/// A [GetMaterialApp] for widget tests, set up like the app's own (`lib/app/views/app.dart`): the widgets
/// below it get material_ui's theme, localizations and snackbar messenger from [MaterialUiHost].
class TestGetApp extends StatelessWidget {
  const TestGetApp({
    super.key,
    this.home,
    this.theme,
    this.darkTheme,
    this.themeMode = ThemeMode.light,
    this.initialRoute,
    this.getPages,
    this.builder,
  });

  final Widget? home;
  final ThemeData? theme;
  final ThemeData? darkTheme;
  final ThemeMode themeMode;
  final String? initialRoute;
  final List<GetPage<dynamic>>? getPages;

  /// Wraps the navigator, inside the host.
  final TransitionBuilder? builder;

  @override
  Widget build(BuildContext context) {
    final light = theme ?? ThemeData();
    final dark = darkTheme ?? theme ?? ThemeData.dark();
    return GetMaterialApp(
      home: home,
      initialRoute: initialRoute,
      getPages: getPages,
      theme: MaterialUiHost.legacyTheme(light),
      darkTheme: MaterialUiHost.legacyTheme(dark),
      themeMode: MaterialUiHost.legacyMode(themeMode),
      builder: (context, child) => MaterialUiHost(
        light: light,
        dark: dark,
        child: builder == null ? child! : builder!(context, child),
      ),
    );
  }
}
