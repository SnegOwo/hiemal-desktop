import 'package:hiemal/widgets/shell/season_picker.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/widgets/shell/snow_friend.dart';
import 'package:hiemal/util/genre_lookup.dart';
import 'dart:convert';
import 'dart:io';

import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/api/external_api.dart';
import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/api/malforum.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/cache/history_data.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/fade_blur.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/skeleton.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/pages/animedetailed/intereststackwidget.dart';
import 'package:hiemal/screens/featurescreen.dart';
import 'package:hiemal/pages/search/allrankingwidget.dart';
import 'package:hiemal/pages/home/newswidget.dart';
import 'package:hiemal/pages/search/seasonalwidget.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/club/clublistwidget.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/forum/forumtopicwidget.dart';
import 'package:hiemal/widgets/listsortfilter.dart';
import 'package:hiemal/widgets/search/filtermodal.dart';
import 'package:hiemal/widgets/search/sliderwidget.dart';
import 'package:hiemal/widgets/slivers.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:hiemal/widgets/will_pop_widget.dart';
import 'package:hiemal/widgets/shell/poster_card.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:line_icons/line_icons.dart';
import 'package:hiemal/util/responsive_helper.dart';

List<BaseNode> searchBaseNodes(List<BaseNode> base, String text) {
  final filtered = base.where((f) {
    final e = f.content;
    if (e == null) return false;
    bool found = false;
    final title = e.title?.toLowerCase();
    if (title != null && title.isNotBlank) {
      found = title.contains(text);
      if (!found && e is AnimeDetailed) {
        final en = e.alternateTitles?.en?.toLowerCase();
        final ja = e.alternateTitles?.ja?.toLowerCase();
        if (en != null && ja != null) {
          found = en.contains(text) || ja.contains(text);
        }
      }
    }
    return found;
  });
  return filtered.toList();
}

/// Compact as-you-type suggestion built from normal search API rows.
class _SearchSuggestion {
  const _SearchSuggestion({
    required this.title,
    required this.category,
    this.id,
    this.picture,
  });

  final int? id;
  final String title;
  final String? picture;
  final String category;

  factory _SearchSuggestion.fromNode(BaseNode node, String category) {
    final dynamic content = node.content;
    return _SearchSuggestion(
      id: content?.id as int?,
      title: (content?.title as String?) ?? '??',
      picture: (content?.mainPicture?.large ?? content?.mainPicture?.medium)
          as String?,
      category: category,
    );
  }
}

class FadedScreenRoute extends MaterialPageRoute {
  FadedScreenRoute(
      {required WidgetBuilder builder, required RouteSettings settings})
      : super(builder: builder, settings: settings);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    return new FadeTransition(opacity: animation, child: child);
  }
}

class GeneralSearchScreen extends StatefulWidget {
  final String? searchQuery;
  final bool? autoFocus;
  final bool showBackButton;
  final String? category;
  final Map<String, FilterOption>? filterOutputs;
  final bool exclusiveScreen;
  final VoidCallback? onClose;

  const GeneralSearchScreen({
    this.searchQuery,
    this.category = "all",
    this.showBackButton = false,
    this.filterOutputs,
    this.exclusiveScreen = false,
    this.autoFocus = true,
    this.onClose,
  });

  @override
  _GeneralSearchScreenState createState() => _GeneralSearchScreenState();
}

enum SearchStage { notstarted, started, loaded, empty }

