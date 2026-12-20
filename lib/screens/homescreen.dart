import 'package:hiemal/widgets/common/max_content_width.dart';
import 'dart:async' as async;
import 'dart:io';
import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/notifservice.dart';

import 'package:hiemal/pages/explorepage.dart';
import 'package:hiemal/pages/forumpage.dart';
import 'package:hiemal/pages/homepage.dart';
import 'package:hiemal/pages/settings_page.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/pages/userpop.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/util/responsive_helper.dart';
import 'package:hiemal/util/linux_desktop_helper.dart';
import 'package:hiemal/widgets/background.dart';
import 'package:hiemal/widgets/bottomnavbar.dart';
import 'package:hiemal/widgets/hiemal/home_tab_stack.dart';
import 'package:hiemal/widgets/home/anime_calendar.dart';
import 'package:hiemal/widgets/home/bookmarks_widget.dart';
import 'package:hiemal/widgets/home/feature_first.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/widgets/will_pop_widget.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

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

  /// True while a page sits on top of the first one (the title bar's Back).
  final ValueNotifier<bool> canGoBack = ValueNotifier(false);

  // Route changes can land mid-build, when listeners must not rebuild.
  void _publish() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      canGoBack.value = _stack.whereType<PageRoute>().length > 1;
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @visibleForTesting
  void reset() => _stack.clear();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.add(route);
    _publish();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _publish();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _publish();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) _stack.remove(oldRoute);
    if (newRoute != null) _stack.add(newRoute);
    _publish();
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

  // The shell brings the sidebar at any window width; without it (tests)
  // the page set follows the width.
  bool get _wide =>
      ShellScope.of(context) ||
      ResponsiveHelper.getScreenSize(context).index >=
          ScreenSize.expanded.index;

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

    ShellController.i.attach(this, pageIndex, _onSidebarSelect);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Signing in or out opens a new home screen: whose list is it now?
      WatchingNow.i.refresh();
      await setupScheduledNotifications();
      HiemalApi.i.scheduleForMalIds.then((value) => logHiemal('loaded'));
      if (widget.uri != null) {
        Navigator.pushNamed(context, widget.uri!.path);
      } else if (widget.notifNode?.id == -1) {
        // Digest notification tap: open the watching list.
        _selectTab(_wide ? profileIndex : phoneProfileIndex);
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
    final useNavigationRail = _wide;

    final newWidgets =
        useNavigationRail ? _getTabletWidgets() : _getPhoneWidgets();

    // Only update if the widget map has changed
    if (homeWidgets.length != newWidgets.length) {
      setState(() {
        final wasNarrow = homeWidgets.length < newWidgets.length;
        homeWidgets = newWidgets;
        // Crossing the rail <-> phone breakpoint changes what an index
        // means. Keep the user on profile where the layouts disagree, and
        // never leave the HomeTabStack pointing at an index missing from
        // its children (which would render an empty section).
        if (wasNarrow && pageIndex == phoneProfileIndex) {
          pageIndex = profileIndex;
        } else if (!useNavigationRail) {
          if (pageIndex == profileIndex || pageIndex == settingsIndex) {
            pageIndex = phoneProfileIndex;
          } else if (!homeWidgets.containsKey(pageIndex)) {
            pageIndex = pageIndex.clamp(0, phoneProfileIndex);
          }
        }
        _tabDirection = 0;
        _visited
          ..clear()
          ..add(pageIndex);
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

  // Pages are mounted bare once in HomeTabStack. It owns the switch layers,
  // so the old transition's second full-page tree (and any replay of page
  // entrance animations) is gone.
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
    ShellController.i.detach(this);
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
    final useNavigationRail = _wide;
    // Desktop: transparent scaffold lets the window canvas show through;
    // phone keeps the theme frost.
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    _visited.add(pageIndex);
    ShellController.i.pageChanged(this, pageIndex);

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
            child: HomeTabStack(
              index: pageIndex,
              direction: _tabDirection,
              // Lazy first mount, then one live element per visited page.
              // Hidden pages are offstage with their tickers paused, so
              // switching back never replays entrance animations or rebuilds
              // the page. The old transition wrapped a second copy of the
              // page in a blurred layer, which doubled the paint work and
              // made a switch look like two animations at once.
              children: {
                for (final entry in homeWidgets.entries)
                  if (_visited.contains(entry.key)) entry.key: entry.value,
              },
            ),
          ),
        ],
      ),
    );

    if (useNavigationRail) {
      return Scaffold(
        backgroundColor: isDesktop ? Colors.transparent : null,
        body: bodyContent,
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

  // The sidebar stays visible over pushed pages, so a section can be picked
  // from any depth: come back to this screen first.
  void _onSidebarSelect(int value) {
    final home = ModalRoute.of(context);
    Navigator.of(context)
        .popUntil((route) => route == home || route.isFirst);
    _onSelected(value);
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
}
