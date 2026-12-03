import 'dart:convert';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:sqflite/sqflite.dart';
import 'package:universal_document_viewer/pdf.dart' show PdfOcrLine;

import '../../../core/data/local/app_database.dart';
import '../../../core/domain/models/document_model.dart';

/// Keeps the text OCR read on a PDF's pages, so a scan is read once and not each time it is opened
/// (CR-READER-SELECT-OCR). A row belongs to the file as it was when read: if its size or modified time
/// differ, the file changed and the row is dropped, never shown on other pages.
class OcrResultStore {
  OcrResultStore({AppDatabase? appDatabase}) : _appDatabase = appDatabase ?? AppDatabase.instance;

  final AppDatabase _appDatabase;

  /// The pages of [document] read before, by page index (from 0). Empty when there are none, or the
  /// store can't be read: OCR then just runs again.
  Future<Map<int, List<PdfOcrLine>>> load(DocumentModel document) async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.query('ocr_pages', where: 'document_id = ?', whereArgs: [document.id]);
      final modified = document.modifiedAt.millisecondsSinceEpoch;
      final result = <int, List<PdfOcrLine>>{};
      var stale = false;
      for (final row in rows) {
        if (row['size_bytes'] != document.sizeBytes || row['modified_at'] != modified) {
          stale = true;
          continue;
        }
        final lines = decode(row['lines'] as String);
        if (lines != null) result[row['page'] as int] = lines;
      }
      if (stale) await clear(document.id);
      return result;
    } catch (error) {
      debugPrint('OcrResultStore.load failed: $error');
      return const {};
    }
  }

  /// Remembers what was read on [page] (from 0) of [document].
  Future<void> save(DocumentModel document, int page, List<PdfOcrLine> lines) async {
    try {
      final db = await _appDatabase.database;
      await db.insert(
        'ocr_pages',
        {
          'document_id': document.id,
          'page': page,
          'size_bytes': document.sizeBytes,
          'modified_at': document.modifiedAt.millisecondsSinceEpoch,
          'lines': encode(lines),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (error) {
      debugPrint('OcrResultStore.save failed: $error');
    }
  }

  /// Forgets everything read for the document with [documentId].
  Future<void> clear(String documentId) async {
    try {
      final db = await _appDatabase.database;
      await db.delete('ocr_pages', where: 'document_id = ?', whereArgs: [documentId]);
    } catch (error) {
      debugPrint('OcrResultStore.clear failed: $error');
    }
  }

  static String encode(List<PdfOcrLine> lines) => jsonEncode([
        for (final line in lines) [line.text, line.rect.left, line.rect.top, line.rect.right, line.rect.bottom],
      ]);

  /// The lines in [json], or null when it isn't what [encode] wrote.
  static List<PdfOcrLine>? decode(String json) {
    try {
      final list = jsonDecode(json) as List;
      return [
        for (final item in list.cast<List>())
          PdfOcrLine(
            item[0] as String,
            Rect.fromLTRB((item[1] as num).toDouble(), (item[2] as num).toDouble(), (item[3] as num).toDouble(), (item[4] as num).toDouble()),
          ),
      ];
    } catch (_) {
      return null;
    }
  }
}
