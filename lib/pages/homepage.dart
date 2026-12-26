import 'dart:ui' show ImageFilter;

import 'package:hiemal/util/year_recap.dart';
import 'package:hiemal/widgets/shell/year_in_ice.dart';
import 'package:hiemal/widgets/common/app_refresh_indicator.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/home/newswidget.dart';
import 'package:hiemal/pages/search/all_genre_widget.dart';
import 'package:hiemal/pages/search/allrankingwidget.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/hompagepref.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/homepageutils.dart';
import 'package:hiemal/util/responsive_helper.dart';
import 'package:hiemal/widgets/forum/forumtopicwidget.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/section_header.dart';
import 'package:hiemal/widgets/hiemal/skeleton.dart';
import 'package:hiemal/widgets/homeappbar.dart';
import 'package:hiemal/widgets/shell/home_hero.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    Key? key,
  }) : super(key: key);

  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // Chips strip content height: 6 top pad + 40 row + 6 bottom pad.
  static const double _chipsHeight = 52;
  static const double _bottomHeight =
      _chipsHeight + HiemalFadeStrip.defaultTail;

  bool hasOpened = false;
  double height = 50;
  ScrollController scrollController = new ScrollController();
  ScrollController bodyHeaderController = new ScrollController();
  bool transition = false;
  var topHeaders = <String, dynamic>{};
  late String refKey;

  @override
  void initState() {
    super.initState();
    setRefKey();
    hasOpened = false;
    startOpeningAnimation();
    checkIfMalUnderMaintenance();

    Future.delayed(Duration.zero).then((value) {
      initLangs();
      if (mounted) user.addListener(_userListener);
    });
  }

  void _userListener() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    user.removeListener(_userListener);
    scrollController.dispose();
    bodyHeaderController.dispose();
    super.dispose();
  }

  void setRefKey() {
    refKey = MalAuth.codeChallenge(12);
  }

  void checkIfMalUnderMaintenance() async {
    final isUnderMaintenance = await MalApi.isUnderMaintenance();
    if (isUnderMaintenance) {
      showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
                title: Text(S.current.Mal_Under_Maintenance),
                content: Text(S.current.Mal_Under_Maintenance_Desc),
                actions: [
                  CupertinoDialogAction(
                    child: Text(S.current.Ok),
                    onPressed: () {
                      Navigator.pop(context);
                    },
                  )
                ],
              ));
    }
  }

  startOpeningAnimation() async {
    Future.delayed(Duration.zero).then((value) {
      if (mounted) {
        setState(() {
          hasOpened = true;
          height = 0;
        });
      }
    });
  }

  initLangs() {
    topHeaders = {
      S.of(context).Categories: AllRankingWidget(
        category: 'anime',
        fullScreen: true,
      ),
      S.of(context).Genres: _showGenresModal,
      S.of(context).top_anime: GeneralSearchScreen(
        searchQuery: "#all",
        autoFocus: false,
        showBackButton: true,
      ),
      S.of(context).top_mange: GeneralSearchScreen(
        searchQuery: "#all@manga",
        autoFocus: false,
        showBackButton: true,
      ),
      S.of(context).top_airing: GeneralSearchScreen(
        searchQuery: "#airing",
        autoFocus: false,
        showBackButton: true,
      ),
      S.of(context).popular_anime: GeneralSearchScreen(
        searchQuery: "#bypopularity",
        autoFocus: false,
        showBackButton: true,
      ),
      S.of(context).popular_manga: GeneralSearchScreen(
        searchQuery: "#bypopularity@manga",
        autoFocus: false,
        showBackButton: true,
      )
    };
  }

  // Modal, not the persistent ScaffoldState.showBottomSheet: a persistent
  // sheet stays tappable-through (bottom nav still switches tabs under it)
  // and its close button's Navigator.pop popped the home route instead.
  _showGenresModal() => showModalBottomSheet<void>(
      context: context,
      builder: (_) => Material(
            child: SizedBox(
              height: 260.0,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(S.of(context).Genres),
                        IconButton(
                          icon: Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                        )
                      ],
                    ),
                  ),
                  AllGenreWidget(
                    category: 'anime',
                  ),
                ],
              ),
            ),
          ));

  @override
  Widget build(BuildContext context) {
    // Use isExpandedOrLarger for consistency with homescreen navigation
    final isTablet = ResponsiveHelper.isExpandedOrLarger(context);

    return Padding(
      padding: EdgeInsets.only(left: 0, right: 0, top: 0),
      child: AnimatedOpacity(
        opacity: hasOpened ? 1 : 0,
        duration: Duration(milliseconds: 500),
        child: DefaultTabController(
          length: topHeaders.length,
          // One viewport (discovery pattern): the pinned bar's bottom
          // gradient lives in the SliverAppBar itself and fades over
          // content scrolling under it here, so no Stack overlay
          // positioned by computed tops can lag/slit during a fling.
          child: SnowflakeRefreshIndicator(
            edgeOffset: kToolbarHeight + _bottomHeight,
            onRefresh: () async {
              setRefKey();
              if (mounted) setState(() {});
            },
            child: CustomScrollView(
              controller: scrollController,
              slivers: [
                if (ShellScope.of(context)) ...[
                  const SliverToBoxAdapter(child: HomeHero()),
                  if (YearRecap.yearFor(DateTime.now()) case final year?)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                        child: YearDoor(year: year),
                      ),
                    ),
                  SliverToBoxAdapter(child: _chipsRow()),
                ] else
                  _buildAppBar(isTablet),
                ...newSlivers(isTablet),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> newSlivers(bool isTablet) {
    if (isTablet && !ShellScope.of(context)) {
      return [
        SliverPadding(
          padding: ResponsiveHelper.getContentPadding(context),
          sliver: contentSliverBuilder(),
        ),
        SliverToBoxAdapter(child: SB.h80)
      ];
    }
    return [contentSliverBuilder(), SliverToBoxAdapter(child: SB.h80)];
  }

  Widget _buildAppBar(bool isTablet) {
    // Solid part of the pinned bar: top inset + toolbar + chips strip.
    // The fade tail below it (_bottomHeight - _chipsHeight) is painted by
    // the bottom strip's gradient over sharp content scrolling under it.
    final toolbar = isTablet ? 0.0 : kToolbarHeight;
    final solidHeight =
        MediaQuery.paddingOf(context).top + toolbar + _chipsHeight;
    return SliverLayoutBuilder(
      builder: (p0, c) => SliverAppBar(
        automaticallyImplyLeading: false,
        // Static pinned (no floating): pinned+floating+bottom collapses
        // the toolbar to 0 while scrolling, which moved the bar's bottom
        // edge mid-content.
        pinned: true,
        // No collapse range: expanded == pinned extent, so the bar never
        // shrinks and the flexible-space background has one exact size.
        expandedHeight: toolbar + _bottomHeight,
        title: isTablet
            ? SB.z
            : Padding(
                padding: EdgeInsets.only(bottom: 5.0),
                child: AppBarHome(
                  onUiChange: () {
                    if (mounted) setState(() {});
                  },
                ),
              ),
        actions: <Widget>[SB.z],
        titleSpacing: 0.0,
        // Transparent bar background: the frost backdrop below owns the
        // solid top block edge-to-edge (status inset through logo/icons
        // and the chips strip), ending exactly where the bottom strip's
        // gradient tail begins fading over scrolling content in this
        // same viewport (discovery pattern), so no overlay is needed.
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        flexibleSpace: FlexibleSpaceBar(
          // Pin, not the default parallax: with maxExtent == minExtent
          // parallax divides by (max - min) == 0 and offsets the
          // background by NaN, smearing/dropping the band while content
          // scrolls under a transparent toolbar. No stretch modes, so
          // overscroll never stretches the background either. The
          // ClipRect bounds the glass to the bar; the Align+SizedBox
          // gives it exactly the solid bar height (inset+toolbar+chips),
          // top-aligned, with the fade tail left to the bottom strip.
          collapseMode: CollapseMode.pin,
          stretchModes: const <StretchMode>[],
          background: ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: double.infinity,
                height: solidHeight,
                // Solid frost band: a live BackdropFilter over the scrolling
                // rails re-blurred every frame and made the page unusable.
                // The .62-alpha gradient tail below sells the frosted edge
                // at zero per-frame cost.
                child: ColoredBox(
                    color:
                        HiemalPalette.of(context).frost.withValues(alpha: .92)),
              ),
            ),
          ),
        ),
        toolbarHeight: toolbar,
        // A primary app bar includes the top safe inset in its pinned height.
        primary: true,
        bottom: _buildTopHeader(c.scrollOffset > 0, isTablet),
      ),
    );
  }

  PreferredSize _buildTopHeader(bool scrolled, bool isTablet) {
    return PreferredSize(
      preferredSize: Size(double.infinity, _bottomHeight),
      child: HiemalFadeStrip.pinnedBar(
        // Pinned bar: frost solid full-width behind the chips (no L/R
        // edge fade ghosting the first/last chip); the vertical tail
        // below the chips fades over content in this same viewport.
        child: Container(
          padding: EdgeInsets.only(
            bottom: 6.0,
            top: 6.0,
            left: isTablet ? ResponsiveHelper.getHorizontalPadding(context) : 0,
            right:
                isTablet ? ResponsiveHelper.getHorizontalPadding(context) : 0,
          ),
          child: SizedBox(
            height: 40,
            child: Center(
              child: ListView(
                shrinkWrap: true,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                    horizontal: HiemalShape.padScreen - 4),
                children: _chips(scrolled),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _chips(bool scrolled) => topHeaders.keys
                    .map((key) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: _TopHeaderChip(
                            label: key,
                            active: scrolled,
                            onTap: () {
                              var value = topHeaders[key]!;
                              if (value is Widget) {
                                gotoPage(context: context, newPage: value);
                              } else if (value is Function) {
                                value();
                              }
                            },
                          ),
                        ))
      .toList();

  Widget _chipsRow() => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: _chips(false),
          ),
        ),
      );

  Widget contentSliverBuilder() {
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (_, index) => ContentHomeWidget(
          refKey: refKey,
          apiPref: user.pref.hpApiPrefList.elementAt(index),
        ),
        childCount: user.pref.hpApiPrefList.length,
      ),
    );
  }
}

class ContentHomeWidget extends StatefulWidget {
  final HomePageApiPref apiPref;
  final String refKey;
  ContentHomeWidget({required this.apiPref, required this.refKey});
  @override
  _ContentHomeWidgetState createState() => _ContentHomeWidgetState();
}

class _ContentHomeWidgetState extends State<ContentHomeWidget>
    with AutomaticKeepAliveClientMixin {
  dynamic content;
  bool _failed = false;
  late HomePageApiPref apiPref;

  @override
  void initState() {
    super.initState();
    apiPref = widget.apiPref;
    getData();
  }

  @override
  void didUpdateWidget(covariant ContentHomeWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final forceUpdate = !oldWidget.refKey.equals(widget.refKey);
    if (widget.apiPref != apiPref && mounted) {
      // A different section is a true first load; the old row no longer applies.
      setState(() {
        content = null;
        _failed = false;
        apiPref = widget.apiPref;
      });
      getData();
    } else if (forceUpdate && mounted) {
      // Refresh keeps the row on screen until the new data arrives.
      apiPref = widget.apiPref;
      getData(true);
    }
  }

  void getData([bool forceUpdate = false]) async {
    try {
      final result = await HomePageUtils().getFuture(apiPref, forceUpdate);
      if (!mounted) return;
      if (_hasNoData(result)) {
        // A failed refresh keeps whatever is already on screen.
        if (content == null) setState(() => _failed = true);
      } else {
        setState(() {
          content = result;
          _failed = false;
        });
      }
    } catch (e) {
      logHiemal(e);
      if (mounted && content == null) setState(() => _failed = true);
    }
  }

  /// A failed request comes back as null or as a result without any data.
  bool _hasNoData(dynamic result) {
    if (result == null) return true;
    try {
      return result.data == null;
    } catch (_) {
      return false;
    }
  }

  void _retry() {
    setState(() {
      _failed = false;
      content = null;
    });
    getData(true);
  }

  Widget get _failedWidget {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(S.current.Error_Loading_Content, textAlign: TextAlign.center),
          TextButton(onPressed: _retry, child: Text(S.current.refresh)),
        ],
      ),
    );
  }

  @override
  // ignore: must_call_super
  Widget build(BuildContext context) {
    if (!apiPref.value.authOnly || user.status == AuthStatus.AUTHENTICATED) {
      return HiemalLoadSwap(
        loading: !_failed && content == null,
        skeleton: _loadingWidget,
        child: _failed ? _failedWidget : _doneWidget,
      );
    } else
      return SB.z;
  }

  Widget get _doneWidget {
    switch (apiPref.contentType) {
      case HomePageType.top_manga:
        return _columnWidget;
      case HomePageType.forum:
        return _forumTopics;
      case HomePageType.user_list:
        return _columnWidget;
      case HomePageType.news:
        // Loaded-but-wrong-type is a terminal state, not loading: showing
        // the skeleton here wedged it on screen (and its ticker) forever.
        return content is FeaturedResult ? _buildNewsWidget : SB.z;
      default:
    }
    return _columnWidget;
  }

  Widget get _forumTopics {
    return Column(
      children: [
        const SizedBox(height: 16),
        HomePageTitleWidget(content, apiPref),
        // _doneWidget only runs after load, so null data here is a loaded
        // empty result — render nothing instead of a forever skeleton.
        if (content?.data == null)
          const SizedBox.shrink()
        else
          ForumTopicsList(
            topics: content?.data,
            shimmerItemCount: 3,
            padding: EdgeInsets.zero,
            showMax: 6,
          )
      ],
    );
  }

  Widget get _buildNewsWidget {
    return Column(
      children: [
        const SizedBox(height: 16),
        HomePageTitleWidget(content, apiPref),
        // Loaded empty is terminal: an empty placeholder, never skeleton.
        if (content?.data == null || content.data.isEmpty)
          const SizedBox.shrink()
        else
          HomePageNewsWidget(content?.data)
      ],
    );
  }

  /// 320x196 cards like [HomePageNewsWidget]: outlined card, 116x172 thumb,
  /// title, summary and tag lines beside it.
  Widget get _newsSkeleton {
    final palette = HiemalPalette.of(context);
    return HiemalSkeletonShimmer(
      SizedBox(
        height: 196,
        child: ListView.separated(
          padding:
              const EdgeInsets.symmetric(horizontal: HiemalShape.padScreen),
          separatorBuilder: (_, __) => const SizedBox(width: 14),
          itemCount: 6,
          scrollDirection: Axis.horizontal,
          itemBuilder: (context, index) => Container(
            width: 320,
            decoration: BoxDecoration(
              borderRadius: HiemalShape.card,
              border: Border.all(color: palette.rime),
            ),
            child: const Row(
              children: [
                Padding(
                  padding: EdgeInsets.all(12),
                  child: HiemalSkeletonPoster(width: 116, height: 172),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(0, 12, 12, 12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        HiemalSkeletonLine(height: 14),
                        SizedBox(height: 10),
                        HiemalSkeletonLine(height: 10),
                        SizedBox(height: 6),
                        HiemalSkeletonLine(width: 110, height: 10),
                        SizedBox(height: 10),
                        HiemalSkeletonLine(width: 70, height: 10),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget get _columnWidget {
    String category =
        apiPref.contentType == HomePageType.top_manga ? 'manga' : 'anime';
    if (apiPref.value.userCategory != null) {
      category = apiPref.value.userCategory!;
    }
    final tile = tileMap.tryAt(user.pref.homePageTileSize)!;
    var height = tile.containerHeight;

    return Column(children: [
      const SizedBox(height: 16),
      HomePageTitleWidget(content, apiPref),
      (content?.data != null && content.data.isNotEmpty)
          ? horizontalList(
              category: category,
              items: content.data,
            )
          : HiemalSkeletonRail(
              height: height,
              posterWidth: tile.contentWidth,
              posterHeight: tile.contentHeight,
              itemWidth: height / 1.4,
            ),
    ]);
  }

  Widget get _loadingWidget {
    switch (apiPref.contentType) {
      case HomePageType.forum:
        return _forumTopics;
      case HomePageType.news:
        return _buildNewsWidget;
      default:
    }
    return _columnWidget;
  }

  @override
  bool get wantKeepAlive => true;
}

class HomePageTitleWidget extends StatelessWidget {
  final content;
  final HomePageApiPref apiPref;
  const HomePageTitleWidget(this.content, this.apiPref, {Key? key})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    String _title = apiPref.value.title;
    _title = HomePageUtils().titleBuilder(apiPref, context, true);
    final hasData = content?.data != null && content.data.isNotEmpty;
    return SectionHeaderReveal(
      child: HiemalSectionHeader(
        title: _title,
        onTap: hasData
            ? () => gotoPage(
                context: context,
                newPage: HomePageUtils().viewAllBuilder(apiPref))
            : null,
      ),
    );
  }
}

/// Category pill. Outline at rest, raised once the header is pinned — the only
/// state this strip has ever had.
class _TopHeaderChip extends StatelessWidget {
  const _TopHeaderChip({
    required this.label,
    required this.active,
    this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return HiemalHover(
      enabled: onTap != null,
      child: HiemalPressable(
        borderRadius: HiemalShape.pill,
        onTap: onTap,
        child: AnimatedContainer(
          height: 40,
          duration: HiemalMotion.micro,
          curve: HiemalMotion.air,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: active ? palette.snowbank : palette.drift,
            borderRadius: HiemalShape.pill,
            border: Border.all(
              color: active ? palette.ice : palette.rimeStrong,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Geist',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: active ? palette.glacier : palette.flurry,
            ),
          ),
        ),
      ),
    );
  }
}

/// Reveals a section header once, the first time it enters the viewport:
/// fade + 12dp rise over 280ms on [HiemalMotion.enter]; reduced motion
/// fades only. Listens to the enclosing scroll position and drops the
/// listener after triggering, so scrolling back never replays it and
/// only this header rebuilds while it animates.
class SectionHeaderReveal extends StatefulWidget {
  const SectionHeaderReveal({super.key, required this.child});

  final Widget child;

  @override
  State<SectionHeaderReveal> createState() => _SectionHeaderRevealState();
}

class _SectionHeaderRevealState extends State<SectionHeaderReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  ScrollableState? _scrollable;
  ScrollPosition? _position;
  bool _triggered = false;
  bool _checkScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _attach();
    _scheduleCheck();
  }

  void _attach() {
    _scrollable = Scrollable.maybeOf(context);
    final position = _scrollable?.position;
    if (identical(position, _position)) return;
    _position?.removeListener(_scheduleCheck);
    _position = position;
    if (!_triggered) _position?.addListener(_scheduleCheck);
  }

  void _scheduleCheck() {
    if (_triggered || _checkScheduled || !mounted) return;
    _checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      if (mounted && !_triggered && _isVisible()) _trigger();
    });
  }

  bool _isVisible() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final scrollableBox = _scrollable?.context.findRenderObject() as RenderBox?;
    final viewport = (scrollableBox != null && scrollableBox.hasSize)
        ? scrollableBox.localToGlobal(Offset.zero) & scrollableBox.size
        : Offset.zero & MediaQuery.sizeOf(context);
    return rect.overlaps(viewport);
  }

  void _trigger() {
    _triggered = true;
    _position?.removeListener(_scheduleCheck);
    _position = null;
    _controller.forward();
  }

  @override
  void dispose() {
    _position?.removeListener(_scheduleCheck);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rise = HiemalMotion.reduceMotion(context) ? 0.0 : 12.0;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = HiemalMotion.enter.transform(_controller.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, rise * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }
}

/// Pull-to-refresh with a snowflake instead of the stock spinner. While
/// pulling, rotation and fill track the drag displacement; once armed it
/// pulses, and while refreshing it spins. Sits [edgeOffset] below the top
/// edge — under the pinned app bar and its chips.
class SnowflakeRefreshIndicator extends StatefulWidget {
  const SnowflakeRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.edgeOffset = kToolbarHeight + 53,
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final double edgeOffset;

  @override
  State<SnowflakeRefreshIndicator> createState() =>
      _SnowflakeRefreshIndicatorState();
}

class _SnowflakeRefreshIndicatorState extends State<SnowflakeRefreshIndicator>
    with TickerProviderStateMixin {
  final ValueNotifier<RefreshIndicatorStatus?> _status = ValueNotifier(null);
  final ValueNotifier<double> _pull = ValueNotifier(0);
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _tracking = false;
  double _dragOffset = 0;

  void _onStatus(RefreshIndicatorStatus? status) {
    _status.value = status;
    switch (status) {
      case RefreshIndicatorStatus.armed:
        if (!HiemalMotion.reduceMotionGlobal) _anim.repeat();
      case RefreshIndicatorStatus.snap:
      case RefreshIndicatorStatus.refresh:
        _pull.value = 1;
        if (!HiemalMotion.reduceMotionGlobal && !_anim.isAnimating) {
          _anim.repeat();
        }
      case RefreshIndicatorStatus.drag:
        break;
      case RefreshIndicatorStatus.done:
      case RefreshIndicatorStatus.canceled:
      case null:
        _anim
          ..stop()
          ..value = 0;
        _pull.value = 0;
    }
  }

  void _updatePull(double viewportDimension) {
    if (viewportDimension > 0) {
      _pull.value = (_dragOffset / (viewportDimension * 0.25)).clamp(0.0, 1.0);
    }
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final metrics = notification.metrics;
    final atTop = (metrics.axisDirection == AxisDirection.down ||
            metrics.axisDirection == AxisDirection.up) &&
        metrics.extentBefore == 0;
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null &&
        atTop) {
      _tracking = true;
      _dragOffset = 0;
    } else if (_tracking &&
        notification is ScrollUpdateNotification &&
        notification.dragDetails != null) {
      if (metrics.axisDirection == AxisDirection.down) {
        _dragOffset -= notification.scrollDelta!;
      } else if (metrics.axisDirection == AxisDirection.up) {
        _dragOffset += notification.scrollDelta!;
      }
      _updatePull(metrics.viewportDimension);
    } else if (_tracking && notification is OverscrollNotification) {
      if (metrics.axisDirection == AxisDirection.down) {
        _dragOffset -= notification.overscroll;
      } else if (metrics.axisDirection == AxisDirection.up) {
        _dragOffset += notification.overscroll;
      }
      _updatePull(metrics.viewportDimension);
    } else if (notification is ScrollEndNotification) {
      _tracking = false;
      final status = _status.value;
      if (status != RefreshIndicatorStatus.armed &&
          status != RefreshIndicatorStatus.snap &&
          status != RefreshIndicatorStatus.refresh) {
        _pull.value = 0;
      }
    }
    return false;
  }

  @override
  void dispose() {
    _anim.dispose();
    _status.dispose();
    _pull.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!AppRefreshIndicator.usesPullGesture) {
      // Desktop keeps its keyboard (F5) refresh path, untouched.
      return AppRefreshIndicator(
        onRefresh: widget.onRefresh,
        child: widget.child,
      );
    }
    final palette = HiemalPalette.of(context);
    return NotificationListener<ScrollNotification>(
      onNotification: _onScrollNotification,
      child: Stack(
        children: [
          RefreshIndicator.noSpinner(
            onRefresh: widget.onRefresh,
            onStatusChange: _onStatus,
            child: widget.child,
          ),
          Positioned(
            top: widget.edgeOffset,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Align(
                alignment: Alignment.topCenter,
                child: AnimatedBuilder(
                  animation: Listenable.merge([_status, _pull, _anim]),
                  builder: (context, _) {
                    final status = _status.value;
                    final pull = _pull.value;
                    final refreshing = status == RefreshIndicatorStatus.snap ||
                        status == RefreshIndicatorStatus.refresh;
                    final armed = status == RefreshIndicatorStatus.armed;
                    final reduce = HiemalMotion.reduceMotion(context);
                    final angle = reduce
                        ? 0.0
                        : refreshing
                            ? _anim.value * 2 * math.pi
                            : pull * math.pi;
                    final scale = armed
                        ? 1 + 0.12 * math.sin(_anim.value * 2 * math.pi)
                        : 0.75 + 0.25 * pull;
                    return Opacity(
                      opacity: refreshing ? 1 : pull.clamp(0.0, 1.0),
                      child: Transform.rotate(
                        angle: angle,
                        child: Transform.scale(
                          scale: scale,
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: palette.frost,
                              border: Border.all(color: palette.rimeStrong),
                            ),
                            child: Icon(
                              Icons.ac_unit,
                              size: 22,
                              color: Color.lerp(
                                  palette.flurry, palette.glacier, pull),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