class _GeneralSearchScreenState extends State<GeneralSearchScreen>
    with TickerProviderStateMixin {
  SearchStage stage = SearchStage.notstarted;
  SearchStage research = SearchStage.notstarted;
  SearchResult? searchResult;
  bool isSpecialQuery = false;
  FocusNode focusNode = new FocusNode(canRequestFocus: true);
  double opacity = 0;
  bool autoFocus = true;
  bool searchedFromHistory = false;
  List<BaseNode> results = [];
  var seasonList = seasonMap.values.toList();
  bool showFilter = false;
  ScrollController scrollController = new ScrollController();
  bool showBackButton = false;
  String prevQuery = "";
  List<String> allSectionSearch = [
    "anime",
    "manga",
    "character",
    "person",
    "forum",
    "club",
    "featured",
    "news"
  ];

  static const externalTypeConv = {
    'character': 'characters',
    'person': 'people'
  };

  TextEditingController _searchController = new TextEditingController();

  late TabController tabController;
  late StreamListener<String> _searchTextListener;
  late SortFilterDisplay _sortFilterDisplay;

  /// Whole turns for the one-shot 400ms spin of the filter toggle icon.
  double _filterSpinTurns = 0;

  bool _initDone = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initDone) {
      _initDone = true;
      _setDefaultSortFilterDisplay();
    }
  }

  @override
  void initState() {
    super.initState();
    _searchTextListener = StreamListener('');

    autoFocus = widget.autoFocus ?? false;
    focusNode.onKeyEvent = _onScreenKey;
    if (autoFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_isNotBlank) {
        focusNode.requestFocus();
      });
    }
    showBackButton = widget.showBackButton;

    tabController = TabController(
        initialIndex: 0, length: allSectionSearch.length, vsync: this);
    _searchController.addListener(() {
      _searchTextListener.update(_searchController.text);
    });
  }

  DisplayOption get _displayOption => _sortFilterDisplay.displayOption;

  DisplayType get displayType => _displayOption.displayType;

  static const double _widePosterMaxExtent = 210;
  static const double _wideGridSpacing = 16;

  bool get _isWideScreen => MediaQuery.sizeOf(context).width >= 1200;

  /// Wide (>=1200) poster columns as a max-extent delegate (210dp tiles,
  /// 16dp spacing) computes them; below that the persisted
  /// [DisplayOption.gridCrossAxisCount] from [ResponsiveHelper] is untouched.
  int _gridCrossAxisCount(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < 1200) return ResponsiveHelper.getCrossAxisCount(context);
    final available = width - HiemalShape.padScreen * 2;
    final count = ((available + _wideGridSpacing) /
            (_widePosterMaxExtent + _wideGridSpacing))
        .ceil();
    return count < 2 ? 2 : count;
  }

  bool get _hasLoadMore {
    var length = searchResult?.data?.length;
    return length != null && length > 10;
  }

  Map<String, FilterOption> get _filterOutputs {
    try {
      return _sortFilterDisplay.filterOutputs;
    } catch (e) {
      return {};
    }
  }

  set _filterOutputs(Map<String, FilterOption> value) {
    _sortFilterDisplay = _sortFilterDisplay.copyWith(filterOutputs: value);
  }

  String get category {
    try {
      return _sortFilterDisplay.category;
    } catch (e) {
      return 'all';
    }
  }

  set category(String value) {
    var displayOption = _sortFilterDisplay.displayOption;
    if (ResponsiveHelper.isTabletOrLarger(context)) {
      if (['anime', 'manga'].contains(value)) {
        displayOption = displayOption.copyWith(
          displayType: DisplayType.grid,
          displaySubType: DisplaySubType.compact,
          gridCrossAxisCount: _gridCrossAxisCount(context),
        );
      } else {
        displayOption = displayOption.copyWith(
          displayType: user.pref.defaultDisplayType,
          displaySubType: DisplaySubType.comfortable,
        );
      }
    }
    _sortFilterDisplay =
        _sortFilterDisplay.copyWith(category: value, display: displayOption);
  }

  _setDefaultSortFilterDisplay() async {
    _sortFilterDisplay = await SortFilterDisplay.fromCache(
        'searchService', 'sortFilterDisplay', _defaultSortFilterDisplay());
    _setWidgetOptions();
    _checkAutoSearch();
    if (mounted) setState(() {});
  }

  void _setWidgetOptions() {
    final superCategory = widget.category ?? 'all';
    if (superCategory.notEquals('all')) {
      category = superCategory;
    }
    _filterOutputs = widget.filterOutputs ?? {};
  }

  void _checkAutoSearch() {
    if (widget.searchQuery != null) {
      _searchController.text = widget.searchQuery!;
      if (widget.searchQuery!.startsWith("#")) {
        isSpecialQuery = true;
      }
      startInitSearch();
    }

    if (_filterOutputs.isNotEmpty) {
      _searchController.text = "";
      startInitSearch();
    }
  }

  SortFilterDisplay _defaultSortFilterDisplay() {
    final isTablet = ResponsiveHelper.isTabletOrLarger(context);
    final _cat = widget.category ?? "all";
    final isGridTarget = isTablet && ['anime', 'manga'].contains(_cat);

    return SortFilterDisplay(
      sort: SortOption(name: 'name', value: 'value'),
      displayOption: DisplayOption(
        displayType:
            isGridTarget ? DisplayType.grid : user.pref.defaultDisplayType,
        displaySubType:
            isGridTarget ? DisplaySubType.compact : DisplaySubType.comfortable,
        gridCrossAxisCount: _gridCrossAxisCount(context),
      ),
      category: _cat,
      filterOutputs: widget.filterOutputs ?? {},
    );
  }

  void startInitSearch() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      startSearch(_searchController.text, isSpecialQuery: isSpecialQuery);
    });
  }

  Future<bool> startSpecialSearch(String query,
      {bool fromCache = false}) async {
    if (rankingMap.values.contains(query)) {
      category = "anime";
      await getRankedContent(
          rankingMap.keys.elementAt(rankingMap.values.toList().indexOf(query)),
          fromCache: fromCache);
    } else if (query.contains("@")) {
      var split = query.split("@");
      if (seasonalLogic(query)) {
        category = "anime";
        await startSeasonSearch(split[0], int.parse(split[1]),
            fromCache: fromCache);
      } else if (suggestedLogic(query)) {
        category = "anime";
        await getSuggestedContent();
      } else if (genreLogic(query)) {
        category = "anime";
        await startGenreSearch(query.capitalize(), fromCache: fromCache);
      } else if (rankingMangaLogic(query)) {
        category = "manga";
        var split = query.replaceAll("#", '').split("@") ?? [];
        await getRankedContent(
            mangaRankingMap.keys
                .elementAt(mangaRankingMap.values.toList().indexOf(split[0])),
            fromCache: fromCache);
      } else
        return false;
    } else {
      return false;
    }
    return true;
  }

  bool seasonalLogic(String? query) {
    var split = query?.split("@") ?? [];
    return split.length == 2 &&
        seasonMap.containsValue(split[0]) &&
        int.tryParse(split[1]) != null &&
        split[1].length == 4;
  }

  bool suggestedLogic(String? query) {
    var split = query?.split("@") ?? [];
    return split.length == 2 &&
        split[0].equals("suggested") &&
        contentTypes.contains(split[1]);
  }

  bool rankingMangaLogic(String? query) {
    var split = query?.split("@") ?? [];
    return split.length == 2 &&
        split[1].equals("manga") &&
        mangaRankingMap.values.contains(split[0]);
  }

  bool genreLogic(String? query) {
    var split = query?.split("@") ?? ["", ""];
    var _q =
        split[0].replaceAll("_", " ").capitalizeAll()!.replaceAll(" ", "_");

    return split.length == 2 &&
        ((split[1].equals("anime") && Mal.animeGenres.values.contains(_q)) ||
            (split[1].equals("manga") && Mal.mangaGenres.values.contains(_q)));
  }

  Future<void> getSuggestedContent({bool fromCache = false}) async {
    searchResult =
        await MalUser.getContentSuggestions(fromCache: fromCache, limit: 31);
    results = searchResult?.data ?? [];
  }

  Future<void> getRankedContent(dynamic rankingType,
      {bool fromCache = true}) async {
    searchResult = await MalApi.getContentRanking(
      rankingType,
      category: category,
      limit: 31,
      fromCache: fromCache,
      fields: [MalApi.listDetailedFields],
    );
    results = searchResult?.data ?? [];
  }

  Future<void> startGenreSearch(String? query,
      {bool fromCache = true, int page = 1, bool concat = false}) async {
    var split = query?.split("@") ?? [];
    String _category = split[1];
    category = _category;
    var _q =
        split[0].replaceAll("_", " ").capitalizeAll()!.replaceAll(" ", "_");
    final id = genreIdForSearch(_category, _q);

    searchResult = await ExternalApi.getGenre(
        id: id, fromCache: fromCache, category: _category, page: page);
    if (concat) {
      if (nullOrEmpty(searchResult?.data)) {
        research = SearchStage.empty;
      } else {
        results.addAll(searchResult!.data!);
        research = SearchStage.loaded;
      }
    } else {
      results = searchResult?.data ?? [];
    }
  }

  Future<void> startSeasonSearch(String season, int year,
      {bool fromCache = true}) async {
    searchResult = await MalApi.getSeasonalAnime(
        seasonMapInverse[season.toLowerCase()]!, year,
        limit: 31, fromCache: fromCache, fields: [MalApi.listDetailedFields]);
    if (shouldUpdateContent(result: searchResult, timeinHours: 1)) {
      await startSeasonSearch(season, year, fromCache: false);
    }
    results = searchResult?.data ?? [];
  }

  int _searchId = 0;

  Future<void> startSearch(String query,
      {bool isSpecialQuery = false, bool fromCache = true}) async {
    if (stage == SearchStage.started) {
      return;
    }
    final searchId = ++_searchId;
    bool isStale() => searchId != _searchId;
    if (fromCache && user.status == AuthStatus.AUTHENTICATED) {
      fromCache = false;
    }

    if (!query.startsWith('#') && query.length >= 3) {
      HistoryData.setHistory(dataType: HistoryDataType.query, value: query);
    }

    if (_filterOutputs.isNotEmpty) {
      String q = _searchController.text;
      if (q != null && q.notEquals("")) {
        query = q;
      }
    }

    prevQuery = query;

    if (mounted)
      setState(() {
        stage = SearchStage.started;
        research = SearchStage.notstarted;
        // Keep the old results on screen when there is something to keep.
        if (!_hasPreviousResults) opacity = 0;
      });

    try {
      if (query.startsWith("#")) {
        final specialStarted =
            await startSpecialSearch(query.replaceFirst("#", ""));
        if (isStale()) return;
        if (!specialStarted) {
          stage = SearchStage.notstarted;
          return;
        }
      } else {
        SearchResult? fetched;
        if (category.equals("all")) {
          final allResult = await MalApi.searchAllCategories(query);
          if (isStale()) return;
          searchResult = allResult;
          generateAllSectionList();
          if (mounted)
            setState(() {
              stage = SearchStage.loaded;
            });
          startAnimation();
          return;
        } else if (category.equals("forum")) {
          fetched = await MalForum.getForumTopics(
              q: query,
              fromCache: fromCache,
              limit: 31,
              filters: _filterOutputs);
        } else if (category.equals("club")) {
          fetched = await MalApi.searchClubs(query);
        } else if (category.equals("user")) {
          fetched = await MalUser.searchUser(query, filters: _filterOutputs);
          handleUserSearchResult(query, fetched);
        } else if (["featured", "news"].contains(category)) {
          fetched = await HiemalApi.i.searchFeaturedArticles(
            query: query,
            category: category,
            tag: _filterOutputs['tags']?.value,
          );
        } else if (category.equals('interest_stack')) {
          fetched = await HiemalApi.i.searchInterestStacks(
            query: query,
            type: _filterOutputs['type']?.apiValues?.elementAt(
                (_filterOutputs['type']
                    ?.values
                    ?.indexOf(_filterOutputs['type']!.value!))!),
          );
        } else if (_filterOutputs.isNotEmpty ||
            externalSearchTypes.contains(category)) {
          fetched = await ExternalApi.search(query,
              category: externalTypeConv[category] ?? category,
              fromCache: true,
              filters: _filterOutputs);
        } else {
          if (int.tryParse(query) != null) {
            fetched = await MalApi.searchById(int.tryParse(query)!, category);
          } else {
            fetched = await MalApi.searchForContent(query,
                category: category,
                fromCache: fromCache,
                limit: 31,
                fields: [
                  "num_episodes,broadcast,alternative_titles,start_date,status,mean,num_list_users,genres,media_type,num_volumes,my_list_status"
                ]);
          }
        }
        if (isStale() || stage != SearchStage.started) {
          return;
        }
        searchResult = fetched;
        results = searchResult?.data ?? [];
      }
    } catch (e) {
      if (isStale()) return;
      showToast(S.current.Couldnt_connect_network);
      logHiemal(e);
    }

    if (isStale()) return;
    if (searchResult?.data != null && searchResult!.data!.isNotEmpty) {
      stage = SearchStage.loaded;
    } else {
      stage = SearchStage.empty;
    }

    startAnimation();
    if (mounted) setState(() {});
  }

  void startAnimation() {
    Future.delayed(Duration(milliseconds: 100)).then((value) => {
          if (mounted)
            setState(() {
              opacity = 1;
            })
        });
  }

  void generateAllSectionList() {
    var _data = (searchResult as AllSearchResult).allData ?? {};
    if (_data.keys.isNotEmpty) {
      allSectionSearch = _data.keys.toList();
    }
  }

  Future<void> loadMoreResults({bool fromCache = true}) async {
    try {
      var _searchResult;
      String query = _searchController.text;
      if (query.isNotBlank && genreLogic(query?.replaceFirst("#", ""))) {
        await startGenreSearch(query.replaceFirst("#", "").capitalize(),
            concat: true,
            fromCache: true,
            page: int.tryParse(searchResult?.paging?.next ?? '') ?? 1);
      } else {
        if (category.equals("forum")) {
          _searchResult = await MalForum.loadMoreForumTopics(
              page: searchResult!.paging!, fromCache: fromCache);
        } else if (category.equals("club")) {
          _searchResult = await MalApi.searchClubs(
              query, int.tryParse(searchResult!.paging!.next!) ?? 2);
        } else if (category.equals("user")) {
          _searchResult = await MalUser.searchUser(query,
              filters: _filterOutputs,
              offset: int.tryParse(searchResult!.paging!.next!) ?? 24);
        } else if (["featured", "news"].contains(category)) {
          _searchResult = await HiemalApi.i.searchFeaturedArticles(
              query: query,
              category: category,
              tag: _filterOutputs['tags']?.value,
              page: int.tryParse(searchResult!.paging!.next!) ?? 2);
        } else if (category.equals('interest_stack')) {
          _searchResult = await HiemalApi.i.searchInterestStacks(
            query: query,
            page: int.tryParse(searchResult?.paging?.next ?? '1') ?? 1,
            type: _filterOutputs['type']?.apiValues?.elementAt(
                (_filterOutputs['type']
                    ?.values
                    ?.indexOf(_filterOutputs['type']!.value!))!),
          );
        } else if (externalSearchTypes.contains(category) ||
            _filterOutputs.isNotEmpty) {
          _searchResult = await ExternalApi.search(query ?? "",
              category: externalTypeConv[category] ?? category,
              fromCache: fromCache,
              filters: _filterOutputs,
              pageNumber: int.tryParse(searchResult!.paging!.next!) ?? 1);
        } else {
          _searchResult = await MalApi.getContentListPage(searchResult!.paging!,
              fromCache: fromCache);
        }
        if (shouldUpdateContent(result: _searchResult, timeinHours: 1)) {
          loadMoreResults(fromCache: false);
          return;
        }
        if (_searchResult?.data == null) {
          research = SearchStage.empty;
        } else {
          research = SearchStage.loaded;
          results.addAll(_searchResult.data);
          searchResult = _searchResult;
        }
      }
    } catch (e) {
      logHiemal(e);
    }

    if (mounted) setState(() {});
  }

  /// Open/close the filter panel (B7 morph) and, on apply/clear paths, spin
  /// the filter toggle icon once. Transform/opacity only: the panel is a
  /// Stack overlay, so the results list never resizes and focus is untouched.
  void _setFilterOpen(bool open) {
    if (!mounted) return;
    setState(() {
      showFilter = open;
    });
  }

  void _spinFilterIcon() {
    if (!mounted || HiemalMotion.reduceMotion(context)) return;
    setState(() {
      _filterSpinTurns += 1;
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchTextListener.dispose();
    tabController.dispose();
    focusNode.dispose();
    scrollController.dispose();
    super.dispose();
  }

  void onSearch(composing, _query, _category, [bool isSpecialQuery = false]) {
    if (composing.start == -1 && composing.end == -1) {
      if (_query.trim().length <= 1) {
        if (mounted)
          setState(() {
            showBackButton = false;
            stage = SearchStage.notstarted;
          });
        return;
      }

      category = _category;

      startSearch(_query.trim(), isSpecialQuery: isSpecialQuery);
    }
  }

  void reset() {
    if (mounted)
      setState(() {
        stage = SearchStage.notstarted;
        research = SearchStage.notstarted;
        searchResult = null;
        results = [];
        _filterOutputs = {};
      });
  }

  void resetFilter() {
    if (mounted)
      setState(() {
        stage = SearchStage.notstarted;
        research = SearchStage.notstarted;
        searchResult = null;
        results = [];
      });
  }

  void leavePage(Widget newPage) {
    gotoPage(context: context, newPage: newPage);
  }

  void _onFilterChange(SortFilterDisplay option) {
    _spinFilterIcon();
    _setFilterOpen(false);
    if (_sortFilterDisplay.hasOnlyDisplayTypeChanged(option)) {
      _sortFilterDisplay = option.clone();
      _setFiltersInCache();
    } else {
      _sortFilterDisplay = option.clone();
      if (_filterOutputs.isEmpty) {
        reset();
      }
      resetFilter();
      if (_searchController.text.isNotBlank || _filterOutputs.isNotEmpty) {
        startSearch(_searchController.text);
      }
      _setFiltersInCache();
    }
  }

  void _setFiltersInCache() {
    CacheManager.instance.setValueForService(
        'searchService', 'sortFilterDisplay', jsonEncode(_sortFilterDisplay));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    if (widget.exclusiveScreen) {
      return Focus(
          canRequestFocus: false,
          onKeyEvent: _onScreenKey,
          child: Scaffold(
            backgroundColor: isDesktop ? Colors.transparent : null,
            appBar: _exclusiveAppBar(),
            body: Stack(
              children: [
                _onSearchBuild(context, AsyncSnapshot.nothing()),
                _filterSection(),
                const HiemalBelowBarFade(top: 0),
              ],
            ),
          ));
    }
    return Focus(
        canRequestFocus: false,
        onKeyEvent: _onScreenKey,
        child: WillPopWidget(
          child: Scaffold(
            backgroundColor: isDesktop ? Colors.transparent : null,
            body: Column(
              children: [
                searchbar(),
                Expanded(
                  child: Stack(
                    children: [
                      StreamBuilder<HistoryData>(
                        initialData:
                            StreamUtils.i.initalData(StreamType.search_page),
                        stream: StreamUtils.i.getStream(StreamType.search_page),
                        builder: _onSearchBuild,
                      ),
                      _filterSection(),
                      const HiemalBelowBarFade(top: 0),
                    ],
                  ),
                ),
              ],
            ),
          ),
          onWillPop: _onWillScope,
        ));
  }

  AppBar _exclusiveAppBar() {
    return AppBar(
      title: buildListHeader(),
      actions: [
        HiemalPressScale(
          child: IconButton(
            onPressed: _flipFliter,
            icon: Icon(LineIcons.filter),
          ),
        ),
        HiemalPressScale(
          child: IconButton(
            onPressed: () => _gotToFullSearch(),
            icon: Icon(Icons.search),
          ),
        ),
      ],
    );
  }

  void _gotToFullSearch() {
    gotoPage(
      context: context,
      newPage: GeneralSearchScreen(
        filterOutputs: _filterOutputs,
        category: category,
        autoFocus: false,
      ),
    );
  }

  /// There is already something on screen to keep while a new query loads.
  bool get _hasPreviousResults =>
      results.isNotEmpty || searchResult is AllSearchResult;

  Widget _onSearchBuild(BuildContext _, AsyncSnapshot<HistoryData?> sp) {
    final Widget content;
    var loading = false;
    if (stage == SearchStage.notstarted) {
      content = _streamSimilarNames(sp.data);
    } else if (stage == SearchStage.started && !_hasPreviousResults) {
      loading = true;
      content = const SizedBox.shrink();
    } else if (stage == SearchStage.started || stage == SearchStage.loaded) {
      content = showResults();
    } else {
      content = _showNoResultsFound();
    }
    return Padding(
      padding: stage == SearchStage.loaded
          ? const EdgeInsets.symmetric(horizontal: HiemalShape.padScreen)
          : EdgeInsets.zero,
      child: HiemalLoadSwap(
        loading: loading,
        skeleton: _resultsSkeleton(),
        child: content,
      ),
    );
  }

  /// Rows shaped like the result list: poster, title line, meta lines.
  /// On wide screens in grid mode, posters shaped like the poster grid.
  Widget _resultsSkeleton() {
    // displayType reads the late _sortFilterDisplay, unset on frame one.
    var isGrid = false;
    try {
      isGrid = displayType == DisplayType.grid;
    } catch (e) {}
    if (_isWideScreen && isGrid) {
      return HiemalSkeletonShimmer(
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding:
              const EdgeInsets.symmetric(horizontal: HiemalShape.padScreen),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: _widePosterMaxExtent,
            mainAxisSpacing: _wideGridSpacing,
            crossAxisSpacing: _wideGridSpacing,
            childAspectRatio: 0.62,
          ),
          itemCount: 12,
          itemBuilder: (context, index) => const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: HiemalSkeletonPoster()),
              SizedBox(height: 8),
              HiemalSkeletonLine(height: 12),
              SizedBox(height: 6),
              HiemalSkeletonLine(width: 80, height: 10),
            ],
          ),
        ),
      );
    }
    return HiemalSkeletonShimmer(
      ListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: HiemalShape.padScreen),
        itemCount: 8,
        itemBuilder: (context, index) => const HiemalSkeletonCardRow(
          leading: HiemalSkeletonPoster(width: 52, height: 72),
        ),
      ),
    );
  }

  Widget _streamSimilarNames(HistoryData? data) {
    if (!['anime', 'manga', 'all'].contains(category)) {
      return _buildHistory(data);
    }
    return StreamBuilder<String>(
      stream: _searchTextListener.stream
          .throttle(const Duration(milliseconds: 320)),
      builder: (_, snap) {
        final text = snap.data?.trim();
        if (text != null && text.isNotBlank && !text.startsWith('#')) {
          return _suggestionsSearch(text, data);
        }
        return _buildHistory(data);
      },
    );
  }

  Widget _suggestionsSearch(String text, HistoryData? data) {
    if (text.length < 2) return _buildHistory(data);
    final cats = category == 'all' ? const ['anime', 'manga'] : [category];
    return CFutureBuilder<List<_SearchSuggestion>>(
      key: ValueKey('search-suggest-$category-$text'),
      done: (snap) {
        final rows = snap.data ?? const <_SearchSuggestion>[];
        if (rows.isEmpty) return _buildHistory(data);
        return _buildHistory(data, rows);
      },
      loadingChild: _buildHistory(data),
      future: _fetchSuggestions(text, cats),
    );
  }

  Future<List<_SearchSuggestion>> _fetchSuggestions(
      String text, List<String> cats) async {
    final out = <_SearchSuggestion>[];
    for (final cat in cats) {
      try {
        final result = await MalApi.searchForContent(
          text,
          category: cat,
          limit: 5,
          fromCache: false,
          fields: [
            'id,title,main_picture,alternative_titles,mean,num_list_users,'
                'media_type,status,num_episodes,start_date,genres,my_list_status'
          ],
        );
        for (final node in result.data ?? const <BaseNode>[]) {
          out.add(_SearchSuggestion.fromNode(node, cat));
        }
      } catch (e) {
        logHiemal(e);
      }
    }
    return out.take(8).toList();
  }

  Future<bool> _onWillScope() async {
    if (showFilter) {
      _setFilterOpen(false);
      return false;
    }
    if (widget.onClose != null) {
      widget.onClose!();
      return false;
    }
    return true;
  }

  /// Desktop keys: Esc steps clear -> close filter -> pop (Enter already
  /// submits via the field), arrows move focus into/through the results.
  /// Attached to the search [focusNode] so arrows win over the single-line
  /// cursor handling, and to a wrapper [Focus] so tiles keep them after
  /// focus has left the field. No tile owns a FocusNode, so traversal is
  /// the platform [FocusScopeNode.focusInDirection] over whatever the
  /// tiles make focusable (InkWell/buttons).
  KeyEventResult _onScreenKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_searchController.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _handleEscape();
      return KeyEventResult.handled;
    }
    final direction = event.logicalKey == LogicalKeyboardKey.arrowDown
        ? TraversalDirection.down
        : event.logicalKey == LogicalKeyboardKey.arrowUp
            ? TraversalDirection.up
            : null;
    if (direction == null) return KeyEventResult.ignored;
    return FocusScope.of(context).focusInDirection(direction)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  void _handleEscape() {
    if (_searchController.text.isNotBlank) {
      _searchController.clear();
      if (isSpecialQuery && mounted) {
        setState(() {
          isSpecialQuery = false;
        });
      }
      return;
    }
    if (showFilter) {
      _setFilterOpen(false);
      return;
    }
    if (widget.onClose != null) {
      widget.onClose!();
      return;
    }
    Navigator.maybePop(context);
  }

  Widget _showNoResultsFound() {
    final content = Column(
      children: [
        const SizedBox(height: 120.0),
        if (searchResult is UserResult &&
            ((searchResult as UserResult).isUser ?? false))
          _showUserFound()
        else
          Center(
            child: Text(
              S.current.No_results_found,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13),
            ),
          ),
      ],
    );
    if (!_isWideScreen) return content;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: content,
      ),
    );
  }

  Widget _showUserFound() {
    return PlainButton(
      onPressed: () {
        showUserPage(context: context, username: prevQuery.trim());
      },
      child: Text('${S.current.User_found_as}: $prevQuery'),
    );
  }

  Widget showResults() {
    Widget _build;
    if (category.equals("all")) {
      _build = allSectionBody();
    } else {
      _build = ListView(
        padding: EdgeInsets.zero,
        children: [
          _buildResultLayout(),
          const SizedBox(height: 20),
          if (_hasLoadMore) loadMoreContent(),
          const SizedBox(height: 20),
        ],
      );
    }

    return AnimatedOpacity(
      opacity: opacity,
      child: CardTheme(
        data: CardTheme.of(context)
            .copyWith(color: HiemalPalette.of(context).drift),
        child: _build,
      ),
      duration: Duration(milliseconds: 500),
    );
  }

  Widget allSectionBody() {
    return TabBarView(
      controller: tabController,
      children: allSectionSearch.asMap().entries.map((e) {
        var _results =
            (searchResult as AllSearchResult).allData![e.value] ?? [];
        if (_results.isEmpty) {
          return Center(child: SnowEmpty(S.current.No_Content));
        } else {
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              _buildListResults(_results, e.value),
              SB.h40,
              longButton(
                  text: "${S.current.Search_for} '$prevQuery' in ${e.value}",
                  onPressed: () {
                    focusNode.canRequestFocus = false;
                    if (mounted) setState(() {});
                    gotoPage(
                        context: context,
                        newPage: GeneralSearchScreen(
                          autoFocus: false,
                          category: e.value,
                          searchQuery: prevQuery,
                          showBackButton: true,
                        ));
                  }),
              SB.h120,
            ],
          );
        }
      }).toList(),
    );
  }

  Widget buildListHeader() {
    if (!isSpecialQuery) {
      if (category.equals("forum"))
        return listHeading(S.current.Discussions);
      else if (category.equals("featured"))
        return listHeading(S.current.Featured_Articles);
      else if (category.equals("news"))
        return listHeading(S.current.News);
      else if (_filterOutputs.length == 1 &&
          (_filterOutputs['genres']?.includedOptions ?? []).length == 1 &&
          (_filterOutputs['genres']?.excludedOptions ?? []).length == 0)
        return listHeading(
            '${_filterOutputs['genres']!.includedOptions![0].replaceAll('_', ' ')} $category');
      else if (_filterOutputs.length == 1 &&
          _filterOutputs['producer']?.value != null)
        return listHeading(
            '${_filterOutputs['producer']!.value!.standardize()} $category');
      else
        return listHeading(S.current.Search_Results);
    } else {
      String query = _searchController.text;
      var ifSeason = seasonalLogic(query.replaceAll("#", "")) ?? false;
      return ifSeason
          ? seasonHeader()
          : listHeading(
              "Top ${query.replaceAll("#", "").replaceAll("@", " ").capitalizeAll()!.standardize()}");
    }
  }

  Widget _buildResultLayout() {
    switch (category) {
      case 'interest_stack':
        return InterestStackContentList(
          horizPadding: 0.0,
          shrinkWrap: true,
          interestStacks: results
              .map<InterestStack>((e) => e.content as InterestStack)
              .toList(),
          type: DisplayType.list_vert,
        );
      case "forum":
        return buildForumTopics();
      case "club":
        return ClubList(
            clubs:
                results.map<ClubHtml>((e) => e.content as ClubHtml).toList());
      case "news":
        return _buildNewsList();
      default:
        return _buildListResults(results, category);
    }
  }

  Widget _buildNewsList() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isTablet = ResponsiveHelper.isTabletOrLarger(context);
        final crossAxisCount = isTablet ? 2 : 1;

        if (isTablet) {
          return GridView.builder(
            itemCount: results.length,
            shrinkWrap: true,
            physics: NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 220,
            ),
            itemBuilder: (context, index) =>
                _buildNewsItem(context, results[index], isTablet, index),
          );
        } else {
          return ListView.builder(
            itemCount: results.length,
            shrinkWrap: true,
            physics: NeverScrollableScrollPhysics(),
            itemBuilder: (context, index) =>
                _buildNewsItem(context, results[index], isTablet, index),
          );
        }
      },
    );
  }

  Widget _buildNewsItem(
      BuildContext context, BaseNode node, bool isTablet, int index) {
    final item = node.content;
    if (item is Featured) {
      return HiemalStagger(
        index: index,
        child: HiemalPressScale(
          child: Container(
            height: isTablet ? 220 : 260,
            child: Card(
              child: InkWell(
                onTap: () {
                  var id = item.id;
                  if (id != null)
                    gotoPage(
                        context: context,
                        newPage: FeaturedScreen(
                          category: 'news',
                          featureTitle: item.title,
                          id: id,
                          imgUrl: item.mainPicture?.large,
                        ));
                },
                child: NewsTile(
                  node: item,
                  compact: true,
                  enableTagClicks: true,
                ),
              ),
            ),
          ),
        ),
      );
    }
    return SB.z;
  }

  Widget _unused() {
    return SB.z;
  }

  Widget showGridLayout() {
    if (contentTypes.contains(category) || category.equals('interest_stack'))
      return _buildResultLayout();
    return buildGridResults(results, category, scrollController, context);
  }

  Widget _buildHistory(HistoryData? data,
      [List<_SearchSuggestion>? searchNodes,
      bool showAutoCompleteProgress = false]) {
    final queryHistory = data?.queryHistory ?? [];
    final recentAnime = data?.recentAnime ?? [];
    final recentManga = data?.recentManga ?? [];
    final _searchNodes = searchNodes ?? [];

    if (_searchNodes.isNotEmpty) {
      return CustomScrollWrapper([
        const SliverWrapper(SizedBox(height: HiemalShape.gapSection)),
        _buildNodeSearch(_searchNodes),
        SB.lh60,
      ]);
    }

    return CustomScrollWrapper([
      if (showAutoCompleteProgress)
        SliverToBoxAdapter(
            child: Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 560),
          child: SB.z,
        )),
      if (queryHistory.isEmpty &&
          recentManga.isEmpty &&
          recentAnime.isEmpty &&
          _searchNodes.isEmpty)
        SliverToBoxAdapter(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 40.0),
                child: title(
                  S.current.Search_Page_Intro,
                  align: TextAlign.center,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 30.0),
                child: title(
                  '- ${S.current.or} -',
                  align: TextAlign.center,
                ),
              )
            ],
          ),
        )
      else ...[
        if (_searchNodes.isNotEmpty) ...[
          const SliverWrapper(SizedBox(height: HiemalShape.gapSection)),
          _buildNodeSearch(_searchNodes),
        ],
        if (queryHistory.isNotEmpty) ...[
          const SliverWrapper(SizedBox(height: HiemalShape.gapSection)),
          _historyHeader(
            text: S.current.History,
            onClear: () => HistoryData.setHistory(
                dataType: HistoryDataType.query, removeAll: true),
            showClear: queryHistory.isNotEmpty,
          ),
          SB.lh10,
          if (queryHistory.isNotEmpty)
            _buildSearchQueryList(queryHistory)
          else
            _sliverText(S.current.Nothing_yet),
        ],
        if (recentAnime.isNotEmpty) ...[
          const SliverWrapper(SizedBox(height: HiemalShape.gapSection)),
          _historyHeader(
            text: S.current.Recent_Anime,
            onClear: () => HistoryData.setHistory(
                dataType: HistoryDataType.anime, removeAll: true),
            showClear: recentAnime.isNotEmpty,
          ),
          SB.lh10,
          if (recentAnime.isNotEmpty)
            _buildRecentNodes(recentAnime, 'anime')
          else
            _sliverText(S.current.Nothing_yet),
        ],
        if (recentManga.isNotEmpty) ...[
          const SliverWrapper(SizedBox(height: HiemalShape.gapSection)),
          _historyHeader(
            text: S.current.Recent_Manga,
            onClear: () => HistoryData.setHistory(
                dataType: HistoryDataType.manga, removeAll: true),
            showClear: recentManga.isNotEmpty,
          ),
          SB.lh10,
          if (recentManga.isNotEmpty)
            _buildRecentNodes(recentManga, 'manga')
          else
            _sliverText(S.current.Nothing_yet),
        ]
      ],
      const SliverWrapper(SizedBox(height: HiemalShape.gapSection)),
      _historyHeader(
        text: S.current.Search_By_Season,
        onClear: () {},
        showClear: false,
      ),
      SB.lh20,
      if (ShellScope.of(context))
        const SliverToBoxAdapter(child: SeasonPicker())
      else
        SeasonalWidget(
          useSlivers: true,
        ),
      const SliverWrapper(SizedBox(height: HiemalShape.gapSection)),
      _historyHeader(
        text: 'Anime Categories',
        showClear: false,
      ),
      SB.lh20,
      SliverToBoxAdapter(
        child: AllRankingWidget(category: 'anime'),
      ),
      _historyHeader(
        text: 'Manga Categories',
        showClear: false,
      ),
      SB.lh20,
      SliverToBoxAdapter(
        child: AllRankingWidget(category: 'manga'),
      ),
      SB.lh60,
    ]);
  }

  SliverList _buildNodeSearch(List<_SearchSuggestion> nodes) {
    return SliverList.builder(
      itemBuilder: (_, index) {
        final node = nodes[index];
        return HiemalStagger(
          index: index,
          child: HiemalPressScale(
            child: ListTile(
              tileColor: HiemalPalette.of(context).drift,
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: SizedBox(
                height: 50.0,
                width: 50.0,
                child: AvatarWidget(
                  url: node.picture,
                ),
              ),
              title: Text(node.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium),
              subtitle: Text(
                node.category.toUpperCase(),
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 10,
                  letterSpacing: 1.0,
                  fontWeight: FontWeight.w600,
                  color: HiemalPalette.of(context).flurry,
                ),
              ),
              onTap: () {
                HistoryData.setHistory(
                    dataType: HistoryDataType.query, value: node.title);
                gotoPage(
                    context: context,
                    newPage: ContentDetailedScreen(
                      node: Node(
                        id: node.id,
                        mainPicture: Picture(large: node.picture),
                        title: node.title,
                      ),
                      category: node.category,
                    ));
              },
              trailing: ToolTipButton(
                message: S.current.Search,
                usePadding: true,
                onTap: () {
                  focusNode.unfocus();
                  _searchController.text = node.title;
                  startSearch(node.title);
                },
                child: const Icon(Icons.arrow_outward),
              ),
            ),
          ),
        );
      },
      itemCount: nodes.length,
    );
  }

  SliverToBoxAdapter _buildRecentNodes(List<Node> nodes, String category) {
    return SliverToBoxAdapter(
      child: Container(
        child: horizontalList(
          padding: const EdgeInsets.symmetric(horizontal: 15.0),
          items: nodes.map((e) => BaseNode(content: e)).toList(),
          category: category,
          onClose: (i) => HistoryData.setHistory(
            remove: true,
            value: nodes.elementAt(i),
            dataType: category.equals("anime")
                ? HistoryDataType.anime
                : HistoryDataType.manga,
          ),
        ),
      ),
    );
  }

  SliverToBoxAdapter _buildSearchQueryList(List<String> queryHistory) {
    final palette = HiemalPalette.of(context);
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18.0),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final q in queryHistory)
              Material(
                color: palette.snowbank,
                shape: RoundedRectangleBorder(
                  borderRadius: HiemalShape.pill,
                  side: BorderSide(color: palette.rime),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    focusNode.unfocus();
                    _searchController.text = q;
                    startSearch(q);
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 7, 6, 7),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.history, size: 14, color: palette.flurry),
                        const SizedBox(width: 6),
                        Text(
                          q,
                          style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 13,
                            color: palette.glacier,
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () => HistoryData.setHistory(
                              dataType: HistoryDataType.query,
                              value: q,
                              remove: true),
                          child: Icon(Icons.close,
                              size: 14, color: palette.flurry),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _sliverText(String text) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0),
        child: title(text),
      ),
    );
  }

  Widget _historyHeader({
    String? text,
    VoidCallback? onClear,
    required bool showClear,
  }) {
    if (ShellScope.of(context)) {
      final palette = HiemalPalette.of(context);
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 14, 0),
          child: SizedBox(
            height: 40,
            child: Row(children: [
              Expanded(
                child: Text(text ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.7,
                        color: palette.glacier)),
              ),
              if (showClear)
                TextButton(
                  onPressed: onClear,
                  style: TextButton.styleFrom(
                      foregroundColor: palette.flurry),
                  child: const Text('Clear'),
                ),
            ]),
          ),
        ),
      );
    }
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 7.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            title(text, fontSize: 18),
            if (showClear)
              ToolTipButton(
                usePadding: true,
                message: S.current.Clear_All_Desc,
                child: title(S.current.Clear_All),
                onTap: onClear!,
              )
          ],
        ),
      ),
    );
  }

  Widget seasonHeader() {
    String query = _searchController.text;
    var yearList = List.generate(64, (index) => (1960 + index).toString());
    var season = "winter", year = "2021";
    var split = query.replaceAll("#", "").split("@");
    season = split[0];
    year = split[1];
    var seasonIndex = seasonList.indexOf(season),
        yearIndex = yearList.indexOf(year);
    return Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 0),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                    child: SliderWidget(
                  itr: seasonList,
                  t: S.current.Season,
                  currItemIndex: seasonIndex,
                  width: 70,
                  horizontalPadding: 15,
                  fontSize: 16,
                  onIndexChange: (value) {
                    seasonIndex = value;
                    _searchController.text = "#" +
                        seasonList.elementAt(value) +
                        "@" +
                        yearList[yearIndex].toString();
                    isSpecialQuery = true;
                    startSearch(_searchController.text, isSpecialQuery: true);
                  },
                )),
                const SizedBox(
                  width: 0,
                ),
                Expanded(
                    child: SliderWidget(
                  itr: yearList,
                  currItemIndex: yearIndex,
                  t: S.current.Year,
                  fontSize: 19,
                  onIndexChange: (value) {
                    yearIndex = value;
                    _searchController.text = "#" +
                        seasonList.elementAt(seasonIndex) +
                        "@" +
                        yearList[value].toString();
                    isSpecialQuery = true;
                    startSearch(_searchController.text, isSpecialQuery: true);
                  },
                )),
              ],
            ),
          ],
        ));
  }

  Widget listHeading(String _title) {
    return conditional(
      on: !widget.exclusiveScreen,
      parent: (child) => Center(child: child),
      child: title(_title, opacity: 1, fontSize: 22),
    );
  }

  Widget buildForumTopics() {
    return ForumTopicsList(
      padding: EdgeInsets.zero,
      topics: results as List<ForumTopicsData>,
    );
  }

  Widget _buildListResults(List<BaseNode>? _results, String _category) {
    if (_results == null || _results.isEmpty) return SB.z;
    Widget build;
    if (contentTypes.contains(_category)) {
      build = _contentTypesList(_category, _results);
    } else {
      build = _contentList(_category, _results);
    }
    return CustomScrollWrapper(
      [build],
      shrink: true,
    );
  }

  Widget _contentList(String _category, List<BaseNode> _results) {
    return ContentListWidget(
      category: _category,
      contentList: _results,
      displayType: DisplayType.list_vert,
      showIndex: false,
      showEdit: false,
      updateCacheOnEdit: true,
      showBackgroundImage: false,
      showStatus: false,
      padding: EdgeInsets.only(top: 0),
      onContentUpdate: () {},
      aspectRatio: 2.35,
      imageAspectRatio: .6,
    );
  }

  Widget _contentTypesList(String _category, List<BaseNode> _results) {
    var displayOption = _sortFilterDisplay;
    if (category.equals('all') && ResponsiveHelper.isTabletOrLarger(context)) {
      displayOption = displayOption.copyWith(
          display: displayOption.displayOption.copyWith(
        displayType: DisplayType.grid,
        displaySubType: DisplaySubType.compact,
        gridCrossAxisCount: _gridCrossAxisCount(context),
      ));
    }
    if (displayOption.displayOption.displayType == DisplayType.grid) {
      final grid = posterGrid(context, MediaQuery.sizeOf(context).width - 40,
          displayOption.displayOption);
      displayOption = displayOption.copyWith(
          display: displayOption.displayOption.copyWith(
              gridCrossAxisCount: grid.columns, gridHeight: grid.rowHeight));
    }
    return ContentListWithDisplayType(
      category: _category,
      items: _results,
      sortFilterDisplay: displayOption,
      showIndex: true,
      showEdit: true,
      updateCacheOnEdit: true,
      showStatus: true,
    );
  }

  Widget loadMoreContent() {
    final palette = HiemalPalette.of(context);
    return Container(
      height: 48,
      child: Center(
        child: (research == SearchStage.notstarted ||
                research == SearchStage.loaded)
            ? Container(
                width: double.infinity,
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: HiemalPressable(
                  onTap: () {
                    if (mounted)
                      setState(() {
                        research = SearchStage.started;
                      });
                    loadMoreResults();
                  },
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: palette.snowbank,
                      borderRadius: HiemalShape.pill,
                    ),
                    child: Text(
                      S.current.Load_More,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: palette.glacier,
                      ),
                    ),
                  ),
                ),
              )
            : research == SearchStage.started
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: HiemalSkeletonShimmer(
                      HiemalSkeletonBox(
                        height: 48,
                        width: double.infinity,
                        radius: HiemalShape.radiusPill,
                      ),
                    ),
                  )
                : Container(
                    width: double.infinity,
                    child: Text(
                      S.current.No_More_found,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
      ),
    );
  }

  /// Caps the search field at 720dp centered on >=840dp screens instead
  /// of stretching it edge to edge; narrower screens keep the full row.
  Widget _capSearchField(Widget child) {
    if (MediaQuery.sizeOf(context).width < 840) return child;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: child,
      ),
    );
  }

  Widget searchbar() {
    final palette = HiemalPalette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        AnimatedContainer(
          width: double.infinity,
          curve: Curves.easeIn,
          duration: Duration(milliseconds: 300),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(0),
          ),
          child: Material(
            color: palette.frost,
            child: Padding(
              padding: EdgeInsets.only(
                  top: MediaQuery.viewPaddingOf(context).top + 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _capSearchField(ListenableBuilder(
                      listenable: focusNode,
                      builder: (_, child) => AnimatedContainer(
                        height: 56,
                        duration: HiemalMotion.reduceMotion(context)
                            ? Duration.zero
                            : HiemalMotion.micro,
                        curve: HiemalMotion.air,
                        decoration: BoxDecoration(
                          color: palette.drift,
                          borderRadius: HiemalShape.tile,
                          border: Border.all(
                            color: focusNode.hasFocus
                                ? palette.ice
                                : palette.rimeStrong,
                            width: focusNode.hasFocus ? 1.5 : 1,
                          ),
                        ),
                        child: child,
                      ),
                      child: Row(
                        children: [
                          _buildSearchLeading(),
                          if (isSpecialQuery) _buildSpecialQueryTag(),
                          _buildSearchFormField(),
                          _buildFilter(),
                        ],
                      ),
                    )),
                  ),
                  if (category.equals("all") &&
                      stage == SearchStage.loaded) ...[
                    const SizedBox(height: 16),
                    allSectionsHeader(),
                  ],
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Container _buildSpecialQueryTag() {
    final palette = HiemalPalette.of(context);
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: palette.snowbank,
        borderRadius: HiemalShape.pill,
      ),
      child: Center(
        child: Text(
          'SPECIAL',
          style: TextStyle(
              fontFamily: 'Geist',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: palette.glacier),
        ),
      ),
    );
  }

  Widget _buildSearchLeading() {
    return StreamBuilder<String>(
      stream: _searchTextListener.stream,
      builder: (context, snapshot) {
        return HiemalPressScale(
          child: IconButton(
            iconSize: 22,
            color: HiemalPalette.of(context).flurry,
            onPressed: () {
              if (snapshot.data != null && snapshot.data!.isNotBlank) {
                _searchController.clear();
                if (isSpecialQuery && mounted) {
                  setState(() {
                    isSpecialQuery = false;
                  });
                }
              } else if (!ShellScope.of(context)) {
                if (widget.onClose != null) {
                  widget.onClose!();
                  return;
                }
                Navigator.pop(context);
              }
            },
            icon: Icon(snapshot.data != null && snapshot.data!.isNotBlank
                ? Icons.clear
                // On desktop the way back is in the title bar.
                : ShellScope.of(context)
                    ? Icons.search
                    : Icons.arrow_back),
          ),
        );
      },
    );
  }

  Flexible _buildSearchFormField() {
    final palette = HiemalPalette.of(context);
    final style = TextStyle(
        fontFamily: 'Geist',
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: palette.glacier);
    return Flexible(
      child: Container(
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: 10),
        child: TextFormField(
          focusNode: focusNode,
          autofocus: false,
          controller: _searchController,
          onFieldSubmitted: (value) {
            if (value.isBlank) {
              return;
            }
            _setFilterOpen(false);
            // Drop the stage lock but keep the previous results on screen
            // until the new ones arrive.
            if (mounted)
              setState(() {
                stage = SearchStage.notstarted;
                research = SearchStage.notstarted;
              });
            startSearch(value);
          },
          onChanged: (value) {
            _onFieldValueChange(value);
          },
          onTap: () {},
          style: style,
          decoration: InputDecoration(
            filled: false,
            hintStyle: style.copyWith(color: palette.flurry),
            contentPadding: EdgeInsets.zero,
            hintText: '${S.current.Search} $category',
            disabledBorder: OutlineInputBorder(borderSide: BorderSide.none),
            border: OutlineInputBorder(borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderSide: BorderSide.none),
            errorBorder: OutlineInputBorder(borderSide: BorderSide.none),
          ),
        ),
      ),
    );
  }

  void _onFieldValueChange(String value) {
    if (value != "" && value.trim().notEquals("")) {
      if (value.startsWith("#")) {
        if (!isSpecialQuery) {
          if (mounted)
            setState(() {
              isSpecialQuery = true;
            });
        }
      } else {
        if (isSpecialQuery) {
          if (mounted)
            setState(() {
              isSpecialQuery = false;
            });
        }
      }
    } else {
      if (mounted && stage != SearchStage.notstarted)
        setState(() {
          stage = SearchStage.notstarted;
        });
    }
  }

  void _onCategorySelect(String value) {
    if (prevQuery.isBlank) {
      category = value;
      reset();
    } else {
      if (prevQuery.notEquals(_searchController.text)) {
        return;
      }
      gotoPage(
        context: context,
        newPage: GeneralSearchScreen(
          category: value,
          autoFocus: false,
          searchQuery: prevQuery,
        ),
      );
    }
  }

  Widget allSectionsHeader() {
    final palette = HiemalPalette.of(context);
    // Scrollable chips: horizontal edge fades instead of hard clipping.
    return HiemalFadeStrip(
      child: TabBar(
        dividerHeight: 0,
        indicatorWeight: 0,
        indicator: const BoxDecoration(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        controller: tabController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        tabs: List.generate(
            allSectionSearch.length,
            (index) => Tab(
                  height: 36,
                  child: ListenableBuilder(
                    listenable: tabController,
                    builder: (_, child) {
                      final selected = tabController.index == index;
                      return Container(
                        height: 36,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: selected ? palette.snowbank : palette.drift,
                          borderRadius: HiemalShape.pill,
                          border: Border.all(
                            color: selected ? palette.ice : palette.rimeStrong,
                            width: selected ? 1.5 : 1,
                          ),
                        ),
                        child: child,
                      );
                    },
                    child: Text(allSectionSearch[index].toUpperCase(),
                        style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: palette.glacier)),
                  ),
                )),
      ),
    );
  }

  /// B7 morph: the panel (previously an inline ExpandedSection height
  /// animation in this Stack) now slides up by the fade's 36dp tail and
  /// fades in under [HiemalBelowBarFade] — transform/opacity only, so the
  /// results list underneath never changes size and focus is untouched.
  /// Chips inside [SortFilterPopup] enter as one staggered unit (their rows
  /// live in that widget, outside this file). Reduced motion: instant.
  Widget _filterSection() {
    try {
      Widget child = Container(
        width: double.infinity,
        child: SortFilterPopup(
          sortFilterDisplay: _sortFilterDisplay,
          onSortFilterChange: _onFilterChange,
          showText: category.equals("featured"),
          additional: S.current.Tags_unApplied,
          independent: false,
          sortFilterOptions: SortFilterOptions(
            sortOptions: [],
            filterOptions: isSpecialQuery
                ? []
                : _removeExclusiveFilters(getFilterOptions()),
            displayOptions: _getDisplayOptions(),
            categories:
                (widget.exclusiveScreen || isSpecialQuery) ? [] : searchTypes,
          ),
          onCategoryChange: (value) {
            _onCategorySelect(value);
          },
          onClose: () => _setFilterOpen(false),
        ),
      );
      if (_isWideScreen) {
        child = Align(
          alignment: Alignment.topRight,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: child,
          ),
        );
      }
      return FilterMorphPanel(open: showFilter, child: child);
    } catch (e) {
      return SB.z;
    }
  }

  List<SelectDisplayOption> _getDisplayOptions() {
    switch (category) {
      case 'anime':
      case 'manga':
        return SortFilterOptions.getDisplayOptions(category: category);
      default:
        return [];
    }
  }

  Widget _buildFilter() {
    return HiemalPressScale(
      child: IconButton(
        onPressed: _flipFliter,
        tooltip: S.current.Filter,
        iconSize: 22,
        color: HiemalPalette.of(context).flurry,
        // One 400ms snowflake-style rotation on tap (see
        // SnowflakeRefreshIndicator in homepage.dart), never looping.
        // Glyph kept: getFilterIcon encodes the active-filter count.
        icon: AnimatedRotation(
          turns: _filterSpinTurns,
          duration: HiemalMotion.reduceMotion(context)
              ? Duration.zero
              : const Duration(milliseconds: 400),
          curve: HiemalMotion.air,
          child: Icon(getFilterIcon(_filterOutputs.keys)),
        ),
      ),
    );
  }

  void _flipFliter() {
    _spinFilterIcon();
    _setFilterOpen(!showFilter);
  }

  List<FilterOption> _removeExclusiveFilters(List<FilterOption> filters) {
    if (!widget.exclusiveScreen) return filters;
    return filters.map((element) {
      var filterOutputs = _filterOutputs;
      if (filterOutputs.length == 1) {
        if (element.apiFieldName == filterOutputs.values.first.apiFieldName) {
          final clone = element.clone();
          clone.hideOption = true;
          return clone;
        }
      }
      return element;
    }).toList();
  }

  List<FilterOption> getFilterOptions() {
    switch (category) {
      case "anime":
        return CustomFilters.animeFilters;
      case "manga":
        return CustomFilters.mangaFilters;
      case "forum":
        return CustomFilters.forumFilters;
      case "user":
        return CustomFilters.userFilters;
      case "featured":
        return CustomFilters.featuredFilters;
      case "news":
        return CustomFilters.newsFilters;
      case 'interest_stack':
        return CustomFilters.interestStackFilters;
      default:
        return [];
    }
  }

  void handleUserSearchResult(String _query, SearchResult? searchResult) {
    if (searchResult is UserResult && (searchResult.isUser ?? false)) {
      showUserPage(context: context, username: _query.trim());
    }
  }
}

