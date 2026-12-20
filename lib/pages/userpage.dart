import 'dart:convert';

import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/screens/local_profile_screen.dart';
import 'package:hiemal/screens/plainscreen.dart';
import 'package:hiemal/screens/user_profile.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/util/account_links.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal/widgets/home/bookmarks_widget.dart';
import 'package:hiemal/widgets/homeappbar.dart';
import 'package:hiemal/widgets/listsortfilter.dart';
import 'package:hiemal/widgets/loading/expandedwidget.dart';
import 'package:hiemal/widgets/slivers.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/widgets/user/contentbuilder.dart';
import 'package:hiemal/widgets/user/signinpage.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

class _UserPagePref {
  int? tabIndex;
  String? category;

  _UserPagePref({
    this.tabIndex,
    this.category,
  });

  _UserPagePref.fromJson(Map<String, dynamic> json)
      : tabIndex = json['tabIndex'],
        category = json['category'];

  Map<String, dynamic> toJson() => {
        'tabIndex': tabIndex,
        'category': category,
      };
}

List<int?> userStatusData(
  String category,
  ExternalUserProfile? externalUser,
  UserProf? userProf, [
  bool isSelf = true,
]) =>
    isSelf
        ? [
            category.equals("manga")
                ? externalUser?.statistics?.manga?.reading
                : userProf?.animeStatistics?.numItemsWatching?.toInt(),
            category.equals("manga")
                ? externalUser?.statistics?.manga?.completed
                : userProf?.animeStatistics?.numItemsCompleted?.toInt(),
            category.equals("manga")
                ? externalUser?.statistics?.manga?.onHold
                : userProf?.animeStatistics?.numItemsOnHold?.toInt(),
            category.equals("manga")
                ? externalUser?.statistics?.manga?.dropped
                : userProf?.animeStatistics?.numItemsDropped?.toInt(),
            category.equals("manga")
                ? externalUser?.statistics?.manga?.planToRead
                : userProf?.animeStatistics?.numItemsPlanToWatch?.toInt(),
          ]
        : [
            category.equals("manga")
                ? externalUser?.statistics?.manga?.reading
                : externalUser?.statistics?.anime?.watching ??
                    userProf?.animeStatistics?.numItemsWatching?.toInt(),
            category.equals("manga")
                ? externalUser?.statistics?.manga?.completed
                : externalUser?.statistics?.anime?.completed ??
                    userProf?.animeStatistics?.numItemsCompleted?.toInt(),
            category.equals("manga")
                ? externalUser?.statistics?.manga?.onHold
                : externalUser?.statistics?.anime?.onHold ??
                    userProf?.animeStatistics?.numItemsOnHold?.toInt(),
            category.equals("manga")
                ? externalUser?.statistics?.manga?.dropped
                : externalUser?.statistics?.anime?.dropped ??
                    userProf?.animeStatistics?.numItemsDropped?.toInt(),
            category.equals("manga")
                ? externalUser?.statistics?.manga?.planToRead
                : externalUser?.statistics?.anime?.planToWatch ??
                    userProf?.animeStatistics?.numItemsPlanToWatch?.toInt(),
          ];

class HeaderButton extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;
  final String title;
  final IconData iconData;
  const HeaderButton({
    required this.active,
    required this.onTap,
    required this.title,
    required this.iconData,
    Key? key,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    var child = ExpandedIconAndText(title, iconData, active);
    return Padding(
        padding: EdgeInsets.only(left: 10),
        child: active
            ? PlainButton(
                padding: EdgeInsets.symmetric(horizontal: 15.0),
                onPressed: onTap,
                child: child,
              )
            : IconButton(
                padding: EdgeInsets.zero,
                icon: child,
                onPressed: onTap,
              ));
  }
}

