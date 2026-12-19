import 'package:equatable/equatable.dart';
import 'package:universal_document_viewer/markdown.dart' show MarkdownController;

import 'document_category.dart';

class DocumentModel extends Equatable {
  final String id;
  final String path;
  final String displayName;
  final String extension;
  final DocumentCategory category;
  final int sizeBytes;
  final DateTime modifiedAt;
  final DateTime lastSeenAt;

  const DocumentModel({
    required this.id,
    required this.path,
    required this.displayName,
    required this.extension,
    required this.category,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.lastSeenAt,
  });

  DocumentModel copyWith({
    DateTime? lastSeenAt,
    bool? exists,
  }) {
    return DocumentModel(
      id: id,
      path: path,
      displayName: displayName,
      extension: extension,
      category: category,
      sizeBytes: sizeBytes,
      modifiedAt: modifiedAt,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'path': path,
        'display_name': displayName,
        'extension': extension,
        'category': category.name,
        'size_bytes': sizeBytes,
        'modified_at': modifiedAt.millisecondsSinceEpoch,
        'last_seen_at': lastSeenAt.millisecondsSinceEpoch,
      };

  factory DocumentModel.fromMap(Map<String, Object?> map) {
    return DocumentModel(
      id: map['id'] as String,
      path: map['path'] as String,
      displayName: map['display_name'] as String,
      extension: map['extension'] as String,
      category: DocumentCategory.fromName(map['category'] as String),
      sizeBytes: map['size_bytes'] as int,
      modifiedAt: DateTime.fromMillisecondsSinceEpoch(map['modified_at'] as int),
      lastSeenAt: DateTime.fromMillisecondsSinceEpoch(map['last_seen_at'] as int),
    );
  }

  /// The short format badge: Markdown files show MD, not their Text category's TXT.
  String get badgeCode => MarkdownController.isMarkdownExtension(extension) ? 'MD' : category.shortCode;

  /// The format name for display: Markdown files say Markdown, not Text.
  String get formatLabel => MarkdownController.isMarkdownExtension(extension) ? 'Markdown' : category.label;

  @override
  List<Object?> get props => [id, path, displayName, extension, category, sizeBytes, modifiedAt, lastSeenAt];
}

enum DocumentSortMode {
  nameAsc,
  nameDesc,
  newestFirst,
  oldestFirst,
  largestFirst,
  smallestFirst,

  /// BRD 7.3 "File type": grouped by format ([DocumentModel.formatLabel],
  /// A-Z), then by name A-Z within a format (the BRD names no secondary order).
  fileType,
}

extension DocumentSortModeLabel on DocumentSortMode {
  String get label {
    switch (this) {
      case DocumentSortMode.nameAsc:
        return 'Name A–Z';
      case DocumentSortMode.nameDesc:
        return 'Name Z–A';
      case DocumentSortMode.newestFirst:
        return 'Newest modified first';
      case DocumentSortMode.oldestFirst:
        return 'Oldest modified first';
      case DocumentSortMode.largestFirst:
        return 'Largest file first';
      case DocumentSortMode.smallestFirst:
        return 'Smallest file first';
      case DocumentSortMode.fileType:
        return 'File type';
    }
  }

  /// Orders two documents for this mode: `list.sort(mode.compare)`.
  int compare(DocumentModel a, DocumentModel b) => switch (this) {
        DocumentSortMode.nameAsc => _byName(a, b),
        DocumentSortMode.nameDesc => _byName(b, a),
        DocumentSortMode.newestFirst => b.modifiedAt.compareTo(a.modifiedAt),
        DocumentSortMode.oldestFirst => a.modifiedAt.compareTo(b.modifiedAt),
        DocumentSortMode.largestFirst => b.sizeBytes.compareTo(a.sizeBytes),
        DocumentSortMode.smallestFirst => a.sizeBytes.compareTo(b.sizeBytes),
        DocumentSortMode.fileType => _byType(a, b),
      };

  static int _byName(DocumentModel a, DocumentModel b) =>
      a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());

  static int _byType(DocumentModel a, DocumentModel b) {
    final type = a.formatLabel.toLowerCase().compareTo(b.formatLabel.toLowerCase());
    return type != 0 ? type : _byName(a, b);
  }
}
