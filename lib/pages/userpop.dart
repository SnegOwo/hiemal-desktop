import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/widgets/shell/profile_header.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/settings/userprefsetting.dart';
import 'package:hiemal/pages/settings_page.dart';
import 'package:hiemal/pages/side_bar.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/screens/local_profile_screen.dart';
import 'package:hiemal/screens/user_profile.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/util/responsive_helper.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/hiemal/frost_horse_background.dart';
import 'package:hiemal/widgets/hiemal/profile_switch_transition.dart';
import 'package:hiemal/widgets/shimmecolor.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:flutter/material.dart';

class UserPopSlideOpenPage extends StatefulWidget {
  final VoidCallback? onUiChange;
  final String? username;
  final bool isSelf;
  final bool isFullScreen;
  final bool showCloseBtn;
  const UserPopSlideOpenPage({
    super.key,
    this.onUiChange,
    this.username,
    required this.isSelf,
    this.isFullScreen = false,
    this.showCloseBtn = true,
  });

  @override
  State<UserPopSlideOpenPage> createState() => _UserPopSlideOpenPageState();
}

class _UserPopSlideOpenPageState extends State<UserPopSlideOpenPage> {
  bool _isFullScreen = false;
  StreamListener<bool> _imageListener = StreamListener(false);
  late String _bgImageRefKey;
  late PageController _pageController;
  late StreamListener<int> _pageListner;
  String category = 'anime';
  List<UserProfileType> get _profileHeaders {
    final tabs = user.provider == AccountProvider.anilist
        ? profileHeaders.where((tab) => !tab.malOnly).toList()
        : profileHeaders;
    return [
      if (!isSelf) _userPageType(),
      ...tabs,
    ];
  }
  DraggableScrollableController _draggableScrollableController =
      DraggableScrollableController();
  late bool isSelf;
  late Future<UserProf?> _userProfFuture;
  bool _profileFailed = false;
  bool _localPending = false;
  Future<void>? _localLoad;
  Timer? _profileTimer;
  late UserProf? userProfSync = null;
  final ScrollController _fullScreenScrollController = ScrollController();

  // Inner tab bodies attach their own positions to the shared controller,
  // so their drags never move the outer offset; collapse is driven from
  // their scroll notifications instead (see _customScrollView).
  final ValueNotifier<double> _collapseScroll = ValueNotifier<double>(0);

  bool get _solidTopBar =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  /// Wide desktop self-profile. Its background is drawn locally (static
  /// frost + snow) instead of exposing the app-wide moving backdrop, so a
  /// section switch can never composite two different backgrounds.
  bool get _frostedDesktopProfile =>
      widget.isFullScreen &&
      _solidTopBar &&
      MediaQuery.sizeOf(context).width >= 1024;

  String get _username {
    return widget.username ?? userProfSync?.name ?? '';
  }

  UserProfileType _userPageType() {
    return UserProfileType(
      S.current.List,
      Icons.list,
      (username, s, c, [identityInHeader]) => UserPage(
        username: username,
        initalPageIndex: 1,
        isSelf: s,
        category: category,
        controller: c,
      ),
    );
  }

  @override
  void initState() {
    isSelf = widget.isSelf;
    // Cold start can miss LocalProfileService.load() in main (shared
    // try/catch there); this route is the shared local/MAL gate, so
    // (re)load from disk before falling through to the MAL path.
    if (widget.isSelf && !LocalProfileService.i.useLocal) {
      _localPending = true;
      _localLoad = LocalProfileService.i.load().whenComplete(() {
        _localPending = false;
        if (mounted) setState(() {});
      });
    }
    _startProfileFuture();
    _bgImageRefKey = MalAuth.codeChallenge(10);
    _pageController = PageController(initialPage: 0);
    _pageListner = StreamListener(0);
    _isFullScreen = widget.isFullScreen;
    super.initState();
  }

  @override
  void dispose() {
    _profileTimer?.cancel();
    _draggableScrollableController.dispose();
    _fullScreenScrollController.dispose();
    _pageController.dispose();
    _pageListner.dispose();
    _collapseScroll.dispose();
    super.dispose();
  }