/// B7 filter morph: slides up by the fade's 36dp tail and fades in under
/// [HiemalBelowBarFade] — transform/opacity only, never layout size, so the
/// content underneath never resizes and focus is untouched. The child
/// enters as one staggered unit ([HiemalStagger] index 0); chip rows inside
/// the child keep their own layout. Reduced motion: instant show/hide.
class FilterMorphPanel extends StatefulWidget {
  const FilterMorphPanel({super.key, required this.open, required this.child});

  final bool open;
  final Widget child;

  @override
  State<FilterMorphPanel> createState() => _FilterMorphPanelState();
}

class _FilterMorphPanelState extends State<FilterMorphPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _anim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: HiemalMotion.sheetSettle,
      value: widget.open ? 1 : 0,
    );
    _anim = CurvedAnimation(
      parent: _controller,
      curve: HiemalMotion.enter,
      reverseCurve: HiemalMotion.air,
    );
  }

  @override
  void didUpdateWidget(FilterMorphPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.open == widget.open) return;
    if (HiemalMotion.reduceMotion(context)) {
      _controller.value = widget.open ? 1 : 0;
    } else if (widget.open) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      child: widget.child,
      builder: (context, child) {
        final t = _anim.value;
        if (t <= 0) return const SizedBox.shrink();
        return IgnorePointer(
          ignoring: !widget.open,
          child: Transform.translate(
            offset: Offset(0, HiemalFadeStrip.defaultTail * (1 - t)),
            child: HiemalFadeBlur(
              animation: _anim,
              child: HiemalStagger(index: 0, child: child!),
            ),
          ),
        );
      },
    );
  }
}

