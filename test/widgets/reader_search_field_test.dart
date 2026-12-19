import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openreader/core/presentation/widgets/reader/reader_search_field.dart';

void main() {
  Future<List<String>> pumpField(WidgetTester tester) async {
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            title: ReaderSearchField(
              hintText: 'Search in document',
              onChanged: (q) => calls.add('query:$q'),
              onNextMatch: () => calls.add('next'),
              onPreviousMatch: () => calls.add('previous'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return calls;
  }

  group('ReaderSearchField', () {
    testWidgets('takes focus and reports typed queries', (tester) async {
      final calls = await pumpField(tester);
      await tester.enterText(find.byType(TextField), 'cat');
      expect(calls, ['query:cat']);
      expect(tester.testTextInput.hasAnyClients, isTrue);
    });

    testWidgets('Enter steps to the next match and keeps focus', (tester) async {
      final calls = await pumpField(tester);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(calls, ['next', 'next']);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasFocus, isTrue);
    });

    testWidgets('Shift+Enter steps to the previous match and keeps focus', (tester) async {
      final calls = await pumpField(tester);
      for (final enter in [LogicalKeyboardKey.enter, LogicalKeyboardKey.numpadEnter]) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      }
      await tester.pump();
      expect(calls, ['previous', 'previous']);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasFocus, isTrue);
    });

    testWidgets('plain Enter key does not step backwards', (tester) async {
      final calls = await pumpField(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(calls, isNot(contains('previous')));
    });
  });
}