class ExpandedIconAndText extends StatelessWidget {
  final String title;
  final IconData iconData;
  final bool expand;
  const ExpandedIconAndText(this.title, this.iconData, this.expand, {Key? key})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ListView(
      shrinkWrap: true,
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      children: [
        Icon(iconData, size: 16),
        const SizedBox(
          width: 10,
        ),
        ExpandedSection(
          expand: expand,
          axis: Axis.horizontal,
          child: Center(
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }
}

class UserPage extends StatefulWidget {
  final int initalPageIndex;
  final String username;
  final String? initialStatus;
  final bool? hasExpanded;
  final String? category;
  final bool isSelf;
  final ScrollController? controller;
  const UserPage({
    this.initalPageIndex = 1,
    this.initialStatus,
    this.hasExpanded,
    this.username = "@me",
    this.category,
    this.isSelf = true,
    this.controller,
  });
  @override
  _UserPageState createState() => _UserPageState();
}

class _UserPageState extends State<UserPage> with TickerProviderStateMixin {
  _UserPagePref _userPagePref = _UserPagePref(tabIndex: 0, category: "anime");
  bool hasOpened = false;
  bool listUpdated = false;
  UserProf? userProf;
  SearchResult? contentResult;
  List<BaseNode>? contentList;
  SearchStage research = SearchStage.notstarted;
  int pageIndex = 1;
  int socialIndex = 0;
  String username = "@me";
  Map<String, String> refreshKeyMap = {};
  ExternalUserProfile? externalUser;
  late AuthStatus previousStatus;
  Map<String, IconData> pageHeadersMap = {
    S.current.Collapse: Icons.keyboard_arrow_up,
    S.current.List: Icons.view_list_outlined,
    S.current.About: Icons.info,
    S.current.Social: Icons.people_alt,
    S.current.Favorites: Icons.favorite,
  };
  TabController? controller;
  ScrollController? scrollController;
  ScrollController? pageController;
  String? refKey;
  late StreamListener<Map<String, int?>> animeCountListener;
  late StreamListener<Map<String, int?>> mangaCountListener;

  var pageSize = 300;

  void setRefKey() {
    refKey = MalAuth.codeChallenge(10);
  }

  @override
  void initState() {
    super.initState();
    setRefKey();
    var initalIndex = 0;
    bool hasExpanded = true;
    hasOpened = false;
    pageIndex = widget.initalPageIndex;
    username = widget.username;
    hasExpanded = user.pref.detailsExpanded;
    if (widget.hasExpanded != null) {
      hasExpanded = widget.hasExpanded!;
    }
    if (username.equals("@me")) {
      pageHeadersMap[S.current.WeeklyAnime] = Icons.weekend;
    }
    scrollController = ScrollController(
        initialScrollOffset: hasExpanded ? 0.0 : pageHeaderSize);
    pageController = ScrollController();
    if (widget.initialStatus != null) {
      if (allListHeaders.contains(widget.initialStatus)) {
        initalIndex = allListHeaders.indexOf(widget.initialStatus!);
      }
    }
    _initTabController(initalIndex);

    previousStatus = user.status;
    startOpeningAnimation();
    Future.delayed(Duration.zero).then((value) {
      if (mounted) user.addListener(_userListener);
    });
    if (username.notEquals("@me") || user.status == AuthStatus.AUTHENTICATED)
      getUserData();

    _initCountMap();
    _initRefreshMap();
  }

  String get category => _userPagePref.category ?? 'anime';

  set category(String value) {
    _userPagePref.category = value;
    _updateUserPrefCache();
  }

  void _setTabListener() {
    controller?.addListener(() {
      _setTabIndexInCache(controller!.index);
    });
  }

  void _initTabController(int initalIndex) {
    _setTabController(initalIndex);
    _setTabListener();
    if (initalIndex == 0) {
      _userPrefFromCache.then((_) {
        _setTabController(_userPagePref.tabIndex ?? 0);
        _setTabListener();
      });
    }
  }

  void _setTabController(int initalIndex) {
    final previous = controller;
    controller = TabController(
        length: tabLength, vsync: this, initialIndex: initalIndex);
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  Future<void> get _userPrefFromCache async {
    _userPagePref = _UserPagePref.fromJson(jsonDecode(await CacheManager
            .instance
            .getValueForService('userBuilder', 'preference-$username') ??
        '{}'));

    int _tabIndex = _userPagePref.tabIndex ?? 0;
    String _category = _userPagePref.category ?? 'anime';

    if (username.equals("@me")) {
      var pref = user.pref.animeMangaPagePreferences;
      if (pref.defaultTabSelected.notEquals('none')) {
        _category = pref.defaultTabSelected;
      }
      if (pref.defaultAnimeTabSelected.notEquals('none') &&
          _category.equals('anime')) {
        _tabIndex = _allCategoryHeaders(_category)
            .indexOf(pref.defaultAnimeTabSelected);
      } else if (pref.defaultMangaTabSelected.notEquals('none') &&
          _category.equals('manga')) {
        _tabIndex = _allCategoryHeaders(_category)
            .indexOf(pref.defaultMangaTabSelected);
      }
    }

    _userPagePref = _UserPagePref(
        tabIndex: _tabIndex == -1 ? 0 : _tabIndex, category: _category);
  }

  void _setTabIndexInCache(int index) {
    _userPagePref.tabIndex = index;
    _updateUserPrefCache();
  }

  void _updateUserPrefCache() {
    CacheManager.instance.setValueForService(
        'userBuilder', 'preference-$username', jsonEncode(_userPagePref));
  }

  void _initCountMap() {
    animeCountListener = StreamListener(_setCountMap(allAnimeStatusMap));
    mangaCountListener = StreamListener(_setCountMap(allMangaStatusMap));
  }

  Map<String, int> _setCountMap(Map<String, String> map) {
    return Map.fromEntries(map.keys.map((e) => MapEntry(e, 0)));
  }

  _initRefreshMap() {
    contentTypes.forEach((type) {
      ([
        "all",
        ...(type.equals("anime") ? myAnimeStatusMap : myMangaStatusMap).keys
      ]).forEach((status) {
        refreshKeyMap['$status'] = MalAuth().getRandomString(26);
      });
    });
  }

  void getUserData() async {
    if (username.equals("@me") && LocalProfileService.i.useLocal) return;
    getUserProfile(refreshExternalFutures: true, fromCache: false);
  }

  startOpeningAnimation() {
    Future.delayed(Duration(milliseconds: 10)).then((value) {
      if (mounted) {
        setState(() {
          hasOpened = true;
        });
      }
    });
  }

  getUserProfile(
      {bool fromCache = true, bool refreshExternalFutures = false}) async {
    if (!fromCache & mounted) {
      setState(() {
        userProf = null;
        externalUser = null;
      });
    }
    try {
      String _username = username;
      if (username.equals("@me")) {
        userProf = await MalUser.getUserInfo(
            fields: ["anime_statistics", "manga_statistics"],
            username: username,
            fromCache: fromCache);
        _username = userProf!.name!;
        if (mounted) setState(() {});
      } else {
        // Friend: UserProf carries the Jikan-mapped anime stats + picture;
        // without it chips fell back to a null profile (zeros).
        try {
          userProf = await MalUser.getUserInfo(
              username: _username, fromCache: fromCache);
        } catch (e) {
          logHiemal(e);
        }
      }
      // ExternalApi (Tenrai) is dead, so read Jikan statistics (incl.
      // manga) directly; null on failure leaves the UserProf fallback.
      try {
        externalUser = await MalUser.fetchExternalUserProfile(_username,
            fromCache: fromCache);
      } catch (e) {
        logHiemal(e);
      }
      if (mounted) setState(() {});
    } catch (e) {
      logHiemal(e);
    }
  }

  void resetData({bool profileCache = false}) {
    refreshKeyMap[currRefKey] = MalAuth().getRandomString(26);
    if (mounted) setState(() {});
    getUserProfile(fromCache: profileCache);
  }

  void changeCategory(String _category) {
    if (mounted) {
      category = _category;
      user.setIntance(updateAuth: false, shouldNotify: false);
      setState(() {});
      // No count-map reset: zeroing flashed "0" on every switch until the
      // list landed. Counts refresh via countChange; until then the last
      // real counts (or the statistics fallback) stay on screen.
    }
  }

  void changePage(int index) {
    if (mounted)
      setState(() {
        pageIndex = index;
      });
    Future.delayed(const Duration(milliseconds: 300)).then((value) {
      pageController?.animateTo(pageIndex * 160.0,
          duration: const Duration(milliseconds: 100), curve: Curves.ease);
    });
  }

  @override
  void didUpdateWidget(covariant UserPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.category != null &&
        widget.category != null &&
        widget.category!.notEquals(oldWidget.category)) {
      changeCategory(widget.category!);
    }
  }

  void _userListener() {
    if (mounted) setState(() {});
    if (user.status != previousStatus &&
        user.status == AuthStatus.AUTHENTICATED) {
      getUserData();
    }
  }

  @override
  void dispose() {
    user.removeListener(_userListener);
    super.dispose();
    controller?.dispose();
    scrollController?.dispose();
    pageController?.dispose();
    animeCountListener.dispose();
    mangaCountListener.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (username.equals("@me") && LocalProfileService.i.useLocal) {
      return const LocalProfileScreen(listOnly: true);
    }
    return AnimatedOpacity(
      opacity: hasOpened ? 1 : 0,
      duration: Duration(milliseconds: 300),
      child:
          (username.notEquals("@me") || user.status == AuthStatus.AUTHENTICATED)
              ? userPaged()
              : _notAuthPage(),
    );
  }

  Widget _notAuthPage() {
    return Scaffold(
      backgroundColor: _isDesktop ? Colors.transparent : null,
      body: SigninWidget(),
      appBar: PreferredSize(
          preferredSize: Size(double.infinity, kToolbarHeight),
          child: Padding(
            padding: const EdgeInsets.only(top: 35.0),
            child: AppBarHome(),
          )),
    );
  }

  static const int collapseIndex = 0;
  double get bottomSize => isListPage ? 150 : kToolbarHeight;
  double get bodySize => isListPage ? 170 : 80;
  bool get isListPage => pageIndex == 1;
  bool get isSocialPage => pageIndex == 3;
  double get pageHeaderSize => isListPage ? 420 : 350;
  List<String> get allListHeaders => [
        "all",
        ...(category.equals("anime") ? myAnimeStatusMap : myMangaStatusMap).keys
      ];

  List<String> _allCategoryHeaders(String c) {
    return [
      "all",
      ...(c.equals("anime") ? myAnimeStatusMap : myMangaStatusMap).keys
    ];
  }

  List<String> displayHeaders(List<int?> data) => [
        ...(category.equals("anime") ? allAnimeStatusMap : allMangaStatusMap)
            .values
            .toList()
            .asMap()
            .entries
            .map((m) => '${m.value} (${data[m.key] ?? 0})')
      ];
  int get tabLength => isListPage ? allListHeaders.length : 1;
  String get currRefKey => allListHeaders[controller!.index];

  String get actualUsername =>
      externalUser?.username ?? userProf?.name ?? username;

  int? get userId => userProf?.id ?? externalUser?.malId;
  bool get callExternalApi => actualUsername.notEquals('@me');

  // Discovery proportions: 56dp toolbar + 48dp status strip; the strip's
  // gradient (in the SliverAppBar bottom) owns the 36dp fade below it.
  static const double _listToolbarHeight = kToolbarHeight;
  static const double _listStripHeight = 48;

  Widget userPaged() {
    if (!widget.isSelf) {
      return Stack(
        children: [_otherUserView(), _floatingCategoryChangeWIdget()],
      );
    }
    // No Stack overlay fade at a computed top (lags/slits on a fling): the
    // fade lives in the pinned header's bottom gradient itself.
    return NestedScrollView(
      key: PageStorageKey('${widget.username}'),
      headerSliverBuilder: (context, innerBoxIsScrolled) =>
          [_appBar(innerBoxIsScrolled)],
      body: _tabBarView(),
    );
  }

  Positioned _floatingCategoryChangeWIdget() {
    return Positioned(
      bottom: 20,
      left: 20,
      child: _categoryChangeWidget(),
    );
  }

  NestedScrollView _otherUserView() {
    return NestedScrollView(
      controller: widget.controller,
      headerSliverBuilder: (BuildContext context, bool innerBoxIsScrolled) =>
          [SliverWrapper(animeBodyHeader())],
      body: _tabBarView(),
    );
  }

  /// Desktop adds a Scrollbar to every list, which asserts when the parent's
  /// controller is shared with the tab lists; touch keeps the original wiring.
  bool get _isDesktop => const {
        TargetPlatform.linux,
        TargetPlatform.windows,
        TargetPlatform.macOS,
      }.contains(defaultTargetPlatform);

  Widget _tabBarView() {
    final view = TabBarView(
      controller: controller,
      children: allListHeaders
          .map(
            (e) => UserContentBuilder(
              key: PageStorageKey('$category-$e-${username}'),
              category: category,
              username: username,
              refreshKey: refreshKeyMap[e],
              listPadding:
                  widget.isSelf ? null : const EdgeInsets.only(top: 60.0),
              controller: _isDesktop ? null : widget.controller,
              customFuture: (input) => _getContentListFuture(input, e),
              countChange: (count) async => _updateChange(e, count),
            ),
          )
          .toList(),
    );
    // The pinned bar already covers the status inset. Without this, every
    // list view re-adds that inset as its own top padding, on top of the
    // sub-header band + row gap: a second gap above the first entry.
    return MediaQuery.removePadding(
      context: context,
      removeTop: true,
      child: view,
    );
  }

  void _updateChange(String e, int count) {
    try {
      final userContentCountMap = _listener.currentValue;
      if (userContentCountMap != null && userContentCountMap.containsKey(e)) {
        userContentCountMap[e] = count;
        _listener.update(userContentCountMap);
      }
    } catch (e) {
      logHiemal(e);
    }
  }

  Future<List<BaseNode>> _getContentListFuture(
    CustomSearchInput input,
    String e,
  ) async {
    final status = "all".equals(e) ? null : e;
    final sortFilterDisplay = input.sortFilterDisplay;
    Future<SearchResult> future;
    bool _canBeFetchedFromAPI =
        canBeFetchedFromAPI(category, sortFilterDisplay);
    if (_canBeFetchedFromAPI) {
      logHiemal('Using mal api');
      future = MalUser.getMyContentList(
        limit: pageSize,
        fromCache: input.fromCache,
        category: category,
        sortType: input.sortFilterDisplay.sort.value,
        offset: input.offset,
        username: widget.username,
        status: status,
        fields: [],
      );
    } else {
      logHiemal('using whole pagination output');
      final orderMap = category.equals('anime')
          ? animeListDefaultOrderMap
          : mangaListDefaultOrderMap;
      var orderMapContains = orderMap.containsKey(sortFilterDisplay.sort.value);
      List<String> fieldList = getFieldsFromSortFilter(
          orderMapContains, sortFilterDisplay, category);
      bool fromCache = shouldGetFromCacheBasedOnPrevInput(input);
      future = MalUser.getAllUserList(
        widget.username,
        category,
        status: status,
        sortType: orderMapContains ? sortFilterDisplay.sort.value : null,
        fromCache: fromCache,
        fields: fieldList.isEmpty ? null : fieldList.join(','),
      );
    }
    final contentResult = await future;
    var list = contentResult.data ?? [];
    bool isSorted = false;
    final _isAnime = category.equals('anime');
    final orderMap =
        _isAnime ? animeListDefaultOrderMap : mangaListDefaultOrderMap;
    var sortValue = sortFilterDisplay.sort.value;
    if (orderMap.containsKey(sortValue)) {
      isSorted = true;
      var defaultOrder = orderMap[sortValue] == sortFilterDisplay.sort.order;
      if (!defaultOrder) {
        list = list.reversed.toList();
      }
    }
    if (!canTitleSortingBeDoneUsingApi(sortFilterDisplay)) {
      isSorted = false;
    }
    return await getSortedFilteredData(
      list,
      _canBeFetchedFromAPI,
      sortFilterDisplay,
      category,
      isSorted: isSorted,
    );
  }

  StreamListener<Map<String, int?>> get _listener =>
      category.equals('anime') ? animeCountListener : mangaCountListener;

  SliverAppBar _appBar(bool innerBoxIsScrolled) {
    return SliverAppBar(
      automaticallyImplyLeading: false,
      // The switch is 52dp tall (48dp buttons + padding); 56dp leaves
      // ~2dp margins, matching discovery's real 56dp toolbar.
      toolbarHeight: _listToolbarHeight,
      // Transparent: the status strip's own gradient fades content under it.
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      actions: <Widget>[SB.z],
      // Pinned only: floating+pinned partially slides the header on a
      // small scroll, clipping the switch at the top of the viewport.
      pinned: true,
      // Frost solid edge-to-edge behind the title/toggle row and the
      // status strip, ending where the strip's gradient tail begins.
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(children: [
          HiemalTitleRowBackdrop(
            height: MediaQuery.paddingOf(context).top +
                _listToolbarHeight +
                (ShellScope.of(context) ? 8 : _listStripHeight),
          ),
        ]),
      ),
      title: widget.isSelf && ShellScope.of(context)
          ? _shellHeader()
          : widget.isSelf
          ? AppBarHome(
              titleWidget: Flexible(flex: 100, child: _categoryChangeWidget()))
          : SB.z,
      titleSpacing: 0.0,
      bottom: widget.isSelf && ShellScope.of(context)
          ? const PreferredSize(
              preferredSize: Size.fromHeight(8), child: SizedBox(height: 8))
          : animeBodyHeader(),
    );
  }

  /// Desktop has room for the switch and the status tabs on one line, and
  /// the sidebar already holds the shortcuts AppBarHome repeats.
  Widget _shellHeader() => Row(children: [
        const SizedBox(width: 20),
        _categoryChangeWidget(dense: true),
        const SizedBox(width: 12),
        Expanded(child: _statusTabs()),
      ]);

  AnimeMangaChangeWidget _categoryChangeWidget({bool dense = false}) {
    return AnimeMangaChangeWidget(
      dense: dense,
      category: category,
      onCategoryChange: (value) => changeCategory(value),
    );
  }

  Widget get userHeader {
    return FlexibleSpaceBar(
      centerTitle: true,
      collapseMode: CollapseMode.parallax,
      background: Column(children: [
        const SizedBox(height: 100),
        userProfile(),
        pageChangeWidget(),
      ]),
    );
  }

  Widget body(Widget child) {
    return SafeArea(
      top: false,
      bottom: false,
      child: Builder(
        builder: (_) =>
            Padding(padding: EdgeInsets.only(top: bodySize), child: child),
      ),
    );
  }

  Widget userProfile() {
    final palette = HiemalPalette.of(context);
    final location = externalUser?.location;
    final labelStyle = TextStyle(
        fontFamily: 'Geist',
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: palette.flurry);
    final anime = externalUser?.statistics?.anime;
    final manga = externalUser?.statistics?.manga;
    final fallback = userProf?.animeStatistics;
    final s = S.current;
    final stats = category.equals('anime')
        ? [
            (
              s.Mean_Score,
              (anime?.meanScore ?? fallback?.meanScore)?.toStringAsFixed(2) ??
                  '?'
            ),
            (
              s.Entries,
              (anime?.totalEntries ?? fallback?.numItems)?.toStringAsFixed(0) ??
                  '?'
            ),
            (
              s.Days,
              (anime?.daysWatched ?? fallback?.numDaysWatched)
                      ?.toStringAsFixed(2) ??
                  '?'
            ),
            (
              s.Episodes,
              anime?.episodesWatched?.toString() ??
                  fallback?.numEpisodes?.toStringAsFixed(0) ??
                  '0'
            ),
          ]
        : [
            (s.Mean_Score, manga?.meanScore?.toStringAsFixed(2) ?? '?'),
            (s.Entries, manga?.totalEntries?.toStringAsFixed(0) ?? '?'),
            (s.Days, manga?.daysRead?.toStringAsFixed(2) ?? '?'),
            (s.Chapters, manga?.chaptersRead?.toString() ?? '0'),
            (s.Volumes, manga?.volumesRead?.toString() ?? '0'),
          ];
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(HiemalShape.padCard),
      decoration: BoxDecoration(
          color: palette.drift,
          borderRadius: HiemalShape.card,
          border: Border.all(color: palette.rime)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Container(
              width: 96,
              height: 96,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: palette.ice, width: 2)),
              child: ClipOval(
                  child: AvatarWidget(
                      width: 84,
                      height: 84,
                      username: userProf?.name ?? externalUser?.username,
                      url: userimageUrl)),
            ),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(actualUsername,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: 'Poppins',
                          fontWeight: FontWeight.w700,
                          fontSize: 32,
                          height: 1.1,
                          letterSpacing: -1.12,
                          color: palette.glacier)),
                  if (location != null && location.isNotBlank)
                    Tooltip(
                        message: location,
                        child: Text(location,
                            style: labelStyle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis)),
                ])),
            if (actualUsername.isNotBlank && !actualUsername.equals('@me'))
              ToolTipButton(
                  message: s.Open_In_Browser,
                  onTap: () => launchURLWithConfirmation(
                      accountProfileUrl(actualUsername),
                      context: context),
                  child: SizedBox.square(
                      dimension: 48,
                      child: Center(
                          child: Icon(Icons.open_in_new,
                              size: 16, color: palette.flurry)))),
          ]),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (index, (label, value)) in stats.indexed) ...[
              if (index > 0) const SizedBox(width: 12),
              Expanded(
                  child: Column(children: [
                SizedBox(
                    height: 36,
                    child: Center(
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _ProfileStatValue(value,
                                style: TextStyle(
                                    fontFamily: 'Geist',
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                    color: palette.glacier))))),
                const SizedBox(height: 4),
                Text(label,
                    style: labelStyle,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
              ])),
            ]
          ]),
          if (!username.equals('@me') && userId != null)
            PlainButton(
                shape: btnBorder(context),
                onPressed: () {},
                padding: const EdgeInsets.symmetric(horizontal: 15),
                child: Text(s.Report_User)),
        ],
      ),
    );
  }

  List<int?> get _userStatusData =>
      userStatusData(category, externalUser, userProf, username.equals("@me"));

  String? get userimageUrl =>
      userProf?.picture ?? externalUser?.images?.jpg?.imageUrl;

  PreferredSizeWidget animeBodyHeader() {
    return PreferredSize(
      preferredSize:
          Size(double.infinity, _listStripHeight + HiemalFadeStrip.defaultTail),
      // Pinned bar (list-page status tabs): no L/R edge fade ghosting the
      // first/last tab; frost solid behind the strip, then the gradient
      // tail fades inside this pinned header over the scrolling rows
      // (discovery pattern; no separate overlay fade).
      child: HiemalFadeStrip.pinnedBar(
        child: SizedBox(
          height: _listStripHeight,
          child: _statusTabs(),
        ),
      ),
    );
  }

  Widget _statusTabs() {
    final palette = HiemalPalette.of(context);
    return StreamBuilder<Map<String, int?>>(
              initialData: _listener.initialData,
              stream: _listener.stream,
              builder: (context, snapshot) {
                final userContentCountMap = snapshot.data;
                var statusData = _userStatusData;
                statusData = [
                  statusData.reduce((a, b) => (a ?? 0) + (b ?? 0)),
                  ...statusData
                ];
                if (userContentCountMap != null) {
                  userContentCountMap.entries.indexed.forEach((entry) {
                    final index = entry.$1;
                    final value = entry.$2;
                    final count = value.value;
                    // No <300 cap: a full first page (300) or larger list is a
                    // real count; capping hid manga totals >= page size as 0
                    // whenever the Jikan statistics fallback was unavailable.
                    if (count != null && count > 0) {
                      try {
                        statusData[index] = count;
                      } catch (e) {
                        logHiemal(e);
                      }
                    }
                  });
                }
                final _displayValues = displayHeaders(statusData);
                return TabBar(
                  controller: controller,
                  isScrollable: true,
                  labelColor: palette.glacier,
                  unselectedLabelColor: palette.flurry,
                  labelStyle: const TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 14,
                      fontWeight: FontWeight.w700),
                  unselectedLabelStyle: const TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 14,
                      fontWeight: FontWeight.w500),
                  indicator: UnderlineTabIndicator(
                      borderSide: BorderSide(color: palette.ice, width: 2)),
                  dividerColor: Colors.transparent,
                  indicatorSize: TabBarIndicatorSize.label,
                  tabAlignment: TabAlignment.start,
                  tabs: _displayValues
                      .map((e) => Tab(
                            text: e.toLowerCase(),
                          ))
                      .toList(),
                );
              });
  }

  Widget showInfo(String titleText, String content) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(titleText),
        const SizedBox(
          height: 5,
        ),
        Text(content, style: TextStyle(fontSize: 16)),
      ],
    );
  }

  Widget pageChangeWidget() {
    return Container(
      height: 35,
      child: HiemalFadeStrip(
        child: ListView.builder(
          shrinkWrap: true,
          padding:
              EdgeInsets.symmetric(horizontal: HiemalShape.padScreen, vertical: 5),
          scrollDirection: Axis.horizontal,
          itemCount: pageHeadersMap.length,
          controller: pageController,
          itemBuilder: (_, i) => HeaderButton(
              active: pageIndex == i,
              iconData: pageHeadersMap.values.elementAt(i),
              title: pageHeadersMap.keys.elementAt(i),
              onTap: () => i == collapseIndex ? scrollUp() : changePage(i)),
        ),
      ),
    );
  }

  scrollUp() {
    scrollController?.animateTo(pageHeaderSize,
        duration: const Duration(milliseconds: 400), curve: Curves.ease);
  }

  void jumpToContent({required ContentDetailedScreen page}) {
    navigateTo(context, page);
  }
}