class CustomFilters {
  static final genresMangaFilter = FilterOption(
    fieldName: S.current.Genre_Include_Exclude,
    type: FilterType.multiple,
    apiFieldName: "genres",
    excludeFieldName: "genres_exclude",
    modalField: 'genres',
    desc: S.current.Genre_Include_Exclude_desc,
    apiValues: Mal.mangaGenres.keys.toList(),
    values: Mal.mangaGenres.values.toList(),
  );
  static final genresAnimeFilter = FilterOption(
    fieldName: S.current.Genre_Include_Exclude,
    type: FilterType.multiple,
    apiFieldName: "genres",
    modalField: "genres",
    excludeFieldName: "genres_exclude",
    desc: S.current.Genre_Include_Exclude_desc_v2,
    apiValues: Mal.animeGenres.keys.toList(),
    values: Mal.animeGenres.values.toList(),
  );
  static final animeStudiosFilter = FilterOption(
      fieldName: "Producer",
      type: FilterType.select,
      desc: "Producer",
      apiFieldName: "producer",
      modalField: "studios",
      apiValues: Mal.animeStudios.keys.toList(),
      values: Mal.animeStudios.values.toList());

  static final mangaMagazinesFilter = FilterOption(
      fieldName: "Magazines",
      type: FilterType.select,
      desc: "Magazines",
      apiFieldName: "magazines",
      apiValues: Mal.mangaMagazines.keys.toList(),
      values: Mal.mangaMagazines.values.toList());
  static final animeTypeFilter = FilterOption(
      fieldName: "Anime Type",
      type: FilterType.select,
      desc: S.current.Filter_type_of_results_anime,
      apiFieldName: "type",
      modalField: "media_type",
      values: enumList(AnimeType.values));

