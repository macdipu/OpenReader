# CR-MATERIAL-UI: move from flutter/material.dart to material_ui

## Request (user, 2026-12-03)
The Kit's CI failed (pana and analyze): Flutter 3.47+ deprecates `package:flutter/material.dart` in favour of `package:material_ui`. Options were given (silence the notice, or migrate); user: "Migrate for real".

## Finding that shaped the work
In Flutter 3.50 `package:flutter/material.dart` is a separate copy of Material, not an alias: `Theme`, `ThemeData`, `ThemeMode`, `MaterialLocalizations` and `ScaffoldMessenger` of the two are different types. A widget built on one cannot see the other's theme ("No MaterialLocalizations found"). `get` (4.7.3, latest) builds `GetMaterialApp` and `Get.snackbar` on the old library and has no material_ui support.

## What changed
- **Kit (universal_document_viewer 0.5.0, breaking):** imports `material_ui`; minimum Dart 3.13 / Flutter 3.47; new dependency `material_ui`. Not published yet: publishing needs the owner's approval (AGENTS.md section 5).
- **OpenReader:** `material_ui` dependency, SDK `>=3.13.0`, 125 files' imports moved with `dart fix --apply --code=migrate_design_widgets`.
- **`lib/app/views/material_ui_host.dart`:** wraps `GetMaterialApp.builder`, so everything below the navigator (routes, dialogs, sheets, snackbar content) gets material_ui's `Theme`, `MaterialLocalizations` and `ScaffoldMessenger`. It shows the light or dark theme the old MaterialApp resolved (theme mode, platform and `Get.changeThemeMode` all agree). `GetMaterialApp` itself is given the old library's `ThemeData` built from the same colours (`legacyTheme`), for the few widgets `get` builds itself.
- `Get.changeThemeMode` and `Get.snackbar(mainButton:)` take the old library's `ThemeMode` / `TextButton`; both are converted in one place, with the old import named on purpose.
- Tests: `test/helpers/test_get_app.dart` (`TestGetApp`) replaces `GetMaterialApp` in widget tests; `test/widgets/app_root_test.dart` boots the real `MyApp`.

## Release gate
OpenReader declares `universal_document_viewer: ^0.5.0`, which is not on pub.dev yet. Develop with the git-ignored `pubspec_overrides.yaml` path override; release only after the Kit 0.5.0 is published and verified. Do not merge to a release branch before then.

## Not verified
Windows, Linux and iOS builds (this machine builds Android and macOS). Android built and installed; the phone was locked, so the migrated UI was checked by tests only.
