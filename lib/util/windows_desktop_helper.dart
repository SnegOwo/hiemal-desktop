import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:hiemal/widgets/shell/snow_friend.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/tray/tray_panel.dart';
import 'package:hiemal/util/single_instance.dart';
import 'package:hiemal/util/window_bounds_store.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

/// The three shapes the Windows window can be in. Full is the normal app
/// window, Mini is the tray Continue Watching popup, Hidden is tray-only.
/// Bounds are only ever saved in Full (see the listener below), so the
/// 360x520 mini size can never overwrite the saved full-window bounds
/// (WindowBoundsStore.minimumSize rejects anything smaller than 800x600).
enum WindowsWindowMode { full, mini, hidden }

/// Windows window setup: hidden native title bar (custom caption in
/// main.dart), saved-bounds restore, system tray with a Mini popup mode.
///
/// Close hides to the tray once the tray is up (setPreventClose); Quit from
/// the tray menu is the only exit path. If tray init fails, preventClose is
/// never set and close exits as before.
class WindowsDesktopHelper extends TrayListener {
  WindowsDesktopHelper._();

  static final WindowsDesktopHelper _instance = WindowsDesktopHelper._();

  /// Space between the panel and the taskbar or screen edge.
  static const double _panelGap = 12;

  static const String _explainedKey = 'tray_explained';

  /// The panel says once that closing leaves Hiemal in the tray.
  static bool explainTray = false;

  /// The window hides itself while it changes shape; the blur that causes is
  /// not someone clicking away.
  static bool _changing = false;

  static DateTime _hiddenAt = DateTime.fromMillisecondsSinceEpoch(0);

  static bool _trayInitialized = false;
  static bool get trayInitialized => _trayInitialized;

  /// Current window mode. main.dart switches its root on this: Mini shows
  /// the Continue Watching popup, anything else shows the normal home.
  static final ValueNotifier<WindowsWindowMode> modeNotifier =
      ValueNotifier<WindowsWindowMode>(WindowsWindowMode.full);

  static WindowsWindowMode get mode => modeNotifier.value;

  /// Whether the window is in front. Flutter's own lifecycle state stays
  /// 'resumed' behind other apps on Windows, so this asks the window.
  static final ValueNotifier<bool> focused = ValueNotifier<bool>(true);

  static Future<void> init() async {
    if (!Platform.isWindows || kIsWeb) return;
    try {
      await windowManager.ensureInitialized();
      final loaded = await WindowBoundsStore.load();
      // Clamp on open too: a raw 1280x720 default or a bound saved on a
      // bigger display would leave the rail's bottom items off-screen on a
      // scaled (125%/150%) screen.
      final defaultBounds =
          _fitToDisplay(const Rect.fromLTWH(0, 0, 1280, 720));
      final savedBounds = loaded == null ? defaultBounds : _fitToDisplay(loaded);
      final windowOptions = WindowOptions(
        size: savedBounds.size,
        minimumSize: WindowBoundsStore.minimumSize,
        title: 'Hiemal',
        skipTaskbar: false,
        titleBarStyle: TitleBarStyle.hidden,
        backgroundColor: HiemalPalette.dark.frost,
      );
      await windowManager.waitUntilReadyToShow(windowOptions, () async {
        if (loaded != null) {
          await windowManager.setPosition(savedBounds.topLeft);
        }
        await windowManager.show();
        await windowManager.focus();
      });
      windowManager.addListener(_WindowsWindowListener());
      // Windows may refuse the focus() above when another app is in use, and
      // then no blur event ever comes.
      focused.value = await windowManager.isFocused();
      // platformDispatcher.displays is empty before the first frame, so the
      // clamp above can be a no-op and open the window taller than the screen.
      WidgetsBinding.instance.addPostFrameCallback((_) => _clampToDisplay());
      await _instance._initTray();
    } catch (e) {
      print('WARNING: Windows desktop helper failed: $e');
      // The runner leaves showing the window to us.
      await windowManager.show();
    }
  }