  static List<FilterOption> get forumFilters {
    return [
      FilterOption(
          fieldName: "Board",
          type: FilterType.select,
          desc: S.current.Select_either_Board_or_Sub_Board,
          apiFieldName: "board_id",
          mutualExclusive: "subboard_id",
          apiValues: ForumConstants.boards.keys.toList(),
          values: ForumConstants.boards.values.toList()),
      FilterOption(
          fieldName: "SubBoard",
          type: FilterType.select,
          desc: S.current.Select_either_Board_or_Sub_Board,
          apiFieldName: "subboard_id",
          mutualExclusive: "board_id",
          apiValues: ForumConstants.subBoards.keys.toList(),
          values: ForumConstants.subBoards.values.toList()),
      FilterOption(
          fieldName: "Topic Username",
          type: FilterType.equal,
          desc: S.current.Topic_Username_desc,
          apiFieldName: "topic_user_name"),
      FilterOption(
          fieldName: "Username",
          type: FilterType.equal,
          desc: S.current.Any_Username,
          apiFieldName: "user_name"),
    ];
  }

  static List<FilterOption> get mangaFilters {
    return [
      FilterOption(
          fieldName: "Manga Type",
          type: FilterType.select,
          apiFieldName: "type",
          modalField: 'media_type',
          desc: S.current.Filter_type_of_results,
          values: mangaTypeMap.values.toList()),
      FilterOption(
          fieldName: "Manga Status",
          type: FilterType.select,
          apiFieldName: "status",
          modalField: 'status',
          desc: S.current.Filter_status_of_results,
          values: mangaStatusMap.values.toList()),
      genresMangaFilter,
      FilterOption(
          fieldName: S.current.Order_by,
          type: FilterType.select,
          apiFieldName: "order_by",
          desc: S.current.Order_results_property,
          values: mangaOrderType.values.toList()),
      FilterOption(
          fieldName: S.current.Sort_By,
          type: FilterType.select,
          dependent: "order_by",
          apiFieldName: "sort",
          desc: S.current.Sort_Order_by,
          apiValues: enumList(sortTypeMap.keys.toList()),
          values: sortTypeMap.values.toList()),
      FilterOption(
          fieldName: "Score",
          type: FilterType.select,
          apiFieldName: "score",
          modalField: "mean",
          desc: S.current.Filter_score_of_results,
          apiValues:
              List.generate(9, (i) => (i + 1).toString()).reversed.toList(),
          values: List.generate(9, (i) => (i + 1).toString() + "+")
              .reversed
              .toList()),
      FilterOption(
          fieldName: S.current.Start_Date,
          type: FilterType.date,
          apiFieldName: "start_date",
          modalField: "start_date",
          desc: S.current.Filter_start_date_of_results),
      FilterOption(
          fieldName: S.current.End_Date,
          type: FilterType.date,
          apiFieldName: "end_date",
          modalField: "end_date",
          desc: S.current.Filter_end_date_of_results),
      mangaMagazinesFilter,
      FilterOption(
          fieldName: S.current.Starting_With,
          type: FilterType.select,
          apiFieldName: "letter",
          modalField: "title",
          desc: S.current.Starting_with_manga,
          values: List.generate(26, (i) => String.fromCharCode(i + 65))),
    ];
  }

