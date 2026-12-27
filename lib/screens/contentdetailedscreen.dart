import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/api/external_api.dart';
import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/cache/history_data.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/animedetailed/adaptations.dart';
import 'package:hiemal/pages/animedetailed/animecharacterwidget.dart';
import 'package:hiemal/pages/animedetailed/animeforums.dart';
import 'package:hiemal/pages/animedetailed/animepictures.dart';
import 'package:hiemal/pages/animedetailed/animestatisticswidget.dart';
import 'package:hiemal/pages/animedetailed/articlepage.dart';
import 'package:hiemal/pages/animedetailed/intereststackwidget.dart';
import 'package:hiemal/pages/animedetailed/media_platforms.dart';
import 'package:hiemal/pages/animedetailed/recommanimewidget.dart';
import 'package:hiemal/pages/animedetailed/relatedanimewidget.dart';
import 'package:hiemal/pages/animedetailed/reviewpage.dart';
import 'package:hiemal/pages/animedetailed/scorestatisticswidget.dart';
import 'package:hiemal/pages/animedetailed/synopsiswidget.dart';
import 'package:hiemal/pages/animedetailed/videoswidget.dart';
import 'package:hiemal/pages/settings/anime_manga_settings.dart';
import 'package:hiemal/screens/forumtopicsscreen.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/screens/moreinfo.dart';
import 'package:hiemal/screens/plainscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/anime_manga_tab_pref.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/center_section.dart';
import 'package:hiemal/util/image_decode.dart';
import 'package:hiemal/util/pathutils.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/autosize_copy_text.dart';
import 'package:hiemal/widgets/background.dart';
import 'package:hiemal/widgets/common/image_preview.dart';
import 'package:hiemal/widgets/common/share_builder.dart';
import 'package:hiemal/widgets/customappbar.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/hiemal/ambient_artwork_backdrop.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/widgets/home/animecard.dart'
    show FrostCollapseArtwork, posterHero, posterSkeleton;
import 'package:hiemal/widgets/home/bookmarks_widget.dart';
import 'package:hiemal/widgets/loading/expandedwidget.dart';
import 'package:hiemal/widgets/loading/skeleton.dart';
import 'package:hiemal/widgets/slivers.dart';
import 'package:hiemal/widgets/user/contenteditwidget.dart';
import 'package:hiemal/widgets/will_pop_widget.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/widgets/shell/detail_header.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:hiemal/util/responsive_helper.dart';
import 'package:hiemal/widgets/common/adaptive_layout.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

import '../constant.dart';

enum TitleLang { en, ja, ro }

class VisibleSection {
  final String title;
  final Widget child;
  final skipTitle;
  final bool isTab;
  final VoidCallback? onViewAll;
  final Widget? additionalWidget;

  VisibleSection(
    this.title,
    this.child, {
    this.isTab = true,
    this.onViewAll,
    this.skipTitle = false,
    this.additionalWidget,
  });
}

class ContentDetailedScreen extends StatefulWidget {
  final Node? node;
  final int? id;
  final String category;
  final VoidCallback? onUpdateList;
  final String? heroTag;

  ContentDetailedScreen({
    this.node,
    this.id,
    this.category = "anime",
    this.onUpdateList,
    this.heroTag,
  });

  @override
  _ContentDetailedScreenState createState() => _ContentDetailedScreenState();
}