  /// Re-clamps once the engine has reported the real display (see the
  /// post-frame hook in [init]).
  static Future<void> _clampToDisplay() async {
    if (!Platform.isWindows || modeNotifier.value != WindowsWindowMode.full) {
      return;
    }
    final bounds = await windowManager.getBounds();
    final fitted = _fitToDisplay(bounds);
    if (fitted != bounds) await windowManager.setBounds(fitted);
  }

  static void _setMode(WindowsWindowMode next) {
    if (modeNotifier.value == next) return;
    modeNotifier.value = next;
    unawaited(_instance._refreshTrayMenu());
  }

  /// Turns the window into the tray panel, in the corner by the tray icon.
  static Future<void> showMini() async {
    if (!Platform.isWindows) return;
    await _oneAtATime(_toPanel);
  }

  static Future<void> _queue = Future.value();

  /// A window change is a dozen calls. Two at once (a double-click on the
  /// icon) would leave the window half one thing, half the other.
  static Future<void> _oneAtATime(Future<void> Function() change) =>
      _queue = _queue.then((_) async {
        _changing = true;
        try {
          await change();
          // The blur from hiding is delivered after those calls return.
          await Future<void>.delayed(const Duration(milliseconds: 250));
        } catch (e) {
          print('WARNING: window change failed: $e');
        } finally {
          _changing = false;
        }
      });

  static bool _wasMaximized = false;

  static Future<void> _toPanel() async {
    if (mode == WindowsWindowMode.mini) return;
    if (mode == WindowsWindowMode.full) {
      _wasMaximized = await windowManager.isMaximized();
    }
    if (!WatchingNow.i.loaded) {
      await WatchingNow.i
          .load()
          .timeout(const Duration(seconds: 1), onTimeout: () {});
    }
    // Out of sight while it changes shape.
    await windowManager.hide();
    // Mode flips first so the bounds listener ignores the resize below.
    _setMode(WindowsWindowMode.mini);
    unawaited(WatchingNow.i.refresh());
    if (await windowManager.isMaximized()) await windowManager.unmaximize();
    await windowManager.setResizable(false);
    await windowManager.setAlwaysOnTop(true);
    await windowManager.setSkipTaskbar(true);
    await _fitPanel();
    await windowManager.show();
    await windowManager.focus();
  }

  static Size? _panelSize;
  static Size get _wantedPanel =>
      TrayPanel.sizeFor(WatchingNow.i.entries.length, note: explainTray);

  static Future<void> _fitPanel() async {
    if (mode != WindowsWindowMode.mini) return;
    final size = _panelSize = _wantedPanel;
    await windowManager.setMinimumSize(size);
    await windowManager.setBounds(await _panelPlace(size) & size);
  }

  /// The corner of the work area nearest the tray icon, so the panel sits by
  /// the icon wherever the taskbar is.
  static Future<Offset> _panelPlace(Size size) async {
    final display = await screenRetriever.getPrimaryDisplay();
    final area = (display.visiblePosition ?? Offset.zero) &
        (display.visibleSize ?? display.size);
    var icon = area.bottomRight;
    try {
      icon = (await trayManager.getBounds())?.center ?? icon;
    } catch (_) {}
    return panelPlace(size, area, icon);
  }

  @visibleForTesting
  static Offset panelPlace(Size size, Rect area, Offset icon) => Offset(
        icon.dx < area.center.dx
            ? area.left + _panelGap
            : area.right - _panelGap - size.width,
        icon.dy < area.center.dy
            ? area.top + _panelGap
            : area.bottom - _panelGap - size.height,
      );

  /// The normal window, back where it was, on the page it was on.
  static Future<void> showFull() async {
    if (!Platform.isWindows) return;
    await _oneAtATime(_toFull);
  }

  static Future<void> _toFull() async {
    if (mode == WindowsWindowMode.full) {
      if (await windowManager.isMinimized()) await windowManager.restore();
      await windowManager.show();
      await windowManager.focus();
      return;
    }
    await windowManager.hide();
    explainTray = false;
    await windowManager.setAlwaysOnTop(false);
    await windowManager.setResizable(true);
    await windowManager.setSkipTaskbar(false);
    await windowManager.setMinimumSize(WindowBoundsStore.minimumSize);
    final savedBounds = await WindowBoundsStore.load();
    if (savedBounds != null) {
      await windowManager.setBounds(_fitToDisplay(savedBounds));
    } else {
      await windowManager.setSize(const Size(1280, 720));
      await windowManager.center();
    }
    if (_wasMaximized) await windowManager.maximize();
    // Last, so the pages are laid out once, at the size they get.
    _setMode(WindowsWindowMode.full);
    await windowManager.show();
    await windowManager.focus();
  }