  static List<FilterOption> get animeFilters {
    return [
      animeTypeFilter,
      FilterOption(
          fieldName: "Anime Status",
          type: FilterType.select,
          apiFieldName: "status",
          modalField: 'status',
          desc: S.current.Filter_status_of_results,
          values: externalAnimeStatusMap.values.toList()),
      FilterOption(
          fieldName: "Rated",
          type: FilterType.select,
          apiFieldName: "rating",
          modalField: 'rating',
          desc: S.current.Filter_age_rating_of_results,
          apiValues: enumList(ratedMap.keys.toList()),
          values: user.pref.nsfw
              ? ratedMap.values.toList()
              : ratedMapSFW.values.toList()),
      genresAnimeFilter,
      FilterOption(
          fieldName: S.current.Order_by,
          type: FilterType.select,
          apiFieldName: "order_by",
          desc: S.current.Order_results_property,
          values: animeOrderType.values.toList()),
      FilterOption(
          fieldName: S.current.Sort_By,
          type: FilterType.select,
          dependent: "order_by",
          apiFieldName: "sort",
          desc: S.current.Sort_Order_by,
          apiValues: enumList(sortTypeMap.keys.toList()),
          values: sortTypeMap.values.toList()),
      FilterOption(
          fieldName: "Score",
          type: FilterType.select,
          apiFieldName: "score",
          modalField: 'mean',
          desc: S.current.Filter_score_of_results,
          apiValues:
              List.generate(9, (i) => (i + 1).toString()).reversed.toList(),
          values: List.generate(9, (i) => (i + 1).toString() + "+")
              .reversed
              .toList()),
      FilterOption(
          fieldName: S.current.Start_Date,
          type: FilterType.date,
          apiFieldName: "start_date",
          modalField: "start_date",
          desc: S.current.Filter_start_date_of_results),
      FilterOption(
          fieldName: S.current.End_Date,
          type: FilterType.date,
          apiFieldName: "end_date",
          modalField: "end_date",
          desc: S.current.Filter_end_date_of_results),
      animeStudiosFilter,
      FilterOption(
          fieldName: S.current.Starting_With,
          type: FilterType.select,
          apiFieldName: "letter",
          modalField: "title",
          desc: S.current.Starting_with_anime,
          values: List.generate(26, (i) => String.fromCharCode(i + 65))),
    ];
  }

