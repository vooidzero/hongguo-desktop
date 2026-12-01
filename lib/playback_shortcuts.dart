import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Handle Space before a focused episode button can activate itself.
class PlaybackShortcuts extends StatefulWidget {
  const PlaybackShortcuts({super.key, required this.child, this.onToggle});
  final Widget child;
  final VoidCallback? onToggle;

  @override
  State<PlaybackShortcuts> createState() => _PlaybackShortcutsState();
}

class _PlaybackShortcutsState extends State<PlaybackShortcuts> {
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_handle);
  }

  KeyEventResult _handle(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event.logicalKey != LogicalKeyboardKey.space ||
        widget.onToggle == null ||
        ModalRoute.of(context)?.isCurrent != true ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext?.widget is EditableText ||
        focusContext?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) widget.onToggle!();
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_handle);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