  /// Saved bounds may come from a bigger monitor or an older DPI, which would
  /// open the window larger than the display: the rail's pinned bottom items
  /// then sit off-screen and stay unreachable. Clamp to the primary display.
  static Rect _fitToDisplay(Rect bounds) {
    final dispatcher = WidgetsBinding.instance.platformDispatcher;
    final displays = dispatcher.displays;
    if (displays.isEmpty) return bounds;
    final size = displays.first.size / displays.first.devicePixelRatio;
    if (size.isEmpty) return bounds;
    final width = math.min(bounds.width, size.width - 32);
    final height = math.min(bounds.height, size.height - 32);
    return Rect.fromLTWH(
      bounds.left.clamp(0.0, math.max(0.0, size.width - width)),
      bounds.top.clamp(0.0, math.max(0.0, size.height - height)),
      width,
      height,
    );
  }

  /// Hides to the tray. Only valid once the tray exists; without it there
  /// would be no way back to the window.
  static Future<void> hideToTray() async {
    if (!_trayInitialized) return;
    // Mode flips before hide() so the resulting blur is not read as Mini.
    if (mode == WindowsWindowMode.mini) {
      _hiddenAt = DateTime.now();
      explainTray = false;
    }
    _setMode(WindowsWindowMode.hidden);
    await windowManager.hide();
  }

  /// The only exit path with the tray up: allow close, drop the tray icon,
  /// then destroy the window.
  static Future<void> quit() async {
    await windowManager.setPreventClose(false);
    try {
      trayManager.removeListener(_instance);
      await trayManager.destroy();
    } catch (e) {
      print('WARNING: Windows tray destroy failed: $e');
    }
    await SingleInstance.current?.close();
    await windowManager.destroy();
  }

  /// Extracts app_icon.ico (a pubspec asset) to a temp file for the tray,
  /// following the Linux helper's icon extraction pattern.
  static Future<String> _extractAppIcon() async {
    final ByteData data =
        await rootBundle.load('windows/runner/resources/app_icon.ico');
    final List<int> bytes = data.buffer.asUint8List();
    final String tempPath = '${Directory.systemTemp.path}/hiemal_icon.ico';
    await File(tempPath).writeAsBytes(bytes);
    return tempPath;
  }

  Future<void> _initTray() async {
    try {
      final iconPath = await _extractAppIcon();
      await trayManager.setIcon(iconPath);
      await trayManager.setToolTip('Hiemal');
      trayManager.addListener(this);
      WatchingNow.i.addListener(() {
        unawaited(_refreshTrayMenu());
        if (mode == WindowsWindowMode.mini && _panelSize != _wantedPanel) {
          unawaited(_oneAtATime(_fitPanel));
        }
      });
      _trayInitialized = true;
      await _refreshTrayMenu();
      // Only now that the tray can bring the window back may close hide
      // instead of exiting.
      await windowManager.setPreventClose(true);
      print('DEBUG: Windows tray initialized (icon: $iconPath)');
    } catch (e) {
      _trayInitialized = false;
      print('WARNING: Windows tray initialization failed: $e');
    }
  }

