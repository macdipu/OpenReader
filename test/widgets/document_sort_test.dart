import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openreader/core/domain/models/document_category.dart';
import 'package:openreader/core/domain/models/document_model.dart';
import 'package:openreader/core/domain/models/recent_document_model.dart';
import 'package:openreader/core/domain/repositories/favorite_repository.dart';
import 'package:openreader/core/domain/repositories/recent_repository.dart';
import 'package:openreader/core/domain/usecase/usecase.dart';
import 'package:openreader/core/presentation/controllers/document_interaction_controller.dart';
import 'package:openreader/core/presentation/widgets/document/document_sort_chip.dart';
import 'package:openreader/features/favorites/presentation/favorites_controller.dart';
import 'package:openreader/features/favorites/presentation/favorites_view.dart';
import 'package:openreader/features/recents/presentation/recents_controller.dart';
import 'package:path/path.dart' as p;

import '../helpers/test_get_app.dart';

/// BRD 7.3 "File type" sort and BRD 9.8 "Sort favorites".

DocumentModel doc(String name, {int size = 10, int modified = 1}) {
  final extension = p.extension(name).substring(1);
  return DocumentModel(
    id: '/fixtures/$name',
    path: '/fixtures/$name',
    displayName: name,
    extension: extension,
    category: DocumentCategory.fromExtension(extension),
    sizeBytes: size,
    modifiedAt: DateTime.fromMillisecondsSinceEpoch(modified),
    lastSeenAt: DateTime.fromMillisecondsSinceEpoch(1),
  );
}

List<String> names(List<DocumentModel> list) => [for (final d in list) d.displayName];

