import 'dart:async';
import 'dart:io';

import 'package:openreader/core/domain/models/document_category.dart';
import 'package:openreader/core/domain/models/document_model.dart';
import 'package:openreader/core/domain/repositories/favorite_repository.dart';
import 'package:openreader/core/domain/repositories/recent_repository.dart';
import 'package:openreader/core/domain/usecase/usecase.dart';
import 'package:openreader/core/presentation/controllers/document_interaction_controller.dart';
import 'package:openreader/res/routes/app_routes.dart';
import 'package:openreader/services/utilities/app_private_paths.dart';
import 'package:openreader/services/utilities/storage_access_service.dart';
import 'package:dartz/dartz.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/temp_dir.dart';

import 'package:get/get.dart';
import 'package:path/path.dart' as p;

import '../helpers/test_get_app.dart';

class FixtureFavorites implements FavoriteRepository {
  @override
  ResultFuture<List<DocumentModel>> getFavorites() async => const Right([]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FixtureRecents implements RecentRepository {
  int markOpenedCalls = 0;
  int removeCalls = 0;
  String? lastRemovedId;

  @override
  ResultFuture<void> markOpened(
    String documentId, {
    Map<String, Object?> readingPosition = const {},
  }) async {
    markOpenedCalls++;
    return const Right(null);
  }

  @override
  ResultFuture<void> remove(String documentId) async {
    removeCalls++;
    lastRemovedId = documentId;
    return const Right(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FixtureAccess implements StorageAccessService {
  bool granted = true;
  int requestCalls = 0;

  @override
  Future<bool> hasAccess() async => granted;

  @override
  Future<bool> requestAccess() async {
    requestCalls++;
    return granted;
  }

  @override
  Future<bool> requestOrOpenSettings() => requestAccess();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ReaderStub extends GetxController {
  final DocumentModel document;
  final Future<Object?>? Function()? save;
  _ReaderStub(this.document, {this.save});
  @override
  void onClose() {
    Get.find<DocumentInteractionController>().readerClosedAfter(
      save?.call(),
      documentId: document.id,
    );
    super.onClose();
  }
}

void main() {
  late Directory root;
  late File existingFile;
  late DocumentModel accessibleDocument;
  late DocumentModel missingDocument;
  late FixtureRecents recents;
  late FixtureAccess access;
  late DocumentInteractionController controller;

  DocumentModel documentFor(
    String path, {
    DocumentCategory category = DocumentCategory.pdf,
  }) => DocumentModel(
    id: path,
    path: path,
    displayName: p.basename(path),
    extension: switch (category) {
      DocumentCategory.pdf => 'pdf',
      DocumentCategory.word => 'docx',
      DocumentCategory.excel => 'xlsx',
      DocumentCategory.powerpoint => 'pptx',
      DocumentCategory.text => 'txt',
      DocumentCategory.csv => 'csv',
      DocumentCategory.unknown => '',
    },
    category: category,
    sizeBytes: 10,
    modifiedAt: DateTime(2026),
    lastSeenAt: DateTime(2026),
  );

  setUp(() async {
    Get.testMode = true;
    root = await Directory.systemTemp.createTemp('openreader-interaction-');
    existingFile = File(p.join(root.path, 'report.pdf'));
    await existingFile.writeAsString('fixture');
    accessibleDocument = documentFor(existingFile.path);
    missingDocument = documentFor(p.join(root.path, 'missing.pdf'));

    recents = FixtureRecents();
    access = FixtureAccess();
    controller = DocumentInteractionController(
      favoriteRepository: FixtureFavorites(),
      recentRepository: recents,
      storageAccess: access,
      privatePaths: AppPrivatePaths.fixed(const []),
    );
  });

  tearDown(() async {
    Get.reset();
    await deleteTempDir(root);
  });

  Future<void> pumpWithSnackbarHost(WidgetTester tester) async {
    await tester.pumpWidget(const TestGetApp(home: Scaffold(body: SizedBox())));
  }

  /// GetX's snackbar combines a real auto-dismiss Timer with an
  /// AnimationController; neither pumpAndSettle() nor a manual
  /// closeAllSnackbars() reliably drains both before a test ends in this
  /// environment (leaves a dangling ticker/timer that fails the test during
  /// teardown even when every assertion already passed). A single pump
  /// covering the full 3s auto-dismiss duration plus its exit animation
  /// does drain it cleanly - verified against this get/flutter_test version
  /// pairing before adopting it here.
  Future<void> drainSnackbar(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 4));

  group('openDocument accessibility guard (ODF-021/023)', () {
    testWidgets(
      'an accessible file with no reader is refused without touching history',
      (tester) async {
        // Every supported category has a reader since CR-OPENREADER-PPTX; only
        // an unknown type can still reach openDocument (e.g. a stale index row).
        final unknownDocument = documentFor(
          existingFile.path,
          category: DocumentCategory.unknown,
        );
        await pumpWithSnackbarHost(tester);
        final before = controller.readerClosed.value;
        await controller.openDocument(unknownDocument);
        await tester.pump();
        expect(recents.markOpenedCalls, 0);
        expect(controller.readerClosed.value, before);
        expect(find.text('This file type is not supported.'), findsOneWidget);
        await drainSnackbar(tester);
      },
    );

    testWidgets(
      'dispatches an accessible document of each implemented category to its own reader route',
      (tester) async {
        await tester.pumpWidget(
          TestGetApp(
            initialRoute: '/',
            getPages: [
              GetPage(
                name: '/',
                page: () => const Scaffold(body: SizedBox()),
              ),
              GetPage(
                name: AppRoutes.pdfReader,
                page: () => const Scaffold(body: Text('pdf reader stand-in')),
              ),
              GetPage(
                name: AppRoutes.wordReader,
                page: () => const Scaffold(body: Text('word reader stand-in')),
              ),
              GetPage(
                name: AppRoutes.excelReader,
                page: () => const Scaffold(body: Text('excel reader stand-in')),
              ),
              GetPage(
                name: AppRoutes.textReader,
                page: () => const Scaffold(body: Text('text reader stand-in')),
              ),
              GetPage(
                name: AppRoutes.csvReader,
                page: () => const Scaffold(body: Text('csv reader stand-in')),
              ),
              GetPage(
                name: AppRoutes.powerpointReader,
                page: () =>
                    const Scaffold(body: Text('powerpoint reader stand-in')),
              ),
            ],
          ),
        );

        await controller.openDocument(accessibleDocument);
        await tester.pumpAndSettle();
        expect(Get.currentRoute, AppRoutes.pdfReader);
        expect(find.text('pdf reader stand-in'), findsOneWidget);

        final wordDocument = documentFor(
          existingFile.path,
          category: DocumentCategory.word,
        );
        await controller.openDocument(wordDocument);
        await tester.pumpAndSettle();
        expect(Get.currentRoute, AppRoutes.wordReader);
        expect(find.text('word reader stand-in'), findsOneWidget);

        final excelDocument = documentFor(
          existingFile.path,
          category: DocumentCategory.excel,
        );
        await controller.openDocument(excelDocument);
        await tester.pumpAndSettle();
        expect(Get.currentRoute, AppRoutes.excelReader);
        expect(find.text('excel reader stand-in'), findsOneWidget);

        final textDocument = documentFor(
          existingFile.path,
          category: DocumentCategory.text,
        );
        await controller.openDocument(textDocument);
        await tester.pumpAndSettle();
        expect(Get.currentRoute, AppRoutes.textReader);
        expect(find.text('text reader stand-in'), findsOneWidget);

        final csvDocument = documentFor(
          existingFile.path,
          category: DocumentCategory.csv,
        );
        await controller.openDocument(csvDocument);
        await tester.pumpAndSettle();
        expect(Get.currentRoute, AppRoutes.csvReader);
        expect(find.text('csv reader stand-in'), findsOneWidget);

        final pptDocument = documentFor(
          existingFile.path,
          category: DocumentCategory.powerpoint,
        );
        await controller.openDocument(pptDocument);
        await tester.pumpAndSettle();
        expect(Get.currentRoute, AppRoutes.powerpointReader);
        expect(find.text('powerpoint reader stand-in'), findsOneWidget);

        // Each reader owns markOpened() itself (initial restore + debounced
        // persistence); a bare call here would reset an existing position.
        expect(recents.markOpenedCalls, 0);
      },
    );

    testWidgets(
      'a missing file is removed from Recents at once, and the user is told',
      (tester) async {
        await pumpWithSnackbarHost(tester);
        await controller.openDocument(missingDocument);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(recents.markOpenedCalls, 0);
        expect(
          find.text('This file may have been moved or deleted.'),
          findsOneWidget,
        );
        expect(find.text('It was removed from Recents.'), findsOneWidget);
        // Nothing to confirm: the entry is already gone, and there is no button for it.
        expect(find.text('Remove from Recents'), findsNothing);
        expect(recents.removeCalls, 1);
        expect(recents.lastRemovedId, missingDocument.id);

        await tester.tap(find.text('Close'));
        await tester.pump(const Duration(milliseconds: 300));
        await drainSnackbar(tester);
      },
    );

    testWidgets(
      'blocks and offers Grant Access when storage permission is lost',
      (tester) async {
        access.granted = false;
        await pumpWithSnackbarHost(tester);
        await controller.openDocument(accessibleDocument);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(recents.markOpenedCalls, 0);
        expect(
          find.text('OpenReader no longer has access to this file.'),
          findsOneWidget,
        );
        expect(find.text('Grant Access'), findsOneWidget);

        await tester.tap(find.text('Grant Access'));
        await tester.pump();
        expect(access.requestCalls, 1);
        // Still no access after the re-check window: the guidance follows (A-13), then goes away.
        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          find.textContaining('Allow management of all files'),
          findsOneWidget,
        );
        expect(find.text('Open settings'), findsOneWidget);
        await tester.pump(const Duration(seconds: 9));
        await tester.pump(const Duration(seconds: 1));
      },
    );
  });

  group('limited mode and the app\'s own folders (A-03)', () {
    late Directory cacheDir;
    late DocumentModel cached;

    setUp(() async {
      cacheDir = Directory(p.join(root.path, 'cache'))..createSync();
      final file = File(p.join(cacheDir.path, 'shared.pdf'))
        ..writeAsStringSync('x');
      cached = documentFor(file.path);
      access.granted = false;
      controller = DocumentInteractionController(
        favoriteRepository: FixtureFavorites(),
        recentRepository: recents,
        storageAccess: access,
        privatePaths: AppPrivatePaths.fixed([cacheDir.path]),
      );
    });

    Widget app() => TestGetApp(
      initialRoute: '/',
      getPages: [
        GetPage(
          name: '/',
          page: () => const Scaffold(body: SizedBox()),
        ),
        GetPage(
          name: AppRoutes.pdfReader,
          page: () => const Scaffold(body: Text('pdf reader stand-in')),
        ),
      ],
    );

    testWidgets('a file in the app cache reopens without storage access', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await controller.openDocument(cached);
      await tester.pumpAndSettle();
      expect(Get.currentRoute, AppRoutes.pdfReader);
      expect(
        find.text('OpenReader no longer has access to this file.'),
        findsNothing,
      );
    });

    testWidgets('a shared-storage file still shows the Grant Access flow', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await controller.openDocument(accessibleDocument);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(Get.currentRoute, '/');
      expect(
        find.text('OpenReader no longer has access to this file.'),
        findsOneWidget,
      );
      expect(find.text('Grant Access'), findsOneWidget);
      await drainSnackbar(tester);
      await tester.pump(const Duration(seconds: 1));
    });

    test('AppPrivatePaths matches only paths inside its folders', () async {
      final paths = AppPrivatePaths.fixed([cacheDir.path]);
      expect(await paths.contains(p.join(cacheDir.path, 'a', 'b.pdf')), isTrue);
      expect(
        await paths.contains(p.join(cacheDir.path, '..', 'cache2', 'b.pdf')),
        isFalse,
      );
      expect(await paths.contains(existingFile.path), isFalse);
    });
  });

  group('a second document of the same reader type (N-01)', () {
    testWidgets('replaces the open reader instead of being ignored', (
      tester,
    ) async {
      final seen = <String>[];
      await tester.pumpWidget(
        TestGetApp(
          initialRoute: '/',
          getPages: [
            GetPage(
              name: '/',
              page: () => const Scaffold(body: SizedBox()),
            ),
            GetPage(
              name: AppRoutes.pdfReader,
              page: () {
                final d = Get.arguments as DocumentModel;
                seen.add(d.id);
                return Scaffold(body: Text('reading ${d.displayName}'));
              },
            ),
            GetPage(
              name: AppRoutes.wordReader,
              page: () => const Scaffold(body: Text('word reader stand-in')),
            ),
          ],
        ),
      );
      final second = File(p.join(root.path, 'second.pdf'))
        ..writeAsStringSync('y');

      await controller.openDocument(accessibleDocument);
      await tester.pumpAndSettle();
      expect(find.text('reading report.pdf'), findsOneWidget);

      // The stand-in reader never reports its disposal, so the wait for it times out.
      final opening = controller.openDocument(documentFor(second.path));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await opening;
      expect(
        find.text('reading second.pdf'),
        findsOneWidget,
        reason: 'the second document is shown',
      );
      expect(find.text('reading report.pdf'), findsNothing);

      // Back leaves the reader, not a stack of them.
      Get.back();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/');

      // A different type still pushes on top.
      await controller.openDocument(accessibleDocument);
      await tester.pumpAndSettle();
      await controller.openDocument(
        documentFor(existingFile.path, category: DocumentCategory.word),
      );
      await tester.pumpAndSettle();
      expect(find.text('word reader stand-in'), findsOneWidget);
      Get.back();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, AppRoutes.pdfReader);
    });
  });

  group('overlapping replacements (S2)', () {
    Future<void> pumpReaderApp(
      WidgetTester tester, {
      Future<Object?>? Function()? save,
    }) => tester.pumpWidget(
      TestGetApp(
        initialRoute: '/',
        getPages: [
          GetPage(
            name: '/',
            page: () => const Scaffold(body: SizedBox()),
          ),
          GetPage(
            name: AppRoutes.pdfReader,
            page: () => Scaffold(
              body: Text(
                'reading ${(Get.arguments as DocumentModel).displayName}',
              ),
            ),
            binding: BindingsBuilder(() {
              final document = Get.arguments as DocumentModel;
              Get.put<_ReaderStub>(_ReaderStub(document, save: save));
            }),
          ),
        ],
      ),
    );

    testWidgets(
      'two simultaneous opens never pop the shell; the latest document wins',
      (tester) async {
        await pumpReaderApp(tester);
        Get.put(controller);
        final b = File(p.join(root.path, 'b.pdf'))..writeAsStringSync('b');
        final c = File(p.join(root.path, 'c.pdf'))..writeAsStringSync('c');
        await controller.openDocument(accessibleDocument);
        await tester.pumpAndSettle();

        final first = controller.openDocument(documentFor(b.path));
        final second = controller.openDocument(documentFor(c.path));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        await Future.wait([first, second]);

        expect(find.text('reading c.pdf'), findsOneWidget);
        expect(Get.currentRoute, AppRoutes.pdfReader);
        Get.back();
        await tester.pumpAndSettle();
        expect(
          Get.currentRoute,
          '/',
          reason: 'one back reaches the shell: no reader was left stacked and the shell was not popped',
        );
      },
    );

    testWidgets('a save from another reader does not complete the wait early', (
      tester,
    ) async {
      final pending = Completer<Object?>();
      await pumpReaderApp(tester, save: () => pending.future);
      Get.put(controller);
      final b = File(p.join(root.path, 'b.pdf'))..writeAsStringSync('b');
      await controller.openDocument(accessibleDocument);
      await tester.pumpAndSettle();

      var opened = false;
      final opening = controller
          .openDocument(documentFor(b.path))
          .then((_) => opened = true);
      await tester.pumpAndSettle();
      // Another reader's save lands while the old reader's own save is still pending.
      controller.readerClosedAfter(null, documentId: 'some-other-document');
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        opened,
        isFalse,
        reason: 'only the closing reader\'s own save counts',
      );
      expect(find.text('reading b.pdf'), findsNothing);

      pending.complete(null);
      await tester.pumpAndSettle();
      await opening;
      expect(find.text('reading b.pdf'), findsOneWidget);
    });
  });

