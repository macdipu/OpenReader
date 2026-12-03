import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openreader/app/views/app.dart';
import 'package:openreader/core/presentation/controllers/theme_controller.dart';
import 'package:openreader/services/navigation/navigation_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The real app root (lib/app/views/app.dart): GetMaterialApp is on the old Material library, so the
/// widgets below it must still get material_ui's theme, localizations and snackbar messenger.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    Get.reset();
    Get.testMode = false;
    SharedPreferences.setMockInitialValues({});
  });

  // Where every route, dialog and bottom sheet is built.
  BuildContext routeContext() => NavigationService.navigatorKey.currentContext!;

  testWidgets(
    "boots with material_ui's theme, localizations and messenger below the navigator",
    (tester) async {
      await tester.pumpWidget(const MyApp());
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);

      expect(Theme.of(routeContext()).colorScheme, isNotNull);
      expect(
        MaterialLocalizations.of(routeContext()).okButtonLabel,
        isNotEmpty,
      );
      expect(ScaffoldMessenger.maybeOf(routeContext()), isNotNull);
    },
  );

  testWidgets('follows the theme mode, including Get.changeThemeMode', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump(const Duration(milliseconds: 500));
    final theme = Get.find<ThemeController>();

    await tester.runAsync(() => theme.changeThemeMode(ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(Theme.of(routeContext()).brightness, Brightness.dark);

    await tester.runAsync(() => theme.changeThemeMode(ThemeMode.light));
    await tester.pumpAndSettle();
    expect(Theme.of(routeContext()).brightness, Brightness.light);
    expect(tester.takeException(), isNull);
  });
}
