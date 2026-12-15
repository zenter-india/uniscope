import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Puts the keyboard away when the writer is done typing, like the "Done" in
/// Instagram's text editor, so the controls under the card are all reachable.
class KeyboardDoneButton extends StatelessWidget {
  const KeyboardDoneButton({super.key});

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () => FocusManager.instance.primaryFocus?.unfocus(),
      // Compact, so showing or hiding it never changes the header's height
      // and the card under it doesn't jump.
      style: TextButton.styleFrom(
        minimumSize: Size.zero,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: AppColors.primary,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      ),
      child: const Text('Done'),
    );
  }
}

/// Watches whether a text box has focus, so a screen can show
/// [KeyboardDoneButton] only while someone is typing. Call [attach] in
/// initState and [detach] in dispose.
mixin TypingWatch<T extends StatefulWidget> on State<T> {
  bool typing = false;

  void attach() => FocusManager.instance.addListener(_onFocus);

  void detach() => FocusManager.instance.removeListener(_onFocus);

  void _onFocus() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    final now =
        ctx != null &&
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
    if (now != typing && mounted) setState(() => typing = now);
  }
}