  void _startProfileFuture() {
    _profileFailed = false;
    _favourites = null;
    _userProfFuture =
        _withProfileTimeout(_getUserProfileFuture()).then((value) {
      userProfSync = value;
      if (mounted) setState(() {});
      return value;
    }).onError((e, _) {
      _profileFailed = true;
      if (mounted) setState(() {});
      return null;
    });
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

  Future<UserProf?> _getUserProfileFuture() async {
    if (widget.isSelf) {
      await _localLoad;
      if (LocalProfileService.i.useLocal) {
        return null;
      }
    }
    if (widget.isSelf) {
      return UserProfService.i.userProf;
    } else {
      return MalUser.getUserInfo(username: _username, fromCache: true);
    }
  }

  Future<String?> _getProfileImageUrlFuture(int? id) async {
    if (id == null) {
      return Future.value(null);
    } else {
      return UserProfService.i.getProfileBGDownloadUrl(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isSelf && LocalProfileService.i.useLocal) {
      return const LocalProfileScreen();
    }
    if (_localPending && !_profileFailed) {
      return Scaffold(body: loadingBelowText());
    }
    if (widget.isFullScreen) {
      return Scaffold(
        backgroundColor:
            _frostedDesktopProfile ? HiemalPalette.of(context).frost : null,
        body: _customScrollView(_fullScreenScrollController),
      );
    }
    return NotificationListener<DraggableScrollableNotification>(
      onNotification: (notification) {
        final bool isSheetFullScreen = notification.extent >= 0.99;
        if (_isFullScreen != isSheetFullScreen) {
          setState(() {
            _isFullScreen = isSheetFullScreen;
          });
        }
        return true;
      },
      child: DraggableScrollableSheet(
        // Friend List tab nests its own tab bar + 60px list padding inside
        // the body sliver; below ~0.9 the 180px header + tabs starve that
        // body to a few px on phone heights (black empty sheet).
        initialChildSize: isSelf ? 0.5 : 0.92,
        minChildSize: 0.5,
        maxChildSize: 1.0,
        expand: false,
        shouldCloseOnMinExtent: true,
        controller: _draggableScrollableController,
        builder: (BuildContext context, ScrollController scrollController) {
          return Material(
            borderRadius: _isFullScreen
                ? BorderRadius.zero
                : BorderRadius.only(
                    topLeft: Radius.circular(32.0),
                    topRight: Radius.circular(32.0),
                  ),
            child: _customScrollView(scrollController),
          );
        },
      ),
    );
  }

  // Collapsing header geometry: 176dp banner/flexible area + the pinned
  // 50dp tab strip = 226dp expanded; the toolbar collapses to a 64dp bar
  // (small avatar + name) above the always-pinned tabs (114dp painted;
  // the 20dp profileTail fade overlays the body below it, not the bar).
  static const double _bannerHeight = 176;
  static const double _collapsedBarHeight = 64;
  static const double _fadeDistance = 72;
  static const double _pillFadeDistance = 56;
  static const double _collapseDistance =
      _bannerHeight - _collapsedBarHeight; // 112

  /// The desktop page has a header of its own.
  bool get _shell => widget.isFullScreen && ShellScope.of(context);
  double get _banner => _shell ? ProfileHeader.expanded : _bannerHeight;
  double get _folds => _banner - _collapsedBarHeight;

  Future<List<Node>>? _favourites;

  Widget _shellHeader(double folded) {
    final prof = userProfSync;
    if (_username.isNotEmpty) {
      _favourites ??= loadFavourites(isSelf ? '@me' : _username);
    }
    return FutureBuilder<List<Node>>(
      future: _favourites,
      builder: (context, shelf) => StateFullFutureWidget<String?>(
        refKey: '$_bgImageRefKey ${prof?.id}',
        future: () => _getProfileImageUrlFuture(prof?.id),
        loadingChild: _profileHeader(prof, shelf.data, null, folded),
        done: (snap) => _profileHeader(prof, shelf.data, snap.data, folded),
      ),
    );
  }

  Widget _profileHeader(
          UserProf? prof, List<Node>? shelf, String? background, double folded) =>
      ProfileHeader(
        profile: prof,
        favourites: shelf ?? const [],
        background: background,
        folded: folded,
        actions: [
          if (isSelf) _profileBgEditWidget(background),
          if (isSelf && user.hasBothAccounts && user.showAccountSwitch)
            _headerPill(
              key: const ValueKey('profile-switch'),
              icon: Icons.swap_horiz_rounded,
              label: 'Switch',
              compact: true,
              onPressed: _switchAccount,
            ),
          if (!isSelf && prof?.id != null) _reportUserWidget(prof!),
        ],
      );

  static double _collapseT(double scroll) =>
      (scroll / _fadeDistance).clamp(0.0, 1.0);

  Widget _customScrollView(ScrollController scrollController) {
    final body = _body(scrollController);
    final tabs = _headerWidget();
    final tabsHeight = tabs.preferredSize.height;
    final profilePalette = HiemalPalette.of(context);
    // Depth>=1 updates come from the tab bodies' own scrollables (they
    // share this controller but keep separate positions, and the outer
    // view has no scroll extent thanks to SliverFillRemaining), so the
    // collapse is driven by shrinking expandedHeight from their offset.
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: (notification) {
        if (notification.depth >= 1) {
          // Quantize to 0.5px: sub-pixel scroll ticks otherwise rebuild
          // the whole collapsing header per tick for an invisible move.
          final v = notification.metrics.pixels.clamp(0.0, double.infinity);
          if ((v - _collapseScroll.value).abs() >= 0.5) {
            _collapseScroll.value = v;
          }
        }
        return false;
      },
      child: Stack(
        children: [
          if (_frostedDesktopProfile)
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: ColoredBox(
                    color: profilePalette.frost,
                    child: CustomPaint(
                      // Static snow/stars: a self-contained profile canvas.
                      // A local moving layer would overlap the app backdrop
                      // while a section transition is compositing.
                      painter: FrostSnowPainter(t: 0, animate: false),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          CustomScrollView(
            controller: scrollController,
            slivers: [
              SliverLayoutBuilder(
                builder: (context, constraints) {
                  return ValueListenableBuilder<double>(
                    valueListenable: _collapseScroll,
                    builder: (context, innerScroll, _) {
                      final outerScroll =
                          constraints.scrollOffset.clamp(0.0, double.infinity);
                      // In fullscreen the outer offset is a plain pixel
                      // offset; in the sheet it encodes the sheet size, so
                      // only the inner offset may drive collapse there.
                      final scroll = widget.isFullScreen
                          ? (outerScroll > innerScroll
                              ? outerScroll
                              : innerScroll)
                          : innerScroll;
                      final shrink = scroll.clamp(0.0, _folds);
                      // Fullscreen pages sit under the status bar; the sheet
                      // does not, so only fullscreen pays the extra top height.
                      // Pay the status inset only when the surface actually
                      // reaches the screen top (fullscreen, or a sheet dragged
                      // to full extent); a partial sheet's pills/geometry use
                      // the same inset-free space (see _dragPill), so the
                      // expanded avatar clears them at every inset.
                      final topExtra = (widget.isFullScreen || _isFullScreen)
                          ? MediaQuery.viewPaddingOf(context).top
                          : 0.0;
                      final bannerHeight = _banner + topExtra - shrink;
                      final palette = HiemalPalette.of(context);
                      return SliverAppBar(
                        automaticallyImplyLeading: false,
                        primary: false,
                        pinned: true,
                        // Transparent: banner flexible space backs the toolbar
                        // and the tab strip's own gradient fades content under
                        // the tabs (a solid fill would hard-cut the tail fade).
                        backgroundColor: Colors.transparent,
                        foregroundColor: palette.glacier,
                        surfaceTintColor: Colors.transparent,
                        elevation: 0,
                        scrolledUnderElevation: 0,
                        shadowColor: Colors.transparent,
                        toolbarHeight: _collapsedBarHeight + topExtra,
                        expandedHeight: bannerHeight + tabsHeight,
                        flexibleSpace: _shell
                            ? Align(
                                alignment: Alignment.topCenter,
                                child: SizedBox(
                                    height: bannerHeight,
                                    child: _shellHeader(shrink)),
                              )
                            : FlexibleSpaceBar(
                          collapseMode: CollapseMode.parallax,
                          expandedTitleScale: 1.0,
                          titlePadding: EdgeInsets.only(
                            left: 20,
                            bottom: tabsHeight + 12 + 2 * _collapseT(scroll),
                          ),
                          title: _headerTitle(scroll),
                          background: _buildHeader(
                              scroll, bannerHeight, bannerHeight + tabsHeight),
                        ),
                        bottom: tabs,
                      );
                    },
                  );
                },
              ),
              SliverFillRemaining(
                hasScrollBody: true,
                child: body,
              )
            ],
          ),
          // Body is a separate viewport (SliverFillRemaining PageView) that
          // clips at the pinned bottom, so the strip's in-bar tail never
          // overlays scrolled cards; repeat the fade over the body top,
          // tracking the collapsing app-bar height.
          if (!_solidTopBar)
            ListenableBuilder(
              // In sheet mode the fade tracks _collapseScroll alone; merging
              // the outer controller rebuilt it on every sheet drag too.
              listenable: widget.isFullScreen
                  ? Listenable.merge([_collapseScroll, scrollController])
                  : _collapseScroll,
              builder: (context, _) {
                final topExtraNow = (widget.isFullScreen || _isFullScreen)
                    ? MediaQuery.viewPaddingOf(context).top
                    : 0.0;
                // offset asserts a single attached position, but the inner
                // tab bodies share this controller too; read the outer
                // (first-attached) position's pixels instead.
                final outerNow = !scrollController.hasClients
                    ? 0.0
                    : scrollController.positions.length == 1
                        ? scrollController.offset
                        : scrollController.positions.first.pixels;
                final scrollNow = widget.isFullScreen
                    ? (outerNow > _collapseScroll.value
                        ? outerNow
                        : _collapseScroll.value)
                    : _collapseScroll.value;
                final shrinkNow = scrollNow.clamp(0.0, _collapseDistance);
                return HiemalBelowBarFade(
                    top: _bannerHeight + topExtraNow - shrinkNow + tabsHeight,
                    height: HiemalFadeStrip.profileTail);
              },
            ),
        ],
      ),
    );
  }

  String _headerMeta(UserProf? prof) {
    final joined = DateTime.tryParse(prof?.joinedAt ?? '');
    return [
      if (prof?.id != null) 'USR ${prof!.id}',
      if (joined != null)
        MaterialLocalizations.of(context).formatShortDate(joined),
    ].join(' · ');
  }

  // The single name/morph title: one Text whose size is driven by the
  // collapse distance, so the name is never duplicated at any offset.
  // Opacities are sequenced so the expanded cluster (large avatar + name
  // + meta) is fully gone by 40% collapse and the mini avatar + name fade
  // in only after 50% — never both visible.
  // Geometry is locked, not just sequenced: the mini row is always
  // [32dp avatar, fixed 12dp gap, name], so the name's x never moves left
  // of avatar-right + 12 at any offset. The avatar+gap slot enters the
  // row only once the mini phase starts, while the name's opacity is
  // still 0, so the slot's appearance never translates a visible name
  // across the avatar — the name fades/scales in place at its final x.
  // The expanded avatar sits in the Stack above the name (never under
  // it), its bottom 2dp clear of the name's top.
  Widget _headerTitle(double scroll) {
    final palette = HiemalPalette.of(context);
    final prof = userProfSync;
    final name = prof?.name ?? _username;
    final meta = _headerMeta(prof);
    final morphT = (scroll / _collapseDistance).clamp(0.0, 1.0);
    final expandedFade =
        1 - (scroll / (_collapseDistance * 0.4)).clamp(0.0, 1.0);
    final miniT =
        ((scroll - _collapseDistance * 0.5) / (_collapseDistance * 0.5))
            .clamp(0.0, 1.0);
    final seqFade = scroll < _collapseDistance * 0.5 ? expandedFade : miniT;
    final reduce = HiemalMotion.reduceMotion(context);
    final pic = prof?.picture;
    // CachedNetworkImage widget (not a DecorationImage provider): the
    // provider form decoded at full resolution, had no placeholder or
    // error fallback, and silently showed a blank circle on any load
    // failure. Initials are the fallback when there is truly no picture.
    Widget avatarCircle(double size, Key key) {
      final initial = name.isEmpty
          ? '?'
          : String.fromCharCode(name.runes.first).toUpperCase();
      final fallback = Center(
          child: Text(initial,
              style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: size * 0.42,
                  fontWeight: FontWeight.w700,
                  color: palette.glacier)));
      return Container(
        key: key,
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: palette.snowbank,
        ),
        foregroundDecoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: palette.ice, width: 1.5),
        ),
        child: (pic == null || pic.isEmpty)
            ? fallback
            : ClipOval(
                child: CachedNetworkImage(
                  imageUrl: pic,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  memCacheWidth: 160,
                  placeholder: (_, __) => fallback,
                  errorWidget: (_, __, ___) => fallback,
                ),
              ),
      );
    }

