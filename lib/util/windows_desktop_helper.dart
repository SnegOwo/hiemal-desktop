import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/single_instance.dart';
import 'package:hiemal/util/window_bounds_store.dart';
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

  static const Size miniSize = Size(360, 520);

  /// Height reserved for the Windows taskbar when anchoring the popup.
  static const double _taskbarInset = 48;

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

  /// Shrinks the window to the always-on-top popup anchored above the
  /// taskbar at the bottom-right of the primary view.
  static Future<void> showMini() async {
    if (!Platform.isWindows) return;
    // Mode flips first so the bounds listener ignores the resize below.
    _setMode(WindowsWindowMode.mini);
    await windowManager.setMinimumSize(miniSize);
    await windowManager.setResizable(false);
    await windowManager.setAlwaysOnTop(true);
    await windowManager.setSkipTaskbar(true);
    await windowManager.setSize(miniSize);
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final logicalSize = view.physicalSize / view.devicePixelRatio;
    final x = logicalSize.width - miniSize.width;
    final y = logicalSize.height - _taskbarInset - miniSize.height;
    await windowManager.setPosition(Offset(x < 0 ? 0 : x, y < 0 ? 0 : y));
    await windowManager.show();
    await windowManager.focus();
  }

  /// Restores the normal full window: flags reversed, saved Full bounds
  /// restored (or centered when none were ever saved).
  static Future<void> showFull() async {
    if (!Platform.isWindows) return;
    _setMode(WindowsWindowMode.full);
    await windowManager.setAlwaysOnTop(false);
    await windowManager.setResizable(true);
    await windowManager.setSkipTaskbar(false);
    await windowManager.setMinimumSize(WindowBoundsStore.minimumSize);
    final savedBounds = await WindowBoundsStore.load();
    if (savedBounds != null) {
      await windowManager.setBounds(_fitToDisplay(savedBounds));
    } else {
      await windowManager.center();
    }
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
    try {
      await trayManager.setContextMenu(Menu(items: [
        MenuItem(key: 'open_hiemal', label: 'Open Hiemal'),
        MenuItem.checkbox(
          key: 'continue_watching',
          label: 'Continue Watching',
          checked: mode == WindowsWindowMode.mini,
        ),
        MenuItem.separator(),
        MenuItem(key: 'quit_app', label: 'Quit'),
      ]));
    } catch (e) {
      print('WARNING: Windows tray menu update failed: $e');
    }
  }

  /// Left-click toggles Mini <-> Hidden. From Full it opens Mini.
  @override
  void onTrayIconMouseDown() {
    unawaited(_toggleMiniFromTray());
  }

  Future<void> _toggleMiniFromTray() async {
    if (mode == WindowsWindowMode.mini) {
      await hideToTray();
    } else {
      await showMini();
    }
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    if (menuItem.key == 'open_hiemal') {
      await showFull();
    } else if (menuItem.key == 'continue_watching') {
      await _toggleMiniFromTray();
    } else if (menuItem.key == 'quit_app') {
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
    if (isPreventClose) {
      await WindowsDesktopHelper.hideToTray();
    }
  }

  @override
  void onWindowFocus() => WindowsDesktopHelper.focused.value = true;

  @override
  void onWindowBlur() {
    WindowsDesktopHelper.focused.value = false;
    if (WindowsDesktopHelper.mode == WindowsWindowMode.mini) {
      unawaited(WindowsDesktopHelper.hideToTray());
    }
  }
}
