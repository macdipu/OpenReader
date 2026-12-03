import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:openreader/core/domain/models/document_category.dart';
import 'package:openreader/core/domain/models/document_model.dart';
import 'package:openreader/core/presentation/widgets/show_dialog/file_choice_dialogs.dart';

import '../helpers/test_get_app.dart';

/// The question asked when a file opened from another app is closed (CR-FILE-RELOCATE): the copy is
/// not kept unless the user says so.
void main() {
  final document = DocumentModel(
    id: '/files/incoming/a_report.pdf',
    path: '/files/incoming/a_report.pdf',
    displayName: 'report.pdf',
    extension: 'pdf',
    category: DocumentCategory.pdf,
    sizeBytes: 2048,
    modifiedAt: DateTime(2026),
    lastSeenAt: DateTime(2026),
  );

  Future<Future<SharedCopyDecision>> open(WidgetTester tester) async {
    await tester.pumpWidget(TestGetApp(home: const Scaffold(body: SizedBox())));
    final answer = showSharedCopyDialog(document: document);
    await tester.pumpAndSettle();
    return answer;
  }

  testWidgets(
    'asks plainly, with Don\'t keep first and nothing remembered by default',
    (tester) async {
      await open(tester);
      expect(find.text('Keep a copy of this file?'), findsOneWidget);
      expect(find.text('report.pdf'), findsOneWidget);
      expect(find.text("Don't keep"), findsOneWidget);
      expect(find.text('Keep'), findsOneWidget);
      expect(find.text('Save a copy to my device…'), findsOneWidget);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const Key('shared-copy-remember')),
            )
            .value,
        isFalse,
      );
      expect(
        tester.getTopLeft(find.text("Don't keep")).dx,
        lessThan(tester.getTopLeft(find.text('Keep')).dx),
      );
    },
  );

  testWidgets('closing the sheet without choosing means Don\'t keep', (
    tester,
  ) async {
    final answer = await open(tester);
    await tester.tapAt(
      const Offset(200, 40),
    ); // the dimmed area above the sheet
    await tester.pumpAndSettle();
    final decision = await answer;
    expect(decision.choice, SharedCopyChoice.remove);
    expect(decision.remember, isFalse);
  });

  testWidgets('Keep keeps, and Don\'t ask again remembers it', (tester) async {
    final answer = await open(tester);
    await tester.tap(find.byKey(const Key('shared-copy-remember')));
    await tester.tap(find.text('Keep'));
    await tester.pumpAndSettle();
    final decision = await answer;
    expect(decision.choice, SharedCopyChoice.keep);
    expect(decision.remember, isTrue);
  });

  testWidgets("Don't keep without the box asks again next time", (
    tester,
  ) async {
    final answer = await open(tester);
    await tester.tap(find.text("Don't keep"));
    await tester.pumpAndSettle();
    final decision = await answer;
    expect(decision.choice, SharedCopyChoice.remove);
    expect(decision.remember, isFalse);
  });
}
