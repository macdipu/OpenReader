import 'dart:io';

import '../../core/domain/models/document_category.dart';

/// Fresh, non-persisted filesystem metadata for the File Information screen
/// (BRD 9.16, ODF-010). Re-stats the file rather than trusting the indexed
/// `DocumentModel`, which may be stale since the last scan.
///
/// Deliberately does not include a created date: Dart's [FileStat] has no
/// birth time, and [FileStat.changed] is inode-change time (not creation
/// time) on Android/Linux, so labelling it "created" would be wrong. BRD 9.16
/// lists "Metadata unavailable" as an accepted corner case, so the row is
/// left out rather than filled with a wrong value. Page/sheet/slide counts
/// and title/author are read separately and lazily by
/// `DocumentPropertiesService`, so this stat stays fast.
class FileMetadata {
  final String path;
  final String extension;
  final DocumentCategory category;
  final int sizeBytes;
  final DateTime modifiedAt;

  const FileMetadata({
    required this.path,
    required this.extension,
    required this.category,
    required this.sizeBytes,
    required this.modifiedAt,
  });
}

class FileMetadataService {
  FileMetadataService._();
  static final FileMetadataService instance = FileMetadataService._();

  /// Returns null if the file no longer exists (BRD 9.16 corner case:
  /// "File deleted after info screen opened").
  Future<FileMetadata?> read({
    required String path,
    required String extension,
    required DocumentCategory category,
  }) async {
    final file = File(path);
    if (!await file.exists()) return null;
    final stat = await file.stat();
    return FileMetadata(
      path: path,
      extension: extension,
      category: category,
      sizeBytes: stat.size,
      modifiedAt: stat.modified,
    );
  }
}
