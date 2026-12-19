import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreader/core/domain/models/document_category.dart';
import 'package:openreader/services/utilities/document_properties_service.dart';
import 'package:path/path.dart' as p;

const _core = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/">
  <dc:title>Q3 Plan &amp; Budget</dc:title>
  <dc:creator> Ada Lovelace </dc:creator>
</cp:coreProperties>''';

void main() {
  late Directory root;
  setUp(() async => root = await Directory.systemTemp.createTemp('openreader-properties-'));
  tearDown(() async => root.delete(recursive: true));

  File zip(String name, Map<String, String> parts) {
    final archive = Archive();
    parts.forEach((path, text) {
      final bytes = utf8.encode(text);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    });
    return File(p.join(root.path, name))..writeAsBytesSync(ZipEncoder().encode(archive));
  }

  final service = DocumentPropertiesService(pdfPageCounter: (_) async => 12);

  test('PDF: page count from the PDF counter, no title/author', () async {
    final result = await service.read(path: 'any.pdf', category: DocumentCategory.pdf);
    expect(result.pageCount, 12);
    expect(result.title, isNull);
    expect(result.author, isNull);
  });

  test('PDF that cannot be opened yields no properties', () async {
    final failing = DocumentPropertiesService(pdfPageCounter: (_) async => throw Exception('encrypted'));
    final result = await failing.read(path: 'locked.pdf', category: DocumentCategory.pdf);
    expect(result.isEmpty, isTrue);
  });

  test('XLSX: sheet count (not <sheets>) plus title and author', () async {
    final file = zip('book.xlsx', {
      'docProps/core.xml': _core,
      'xl/workbook.xml': '<workbook><sheets><sheet name="A" sheetId="1"/>'
          '<sheet name="B" sheetId="2" state="hidden"/><x:sheet name="C"/></sheets></workbook>',
    });
    final result = await service.read(path: file.path, category: DocumentCategory.excel);
    expect(result.sheetCount, 3);
    expect(result.title, 'Q3 Plan & Budget');
    expect(result.author, 'Ada Lovelace');
    expect(result.slideCount, isNull);
  });

  test('PPTX: slide count (not <p:sldIdLst>)', () async {
    final file = zip('deck.pptx', {
      'ppt/presentation.xml': '<p:presentation><p:sldIdLst><p:sldId id="256" r:id="rId2"/>'
          '<p:sldId id="257" r:id="rId3"/></p:sldIdLst></p:presentation>',
    });
    final result = await service.read(path: file.path, category: DocumentCategory.powerpoint);
    expect(result.slideCount, 2);
    expect(result.author, isNull);
  });

  test('DOCX: title and author only; blank creator is left out', () async {
    final file = zip('memo.docx', {
      'docProps/core.xml': '<cp:coreProperties><dc:title>Memo &#x41;&#66;</dc:title><dc:creator>  </dc:creator>'
          '</cp:coreProperties>',
      'word/document.xml': '<w:document/>',
    });
    final result = await service.read(path: file.path, category: DocumentCategory.word);
    expect(result.title, 'Memo AB');
    expect(result.author, isNull);
    expect(result.pageCount, isNull);
  });

  test('OOXML without docProps/core.xml yields no title/author', () async {
    final file = zip('bare.docx', {'word/document.xml': '<w:document/>'});
    final result = await service.read(path: file.path, category: DocumentCategory.word);
    expect(result.isEmpty, isTrue);
  });

  test('damaged or missing OOXML yields no properties, never throws', () async {
    final garbage = File(p.join(root.path, 'broken.xlsx'))..writeAsStringSync('not a zip');
    expect((await service.read(path: garbage.path, category: DocumentCategory.excel)).isEmpty, isTrue);
    final missing = p.join(root.path, 'gone.pptx');
    expect((await service.read(path: missing, category: DocumentCategory.powerpoint)).isEmpty, isTrue);
  });

  test('text and CSV have no document properties', () async {
    expect((await service.read(path: 'a.txt', category: DocumentCategory.text)).isEmpty, isTrue);
    expect((await service.read(path: 'a.csv', category: DocumentCategory.csv)).isEmpty, isTrue);
  });
}