    final miniAvatar =
        avatarCircle(32, const ValueKey('userpop-collapsed-avatar'));
    final expandedAvatar =
        avatarCircle(40, const ValueKey('userpop-expanded-avatar'));
    return TweenAnimationBuilder<double>(
      tween: _headerTextTween,
      duration: reduce ? Duration.zero : const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (context, entryT, child) {
        final t = entryT.clamp(0.0, 1.0);
        Widget content = Transform.translate(
          offset: Offset(0, reduce ? 0 : 16 * (1 - t)),
          child: Transform.scale(
            scale: reduce ? 1 : 0.98 + 0.02 * t,
            child: child,
          ),
        );
        if (!reduce && t < 0.999) {
          content = ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: 4 * (1 - t),
              sigmaY: 4 * (1 - t),
            ),
            child: content,
          );
        }
        return Opacity(opacity: t, child: content);
      },
      // Stack (not a Column child) so the expanded avatar paints above the
      // name without growing the title box — the flexible-space title has
      // only ~84dp above the tabs before it overflows.
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                // Locked slot: full 32dp avatar + fixed 12dp gap, present
                // only in the mini phase (name still invisible at entry).
                if (miniT > 0) ...[
                  Opacity(opacity: miniT, child: miniAvatar),
                  const SizedBox(width: 12),
                ],
                Flexible(
                  child: Opacity(
                    opacity: seqFade,
                    child: Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 24 - 8 * morphT,
                          height: 1.1,
                          fontWeight: FontWeight.w700,
                          color: palette.glacier,
                        )),
                  ),
                ),
              ]),
              SizedBox(height: 4 * expandedFade),
              SizedBox(
                height: 20 * expandedFade,
                child: Opacity(
                  opacity: expandedFade,
                  child: Text(meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: palette.flurry,
                      )),
                ),
              ),
            ],
          ),
          // Expanded avatar above the name: the sheet's one visible avatar
          // while expanded (the banner behind stays a dimmed backdrop).
          // Static: the old breathing pulse scheduled a frame forever.
          if (expandedFade > 0)
            Positioned(
              top: -48,
              left: 0,
              child: IgnorePointer(
                child: Opacity(
                  opacity: expandedFade,
                  child: RepaintBoundary(child: expandedAvatar),
                ),
              ),
            ),
        ],
      ),
    );
  }

  PreferredSizeWidget _headerWidget() {
    if (_shell) {
      return ProfileTabs(
        sections: _profileHeaders,
        current: _pageListner,
        onPick: (page) => HiemalMotion.reduceMotion(context)
            ? _pageController.jumpToPage(page)
            : _pageController.animateToPage(page,
                duration: HiemalMotion.large, curve: HiemalMotion.emphasized),
      );
    }
    return profileHeaderWidget(
      pageController: _pageController,
      pageListner: _pageListner,
      profileHeaders: _profileHeaders,
      solidBar: _solidTopBar,
    );
  }

  Widget _body(ScrollController scrollController) {
    if (_profileFailed) {
      return FutureError(onRetry: () {
        if (mounted) {
          setState(() {
            _startProfileFuture();
          });
        }
      });
    }
    if (_username.isEmpty) return loadingBelowText();
    return PageView.builder(
      onPageChanged: (value) {
        _pageListner.update(value);
        _collapseScroll.value = 0;
      },
      controller: _pageController,
      itemCount: _profileHeaders.length,
      // identityInHeader: _headerTitle is the single identity, so the
      // stats tab must not render its ProfileIdentity card again.
      itemBuilder: (context, index) => _profileHeaders[index]
          .widget(_username, isSelf, scrollController, true),
    );
  }

  Widget _buildHeader(double scroll, double bannerHeight, double totalHeight) {
    return StateFullFutureWidget<UserProf?>(
      done: (snapshot) {
        final userProf = snapshot.data;
        return StateFullFutureWidget<String?>(
          refKey: _bgImageRefKey,
          future: () => _getProfileImageUrlFuture(userProf?.id),
          loadingChild: _buildHeaderWithImage(
              userProf, null, scroll, bannerHeight, totalHeight),
          done: (snapshot) => _buildHeaderWithImage(
              userProf, snapshot.data, scroll, bannerHeight, totalHeight),
        );
      },
      loadingChild:
          _headerBackground(bannerHeight, totalHeight, _buildHeaderShimmer()),
      future: () => _userProfFuture,
    );
  }

  // Flexible-space background: banner region at the top, transparent over
  // the pinned tab strip below it.
  Widget _headerBackground(
      double bannerHeight, double totalHeight, Widget child) {
    return conditional(
      on: !_isFullScreen,
      parent: (child) => ClipRRect(
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(32.0),
          topRight: Radius.circular(32.0),
        ),
        child: child,
      ),
      child: SizedBox(
        height: totalHeight,
        width: double.infinity,
        child: Stack(children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: bannerHeight,
            child: child,
          ),
        ]),
      ),
    );
  }

  // Same tween instance every build, so a header rebuild (bg future
  // landing) never restarts the one-shot text entrance.
  static final Tween<double> _headerTextTween = Tween<double>(begin: 0, end: 1);
  static final Tween<double> _bannerArtTween = Tween<double>(begin: 0, end: 1);

  Widget _buildHeaderWithImage(UserProf? userProf, String? imageData,
      double scroll, double bannerHeight, double totalHeight) {
    final palette = HiemalPalette.of(context);
    // UserProf has no large-picture field: banner is the MAL picture,
    // falling back to the uploaded background when there is no picture.
    // Name/meta live in the morphing title (see _headerTitle); this
    // background only carries the banner and the top pills, both fading
    // out over the first 72px of scroll (pills by 56px).
    final pic = userProf?.picture;
    final bannerUrl = (pic != null && pic.isNotEmpty) ? pic : imageData;
    final reduce = HiemalMotion.reduceMotion(context);
    final bannerOpacity = (1 - _collapseT(scroll)) * .55;
    final pillOpacity = (1 - (scroll / _pillFadeDistance).clamp(0.0, 1.0));
    return _headerBackground(
      bannerHeight,
      totalHeight,
      Stack(
        children: [
          Positioned.fill(child: ColoredBox(color: palette.frost)),
          if (bannerUrl != null && bannerUrl.isNotEmpty)
            Positioned.fill(
              child: Opacity(
                opacity: bannerOpacity,
                child: TweenAnimationBuilder<double>(
                  tween: _bannerArtTween,
                  duration: reduce
                      ? Duration.zero
                      : const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (context, t, child) {
                    if (reduce || t >= 0.999) return child!;
                    return Opacity(
                      opacity: t.clamp(0.0, 1.0),
                      child: Transform.scale(
                        scale: 1.05 - 0.05 * t,
                        child: ImageFiltered(
                          imageFilter: ui.ImageFilter.blur(
                            sigmaX: 8 * (1 - t),
                            sigmaY: 8 * (1 - t),
                          ),
                          child: child,
                        ),
                      ),
                    );
                  },
                  child: CachedNetworkImage(
                    imageUrl: bannerUrl,
                    fit: BoxFit.cover,
                    memCacheWidth: 800,
                    placeholder: (context, url) => SB.z,
                    errorWidget: (context, url, error) => SB.z,
                  ),
                ),
              ),
            ),
          // Left wash: softens the artwork's left edge behind the avatar
          // without hiding it - a narrow falloff, gone by ~30% width.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: const [0, .06, .15, .3],
                  colors: [
                    palette.frost.withValues(alpha: .85),
                    palette.frost.withValues(alpha: .4),
                    palette.frost.withValues(alpha: .12),
                    palette.frost.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          // Dimmed backdrop fading to frost (the one allowed gradient).
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    palette.frost.withValues(alpha: .35),
                    palette.frost.withValues(alpha: .6),
                    palette.frost,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Opacity(
              opacity: pillOpacity,
              child: IgnorePointer(
                ignoring: pillOpacity <= 0.01,
                child: _dragPill(imageData, userProf),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderShimmer() {
    return Column(
      children: [
        SB.h80,
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: ShimmerColor(Row(
              children: [
                Container(
                  height: 35,
                  width: 35,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle, color: Colors.white),
                ),
                SB.w20,
                Text(S.current.Loading_Profile),
              ],
            ))),
        SB.h10,
        Divider(
          thickness: 1.0,
          color: Theme.of(context).cardColor,
        ),
      ],
    );
  }

  // 36dp visual pill inside a 2dp vertical padding wrapper, so the tap
  // target stays >=40dp while the rendered pill stays 36dp tall.
  Widget _headerPill({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    bool compact = false,
  }) {
    final palette = HiemalPalette.of(context);
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          // Small local glass: only the pill blurs the banner behind it,
          // never a full-screen layer.
          child: ClipRRect(
            borderRadius: HiemalShape.pill,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: Container(
                key: key,
                height: compact ? 28 : 36,
                padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
                decoration: BoxDecoration(
                  color: palette.drift.withValues(alpha: .78),
                  border: Border.all(color: palette.rime),
                  borderRadius: HiemalShape.pill,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: compact ? 13 : 16, color: palette.glacier),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: compact ? 11.5 : 13,
                            fontWeight: FontWeight.w500,
                            color: palette.glacier,
                          )),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _profileBgEditWidget(String? data) {
    if (user.status != AuthStatus.AUTHENTICATED) return SB.z;
    return StreamBuilder<bool>(
        initialData: _imageListener.initialData,
        stream: _imageListener.stream,
        builder: (context, sp) {
          final ongoingOperation = sp.data ?? false;
          if (ongoingOperation)
            return SizedBox(
              height: 36,
              width: 36,
              child: loadingCenterColored,
            );
          return _headerPill(
            key: const ValueKey('userpop-setbg-pill'),
            icon: data == null ? Icons.edit : Icons.close,
            label: data == null
                ? S.current.Set_Profile_BG
                : S.current.Remove_Profile_BG,
            compact: true,
            onPressed: () {
              _imageListener.update(true);
              if (data == null)
                _onSetBG();
              else {
                _removeBG();
              }
            },
          );
        });
  }

  Widget _dragPill(String? data, UserProf? prof) {
    final isTablet = ResponsiveHelper.isTabletOrLarger(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Below the status inset only when the surface reaches the screen
        // top; a partial sheet pays no inset here, matching the header
        // geometry, so the pills clear the expanded avatar (see topExtra).
        SizedBox(
            height: ((widget.isFullScreen || _isFullScreen)
                    ? MediaQuery.viewPaddingOf(context).top
                    : 0.0) +
                6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            // On the wide layout the settings entry lives in the rail, so
            // the remaining pill sits as a compact glass pill in the
            // centre instead of stretching across the whole banner.
            mainAxisAlignment: isTablet
                ? MainAxisAlignment.center
                : MainAxisAlignment.spaceBetween,
            children: [
              if (!isTablet)
                Flexible(
                  child: _headerPill(
                    key: const ValueKey('userpop-settings-pill'),
                    icon: Icons.settings,
                    label: S.current.Settings,
                    onPressed: () {
                      gotoPage(
                          context: context,
                          newPage: SettingsPage(
                            onUiChange: () {
                              if (widget.onUiChange != null)
                                widget.onUiChange!();
                            },
                          ));
                    },
                  ),
                ),
              if (!_isFullScreen && !isTablet)
                Flexible(
                  child: Center(
                    child: Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(
                        color: HiemalPalette.of(context).flurry,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                )
              else ...[
                if (isSelf) Flexible(child: _profileBgEditWidget(data)),
                if (!isSelf && prof != null && prof.id != null)
                  Flexible(child: _reportUserWidget(prof))
              ],
              if (isSelf && user.hasBothAccounts && user.showAccountSwitch)
                Flexible(
                  child: _headerPill(
                    key: const ValueKey('userpop-switch-pill'),
                    icon: Icons.swap_horiz_rounded,
                    label: 'Switch',
                    onPressed: _switchAccount,
                  ),
                ),
              if (widget.showCloseBtn)
                // 40dp box (not IconButton's 48dp): keeps the pills row at
                // pill height so the banner can sit tighter under it.
                SizedBox(
                  width: 40,
                  height: 40,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.close,
                      weight: 25.0,
                    ),
                    onPressed: () {
                      Navigator.of(context).pop();
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _switchAccount() async {
    await switchProfile(context, otherAccount());
  }

  void _removeBG() async {
    if (!(await showConfirmationDialog(
        context: context, alertTitle: S.current.Remove_the_Bg))) {
      _imageListener.update(false);
      return;
    }
    if (await _onRemoveBg()) {
      _bgImageRefKey = MalAuth.codeChallenge(10);
      showToast(S.current.Profile_bg_removed);
    } else {
      showToast(S.current.Error_removing_image);
    }
    if (mounted) setState(() {});
    _imageListener.update(false);
  }

  void _onSetBG() {
    setNewBg(
      (path) async {
        if (await _uploadFile(path)) {
          _bgImageRefKey = MalAuth.codeChallenge(10);
          showToast(S.current.Profile_bg_set);
        } else {
          showToast(S.current.Error_uploading_image);
        }
        if (mounted) setState(() {});
        _imageListener.update(false);
      },
      limitInBytes: 1024 * 1024 * 2.0,
      onError: () => _imageListener.update(false),
    );
  }

  Future<bool> _onRemoveBg() async {
    try {
      final userProf = await UserProfService.i.userProf;
      if (userProf == null) return false;
      final id = userProf.id;
      if (id == null) return false;
      await UserProfService.i.removeImage(id);
      return true;
    } catch (e) {
      logHiemal(e);
    }

    return false;
  }

  Future<bool> _uploadFile(String path) async {
    try {
      final userProf = await UserProfService.i.userProf;
      if (userProf == null) return false;
      final id = userProf.id;
      final name = userProf.name;
      if (id == null || name == null) return false;
      final bgFile = File(path);
      var uri = Uri.file(path);
      final map = {'jpeg': 'jpg', 'jpg': 'jpg', 'png': 'png', 'gif': 'gif'};
      final extension =
          map[uri.pathSegments.last.split(".").last.toLowerCase()];
      if (extension == null) {
        showToast(S.current.Invalid_extension);
        return false;
      }
      final bytes = await bgFile.readAsBytes();
      await UserProfService.i.saveImage(id, bytes, extension);
      return true;
    } catch (e) {
      logHiemal(e);
    }

    return false;
  }

  Widget _reportUserWidget(UserProf prof) {
    return _headerPill(
      key: const ValueKey('userpop-report-pill'),
      icon: Icons.report,
      label: S.current.Report_User,
      onPressed: () => _reportUser(prof),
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
      queryParams: {'id': prof.id},
    );
  }
}
