import 'dart:async';

import 'package:openreader/res/strings/string_enum.dart';
import 'package:openreader/services/navigation/navigation_history_observer.dart';
import 'package:openreader/services/navigation/navigation_service.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    as flutter_l10n;

import '../../core/presentation/controllers/dynamic_color_preferences.dart';
import '../../core/presentation/controllers/locale_controller.dart';
import '../../core/presentation/controllers/reader_wakelock.dart';
import '../../core/presentation/controllers/theme_controller.dart';
import '../../core/presentation/controllers/thumbnail_preferences.dart';
import '../../core/presentation/theme/app_theme.dart';
import '../../res/routes/app_pages.dart';
import '../../res/strings/app_translations.dart';
import 'material_ui_host.dart';

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final ThemeController _themeController = Get.put(ThemeController());
  final LocaleController _localeController = Get.put(LocaleController());

  @override
  void initState() {
    super.initState();
    unawaited(ThumbnailPreferences.load());
    unawaited(ReaderWakelock.load());
    unawaited(DynamicColorPreferences.load());
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilds when "Use wallpaper colours" or the system palette changes (ST-20).
    return Obx(() {
      final light = AppTheme.light(DynamicColorPreferences.activeLight);
      final dark = AppTheme.dark(DynamicColorPreferences.activeDark);
      final mode = _themeController.themeMode;
      return GetMaterialApp(
        locale: Locale(_localeController.currentLangCode.value),
        fallbackLocale: const Locale('en'),
        supportedLocales: AppTranslations.supportedLocales,
        translations: AppTranslations(),
        title: TextEnum.appName.en,

        // GetMaterialApp takes the old library's theme types; the app's own theme is the material_ui one,
        // given to everything below by MaterialUiHost (see there).
        theme: MaterialUiHost.legacyTheme(light),
        darkTheme: MaterialUiHost.legacyTheme(dark),
        themeMode: MaterialUiHost.legacyMode(mode),
        builder: (context, child) => MaterialUiHost(
          light: light,
          dark: dark,
          child: child ?? const SizedBox.shrink(),
        ),

        initialRoute: AppPages.initial,
        getPages: AppPages.routes,
        navigatorKey: NavigationService.navigatorKey,
        navigatorObservers: [NavigationHistoryObserver()],

        scrollBehavior: const _AppScrollBehavior(),
        debugShowCheckedModeBanner: false,

        // GetMaterialApp itself is on the old Material library, so it keeps the old delegates; MaterialUiHost
        // adds material_ui's for the app's own widgets.
        localizationsDelegates: const [
          // ignore: deprecated_member_use
          flutter_l10n.GlobalMaterialLocalizations.delegate,
          flutter_l10n.GlobalWidgetsLocalizations.delegate,
          // ignore: deprecated_member_use
          flutter_l10n.GlobalCupertinoLocalizations.delegate,
        ],
      );
    });
  }
}

/// Lets a mouse or trackpad drag-scroll lists (Flutter's default only allows
/// touch), so pull-to-refresh and swipe gestures also work on desktop.
class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}
