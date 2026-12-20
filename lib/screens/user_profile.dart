import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/api/external_api.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/settings_page.dart';
import 'package:hiemal/pages/side_bar.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/screens/local_profile_screen.dart';
import 'package:hiemal/screens/plainscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/util/account_links.dart';
import 'package:hiemal/util/image_decode.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/common/image_preview.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/home/bookmarks_widget.dart';
import 'package:hiemal/widgets/homeappbar.dart';
import 'package:hiemal/widgets/loading/expandedwidget.dart';
import 'package:hiemal/widgets/hiemal/ambient_artwork_backdrop.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/widgets/slivers.dart';
import 'package:hiemal/widgets/user/signinpage.dart';
import 'package:hiemal/widgets/user/stats_screen.dart';
import 'package:hiemal/widgets/user/user_header.dart';
import 'package:hiemal/widgets/will_pop_widget.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';

/// `identityInHeader` is true when the caller (userpop) already renders
/// the banner identity above the tabs, so the stats tab drops its card.
typedef ProfileTabBuilder = Widget Function(
    String username, bool isSelf, ScrollController? controller,
    [bool? identityInHeader]);

final profileHeaders = [
  UserProfileType(
      S.current.Profile,
      Icons.stacked_bar_chart,
      (name, isSelf, c, [identityInHeader]) => UserStatsScreen(
            username: name,
            isSelf: isSelf,
            scrollController: c,
            showIdentity: identityInHeader != true,
          )),
  UserProfileType(
      S.current.Friends,
      Icons.people_alt,
      (name, _, c, [identityInHeader]) =>
          UserHeader().friendsWidget(name, scrollController: c),
      malOnly: true),
  UserProfileType(
      S.current.Clubs,
      Icons.castle,
      (name, _, c, [identityInHeader]) =>
          UserHeader().clubsWidget(name, scrollController: c),
      malOnly: true),
  UserProfileType(
      S.current.About,
      Icons.info,
      (name, _, c, [identityInHeader]) =>
          UserHeader().aboutWidget(name, true, c),
      malOnly: true),
  UserProfileType(
      S.current.Favorites,
      Icons.favorite,
      (name, _, c, [identityInHeader]) =>
          UserHeader().favoritesWidget(name, scrollController: c),
      malOnly: true),
  UserProfileType(
      S.current.History,
      Icons.history,
      (name, _, c, [identityInHeader]) =>
          UserHistoryWidget(username: name, scrollController: c),
      malOnly: true),
];

PreferredSize profileHeaderWidget({
  required PageController pageController,
  required StreamListener<int> pageListner,
  required List<UserProfileType> profileHeaders,
  ValueChanged<int>? onTabTap,
  bool solidBar = false,
}) {
  // 50dp strip only: hosts overlay the profileTail fade over the body
  // below the bar (HiemalBelowBarFade), so an in-strip tail here would
  // double-count as a blank band under the tabs.
  final content = SizedBox(
    height: 50.0,
    child: StreamBuilder<int?>(
        stream: pageListner.stream,
        builder: (context, snapshot) {
          final currentPage = (snapshot.data ?? 0)
              .clamp(0, profileHeaders.length - 1)
              .toInt();
          final palette = HiemalPalette.of(context);
          final reduce = HiemalMotion.reduceMotion(context);
          // Equal slots like the bottom nav: each tab's center is
          // exactly slot * (i + .5), the axis the pill slides along.
          // The fade below the strip comes from HiemalFadeStrip above
          // (plus the host's HiemalBelowBarFade over the body).
          return LayoutBuilder(builder: (context, constraints) {
            // AniList shows only Profile: a lone tab stays compact.
            final slot = profileHeaders.length == 1
                ? 140.0
                : constraints.maxWidth / profileHeaders.length;
            return Stack(children: [
              Row(children: [
                for (var i = 0; i < profileHeaders.length; i++)
                  SizedBox(
                      width: slot,
                      child: _profileTab(i, currentPage == i, palette,
                          profileHeaders, pageController, onTabTap)),
              ]),
              AnimatedPositioned(
                duration: reduce
                    ? Duration.zero
                    : const Duration(milliseconds: 320),
                curve: Curves.easeInOut,
                left: slot * (currentPage + .5) - 10,
                bottom: 2,
                child: Container(
                  width: 20,
                  height: 3,
                  decoration: BoxDecoration(
                    color: palette.glacier,
                    borderRadius: HiemalShape.pill,
                  ),
                ),
              ),
            ]);
          });
        }),
  );
  return PreferredSize(
    preferredSize: const Size(double.infinity, 50.0),
    child: solidBar
        ? Builder(
            builder: (context) => ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: ColoredBox(
                  color: HiemalPalette.of(context).frost.withValues(alpha: .8),
                  child: content,
                ),
              ),
            ),
          )
        : HiemalFadeStrip(
            pinned: true,
            tail: 0,
            child: content,
          ),
  );
}

