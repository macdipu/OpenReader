import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The in-document search field every reader shows in its app bar.
///
/// Enter steps to the next match and Shift+Enter to the previous one; the
/// field keeps focus so either can be pressed again.
class ReaderSearchField extends StatelessWidget {
  const ReaderSearchField({
    super.key,
    required this.hintText,
    required this.onChanged,
    required this.onNextMatch,
    required this.onPreviousMatch,
    this.style,
    this.hintStyle,
    this.cursorColor,
  });

  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback onNextMatch;
  final VoidCallback onPreviousMatch;
  final TextStyle? style;
  final TextStyle? hintStyle;
  final Color? cursorColor;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, shift: true): onPreviousMatch,
        const SingleActivator(LogicalKeyboardKey.numpadEnter, shift: true): onPreviousMatch,
      },
      child: TextField(
        autofocus: true,
        style: style,
        cursorColor: cursorColor,
        decoration: InputDecoration(hintText: hintText, hintStyle: hintStyle, border: InputBorder.none),
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => onNextMatch(),
        onEditingComplete: () {},
      ),
    );
  }
}