class _ContentDetailedScreenState extends State<ContentDetailedScreen>
    with TickerProviderStateMixin {
  int pageIndex = 0;
  bool transition = false;
  bool showPromo = true;
  static const _detailLoadTimeout = Duration(seconds: 30);
  // Discovery-pattern chrome: a static 56dp toolbar over a pinned tab strip,
  // both on continuous frost. Nothing here is collapse-driven, so no
  // scroll-offset rect can lag behind the content it must cover.
  static const _phoneToolbarHeight = kToolbarHeight;
  static const _phoneArtReveal = 48.0;
  // 192 poster + 12 top pad + 12 bottom pad inside the sheet.
  static const _phoneSheetBaseHeight = 216.0;
  bool isCacheRefreshed = false;
  bool isContentLoaded = false;
  bool cacheRefreshFailed = false;
  bool showAdvancedEdit = false;
  bool isAnime = true;
  TitleLang titleLang = TitleLang.ro;
  dynamic contentDetailed;
  AnimeDetailedHtml? animeDetailedHtml;
  ExternalAnimeVideo? externalAnimeVideo;
  ForumTopicsHtml? forumTopicsHtml;
  late StreamListener<bool> fabListener;
  late Stream<bool> fabIsVisible;
  TabController? _tabController;
  AutoScrollController? _autoScrollController;
  // B1: 0 = header expanded → 1 = art reveal scrolled away under the pinned
  // toolbar. Drives only the artwork crossfade (see FrostCollapseArtwork).
  final ValueNotifier<double> _headerCollapse = ValueNotifier(0);
  NumberFormat userCountFormat =
      NumberFormat.currency(decimalDigits: 0, name: "");
  NumberFormat ratingFormat = NumberFormat.currency(name: "");
  int pageSelected = 0;
  String? promoVideoUrl;
  var visibleSections = <VisibleSection>[];
  var visibleTabSections = <String>[];

  ScrollController bodyHeaderController = new ScrollController();
  int episodesPage = 1;
  bool showContentEdit = false;
  final GlobalKey _listKey = GlobalKey();
  List<GlobalKey> _globalKeys = [];
  ScheduleData? _scheduleData;
  double get _leftPanelWidth {
    final screenWidth = MediaQuery.of(context).size.width;
    // Default starting width logic
    return switch (_screenSize) {
      ScreenSize.medium => screenWidth * 0.40,
      ScreenSize.expanded => screenWidth * 0.35,
      ScreenSize.large => 450.0,
      ScreenSize.extraLarge => 500.0,
      _ => screenWidth,
    };
  }

  // The user-resized width; a notifier so dragging only relayouts the panes
  // instead of rebuilding the whole screen.
  final ValueNotifier<double?> _userDefinedLeftPanelWidth = ValueNotifier(null);

  double get _maxLeftPanelWidth {
    return switch (_screenSize) {
      ScreenSize.medium => 350.0,
      ScreenSize.expanded => 550.0,
      _ => 650.0,
    };
  }

  double get _minLeftPanelWidth => 300.0;
  // Tablet detection and responsive values
  ScreenSize get _screenSize => ResponsiveHelper.getScreenSize(context);

  // Compatibility getters (keeping these to avoid rewriting entire file logic for now)
  bool get _isTablet => ResponsiveHelper.isTabletOrLarger(context);
  bool get _isPhone => ResponsiveHelper.isCompact(context);

  double get horizPadding => ResponsiveHelper.getHorizontalPadding(context);

  int get _id => (widget.node != null ? widget.node!.id : widget.id)!;

  String get _title =>
      widget.node?.title != null ? widget.node?.title : contentDetailed?.title;

  @override
  void initState() {
    super.initState();
    isAnime = widget.category.equals("anime");
    titleLang = user.pref.preferredAnimeTitle;
    _autoScrollController = AutoScrollController();
    _autoScrollController?.addListener(_syncTabWithScroll);
    _autoScrollController?.addListener(_syncHeaderCollapse);
    _addFabListener();
    Future.delayed(Duration.zero).then((_) {
      getPageContent();
    });
  }

  void _syncHeaderCollapse() {
    final position = _autoScrollController?.position;
    if (position == null || !position.hasContentDimensions) return;
    final f = (position.pixels / _phoneArtReveal).clamp(0.0, 1.0);
    // Quantised to 50 steps so a scroll frame rebuilds the (cheap, cached)
    // artwork opacity at most 50 times across the whole collapse.
    final q = (f * 50).round() / 50;
    if (q != _headerCollapse.value) _headerCollapse.value = q;
  }

  void _addFabListener() {
    fabListener = StreamListener<bool>(true);
    fabIsVisible = fabListener.stream;
    _autoScrollController?.addListener(() {
      fabListener.update(_autoScrollController!.position.userScrollDirection ==
          ScrollDirection.forward);
    });
  }

  _setHistory() {
    final node = contentDetailed;
    if (node != null &&
        node.id != null &&
        node.title != null &&
        node.mainPicture != null)
      HistoryData.setHistory(
        dataType: isAnime ? HistoryDataType.anime : HistoryDataType.manga,
        value: node,
      );
  }

  getPageContent() {
    cacheRefreshFailed = false;
    getMalApiContent();
    getMalApiHtmlContent();
    getExternalVideos();
    if (user.status != AuthStatus.AUTHENTICATED) {
      isCacheRefreshed = true;
    }
  }

  void _retryLoad() {
    if (!mounted) return;
    setState(() {
      cacheRefreshFailed = false;
    });
    getPageContent();
  }

  void _onLoadFailed() {
    cacheRefreshFailed = true;
    if (mounted) setState(() {});
  }

  Future<void> getMalApiContent() async {
    try {
      final details = await (widget.category.equals('anime')
              ? MalApi.getAnimeDetails(_id)
              : MalApi.getMangaDetails(_id))
          .timeout(_detailLoadTimeout);
      if (details.id == null) {
        _onLoadFailed();
        return;
      }
      contentDetailed = details;
    } catch (e) {
      logHiemal(e);
      _onLoadFailed();
      return;
    }
    await _setScheduleData();
    setStatus();
    updateVisibleSections();
    _setHistory();
  }

  Future<void> _setScheduleData() async {
    try {
      _scheduleData = (await HiemalApi.i.scheduleForMalIds)[_id];
    } catch (e) {
      logHiemal(e);
    }
  }

  Future<void> getMalApiHtmlContent() async {
    try {
      animeDetailedHtml =
          (await HiemalApi.i.getContent(widget.category, _id, htmlOnly: true))
              .html;
      updateVisibleSections();
    } catch (e) {
      logHiemal(e);
    }
  }

  Future<void> getExternalVideos() async {
    try {
      externalAnimeVideo = await ExternalApi.getAnimeVideos(_id);
      updateVisibleSections();
    } catch (e) {
      logHiemal(e);
    }
  }

  Widget get _loadFailedBody {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              S.current.Error_Loading_Content,
              textAlign: TextAlign.center,
            ),
            TextButton(
              onPressed: _retryLoad,
              child: Text(S.current.refresh),
            ),
          ],
        ),
      ),
    );
  }

  void updateVisibleSections() {
    if (!mounted) return;
    visibleSections = widget.category.equals("anime")
        ? _animeVisibleSections
        : widget.category.equals("manga")
            ? _mangaVisibleSections
            : [];
    visibleTabSections =
        visibleSections.where((e) => e.isTab).map((e) => e.title).toList();
    final previousTabController = _tabController;
    _tabController = TabController(
        length: visibleTabSections.length, vsync: this, initialIndex: 0);
    if (previousTabController != null) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => previousTabController.dispose());
    }
    _globalKeys = List.generate(
      visibleSections.length,
      (index) => GlobalKey(debugLabel: index.toString()),
    );
    if (mounted) setState(() {});
  }

  void _syncTabWithScroll() {
    if (_tabController != null) {
      _tabController!.index = _getCenterItemIndex();
    }
  }

  setStatus() {
    if (user.status == AuthStatus.AUTHENTICATED &&
        contentDetailed != null &&
        mounted) {
      setState(() {
        isCacheRefreshed = true;
      });
    }
  }

  @override
  void dispose() {
    super.dispose();
    _autoScrollController?.removeListener(_syncTabWithScroll);
    _autoScrollController?.removeListener(_syncHeaderCollapse);
    _headerCollapse.dispose();
    _autoScrollController?.dispose();
    _tabController?.dispose();
    bodyHeaderController.dispose();
    fabListener.dispose();
    _userDefinedLeftPanelWidth.dispose();
  }

  List<VisibleSection> get _animeVisibleSections {
    return user.pref.animeMangaPagePreferences.animeTabs
        .map(_getAnimeSectionForType)
        .where((e) => e != null)
        .map((e) => e!)
        .toList();
  }

  VisibleSection _buildInterestStack() {
    return VisibleSection(
      S.current.Interest_Stacks,
      InterestStackContentList(
        horizPadding: horizPadding,
        interestStacks: animeDetailedHtml!.interestStacks!,
      ),
      onViewAll: _showInterestStackAll,
    );
  }

  AddtionalMediaPlatforms get _platforms => AddtionalMediaPlatforms(
        animeDetailedHtml?.links ?? [],
        relatedLinks: _scheduleData?.relatedLinks,
      );

  bool get isStreamingBlank => !_platforms.hasLinks;

  Widget get _buildMediaWidget {
    final sp = _platforms;
    final vW = VideosWidget(
      videos: externalAnimeVideo,
      horizPadding: horizPadding,
      endingSongs: contentDetailed?.endingSongs,
      openingSongs: contentDetailed?.openingSongs,
      fallbackImageUrl: _url,
    );
    if (isAnimeVideosBlank) return sp;
    if (isStreamingBlank) return vW;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [sp, SB.h20, vW],
    );
  }

  List<VisibleSection> get _mangaVisibleSections {
    return user.pref.animeMangaPagePreferences.mangaTabs
        .map(_getMangaSectionForType)
        .where((e) => e != null)
        .map((e) => e!)
        .toList();
  }

  bool get isAnimeVideosBlank {
    if (externalAnimeVideo == null) return true;
    if (nullOrEmpty(externalAnimeVideo?.episodes) &&
        nullOrEmpty(externalAnimeVideo?.musicVideos) &&
        nullOrEmpty(externalAnimeVideo?.promo) &&
        nullOrEmpty(contentDetailed?.openingSongs) &&
        nullOrEmpty(contentDetailed?.endingSongs)) return true;
    return false;
  }

  VisibleSection? _getAnimeSectionForType(AnimeMangaTabPreference pref) {
    if (!pref.visibility) return null;
    return switch (pref.tabType) {
      TabType.Adaptations => _nullIf(
          !nullOrEmpty(animeDetailedHtml?.adaptedNodes),
          () => VisibleSection(
                S.current.Adaptations,
                AdaptationsWidget(
                  imageUrl: _url,
                  nodes: animeDetailedHtml!.adaptedNodes!,
                ),
              )),
      TabType.Synopsis => _nullIf(
          contentDetailed != null,
          () => VisibleSection(
                S.current.Synopsis,
                SysonpsisWidget(
                  id: _id,
                  synopsis: contentDetailed.synopsis,
                  genres: contentDetailed.genres,
                  background: contentDetailed.background,
                  category: "anime",
                  horizPadding: horizPadding,
                  totalEpisodes: contentDetailed.numEpisodes,
                ),
              )),
      TabType.Media => _nullIf(
          (!isAnimeVideosBlank || !isStreamingBlank),
          () => VisibleSection(
                S.current.Media,
                _buildMediaWidget,
              )),
      TabType.Related => _nullIf(
          !nullOrEmpty(contentDetailed?.relatedAnime),
          () => VisibleSection(
            S.current.Related,
            RelatedAnimeWidget(
              relatedAnimeList: contentDetailed.relatedAnime,
              horizPadding: horizPadding,
              id: _id,
            ),
            onViewAll: _relatedAll,
            additionalWidget: PlainButton(
              padding: EdgeInsets.zero,
              onPressed: () =>
                  _relatedAll(selectedView: RelatedSelectedView.graph),
              child: Icon(Icons.graphic_eq),
            ),
          ),
        ),
      TabType.Reviews => _nullIf(
          !nullOrEmpty(animeDetailedHtml?.animeReviewList),
          () => VisibleSection(
                S.current.Reviews,
                ContentReviewPage(
                  reviews: animeDetailedHtml!.animeReviewList!,
                  horizPadding: horizPadding,
                ),
                onViewAll: _reviewsShowAll,
              )),
      TabType.Recommendations => _nullIf(
          !nullOrEmpty(contentDetailed?.recommendations),
          () => VisibleSection(
                S.current.Recommendations,
                RecommendedAnimeWidget(
                  category: 'anime',
                  horizPadding: horizPadding,
                  recommAnime: contentDetailed.recommendations,
                ),
                onViewAll: _recommShowAll,
              )),
      TabType.Interest_Stacks => _nullIf(
          !nullOrEmpty(animeDetailedHtml?.interestStacks),
          () => _buildInterestStack()),
      TabType.Characters => _nullIf(
          !nullOrEmpty(animeDetailedHtml?.characterHtmlList),
          () => VisibleSection(
                S.current.Characters,
                AnimeCharacterWidget(
                  animeCharacterList: animeDetailedHtml!.characterHtmlList!,
                  horizPadding: horizPadding,
                ),
                onViewAll: _characterAll,
              )),
      TabType.Forums => _nullIf(
          !nullOrEmpty(animeDetailedHtml?.forumTopicsHtml?.data),
          () => VisibleSection(
                S.current.Forums,
                AnimeSubForum(
                  animeId: _id,
                  horizPadding: horizPadding,
                  topicsHtml: animeDetailedHtml!.forumTopicsHtml!,
                ),
                onViewAll: _forumShowAll,
              )),
      TabType.Related_Anime => null,
      TabType.Pictures => _nullIf(
          !nullOrEmpty(contentDetailed?.pictures),
          () => VisibleSection(
                S.current.Pictures,
                AnimePictures(
                  pictures: contentDetailed.pictures,
                  horizPadding: horizPadding,
                ),
              )),
      TabType.News => VisibleSection(
          S.current.News,
          ArticlePage(
            id: _id,
            horizPadding: horizPadding,
            additonalCategory: "news",
            category: widget.category,
          ),
        ),
      TabType.Featured_Articles => VisibleSection(
          S.current.Featured_Articles,
          ArticlePage(
            id: _id,
            horizPadding: horizPadding,
            additonalCategory: "featured",
            category: widget.category,
          ),
        ),
      TabType.More_Info => _nullIf(
          contentDetailed != null,
          () => VisibleSection(
                S.current.More_Info,
                MoreInfoAnime(
                  contentDetailed: contentDetailed,
                  horizPadding: horizPadding,
                  additionalTitles: animeDetailedHtml?.additionalTitles,
                ),
              )),
      TabType.Stats => _nullIf(
          contentDetailed?.statistics != null,
          () => VisibleSection(
                S.current.Stats,
                AnimeStatisticsWidget(
                  statistics: contentDetailed.statistics,
                  horizPadding: horizPadding,
                ),
              )),
      TabType.Score_Stats => VisibleSection(
          S.current.Score_Stats,
          ScoreStatisticsWidget(
            id: _id,
            horizPadding: horizPadding,
          ),
        ),
    };
  }

  Map<int, MyListStatus> _statusMap() {
    return Map.fromEntries(
        (contentDetailed.relatedAnime as List<RelatedContent>?)
                ?.map((e) {
                  var id = e.relatedNode?.id;
                  var myListStatus = e.relatedNode?.myListStatus;
                  if (id != null && myListStatus != null) {
                    return MapEntry(id, myListStatus);
                  }
                  return null;
                })
                .where((e) => e != null)
                .map((e) => e!)
                .toList() ??
            [])
      ..putIfAbsent(_id, () => contentDetailed.myListStatus);
  }

  T? _nullIf<T>(bool condition, T Function() child) {
    if (condition) {
      return child();
    } else {
      return null;
    }
  }

  VisibleSection? _getMangaSectionForType(AnimeMangaTabPreference pref) {
    if (!pref.visibility) return null;
    return switch (pref.tabType) {
      TabType.Synopsis => _nullIf(
          contentDetailed?.synopsis != null,
          () => VisibleSection(
                S.current.Synopsis,
                SysonpsisWidget(
                  id: _id,
                  synopsis: contentDetailed.synopsis,
                  genres: contentDetailed.genres,
                  background: contentDetailed.background,
                  category: "manga",
                  horizPadding: horizPadding,
                ),
              )),
      TabType.Media => null,
      TabType.Related => _nullIf(
          !nullOrEmpty(contentDetailed?.relatedManga),
          () => VisibleSection(
                S.current.Related,
                RelatedAnimeWidget(
                  relatedAnimeList: contentDetailed.relatedManga,
                  category: widget.category,
                  horizPadding: horizPadding,
                  id: _id,
                ),
                onViewAll: _relatedAll,
              )),
      TabType.Adaptations => _nullIf(
          !nullOrEmpty(animeDetailedHtml?.adaptedNodes),
          () => VisibleSection(
                S.current.Adaptations,
                AdaptationsWidget(
                  imageUrl: _url,
                  nodes: animeDetailedHtml!.adaptedNodes!,
                ),
              )),
      TabType.Reviews => _nullIf(
          !nullOrEmpty(animeDetailedHtml?.animeReviewList),
          () => VisibleSection(
                S.current.Reviews,
                ContentReviewPage(
                  reviews: animeDetailedHtml!.animeReviewList!,
                  horizPadding: horizPadding,
                  category: 'manga',
                ),
                onViewAll: _reviewsShowAll,
              )),
      TabType.Recommendations => _nullIf(
          !nullOrEmpty(contentDetailed?.recommendations),
          () => VisibleSection(
                S.current.Recommendations,
                RecommendedAnimeWidget(
                  recommAnime: contentDetailed.recommendations,
                  category: widget.category,
                  horizPadding: horizPadding,
                ),
                onViewAll: _recommShowAll,
              )),
      TabType.Interest_Stacks => _nullIf(
          !nullOrEmpty(animeDetailedHtml?.interestStacks),
          () => _buildInterestStack()),
      TabType.Characters => _nullIf(
          !nullOrEmpty(animeDetailedHtml?.mangaCharaList),
          () => VisibleSection(
                S.current.Characters,
                MangaCharacterWidget(
                  mangaCharacters: animeDetailedHtml!.mangaCharaList!,
                ),
                onViewAll: _onMangaCharacterViewAll,
              )),
      TabType.Forums => _nullIf(
          !nullOrEmpty(animeDetailedHtml?.forumTopicsHtml?.data),
          () => VisibleSection(
                S.current.Forums,
                AnimeSubForum(
                  animeId: _id,
                  horizPadding: horizPadding,
                  topicsHtml: animeDetailedHtml!.forumTopicsHtml!,
                ),
                onViewAll: _forumShowAll,
              )),
      TabType.Related_Anime => _nullIf(
          !nullOrEmpty(contentDetailed?.relatedAnime),
          () => VisibleSection(
                S.current.Related_Anime,
                RelatedAnimeWidget(
                  relatedAnimeList: contentDetailed.relatedAnime,
                  category: widget.category,
                  horizPadding: horizPadding,
                  id: _id,
                ),
              )),
      TabType.Pictures => _nullIf(
          !nullOrEmpty(contentDetailed?.pictures),
          () => VisibleSection(
                S.current.Pictures,
                AnimePictures(
                  pictures: contentDetailed.pictures,
                  horizPadding: horizPadding,
                ),
              )),
      TabType.News => VisibleSection(
          S.current.News,
          ArticlePage(
            id: _id,
            horizPadding: horizPadding,
            additonalCategory: "news",
            category: widget.category,
          ),
        ),
      TabType.Featured_Articles => VisibleSection(
          S.current.Featured_Articles,
          ArticlePage(
            id: _id,
            horizPadding: horizPadding,
            additonalCategory: "featured",
            category: widget.category,
          ),
        ),
      TabType.More_Info => _nullIf(
          contentDetailed != null,
          () => VisibleSection(
                S.current.More_Info,
                MoreInfoAnime(
                  contentDetailed: contentDetailed,
                  category: "manga",
                  horizPadding: horizPadding,
                  additionalTitles: animeDetailedHtml?.additionalTitles,
                ),
              )),
      TabType.Stats => null,
      TabType.Score_Stats => null, // Score statistics only available for anime
    };
  }

  void _forumShowAll() {
    gotoPage(
      context: context,
      newPage: ForumTopicsScreen(
        animeId: widget.category.equals("anime") ? _id : null,
        mangaId: widget.category.equals("anime") ? null : _id,
        title: S.current.Forums,
        actions: [
          PopupMenuBuilder(
            menuItems: [
              browserMenuItem()
                ..onTap = () => launchURLWithConfirmation(
                    HiemalNode(
                            id: _id,
                            category: widget.category,
                            hiemalSubType: HiemalSubType.forum)
                        .toUrl(),
                    context: context),
            ],
          )
        ],
      ),
    );
  }

  void _reviewsShowAll() {
    gotoPage(
        context: context,
        newPage: TitlebarScreen(
          ContentReviewPage(
            reviews: animeDetailedHtml!.animeReviewList!,
            horizPadding: horizPadding,
            category: widget.category,
            axis: Axis.vertical,
            id: _id,
          ),
          useAppbar: false,
        ));
  }

  void _recommShowAll() {
    gotoPage(
        context: context,
        newPage: TitlebarScreen(
          ContentFullRecommendation(id: _id, category: widget.category),
          appbarTitle: S.current.Recommendations,
          actions: [
            PopupMenuBuilder(
              menuItems: [
                shareMenuItem()
                  ..onTap = () => openShareBuilder(
                        context,
                        [
                          ShareInput(
                              title: S.current.Url,
                              content: _buildRecommHiemalNode().toUrl()),
                          ...(contentDetailed.recommendations
                                  as List<Recommendation>)
                              .map((e) => ShareInput(
                                    title:
                                        '${e.numRecommendations} ${S.current.Recommendations}',
                                    content: buildShareOutput(
                                        buildShareInputs(
                                            e.recommNode,
                                            HiemalNode(
                                              category: widget.category,
                                              id: e.recommNode!.id!,
                                            ).toUrl()),
                                        props: ShareOutputProps(prefix: '\t')),
                                  ))
                              .toList()
                        ],
                        S.current.Recommendations,
                        props: ShareOutputProps(termSpace: '\n'),
                      ),
                bookMarkMenuItem(context),
                browserMenuItem()
                  ..onTap = () => launchURLWithConfirmation(
                      _buildRecommHiemalNode().toUrl(),
                      context: context)
              ],
            )
          ],
        ));
  }

  HiemalNode _buildRecommHiemalNode() {
    return HiemalNode(
      category: widget.category,
      id: _id,
      hiemalSubType: HiemalSubType.userrecs,
    );
  }

  void _relatedAll(
      {RelatedSelectedView selectedView = RelatedSelectedView.list}) {
    gotoPage(
        context: context,
        newPage: TitlebarScreen(
          RelatedAnimeWidget(
            selectedView: selectedView,
            relatedAnimeList: isAnime
                ? contentDetailed.relatedAnime
                : contentDetailed.relatedManga,
            category: widget.category,
            horizPadding: horizPadding,
            id: _id,
            displayType: DisplayType.grid,
            statusMap: _statusMap(),
          ),
          appbarTitle: S.current.Related,
          useAppbar: false,
        ));
  }

  void _characterAll() {
    gotoPage(
        context: context,
        newPage: TitlebarScreen(
          AllCharsWidget(
            category: widget.category,
            id: _id,
          ),
          appbarTitle: S.current.Characters_and_staff,
          actions: [
            PopupMenuBuilder(
              menuItems: [
                shareMenuItem()
                  ..onTap = () => openShareBuilder(
                      context,
                      [
                        ShareInput(
                            title: S.current.Url,
                            content: _buildCharactersNode().toUrl()),
                        ...animeDetailedHtml!.characterHtmlList!.map(
                          (e) => ShareInput(
                              title:
                                  '${e.characterName ?? "-"} (${e.characterType ?? "-"})',
                              content:
                                  '${e.seiyuuName ?? "-"} (${e.seiyuuOrigin ?? "-"})'),
                        )
                      ],
                      '${S.current.Characters}'),
                bookMarkMenuItem(context),
                browserMenuItem()
                  ..onTap = () => launchURLWithConfirmation(
                      _buildCharactersNode().toUrl(),
                      context: context)
              ],
            )
          ],
        ));
  }

  HiemalNode _buildCharactersNode() {
    return HiemalNode(
        id: _id, category: widget.category, hiemalSubType: HiemalSubType.characters);
  }

  void _showInterestStackAll() {
    gotoPage(
      context: context,
      newPage: TitlebarScreen(
        StateFullFutureWidget<List<InterestStack>>(
          done: (data) => InterestStackContentList(
            horizPadding: 0.0,
            interestStacks: data.data ?? [],
            type: DisplayType.list_vert,
          ),
          loadingChild: loadingCenterColored,
          future: () => HiemalApi.i
              .getInterestStackList(category: widget.category, categoryId: _id),
        ),
        appbarTitle: S.current.Interest_Stacks,
        actions: [
          PopupMenuBuilder(
            menuItems: [
              bookMarkMenuItem(context),
              browserMenuItem()
                ..onTap = () => launchURLWithConfirmation(
                    HiemalNode(
                      category: widget.category,
                      hiemalSubType: HiemalSubType.stacks,
                      id: _id,
                    ).toUrl(),
                    context: context),
            ],
          )
        ],
      ),
    );
  }

  void _onMangaCharacterViewAll() {
    gotoPage(
      context: context,
      newPage: TitlebarScreen(
        AllCharsWidget(
          category: widget.category,
          id: _id,
        ),
        appbarTitle: S.current.Characters_and_staff,
        actions: [
          PopupMenuBuilder(
            menuItems: [
              bookMarkMenuItem(context),
              browserMenuItem()
                ..onTap = () => launchURLWithConfirmation(
                      _mangaCharNode.toUrl(),
                      context: context,
                    )
            ],
          )
        ],
      ),
    );
  }

  HiemalNode get _mangaCharNode => HiemalNode(
        category: 'manga',
        hiemalSubType: HiemalSubType.characters,
        id: _id,
      );

  @override
  Widget build(BuildContext context) {
    return WillPopWidget(
      onWillPop: () async {
        if (showContentEdit && mounted) {
          setState(() {
            showContentEdit = false;
          });
          return false;
        }
        return true;
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (ShellScope.of(context)) _buildShellLayout() else AdaptiveLayout(
              compactBuilder: (context) => _buildPhoneLayout(),
              mediumBuilder: (context) => _buildTabletLayout(),
              expandedBuilder: (context) => _buildTabletLayout(),
            ),
            if (!ShellScope.of(context)) Positioned(
              right: 16,
              bottom: MediaQuery.viewPaddingOf(context).bottom + 16,
              child:
                  _isTablet && !(contentDetailed == null && cacheRefreshFailed)
                      ? const SizedBox.shrink()
                      : _floatingActionBtn(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhoneLayout() {
    final metadata = _phoneMetadata();
    final tabs = tabBarWidget;
    final sheetHeight = _phoneSheetBaseHeight + metadata.extraHeight;
    return Stack(
      children: [
        CustomScrollView(
          key: _listKey,
          controller: _autoScrollController,
          slivers: [
            _phoneAppBar(),
            _phoneHeaderSliver(metadata.block, sheetHeight),
            // Tabs pin below the whole header unit, never across the poster.
            SliverPersistentHeader(
              pinned: true,
              delegate: _PinnedTabBarDelegate(
                child: tabs,
                height: tabs.preferredSize.height,
              ),
            ),
            contentDetailedBody,
            SB.lh80,
          ],
        ),
        ExpandedSection(
          expand: showContentEdit,
          axisAlignment: 0.0,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 100),
            child: ContentEditWidget(
              id: _id,
              applyHero: false,
              editMode: EditMode.floating,
              category: widget.category,
              contentDetailed: contentDetailed,
              isCacheRefreshed: isCacheRefreshed,
              applyPopScope: true,
              onClose: () {
                if (mounted)
                  setState(() {
                    showContentEdit = false;
                  });
              },
              onListStatusChange: (myListStatus) {
                if (mounted)
                  setState(() {
                    contentDetailed.myListStatus = myListStatus;
                  });
              },
              onUpdate: (didUpdate) {
                if (didUpdate) {
                  if (widget.onUpdateList != null) {
                    widget.onUpdateList!();
                  }
                }
              },
            ),
          ),
        )
      ],
    );
  }

  Widget _buildShellLayout() {
    final tabs = tabBarWidget;
    final reduce = HiemalMotion.reduceMotion(context);
    return Stack(children: [
      CustomScrollView(
        key: _listKey,
        controller: _autoScrollController,
        slivers: [
          SliverToBoxAdapter(child: _shellHeader()),
          SliverPersistentHeader(
            pinned: true,
            delegate: _PinnedTabBarDelegate(
                child: tabs, height: tabs.preferredSize.height),
          ),
          contentDetailedBody,
          SB.lh80,
        ],
      ),
      Positioned.fill(
        child: AnimatedSwitcher(
          duration: reduce ? Duration.zero : HiemalMotion.standard,
          reverseDuration: reduce ? Duration.zero : HiemalMotion.fast,
          switchInCurve: HiemalMotion.emphasized,
          switchOutCurve: Curves.easeIn,
          child: !showContentEdit
              ? const SizedBox.shrink()
              : Stack(key: const ValueKey('detail-edit'), children: [
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _onButtonPressed,
                      child: const ColoredBox(color: Color(0x99000000)),
                    ),
                  ),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: SingleChildScrollView(child: _editPanel()),
                    ),
                  ),
                ]),
        ),
      ),
    ]);
  }

  Widget _editPanel() => ContentEditWidget(
        id: _id,
        applyHero: false,
        editMode: EditMode.floating,
        category: widget.category,
        contentDetailed: contentDetailed,
        isCacheRefreshed: isCacheRefreshed,
        applyPopScope: true,
        onClose: () {
          if (mounted) setState(() => showContentEdit = false);
        },
        onListStatusChange: (myListStatus) {
          if (mounted) {
            setState(() => contentDetailed.myListStatus = myListStatus);
          }
        },
        onUpdate: (didUpdate) {
          if (!didUpdate) return;
          widget.onUpdateList?.call();
          WatchingNow.i.load(fromCache: false);
        },
      );

  Widget _shellHeader() {
    final detail = contentDetailed;
    final status = detail?.myListStatus?.status as String?;
    String count(num? value) =>
        value == null ? '?' : userCountFormat.format(value);
    return DetailHeader(
      artUrl: _url,
      poster: Material(color: Colors.transparent, child: _posterArt()),
      title: animeTitle,
      loading: _headerLoading,
      byline: [
        _getMediaString(phone: true),
        _getAiredString(),
        _getStudiosString(),
      ].where((e) => e.trim().isNotEmpty && !e.contains('?')).join('  ·  '),
      facts: [
        (
          value: (detail?.mean as double?)?.toStringAsFixed(2) ?? 'N/A',
          label: '${count(detail?.numScoringUsers as num?)} ratings',
        ),
        (value: '#${detail?.rank ?? '?'}', label: 'Ranked'),
        (value: '#${detail?.popularity ?? '?'}', label: S.current.Popularity),
        (
          value: count(detail?.numListUsers as num?),
          label: S.current.Members
        ),
      ],
      trailing: Align(
          alignment: Alignment.topRight,
          child: Row(
              mainAxisSize: MainAxisSize.min, children: [langChangeWidget()])),
      actions: [
        if (detail == null && cacheRefreshFailed)
          DetailAction(
            primary: true,
            icon: Icons.refresh,
            label: S.current.refresh,
            onTap: _retryLoad,
          )
        else
          DetailAction(
            primary: true,
            icon: status == null ? Icons.add : Icons.edit_outlined,
            label: status == null
                ? S.current.Add_to_List
                : combinedStatusMap[status] ?? S.current.Edit,
            onTap:
                detail == null || !isCacheRefreshed ? null : _onButtonPressed,
          ),
        if (detail != null) ...[
          DetailActionBox(
            child: BookmarkTag(
              type: BookmarkType.values.byName(widget.category),
              id: _id,
              data: _getNode(),
            ),
          ),
          DetailAction(
            icon: Icons.info_outline,
            label: S.current.More_Info,
            onTap: _openMoreInfo,
          ),
          DetailActionBox(child: _appMenuWidget()),
        ],
      ],
    );
  }

  Widget _buildTabletLayout() {
    return Row(
      children: [
        // Left pane - Fixed details
        ValueListenableBuilder<double?>(
          valueListenable: _userDefinedLeftPanelWidth,
          builder: (context, userWidth, child) =>
              SizedBox(width: userWidth ?? _leftPanelWidth, child: child),
          child: Stack(
            fit: StackFit.expand,
            children: [
              AmbientArtworkBackdrop(
                url: _headerArtUrl,
                enabled: user.pref.showBg || user.pref.showAnimeMangaBg,
              ),
              Material(
                color: Colors.transparent,
                elevation: 0,
                child: CustomScrollView(
                  slivers: [
                    // Minified App Bar with Background
                    SliverAppBar(
                      pinned: true,
                      floating: false,
                      toolbarHeight: kToolbarHeight,
                      automaticallyImplyLeading: true, // Enable back button
                      leading: BackButton(),
                      backgroundColor: Colors.transparent,
                      elevation: 0,
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(horizPadding),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Tablet Side Content (Poster + Info)
                            _tabletSideContent,
                            SB.h20,
                            // Details section (Synopsis, Genres, etc.)
                            if (contentDetailed != null) ...[
                              SB.h20,
                              _getVisibleSectionByTitle(S.current.More_Info)
                                      ?.child ??
                                  SB.z,
                            ]
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Resizable divider
        MouseRegion(
          cursor: SystemMouseCursors.resizeColumn,
          child: GestureDetector(
            onHorizontalDragUpdate: (details) {
              final newWidth =
                  (_userDefinedLeftPanelWidth.value ?? _leftPanelWidth) +
                      details.delta.dx;
              _userDefinedLeftPanelWidth.value =
                  newWidth.clamp(_minLeftPanelWidth, _maxLeftPanelWidth);
            },
            child: Container(
              width: 8,
              color: Theme.of(context).dividerColor.withOpacity(0.1),
              child: Center(
                child: Container(
                  width: 2,
                  height: 40,
                  color: Theme.of(context).dividerColor.withOpacity(0.5),
                ),
              ),
            ),
          ),
        ),
        // Right pane - Scrollable content
        Expanded(
          child: Material(
            elevation: 0,
            child: Stack(
              children: [
                CustomScrollView(
                  key: _listKey,
                  controller: _autoScrollController,
                  slivers: [
                    SliverAppBar(
                      pinned: true,
                      elevation: 0,
                      scrolledUnderElevation: 0,
                      // Transparent: the tab strip's gradient owns the fade
                      // below the tabs; the backdrop owns the title row.
                      backgroundColor: Colors.transparent,
                      surfaceTintColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      automaticallyImplyLeading: false,
                      flexibleSpace: FlexibleSpaceBar(
                        background: Stack(children: [
                          HiemalTitleRowBackdrop(
                            height: MediaQuery.viewPaddingOf(context).top +
                                kToolbarHeight,
                          ),
                        ]),
                      ),
                      title: Text(animeTitle),
                      bottom: tabBarWidget,
                      actions: [
                        HiemalPressScale(
                          child: IconButton(
                              onPressed: contentDetailed == null
                                  ? null
                                  : _onButtonPressed,
                              icon: Icon(Icons.edit)),
                        ),
                        HiemalPressScale(
                          child: IconButton(
                              onPressed: () => gotoPage(
                                  context: context,
                                  newPage:
                                      GeneralSearchScreen(autoFocus: false)),
                              icon: Icon(Icons.search)),
                        ),
                        _appMenuWidget(),
                      ],
                    ),
                    _buildTabletContentBody(),
                    SB.lh80,
                  ],
                ),
                if (showContentEdit)
                  ExpandedSection(
                    expand: showContentEdit,
                    axisAlignment: 0.0,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 100),
                      child: ContentEditWidget(
                        id: _id,
                        applyHero: false,
                        editMode: EditMode.floating,
                        category: widget.category,
                        contentDetailed: contentDetailed,
                        isCacheRefreshed: isCacheRefreshed,
                        applyPopScope: true,
                        onClose: () {
                          if (mounted)
                            setState(() {
                              showContentEdit = false;
                            });
                        },
                        onListStatusChange: (myListStatus) {
                          if (mounted)
                            setState(() {
                              contentDetailed.myListStatus = myListStatus;
                            });
                        },
                        onUpdate: (didUpdate) {
                          if (didUpdate) {
                            if (widget.onUpdateList != null) {
                              widget.onUpdateList!();
                            }
                          }
                        },
                      ),
                    ),
                  )
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTabletContentBody() {
    if (contentDetailed == null) {
      return cacheRefreshFailed
          ? SliverWrapper(_loadFailedBody)
          : const SliverWrapper(const SysonpsisWidget());
    }

    // Filter out sections shown in left pane
    final rightPaneSections = visibleSections.where((section) {
      return section.title != S.current.More_Info;
    }).toList();

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        ((context, index) {
          final section = rightPaneSections[index];
          final originalIndex = visibleSections.indexOf(section);
          return _buildVisibleSection(originalIndex);
        }),
        childCount: rightPaneSections.length,
      ),
    );
  }

  VisibleSection? _getVisibleSectionByTitle(String title) {
    try {
      return visibleSections.firstWhere(
        (section) => section.title == title,
      );
    } catch (e) {
      return null;
    }
  }

  String? get _headerArtUrl =>
      widget.node?.mainPicture?.large ?? contentDetailed?.mainPicture?.large;

  Widget get _headerArt => Background(
        context: context,
        forceBg: user.pref.showAnimeMangaBg,
        url: _headerArtUrl,
      );

  // The blurred copy only makes sense where Background actually paints the
  // artwork (same pref gate Background uses); otherwise frost stays frost.
  Widget get _phoneHeaderArt {
    final url = _headerArtUrl;
    if (url == null ||
        url.isEmpty ||
        !(user.pref.showBg || user.pref.showAnimeMangaBg)) {
      return _headerArt;
    }
    return FrostCollapseArtwork(
      url: url,
      collapse: _headerCollapse,
      child: _headerArt,
    );
  }

  /// Static pinned toolbar on solid frost (discovery pattern): the poster
  /// header and the tab strip are separate slivers below it, all on the same
  /// frost, so no artwork or section content can show through the chrome at
  /// any scroll offset and no offset-driven rect has to keep up with it.
  Widget _phoneAppBar() {
    final palette = HiemalPalette.of(context);
    return SliverAppBar(
        pinned: true,
        floating: false,
        snap: false,
        expandedHeight: _phoneToolbarHeight,
        toolbarHeight: _phoneToolbarHeight,
        backgroundColor: palette.frost,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(animeTitle, overflow: TextOverflow.ellipsis),
        actions: [
          HiemalPressScale(
            child: IconButton(
                onPressed: () => gotoPage(
                    context: context,
                    newPage: GeneralSearchScreen(autoFocus: false)),
                icon: Icon(Icons.search)),
          ),
          _appMenuWidget(),
        ]);
  }

  /// Poster sheet in normal flow below the toolbar: artwork reveal on top,
  /// then a frost sheet holding the whole poster (bottom pad 12) so its
  /// bottom edge stays above the tab sliver that follows this header.
  Widget _phoneHeaderSliver(Widget metadataBlock, double sheetHeight) {
    final palette = HiemalPalette.of(context);
    return SliverToBoxAdapter(
      child: SizedBox(
        height: _phoneArtReveal + sheetHeight,
        child: Stack(children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: sheetHeight - HiemalShape.radiusCard,
            child: _phoneHeaderArt,
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: sheetHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.frost,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(HiemalShape.radiusCard),
                ),
              ),
            ),
          ),
          Positioned(
            left: horizPadding,
            right: horizPadding,
            bottom: 12,
            child: Material(
              color: Colors.transparent,
              child: _phoneHeaderLayout(metadataBlock),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _appMenuWidget() {
    return AppMenuWidget(
      menuItems: _buildMenuItems,
      onUserTap: () {},
    );
  }

  List<AppbarMenuItem> get _buildMenuItems {
    return [
      shareMenuItem()
        ..onTap = () => openShareBuilder(
              context,
              buildShareInputs(
                contentDetailed,
                _getShareableContent(),
                title: animeTitle,
                category: widget.category,
              ),
              '$animeTitle - Hiemal',
              title:
                  '${S.current.Share} ${widget.category.standardize()} ${S.current.Preview}',
            ),
      browserMenuItem()
        ..onTap = () =>
            launchURLWithConfirmation(_getShareableContent(), context: context),
      bookMarkMenuItem(context),
      AppbarMenuItem(S.current.More_Info, Icon(Icons.info_outline),
          onTap: _openMoreInfo),
      AppbarMenuItem(S.current.Search_by_genre, Icon(Icons.manage_search),
          onTap: _onMultiGenreSearch),
      if (isAnime)
        AppbarMenuItem(S.current.Customize_tabs, Icon(Icons.edit_square),
            onTap: _editAnimeMangaTabs),
      if (!isAnime)
        AppbarMenuItem(S.current.Customize_tabs, Icon(Icons.edit_square),
            onTap: _editAnimeMangaTabs),
    ];
  }

  Widget _floatingActionBtn() {
    // The panel carries its own ghost close; no competing disc below it.
    if (showContentEdit) return const SizedBox.shrink();
    if (contentDetailed == null && cacheRefreshFailed) {
      return _actionPill(
        onTap: _retryLoad,
        child: const Icon(Icons.refresh),
      );
    }
    if (contentDetailed == null || !isCacheRefreshed) {
      return _actionPill(
        onTap: () {},
        child: loadingCenter(),
      );
    } else {
      final editIcon = Icon(Icons.edit, size: 20);
      if (contentDetailed.myListStatus?.status == null) {
        return _actionPill(
          onTap: _onButtonPressed,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              editIcon,
              const SizedBox(width: 8),
              Text(
                S.current.Add_to_List,
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: HiemalPalette.of(context).frost,
                ),
              ),
            ],
          ),
        );
      } else {
        // The primary action reads status + the edit affordance, never colour alone.
        return _actionPill(
          onTap: _onButtonPressed,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              editIcon,
              const SizedBox(width: 8),
              Text(
                combinedStatusMap[
                    (contentDetailed.myListStatus.status as String)]!,
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: HiemalPalette.of(context).frost,
                ),
              ),
            ],
          ),
        );
      }
    }
  }

  /// Glacier pill, the one primary action per screen.
  Widget _actionPill({required VoidCallback onTap, required Widget child}) {
    final palette = HiemalPalette.of(context);
    return HiemalPressable(
      borderRadius: HiemalShape.pill,
      haptic: false,
      onTap: () {
        HiemalHaptics.change();
        onTap();
      },
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          color: palette.glacier,
          border: Border.all(color: palette.rime),
          borderRadius: HiemalShape.pill,
        ),
        child: Center(
          widthFactor: 1,
          child: IconTheme(
            data: IconThemeData(color: palette.frost, size: 20),
            child: child,
          ),
        ),
      ),
    );
  }

  _onButtonPressed() {
    if (mounted)
      setState(() {
        showContentEdit = !showContentEdit;
      });
  }

  /// Pinned tab strip. Tablet+glass blurs the content scrolling under
  /// the tabs (sigma 11, frost alpha .82) with the fade tail gradient
  /// still painting above the filter; phone and glass-off stay on the
  /// solid [HiemalFadeStrip.pinnedBar] unchanged.
  PreferredSizeWidget _tabStrip(Widget child, double height) {
    const tail = HiemalFadeStrip.defaultTail;
    if (_isTablet && user.pref.glassEnabled) {
      final frost = HiemalPalette.of(context).frost;
      final total = height + tail;
      return PreferredSize(
        preferredSize: Size(double.infinity, total),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        // Nothing blurs behind it on desktop: solid, or the
                        // headings going past can be read through the tabs.
                        frost.withValues(
                            alpha: ShellScope.of(context) ? 1 : .82),
                        frost.withValues(
                            alpha: ShellScope.of(context) ? 1 : .82),
                        frost.withValues(alpha: 0),
                      ],
                      stops: [0, height / total, 1],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: tail),
              child: child,
            ),
          ],
        ),
      );
    }
    return PreferredSize(
      preferredSize: Size(double.infinity, height + tail),
      child: HiemalFadeStrip.pinnedBar(child: child),
    );
  }

  PreferredSizeWidget get tabBarWidget {
    final palette = HiemalPalette.of(context);
    final tabBar = TabBar(
      isScrollable: true,
      controller: _tabController,
      tabAlignment: TabAlignment.start,
      onTap: (index) => _autoScrollController?.scrollToIndex(
        index,
        preferPosition: AutoScrollPosition.middle,
      ),
      padding: _isTablet ? EdgeInsets.only(right: horizPadding + 8) : null,
      dividerColor: Colors.transparent,
      indicatorColor: palette.glacier,
      indicatorWeight: 2,
      indicatorSize: TabBarIndicatorSize.label,
      indicatorPadding: const EdgeInsets.symmetric(vertical: 8),
      labelColor: palette.glacier,
      unselectedLabelColor: palette.flurry,
      labelStyle: const TextStyle(
          fontFamily: 'Geist',
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3),
      unselectedLabelStyle: const TextStyle(
          fontFamily: 'Geist', fontSize: 15, fontWeight: FontWeight.w500),
      tabs: visibleTabSections.map((e) => Tab(text: e)).toList(),
    );
    // Pinned bar: frost solid full-width behind the tabs (no edge fade —
    // a tab must never ghost out at the screen edge) and only the vertical
    // frost→transparent tail below dissolves scrolled content.
    final stripHeight = tabBar.preferredSize.height;
    final tabContent = _isTablet
        ? Stack(
            children: [
              Positioned.fill(child: tabBar),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 24,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          palette.frost.withValues(alpha: 0),
                          palette.frost,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          )
        : tabBar;
    final fadedTabBar = _tabStrip(
      SizedBox(height: stripHeight, child: tabContent),
      stripHeight,
    );
    if (contentDetailed == null) {
      return _tabStrip(
        SizedBox(
          height: 40,
          child: SkeletonShimmer(
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: HiemalShape.padScreen, vertical: 8),
              child: Row(
                children: const [
                  SkeletonBox(height: 14, width: 52, radius: 7),
                  SizedBox(width: 18),
                  SkeletonBox(height: 14, width: 70, radius: 7),
                  SizedBox(width: 18),
                  SkeletonBox(height: 14, width: 44, radius: 7),
                ],
              ),
            ),
          ),
        ),
        40,
      );
    } else {
      return fadedTabBar;
    }
  }

  Widget get contentDetailedBody {
    if (contentDetailed == null) {
      return cacheRefreshFailed
          ? SliverWrapper(_loadFailedBody)
          : const SliverWrapper(const SysonpsisWidget());
    }
    return SliverList(
        delegate: SliverChildBuilderDelegate(
      ((context, index) => _buildVisibleSection(index)),
      childCount: visibleSections.length,
    ));
  }

  Widget _buildVisibleSection(int index) {
    final section = visibleSections[index];
    final sectionWidget = Column(
      children: [
        if (index != 0 && !section.skipTitle)
          Padding(
            padding: EdgeInsets.only(
              left: horizPadding + 10,
              top: 25,
              right: horizPadding + 10,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                text(section.title, fontSize: 22),
                if (section.onViewAll != null ||
                    section.additionalWidget != null) ...[
                  Expanded(child: SB.z),
                  if (section.additionalWidget != null) ...[
                    section.additionalWidget!,
                    SB.w15,
                  ],
                  Padding(
                    padding: EdgeInsets.only(right: horizPadding),
                    child: PlainButton(
                      padding: EdgeInsets.symmetric(horizontal: horizPadding),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      onPressed: section.onViewAll,
                      child: Icon(Icons.arrow_forward),
                    ),
                  ),
                ]
              ],
            ),
          ),
        SB.h20,
        if (_isTablet && section.title == S.current.Synopsis)
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: section.child,
            ),
          )
        else
          section.child,
        // SB.h10,
      ],
    );

    if (section.isTab) {
      final titleIndex = visibleTabSections.indexOf(section.title);
      return wrapScrollTag(
        controller: _autoScrollController!,
        index: titleIndex,
        child: SizedBox(
          key: _globalKeys[titleIndex],
          child: sectionWidget,
        ),
      );
    } else {
      return sectionWidget;
    }
  }

  List<double> _listViewBoundaries() {
    final listViewBox =
        _listKey.currentContext!.findRenderObject() as RenderBox?;
    final listViewTop = listViewBox!.localToGlobal(Offset.zero).dy;
    final listViewBottom = listViewTop + listViewBox.size.height;
    final listViewCenter = listViewTop + listViewBox.size.height / 2;
    return [listViewTop, listViewBottom, listViewCenter];
  }

  /// Got from https://medium.com/@tkarmakar27112000/renderbox-in-flutter-locating-center-widget-in-a-listview-builder-d00499059f19
  int _getCenterItemIndex() {
    final [_, listViewBottom, listViewCenter] = _listViewBoundaries();
    return centerSectionIndex(
      count: visibleTabSections.length,
      viewBottom: listViewBottom,
      viewCenter: listViewCenter,
      boundsAt: (i) {
        final box = _globalKeys[i].currentContext?.findRenderObject();
        if (box is! RenderBox || !box.hasSize) return null;
        final top = box.localToGlobal(Offset.zero).dy;
        return (top: top, bottom: top + box.size.height);
      },
    );
  }

  Widget langChangeWidget() {
    final palette = HiemalPalette.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        Container(
          height: 25,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 30,
                child: ShadowButton(
                  elevation: 0,
                  padding: EdgeInsets.zero,
                  backgroundColor: titleLang == TitleLang.ro
                      ? palette.glacier
                      : palette.drift,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(12),
                          bottomLeft: Radius.circular(12))),
                  onPressed: () {
                    if (mounted)
                      setState(() {
                        titleLang = TitleLang.ro;
                      });
                  },
                  child: Text(
                    "TI",
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12,
                        color: titleLang == TitleLang.ro
                            ? palette.frost
                            : palette.glacier),
                  ),
                ),
              ),
              Container(
                width: 30,
                child: ShadowButton(
                  elevation: 0,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4.0)),
                  backgroundColor: titleLang == TitleLang.en
                      ? palette.glacier
                      : palette.drift,
                  onPressed: () {
                    if (mounted)
                      setState(() {
                        titleLang = TitleLang.en;
                      });
                  },
                  child: Text(
                    "EN",
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12,
                        color: titleLang == TitleLang.en
                            ? palette.frost
                            : palette.glacier),
                  ),
                ),
              ),
              Container(
                width: 30,
                child: ShadowButton(
                  elevation: 0,
                  padding: EdgeInsets.zero,
                  backgroundColor: titleLang == TitleLang.ja
                      ? palette.glacier
                      : palette.drift,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.only(
                          topRight: Radius.circular(12),
                          bottomRight: Radius.circular(12))),
                  onPressed: () {
                    if (mounted)
                      setState(() {
                        titleLang = TitleLang.ja;
                      });
                  },
                  child: Text(
                    "JA",
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12,
                        color: titleLang == TitleLang.ja
                            ? palette.frost
                            : palette.glacier),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget get animeDetailsHeader {
    final palette = HiemalPalette.of(context);
    return Padding(
      padding: EdgeInsets.only(left: _isTablet ? 0 : 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HiemalStagger(index: 0, child: _rankText()),
          const SizedBox(
            height: 5,
          ),
          HiemalStagger(index: 1, child: _scoreRow()),
          SB.h5,
          HiemalStagger(
            index: 2,
            child: _usersText(contentDetailed?.numScoringUsers == null
                ? "?"
                : userCountFormat.format(contentDetailed.numScoringUsers)),
          ),
          const SizedBox(
            height: 8,
          ),
          HiemalStagger(
              index: 3,
              child: Text(
                (contentDetailed?.mediaType == null
                        ? "?"
                        : contentDetailed.mediaType.toUpperCase()) +
                    " " +
                    (widget.category.equals("anime")
                        ? (((contentDetailed?.numEpisodes != null &&
                                contentDetailed.numEpisodes == 0)
                            ? ""
                            : ("(" +
                                (contentDetailed?.numEpisodes == null
                                    ? "?"
                                    : contentDetailed.numEpisodes.toString()) +
                                " eps)")))
                        : (((contentDetailed?.numVolumes != null &&
                                contentDetailed.numVolumes == 0)
                            ? ""
                            : ("(" +
                                (contentDetailed?.numVolumes == null
                                    ? "?"
                                    : contentDetailed.numVolumes.toString()) +
                                " vols)")))),
                overflow: TextOverflow.ellipsis,
                style: _metaValueStyle(palette),
              )),
          HiemalStagger(
            index: 4,
            child: _metaPair(
              widget.category.equals("anime")
                  ? S.current.Aired
                  : S.current.Serialization,
              widget.category.equals("anime")
                  ? ((contentDetailed?.startSeason?.season
                              ?.toString()
                              .capitalize() ??
                          "?") +
                      " " +
                      (contentDetailed?.startSeason?.year?.toString() ?? "?"))
                  : ((contentDetailed?.serialization == null ||
                          contentDetailed.serialization.length == 0)
                      ? "?"
                      : (contentDetailed?.serialization
                              ?.map((e) => e.name)
                              ?.reduce(
                                  (value, element) => value + "," + element)) ??
                          "?"),
            ),
          ),
          HiemalStagger(
            index: 5,
            child: _metaPair(
              S.current.Popularity,
              "# " + (contentDetailed?.popularity?.toString() ?? '?'),
            ),
          ),
          HiemalStagger(
            index: 6,
            child: _metaPair(
              widget.category.equals("anime")
                  ? S.current.Studios
                  : S.current.Authors,
              widget.category.equals("anime")
                  ? ((contentDetailed?.studios == null ||
                          contentDetailed.studios.length == 0)
                      ? "?"
                      : contentDetailed.studios
                          .map((e) => e.name)
                          .reduce((value, element) => value + "," + element))
                  : ((contentDetailed?.authors == null ||
                          contentDetailed.authors.length == 0)
                      ? "?"
                      : contentDetailed.authors
                          .map((e) => e.author.firstName)
                          .reduce((value, element) => value + "," + element)),
            ),
          ),
          HiemalStagger(
            index: 7,
            child: _metaPair(
              S.current.Members,
              userCountFormat.format(contentDetailed?.numListUsers ?? 0.0),
            ),
          ),
        ],
      ),
    );
  }

  /// One label/value pair of the metadata column: quiet label, bright value.
  Widget _metaPair(String label, String value) {
    final palette = HiemalPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Geist',
              fontSize: 10,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.4,
              color: palette.flurry,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _metaValueStyle(palette),
          ),
        ],
      ),
    );
  }

  TextStyle _metaValueStyle(HiemalPalette palette) => TextStyle(
        fontFamily: 'Geist',
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: palette.glacier,
      );

  Widget animeDetailsHeaderLoading() {
    return Padding(
      padding: EdgeInsets.only(top: 10, left: 30),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 10,
          ),
          Container(
            width: 40,
            height: 10,
          ),
        ],
      ),
    );
  }

  /// True only on a first load: a refresh keeps the header it already has.
  bool get _headerLoading => contentDetailed == null && !cacheRefreshFailed;

  ({Widget block, double extraHeight}) _phoneMetadata() {
    final palette = HiemalPalette.of(context);
    final anime = widget.category.equals('anime');
    final fields = [
      (anime ? S.current.Aired : S.current.Serialization, _getAiredString()),
      (anime ? S.current.Studios : S.current.Authors, _getStudiosString()),
      (S.current.Popularity, '#${contentDetailed?.popularity ?? "?"}'),
      (
        S.current.Members,
        userCountFormat.format(contentDetailed?.numListUsers ?? 0)
      ),
    ];
    final width =
        MediaQuery.sizeOf(context).width - 2 * horizPadding - 128 - 16;
    final columns = width < 120 ? 1 : 2;
    final cellWidth = columns == 1 ? width : (width - 8) / 2;
    final value = _metaValueStyle(palette).copyWith(height: 1.25);
    final label = value.copyWith(fontSize: 10, color: palette.flurry);

    // SliverAppBar needs the wrapped height before laying out its background.
    double textHeight(String text, TextStyle style, double maxWidth) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.localeOf(context),
      )..layout(maxWidth: maxWidth);
      final height = painter.height.ceilToDouble();
      painter.dispose();
      return height;
    }

    final media = _getMediaString(phone: true);
    var height = textHeight(media, value, width) + 8;
    var rowHeight = 0.0;
    final cells = <Widget>[];
    var cellIndex = 0;
    for (final (name, data) in fields) {
      final text = data.isEmpty ? '?' : data;
      final cellHeight = textHeight(name, label, cellWidth) +
          2 +
          textHeight(text, value, cellWidth);
      if (cellHeight > rowHeight) rowHeight = cellHeight;
      cells.add(HiemalStagger(
        index: 3 + cellIndex++,
        child: SizedBox(
          width: cellWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: label),
              const SizedBox(height: 2),
              Text(text, style: value),
            ],
          ),
        ),
      ));
      if (cells.length % columns == 0) {
        height += rowHeight + 6;
        rowHeight = 0;
      }
    }
    return (
      // Floor at 0 so the sheet (216) always fits the 192 poster + padding.
      extraHeight: height > 60 ? height - 60 : 0.0,
      block: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HiemalStagger(index: 2, child: Text(media, style: value)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: cells),
        ],
      ),
    );
  }

  Widget _phoneHeaderLayout(Widget metadata) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 128, height: 192, child: animeCard),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DefaultTextStyle.merge(maxLines: 2, child: _titleWidget),
              HiemalLoadSwap(
                loading: _headerLoading,
                skeleton: SkeletonShimmer(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      SizedBox(
                        height: 40,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(children: [
                            SkeletonBox(height: 34, width: 90, radius: 8),
                            SizedBox(width: 24),
                            SkeletonBox(height: 14, width: 60, radius: 6),
                          ]),
                        ),
                      ),
                      SizedBox(height: 8),
                      _HeaderMetaSkeleton(),
                    ],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 36,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            HiemalStagger(index: 0, child: _scoreText()),
                            const SizedBox(width: 16),
                            HiemalStagger(index: 1, child: _rankText())
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    metadata,
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget get _tabletSideContent {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizPadding),
      child: LayoutBuilder(builder: (context, constraints) {
        final width = constraints.maxWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Poster
            Container(
              // constraints: BoxConstraints(maxWidth: 400), // Removed cap as requested to use full width
              child: animeCard,
            ),
            SB.h20,
            // Title
            _titleWidget,
            SB.h10,
            // Info
            HiemalLoadSwap(
              loading: _headerLoading,
              skeleton: const _TabletHeaderSkeleton(),
              child: _buildResponsiveDetailsHeader(width),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildResponsiveDetailsHeader(double width) {
    if (width > 420) {
      return Wrap(
        spacing: 14,
        runSpacing: 10,
        children: [
          HiemalStagger(
            index: 0,
            child: _buildDetailSection(
              child: _rankScoreRow(),
            ),
          ),
          HiemalStagger(
            index: 1,
            child: _buildDetailSection(
              title: S.current.Popularity,
              content: "# " + (contentDetailed?.popularity?.toString() ?? '?'),
            ),
          ),
          HiemalStagger(
            index: 2,
            child: _buildDetailSection(
              title: S.current.Members,
              content:
                  userCountFormat.format(contentDetailed?.numListUsers ?? 0.0),
            ),
          ),
          HiemalStagger(
            index: 3,
            child: _buildDetailSection(
              title: widget.category.equals("anime")
                  ? S.current.Aired
                  : S.current.Serialization,
              content: _getAiredString(),
            ),
          ),
          HiemalStagger(
            index: 4,
            child: _buildDetailSection(
              title: widget.category.equals("anime")
                  ? S.current.Studios
                  : S.current.Authors,
              content: _getStudiosString(),
            ),
          ),
          HiemalStagger(
            index: 5,
            child: _buildDetailSection(
              title: "Media",
              content: _getMediaString(),
            ),
          ),
        ],
      );
    } else {
      return animeDetailsHeader;
    }
  }

  Widget _buildDetailSection({String? title, String? content, Widget? child}) {
    final palette = HiemalPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null) ...[
          Text(title,
              style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 10,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.4,
                color: palette.flurry,
              )),
          const SizedBox(height: 2),
        ],
        if (child != null) child,
        if (content != null) Text(content, style: _metaValueStyle(palette)),
      ],
    );
  }

  /// `#` stays quiet so the rank number reads as the value.
  Widget _rankText() {
    final palette = HiemalPalette.of(context);
    return Text.rich(
      TextSpan(children: [
        TextSpan(
          text: "# ",
          style: TextStyle(
            fontFamily: 'Geist',
            fontSize: _isPhone ? 11 : 12,
            fontWeight: FontWeight.w500,
            color: palette.flurry,
          ),
        ),
        TextSpan(
          text: contentDetailed?.rank?.toString() ?? "?",
          style: TextStyle(
            fontFamily: 'Geist',
            fontSize: _isPhone ? 18 : 22,
            fontWeight: _isPhone ? FontWeight.w700 : FontWeight.w800,
            letterSpacing: -0.8,
            color: palette.glacier,
          ),
        ),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _scoreRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      mainAxisSize: MainAxisSize.max,
      children: [
        SizedBox(
          height: 18,
          child: Icon(Icons.star,
              size: 18, color: HiemalPalette.of(context).glacier),
        ),
        const SizedBox(
          width: 5,
        ),
        Expanded(child: _scoreText()),
      ],
    );
  }

  /// Score and its `/10` scale sit on one baseline; the unit stays quiet.
  Widget _scoreText() {
    final palette = HiemalPalette.of(context);
    final mean = contentDetailed?.mean;
    return Text.rich(
      TextSpan(children: [
        TextSpan(
          text: mean == null ? "?" : ratingFormat.format(mean),
          style: TextStyle(
            fontFamily: 'Geist',
            fontSize: _isPhone ? 26 : 28,
            fontWeight: _isPhone ? FontWeight.w700 : FontWeight.w800,
            letterSpacing: -1.2,
            color: palette.glacier,
          ),
        ),
        if (mean != null)
          TextSpan(
            text: "/10",
            style: TextStyle(
              fontFamily: 'Geist',
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: palette.flurry,
            ),
          ),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _usersText(String count) {
    return Text(
      "$count ${S.current.Users}",
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: 'Geist',
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: HiemalPalette.of(context).flurry,
      ),
    );
  }

  Widget _rankScoreRow() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _rankText(),
      const SizedBox(height: 5),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star, size: 18, color: HiemalPalette.of(context).glacier),
          const SizedBox(width: 5),
          _scoreText(),
        ],
      ),
      _usersText(userCountFormat.format(contentDetailed?.numScoringUsers ?? 0)),
    ]);
  }

  String _getAiredString() {
    return widget.category.equals("anime")
        ? ((contentDetailed?.startSeason?.season?.toString().capitalize() ??
                "?") +
            " " +
            (contentDetailed?.startSeason?.year?.toString() ?? "?"))
        : ((contentDetailed?.serialization?.map((e) => e.name).join(", ")) ??
            "?");
  }

  String _getStudiosString() {
    if (widget.category.equals("anime")) {
      return contentDetailed?.studios?.map((e) => e.name).join(", ") ?? "?";
    } else {
      return contentDetailed?.authors
              ?.map((e) => e.author.firstName)
              .join(", ") ??
          "?";
    }
  }

  String _getMediaString({bool phone = false}) {
    String type = contentDetailed?.mediaType?.toUpperCase() ?? "?";
    String count = "";
    if (widget.category.equals("anime")) {
      count = contentDetailed?.numEpisodes != null &&
              contentDetailed!.numEpisodes != 0
          ? "(${contentDetailed!.numEpisodes} eps)"
          : "";
    } else {
      count = contentDetailed?.numVolumes != null &&
              contentDetailed!.numVolumes != 0
          ? "(${contentDetailed!.numVolumes} vols)"
          : "";
    }
    if (phone) {
      return count.isEmpty
          ? type
          : '$type · ${count.substring(1, count.length - 1)}';
    }
    return "$type $count";
  }

  Widget get _titleWidget {
    final palette = HiemalPalette.of(context);
    return Padding(
      padding: EdgeInsets.zero,
      child: SizedBox(
        height: _isPhone ? 62 : 40,
        width: double.infinity,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: AutoSizeCopyText(
            animeTitle,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: _isPhone ? 26 : 27,
              height: _isPhone ? 31 / 26 : null,
              fontWeight: FontWeight.w700,
              letterSpacing: _isPhone ? -0.7 : -0.8,
              color: palette.glacier,
            ),
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.start,
          ),
        ),
      ),
    );
  }

  Widget get animeTitleWidget {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          animeTitle,
          style: TextStyle(fontSize: 24.0),
        ),
        langChangeWidget()
      ],
    );
  }

  String get animeTitle => titleLang == TitleLang.ro
      ? (contentDetailed?.title?.toString() ?? widget.node?.title ?? "?")
      : contentDetailed?.alternateTitles == null
          ? '?'
          : titleLang == TitleLang.en
              ? contentDetailed.alternateTitles.en.toString().equals("")
                  ? (widget.node?.title ?? contentDetailed?.title?.toString())
                  : contentDetailed.alternateTitles.en.toString()
              : contentDetailed.alternateTitles.ja.toString().equals("")
                  ? (widget.node?.title ?? contentDetailed?.title?.toString())
                  : contentDetailed.alternateTitles.ja;

  Widget _heroWrapper(Widget child) {
    final id = widget.node?.id ?? contentDetailed?.id;
    final tag = widget.heroTag ?? (id == null ? null : 'poster-$id');
    return tag == null || _url.isEmpty ? child : posterHero(tag, _url, child);
  }

  String get _url =>
      widget.node?.mainPicture?.large ??
      contentDetailed?.mainPicture?.large ??
      widget.node?.mainPicture?.medium ??
      contentDetailed?.mainPicture?.medium ??
      "";

  /// [animeCard] without its corner controls.
  Widget _posterArt() => _animeCard(controls: false);

  Widget get animeCard => _animeCard();

  Widget _animeCard({bool controls = true}) {
    final urlList = [_url];
    if (!nullOrEmpty(contentDetailed?.pictures)) {
      List<String> list = (contentDetailed.pictures as List<Picture>)
          .map((e) => e.large ?? e.medium ?? "")
          .toList();
      urlList.addAll(list);
    }

    // Calculate responsive dimensions
    // Fixed height removed to allow natural scaling based on parent constraints
    final aspectRatio = 2 / 3; // Standard poster ratio

    return _heroWrapper(
      AspectRatio(
        aspectRatio: aspectRatio,
        // SizedBox removed, so it fills width
        child: Stack(
          children: [
            HiemalPressScale(
              child: InkWell(
                onTap: () => zoomInImageList(context, urlList),
                borderRadius: HiemalShape.poster,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final decodeWidth = decodeWidthFor(
                      context,
                      width: constraints.maxWidth,
                      height: constraints.maxHeight,
                    );
                    return CachedNetworkImage(
                      imageUrl: urlList.first,
                      memCacheWidth: decodeWidth,
                      placeholder: (context, url) => posterSkeleton(context,
                          radius: HiemalShape.radiusPoster),
                      errorWidget: (context, url, error) =>
                          loadingError(context),
                      // Custom imageBuilder gets the unresized provider;
                      // resize it here like the home posters do.
                      imageBuilder: (context, imageProvider) => Ink(
                        decoration: BoxDecoration(
                            borderRadius: HiemalShape.poster,
                            image: DecorationImage(
                                fit: BoxFit.cover,
                                alignment: Alignment.topCenter,
                                image: ResizeImage.resizeIfNeeded(
                                    decodeWidth, null, imageProvider))),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (controls)
              Positioned(top: 5, right: 5, child: langChangeWidget()),
            if (controls && contentDetailed != null)
              Positioned(bottom: 5, right: 5, child: _contentCardBottom()),
          ],
        ),
      ),
    );
  }

  Widget _contentCardBottom() {
    const double btnSize = 40;
    const double radius = 12;
    final palette = HiemalPalette.of(context);

    return Material(
      color: Colors.transparent,
      elevation: 0,
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        decoration: BoxDecoration(
          color: palette.drift,
          border: Border.all(color: palette.rime),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Material(
              color: Colors.transparent,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(radius),
                bottomLeft: Radius.circular(radius),
              ),
              child: InkWell(
                onTap: null,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(radius),
                  bottomLeft: Radius.circular(radius),
                ),
                child: SizedBox(
                  width: btnSize,
                  height: btnSize,
                  child: Center(
                      child: BookmarkTag(
                    type: BookmarkType.values.byName(widget.category),
                    id: _id,
                    data: _getNode(),
                  )),
                ),
              ),
            ),
            // Divider between segments
            Container(
              width: 1,
              height: btnSize * .6,
              color: Theme.of(context).dividerColor.withValues(
                  alpha: Theme.of(context).brightness == Brightness.dark
                      ? 0.3
                      : 0.2),
            ),
            // Right segment: Info
            Material(
              color: Colors.transparent,
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(radius),
                bottomRight: Radius.circular(radius),
              ),
              child: InkWell(
                onTap: () => _openMoreInfo(),
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(radius),
                  bottomRight: Radius.circular(radius),
                ),
                child: const SizedBox(
                  width: btnSize,
                  height: btnSize,
                  child: Center(child: Icon(Icons.info)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Node _getNode() {
    return Node(
      id: _id,
      title: _title,
      nodeCategory: widget.category,
      mainPicture: Picture(large: _url, medium: _url),
    );
  }

  Future<bool> _openMoreInfo() {
    return openAlertDialog(
      context: context,
      title: S.current.More_Information,
      useDefaultBtns: false,
      additionalAction: alertButton(context, S.current.Close),
      contentPadding:
          const EdgeInsets.symmetric(vertical: 10.0, horizontal: 5.0),
      insetPadding: EdgeInsets.symmetric(horizontal: 10.0, vertical: 24.0),
      content: MoreInfoAnime(
        category: widget.category,
        contentDetailed: contentDetailed,
        horizPadding: 0,
        isModal: true,
        additionalTitles: animeDetailedHtml?.additionalTitles,
      ),
    );
  }

  Future<bool> _editAnimeMangaTabs() {
    final tabs = isAnime
        ? user.pref.animeMangaPagePreferences.animeTabs
        : user.pref.animeMangaPagePreferences.mangaTabs;
    return openAlertDialog(
      context: context,
      title: S.current.Customize_tabs,
      useDefaultBtns: false,
      additionalAction: alertButton(context, S.current.Close),
      contentPadding:
          const EdgeInsets.symmetric(vertical: 10.0, horizontal: 15.0),
      insetPadding: EdgeInsets.symmetric(horizontal: 10.0, vertical: 24.0),
      content: SizedBox(
        height: MediaQuery.of(context).size.height,
        width: 320.0,
        child: SingleChildScrollView(
          child: AnimeMangaPageTabEdit(
            '',
            tabs,
            onListChange: () {
              user.setIntance(shouldNotify: false, updateAuth: false);
              updateVisibleSections();
            },
            showAccordion: false,
          ),
        ),
      ),
    );
  }

  String _getShareableContent() {
    return HiemalPathUtils.browserUrl(
      HiemalNode(
        category: widget.category,
        id: _id,
        title: _title.getFormattedTitleForHtml(),
      ),
    );
  }

  void _onMultiGenreSearch() {
    if (nullOrEmpty(contentDetailed?.genres)) return;
    final genresL = contentDetailed.genres as List<MalGenre>;
    final genres =
        genresL.take(5).map((g) => convertGenre(g, widget.category)).toList();
    final filter = (widget.category.equals("anime")
        ? CustomFilters.genresAnimeFilter
        : CustomFilters.genresMangaFilter)
      ..includedOptions = [...genres];
    gotoPage(
      context: context,
      newPage: GeneralSearchScreen(
        autoFocus: false,
        category: widget.category,
        filterOutputs: {'genres': filter},
      ),
    );
  }
}

/// Fixed-height pinned tab strip for the phone detail slivers: sits below
/// the header unit in flow, then pins underneath the toolbar while the
/// sections scroll. Height includes the fade tail below the strip.
class _PinnedTabBarDelegate extends SliverPersistentHeaderDelegate {
  const _PinnedTabBarDelegate({required this.child, required this.height});

  final PreferredSizeWidget child;
  final double height;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return child;
  }

  @override
  bool shouldRebuild(covariant _PinnedTabBarDelegate oldDelegate) =>
      oldDelegate.height != height || oldDelegate.child != child;
}

/// Metadata block placeholder: the media line plus label/value pairs.
class _HeaderMetaSkeleton extends StatelessWidget {
  const _HeaderMetaSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SkeletonBox(height: 12, width: 150, radius: 6),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (var i = 0; i < 4; i++)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  SkeletonBox(height: 9, width: 46, radius: 5),
                  SizedBox(height: 4),
                  SkeletonBox(height: 12, width: 68, radius: 6),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// Tablet header placeholder, shaped like rank, score and the metadata wrap.
class _TabletHeaderSkeleton extends StatelessWidget {
  const _TabletHeaderSkeleton();

  @override
  Widget build(BuildContext context) {
    return SkeletonShimmer(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SkeletonBox(height: 14, width: 120, radius: 6),
          const SizedBox(height: 10),
          const SkeletonBox(height: 30, width: 90, radius: 8),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 10,
            children: [
              for (var i = 0; i < 6; i++)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    SkeletonBox(height: 9, width: 46, radius: 5),
                    SizedBox(height: 4),
                    SkeletonBox(height: 12, width: 74, radius: 6),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