Widget _profileTab(
    int i,
    bool active,
    HiemalPalette palette,
    List<UserProfileType> headers,
    PageController pageController,
    ValueChanged<int>? onTabTap) {
  final color = active ? palette.glacier : palette.flurry;
  return HiemalStagger(
      index: i,
      child: Semantics(
          selected: active,
          child: HiemalPressable(
            onTap: () {
              if (onTabTap != null) {
                onTabTap(i);
              } else if (HiemalMotion.reduceMotionGlobal) {
                pageController.jumpToPage(i);
              } else {
                pageController.animateToPage(
                  i,
                  duration: const Duration(milliseconds: 320),
                  curve: const Cubic(0.22, 1, 0.36, 1),
                );
              }
            },
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Center(
                    child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(headers[i].icon, size: 18, color: color),
                    const SizedBox(width: 6),
                    Text(headers[i].title,
                        maxLines: 1,
                        style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 15,
                            fontWeight:
                                active ? FontWeight.w700 : FontWeight.w500,
                            color: color)),
                  ]),
                ))),
          )));
}

class UserProfileType {
  final String title;
  final ProfileTabBuilder widget;
  final IconData icon;
  final bool isSelf;
  /// Mal-only tabs use endpoints AniList does not provide; they are hidden
  /// while an AniList account is active.
  final bool malOnly;
  UserProfileType(
    this.title,
    this.icon,
    this.widget, {
    this.isSelf = true,
    this.malOnly = false,
  });
}

class UserProfilePage extends StatefulWidget {
  final bool isSelf;
  final String? username;
  final bool showCloseBtn;
  const UserProfilePage({
    super.key,
    required this.isSelf,
    this.username,
    this.showCloseBtn = true,
  });

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  late PageController _pageController;
  late StreamListener<int> _pageListner;
  String category = 'anime';
  List<UserProfileType> get _profileHeaders {
    final tabs = user.provider == AccountProvider.anilist
        ? profileHeaders.where((tab) => !tab.malOnly).toList()
        : profileHeaders;
    return widget.isSelf ? tabs : [_userPageType(), ...tabs];
  }
  ScrollController _controller = ScrollController();
  late Future<UserProf?> _userProfFuture;
  Timer? _profileTimer;
  StreamListener<bool> _expandUserProfile = StreamListener(false);

