import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/homescreen.dart' show modalRouteTracker;
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/tray/tray_panel.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/util/windows_desktop_helper.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';
import 'package:hiemal/widgets/shell/command_palette.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/widgets/shell/sidebar.dart';
import 'package:window_manager/window_manager.dart';

/// The window: a sidebar that stays put while pages come and go beside it, a
/// title bar with search in it, and the command palette above everything.
///
/// Mounted above the Navigator (MaterialApp.builder), so opening a title
/// never takes the sidebar away. [child] is told the size it really gets.
class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key, required this.child});

  final Widget child;

  static const double titleBarHeight = 44;

  /// Below this window width the sidebar is icons only.
  static const double expandFrom = 1040;

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  final ShellController _shell = ShellController.i;

  @override
  void initState() {
    super.initState();
    _shell.restore();
    _shell.index.addListener(_onPage);
    WindowsDesktopHelper.focused.addListener(_onFocus);
    user.addListener(_onPage);
  }

  @override
  void dispose() {
    _shell.index.removeListener(_onPage);
    WindowsDesktopHelper.focused.removeListener(_onFocus);
    user.removeListener(_onPage);
    super.dispose();
  }

  // Another section, another account, or an edit made elsewhere.
  void _onPage() {
    if (_shell.index.value != null) WatchingNow.i.refresh();
  }

  // Back at the window: an episode may have been ticked off on the phone.
  void _onFocus() {
    if (WindowsDesktopHelper.focused.value) _onPage();
  }

  @override
  Widget build(BuildContext context) {
    // Tooltips and the palette's text field need an Overlay, and the
    // Navigator's own one is below this widget.
    return Overlay.wrap(
      child: Material(
        type: MaterialType.transparency,
        child: ListenableBuilder(
          listenable: Listenable.merge([
            _shell.index,
            _shell.collapsed,
            WindowsDesktopHelper.modeNotifier,
          ]),
          builder: (context, _) => _layout(context),
        ),
      ),
    );
  }

  Size _fullSize = const Size(1280, 720);

  /// The tray panel borrows this window. The app stays underneath at its own
  /// size, paused, so coming back finds every page as it was left.
  Widget _layout(BuildContext context) {
    final media = MediaQuery.of(context);
    final full = WindowsDesktopHelper.mode == WindowsWindowMode.full;
    if (full) _fullSize = media.size;
    return Stack(fit: StackFit.expand, children: [
      Offstage(
        offstage: !full,
        child: TickerMode(
          enabled: full,
          child: ExcludeFocus(
            excluding: !full,
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: _fullSize.width,
              maxWidth: _fullSize.width,
              minHeight: _fullSize.height,
              maxHeight: _fullSize.height,
              child: _window(context, media.copyWith(size: _fullSize)),
            ),
          ),
        ),
      ),
      if (WindowsDesktopHelper.mode == WindowsWindowMode.mini)
        const TrayPanel(),
    ]);
  }

  Widget _window(BuildContext context, MediaQueryData media) {
    final window = media.size;
    final page = _shell.index.value;
    final canExpand = window.width >= DesktopShell.expandFrom;
    final collapsed = _shell.collapsed.value || !canExpand;
    final sidebar = page == null
        ? 0.0
        : (collapsed ? Sidebar.collapsedWidth : Sidebar.width);
    final titleBar = Platform.isWindows ? DesktopShell.titleBarHeight : 0.0;

    return IceEffectsHost(
      child: Listener(
      onPointerDown: (event) {
        if (event.buttons & kBackMouseButton != 0) {
          MyApp.navigatorKey.currentState?.maybePop();
        }
      },
      child: Stack(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (page != null)
            Sidebar(
              key: const Key('sidebar'),
              selected: page,
              collapsed: collapsed,
              onSelect: _shell.select,
              onToggle: canExpand ? _shell.toggleSidebar : null,
            ),
          Expanded(
            // Keyed: the sidebar appearing must not rebuild the Navigator.
            key: const ValueKey('shell-content'),
            child: Column(children: [
              if (Platform.isWindows) _TitleBar(showSearch: page != null),
              Expanded(
                child: ShellScope(
                  child: MediaQuery(
                    data: media.copyWith(
                      size: Size(
                        (window.width - sidebar).clamp(0, double.infinity),
                        (window.height - titleBar).clamp(0, double.infinity),
                      ),
                    ),
                    child: ClipRect(child: widget.child),
                  ),
                ),
              ),
            ]),
          ),
        ]),
        const Positioned.fill(child: CommandPaletteHost()),
        const Positioned.fill(child: BlackIceIntro()),
        // Above the palette and the intro: the window stays movable and
        // closable whatever is on top of the page.
        if (Platform.isWindows)
          const Positioned(top: 0, right: 0, child: _CaptionButtons()),
      ]),
    ));
  }
}

class _CaptionButtons extends StatefulWidget {
  const _CaptionButtons();

  @override
  State<_CaptionButtons> createState() => _CaptionButtonsState();
}

class _CaptionButtonsState extends State<_CaptionButtons> with WindowListener {
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    windowManager.isMaximized().then((value) {
      if (mounted) setState(() => _maximized = value);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);

  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      WindowCaptionButton.minimize(
        brightness: brightness,
        onPressed: windowManager.minimize,
      ),
      _maximized
          ? WindowCaptionButton.unmaximize(
              brightness: brightness,
              onPressed: windowManager.unmaximize,
            )
          : WindowCaptionButton.maximize(
              brightness: brightness,
              onPressed: windowManager.maximize,
            ),
      WindowCaptionButton.close(
        brightness: brightness,
        onPressed: windowManager.close,
      ),
    ]);
  }
}

class _TitleBar extends StatelessWidget {
  const _TitleBar({required this.showSearch});
  final bool showSearch;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: DesktopShell.titleBarHeight,
      child: Stack(children: [
        const Positioned.fill(
          child: DragToMoveArea(child: SizedBox.expand()),
        ),
        if (showSearch)
          Positioned(
            left: 12,
            top: 8,
            child: ValueListenableBuilder<bool>(
              valueListenable: modalRouteTracker.canGoBack,
              child: ChromeButton(
                icon: Icons.arrow_back,
                label: 'Back (Esc)',
                onTap: () => MyApp.navigatorKey.currentState?.maybePop(),
              ),
              builder: (context, show, child) => IgnorePointer(
                ignoring: !show,
                child: AnimatedSlide(
                  offset: Offset(show ? 0 : -.3, 0),
                  duration: HiemalMotion.standard,
                  curve: HiemalMotion.emphasized,
                  child: AnimatedOpacity(
                    opacity: show ? 1 : 0,
                    duration: HiemalMotion.fast,
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        if (showSearch)
          const Align(
            alignment: Alignment(0, .3),
            child: _SearchPill(),
          ),
      ]),
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill();

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final style = TextStyle(
      fontFamily: 'Geist',
      fontSize: 12.5,
      color: palette.flurry,
    );
    return Semantics(
      button: true,
      label: 'Search',
      excludeSemantics: true,
      child: InkWell(
        key: const Key('shell-search'),
        onTap: ShellController.i.openPalette,
        borderRadius: BorderRadius.circular(9),
        hoverColor: palette.ice.withValues(alpha: .05),
        child: Container(
          width: 320,
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: palette.drift,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: palette.rime),
          ),
          child: Row(children: [
            Icon(Icons.search, size: 15, color: palette.flurry),
            const SizedBox(width: 8),
            Expanded(child: Text('Search anime and manga', style: style)),
            Text('Ctrl K', style: style.copyWith(fontSize: 11)),
          ]),
        ),
      ),
    );
  }
}
