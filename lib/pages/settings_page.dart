import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/pages/settings/about.dart';
import 'package:hiemal/pages/settings/anime_manga_settings.dart';
import 'package:hiemal/pages/settings/backup_restore.dart';
import 'package:hiemal/pages/settings/cachesettings.dart';
import 'package:hiemal/pages/settings/customsettings.dart';
import 'package:hiemal/pages/settings/dubsettings.dart';
import 'package:hiemal/pages/settings/homepagesettings.dart';
import 'package:hiemal/pages/settings/langsettings.dart';
import 'package:hiemal/pages/settings/list_pref_settings.dart';
import 'package:hiemal/pages/settings/notifsettings.dart';
import 'package:hiemal/pages/settings/optiontile.dart';
import 'package:hiemal/pages/settings/settingheader.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/update/update_check.dart';
import 'package:hiemal/pages/settings/themesettings.dart';
import 'package:hiemal/pages/settings/userprefsetting.dart';
import 'package:hiemal/screens/intro/introscreen.dart';
import 'package:hiemal/util/responsive_helper.dart';
import 'package:hiemal/widgets/common/adaptive_layout.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/main.dart';
import 'dart:io';
import 'package:hiemal/user/user.dart';
import 'package:flutter/foundation.dart';
import 'package:hiemal/pages/settings/accounts_sync.dart';
import 'package:hiemal/widgets/shell/identity_card.dart';
import 'package:hiemal/widgets/shell/own_scroll.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:flutter/material.dart';
import 'package:line_icons/line_icons.dart';