  bool get _isDesktop =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: 0);
    _pageListner = StreamListener(0);
    _userProfFuture = _withProfileTimeout(_getUserProfileFuture());
  }

  @override
  void dispose() {
    _profileTimer?.cancel();
    super.dispose();
    _pageListner.dispose();
    _pageController.dispose();
    _controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isSelf && LocalProfileService.i.useLocal) {
      return const LocalProfileScreen();
    }
    if (user.status == AuthStatus.UNAUTHENTICATED) {
      return Scaffold(
        body: SigninWidget(),
        appBar: PreferredSize(
            preferredSize: Size(double.infinity, kToolbarHeight),
            child: Padding(
              padding: const EdgeInsets.only(top: 35.0),
              child: AppBarHome(),
            )),
      );
    }

    return WillPopWidget(
      onWillPop: () async {
        if (_expandUserProfile.currentValue!) {
          _expandUserProfile.update(false);
          return false;
        }
        return true;
      },
      child: StateFullFutureWidget<UserProf?>(
        done: (snapshot) {
          final userProf = snapshot.data;
          String? username = userProf?.name;
          return conditional(
            on: !widget.isSelf,
            parent: (child) => _otherUserPage(child, userProf),
            child: Stack(
              children: [
                NestedScrollView(
                  controller: _controller,
                  headerSliverBuilder: (_, __) {
                    final list = [
                      if (widget.isSelf)
                        _buildAppBar()
                      else
                        SliverWrapper(_headerWidget()),
                      if (widget.isSelf)
                        SliverToBoxAdapter(child: _settingsEntry()),
                    ];

                    return list;
                  },
                  body:
                      username == null ? const FutureError() : _body(username),
                ),
                // NestedScrollView body clips at the pinned bottom, so the
                // strip tail alone cannot fade scrolled cards; overlay it.
                if (widget.isSelf && !_isDesktop)
                  HiemalBelowBarFade(
                    top: MediaQuery.viewPaddingOf(context).top +
                        kToolbarHeight +
                        50.0,
                    height: HiemalFadeStrip.profileTail,
                  ),
                if (userProf != null && !widget.isSelf)
                  StreamBuilder<bool>(
                      stream: _expandUserProfile.stream,
                      initialData: _expandUserProfile.initialData,
                      builder: (context, snapshot) {
                        var boolV = snapshot.data ?? false;
                        return ExpandedSection(
                          expand: boolV,
                          child: _expandedProfileWidget(userProf),
                        );
                      }),
              ],
            ),
          );
        },
        loadingChild: widget.isSelf
            ? loadingBelowText()
            : TitlebarScreen(loadingBelowText(), appbarTitle: widget.username),
        future: () => _userProfFuture,
      ),
    );
  }

  void _reportUser(UserProf prof) {
    reportWithConfirmation(
        type: ReportType.profile,
        context: context,
        content: Row(children: [
          AvatarWidget(
            url: prof.picture,
            height: 40,
            width: 40,
          ),
          SB.w10,
          title(prof.name)
        ]),
        queryParams: {'id': prof.id});
  }

  Widget _otherUserPage(Widget child, UserProf? prof) {
    final id = prof?.id;
    final _userActions = {
      // if (id != null)
      //   S.current.Add_Friend: () {
      //     launchURLWithConfirmation(
      //         '${CredMal.htmlEnd}myfriends.php?go=add&id=$id',
      //         context: context);
      //   },
      if (id != null) S.current.Report_User: () => _reportUser(prof!),
    };
    final _userIconMap = {
      S.current.Add_Friend: Icons.person_add_alt_1,
      S.current.Report_User: Icons.report
    };
    final picture = prof?.picture;

    return TitlebarScreen(
      child,
      autoIncludeSearch: false,
      appbarTitle: widget.username,
      floatingActionButton: _floatingActionBtn(prof),
      actions: [
        SB.w20,
        if (id != null && widget.showCloseBtn)
          StreamBuilder<bool>(
              stream: _expandUserProfile.stream,
              initialData: _expandUserProfile.initialData,
              builder: (context, snapshot) {
                var boolV = snapshot.data ?? false;
                if (boolV) {
                  return SizedBox(
                    width: 35,
                    child: IconButton(
                      onPressed: () {
                        _expandUserProfile.update(false);
                      },
                      icon: Icon(Icons.close),
                    ),
                  );
                }
                return _avatar(picture);
              }),
        SB.w20,
      ],
    );
  }

  Widget _avatar(
    String? picture, {
    double height = 35,
  }) {
    const borderRadius = HiemalShape.pill;
    final palette = HiemalPalette.of(context);
    return Container(
      foregroundDecoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: palette.ice, width: 1.5)),
      height: height,
      width: height,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: CircleAvatar(
          backgroundColor: palette.snowbank,
          foregroundColor: palette.glacier,
          radius: height / 2,
          child: InkWell(
            onTap: _onAvatarTap,
            onLongPress: () {
              if (picture != null) zoomInImage(context, picture);
            },
            borderRadius: borderRadius,
            child: picture == null
                ? Icon(Icons.person)
                : CachedNetworkImage(
                    imageUrl: picture,
                    width: height,
                    height: height,
                    fit: BoxFit.cover,
                  ),
          ),
        ),
      ),
    );
  }

  _onAvatarTap() {
    _expandUserProfile.update(!_expandUserProfile.currentValue!);
  }

  Widget _floatingActionBtn(UserProf? prof) {
    return BookMarkFloatingButton(
      type: BookmarkType.malUser,
      id: widget.username,
      data: UserProf(
        name: widget.username,
        picture: prof?.picture,
      ),
    );
  }

  Future<UserProf?> _getUserProfileFuture() async {
    if (widget.isSelf) {
      if (LocalProfileService.i.useLocal) {
        return null;
      }
      return UserProfService.i.userProf;
    } else {
      return MalUser.getUserInfo(username: widget.username!, fromCache: true);
    }
  }

  // Cancellable timeout: Future.timeout's timer cannot be cancelled on
  // dispose, and a pending timer outliving the widget is a leak.
  Future<UserProf?> _withProfileTimeout(Future<UserProf?> future) {
    final completer = Completer<UserProf?>();
    _profileTimer?.cancel();
    _profileTimer = Timer(const Duration(seconds: 30), () {
      if (!completer.isCompleted) {
        completer.completeError(TimeoutException('profile load timed out'));
      }
    });
    future.then((value) {
      _profileTimer?.cancel();
      if (!completer.isCompleted) completer.complete(value);
    }, onError: (Object e, StackTrace st) {
      _profileTimer?.cancel();
      if (!completer.isCompleted) completer.completeError(e, st);
    });
    return completer.future;
  }

  // Labeled counterpart to the app-bar gear, in the header area.
  Widget _settingsEntry() {
    final palette = HiemalPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
      child: Material(
        color: palette.drift,
        borderRadius: HiemalShape.tile,
        clipBehavior: Clip.antiAlias,
        child: HiemalPressable(
          borderRadius: HiemalShape.tile,
          onTap: () => gotoPage(context: context, newPage: SettingsPage()),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: palette.snowbank,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.settings_rounded,
                      size: 16, color: palette.glacier),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(S.current.Settings,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.glacier,
                      )),
                ),
                Icon(Icons.chevron_right_rounded, color: palette.flurry),
              ],
            ),
          ),
        ),
      ),
    );
  }

  SliverLayoutBuilder _buildAppBar() {
    return SliverLayoutBuilder(
      builder: (p0, c) => SliverAppBar(
        automaticallyImplyLeading: false,
        pinned: true,
        floating: true,
        expandedHeight: 110,
        actions: [SB.z],
        title: Padding(
          padding: const EdgeInsets.only(bottom: 5.0),
          child: AppBarHome(
            onUiChange: () {
              if (mounted) setState(() {});
            },
          ),
        ),
        titleSpacing: 0.0,
        bottom: _headerWidget(),
        toolbarHeight: kToolbarHeight,
      ),
    );
  }

  PreferredSize _headerWidget() {
    return profileHeaderWidget(
      pageController: _pageController,
      pageListner: _pageListner,
      profileHeaders: _profileHeaders,
      solidBar: _isDesktop,
    );
  }

  UserProfileType _userPageType() {
    return UserProfileType(
      S.current.List,
      Icons.list,
      (username, isSelf, c, [identityInHeader]) => UserPage(
        username: username,
        initalPageIndex: 1,
        isSelf: isSelf,
        category: category,
        controller: _controller,
      ),
    );
  }

  Widget _expandedProfileWidget(UserProf prof) {
    return SizedBox(
      height: 265.0,
      width: double.infinity,
      child: Material(
        color: HiemalPalette.of(context).snowbank,
        borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(HiemalShape.radiusCard)),
        child: Stack(
          children: [
            if (prof.id != null) _profileBackground(prof),
            Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(height: 40),
                _avatar(
                  prof.picture,
                  height: 96,
                ),
                SB.h30,
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 15.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      ShadowButton(
                        onPressed: () => launchURLWithConfirmation(
                          accountProfileUrl('${prof.name}'),
                          context: context,
                        ),
                        child: iconAndText(
                          Icons.open_in_browser,
                          S.current.Open_In_Browser,
                        ),
                      ),
                      ShadowButton(
                        onPressed: () => _reportUser(prof),
                        child: iconAndText(
                          Icons.report,
                          S.current.Report_User,
                        ),
                      )
                    ],
                  ),
                ),
                SizedBox(width: double.infinity),
                SB.h20,
              ],
            ),
          ],
        ),
      ),
    );
  }

  StateFullFutureWidget<String?> _profileBackground(UserProf prof) {
    return StateFullFutureWidget<String?>(
      future: () => UserProfService.i.getProfileBGDownloadUrl(prof.id!),
      loadingChild: SB.z,
      done: (snapshot) {
        final url = snapshot.data;
        if (url == null || url.isEmpty) return SB.z;
        return SizedBox(
          height: 140,
          width: double.infinity,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => zoomInImage(context, url),
            child: AmbientArtworkBackdrop(url: url),
          ),
        );
      },
    );
  }

  Widget _body(String username) {
    return PageView.builder(
      onPageChanged: (value) => _pageListner.update(value),
      controller: _pageController,
      itemCount: _profileHeaders.length,
      itemBuilder: (context, index) =>
          _profileHeaders[index].widget(username, widget.isSelf, null),
    );
  }
}