class FixtureFavorites implements FavoriteRepository {
  FixtureFavorites([this.items = const []]);
  final List<DocumentModel> items;
  @override
  ResultFuture<List<DocumentModel>> getFavorites() async => Right(items);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FixtureRecents implements RecentRepository {
  @override
  ResultFuture<List<RecentDocumentModel>> getRecents() async => const Right([]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('DocumentSortMode.fileType', () {
    test('is labelled as in BRD 7.3', () {
      expect(DocumentSortMode.fileType.label, 'File type');
    });

    test('groups by format label, then name A-Z within a format', () {
      final list = [
        doc('zeta.pdf'),
        doc('Notes.docx'),
        doc('alpha.txt'),
        doc('beta.pdf'),
        doc('readme.md'),
        doc('Alpha.pdf'),
        doc('sheet.xlsx'),
      ]..sort(DocumentSortMode.fileType.compare);
      // Excel, Markdown, PDF, Text, Word (Markdown is its own format, as on its badge).
      expect(names(list), ['sheet.xlsx', 'readme.md', 'Alpha.pdf', 'beta.pdf', 'zeta.pdf', 'alpha.txt', 'Notes.docx']);
    });

    test('other modes keep their order', () {
      final a = doc('a.pdf', size: 3, modified: 2);
      final b = doc('B.txt', size: 1, modified: 3);
      final c = doc('c.docx', size: 2);
      List<String> sorted(DocumentSortMode mode) => names([c, a, b]..sort(mode.compare));
      expect(sorted(DocumentSortMode.nameAsc), ['a.pdf', 'B.txt', 'c.docx']);
      expect(sorted(DocumentSortMode.nameDesc), ['c.docx', 'B.txt', 'a.pdf']);
      expect(sorted(DocumentSortMode.newestFirst), ['B.txt', 'a.pdf', 'c.docx']);
      expect(sorted(DocumentSortMode.oldestFirst), ['c.docx', 'a.pdf', 'B.txt']);
      expect(sorted(DocumentSortMode.largestFirst), ['a.pdf', 'c.docx', 'B.txt']);
      expect(sorted(DocumentSortMode.smallestFirst), ['B.txt', 'c.docx', 'a.pdf']);
    });
  });

  group('Favorites sort', () {
    // Saved order: most recently favorited first.
    final saved = [doc('report.pdf', size: 5), doc('Agenda.docx', size: 50), doc('data.csv', size: 20)];

    setUp(() {
      Get.testMode = true;
      Get.put(DocumentInteractionController(favoriteRepository: FixtureFavorites(), recentRepository: FixtureRecents()));
    });
    tearDown(Get.reset);

    Future<FavoritesController> loaded() async {
      final controller = FavoritesController(favoriteRepository: FixtureFavorites(saved));
      await controller.load();
      return controller;
    }

    test('keeps the saved order until a sort is chosen', () async {
      final controller = await loaded();
      expect(controller.sortMode.value, isNull);
      expect(names(controller.filtered), ['report.pdf', 'Agenda.docx', 'data.csv']);
    });

    test('applies the chosen sort after the search and format filters', () async {
      final controller = await loaded();
      controller.setSort(DocumentSortMode.nameAsc);
      expect(names(controller.filtered), ['Agenda.docx', 'data.csv', 'report.pdf']);
      controller.setSort(DocumentSortMode.largestFirst);
      expect(names(controller.filtered), ['Agenda.docx', 'data.csv', 'report.pdf']);
      controller.setSort(DocumentSortMode.fileType);
      expect(names(controller.filtered), ['data.csv', 'report.pdf', 'Agenda.docx']);
      controller.setSearchQuery('a');
      controller.selectCategory(DocumentCategory.word);
      expect(names(controller.filtered), ['Agenda.docx']);
      controller.selectCategory(null);
      controller.setSort(null);
      expect(names(controller.filtered), ['Agenda.docx', 'data.csv']);
    });

    testWidgets('the Library sort chip offers the saved order and every sort mode', (tester) async {
      final controller = Get.put(FavoritesController(favoriteRepository: FixtureFavorites(saved)));
      Get.put(RecentsController(recentRepository: FixtureRecents()));
      await tester.pumpWidget(const TestGetApp(home: FavoritesView()));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentSortChip), findsOneWidget);
      expect(find.text(FavoritesController.recentlyFavoritedLabel), findsOneWidget);

      await tester.tap(find.byType(DocumentSortChip));
      await tester.pumpAndSettle();
      for (final mode in DocumentSortMode.values) {
        expect(find.text(mode.label), findsOneWidget);
      }
      await tester.tap(find.text('File type'));
      await tester.pumpAndSettle();
      expect(controller.sortMode.value, DocumentSortMode.fileType);
      expect(find.text('File type'), findsOneWidget);

      await tester.tap(find.byType(DocumentSortChip));
      await tester.pumpAndSettle();
      await tester.tap(find.text(FavoritesController.recentlyFavoritedLabel).last);
      await tester.pumpAndSettle();
      expect(controller.sortMode.value, isNull);
    });

    testWidgets('no sort chip without favorites', (tester) async {
      Get.put(FavoritesController(favoriteRepository: FixtureFavorites()));
      Get.put(RecentsController(recentRepository: FixtureRecents()));
      await tester.pumpWidget(const TestGetApp(home: FavoritesView()));
      await tester.pumpAndSettle();
      expect(find.byType(DocumentSortChip), findsNothing);
      expect(find.text('No favorite documents yet.'), findsOneWidget);
    });
  });

  group('DocumentSortChip', () {
    testWidgets('without a default label shows the mode and lists only the sort modes', (tester) async {
      DocumentSortMode? picked;
      await tester.pumpWidget(TestGetApp(
        home: Scaffold(
          body: DocumentSortChip(mode: DocumentSortMode.nameAsc, onSelected: (m) => picked = m),
        ),
      ));
      expect(find.text('Name A–Z'), findsOneWidget);
      await tester.tap(find.byType(DocumentSortChip));
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenuItem<({DocumentSortMode? mode})>), findsNWidgets(DocumentSortMode.values.length));
      await tester.tap(find.text('File type'));
      await tester.pumpAndSettle();
      expect(picked, DocumentSortMode.fileType);
    });
  });
}