/// Profile stat numeral: counts 0 -> value once on mount (420ms, air
/// curve); static under reduced motion. Formatting (decimals, no commas)
/// matches the pre-formatted [raw] exactly at end state; non-numeric raw
/// ('?') renders as-is.
class _ProfileStatValue extends StatelessWidget {
  const _ProfileStatValue(this.raw, {required this.style});
  final String raw;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final value = double.tryParse(raw);
    if (value == null || HiemalMotion.reduceMotion(context)) {
      return Text(raw, style: style);
    }
    final decimals = raw.contains('.') ? raw.split('.').last.length : 0;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: HiemalMotion.large,
      curve: HiemalMotion.air,
      builder: (_, v, __) =>
          Text(v.toStringAsFixed(decimals), style: style),
    );
  }
}

class AnimeMangaChangeWidget extends StatelessWidget {
  final String category;
  final ValueChanged<String> onCategoryChange;
  const AnimeMangaChangeWidget(
      {super.key,
      required this.category,
      required this.onCategoryChange,
      this.dense = false});

  /// Pointer-sized: 32dp tall instead of the 48dp touch target.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final reduce = HiemalMotion.reduceMotion(context);
    const values = ['anime', 'manga'];
    final height = dense ? 28.0 : 48.0;
    final radius =
        dense ? BorderRadius.circular(9) : HiemalShape.pill;
    final selected = values.indexOf(category).clamp(0, values.length - 1);
    return HiemalPressScale(
      child: Container(
        width: 144,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: palette.drift,
          borderRadius: radius,
          border: Border.all(
              color: dense ? palette.rime : palette.rimeStrong),
        ),
        // One frost-pill selection that glides between the two segments,
        // with the ink crossfading through the same curve. Cuts the abrupt
        // background swap that made the anime/manga switch feel like a
        // different page rather than a change of view.
        child: ClipRRect(
          borderRadius: radius,
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
              AnimatedAlign(
                alignment: selected == 0
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                duration: reduce ? Duration.zero : HiemalMotion.standard,
                curve: HiemalMotion.inOut,
                child: FractionallySizedBox(
                  widthFactor: 0.5,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.snowbank,
                      borderRadius: radius,
                    ),
                  ),
                ),
              ),
              Row(children: [
                for (var i = 0; i < values.length; i++)
                  Expanded(
                    child: Semantics(
                      selected: category.equals(values[i]),
                      child: TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: Size(0, height),
                          visualDensity: VisualDensity.standard,
                          shape: const StadiumBorder(),
                          backgroundColor: Colors.transparent,
                          foregroundColor: category.equals(values[i])
                              ? palette.glacier
                              : palette.flurry,
                          textStyle: const TextStyle(
                              fontFamily: 'Geist',
                              fontWeight: FontWeight.w500,
                              fontSize: 13),
                        ),
                        onPressed: () => onCategoryChange(values[i]),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(values[i]),
                        ),
                      ),
                    ),
                  ),
              ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
