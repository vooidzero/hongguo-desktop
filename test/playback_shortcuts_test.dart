import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongguo_desktop/playback_shortcuts.dart';

void main() {
  testWidgets(
    'Space toggles once, overrides buttons, and respects text and dialogs',
    (tester) async {
      var toggles = 0, clicks = 0;
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: PlaybackShortcuts(
            onToggle: () => toggles++,
            child: Scaffold(
              body: Column(
                children: [
                  TextButton(
                    focusNode: focus,
                    onPressed: () => clicks++,
                    child: const Text('episode'),
                  ),
                  const TextField(),
                  Builder(
                    builder: (context) => TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) =>
                            const AlertDialog(content: Text('dialog')),
                      ),
                      child: const Text('open'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      expect(toggles, 1);
      expect(clicks, 0);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(toggles, 1);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(toggles, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(toggles, 1);
    },
  );
}