  group('replacing a reader keeps the new one\'s controller (N-01)', () {
    testWidgets(
      'the old route\'s disposal does not delete the new controller',
      (tester) async {
        await tester.pumpWidget(
          TestGetApp(
            initialRoute: '/',
            getPages: [
              GetPage(
                name: '/',
                page: () => const Scaffold(body: SizedBox()),
              ),
              GetPage(
                name: AppRoutes.pdfReader,
                page: () => Scaffold(
                  body: Text(
                    'reading ${Get.find<_ReaderStub>().document.displayName}',
                  ),
                ),
                binding: BindingsBuilder(() {
                  final document = Get.arguments as DocumentModel;
                  Get.lazyPut<_ReaderStub>(() => _ReaderStub(document));
                }),
              ),
            ],
          ),
        );
        Get.put(controller);
        final second = File(p.join(root.path, 'second.pdf'))
          ..writeAsStringSync('y');
        await controller.openDocument(accessibleDocument);
        await tester.pumpAndSettle();
        final opening = controller.openDocument(documentFor(second.path));
        await tester.pumpAndSettle();
        await opening;
        expect(find.text('reading second.pdf'), findsOneWidget);
        expect(Get.isRegistered<_ReaderStub>(), isTrue);
        expect(Get.find<_ReaderStub>().isClosed, isFalse);
        expect(Get.find<_ReaderStub>().document.displayName, 'second.pdf');
      },
    );
  });

  group('shareDocument / openWithExternalApp guard', () {
    // These only exercise the guard's early-return path. The accessible
    // (happy) path calls a real platform plugin (share_plus / open_filex)
    // with no test-time channel mock registered here, so it is intentionally
    // left to device verification rather than asserted in this suite.
    testWidgets(
      'shareDocument blocks on a missing file before reaching the share sheet',
      (tester) async {
        await pumpWithSnackbarHost(tester);
        await controller.shareDocument(missingDocument);
        await tester.pump();
        expect(
          find.text('This file may have been moved or deleted.'),
          findsOneWidget,
        );
        await drainSnackbar(tester);
      },
    );

    testWidgets(
      'openWithExternalApp blocks on a missing file before reaching the chooser',
      (tester) async {
        await pumpWithSnackbarHost(tester);
        await controller.openWithExternalApp(missingDocument);
        await tester.pump();
        expect(
          find.text('This file may have been moved or deleted.'),
          findsOneWidget,
        );
        await drainSnackbar(tester);
      },
    );
  });
}
