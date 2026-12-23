import 'package:flutter/widgets.dart';
import 'package:hiemal/widgets/shell/snow_friend.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The one place the window chrome (sidebar, title bar, palette) and the
/// current [HomeScreen] meet. Home screens attach while they are mounted;
/// the newest one owns the selection.
class ShellController {
  ShellController._();
  static final ShellController i = ShellController._();

  static const String _collapsedKey = 'sidebar_collapsed';

  /// Page index of the attached home screen, or null when there is none
  /// (startup, onboarding): the sidebar and search stay hidden then.
  final ValueNotifier<int?> index = ValueNotifier(null);
  final ValueNotifier<bool> collapsed = ValueNotifier(false);
  final ValueNotifier<bool> paletteOpen = ValueNotifier(false);

  final List<({Object owner, ValueChanged<int> select, int index})> _homes = [];

  bool get attached => _homes.isNotEmpty;

  void attach(Object owner, int page, ValueChanged<int> select) {
    _homes.add((owner: owner, select: select, index: page));
    _publish();
  }

  void detach(Object owner) {
    _homes.removeWhere((home) => identical(home.owner, owner));
    _publish();
  }

  void pageChanged(Object owner, int page) {
    final at = _homes.indexWhere((home) => identical(home.owner, owner));
    if (at < 0) return;
    _homes[at] = (owner: owner, select: _homes[at].select, index: page);
    _publish();
  }

  // Home screens call in from initState/dispose/build, where notifying the
  // chrome above them would dirty it mid-build.
  void _publish() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      index.value = _homes.isEmpty ? null : _homes.last.index;
      if (_homes.isEmpty) paletteOpen.value = false;
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void select(int page) {
    if (_homes.isNotEmpty) _homes.last.select(page);
  }

  void openPalette() {
    if (attached) paletteOpen.value = true;
  }

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    collapsed.value = prefs.getBool(_collapsedKey) ?? false;
    await SnowFriend.i.load();
  }

  Future<void> toggleSidebar() async {
    collapsed.value = !collapsed.value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_collapsedKey, collapsed.value);
  }
}

/// Marks the subtree as running inside the desktop shell, so pages can drop
/// the navigation they would otherwise carry themselves.
class ShellScope extends InheritedWidget {
  const ShellScope({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ShellScope>() != null;

  @override
  bool updateShouldNotify(ShellScope oldWidget) => false;
}