  Future<void> _refreshTrayMenu() async {
    if (!_trayInitialized) return;
    final shows = WatchingNow.i.entries.take(3).toList();
    try {
      await trayManager.setToolTip(shows.isEmpty
          ? 'Hiemal'
          : 'Hiemal\nNext: ${_short(shows.first.title)}, '
              'episode ${shows.first.episodes + 1}');
      await trayManager.setContextMenu(Menu(items: [
        MenuItem(key: 'open', label: 'Open Hiemal'),
        MenuItem.separator(),
        for (final show in shows)
          if (!show.atCap)
            MenuItem(
              key: 'watched:${show.id}',
              label:
                  'Watched ${_short(show.title)}, episode ${show.episodes + 1}',
            ),
        if (shows.isNotEmpty) MenuItem.separator(),
        MenuItem(key: 'page:$calendarIndex', label: 'Calendar'),
        MenuItem(key: 'page:$userIndex', label: 'My list'),
        MenuItem(key: 'page:$settingsIndex', label: 'Settings'),
        MenuItem.separator(),
        MenuItem(key: 'quit', label: 'Quit Hiemal'),
      ]));
    } catch (e) {
      print('WARNING: Windows tray menu update failed: $e');
    }
  }

  /// Long titles would make the menu half a screen wide. '&' marks an access
  /// key in Windows menus unless doubled.
  static String _short(String title) =>
      (title.length <= 34 ? title : '${title.substring(0, 33).trimRight()}…')
          .replaceAll('&', '&&');

  DateTime _lastClick = DateTime.fromMillisecondsSinceEpoch(0);

  /// One click: the panel, or away with it. Two: the whole app.
  @override
  void onTrayIconMouseDown() {
    final now = DateTime.now();
    final double =
        now.difference(_lastClick) < const Duration(milliseconds: 350);
    _lastClick = now;
    if (double) {
      unawaited(showFull());
    } else if (mode == WindowsWindowMode.mini) {
      unawaited(hideToTray());
    } else if (now.difference(_hiddenAt) >
        const Duration(milliseconds: 350)) {
      // Pressing the icon took focus from the open panel, which hid itself
      // just before this event: that click meant close, not open again.
      unawaited(showMini());
    }
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    final parts = (menuItem.key ?? '').split(':');
    switch (parts.first) {
      case 'open':
        await showFull();
      case 'page':
        await showFull();
        ShellController.i.select(int.parse(parts[1]));
      case 'watched':
        final id = int.parse(parts[1]);
        final show =
            WatchingNow.i.entries.where((e) => e.id == id).firstOrNull;
        if (show != null && await WatchingNow.i.step(show)) {
          SnowFriend.i.watched(show.episodes, finished: show.atCap);
        }
      case 'quit':
        await quit();
    }
  }
}
class _WindowsWindowListener extends WindowListener {
  Timer? _saveBoundsTimer;

  void _scheduleSaveBounds() {
    // Mini/Hidden bounds must never reach the store (Full restore would
    // otherwise load a 360x520 window after a restart... the store
    // rejects sub-800x600 sizes anyway, but the guard keeps the saved
    // Full bounds untouched by construction).
    if (WindowsDesktopHelper.mode != WindowsWindowMode.full) return;
    _saveBoundsTimer?.cancel();
    _saveBoundsTimer = Timer(const Duration(milliseconds: 500), () async {
      if (WindowsDesktopHelper.mode != WindowsWindowMode.full) return;
      await WindowBoundsStore.save(await windowManager.getBounds());
    });
  }

  @override
  void onWindowResized() => _scheduleSaveBounds();

  @override
  void onWindowMoved() => _scheduleSaveBounds();

  @override
  void onWindowClose() async {
    // Caption X: hide to the tray in Full and in Mini. Quit clears
    // preventClose first, so this does not fire on the way out.
    bool isPreventClose = await windowManager.isPreventClose();
    if (!isPreventClose) return;
    if (WindowsDesktopHelper.mode == WindowsWindowMode.full) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(WindowsDesktopHelper._explainedKey) != true) {
        await prefs.setBool(WindowsDesktopHelper._explainedKey, true);
        WindowsDesktopHelper.explainTray = true;
        await WindowsDesktopHelper.showMini();
        return;
      }
    }
    await WindowsDesktopHelper.hideToTray();
  }

  @override
  void onWindowFocus() => WindowsDesktopHelper.focused.value = true;

  @override
  void onWindowBlur() {
    WindowsDesktopHelper.focused.value = false;
    if (WindowsDesktopHelper.mode == WindowsWindowMode.mini &&
        !WindowsDesktopHelper._changing) {
      unawaited(WindowsDesktopHelper.hideToTray());
    }
  }
}
