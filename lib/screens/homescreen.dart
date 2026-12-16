import 'package:hiemal/widgets/common/max_content_width.dart';
import 'dart:async' as async;
import 'dart:io';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/notifservice.dart';

import 'package:hiemal/pages/explorepage.dart';
import 'package:hiemal/pages/forumpage.dart';
import 'package:hiemal/pages/homepage.dart';
import 'package:hiemal/pages/settings/about.dart';
import 'package:hiemal/pages/settings_page.dart';
import 'package:hiemal/pages/side_bar.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/pages/userpop.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/util/responsive_helper.dart';
import 'package:hiemal/util/linux_desktop_helper.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/background.dart';
import 'package:hiemal/widgets/bottomnavbar.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/hiemal/sidebar_rail.dart';
import 'package:hiemal/widgets/tab_switch_transition.dart';
import 'package:hiemal/widgets/home/anime_calendar.dart';
import 'package:hiemal/widgets/home/bookmarks_widget.dart';
import 'package:hiemal/widgets/home/feature_first.dart';
import 'package:hiemal/widgets/rail_profile_icon.dart';
import 'package:hiemal/widgets/will_pop_widget.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:line_icons/line_icons.dart';

import '../main.dart';

/// Tracks the root navigator stack (registered in main.dart) so tab
/// switches can dismiss modal sheets/dialogs floating above the tab
/// scaffold without ever popping a pushed page — the public Navigator
/// API exposes no current-route getter.
class ModalRouteTracker extends NavigatorObserver {
  final List<Route<dynamic>> _stack = [];

  /// Number of modal routes (bottom sheets, dialogs, popups) on top of
  /// the stack — the only routes a tab switch may dismiss.
  int get trailingModalCount {
    var count = 0;
    for (var i = _stack.length - 1; i >= 0 && _stack[i] is PopupRoute; i--) {
      count++;
    }
    return count;
  }

  @visibleForTesting
  void reset() => _stack.clear();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _stack.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _stack.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _stack.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) _stack.remove(oldRoute);
    if (newRoute != null) _stack.add(newRoute);
  }
}

final modalRouteTracker = ModalRouteTracker();

class OpacityAnima extends AnimatedWidget {
  OpacityAnima({key, animation, this.child})
      : super(
          key: key,
          listenable: animation,
        );

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    Animation<double> animation = listenable as Animation<double>;
    return Opacity(
      opacity: animation.value,
      child: child,
    );
  }
}

class HomeScreen extends StatefulWidget {
  final int? pageIndex;
  final Node? notifNode;
  final Uri? uri;
  final Widget? loadWidget;

  const HomeScreen(
      {Key? key, this.pageIndex, this.notifNode, this.uri, this.loadWidget})
      : super(key: key);

  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int pageIndex = 0;
  int _tabDirection = 0;
  final backImagePages = [homeIndex];

  Map<int, Widget> homeWidgets = {};
  // Pages built at least once this session (keep-pages mode): only these
  // are mounted, so cold start does not build every tab eagerly.
  final Set<int> _visited = {};
  async.StreamSubscription? _traySubscription;
  bool _startUpApplied = false;
  bool _railCollapsed = false;

