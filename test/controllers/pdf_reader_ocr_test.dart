import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart' show Rect;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:openreader/core/data/local/app_database.dart';
import 'package:openreader/core/domain/models/document_category.dart';
import 'package:openreader/core/domain/models/document_model.dart';
import 'package:openreader/core/presentation/controllers/document_interaction_controller.dart';
import 'package:openreader/features/ocr/data/ocr_result_store.dart';
import 'package:openreader/features/pdf_reader/presentation/pdf_reader_controller.dart';
import 'package:openreader/services/utilities/app_private_paths.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:universal_document_viewer/pdf.dart';

import '../helpers/temp_dir.dart';
import 'pdf_reader_controller_test.dart'
    show FixtureFavorites, FixtureRecents, FixtureSettings;

/// CR-READER-SELECT-OCR: reading several pages by hand, and keeping what was read.
class _Fake extends TextRecognizer {
  _Fake({this.gate});
  final Completer<void>? gate;
  var calls = 0;

  @override
  bool get isAvailable => true;

  @override
  Future<OcrResult> recognize(OcrInput input) async {
    calls++;
    await gate?.future;
    return const OcrResult(
      lines: [
        OcrLine(text: 'Scanned words', rect: Rect.fromLTWH(10, 10, 300, 40)),
      ],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory root;
  late AppDatabase database;
  late OcrResultStore store;
  late DocumentModel document;
  final controllers = <PdfReaderController>[];

  Future<PdfReaderController> open(_Fake fake) async {
    final recents = FixtureRecents();
    final controller = PdfReaderController(
      document: document,
      recentRepository: recents,
      interactions: DocumentInteractionController(
        favoriteRepository: FixtureFavorites(),
        recentRepository: recents,
        privatePaths: AppPrivatePaths.fixed(const []),
      ),
      settingsRepository: FixtureSettings(),
      ocrStore: store,
      textRecognizer: fake,
    );
    controllers.add(controller);
    Get.put(controller);
    for (var i = 0; i < 150 && !controller.isReady.value; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(controller.isReady.value, isTrue);
    return controller;
  }

  setUp(() async {
    Get.testMode = true;
    root = await Directory.systemTemp.createTemp('openreader-pdf-ocr-');
    final file = File(p.join(root.path, 'scan.pdf'));
    await File('test/fixtures/features_scan.pdf').copy(file.path);
    database = AppDatabase(
      factory: databaseFactoryFfi,
      path: p.join(root.path, 'index.db'),
    );
    store = OcrResultStore(appDatabase: database);
    document = DocumentModel(
      id: file.path,
      path: file.path,
      displayName: 'scan.pdf',
      extension: 'pdf',
      category: DocumentCategory.pdf,
      sizeBytes: await file.length(),
      modifiedAt: DateTime(2026),
      lastSeenAt: DateTime(2026),
    );
    final db = await database.database;
    await db.insert('documents', {
      'id': document.id,
      'path': document.path,
      'display_name': 'scan.pdf',
      'extension': 'pdf',
      'category': 'pdf',
      'size_bytes': document.sizeBytes,
      'modified_at': document.modifiedAt.millisecondsSinceEpoch,
      'last_seen_at': 1,
    });
  });

  tearDown(() async {
    Get.reset();
    controllers.clear();
    await database.close();
    await deleteTempDir(root);
  });

  testWidgets('reading all pages reads only the scanned ones, and keeps them', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final fake = _Fake();
      final controller = await open(fake);
      expect(controller.canExtractText, isTrue);

      final withText = await controller.extractText([
        for (var i = 0; i < controller.pageCount.value; i++) i,
      ]);
      expect(withText, 1, reason: 'only page 4 is a picture');
      expect(fake.calls, 1);
      expect(controller.ocrBatch.value, isNull);
      expect(controller.pdf.ocrStatusOf(3), PdfOcrStatus.done);
      expect((await store.load(document)).keys, [3]);
    });
  });

  testWidgets(
    'a scan read before is not read again when the document is opened again',
    (tester) async {
      await tester.runAsync(() async {
        final first = _Fake();
        final one = await open(first);
        await one.extractText([3]);
        expect(first.calls, 1);
        await Get.delete<PdfReaderController>(force: true);

        final second = _Fake();
        final two = await open(second);
        for (
          var i = 0;
          i < 50 && two.pdf.ocrStatusOf(3) != PdfOcrStatus.done;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(two.pdf.ocrStatusOf(3), PdfOcrStatus.done, reason: 'restored');
        expect(await two.pdf.pageNeedsOcr(3), isFalse);
        expect(await two.pdf.allText(), contains('Scanned words'));
        await two.extractText([3]);
        expect(second.calls, 0, reason: 'asking again reads nothing');
      });
    },
  );

  testWidgets('cancelling a longer read stops after the page being read', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final gate = Completer<void>();
      final fake = _Fake(gate: gate);
      final controller = await open(fake);
      final run = controller.extractText([0, 1, 2, 3]);
      for (var i = 0; i < 50 && controller.ocrBatch.value == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(controller.ocrBatch.value?.total, 4);
      controller.cancelExtractText();
      gate.complete();
      expect(await run, 0);
      expect(controller.ocrBatch.value, isNull);
      expect(
        await store.load(document),
        isEmpty,
        reason: 'a cancelled page is not kept',
      );
    });
  });
}