  static List<FilterOption> get userFilters => [
        FilterOption(
            fieldName: S.current.Location,
            type: FilterType.equal,
            desc: "Ex: California",
            apiFieldName: "loc"),
        FilterOption(
            fieldName: S.current.Age_low,
            type: FilterType.equal,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            desc: "Ex: 18",
            apiFieldName: "agelow"),
        FilterOption(
            fieldName: S.current.Age_high,
            type: FilterType.equal,
            keyboardType: TextInputType.number,
            desc: "Ex: 24",
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            apiFieldName: "agehigh"),
        FilterOption(
            fieldName: S.current.Gender,
            type: FilterType.select,
            desc: S.current.Gender_desc,
            apiFieldName: "g",
            apiValues: [0, 1, 2, 3],
            values: ["Don't care", "Male", "Female", "Non-Binary"]),
      ];

  static final featuredFilters = [
    FilterOption(
      fieldName: S.current.Tags,
      type: FilterType.select,
      apiValues: ForumConstants.tags.keys.toList(),
      values: ForumConstants.tags.values.toList(),
      apiFieldName: "tags",
      desc: S.current.Featured_Tags_desc,
    )
  ];

  static final newsFilters = [
    FilterOption(
      fieldName: S.current.Tags,
      type: FilterType.single_list,
      singleList: ForumConstants.newsTags,
      apiFieldName: "tags",
      desc: S.current.News_Tags_desc,
    ),
  ];

  static final interestStackFilters = <FilterOption>[
    FilterOption(
      fieldName: S.current.Type,
      type: FilterType.select,
      apiValues: [null, 'anime', 'manga', 'myanimelist'],
      values: ['All', 'Anime', 'Manga', 'MyAnimeList'],
      apiFieldName: "type",
      desc: S.current.Interest_Stack_Type_Desc,
    ),
  ];
}

enum DisplayType { list_vert, grid, list_horiz }

enum DisplaySubType { compact, comfortable, cover_only_grid, spacious, custom }
