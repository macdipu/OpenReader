import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:universal_document_viewer/universal_document_viewer.dart';

import '../../core/domain/models/document_category.dart';

/// Document-level properties for the File Information screen (BRD 9.16):
/// page count (PDF), sheet count (spreadsheet), slide count (presentation)
/// and title/author when the file records them.
///
/// Every field is nullable: BRD 9.16 lists "Metadata unavailable" as an
/// accepted corner case, so a value the file doesn't hold (or can't be read)
/// is left out rather than guessed.
class DocumentProperties {
  final int? pageCount;
  final int? sheetCount;
  final int? slideCount;
  final String? title;
  final String? author;

  const DocumentProperties({this.pageCount, this.sheetCount, this.slideCount, this.title, this.author});

  static const empty = DocumentProperties();

  bool get isEmpty =>
      pageCount == null && sheetCount == null && slideCount == null && title == null && author == null;
}

/// Opens a PDF and returns its page count, or null if it can't be opened
/// (e.g. password-protected or damaged).
typedef PdfPageCounter = Future<int?> Function(String path);

/// Reads [DocumentProperties] off the UI thread.
///
/// - PDF page count comes from universal_document_viewer's `PdfiumDocument`,
///   which opens the file in its own worker isolate without rendering pages.
///   The Kit doesn't expose PDF document info (title/author), so those stay
///   unavailable for PDFs.
/// - OOXML (`.docx`, `.xlsx`, `.pptx`) properties come from the ZIP parts the
///   counts are declared in (`xl/workbook.xml`, `ppt/presentation.xml`) and
///   `docProps/core.xml`, read in a background isolate straight from the
///   file: only the central directory and those small parts are read, never
///   the whole document. The Kit's own parsers would load the full workbook
///   or presentation just to count it.
class DocumentPropertiesService {
  DocumentPropertiesService({PdfPageCounter? pdfPageCounter})
      : _pdfPageCounter = pdfPageCounter ?? _kitPdfPageCount;

  static final DocumentPropertiesService instance = DocumentPropertiesService();

  final PdfPageCounter _pdfPageCounter;

  /// Never throws: any failure yields [DocumentProperties.empty].
  Future<DocumentProperties> read({required String path, required DocumentCategory category}) async {
    try {
      switch (category) {
        case DocumentCategory.pdf:
          final pages = await _pdfPageCounter(path);
          return DocumentProperties(pageCount: pages);
        case DocumentCategory.word:
        case DocumentCategory.excel:
        case DocumentCategory.powerpoint:
          return await Isolate.run(() => readOoxmlProperties(path, category));
        case DocumentCategory.text:
        case DocumentCategory.csv:
        case DocumentCategory.unknown:
          return DocumentProperties.empty;
      }
    } catch (_) {
      return DocumentProperties.empty;
    }
  }

  static Future<int?> _kitPdfPageCount(String path) async {
    final document = await PdfiumDocument.openFile(path);
    try {
      return document.pageCount;
    } finally {
      await document.close();
    }
  }

  /// Largest single XML part read for properties. The parts read here are
  /// normally a few KiB; anything bigger is treated as unavailable.
  static const int maxPartBytes = 4 * 1024 * 1024;

  /// Synchronous OOXML read; call it from a background isolate.
  static DocumentProperties readOoxmlProperties(String path, DocumentCategory category) {
    final file = File(path);
    if (file.lengthSync() > ZipSafetyGuard.maxFileBytes) return DocumentProperties.empty;
    final input = InputFileStream(path);
    try {
      final decoder = ZipDecoder();
      final archive = decoder.decodeStream(input);
      if (decoder.directory.filePosition < 0 || archive.length > ZipSafetyGuard.maxEntryCount) {
        return DocumentProperties.empty;
      }

      String? part(String name) {
        final entry = archive.findFile(name);
        if (entry == null || entry.size > maxPartBytes) return null;
        final bytes = entry.readBytes();
        return bytes == null ? null : utf8.decode(bytes, allowMalformed: true);
      }

      final core = part('docProps/core.xml');
      final title = core == null ? null : _coreText(core, 'title');
      final author = core == null ? null : _coreText(core, 'creator');

      return switch (category) {
        DocumentCategory.excel => DocumentProperties(
            sheetCount: _countElements(part('xl/workbook.xml'), 'sheet'),
            title: title,
            author: author,
          ),
        DocumentCategory.powerpoint => DocumentProperties(
            slideCount: _countElements(part('ppt/presentation.xml'), 'sldId'),
            title: title,
            author: author,
          ),
        _ => DocumentProperties(title: title, author: author),
      };
    } finally {
      input.closeSync();
    }
  }

  /// Counts `<sheet …>` / `<p:sldId …>` elements (any namespace prefix).
  /// The trailing `[\s/>]` keeps `<sheets>` and `<p:sldIdLst>` out.
  static int? _countElements(String? xml, String localName) {
    if (xml == null) return null;
    return RegExp('<(?:[A-Za-z_][\\w.-]*:)?$localName[\\s/>]').allMatches(xml).length;
  }

  /// The text of `<dc:{localName}>` in docProps/core.xml, entity-decoded and
  /// trimmed; null when absent or blank.
  static String? _coreText(String xml, String localName) {
    final match = RegExp('<(?:[A-Za-z_][\\w.-]*:)?$localName(?:\\s[^>]*)?>(.*?)</(?:[A-Za-z_][\\w.-]*:)?$localName>',
            dotAll: true)
        .firstMatch(xml);
    final text = match == null ? null : _unescapeXml(match.group(1)!).trim();
    return text == null || text.isEmpty ? null : text;
  }

  static String _unescapeXml(String text) => text.replaceAllMapped(
        RegExp(r'&(#x[0-9A-Fa-f]+|#\d+|amp|lt|gt|quot|apos);'),
        (m) {
          final entity = m.group(1)!;
          switch (entity) {
            case 'amp':
              return '&';
            case 'lt':
              return '<';
            case 'gt':
              return '>';
            case 'quot':
              return '"';
            case 'apos':
              return "'";
          }
          final code = entity.startsWith('#x')
              ? int.tryParse(entity.substring(2), radix: 16)
              : int.tryParse(entity.substring(1));
          return code == null || code > 0x10FFFF ? m.group(0)! : String.fromCharCode(code);
        },
      );
}
