import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/pages/search/seasonalwidget.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/listsortfilter.dart';
import 'package:hiemal/widgets/user/contentbuilder.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:line_icons/line_icon.dart';
import 'package:line_icons/line_icons.dart';

class SeasonalConstants {
  static const totalYears = 64;
  static final maxYear = DateTime.now().year + 1;
}

class _Season {
  final int year;
  final SeasonType seasonType;
  final String display;

  _Season(this.year, this.seasonType, this.display);
}

class SeasonalScreen extends StatefulWidget {
  final SeasonType seasonType;
  final int year;
  final SortType? sortType;

  const SeasonalScreen({
    Key? key,
    required this.seasonType,
    required this.year,
    this.sortType,
  }) : super(key: key);

  @override
  State<SeasonalScreen> createState() => _SeasonalScreenState();
}

class _SeasonalScreenState extends State<SeasonalScreen>
    with TickerProviderStateMixin {
  static final tabsLength = yearList.length;
  static final seasonList = seasonMapCaps.values.toList().reversed.toList();
  static final yearList = List.generate(SeasonalConstants.totalYears,
          (index) => (SeasonalConstants.maxYear - index).toString())
      .expand((year) => seasonList
          .map((e) => _Season(
              int.parse(year), seasonMapInverse[e.toLowerCase()]!, '$e $year'))
          .toList())
      .toList();
  static final seasonImage = {
    SeasonType.FALL: 'assets/images/fall.jpg',
    SeasonType.SPRING: 'assets/images/cherry.jpg',
    SeasonType.SUMMER: 'assets/images/summer.jpg',
    SeasonType.WINTER: 'assets/images/winter.png',
  };
  static final seasonMap = SeasonType.values.asMap();
  late int currentYearIndex;
  late int currentSeasonIndex;
  int currPageIndex = 0;
  late String imageUrl;
  late String refKey;
  SortOption? _sortOption;
  int get pageLimit => 500;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    currentSeasonIndex = widget.seasonType.index;
    currentYearIndex = widget.year;
    _sortOption = _getSortOption();
    refKey = MalAuth.codeChallenge(10);
    setImageUrl();
  }

  SortOption? _getSortOption() {
    var sortType = widget.sortType;
    if (sortType != null) {
      if (sortType == SortType.AnimeScore) {
        return scoreOption();
      } else if (sortType == SortType.AnimeNumListUsers) {
        return numListUsersOption();
      }
    }
    return null;
  }

  @override
  void dispose() {
    super.dispose();
  }

  int getInitialIndex() {
    final seasonsLength = seasonList.length;
    final int yearOffset = (currentYearIndex - SeasonalConstants.maxYear).abs();
    return yearOffset * seasonsLength +
        (seasonsLength - 1 - currentSeasonIndex).abs();
  }

  void setImageUrl() {
    imageUrl = seasonImage[seasonMap[currentSeasonIndex]]!;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DefaultTabController(
        length: tabsLength,
        initialIndex: getInitialIndex(),
        child: NestedScrollView(
          headerSliverBuilder: (_, __) => [_buildAppBar()],
          body: _buildBody(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    return TabBarView(
      physics: const NeverScrollableScrollPhysics(),
      children: yearList.map((e) => _buildStateFullSeason(e)).toList(),
    );
  }

  Widget _buildAppBar() {
    final tabBar = _buildTabBar();
    final stripHeight = tabBar.preferredSize.height;
    final topInset = MediaQuery.paddingOf(context).top;
    // Static pinned bar like the other tabs (home/explore/forum). The
    // old SliverAppBarWrapper was pinned+floating with
    // expandedHeight == toolbarHeight (120), leaving only
    // 120 - (tab strip + fade tail) for the toolbar, so the title row
    // collapsed/clipped away and the artwork showed around the tabs.
    return SliverAppBar(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      automaticallyImplyLeading: !ShellScope.of(context),
      pinned: true,
      primary: true,
      toolbarHeight: kToolbarHeight,
      title: Text(S.current.Seasonal),
      actions: _buildActions,
      // Season artwork backs only the title row (inset + toolbar); the
      // tab strip below it is frost-solid via pinnedBar and the fade
      // tail runs over the canvas, so no artwork peeks around the tabs.
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: topInset + kToolbarHeight,
            child: _backgroundImage(),
          ),
        ]),
      ),
      bottom: PreferredSize(
        preferredSize:
            Size(double.infinity, stripHeight + HiemalFadeStrip.defaultTail),
        child: HiemalFadeStrip.pinnedBar(
          child: SizedBox(height: stripHeight, child: tabBar),
        ),
      ),
    );
  }

  List<Widget> get _buildActions {
    return [
      ToolTipButton(
        message: S.current.Search_Bar_Text,
        onTap: () => gotoPage(
            context: context,
            newPage: GeneralSearchScreen(
              showBackButton: true,
              autoFocus: false,
            )),
        child: Icon(Icons.search),
      ),
      SB.w20,
    ];
  }

  Opacity _backgroundImage() {
    return Opacity(
      opacity: .2,
      child: Image.asset(
        imageUrl,
        fit: BoxFit.cover,
      ),
    );
  }

  TabBar _buildTabBar() {
    return TabBar(
      dividerColor: Colors.transparent,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      onTap: _onTabChange,
      indicatorSize: TabBarIndicatorSize.label,
      tabs: yearList
          .map((e) => Tab(
              text:
                  '${seasonLabel(e.seasonType, Localizations.localeOf(context))} ${e.year}'))
          .toList(),
    );
  }

  void _onTabChange(int index) {
    final date = DateTime.now();
    final _season = yearList[index];
    currentSeasonIndex = _season.seasonType.index;
    currentYearIndex = _season.year;
    setImageUrl();
    if (mounted) setState(() {});
    logHiemal('Date-${DateTime.now().difference(date)}');
  }

  Future<List<BaseNode>> seasonalFuture(
    _Season e,
    CustomSearchInput input,
  ) async {
    SearchResult seasonalAnime = await _seasonSearchResult(e, input);
    return getSortedFilteredData(
      seasonalAnime.data ?? [],
      false,
      input.sortFilterDisplay,
      'anime',
    );
  }

  Future<SearchResult> _seasonSearchResult(
      _Season e, CustomSearchInput input) async {
    var list = getFieldsFromSortFilter(true, input.sortFilterDisplay, 'anime');
    final seasonalAnime = await MalApi.getSeasonalAnime(
      e.seasonType,
      e.year,
      fields: [MalApi.listDetailedFields, MalApi.userAnimeFields, ...list],
      offset: input.offset,
      limit: pageLimit,
      fromCache: input.fromCache,
    );
    return seasonalAnime;
  }

  Widget _buildStateFullSeason(_Season e) {
    return UserContentBuilder(
      username: '@me',
      category: 'anime',
      pageSize: pageLimit,
      optionsCacheKey: 'Seasonal_Screen',
      customFuture: (input) => seasonalFuture(e, input),
      sortOption: _sortOption,
    );
  }
}
