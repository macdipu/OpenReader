import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:openreader/firebase_options.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:intl/date_symbol_data_local.dart';

Future<void> bootstrap(FutureOr<Widget> Function() builder) async {
  var crashReporting = false;
  FlutterError.onError = (details) {
    log(details.exceptionAsString(), stackTrace: details.stack);
    // `log` reaches only the VM service; in debug also print the report, so
    // errors like a failed layout show in logcat/the console instead of a
    // silently blank screen.
    if (kDebugMode) FlutterError.presentError(details);
    if (crashReporting)
      FirebaseCrashlytics.instance.recordFlutterFatalError(details);
  };

  // Firebase starts in the background: the first frame (and a file opened from
  // another app) must not wait for it. Errors in the few milliseconds before
  // it is ready are logged only.
  unawaited(
    _initFirebase().then((active) {
      crashReporting = active;
      if (active) {
        // Async/zone errors that never reach FlutterError.onError.
        PlatformDispatcher.instance.onError = (error, stack) {
          FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
          return true;
        };
      }
    }),
  );

  await _initialize();
  // Date symbols for the supported locales only (en, bn): formatDocumentDate.
  // Loading every locale's symbols is slow and nothing else is used.
  await Future.wait([
    initializeDateFormatting('en'),
    initializeDateFormatting('bn'),
  ]);
  runApp(await builder());
}

/// Firebase (project `chowdhuryelab`) is configured for Android and iOS only.
/// Collection is off in debug so development crashes don't pollute reports.
/// Never lets a Firebase failure block app start. Returns whether Crashlytics
/// is active.
Future<bool> _initFirebase() async {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return false;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
      !kDebugMode,
    );
    await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(!kDebugMode);
    return true;
  } catch (e, s) {
    log('Firebase init failed: $e', stackTrace: s);
    return false;
  }
}

Future<void> _initialize() async {
  await _initDesktopDatabase();
}

/// sqflite only ships Android/iOS/macOS implementations; Windows and Linux
/// (and, to keep one code path, macOS) use the FFI factory instead.
///
/// The FFI factory keeps databases in `.dart_tool/sqflite_common_ffi/databases` relative to the
/// working directory. That is `/` (read-only) when Finder starts the app, so the database could not
/// open; on Windows a document opened from Explorer starts it in that document's folder, and a menu
/// launch on Linux in the home folder, so each start could use a different database. It lives in the
/// app's support folder instead. A database left in one of the old places (the working directory, the
/// install folder, the home folder) is copied over once.
Future<void> _initDesktopDatabase() async {
  if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) return;
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  try {
    final dir = Directory(
      p.join((await getApplicationSupportDirectory()).path, 'databases'),
    );
    await dir.create(recursive: true);
    const rel = ['.dart_tool', 'sqflite_common_ffi', 'databases'];
    final home =
        Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    final legacyDirs = <String>{
      await databaseFactoryFfi.getDatabasesPath(),
      p.joinAll([p.dirname(Platform.resolvedExecutable), ...rel]),
      if (home != null && home.isNotEmpty) p.joinAll([home, ...rel]),
    };
    for (final name in const ['openreader.db', 'opendocs.db']) {
      final target = File(p.join(dir.path, name));
      if (await target.exists()) continue;
      for (final legacy in legacyDirs) {
        final old = File(p.join(legacy, name));
        if (await old.exists()) {
          await old.copy(target.path);
          break;
        }
      }
    }
    await databaseFactoryFfi.setDatabasesPath(dir.path);
  } catch (e, s) {
    log('Could not move the database to the app folder: $e', stackTrace: s);
  }
}
