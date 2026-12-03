import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:openreader/core/data/local/app_database.dart';
import 'package:openreader/core/domain/models/document_category.dart';
import 'package:openreader/core/domain/models/document_model.dart';
import 'package:openreader/features/ocr/data/ocr_result_store.dart';
import 'package:openreader/features/ocr/presentation/ocr_scope_sheet.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:universal_document_viewer/pdf.dart';

DocumentModel doc({int size = 10, int modified = 1}) => DocumentModel(
  id: '/a/scan.pdf',
  path: '/a/scan.pdf',
  displayName: 'scan.pdf',
  extension: 'pdf',
  category: DocumentCategory.pdf,
  sizeBytes: size,
  modifiedAt: DateTime.fromMillisecondsSinceEpoch(modified),
  lastSeenAt: DateTime.fromMillisecondsSinceEpoch(100),
);

Future<void> index(AppDatabase database, DocumentModel d) async {
  final db = await database.database;
  await db.insert('documents', {
    'id': d.id,
    'path': d.path,
    'display_name': d.displayName,
    'extension': d.extension,
    'category': d.category.name,
    'size_bytes': d.sizeBytes,
    'modified_at': d.modifiedAt.millisecondsSinceEpoch,
    'last_seen_at': 100,
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory temporary;
  late AppDatabase database;
  late OcrResultStore store;
  const lines = [
    PdfOcrLine('Scanned বাংলা words', Rect.fromLTWH(1, 2, 300, 40)),
    PdfOcrLine('second', Rect.fromLTRB(5, 60, 90, 80)),
  ];

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('openreader-ocr-store-');
    database = AppDatabase(
      factory: databaseFactoryFfi,
      path: p.join(temporary.path, 'index.db'),
    );
    store = OcrResultStore(appDatabase: database);
    await index(database, doc());
  });
  tearDown(() async {
    await database.close();
    await temporary.delete(recursive: true);
  });

  group('OcrResultStore', () {
    test(
      'what was read comes back, page by page, text and boxes intact',
      () async {
        await store.save(doc(), 3, lines);
        await store.save(doc(), 5, const []);
        final loaded = await store.load(doc());
        expect(loaded.keys, unorderedEquals([3, 5]));
        expect(loaded[3]!.map((l) => l.text), [
          'Scanned বাংলা words',
          'second',
        ]);
        expect(loaded[3]![0].rect, const Rect.fromLTWH(1, 2, 300, 40));
        expect(
          loaded[5],
          isEmpty,
          reason: 'a page with no text is remembered too',
        );
      },
    );

    test('reading a page again replaces it', () async {
      await store.save(doc(), 3, lines);
      await store.save(doc(), 3, const [
        PdfOcrLine('new', Rect.fromLTWH(0, 0, 1, 1)),
      ]);
      expect((await store.load(doc()))[3]!.single.text, 'new');
    });

    test('a changed file does not get the old text', () async {
      await store.save(doc(), 3, lines);
      expect(await store.load(doc(size: 11)), isEmpty);
      expect(await store.load(doc(modified: 2)), isEmpty);
      expect(
        await store.load(doc()),
        isEmpty,
        reason: 'the stale rows were dropped',
      );
    });

    test('another document has its own', () async {
      await store.save(doc(), 3, lines);
      final other = DocumentModel(
        id: '/b.pdf',
        path: '/b.pdf',
        displayName: 'b.pdf',
        extension: 'pdf',
        category: DocumentCategory.pdf,
        sizeBytes: 10,
        modifiedAt: DateTime.fromMillisecondsSinceEpoch(1),
        lastSeenAt: DateTime.fromMillisecondsSinceEpoch(1),
      );
      expect(await store.load(other), isEmpty);
    });

    test('removing the document removes its pages', () async {
      await store.save(doc(), 3, lines);
      await (await database.database).delete('documents');
      expect(await store.load(doc()), isEmpty);
    });

    test('damaged text is ignored, not a crash', () {
      expect(OcrResultStore.decode('not json'), isNull);
      expect(OcrResultStore.decode('[["a",1]]'), isNull);
    });

    test('a database from before this table gets it on upgrade', () async {
      final path = p.join(temporary.path, 'old.db');
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 4,
          onCreate: (db, _) => db.execute(
            'CREATE TABLE documents (id TEXT PRIMARY KEY, path TEXT NOT NULL UNIQUE, display_name TEXT NOT NULL, '
            'extension TEXT NOT NULL, category TEXT NOT NULL, size_bytes INTEGER NOT NULL, modified_at INTEGER NOT NULL, '
            'last_seen_at INTEGER NOT NULL, keep_state TEXT)',
          ),
        ),
      );
      await old.close();
      final upgraded = AppDatabase(factory: databaseFactoryFfi, path: path);
      addTearDown(upgraded.close);
      await index(upgraded, doc());
      final upgradedStore = OcrResultStore(appDatabase: upgraded);
      await upgradedStore.save(doc(), 0, lines);
      expect((await upgradedStore.load(doc())).keys, [0]);
    });
  });

  group('ocrPagesInRange', () {
    test(
      'gives the pages, from 0',
      () => expect(ocrPagesInRange('2', '4', 10), [1, 2, 3]),
    );
    test(
      'a last page past the end stops at the end',
      () => expect(ocrPagesInRange('9', '20', 10), [8, 9]),
    );
    test('one page', () => expect(ocrPagesInRange(' 3 ', '3', 10), [2]));
    test('not a range', () {
      expect(ocrPagesInRange('', '4', 10), isNull);
      expect(ocrPagesInRange('a', '4', 10), isNull);
      expect(ocrPagesInRange('0', '4', 10), isNull);
      expect(ocrPagesInRange('5', '4', 10), isNull);
      expect(ocrPagesInRange('11', '12', 10), isNull);
    });
  });
}