  @override
  void initState() {
    super.initState();
    pageIndex = 0;

    // Initialize with phone widgets by default
    // Will be updated in didChangeDependencies based on actual screen size
    homeWidgets = _getPhoneWidgets();

    // Widget pageIndex takes precedence; the startup page preference is
    // applied in didChangeDependencies, once the screen size is known.
    if (widget.pageIndex != null) {
      pageIndex = widget.pageIndex!;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await setupScheduledNotifications();
      HiemalApi.i.scheduleForMalIds.then((value) => logHiemal('loaded'));
      if (widget.uri != null) {
        Navigator.pushNamed(context, widget.uri!.path);
      } else if (widget.notifNode?.id == -1) {
        // Digest notification tap: open the watching list.
        final expanded = ResponsiveHelper.getScreenSize(context).index >=
            ScreenSize.expanded.index;
        _selectTab(expanded ? profileIndex : phoneProfileIndex);
      } else if (widget.notifNode != null) {
        gotoPage(
          context: context,
          newPage: ContentDetailedScreen(
            category: "anime",
            id: widget.notifNode!.id,
            node: widget.notifNode,
          ),
        );
      } else if (widget.loadWidget != null) {
        gotoPage(context: context, newPage: widget.loadWidget!);
      } else {
        if (hasNewFeatures) {
          showCupertinoDialog(
              context: context,
              barrierDismissible: true,
              builder: (context) => AnimatedPadding(
                    padding: MediaQuery.of(context).viewInsets,
                    duration: const Duration(milliseconds: 100),
                    curve: Curves.decelerate,
                    child: FeatureShowCase(),
                  ));
        }
      }

      if (Platform.isLinux) {
        _traySubscription =
            LinuxDesktopHelper.onNavigationEvent.listen((event) {
          int targetIndex = homeIndex;
          switch (event) {
            case LinuxTrayEvent.search:
              targetIndex = searchIndex;
              break;
            case LinuxTrayEvent.userList:
              targetIndex = userIndex;
              break;
            case LinuxTrayEvent.calendar:
              targetIndex = calendarIndex;
              break;
            case LinuxTrayEvent.home:
              targetIndex = homeIndex;
              break;
          }
          _onSelected(targetIndex);
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Now MediaQuery is available, determine the correct widget map
    final screenSize = ResponsiveHelper.getScreenSize(context);
    final useNavigationRail = screenSize.index >= ScreenSize.expanded.index;

    final newWidgets =
        useNavigationRail ? _getTabletWidgets() : _getPhoneWidgets();

    // Only update if the widget map has changed
    if (homeWidgets.length != newWidgets.length) {
      setState(() {
        homeWidgets = newWidgets;
      });
    }

    // Apply the startup page preference once, now that the screen size is
    // known. Applying it on every dependency change would reset the current
    // tab (e.g. when the keyboard opens).
    if (!_startUpApplied) {
      _startUpApplied = true;
      if (widget.pageIndex == null) {
        final startUpPage = useNavigationRail
            ? user.pref.startUpPageTablet.clamp(0, newWidgets.length - 1)
            : user.pref.startUpPageMobile.clamp(0, phoneProfileIndex);
        if (startUpPage != pageIndex) {
          _tabDirection =
              startUpPage > pageIndex ? 1 : (startUpPage < pageIndex ? -1 : 0);
          setState(() {
            pageIndex = startUpPage;
          });
        }
      }
    }
  }

  // Pages are mounted bare in the visited-only Stack/Offstage (or the
  // single-page branch): TabSwitchTransition owns the switch fade, and a
  // per-page Opacity layer (the old OpacityAnima at a constant 1.0) only
  // added nested saveLayers.
  Map<int, Widget> _getPhoneWidgets() {
    return {
      homeIndex: HomePage(),
      forumIndex: ForumPage(),
      userIndex: UserPage(),
      exploreIndex: ExplorePage(),
      phoneProfileIndex: UserPopSlideOpenPage(
          isSelf: true, isFullScreen: true, showCloseBtn: false),
    };
  }

  Map<int, Widget> _getTabletWidgets() {
    return {
      homeIndex: HomePage(),
      socialIndex: ForumPage(),
      userIndex: UserPage(),
      exploreIndex: ExplorePage(),
      searchIndex: GeneralSearchScreen(
          autoFocus: false, showBackButton: false, onClose: _onSearchClose),
      profileIndex: UserPopSlideOpenPage(
          isSelf: true, isFullScreen: true, showCloseBtn: false),
      bookmarksIndex: BookMarksWidget(showCloseButton: false),
      calendarIndex: AnimeCalendarWidget(showCloseButton: false),
      settingsIndex: SettingsPage(),
    };
  }

  void _selectTab(int value) {
    _visited.add(value);
    if (value == pageIndex) return;
    // Sheets/dialogs live on the root navigator above this scaffold:
    // switching tabs underneath strands them (and their barrier) over
    // the new tab. Dismiss trailing modal routes only, never a page.
    var modals = modalRouteTracker.trailingModalCount;
    while (modals-- > 0) {
      Navigator.of(context).maybePop();
    }
    _tabDirection = value > pageIndex ? 1 : (value < pageIndex ? -1 : 0);
    if (mounted)
      setState(() {
        pageIndex = value;
      });
  }

  void _onSearchClose() {
    _selectTab(homeIndex);
  }

  @override
  void dispose() {
    _traySubscription?.cancel();
    super.dispose();
  }

  setupScheduledNotifications() async {
    // No permission ask on startup (contextual only, in settings);
    // the service itself handles MAL unauthenticated/local profiles.
    NotificationService().scheduledNotifcation();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = ResponsiveHelper.getScreenSize(context);
    final useNavigationRail = screenSize.index >= ScreenSize.expanded.index;
    // Desktop: transparent scaffold lets the window canvas show through;
    // phone keeps the theme frost.
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    _visited.add(pageIndex);

    final bodyContent = WillPopWidget(
      onWillPop: () async {
        return true;
      },
      child: Stack(
        children: [
          // Background only mounts on pages that show it; elsewhere the
          // layer (and its image decode) stays out of the tree entirely.
          if (backImagePages.contains(pageIndex))
            AnimatedOpacity(
              opacity: 1,
              duration: Duration(milliseconds: 300),
              child: Background(
                context: context,
                height: MediaQuery.of(context).size.height / 2,
                showLocalFile: user.pref.bgPath != null,
                url: user.pref.bgPath,
              ),
            ),
          MaxContentWidth(
            child: TabSwitchTransition(
              tabIndex: pageIndex,
              direction: _tabDirection,
              child: user.pref.keepPagesInMemory
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        for (final entry in homeWidgets.entries)
                          if (_visited.contains(entry.key))
                            // TickerMode mutes animations tickers in hidden
                            // pages; bare Offstage keeps them burning frames.
                            TickerMode(
                              enabled: entry.key == pageIndex,
                              child: Offstage(
                                key: ValueKey(entry.key),
                                offstage: entry.key != pageIndex,
                                child: entry.value,
                              ),
                            ),
                      ],
                    )
                  : homeWidgets[pageIndex % homeWidgets.length]!,
            ),
          ),
        ],
      ),
    );

    if (useNavigationRail) {
      // Floating pill rail, labelled when expanded and icon-only when
      // collapsed. Collapsing is the chevron tab on the rail's right
      // edge; profile/settings stay pinned at the bottom of the
      // scroll-proof pill.
      final railItems = <HiemalRailItem>[
        HiemalRailItem(
          index: homeIndex,
          label: S.current.Home,
          icon: LineIcons.home,
        ),
        HiemalRailItem(
          index: socialIndex,
          label: S.current.Social,
          icon: LineIcons.users,
        ),
        HiemalRailItem(
          index: userIndex,
          label: S.current.List,
          icon: LineIcons.list,
        ),
        HiemalRailItem(
          index: exploreIndex,
          label: S.current.Explore,
          icon: LineIcons.compass,
        ),
        HiemalRailItem(
          index: searchIndex,
          label: S.current.Search,
          icon: LineIcons.search,
        ),
        HiemalRailItem(
          index: bookmarksIndex,
          label: S.current.Bookmarks,
          icon: LineIcons.bookmark,
        ),
        HiemalRailItem(
          index: calendarIndex,
          label: S.current.Calendar,
          icon: LineIcons.calendar,
        ),
      ];
      final bottomItems = <HiemalRailItem>[
        HiemalRailItem(
          index: profileIndex,
          label: S.current.Profile,
          child: _userProfileWidget(),
          selectedChild: _userProfileWidget(isSelected: true),
        ),
        HiemalRailItem(
          index: settingsIndex,
          label: S.current.Settings,
          icon: LineIcons.cog,
        ),
      ];
      return Scaffold(
        backgroundColor: isDesktop ? Colors.transparent : null,
        body: Row(
          children: [
            HiemalPillRail(
              items: railItems,
              bottomItems: bottomItems,
              selectedIndex: pageIndex,
              onDestinationSelected: _onSelected,
              collapsed: _railCollapsed,
              onToggleCollapsed: () =>
                  setState(() => _railCollapsed = !_railCollapsed),
              collapseLabel: S.current.Collapse,
              expandLabel: S.current.Open,
            ),
            Expanded(child: bodyContent),
          ],
        ),
      );
    } else {
      // On phone, clamp pageIndex to valid phone navigation range (0-4)
      final phonePageIndex = pageIndex.clamp(0, phoneProfileIndex);
      return Scaffold(
        backgroundColor: isDesktop ? Colors.transparent : null,
        // extendBody: the body/background runs behind the transparent
        // pill; only the pill itself (border + shadow) is visible.
        extendBody: true,
        bottomNavigationBar: BottomNavBar(
          startIndex: phonePageIndex,
          onChanged: _selectTab,
        ),
        body: bodyContent,
      );
    }
  }

  void _onSelected(int value) {
    if (value == settingsIndex) {
      _selectTab(settingsIndex);
      return;
    }
    if (value == profileIndex &&
        user.status != AuthStatus.AUTHENTICATED &&
        !LocalProfileService.i.useLocal) {
      gotoPage(context: context, newPage: SettingsPage());
      return;
    }
    _selectTab(value);
  }

  Widget _userProfileWidget({bool isSelected = false}) {
    if (user.status != AuthStatus.AUTHENTICATED) {
      return _localProfileFallback(isSelected);
    }
    return RailProfileIcon(
      future: UserProfService.i.userProf,
      isSelected: isSelected,
      onTap: () => _onSelected(profileIndex),
    );
  }

  // Local (non-MAL) profile slot: photo when one exists, else initials
  // of the local profile name, else a person icon. Never the settings
  // gear, which already shows in the item below.
  Widget _localProfileFallback(bool isSelected) {
    final name =
        (LocalProfileService.i.profile?['name'] as String?)?.trim() ?? '';
    final initials = name.isEmpty
        ? ''
        : name
            .split(RegExp(r'\s+'))
            .take(2)
            .map((word) => word[0].toUpperCase())
            .join();
    return FutureBuilder<File?>(
      future: LocalProfileService.i.avatarFile(),
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file != null) {
          return ClipOval(
            child: Image.file(file, width: 40, height: 40, fit: BoxFit.cover),
          );
        }
        if (initials.isNotEmpty) {
          return Text(
            initials,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          );
        }
        return Icon(
          isSelected ? Icons.person : Icons.person_outline,
          size: 20,
        );
      },
    );
  }
}