class SettingsPage extends StatefulWidget {
  final VoidCallback? onUiChange;
  const SettingsPage({
    super.key,
    this.onUiChange,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

// Settings item model for tablet layout
class _SettingsItem {
  final String text;
  final String? desc;
  final IconData iconData;
  final Widget Function(BuildContext, VoidCallback?) contentBuilder;
  final bool authOnly;
  final bool replayOnboarding;

  const _SettingsItem({
    required this.text,
    this.desc,
    required this.iconData,
    required this.contentBuilder,
    this.authOnly = false,
    this.replayOnboarding = false,
  });
}

class _SettingsPageState extends State<SettingsPage> {
  // -1 until first tablet build resolves it from the items actually
  // visible (auth-filtered), so logged-out lands on Theme, not the
  // item after it.
  bool _showAbout = false;
  int _selectedIndex = -1;
  // Autofocus is claimed on first mount only; a filter remount must
  // not steal focus back to the selected tile.
  bool _menuAutofocusClaimed = false;
  double _leftPanelWidth = 280.0;
  static const double _minLeftPanelWidth = 240.0;
  static const double _maxLeftPanelWidth = 320.0;

  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final Map<String, FocusNode> _menuFocusNodes = {};
  // Latest sidebar lists, refreshed in _buildTabletLayout so the focus
  // and search-Enter handlers always act on what is on screen.
  List<_SettingsItem> _authVisibleItems = const [];
  List<_SettingsItem> _displayedItems = const [];

  @override
  void dispose() {
    _searchController.dispose();
    for (final node in _menuFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  FocusNode _menuNodeFor(_SettingsItem item) => _menuFocusNodes.putIfAbsent(
      item.text, () => FocusNode(debugLabel: item.text));

  // Theme when visible, else About, else first visible item.
  int _defaultIndex(List<_SettingsItem> visible) {
    final theme =
        visible.indexWhere((item) => item.iconData == Icons.color_lens);
    if (theme >= 0) return theme;
    final about = visible.indexWhere((item) => item.iconData == Icons.info);
    return about >= 0 ? about : 0;
  }

  List<_SettingsItem> _filterItems(List<_SettingsItem> items) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return items;
    return items
        .where((item) =>
            item.text.toLowerCase().contains(query) ||
            (item.desc?.toLowerCase().contains(query) ?? false))
        .toList();
  }

  void _selectFirstSearchResult() {
    if (_displayedItems.isEmpty) return;
    final first = _displayedItems.first;
    final index = _authVisibleItems.indexOf(first);
    if (index < 0) return;
    setState(() => _selectedIndex = index);
    _menuNodeFor(first).requestFocus();
  }

  void _handleMenuFocus(_SettingsItem item, bool focused) {
    // Replay-onboarding keeps its click-only behaviour (it opens the
    // intro instead of becoming the selected pane).
    if (!focused || item.replayOnboarding || !mounted) return;
    final index = _authVisibleItems.indexOf(item);
    if (index >= 0 && index != _selectedIndex) {
      setState(() => _selectedIndex = index);
    }
  }

  // Build list of settings items
  List<_SettingsItem> _getSettingsItems() {
    final p = HiemalPalette.of(context);
    final heading = TextStyle(
        fontFamily: 'Geist',
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: p.glacier);
    return [
      _SettingsItem(
        text: S.current.Logout,
        desc: S.current.Logout_desc,
        iconData: Icons.logout,
        authOnly: true,
        contentBuilder: (context, onUiChange) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.logout, size: 40, color: p.flurry),
              SB.h20,
              Text(S.current.Logout, style: heading),
              SB.h10,
              Text(S.current.Logout_desc),
              SB.h30,
              OutlinedButton(
                style: destructiveStyle(context),
                onPressed: () => launchLogOutConfirmation(context: context),
                child: Text(S.current.Logout),
              ),
            ],
          ),
        ),
      ),
      _SettingsItem(
        text: S.current.Theme_Settings,
        desc: S.current.Theme_setting_desc_v2,
        iconData: Icons.color_lens,
        contentBuilder: (context, onUiChange) => ThemeSettings(),
      ),
      _SettingsItem(
        text: 'Accounts and sync',
        desc: 'Connect MyAnimeList and AniList, switch between them, keep both lists the same.',
        iconData: Icons.swap_horiz_rounded,
        contentBuilder: (context, onUiChange) => const AccountsSyncPage(),
      ),
      if (kDebugMode)
        _SettingsItem(
          text: "Cache Settings",
          desc: "Customize your cache settings.",
          iconData: Icons.cached,
          contentBuilder: (context, onUiChange) => CacheSettingsPage(),
        ),
      _SettingsItem(
        text: S.current.Notification_Settings,
        desc: S.current.Notification_setting_desc,
        iconData: Icons.notifications,
        contentBuilder: (context, onUiChange) => NotificationSettingsPage(),
      ),
      _SettingsItem(
        text: S.current.User_Preferences,
        desc: S.current.User_Preferences_desc,
        iconData: Icons.room_preferences,
        contentBuilder: (context, onUiChange) => SettingSliverScreen(
          titleString: S.current.User_Preferences,
          child: UserPrefSettings(onUiChange: onUiChange),
        ),
      ),
      _SettingsItem(
        text: S.current.List_preferences,
        desc: S.current.List_preferences_desc,
        iconData: Icons.list_alt,
        contentBuilder: (context, onUiChange) => ListPreferenceSettings(),
      ),
      _SettingsItem(
        text: S.current.Home_Page_Setting,
        desc: S.current.HomePageSettings_desc,
        iconData: Icons.home_work,
        contentBuilder: (context, onUiChange) =>
            HomePageSettings(onUiChange: onUiChange),
      ),
      _SettingsItem(
        text: S.current.Anime_Manga_settings,
        desc: S.current.Anime_Manga_settings_desc,
        iconData: LineIcons.columns,
        contentBuilder: (context, onUiChange) => AnimeMangaSettings(),
      ),
      _SettingsItem(
        text: S.current.Dub_Settings,
        desc: S.current.Dub_Settings_Desc,
        iconData: LineIcons.microphone,
        contentBuilder: (context, onUiChange) => DubSettingsPage(),
      ),
      _SettingsItem(
        text: S.current.Backup_And_Restore,
        desc: S.current.Backup_And_Restore_desc,
        iconData: Icons.settings_backup_restore,
        contentBuilder: (context, onUiChange) => BackUpAndRestorePage(),
      ),
      _SettingsItem(
        text: S.current.Replay_onboarding,
        iconData: LineIcons.play,
        replayOnboarding: true,
        contentBuilder: (context, onUiChange) => const SizedBox.shrink(),
      ),
      _SettingsItem(
        text: S.current.About,
        desc: S.current.About_desc,
        iconData: Icons.info,
        contentBuilder: (context, onUiChange) => AboutPage(),
      ),
      _SettingsItem(
        text: S.current.Language_settings,
        desc: S.current.Language_settings_desc_v2,
        iconData: Icons.language,
        contentBuilder: (context, onUiChange) => LanguageSettings(
          update: () {
            if (mounted) setState(() {});
          },
        ),
      ),
      if (Platform.isLinux || Platform.isWindows || Platform.isMacOS)
        _SettingsItem(
          text: "Clear App Storage",
          desc: "Clear all app data and settings.",
          iconData: Icons.delete_forever,
          contentBuilder: (context, onUiChange) => Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.delete_forever, size: 40, color: p.flurry),
                SB.h20,
                Text("Clear App Storage", style: heading),
                SB.h10,
                Text("Clear all app data and settings."),
                SB.h30,
                OutlinedButton(
                  style: destructiveStyle(context),
                  onPressed: () => _clearAppStorage(context),
                  child: Text("Clear Storage"),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (ShellScope.of(context)) return _buildShellLayout();
    return AdaptiveLayout(
      compactBuilder: (context) => _buildCompactLayout(),
      expandedBuilder: (context) => _buildTabletLayout(),
    );
  }

  static const double _menuRow = 38;
  static const double _menuHeading = 40;
  bool _opened = false;

  /// What the desktop menu shows, group by group. Null is About, the page
  /// Settings opens on.
  List<(String, List<_SettingsItem?>)> _menuGroups(List<_SettingsItem> items) {
    final groups = <(String, List<IconData>)>[
      (
        'You',
        [
          Icons.swap_horiz_rounded,
          Icons.notifications,
          Icons.settings_backup_restore,
        ]
      ),
      (
        'Look',
        [
          Icons.color_lens,
          Icons.home_work,
          Icons.list_alt,
          LineIcons.columns,
          Icons.language,
        ]
      ),
    ];
    final placed = groups.expand((group) => group.$2).toSet();
    // Whatever is new or unplaced lands here, with leaving last.
    final rest = items.where((e) => !placed.contains(e.iconData)).toList();
    return [
      if (_searchQuery.trim().isEmpty) ('', <_SettingsItem?>[null]),
      for (final (title, icons) in groups)
        (
          title,
          <_SettingsItem?>[
            for (final icon in icons) ...items.where((e) => e.iconData == icon),
          ]
        ),
      (
        'More',
        <_SettingsItem?>[
          ...rest.where((e) => !e.authOnly),
          ...rest.where((e) => e.authOnly),
        ]
      ),
    ].where((group) => group.$2.isNotEmpty).toList();
  }

  Widget _buildShellLayout() {
    final p = HiemalPalette.of(context);
    final reduce = HiemalMotion.reduceMotion(context);
    final visible = _getSettingsItems()
        .where((item) =>
            !item.authOnly || user.status == AuthStatus.AUTHENTICATED)
        .toList();
    _authVisibleItems = visible;
    _displayedItems = _filterItems(visible)
      ..removeWhere((item) => item.iconData == Icons.info);
    if (!_opened) {
      _opened = true;
      _showAbout = true;
    }
    if (_selectedIndex < 0 || _selectedIndex >= visible.length) {
      _selectedIndex = _defaultIndex(visible);
    }
    final selected = _showAbout ? null : visible[_selectedIndex];

    // Fixed heights, so the highlight can glide to any row by arithmetic.
    final rows = <Widget>[];
    var y = 0.0;
    double? markerTop;
    for (final (title, items) in _menuGroups(_displayedItems)) {
      if (title.isNotEmpty) {
        rows.add(Container(
          height: _menuHeading,
          alignment: Alignment.bottomLeft,
          padding: const EdgeInsets.fromLTRB(12, 0, 0, 7),
          child: Text(title,
              style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: p.flurry)),
        ));
        y += _menuHeading;
      }
      for (final item in items) {
        final isSelected = item?.text == selected?.text;
        if (isSelected) markerTop = y;
        rows.add(_menuRowFor(item, visible, isSelected, p));
        y += _menuRow;
      }
    }
    final accounts =
        visible.indexWhere((e) => e.iconData == Icons.swap_horiz_rounded);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 252,
          child: OwnScroll(child: FocusTraversalGroup(
            policy: WidgetOrderTraversalPolicy(),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 0, 24),
              children: [
                IdentityCard(
                    onTap: () => _openMenuItem(visible[accounts], accounts)),
                const SizedBox(height: 14),
                _menuSearch(p),
                const SizedBox(height: 12),
                if (rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('No setting called that',
                        style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 13,
                            color: p.flurry)),
                  )
                else
                  Stack(children: [
                    if (markerTop != null)
                      AnimatedPositioned(
                        duration: reduce ? Duration.zero : HiemalMotion.slow,
                        curve: HiemalMotion.emphasized,
                        top: markerTop,
                        left: 0,
                        right: 0,
                        height: _menuRow,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: p.ice.withValues(alpha: .1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: p.ice.withValues(alpha: .08)),
                          ),
                        ),
                      ),
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: rows),
                  ]),
              ],
            ),
          )),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AnimatedSwitcher(
            duration: reduce ? Duration.zero : HiemalMotion.slow,
            reverseDuration: reduce ? Duration.zero : HiemalMotion.fast,
            switchInCurve: HiemalMotion.emphasized,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                        begin: const Offset(0, .025), end: Offset.zero)
                    .animate(animation),
                child: child,
              ),
            ),
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [...previous, if (current != null) current],
            ),
            child: OwnScroll(
              key: ValueKey(selected?.text ?? 'about'),
              child: selected == null
                  ? const AboutPage()
                  : Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        child: selected.contentBuilder(
                            context, widget.onUiChange),
                      ),
                    ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _menuSearch(HiemalPalette p) {
    TextStyle text(Color color) =>
        TextStyle(fontFamily: 'Geist', fontSize: 13, color: color);
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: p.drift,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.rime),
      ),
      child: Row(children: [
        Icon(Icons.search, size: 15, color: p.flurry),
        const SizedBox(width: 9),
        Expanded(
          child: TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _searchQuery = value),
            onSubmitted: (_) {
              if (_displayedItems.isEmpty) return;
              final first = _displayedItems.first;
              _openMenuItem(first, _authVisibleItems.indexOf(first));
            },
            style: text(p.glacier),
            decoration: InputDecoration(
              isCollapsed: true,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              hintText: 'Find a setting',
              hintStyle: text(p.flurry),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _menuRowFor(_SettingsItem? item, List<_SettingsItem> visible,
      bool selected, HiemalPalette p) {
    final ink = selected ? p.glacier : p.lantern;
    final name = item?.text ?? S.current.About;
    return Semantics(
      selected: selected,
      child: Tooltip(
        message: item?.desc ?? name,
        waitDuration: const Duration(milliseconds: 700),
        child: InkWell(
          onTap: () => item == null
              ? setState(() => _showAbout = true)
              : _openMenuItem(item, visible.indexOf(item)),
          borderRadius: BorderRadius.circular(10),
          hoverColor:
              selected ? Colors.transparent : p.ice.withValues(alpha: .05),
          child: SizedBox(
            height: _menuRow,
            child: Row(children: [
              const SizedBox(width: 12),
              Icon(item?.iconData ?? Icons.ac_unit, size: 17, color: ink),
              const SizedBox(width: 12),
              Expanded(
                child: Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 13.5,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.w500,
                      color: ink,
                    )),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  // Compact layout - single column, navigate to new pages
  Widget _buildCompactLayout() {
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    return Scaffold(
      backgroundColor: isDesktop ? Colors.transparent : null,
      body: SettingsViewport(
        child: CustomScrollView(slivers: [
          SettingsSliverHeader(title: S.current.Settings),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver:
                SliverList.list(children: _buildCompactSettingOptions(context)),
          ),
        ]),
      ),
    );
  }

  // Tablet layout - dual pane with left menu and right content
  Widget _buildTabletLayout() {
    final items = _getSettingsItems();
    // Filter out auth-only items if not authenticated
    final visibleItems = items.where((item) {
      if (item.authOnly && user.status != AuthStatus.AUTHENTICATED) {
        return false;
      }
      return true;
    }).toList();
    final displayedItems = _filterItems(visibleItems)
      ..removeWhere((item) => item.iconData == Icons.info);
    _authVisibleItems = visibleItems;
    _displayedItems = displayedItems;

    // Resolve the default (and any index invalidated by an auth
    // change) against the visible list, never a hard-coded position.
    if (_selectedIndex < 0 || _selectedIndex >= visibleItems.length) {
      _selectedIndex = _defaultIndex(visibleItems);
    }
    final safeIndex = _selectedIndex.clamp(0, visibleItems.length - 1);
    final reduceMotion = HiemalMotion.reduceMotion(context);
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    // Desktop-wide only (ResponsiveHelper ScreenSize.large, >=1200): 1000dp
    // tablets keep the frost bands.
    final wide = MediaQuery.sizeOf(context).width >= 1200;
    final desktopWide = isDesktop && wide;

    return Scaffold(
      backgroundColor: isDesktop ? Colors.transparent : null,
      body: Row(
        children: [
          // Left panel - Settings menu
          SizedBox(
            width: _leftPanelWidth,
            child: SettingsViewport(
              child: FocusTraversalGroup(
                policy: WidgetOrderTraversalPolicy(),
                child: CustomScrollView(
                  slivers: [
                    SliverAppBar(
                      pinned: true,
                      floating: false,
                      automaticallyImplyLeading: true,
                      toolbarHeight: 72,
                      surfaceTintColor: Colors.transparent,
                      scrolledUnderElevation: 0,
                      elevation: 0,
                      title: Text(S.current.Settings,
                          style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              height: 1.0,
                              color: HiemalPalette.of(context).glacier)),
                      // Transparent: the frost backdrop in the flexible
                      // space spans the FULL pinned bar height (status
                      // inset + 72dp toolbar + fade tail), same as the
                      // compact SettingsSliverHeader, so the title row is
                      // on solid frost at any scroll offset and the band
                      // ends flush with the first menu sliver (no seam).
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      flexibleSpace: FlexibleSpaceBar(
                        background: Stack(children: [
                          if (!desktopWide)
                            HiemalTitleRowBackdrop(
                              height: MediaQuery.paddingOf(context).top +
                                  72 +
                                  HiemalFadeStrip.defaultTail,
                            ),
                        ]),
                      ),
                      bottom: desktopWide ? null : HiemalFadeStrip.bottomFade(),
                    ),
                    SliverToBoxAdapter(child: _buildSidebarSearch(context)),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: TextButton(
                          onPressed: () =>
                              checkForUpdates(context, manual: true),
                          child: const Text('Check for updates'),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                        child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: _versionCard(
                          () => setState(() => _showAbout = true),
                          selected: _showAbout),
                    )),
                    if (displayedItems.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text('No results',
                              style: TextStyle(
                                  fontFamily: 'Geist',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: HiemalPalette.of(context).flurry)),
                        ),
                      )
                    else
                      SliverList.builder(
                        itemCount: displayedItems.length,
                        itemBuilder: (context, index) {
                          final item = displayedItems[index];
                          final itemIndex = visibleItems.indexOf(item);
                          final isSelected =
                              !_showAbout && itemIndex == safeIndex;
                          return _buildMenuTile(item, itemIndex, isSelected);
                        },
                      ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: PlainButton(
                          onPressed: () => launchURLWithConfirmation(
                            'https://flutter.dev/',
                            context: context,
                          ),
                          child:
                              title('${S.current.Made_With_Flutter} Flutter'),
                        ),
                      ),
                    ),
                    SB.lh80,
                  ],
                ),
              ),
            ),
          ),
          // Resizable divider
          MouseRegion(
            cursor: SystemMouseCursors.resizeColumn,
            child: GestureDetector(
              onHorizontalDragUpdate: (details) {
                setState(() {
                  final newWidth = _leftPanelWidth + details.delta.dx;
                  _leftPanelWidth = newWidth.clamp(
                    _minLeftPanelWidth,
                    _maxLeftPanelWidth,
                  );
                });
              },
              child: Container(
                width: 8,
                color: Colors.transparent,
                child: Center(
                  child: Container(
                    width: 2,
                    height: 40,
                    decoration: BoxDecoration(
                      color: HiemalPalette.of(context).rimeStrong,
                      borderRadius: HiemalShape.pill,
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Right panel - Selected settings content, max 760dp wide and
          // left-aligned with a responsive horizontal gutter.
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: ResponsiveHelper.getHorizontalPadding(context)),
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: AnimatedSwitcher(
                    duration:
                        reduceMotion ? Duration.zero : HiemalMotion.standard,
                    switchInCurve: HiemalMotion.enter,
                    switchOutCurve: HiemalMotion.air,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: Transform.scale(
                        scale: 0.99 + 0.01 * animation.value,
                        child: Transform.translate(
                          offset: Offset(0, 6 * (1 - animation.value)),
                          child: child,
                        ),
                      ),
                    ),
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topLeft,
                      children: [
                        ...previous,
                        if (current != null) current,
                      ],
                    ),
                    child: KeyedSubtree(
                      key: ValueKey(
                          _showAbout ? 'about' : visibleItems[safeIndex].text),
                      child: _showAbout
                          ? AboutPage()
                          : visibleItems[safeIndex].contentBuilder(
                              context,
                              widget.onUiChange,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Min-36dp pill, snowbank fill, grows with the text scale instead of
  // clipping at large accessibility sizes. Typing filters the menu
  // below by title/description; Enter selects the first result.
  Widget _buildSidebarSearch(BuildContext context) {
    final p = HiemalPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: p.snowbank,
          borderRadius: HiemalShape.pill,
        ),
        child: Row(children: [
          const SizedBox(width: 12),
          Icon(Icons.search, size: 18, color: p.flurry),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _searchQuery = value),
              onSubmitted: (_) => _selectFirstSearchResult(),
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(
                  fontFamily: 'Geist', fontSize: 14, color: p.glacier),
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                hintText: S.current.Search,
                hintStyle: TextStyle(
                    fontFamily: 'Geist', fontSize: 14, color: p.flurry),
              ),
            ),
          ),
          const SizedBox(width: 12),
        ]),
      ),
    );
  }

  Widget _buildMenuTile(_SettingsItem item, int index, bool isSelected) {
    final autofocus = false;
    if (autofocus) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _menuAutofocusClaimed = true);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: OptionTile(
        iconData: item.iconData,
        text: item.text,
        desc: item.desc,
        selected: isSelected,
        focusNode: _menuNodeFor(item),
        autofocus: autofocus,
        onFocusChange: (focused) => _handleMenuFocus(item, focused),
        onPressed: () => _openMenuItem(item, index),
      ),
    );
  }

  void _openMenuItem(_SettingsItem item, int index) {
    if (item.replayOnboarding) {
      _replayOnboarding(context);
      return;
    }
    if (index >= 0) {
      setState(() {
        _selectedIndex = index;
        _showAbout = false;
      });
    }
  }

  // Compact layout settings options (navigate to new pages).
  // Bento: one wide feature tile (Theme), list-heavy rows full-width with
  // disc leading, compact pairs side-by-side. Same destinations throughout.
  List<Widget> _buildCompactSettingOptions(BuildContext context) {
    final rows = <Widget>[
      _versionCard(
          () => gotoPage(context: context, newPage: const AboutPage())),
      const SettingHeader('Personalization', inset: 4),
      _featureTile(
        Icons.color_lens,
        S.current.Theme_Settings,
        S.current.Theme_setting_desc_v2,
        () => gotoPage(context: context, newPage: ThemeSettings()),
      ),
      _pairRow([
        _halfTile(Icons.language, S.current.Language_settings,
            () => _openLanguageSettings(context)),
        _halfTile(
            Icons.notifications,
            S.current.Notification_Settings,
            () => gotoPage(
                context: context, newPage: NotificationSettingsPage())),
      ]),
      OptionTile(
          text: S.current.User_Preferences,
          iconData: Icons.room_preferences,
          desc: S.current.User_Preferences_desc,
          onPressed: () => _openUserPreferences(context)),
      const SettingHeader('Library', inset: 4),
      OptionTile(
          text: S.current.List_preferences,
          iconData: Icons.list_alt,
          desc: S.current.List_preferences_desc,
          discLeading: true,
          onPressed: () =>
              gotoPage(context: context, newPage: ListPreferenceSettings())),
      OptionTile(
          text: S.current.Home_Page_Setting,
          iconData: Icons.home_work,
          desc: S.current.HomePageSettings_desc,
          discLeading: true,
          onPressed: () {
            gotoPage(
                context: context,
                newPage: HomePageSettings(
                  onUiChange: () {
                    if (widget.onUiChange != null) widget.onUiChange!();
                  },
                ));
          }),
      OptionTile(
          text: S.current.Anime_Manga_settings,
          iconData: LineIcons.columns,
          desc: S.current.Anime_Manga_settings_desc,
          discLeading: true,
          onPressed: () {
            gotoPage(context: context, newPage: AnimeMangaSettings());
          }),
      _pairRow([
        _halfTile(LineIcons.microphone, S.current.Dub_Settings,
            () => gotoPage(context: context, newPage: DubSettingsPage())),
        _halfTile(LineIcons.play, S.current.Replay_onboarding,
            () => _replayOnboarding(context)),
      ]),
      const SettingHeader('App & data', inset: 4),
      if (kDebugMode)
        OptionTile(
          text: 'Cache Settings',
          onPressed: () =>
              gotoPage(context: context, newPage: CacheSettingsPage()),
        ),
      _pairRow([
        _halfTile(Icons.settings_backup_restore, S.current.Backup_And_Restore,
            () => gotoPage(context: context, newPage: BackUpAndRestorePage())),
        // Null (signed out) drops out below, leaving Backup full-width.
        if (user.status == AuthStatus.AUTHENTICATED)
          _halfTile(Icons.logout, S.current.Logout,
              () => launchLogOutConfirmation(context: context)),
      ]),
      if (Platform.isLinux || Platform.isWindows || Platform.isMacOS)
        _pairRow([
          _halfTile(Icons.delete_forever, "Clear App Storage",
              () => _clearAppStorage(context)),
        ]),
      PlainButton(
        onPressed: () =>
            launchURLWithConfirmation('https://flutter.dev/', context: context),
        child: title('${S.current.Made_With_Flutter} Flutter'),
      ),
      SB.h120,
    ];
    // One-shot entrance: fade+rise per row/header, capped inside
    // HiemalStagger (18ms steps, max 8), instant under reduce-motion.
    return rows.indexed
        .map((e) => HiemalStagger(index: e.$1, child: e.$2))
        .toList();
  }

  Future<void> _replayOnboarding(BuildContext context) async {
    // Only the intro-seen flag flips; profile/list/theme prefs stay as-is.
    user.pref.firstTime = true;
    await user.setMetadata();
    if (!context.mounted) return;
    gotoPage(context: context, newPage: IntroScreen());
  }

  void _clearAppStorage(BuildContext context) async {
    final result = await showConfirmationDialog(
      context: context,
      alertTitle: "Clear App Storage?",
      desc: "This will remove all data and settings. App will restart.",
    );
    if (result) {
      await CacheManager.instance.clearAppStorage();
      showToast("App Storage Cleared");
      RestartApp.restartApp(context);
    }
  }

  Widget _disc(IconData icon, double size) {
    final p = HiemalPalette.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.snowbank,
        shape: BoxShape.circle,
        border: Border.all(color: p.rime),
      ),
      child: Icon(icon, size: size * 0.48, color: p.flurry),
    );
  }

  /// Half-width compact tile for [_pairRow]; label wraps to 2 lines max so
  /// long names shrink gracefully instead of overflowing at 320dp.
  Widget _halfTile(IconData icon, String label, VoidCallback open) {
    final p = HiemalPalette.of(context);
    return Expanded(
        child: HiemalPressScale(
            child: SettingsCard(
                child: InkWell(
      onTap: open,
      child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _disc(icon, 38),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: p.glacier))),
            ],
          )),
    ))));
  }

  /// Side-by-side compact tiles, equal height, 10dp gap, 10dp below
  /// (matches OptionTile's bottom spacing so rows align).
  Widget _pairRow(List<Widget> tiles) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      // No IntrinsicHeight/stretch: the tiles' discs fix the row
      // height, and press wrappers below use LayoutBuilder (no
      // intrinsics, and stretch needs a bounded height here).
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            tiles[i],
          ],
        ],
      ),
    );
  }

  /// The wide feature tile: bigger disc, type and height than a plain row.
  Widget _featureTile(
      IconData icon, String label, String desc, VoidCallback open) {
    final p = HiemalPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: HiemalPressScale(
          child: SettingsCard(
              child: InkWell(
                  onTap: open,
                  child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        children: [
                          _disc(icon, 48),
                          const SizedBox(width: 14),
                          Expanded(
                              child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontFamily: 'Geist',
                                      fontSize: 19,
                                      fontWeight: FontWeight.w700,
                                      color: p.glacier)),
                              const SizedBox(height: 4),
                              Text(desc,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontFamily: 'Geist',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: p.flurry)),
                            ],
                          )),
                          Icon(Icons.chevron_right, size: 20, color: p.flurry),
                        ],
                      ))))),
    );
  }

  Widget _versionCard(VoidCallback open, {bool selected = false}) {
    final p = HiemalPalette.of(context);
    // Expanded sidebar: one compact row so the version does not push
    // the menu down. Phone keeps the tall card below.
    if (MediaQuery.sizeOf(context).width >= 840) {
      final card = SettingsCard(
          child: HiemalPressScale(
              child: InkWell(
                  onTap: open,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    child: Row(children: [
                      const AppBadge(size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('${S.current.About} hiemal',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontFamily: 'Geist',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: p.glacier)),
                          AppVersionText(
                              maxLines: 1,
                              style: TextStyle(
                                  fontFamily: 'Geist',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: p.flurry)),
                        ],
                      )),
                      Icon(Icons.arrow_forward_rounded,
                          size: 18, color: p.flurry),
                    ]),
                  ))));
      if (!selected) return card;
      return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.glacier, width: 1.5),
        ),
        child: card,
      );
    }
    return SettingsCard(
        child: HiemalPressScale(
            child: InkWell(
                onTap: open,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          const AppBadge(size: 36),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Text('${S.current.About} hiemal',
                                  style: TextStyle(
                                      fontFamily: 'Geist',
                                      color: p.flurry,
                                      fontWeight: FontWeight.w500))),
                          Icon(Icons.arrow_forward_rounded, color: p.flurry),
                        ]),
                        const SizedBox(height: 20),
                        FittedBox(
                            fit: BoxFit.scaleDown,
                            child: AppVersionText(
                                style: TextStyle(
                                    fontFamily: 'Poppins',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 46,
                                    height: 1.1,
                                    letterSpacing: -1.8,
                                    color: p.glacier))),
                      ]),
                ))));
  }

  void _openLanguageSettings(BuildContext context) {
    gotoPage(
      context: context,
      newPage: LanguageSettings(
        update: () {
          if (mounted) setState(() {});
        },
      ),
    );
  }

  void _openUserPreferences(BuildContext context) {
    gotoPage(
        context: context,
        newPage: SettingSliverScreen(
          titleString: S.current.User_Preferences,
          child: UserPrefSettings(
            onUiChange: () {
              if (widget.onUiChange != null) widget.onUiChange!();
            },
          ),
        ));
  }
}
