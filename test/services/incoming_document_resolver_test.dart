import 'dart:io';

import 'package:openreader/core/domain/error/failure.dart';
import 'package:openreader/core/domain/models/document_category.dart';
import 'package:openreader/core/domain/models/document_model.dart';
import 'package:openreader/core/domain/repositories/document_repository.dart';
import 'package:openreader/core/domain/usecase/usecase.dart';
import 'package:openreader/services/platform_integration/incoming_document_resolver.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class FixtureDocumentRepository implements DocumentRepository {
  DocumentModel? indexed;
  bool failIndexing = false;

  @override
  ResultFuture<DocumentModel> indexDocument(DocumentModel document) async {
    if (failIndexing) return const Left(LocalDatabaseQueryFailure('boom'));
    indexed = document;
    return Right(document);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory root;
  late FixtureDocumentRepository repository;
  late IncomingDocumentResolver resolver;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('openreader-incoming-');
    repository = FixtureDocumentRepository();
    resolver = IncomingDocumentResolver(documentRepository: repository);
  });

  tearDown(() async {
    await root.delete(recursive: true);
  });

  test('resolves and indexes a supported file (BRD §7.7 steps 3-5)', () async {
    final file = File(p.join(root.path, 'shared.pdf'));
    await file.writeAsBytes([1, 2, 3, 4]);

    final resolution = await resolver.resolve(file.path);

    expect(resolution.outcome, IncomingDocumentOutcome.success);
    expect(resolution.document?.category, DocumentCategory.pdf);
    expect(resolution.document?.displayName, 'shared.pdf');
    expect(resolution.document?.sizeBytes, 4);
    expect(repository.indexed?.path, file.path);
  });

  test(
    'falls back to the MIME type when the filename has no usable extension',
    () async {
      final file = File(p.join(root.path, 'file_1700000000000.null'));
      await file.writeAsBytes([1, 2]);

      final resolution = await resolver.resolve(
        file.path,
        mimeType: 'text/markdown',
      );

      expect(resolution.outcome, IncomingDocumentOutcome.success);
      expect(resolution.document?.category, DocumentCategory.text);
      expect(resolution.document?.extension, 'md');
    },
  );

  test(
    'an unknown extension with an unknown MIME type is unsupported',
    () async {
      final file = File(p.join(root.path, 'blob.bin'));
      await file.writeAsBytes([1]);

      final resolution = await resolver.resolve(
        file.path,
        mimeType: 'application/octet-stream',
      );

      expect(resolution.outcome, IncomingDocumentOutcome.unsupported);
    },
  );

  test('extension matching is case-insensitive', () async {
    final file = File(p.join(root.path, 'SHARED.XLSX'));
    await file.writeAsBytes([1]);

    final resolution = await resolver.resolve(file.path);

    expect(resolution.outcome, IncomingDocumentOutcome.success);
    expect(resolution.document?.category, DocumentCategory.excel);
  });

  test('rejects a genuinely unsupported extension without indexing (BRD §13 "Unsupported format")', () async {
    final file = File(p.join(root.path, 'archive.zip'));
    await file.writeAsBytes([1]);

    final resolution = await resolver.resolve(file.path);

    expect(resolution.outcome, IncomingDocumentOutcome.unsupported);
    expect(repository.indexed, isNull);
  });

  test(
    'accepts PowerPoint (.pptx) now that it has a reader (CR-OPENREADER-PPTX)',
    () async {
      final file = File(p.join(root.path, 'deck.pptx'));
      await file.writeAsBytes([1]);

      final resolution = await resolver.resolve(file.path);

      expect(resolution.outcome, IncomingDocumentOutcome.success);
      expect(resolution.document?.category, DocumentCategory.powerpoint);
    },
  );

  test(
    'a .pptx shared without an extension is recognized by its MIME type',
    () async {
      final file = File(p.join(root.path, 'shared'));
      await file.writeAsBytes([1]);

      final resolution = await resolver.resolve(
        file.path,
        mimeType: 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      );

      expect(resolution.outcome, IncomingDocumentOutcome.success);
      expect(resolution.document?.category, DocumentCategory.powerpoint);
    },
  );

  test('rejects legacy binary .ppt, which the reader cannot parse', () async {
    final file = File(p.join(root.path, 'deck.ppt'));
    await file.writeAsBytes([1]);

    final resolution = await resolver.resolve(file.path);

    expect(resolution.outcome, IncomingDocumentOutcome.unsupported);
    expect(repository.indexed, isNull);
  });

  test(
    'reports inaccessible for a path that does not exist, without indexing',
    () async {
      final resolution = await resolver.resolve(
        p.join(root.path, 'missing.pdf'),
      );

      expect(resolution.outcome, IncomingDocumentOutcome.inaccessible);
      expect(repository.indexed, isNull);
    },
  );

  test('reports inaccessible when indexing itself fails', () async {
    repository.failIndexing = true;
    final file = File(p.join(root.path, 'shared.txt'));
    await file.writeAsBytes([1]);

    final resolution = await resolver.resolve(file.path);

    expect(resolution.outcome, IncomingDocumentOutcome.inaccessible);
    expect(resolution.document, isNull);
  });

  group('extensionOf', () {
    test('reads the extension of a content:// URI that carries a query string', () {
      // Messenger-style URI: without stripping the query this used to be
      // "pdf?s=1", which made a valid PDF look unsupported.
      const uri =
          'content://com.facebook.orca.securefileprovider/temp/DSE%20Candle%20Desk.pdf?s=1';

      expect(IncomingDocumentResolver.extensionOf(uri), 'pdf');
    });

    test('ignores fragments and normalizes case', () {
      expect(
        IncomingDocumentResolver.extensionOf(
          'content://provider/doc.DOCX#page=2',
        ),
        'docx',
      );
    });

    test('still reads a plain file path', () {
      expect(
        IncomingDocumentResolver.extensionOf(
          '/storage/emulated/0/Download/report.PDF',
        ),
        'pdf',
      );
    });

    test('returns empty for a path without an extension', () {
      expect(
        IncomingDocumentResolver.extensionOf('content://provider/12345'),
        '',
      );
    });
  });
}
