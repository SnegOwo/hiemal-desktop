import 'package:hiemal/constant.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/widgets/common/app_refresh_indicator.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void _defaultRefresh() {
  DesktopRefresh.refresh();
}

void _defaultSearch() {
  if (ShellController.i.attached) {
    ShellController.i.openPalette();
    return;
  }
  final context = MyApp.navigatorKey.currentContext;
  if (context == null) return;
  gotoPage(
    context: context,
    newPage: const GeneralSearchScreen(autoFocus: true, showBackButton: true),
  );
}

void _defaultBack() {
  MyApp.navigatorKey.currentState?.maybePop();
}

bool _isEditingText() {
  final focusContext = FocusManager.instance.primaryFocus?.context;
  return focusContext?.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Ctrl+1..7, in the order the sidebar shows them.
final List<int> _numberedPages = [
  homeIndex,
  exploreIndex,
  searchIndex,
  calendarIndex,
  socialIndex,
  userIndex,
  bookmarksIndex,
];

const List<PhysicalKeyboardKey> _digits = [
  PhysicalKeyboardKey.digit1,
  PhysicalKeyboardKey.digit2,
  PhysicalKeyboardKey.digit3,
  PhysicalKeyboardKey.digit4,
  PhysicalKeyboardKey.digit5,
  PhysicalKeyboardKey.digit6,
  PhysicalKeyboardKey.digit7,
];

/// Ctrl plus a key by position. The digit row types symbols on AZERTY, so a
/// logical digit never arrives there.
class _CtrlKey extends ShortcutActivator {
  const _CtrlKey(this.key);
  final PhysicalKeyboardKey key;

  @override
  bool accepts(KeyEvent event, HardwareKeyboard state) =>
      event is KeyDownEvent &&
      event.physicalKey == key &&
      state.isControlPressed &&
      !state.isAltPressed;

  @override
  String debugDescribeKeys() => 'Ctrl+${key.debugName}';
}

class DesktopShortcuts extends StatelessWidget {
  final Widget child;
  final VoidCallback onRefresh;
  final VoidCallback onSearch;
  final VoidCallback onBack;

  const DesktopShortcuts({
    Key? key,
    required this.child,
    this.onRefresh = _defaultRefresh,
    this.onSearch = _defaultSearch,
    this.onBack = _defaultBack,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f5): onRefresh,
        const SingleActivator(LogicalKeyboardKey.keyR, control: true):
            onRefresh,
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): onSearch,
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): onBack,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true):
            ShellController.i.toggleSidebar,
        const SingleActivator(LogicalKeyboardKey.comma, control: true): () =>
            ShellController.i.select(settingsIndex),
        for (var i = 0; i < _digits.length; i++)
          _CtrlKey(_digits[i]): () =>
              ShellController.i.select(_numberedPages[i]),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!_isEditingText()) onBack();
        },
      },
      child: Focus(autofocus: true, child: child),
    );
  }
}
