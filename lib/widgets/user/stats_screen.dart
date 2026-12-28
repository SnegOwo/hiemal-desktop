import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:collection/collection.dart';
import 'package:hiemal/util/list_status.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/widgets/shell/profile_header.dart';
import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/util/account_links.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/side_bar.dart';
import 'package:hiemal/screens/characterscreen.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/screens/moreinfo.dart';
import 'package:hiemal/screens/plainscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/insight_service.dart';
import 'package:hiemal/util/monthly_stats.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/barchart.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/hiemal/fade_blur.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/widgets/home/accordion.dart';
import 'package:hiemal/widgets/slivers.dart';
import 'package:hiemal/widgets/user/charts/distributed_chart.dart';
import 'package:hiemal/widgets/user/charts/stats_chart.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:hiemal/widgets/user/monthly_stats_card.dart';
import 'package:hiemal/widgets/loading/skeleton.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal_commons/src/model/hiemal/user_history.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/util/responsive_helper.dart';
import 'package:intl/intl.dart';

List<Color> _ladder(HiemalPalette p) =>
    [p.glacier, p.flurry, p.rimeStrong, p.rime, p.snowbank];

/// Donut segments: grey ladder with stronger steps. On dark the dominant
/// segment steps down from glacier (near-white, merges with the labels) to
/// flurry; on light glacier is already dark ink, so it stays first.
List<Color> _donutLadder(HiemalPalette p) {
  final steps = [
    p.glacier,
    p.flurry,
    p.rimeStrong,
    p.rime,
    p.snowbank,
    p.drift
  ];
  final start = p.glacier.computeLuminance() > 0.5 ? 1 : 0;
  return steps.sublist(start, start + 5);
}

int getStatusColor(int index) {
  final at = user.pref.userchart.tryAt(index);
  if (at == null || at == -1) {
    return _ladder(HiemalPalette.dark)[index].toARGB32();
  } else {
    return at;
  }
}

class UserStatsScreen extends StatefulWidget {
  final String username;
  final bool isSelf;
  final ScrollController? scrollController;

  /// False when the caller already shows the banner identity (userpop
  /// header), so the profile keeps a single avatar instead of duplicates.
  final bool showIdentity;
  const UserStatsScreen(
      {super.key,
      required this.username,
      this.isSelf = true,
      this.scrollController,
      this.showIdentity = true});

  @override
  State<UserStatsScreen> createState() => _UserStatsScreenState();
}

class _UserStatsScreenState extends State<UserStatsScreen> {
  ExternalUserProfile? externalUser;
  String _category = 'anime';
  Map<String, IconData> _genderTypesMap = {
    "male": Icons.male,
    "female": Icons.female
  };
  UserInsights? _insights;

  /// How many entries stand where, for the desktop page.
  Map<String, int> _standing = const {};
  MonthlyWatchStats? _monthlyStats;
  bool _monthlyLoading = false;
  int _profileRevision = 0;
  int _statsRequest = 0;

  bool get _isAniList => user.provider == AccountProvider.anilist;
  Map<int, String?> _picturesById = {};
  late Future<UserProf?> _userProfFuture;

  bool get _desktopSolidBar =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  double get _profileTopGap => !widget.showIdentity && _desktopSolidBar
      ? 0.0
      : HiemalFadeStrip.profileTail;

  @override
  void initState() {
    super.initState();
    _profileRevision = user.profileRevision;
    user.addListener(_onUserChanged);
    _userProfFuture = _getUserProfileFuture();
    // Post-frame: this page is built during the PageView swipe into the
    // stats tab; starting the Jikan fetch + full-list insights fetch in
    // initState competed with the swipe/sheet-open frames.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _setExternalData();
      if (user.status == AuthStatus.AUTHENTICATED) _setUserInsights();
    });
  }

  /// A list edit or another account: the numbers here are out of date.
  void _onUserChanged() {
    if (!mounted || !widget.isSelf) return;
    if (user.profileRevision == _profileRevision) return;
    _profileRevision = user.profileRevision;
    _userProfFuture = MalUser.getUserInfo(
        fields: const ["anime_statistics", "manga_statistics"],
        fromCache: false);
    if (user.status == AuthStatus.AUTHENTICATED) _setUserInsights();
    setState(() {});
  }

  @override
  void dispose() {
    user.removeListener(_onUserChanged);
    super.dispose();
  }

  void _setExternalData() async {
    // Jikan is MAL data; AniList brings its own statistics.
    if (_isAniList) return;
    // Jikan directly: ExternalApi (Tenrai) is dead and always returned
    // null, which zeroed every friend/self manga statistic here.
    try {
      externalUser = await MalUser.fetchExternalUserProfile(widget.username);
    } catch (e) {
      logHiemal(e);
    }
    if (mounted) setState(() {});
  }

  void _setUserInsights() async {
    final category = _category;
    final request = ++_statsRequest;
    bool gone() => !mounted || request != _statsRequest;
    List<BaseNode> nodes;
    try {
      nodes = (await MalUser.getAllUserList(widget.username, category)).data ??
          const [];
    } catch (e) {
      logHiemal(e);
      nodes = const [];
    }
    if (gone()) return;
    setState(() {
      _picturesById = {
        for (final node in nodes)
          if (node.content?.id != null)
            node.content!.id!: node.content?.mainPicture?.large ??
                node.content?.mainPicture?.medium,
      };
      _insights = UserInsights(nodes, category);
      _standing = {};
      for (final node in nodes) {
        final status = listStatusOf(node)?.status;
        if (status != null) {
          _standing.update(status, (n) => n + 1, ifAbsent: () => 1);
        }
      }
      _monthlyStats = null;
      _monthlyLoading = nodes.isNotEmpty;
    });
    if (nodes.isEmpty) {
      setState(
          () => _monthlyStats = MonthlyWatchStats.empty(category: category));
      return;
    }
    UserHistoryData? history;
    // AniList has no such feed; the dates on its list still fill the months.
    if (!_isAniList) {
      try {
        history =
            await HiemalApi.i.getUserHistory(widget.username, type: category);
      } catch (e) {
        logHiemal(e);
      }
      if (gone()) return;
    }
    setState(() {
      _monthlyStats = MonthlyWatchStats.fromHistory(
        history,
        category,
        pictureById: _picturesById,
        list: nodes,
      );
      _monthlyLoading = false;
    });
  }

  var mangaList = [S.current.Reading, 'CMPL', 'On Hold', 'Dropped', 'PTR'];
  var animeList = [S.current.Watching, 'CMPL', 'On Hold', 'Dropped', 'PTW'];

  List<String> titleList(String category) => ShellScope.of(context)
      // There is room for whole words.
      ? [
          category.equals('anime') ? S.current.Watching : S.current.Reading,
          'Completed',
          'On hold',
          'Dropped',
          'Planned',
        ]
      :
      (category.equals("anime") ? animeList : mangaList).toList();

  Widget _loading() =>
      _ProfileLoadingSkeleton(showIdentity: widget.showIdentity);

  // Manga hero sources, in order: Jikan external, MAL manga_statistics on
  // UserProf (self fetch already requests it), then list-derived aggregates
  // from the same fetch that feeds the charts. '?' only while none loaded.
  bool get _insightsReady =>
      _insights != null && _insights!.category == _category;

  String _meanScore(UserProf? userProf) {
    if (!_category.equals("anime")) {
      final mean = externalUser?.statistics?.manga?.meanScore ??
          userProf?.mangaStatistics?.meanScore ??
          (_insightsReady ? _insights!.meanScore : null);
      return '${mean?.toStringAsFixed(2) ?? "?"} ';
    }
    return (externalUser?.statistics?.anime?.meanScore?.toStringAsFixed(2) ??
            userProf?.animeStatistics?.meanScore?.toStringAsFixed(2) ??
            "?") +
        " ";
  }

  String _entries(UserProf? userProf) {
    if (!_category.equals("anime")) {
      final entries = externalUser?.statistics?.manga?.totalEntries ??
          userProf?.mangaStatistics?.numItems?.toInt() ??
          (_insightsReady ? _insights!.entryCount : null);
      return entries?.toString() ?? "?";
    }
    return (externalUser?.statistics?.anime?.totalEntries?.toStringAsFixed(0) ??
        userProf?.animeStatistics?.numItems?.toStringAsFixed(0) ??
        "?");
  }

  String _days(UserProf? userProf) {
    if (!_category.equals("anime")) {
      final days = externalUser?.statistics?.manga?.daysRead ??
          userProf?.mangaStatistics?.numDaysRead;
      return days?.toStringAsFixed(2) ?? "?";
    }
    return (userProf?.animeStatistics?.numDaysWatched?.toStringAsFixed(2) ??
        externalUser?.statistics?.anime?.daysWatched?.toStringAsFixed(2) ??
        "?");
  }

  String _soFar(UserProf? userProf) {
    if (!_category.equals("anime")) {
      final chapters = externalUser?.statistics?.manga?.chaptersRead ??
          userProf?.mangaStatistics?.numChapters?.toInt() ??
          (_insightsReady ? _insights!.chaptersRead : null);
      final volumes = externalUser?.statistics?.manga?.volumesRead ??
          userProf?.mangaStatistics?.numVolumes?.toInt() ??
          (_insightsReady ? _insights!.volumesRead : null);
      return '${chapters ?? "?"} Chps - ${volumes ?? "?"} Vols';
    }
    return ((externalUser?.statistics?.anime?.episodesWatched?.toString() ??
            userProf?.animeStatistics?.numEpisodes?.toStringAsFixed(0) ??
            "0") +
        " ${S.current.Episodes}");
  }

  String _gender(UserProf? userProf) {
    return (_trimToNull(userProf?.gender) ??
            _trimToNull(externalUser?.gender) ??
            S.current.UNKNOWN)
        .toLowerCase();
  }

  String _location(UserProf? userProf) {
    return _trimToNull(userProf?.location) ??
        _trimToNull(externalUser?.location) ??
        S.current.UNKNOWN;
  }

  String _birthDay(UserProf? userProf) {
    return _date(userProf?.birthday) ??
        _trimToNull(externalUser?.birthday) ??
        S.current.UNKNOWN;
  }

  String? _trimToNull(String? value) {
    if (value == null) return null;
    if (value.isBlank) return null;
    return value;
  }

  String? _date(DateTime? date) {
    if (date == null) return null;
    return DateFormat.yMEd().format(date);
  }

  void _onCategoryChange(value) {
    _category = contentTypes[value];
    _monthlyStats = null;
    _setUserInsights();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return CFutureBuilder<UserProf?>(
      future: _userProfFuture,
      done: (sp) => _statsBuilder(sp.data),
      loadingChild: _loading(),
    );
  }

  Future<UserProf?> _getUserProfileFuture() async {
    if (widget.isSelf) {
      return UserProfService.i.userProf;
    } else {
      return MalUser.getUserInfo(username: widget.username, fromCache: true);
    }
  }

  Widget _statsBuilder(UserProf? userProf) {
    if (userProf == null) return _loading();
    final prof = userProf;
    // Wide desktop dashboard at >=1024dp available width; below that
    // the narrow sliver stack is byte-identical to before.
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth < (ShellScope.of(context) ? 860 : 1024)) return _statsNarrow(prof);
      return CustomScrollView(
        controller: widget.scrollController,
        slivers: _wideSlivers(prof),
      );
    });
  }

  Widget _statsNarrow(UserProf? userProf) {
    if (userProf == null) return _loading();
    return CustomScrollView(
      controller: widget.scrollController,
      slivers: [
        // When identity lives in the host header the toggle is the first
        // row; it must start below the host's below-bar fade tail at rest,
        // or the gradient eats its top edge (see userpop_collapse_test).
        if (widget.showIdentity)
          SB.lh10
        else
          SliverWrapper(SizedBox(height: _profileTopGap)),
        if (widget.showIdentity) ...[
          SliverWrapper(ProfileIdentity(userProf)),
          SB.lh10,
        ],
        _categorySelector(),
        SB.lh10,
        _profileSection(userProf),
        if (_monthlyLoading || _monthlyStats != null) ...[
          SB.lh10,
          SliverWrapper(_monthlyCard()),
        ],
        if (_insights?.category == _category)
          SliverWrapper(HiemalStagger(
              key: ValueKey('fmt-$_category'),
              index: 1,
              child: FormatSummary(
                  _insights!.distributionMap[Distribution.mediaType]!,
                  totalEntries: _insights!.entryCount))),
        SB.lh10,
        AnimeMangaPlayingChart(
          key: ValueKey('playing-chart-$_category'),
          userProf: userProf,
          category: _category,
          externalUser: externalUser,
          isSelf: widget.isSelf,
        ),
        if (user.status == AuthStatus.AUTHENTICATED) ...[
          if (_insights == null || _insights!.category != _category)
            ..._loadingCards
          else
            ..._advancedChartWidgets(_insights!),
        ],
        SB.lh40,
      ],
    );
  }

  SliverWrapper _wideSliver(Widget child) {
    final gutter = ResponsiveHelper.getHorizontalPadding(context)
        .clamp(24.0, 32.0)
        .toDouble();
    return SliverWrapper(Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          child: child,
        ),
      ),
    ));
  }

  /// The desktop page: numbers set in type, one bar for how the list stands.
  Widget _numbers(UserProf prof) {
    final soFar = _soFar(prof).split(' ');
    final volumes = _soFar(prof).split('-').last.trim();
    return ProfileNumbers(
      count: _CountUpNumber(soFar.first,
          key: ValueKey('numbers-$_category'),
          style: ProfileNumbers.bigStyle(context)),
      unit: _animeSelected ? 'episodes' : 'chapters',
      facts: [
        (_entries(prof), 'on the list'),
        (_days(prof), 'days of it'),
        (_meanScore(prof).trim(), 'on average'),
        if (!_animeSelected && int.tryParse(volumes.split(' ').first) != null)
          (volumes.split(' ').first, 'volumes'),
      ].where((fact) => fact.$1 != '?').toList(),
      statuses: [
        for (final (status, label) in [
          ('completed', 'Completed'),
          _animeSelected ? ('watching', 'Watching') : ('reading', 'Reading'),
          ('on_hold', 'On hold'),
          ('dropped', 'Dropped'),
          _animeSelected
              ? ('plan_to_watch', 'Planned')
              : ('plan_to_read', 'Planned'),
        ])
          (label, _standing[status] ?? 0),
      ],
      toggle: AnimeMangaChangeWidget(
        dense: true,
        category: _category,
        onCategoryChange: (value) =>
            _onCategoryChange(contentTypes.indexOf(value)),
      ),
    );
  }

  /// Two columns that fill themselves, so cards of different heights leave no
  /// holes between them.
  Widget _columns(UserInsights insights) {
    Widget column(int first, List<Widget> cards) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, card) in cards.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: HiemalStagger(
                      key: ValueKey('column-$_category-$first-$i'),
                      index: first + i * 2,
                      child: card),
                ),
            ],
          ),
        );
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      column(0, [
        _StatsHoverCard(
            padding: EdgeInsets.zero,
            child: FormatSummary(insights.distributionMap[Distribution.mediaType]!,
                totalEntries: insights.entryCount, wide: true)),
        _scoreDistribution(
            insights.statusScoreDistributionMap, insights.unrankedShows ?? 0,
            wide: true),
        _studioAuthorDistribution(insights, wide: true),
      ]),
      const SizedBox(width: 12),
      column(1, [
        if (_animeSelected) _sourceDistribution(insights, wide: true),
        _genreDistribution(insights, wide: true),
        if (insights.iLikeItTheyHateIt.isNotEmpty)
          _StatsHoverCard(
              padding: const EdgeInsets.all(8),
              child: _iLikeItTheyHateItWidget(insights, wide: true)),
      ]),
    ]);
  }

  List<Widget> _wideSlivers(UserProf userProf) {
    final shell = ShellScope.of(context) && !widget.showIdentity;
    final p = HiemalPalette.of(context);
    Widget stag(String tag, int i, Widget child) => HiemalStagger(
        key: ValueKey('wide-$tag-$_category-$i'), index: i, child: child);
    final progress = _soFar(userProf).split(' ');
    final heroRaw = progress.first;
    final rest = progress.skip(1).join(' ');
    final volumes = _animeSelected ? null : rest.split('-').last.trim();
    Widget mini(int i, Color dot, String raw, String label, {String? sub}) {
      return stag(
          'stat',
          i,
          _StatsHoverCard(
            child: SizedBox(
              height: 160,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(spacing: 6, children: [
                      ColoredBox(
                          color: dot,
                          child: const SizedBox.square(dimension: 9)),
                      Flexible(
                          child: Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _caption(p).copyWith(color: p.glacier))),
                    ]),
                    const Spacer(),
                    FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: _CountUpNumber(raw,
                            key: ValueKey('wide-stat-$label-$_category'),
                            style: TextStyle(
                                fontFamily: 'Geist',
                                fontWeight: FontWeight.w800,
                                fontSize: 40,
                                height: 1,
                                letterSpacing: -1.6,
                                color: p.glacier))),
                    if (sub != null) Text(sub, style: _caption(p)),
                  ]),
            ),
          ));
    }

    final insights = _insights;
    final insightsReady = insights != null && insights.category == _category;
    final hasIlike = insightsReady && insights!.iLikeItTheyHateIt.isNotEmpty;
    return [
      if (shell)
        _wideSliver(_numbers(userProf))
      else ...[
      if (widget.showIdentity)
        SB.lh10
      else
        SliverWrapper(SizedBox(height: _profileTopGap)),
      // Row 1: identity left, anime/manga toggle right.
      _wideSliver(Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        if (widget.showIdentity) Expanded(child: ProfileIdentity(userProf)),
        if (widget.showIdentity) SB.w10,
        if (widget.showIdentity)
          SizedBox(
            width: 300,
            child: _AnimeMangaToggle(
              selectedIndex: contentTypes.indexOf(_category),
              onChanged: _onCategoryChange,
            ),
          )
        else ...[
          Expanded(
            child: Text(
              S.current.Stats,
              style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: p.glacier,
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 300,
            child: _AnimeMangaToggle(
              selectedIndex: contentTypes.indexOf(_category),
              onChanged: _onCategoryChange,
            ),
          ),
        ],
      ])),
      SB.lh10,
      // Stat-card row: hero total + Entries/Mean/Days/Episodes-or-Chapters,
      // existing animated counters staggered 0-4.
      _wideSliver(Row(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
                flex: 2,
                child: stag(
                    'stat',
                    0,
                    _StatsHoverCard(
                      child: SizedBox(
                        height: 160,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(S.current.So_far, style: _caption(p)),
                              FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: _CountUpNumber(heroRaw,
                                      key: ValueKey('sofar-$_category'),
                                      style: TextStyle(
                                          fontFamily: 'Geist',
                                          fontWeight: FontWeight.w800,
                                          fontSize: 56,
                                          height: 1,
                                          letterSpacing: -2.24,
                                          color: p.glacier))),
                              const Spacer(),
                              Row(spacing: 16, children: [
                                Expanded(
                                    child: ProfileStat(
                                        S.current.Location, _location(userProf),
                                        meta: true)),
                                Expanded(
                                    child: ProfileStat(
                                        S.current.BirthDay, _birthDay(userProf),
                                        meta: true)),
                              ]),
                            ]),
                      ),
                    ))),
            Expanded(
                child:
                    mini(1, p.glacier, _entries(userProf), S.current.Entries)),
            Expanded(
                child: mini(2, p.flurry, _meanScore(userProf).trim(),
                    S.current.Mean_Score)),
            Expanded(
                child: mini(3, p.rimeStrong, _days(userProf), S.current.Days)),
            Expanded(
                child: mini(4, p.rime, heroRaw,
                    _animeSelected ? S.current.Episodes : S.current.Chapters,
                    sub: volumes)),
          ])),
      ],
      if (_monthlyLoading || _monthlyStats != null) ...[
        SB.lh10,
        _wideSliver(_monthlyCard()),
      ],
      if (shell) ...[
        SB.lh10,
        _wideSliver(insightsReady
            ? _columns(insights!)
            : const _ChartSkeletonCard(height: 320)),
      ] else ...[
      SB.lh10,
      // Row 2: playing chart flex 2 + donut flex 1.
      _wideSliver(Row(
          spacing: 16,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AnimeMangaPlayingChart(
                key: ValueKey('playing-chart-$_category'),
                userProf: userProf,
                category: _category,
                externalUser: externalUser,
                isSelf: widget.isSelf,
                wide: true,
              ),
            ),
            if (insightsReady)
              Expanded(
                  child: HiemalStagger(
                      key: ValueKey('fmt-$_category'),
                      index: 1,
                      child: _StatsHoverCard(
                          child: FormatSummary(
                              insights!
                                  .distributionMap[Distribution.mediaType]!,
                              totalEntries: insights!.entryCount,
                              wide: true)))),
          ])),
      if (user.status == AuthStatus.AUTHENTICATED) ...[
        if (!insightsReady) ...[
          for (int i = 0; i < 3; ++i)
            _wideSliver(const Padding(
              padding: EdgeInsets.only(top: 10),
              child: _ChartSkeletonCard(height: 320),
            )),
        ] else ...[
          SB.lh10,
          // Row 3: score + genre side by side.
          _wideSliver(
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: stag(
                    'adv',
                    3,
                    _scoreDistribution(insights!.statusScoreDistributionMap,
                        insights!.unrankedShows ?? 0,
                        wide: true))),
            Expanded(
                child:
                    stag('adv', 4, _genreDistribution(insights!, wide: true))),
          ])),
          SB.lh10,
          // Row 4: source/studio-author column + unhyped list.
          _wideSliver(
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  if (_animeSelected) ...[
                    stag('adv', 6, _sourceDistribution(insights!, wide: true)),
                    SB.h10,
                  ],
                  stag('adv', 7,
                      _studioAuthorDistribution(insights!, wide: true)),
                ])),
            if (hasIlike) ...[
              const SizedBox(width: 12),
              Expanded(
                  child: stag(
                      'adv',
                      5,
                      _StatsHoverCard(
                          padding: const EdgeInsets.all(8),
                          child: _iLikeItTheyHateItWidget(insights!,
                              wide: true)))),
            ],
          ])),
        ],
      ],
      ],
      SB.lh40,
    ];
  }

  List<Widget> get _loadingCards {
    return [
      for (int i = 0; i < 3; ++i)
        SliverWrapper(const Padding(
          padding: EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: _ChartSkeletonCard(height: 320),
        )),
    ];
  }

  Widget _monthlyCard() {
    final stats = _monthlyStats;
    final reduce = HiemalMotion.reduceMotion(context);
    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : HiemalMotion.standard,
      switchInCurve: HiemalMotion.enter,
      switchOutCurve: HiemalMotion.air,
      transitionBuilder: HiemalFadeBlur.switcher,
      child: stats != null
          ? MonthlyStatsCard(
              key: ValueKey('monthly-${stats.category}'),
              data: stats,
            )
          : const _MonthlyStatsSkeletonCard(key: ValueKey('monthly-skeleton')),
    );
  }

  SliverWrapper _categorySelector() {
    return SliverWrapper(_AnimeMangaToggle(
      selectedIndex: contentTypes.indexOf(_category),
      onChanged: _onCategoryChange,
    ));
  }

  List<Widget> _advancedChartWidgets(UserInsights insights) {
    Widget stag(int i, Widget child) => HiemalStagger(
        key: ValueKey('adv-$_category-$i'), index: i, child: child);
    return [
      SB.lh10,
      SliverWrapper(stag(
          3,
          _scoreDistribution(insights.statusScoreDistributionMap,
              insights.unrankedShows ?? 0))),
      SB.lh10,
      SliverWrapper(stag(4, _genreDistribution(insights))),
      SB.lh10,
      if (insights.iLikeItTheyHateIt.isNotEmpty)
        SliverWrapper(stag(5, _iLikeItTheyHateItWidget(insights))),
      // Media/format radar removed: FormatSummary donut shows the same map.
      if (_animeSelected) ...[
        SB.lh10,
        SliverWrapper(stag(6, _sourceDistribution(insights))),
      ],
      SB.lh10,
      SliverWrapper(stag(7, _studioAuthorDistribution(insights))),
      SB.lh10,
    ];
  }

  Widget _sourceDistribution(UserInsights insights, {bool wide = false}) {
    return ScoreItemDistributionWidget(
      wide: wide,
      scoreItemMap: insights.distributionMap[Distribution.source]!,
      titleList: titleList(_category),
      category: _category,
      title: S.current.Source,
      notEnoughDataMsg: S.current.No_Enough_Data_To_generate_Graph_Info,
      onItemName: (ScoreItem item) => item.source,
      itemColumnName: S.current.Source,
    );
  }

  Widget _iLikeItTheyHateItWidget(UserInsights insights, {bool wide = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 25.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                  child: Text(S.current.I_Liked_It_They_Hated_It,
                      style: Theme.of(context).textTheme.titleLarge)),
              SB.w10,
              IconButton(
                onPressed: () => gotoPage(
                  context: context,
                  newPage: TitlebarScreen(
                    CustomScrollWrapper([
                      _ILikeItTheyHateItList(insights, DisplayType.list_vert)
                    ]),
                    appbarTitle: S.current.I_Liked_It_They_Hated_It,
                  ),
                ),
                icon: Icon(
                  Icons.arrow_forward_ios_rounded,
                ),
              )
            ],
          ),
        ),
        SB.h20,
        SizedBox(
          // The horizontal cards are ~215dp tall (poster 180/1.4 + card
          // bar + title + genres). 260 left a visible empty band under
          // every card on the wide dashboard, so the rails hug their
          // content there. Narrow keeps the taller breathing room.
          height: wide ? 224.0 : 260.0,
          child: _ILikeItTheyHateItList(insights),
        ),
      ],
    );
  }

  ContentListWidget _ILikeItTheyHateItList(
    UserInsights insights, [
    DisplayType displayType = DisplayType.list_horiz,
  ]) {
    return ContentListWidget(
      displayType: displayType,
      contentList: insights.iLikeItTheyHateIt.map((e) => e.baseNode).toList(),
      padding: EdgeInsets.symmetric(
        horizontal: displayType == DisplayType.list_horiz ? 40.0 : 0,
        vertical: displayType == DisplayType.list_vert ? 20.0 : 0,
      ),
      category: _category,
      updateCacheOnEdit: true,
      showBackgroundImage: false,
      returnSlivers: displayType == DisplayType.list_vert,
      showSelfScoreInsteadOfStatus: true,
    );
  }

  final _genreFilters = [
    S.current.Genres,
    S.current.Explicit_Genres,
    S.current.Themes,
    S.current.Demographics,
  ];

  Widget _genreDistribution(UserInsights insights, {bool wide = false}) {
    return ScoreItemDistributionWidget(
      wide: wide,
      title: S.current.Genre_Distribution,
      scoreItemMap: insights.distributionMap[Distribution.genre]!,
      titleList: titleList(_category),
      notEnoughDataMsg: S.current.No_Enough_Data_To_generate_Graph,
      category: _category,
      onItemName: (item) {
        if (item.genre != null) {
          return convertGenre(item.genre!, _category);
        }
        return null;
      },
      availableFilters: _genreFilters,
      onItemFilter: (item, selectedFilter) {
        final genre = item.genre;
        if (genre != null) {
          final genreStr = convertGenre(genre, _category);
          final category = Mal.getGenreCategory(genreStr);
          return category.equals(selectedFilter);
        }
        return false;
      },
      onItemPress: (ScoreItem item) {
        if (item.genre != null) {
          onGenrePress(item.genre!, _category, context);
        }
      },
      itemColumnName: S.current.Genres,
    );
  }

  Widget _studioAuthorDistribution(UserInsights insights, {bool wide = false}) {
    return ScoreItemDistributionWidget(
      wide: wide,
      scoreItemMap: insights.distributionMap[Distribution.studio_author]!,
      titleList: titleList(_category),
      category: _category,
      title: _animeSelected
          ? S.current.Studio_Distribution
          : S.current.Author_Distribution,
      notEnoughDataMsg: S.current.No_Enough_Data_To_generate_Graph_Info,
      onItemName: (ScoreItem item) {
        if (_animeSelected) {
          return item.studio?.name?.trim();
        } else {
          return item.author?.author?.firstName;
        }
      },
      onItemPress: _animeSelected
          ? (ScoreItem item) {
              final studio = item.studio;
              if (studio != null) {
                onStudioTap(studio, context);
              }
            }
          // AniList numbers its people its own way: no page for them here.
          : _isAniList ? null : (ScoreItem item) {
              final id = item.author?.author?.id;
              if (id != null) {
                gotoPage(
                  context: context,
                  newPage: CharacterScreen(
                    id: id,
                    charaCategory: 'person',
                  ),
                );
              }
            },
      itemColumnName: _animeSelected ? S.current.Studios : S.current.Authors,
    );
  }

  bool get _animeSelected => _category.equals('anime');

  Widget _scoreDistribution(Map<int, Map<String, int>> map, int unrankedShows,
      {bool wide = false}) {
    final keys = map.keys.toList();
    final sum = map.values.expand((e) => e.values).sum;
    return ExpandedCard(
      wide: wide,
      key: Key(_category),
      title: S.current.Score_Distribution,
      height: 270.0,
      bottom: Text('$unrankedShows ${S.current.Un_Ranked_Shows}'),
      child: BarChartWidget(
        // Remount on category/data switch so bars regrow from 0 (and the
        // stale initState max recomputes) instead of snapping.
        key: ValueKey('score-$_category-${identityHashCode(map)}'),
        getTitlesWidget: (value, meta) => SideTitleWidget(
          axisSide: meta.axisSide,
          space: 10,
          child: Text(keys.elementAt(value.toInt()).toString(),
              style: Theme.of(context).textTheme.labelSmall),
        ),
        getTooltipItem: (group, groupIndex, rod, rodIndex) {
          final key = keys.elementAt(groupIndex);
          final currList = map[key]?.values ?? [];
          final currSum = currList.sum;
          final sumText = (sum != 0 && currSum != 0)
              ? '${((currSum / sum) * 100).toStringAsFixed(4)}%'
              : '0%';
          return BarTooltipItem(
            [
              ...map[map.keys.elementAt(groupIndex)]!
                  .entries
                  .where((e) => e.value > 0)
                  .map((entry) => '${entry.key.standardize()} - ${entry.value}')
                  .toList(),
              sumText
            ].join('\n'),
            Theme.of(context).textTheme.bodyMedium ?? TextStyle(),
          );
        },
        data: map.values.map((e) => e.values.toList()).toList(),
        getColor: (_, innerIndex) =>
            _ladder(HiemalPalette.of(context))[innerIndex],
      ),
      expandedChild: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15.0),
        child: Column(
          children: map.entries
              .where((e) => e.value.values.reduce((a, b) => a + b) > 0)
              .map((e) => Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Row(
                      children: [
                        iconAndText(Icons.star, e.key.toString(), width: 5.0),
                        SB.w20,
                        Expanded(
                          child: Text(
                            e.value.entries
                                .where((e) => e.value > 0)
                                .map((entry) =>
                                    '${entry.key.standardize()} - ${entry.value}')
                                .toList()
                                .join(' '),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                      ],
                    ),
                  ))
              .toList(),
        ),
      ),
    );
  }

  SliverPadding _profileSection(UserProf userProf) {
    final gender = _gender(userProf);
    final p = HiemalPalette.of(context);
    final progress = _soFar(userProf).split(' ');
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0),
      sliver: SliverWrapper(
        HiemalStagger(
            key: ValueKey('prof-$_category'),
            index: 0,
            child: Accordion(
                isOpen: true,
                title: S.current.Stats,
                titleStyle: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: HiemalPalette.of(context).glacier),
                titlePadding: const EdgeInsets.symmetric(horizontal: 10.0),
                atStartExpanded: true,
                additional: [
                  if (widget.isSelf && !_isAniList)
                    IconButton.filledTonal(
                        onPressed: () => launchURLWithConfirmation(
                            '${CredMal.htmlEnd}editprofile.php',
                            context: context),
                        icon: Icon(Icons.edit)),
                  if (!_isAniList) IconButton.filledTonal(
                      onPressed: () =>
                          showToast('${S.current.Gender}: $gender'),
                      tooltip: gender,
                      icon: Icon(
                        _genderTypesMap[gender] ?? Icons.ac_unit,
                      )),
                  IconButton.filledTonal(
                      onPressed: () => launchURLWithConfirmation(
                            accountProfileUrl(userProf?.name ?? widget.username),
                            context: context,
                          ),
                      icon: Icon(Icons.open_in_browser))
                ],
                child: ProfileStatsCard(
                    summary: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(S.current.So_far, style: _caption(p)),
                        Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            spacing: 8,
                            children: [
                              Flexible(
                                  flex: 3,
                                  child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      // Keyed by category only: including the raw value
                                      // remounted (and restarted the count from 0) whenever
                                      // late-arriving data changed the number.
                                      child: _CountUpNumber(progress.first,
                                          key: ValueKey('sofar-$_category'),
                                          style: TextStyle(
                                              fontFamily: 'Geist',
                                              fontWeight: FontWeight.w800,
                                              fontSize: 72,
                                              height: 1,
                                              letterSpacing: -2.88,
                                              color: p.glacier)))),
                              Flexible(
                                  flex: 2,
                                  child: Text(progress.skip(1).join(' '),
                                      style:
                                          _caption(p).copyWith(fontSize: 18))),
                            ]),
                        Divider(height: 28, color: p.rime),
                        Wrap(spacing: 16, runSpacing: 8, children: [
                          _key(p.glacier, _entries(userProf), S.current.Entries,
                              p),
                          _key(p.flurry, _meanScore(userProf).trim(),
                              S.current.Mean_Score, p),
                          _key(
                              p.rimeStrong, _days(userProf), S.current.Days, p),
                        ]),
                      ],
                    ),
                    rows: [
                      (
                        ProfileStat(S.current.Location, _location(userProf),
                            meta: true),
                        ProfileStat(S.current.BirthDay, _birthDay(userProf),
                            meta: true)
                      ),
                    ]))),
      ),
    );
  }
}

/// Anime/Manga segmented toggle: glacier thumb slides 260ms with easeOutBack
/// overshoot, label colour crossfades 120ms, press scales .97.
class _AnimeMangaToggle extends StatelessWidget {
  const _AnimeMangaToggle(
      {required this.selectedIndex, required this.onChanged});
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final reduce = HiemalMotion.reduceMotion(context);
    final headers = contentTypes.map((e) => e.capitalize()!).toList();
    return Container(
      height: 48,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration:
          BoxDecoration(color: p.snowbank, borderRadius: HiemalShape.pill),
      child: LayoutBuilder(builder: (context, c) {
        final thumbW = (c.maxWidth - 8) / headers.length;
        return Stack(children: [
          AnimatedPositioned(
            left: 4 + selectedIndex * thumbW,
            top: 4,
            bottom: 4,
            width: thumbW,
            duration: Duration(milliseconds: reduce ? 160 : 260),
            curve: reduce ? Curves.linear : Curves.easeOutBack,
            child: DecoratedBox(
              decoration: BoxDecoration(
                  color: p.glacier, borderRadius: HiemalShape.pill),
            ),
          ),
          Row(children: [
            for (var i = 0; i < headers.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: selectedIndex == i,
                  label: headers[i],
                  child: HiemalPressScale(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(i),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 120),
                          style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: selectedIndex == i ? p.frost : p.flurry,
                          ),
                          child: Text(headers[i]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }
}

TextStyle _caption(HiemalPalette p) => TextStyle(
    fontFamily: 'Geist',
    fontWeight: FontWeight.w500,
    fontSize: 13,
    color: p.flurry);

/// True when [context]'s render object paints inside the screen. Used to
/// start one-shot animations only when their subject is actually visible
/// (PageView prebuilds adjacent pages and sliver cache extent mounts
/// below-fold charts; animating those unseen wastes frames).
bool _paintsOnScreen(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  if (box == null || !box.attached || !box.hasSize) return false;
  final rect = box.localToGlobal(Offset.zero) & box.size;
  return rect.overlaps(Offset.zero & MediaQuery.sizeOf(context));
}

/// Poll once per frame until visible (bounded), then call [start]. Polls
/// stall harmlessly when no frames are scheduled (idle offscreen page)
/// and resume on the next frame (tab swipe, scroll).
void _startWhenVisible(
    BuildContext context, bool Function() isMounted, VoidCallback start,
    {int attempt = 0}) {
  if (!isMounted()) return;
  if (_paintsOnScreen(context) || attempt > 300) {
    start();
    return;
  }
  WidgetsBinding.instance.addPostFrameCallback((_) =>
      _startWhenVisible(context, isMounted, start, attempt: attempt + 1));
}

/// Hero number: counts 0 -> value once on mount (420ms, air curve,
/// integer steps, thousands-formatted); instant under reduce-motion.
/// A late data change (same key) re-tweens from the displayed value.
class _CountUpNumber extends StatelessWidget {
  const _CountUpNumber(this.raw, {super.key, required this.style});
  final String raw;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final cleaned = raw.replaceAll(',', '');
    final value = int.tryParse(cleaned);
    if (value != null) {
      final format = NumberFormat.decimalPattern();
      if (HiemalMotion.reduceMotion(context)) {
        return Text(format.format(value), style: style);
      }
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: HiemalMotion.large,
        curve: HiemalMotion.air,
        builder: (_, v, __) => Text(format.format(v.round()), style: style),
      );
    }
    // Decimal counters (mean score, days) at wide: same count-up, end
    // formatting matches [_key] (fixed fraction digits, no commas).
    final decimal = double.tryParse(cleaned);
    if (decimal == null) return Text(raw, style: style);
    final decimals = cleaned.contains('.') ? cleaned.split('.').last.length : 0;
    if (HiemalMotion.reduceMotion(context)) {
      return Text(decimal.toStringAsFixed(decimals), style: style);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: decimal),
      duration: HiemalMotion.large,
      curve: HiemalMotion.air,
      builder: (_, v, __) => Text(v.toStringAsFixed(decimals), style: style),
    );
  }
}

/// Wide-dashboard card hover (pressable.dart pattern, local copy): mouse
/// only, click cursor, border rime -> rimeStrong and fill drift ->
/// snowbank over [HiemalMotion.micro]/[HiemalMotion.air].
class _StatsHoverCard extends StatefulWidget {
  const _StatsHoverCard({super.key, required this.child, this.padding});
  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  State<_StatsHoverCard> createState() => _StatsHoverCardState();
}

class _StatsHoverCardState extends State<_StatsHoverCard> {
  bool _hovered = false;

  void _set(bool value, PointerEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    if (_hovered != value) setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    if (ShellScope.of(context)) {
      return Container(
        padding: widget.padding ?? const EdgeInsets.all(HiemalShape.padCard),
        decoration:
            BoxDecoration(color: p.drift, borderRadius: HiemalShape.card),
        child: widget.child,
      );
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (e) => _set(true, e),
      onExit: (e) => _set(false, e),
      child: AnimatedContainer(
        duration: HiemalMotion.micro,
        curve: HiemalMotion.air,
        padding: widget.padding ?? const EdgeInsets.all(HiemalShape.padCard),
        decoration: BoxDecoration(
          // A touch of transparency lets the profile's blurred ambient art
          // read through the card without a per-card BackdropFilter.
          color: _hovered ? p.snowbank : p.drift.withValues(alpha: .88),
          border: Border.all(color: _hovered ? p.rimeStrong : p.rime),
          borderRadius: HiemalShape.card,
        ),
        child: widget.child,
      ),
    );
  }
}

/// Stat chip: number counts 0 -> value once on mount (420ms, air curve),
/// label follows in the same text run; static under reduced motion.
/// End-state formatting (fraction digits, no commas) matches [number].
Widget _key(Color color, String number, String label, HiemalPalette p) =>
    Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
      ColoredBox(color: color, child: const SizedBox.square(dimension: 9)),
      Flexible(child: Builder(builder: (context) {
        final style = _caption(p).copyWith(color: p.glacier);
        Widget text(String n) => Text('$n $label',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
        final value = double.tryParse(number);
        if (value == null || HiemalMotion.reduceMotion(context)) {
          return text(number);
        }
        final decimals =
            number.contains('.') ? number.split('.').last.length : 0;
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value),
          duration: HiemalMotion.large,
          curve: HiemalMotion.air,
          builder: (_, v, __) => text(v.toStringAsFixed(decimals)),
        );
      })),
    ]);

class ProfileIdentity extends StatelessWidget {
  const ProfileIdentity(this.profile, {super.key});
  final UserProf profile;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final joined = DateTime.tryParse(profile.joinedAt ?? '');
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(HiemalShape.padCard),
      decoration: BoxDecoration(color: p.drift, borderRadius: HiemalShape.card),
      child: Row(spacing: 16, children: [
        Container(
          foregroundDecoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: p.ice, width: 2)),
          child:
              MalCircleAvatar(url: profile.picture, size: 96, enableZoom: true),
        ),
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
              Text(profile.name ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 32,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: p.glacier)),
              if (joined != null)
                Text(MaterialLocalizations.of(context).formatShortDate(joined),
                    style: _caption(p)),
              if (profile.id != null)
                Text('USR ${profile.id}',
                    style:
                        _caption(p).copyWith(fontSize: 12, letterSpacing: .96)),
            ])),
      ]),
    );
  }
}

/// Expanded MAL header height: banner ticket 232px → pinned 64px bar.
const double malProfileExpandedHeight = 232;

/// Connected-profile "banner ticket" header (MAL sibling of the local
/// profile ticket): full-bleed banner, drift ticket card straddled by the
/// Ø84 avatar, dashed stub with rotated label + ghost initial. [scrollOffset]
/// is the pinned-bar collapse distance (0 expanded … 168 collapsed); the
/// caller (userpop SliverLayoutBuilder) drives every transform from it.
class MalProfileHeader extends StatefulWidget {
  const MalProfileHeader({
    super.key,
    required this.profile,
    this.coverUrl,
    this.topBar,
    this.roundedTop = true,
    this.heroTag,
    this.scrollOffset = 0,
  });
  final UserProf profile;
  final String? coverUrl;
  final Widget? topBar;
  final bool roundedTop;
  final String? heroTag;
  final double scrollOffset;

  @override
  State<MalProfileHeader> createState() => _MalProfileHeaderState();
}

class _MalProfileHeaderState extends State<MalProfileHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entry = AnimationController(
    vsync: this,
    duration: HiemalMotion.reduceMotionGlobal
        ? const Duration(milliseconds: 160)
        : const Duration(milliseconds: 200),
  )..forward();

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  // Fade-through shuttle for the friends-list avatar flight.
  Widget _shuttle(
      BuildContext flightContext,
      Animation<double> animation,
      HeroFlightDirection direction,
      BuildContext fromContext,
      BuildContext toContext) {
    final fromChild = (fromContext.widget as Hero).child;
    final toChild = (toContext.widget as Hero).child;
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value.clamp(0.0, 1.0);
        return Stack(fit: StackFit.expand, children: [
          Opacity(opacity: t < .5 ? 1 - t * 2 : 0, child: fromChild),
          Opacity(opacity: t < .5 ? 0 : (t - .5) * 2, child: toChild),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final reduce = HiemalMotion.reduceMotion(context);
    final scroll = widget.scrollOffset.clamp(0.0, 168.0);
    final cover = (widget.coverUrl != null && widget.coverUrl!.isNotEmpty)
        ? widget.coverUrl
        : widget.profile.picture;
    final joined = DateTime.tryParse(widget.profile.joinedAt ?? '');
    final meta = joined != null
        ? MaterialLocalizations.of(context).formatShortDate(joined)
        : 'myanimelist profile';
    final name = widget.profile.name ?? '';
    final showMini = scroll >= 112;
    final ticketOpacity = 1 - (scroll / 72).clamp(0.0, 1.0);
    final avatarOpacity = 1 - (scroll / 56).clamp(0.0, 1.0);
    final miniOpacity = ((scroll - 112) / 56).clamp(0.0, 1.0);
    final radius = widget.roundedTop
        ? const BorderRadius.only(
            topLeft: Radius.circular(32), topRight: Radius.circular(32))
        : BorderRadius.zero;
    final banner = Transform.translate(
      offset: Offset(0, reduce ? 0 : 0.45 * scroll),
      child: Transform.scale(
        scale: 1.12,
        alignment: Alignment.topCenter,
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(fit: StackFit.expand, children: [
            ColoredBox(color: p.snowbank),
            if (cover != null && cover.isNotEmpty)
              CachedNetworkImage(
                imageUrl: cover,
                fit: BoxFit.cover,
                memCacheWidth: 800,
                placeholder: (_, __) => const SizedBox.shrink(),
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 72,
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [p.frost.withValues(alpha: 0), p.frost],
              ))),
            ),
          ]),
        ),
      ),
    );
    final ticket = Positioned(
      left: 18,
      right: 18,
      bottom: 18,
      child: Transform.translate(
        offset: Offset(0, reduce ? 0 : -0.18 * scroll),
        child: Opacity(
          opacity: ticketOpacity,
          child: SizedBox(
            height: 118,
            child: CustomPaint(
              painter: _MalTicketPainter(
                  surface: p.drift, line: p.rime, background: p.frost),
              child: ClipRRect(
                borderRadius: HiemalShape.card,
                child: Stack(children: [
                  Positioned(
                    right: -6,
                    bottom: -30,
                    child: Text(name.isNotEmpty ? name[0] : 'h',
                        style: TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 168,
                          height: 1,
                          fontWeight: FontWeight.w700,
                          color: p.glacier.withValues(alpha: 0.04),
                        )),
                  ),
                  Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 50, 70, 14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!showMini) ...[
                            Text(name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontFamily: 'Poppins',
                                    fontSize: 26,
                                    height: 1.1,
                                    fontWeight: FontWeight.w700,
                                    color: p.glacier)),
                            const SizedBox(height: 6),
                            Text(meta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Geist',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: p.flurry,
                                )),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    width: 52,
                    child: Center(
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: Text('HIEMAL · MAL',
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontFamily: 'Geist',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 5,
                              color: p.flurry,
                            )),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
    final bigAvatar = Container(
      decoration: BoxDecoration(
          color: p.frost,
          shape: BoxShape.circle,
          border: Border.all(color: p.ice, width: 3)),
      child: MalCircleAvatar(
          url: widget.profile.picture, size: 84, enableZoom: true),
    );
    final avatar = widget.heroTag == null
        ? bigAvatar
        : Hero(
            tag: widget.heroTag!,
            flightShuttleBuilder: _shuttle,
            child: bigAvatar,
          );
    final mini = Positioned(
      left: 18,
      top: 16,
      right: 110,
      child: Opacity(
        opacity: miniOpacity,
        child: Row(children: [
          Container(
            decoration: BoxDecoration(
                color: p.frost,
                shape: BoxShape.circle,
                border: Border.all(color: p.ice, width: 2)),
            child: MalCircleAvatar(url: widget.profile.picture, size: 32),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: p.glacier)),
          ),
        ]),
      ),
    );
    return LayoutBuilder(builder: (context, constraints) {
      return OverflowBox(
        minHeight: malProfileExpandedHeight,
        maxHeight: malProfileExpandedHeight,
        alignment: Alignment.topCenter,
        child: SizedBox(
          height: malProfileExpandedHeight,
          width: double.infinity,
          child: Stack(clipBehavior: Clip.hardEdge, children: [
            Positioned.fill(child: ColoredBox(color: p.frost)),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: malProfileExpandedHeight,
              child: AnimatedBuilder(
                animation: _entry,
                builder: (context, child) => Opacity(
                  opacity:
                      Curves.easeOut.transform(_entry.value.clamp(0.0, 1.0)),
                  child: Transform.translate(
                      offset: Offset(0,
                          reduce ? 0 : 8 * (1 - _entry.value.clamp(0.0, 1.0))),
                      child: child),
                ),
                child: banner,
              ),
            ),
            ticket,
            if (!showMini)
              Positioned(
                left: 34,
                top: 54,
                child: Opacity(
                  opacity: avatarOpacity,
                  child: IgnorePointer(
                      ignoring: avatarOpacity <= 0, child: avatar),
                ),
              ),
            if (showMini) mini,
            if (widget.topBar != null)
              Positioned(top: 0, left: 0, right: 0, child: widget.topBar!),
          ]),
        ),
      );
    });
  }
}

class _MalTicketPainter extends CustomPainter {
  final Color surface;
  final Color line;
  final Color background;
  const _MalTicketPainter(
      {required this.surface, required this.line, required this.background});

  @override
  void paint(Canvas canvas, Size size) {
    final card = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(HiemalShape.radiusCard),
    );
    canvas.drawRRect(card, Paint()..color = surface);
    canvas.drawRRect(
        card,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);

    final x = size.width - 52;
    final dash = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (double y = 14; y < size.height - 14; y += 9) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 4), dash);
    }

    final notch = Paint()..color = background;
    canvas.drawCircle(Offset(x, 0), 10, notch);
    canvas.drawCircle(Offset(x, size.height), 10, notch);
  }

  @override
  bool shouldRepaint(_MalTicketPainter oldDelegate) =>
      oldDelegate.surface != surface ||
      oldDelegate.line != line ||
      oldDelegate.background != background;
}

class FormatSummary extends StatefulWidget {
  const FormatSummary(this.distribution,
      {super.key, this.totalEntries, this.wide = false});
  final Map<String, Map<String, ScoreItem>> distribution;

  /// Wide embedding: transparent shell (hover card provides surface),
  /// ~200dp donut with legend to its right instead of below.
  final bool wide;
  // Full-list entry count (scored or not); % is of all entries, not just
  // the entries that carry a media type.
  final int? totalEntries;

  @override
  State<FormatSummary> createState() => _FormatSummaryState();
}

/// Donut arcs sweep in on appear and restart on data switch (420ms,
/// air curve); the center % counts up in sync. Legend rows stagger-fade
/// via [HiemalStagger].
class _FormatSummaryState extends State<FormatSummary>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: HiemalMotion.large,
  );
  late final Animation<double> _progress =
      CurvedAnimation(parent: _c, curve: HiemalMotion.air);

  bool _animStarted = false;

  @override
  void initState() {
    super.initState();
    if (HiemalMotion.reduceMotionGlobal) {
      _c.value = 1;
      _animStarted = true;
    } else {
      // Sweep only once visible: below-fold / offscreen-tab mounts used
      // to animate unseen during the PageView swipe.
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => _startWhenVisible(context, () => mounted, () {
                _animStarted = true;
                _c.forward();
              }));
    }
  }

  @override
  void didUpdateWidget(covariant FormatSummary oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Graph-type/category switch (or late-arriving insights): restart the
    // sweep + center count from 0 instead of snapping to final values.
    if (!identical(oldWidget.distribution, widget.distribution) ||
        oldWidget.totalEntries != widget.totalEntries) {
      if (HiemalMotion.reduceMotionGlobal) {
        _c.value = 1;
      } else if (_animStarted) {
        _c.forward(from: 0);
      }
      // Not started yet: the pending visible-start forwards from 0.
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totals = <String, int>{};
    for (final status in widget.distribution.values) {
      for (final entry in status.entries) {
        totals[entry.key] = (totals[entry.key] ?? 0) + entry.value.count;
      }
    }
    final counted = totals.values.sum;
    final total =
        (widget.totalEntries != null && widget.totalEntries! > counted)
            ? widget.totalEntries!
            : counted;
    if (total == 0) return const SizedBox.shrink();
    final ranked = totals.entries.sorted((a, b) => b.value.compareTo(a.value));
    final segments = [
      ...ranked.take(4),
      if (ranked.length > 4)
        MapEntry(S.current.Others, ranked.skip(4).map((e) => e.value).sum),
    ];
    assert(segments.map((e) => e.value).sum == counted);
    final p = HiemalPalette.of(context);
    final colors = _donutLadder(p);
    Widget buildDonut(double dim) {
      final ring = dim >= 170 ? 28.0 : 24.0;
      final centre = dim / 2 - ring;
      return SizedBox.square(
        dimension: dim,
        child: AnimatedBuilder(
          animation: _progress,
          builder: (context, _) {
            final t = HiemalMotion.reduceMotion(context)
                ? 1.0
                : _progress.value.clamp(0.0, 1.0);
            var budget = counted * (t < 0.001 ? 0.001 : t);
            final sweep = <double>[];
            for (final segment in segments) {
              final v = budget.clamp(0.0, segment.value.toDouble());
              sweep.add(v);
              budget -= v;
            }
            final dominant = (100 * ranked.first.value / total).round();
            return Stack(alignment: Alignment.center, children: [
              PieChart(
                  PieChartData(
                    centerSpaceRadius: centre,
                    sectionsSpace: 2,
                    startDegreeOffset: -90,
                    sections: [
                      for (final (i, _) in segments.indexed)
                        PieChartSectionData(
                            value: sweep[i],
                            radius: ring,
                            showTitle: false,
                            color: colors[i])
                    ],
                  ),
                  swapAnimationDuration: Duration.zero),
              SizedBox(
                width: centre * 1.7,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${(dominant * t).round()}%',
                      maxLines: 1,
                      style: TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 30,
                          height: 1,
                          fontWeight: FontWeight.w800,
                          color: p.glacier)),
                  Text(ranked.first.key.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: _caption(p).copyWith(fontSize: 11)),
                ]),
              ),
            ]);
          },
        ),
      );
    }

    final legend = Column(
      children: [
        for (final (i, segment) in segments.indexed)
          HiemalStagger(
            index: i,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(spacing: 8, children: [
                Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                        color: colors[i], shape: BoxShape.circle)),
                Expanded(
                  child: Text(segment.key.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          _caption(p).copyWith(color: p.glacier, fontSize: 13)),
                ),
                Text(
                    '${segment.value} · ${(100 * segment.value / total).round()}%',
                    maxLines: 1,
                    style: _caption(p)),
              ]),
            ),
          ),
      ],
    );
    return Container(
      margin: widget.wide
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.all(HiemalShape.padCard),
      decoration: BoxDecoration(
          color: widget.wide ? Colors.transparent : p.drift,
          borderRadius: HiemalShape.card),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            Text(S.current.Media,
                style: ShellScope.of(context)
                    ? Theme.of(context).textTheme.titleLarge
                    : _caption(p)),
            if (widget.wide)
              LayoutBuilder(builder: (context, c) {
                // Side legend only where the pane fits donut + ~90dp legend;
                // at the 1024dp floor the flex-1 column is too narrow, so the
                // legend stacks below the donut instead of overflowing.
                // Keep the legend beside the donut so this card stays short
                // enough to sit level with the playing chart. Shrink the donut
                // instead of stacking the legend when the pane gets narrow.
                return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    spacing: 16,
                    children: [
                      buildDonut(c.maxWidth >= 420 ? 200 : 140),
                      Expanded(child: legend),
                    ]);
              })
            else ...[
              Center(
                child: SizedBox.square(
                  dimension: 132,
                  child: AnimatedBuilder(
                    animation: _progress,
                    builder: (context, _) {
                      final t = HiemalMotion.reduceMotion(context)
                          ? 1.0
                          : _progress.value.clamp(0.0, 1.0);
                      // Cumulative sweep: arcs fill in order from -90deg. The
                      // floor keeps fl_chart's section sum non-zero at t = 0.
                      var budget = counted * (t < 0.001 ? 0.001 : t);
                      final sweep = <double>[];
                      for (final segment in segments) {
                        final v = budget.clamp(0.0, segment.value.toDouble());
                        sweep.add(v);
                        budget -= v;
                      }
                      final dominant =
                          (100 * ranked.first.value / total).round();
                      return Stack(alignment: Alignment.center, children: [
                        PieChart(
                            PieChartData(
                              centerSpaceRadius: 46,
                              sectionsSpace: 2,
                              startDegreeOffset: -90,
                              sections: [
                                for (final (i, _) in segments.indexed)
                                  PieChartSectionData(
                                      value: sweep[i],
                                      radius: 20,
                                      showTitle: false,
                                      color: colors[i])
                              ],
                            ),
                            swapAnimationDuration: Duration.zero),
                        SizedBox(
                          width: 84,
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            Text('${(dominant * t).round()}%',
                                maxLines: 1,
                                style: TextStyle(
                                    fontFamily: 'Geist',
                                    fontSize: 26,
                                    height: 1,
                                    fontWeight: FontWeight.w800,
                                    color: p.glacier)),
                            Text(ranked.first.key.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: _caption(p).copyWith(fontSize: 11)),
                          ]),
                        ),
                      ]);
                    },
                  ),
                ),
              ),
              Column(
                children: [
                  for (final (i, segment) in segments.indexed)
                    HiemalStagger(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(spacing: 8, children: [
                          Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                  color: colors[i], shape: BoxShape.circle)),
                          Expanded(
                            child: Text(segment.key.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _caption(p)
                                    .copyWith(color: p.glacier, fontSize: 13)),
                          ),
                          Text(
                              '${segment.value} · ${(100 * segment.value / total).round()}%',
                              maxLines: 1,
                              style: _caption(p)),
                        ]),
                      ),
                    ),
                ],
              ),
            ],
          ]),
    );
  }
}

class ProfileStatsCard extends StatelessWidget {
  const ProfileStatsCard({super.key, required this.rows, this.summary});
  final Widget? summary;
  final List<(ProfileStat, ProfileStat)> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
          color: HiemalPalette.of(context).drift,
          borderRadius: HiemalShape.card),
      padding: const EdgeInsets.all(HiemalShape.padCard),
      child: Column(spacing: 16, children: [
        if (summary != null) summary!,
        for (final (left, right) in rows)
          Row(
              spacing: 16,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [Expanded(child: left), Expanded(child: right)]),
      ]),
    );
  }
}

class ProfileStat extends StatelessWidget {
  const ProfileStat(this.label, this.value,
      {super.key, this.hint, this.meta = false});
  final String label, value;
  final String? hint;
  final bool meta;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final caption = TextStyle(
        fontFamily: 'Geist',
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: palette.flurry);
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          if (meta)
            Text(value, style: caption.copyWith(fontSize: 13))
          else
            FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value,
                    style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 44,
                        height: 1,
                        letterSpacing: -1.76,
                        fontWeight: FontWeight.w800,
                        color: palette.glacier))),
          Text(label, style: caption),
          if (hint != null) Text(hint!, style: caption),
        ]);
  }
}

/// First-load profile dashboard, shaped like the wide/narrow stats layout.
/// One shimmer ticker covers every shape; no spinners, no image work.
class _ProfileLoadingSkeleton extends StatelessWidget {
  const _ProfileLoadingSkeleton({required this.showIdentity});
  final bool showIdentity;

  Widget _line(double width, [double height = 12]) =>
      SkeletonBox(width: width, height: height, radius: height / 2);

  Widget _identityShape() => SizedBox(
        height: 160,
        child: Row(children: [
          const SkeletonBox(width: 96, height: 96, radius: 999),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _line(140, 18),
                const SizedBox(height: 10),
                _line(90, 12),
                const SizedBox(height: 8),
                _line(110, 12),
              ],
            ),
          ),
        ]),
      );

  Widget _monthlyShape() => SizedBox(
        height: 226,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            _line(42, 11),
            const Spacer(),
            _line(96, 13),
            const SizedBox(width: 14),
            _line(64, 13),
          ]),
          const SizedBox(height: 18),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final h in const [
                  18.0,
                  30.0,
                  24.0,
                  38.0,
                  20.0,
                  32.0,
                  26.0,
                  42.0,
                  22.0,
                  34.0,
                  28.0,
                  46.0,
                ])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: SkeletonBox(height: h, radius: 4),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(children: [
            _line(80, 32),
            const SizedBox(width: 12),
            _line(200, 14),
          ]),
        ]),
      );

  Widget _statShape({int flex = 1}) => Expanded(
        flex: flex,
        child: SizedBox(
          height: 160,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _line(70, 12),
              const Spacer(),
              _line(flex == 2 ? 130 : 96, flex == 2 ? 42 : 36),
              const Spacer(),
              if (flex == 2)
                Row(children: [
                  Expanded(child: _line(110, 12)),
                  const SizedBox(width: 16),
                  Expanded(child: _line(110, 12)),
                ])
              else
                _line(128, 12),
            ],
          ),
        ),
      );

  Widget _chartShape(double height) {
    final values = const [0.45, 0.68, 0.54, 0.85, 0.6, 0.78, 0.42, 0.72];
    final barArea = height - 70;
    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _line(120, 14),
          const SizedBox(height: 18),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final v in values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: SkeletonBox(height: barArea * v, radius: 6),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _toggleShape() => const Align(
      alignment: Alignment.centerLeft,
      child: SkeletonBox(
        width: 300,
        height: 48,
        radius: 999,
      ));

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= (ShellScope.of(context) ? 860 : 1024);
      final gutter = wide ? 24.0 : 16.0;
      final children = <Widget>[];
      if (wide) {
        if (showIdentity) {
          children.add(Row(children: [
            Expanded(child: _identityShape()),
            const SizedBox(width: 12),
            const SkeletonBox(width: 300, height: 48, radius: 999),
          ]));
        } else {
          children.add(Row(children: [
            _line(136, 24),
            const Spacer(),
            const SkeletonBox(width: 300, height: 48, radius: 999),
          ]));
        }
        children.addAll([
          const SizedBox(height: 14),
          Row(children: [
            _statShape(flex: 2),
            const SizedBox(width: 12),
            _statShape(),
            const SizedBox(width: 12),
            _statShape(),
            const SizedBox(width: 12),
            _statShape(),
            const SizedBox(width: 12),
            _statShape(),
          ]),
          const SizedBox(height: 16),
          _monthlyShape(),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: _chartShape(320)),
            const SizedBox(width: 16),
            Expanded(child: _chartShape(320)),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: _chartShape(250)),
            const SizedBox(width: 16),
            Expanded(child: _chartShape(250)),
          ]),
        ]);
      } else {
        if (showIdentity) children.add(_identityShape());
        children.addAll([
          const SizedBox(height: 10),
          _toggleShape(),
          const SizedBox(height: 12),
          Row(children: [_statShape()]),
          const SizedBox(height: 14),
          _monthlyShape(),
          const SizedBox(height: 14),
          _chartShape(260),
        ]);
      }
      return CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1440),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 28),
                  child: SkeletonShimmer(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    });
  }
}

class _ChartSkeletonCard extends StatelessWidget {
  const _ChartSkeletonCard({this.height = 320});
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final values = const [0.45, 0.68, 0.54, 0.85, 0.6, 0.78, 0.42, 0.72];
    final barArea = height - 100;
    return Container(
      height: height,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: p.drift.withValues(alpha: .88),
        borderRadius: HiemalShape.card,
        border: Border.all(color: p.rime),
      ),
      child: SkeletonShimmer(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SkeletonBox(width: 130, height: 14, radius: 7),
            const SizedBox(height: 18),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final v in values)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: SkeletonBox(height: barArea * v, radius: 5),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthlyStatsSkeletonCard extends StatelessWidget {
  const _MonthlyStatsSkeletonCard({super.key});

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    return Container(
      height: 226,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: p.drift.withValues(alpha: .88),
        borderRadius: HiemalShape.card,
        border: Border.all(color: p.rime),
      ),
      child: SkeletonShimmer(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: const [
              SkeletonBox(width: 42, height: 11, radius: 6),
              Spacer(),
              SkeletonBox(width: 96, height: 13, radius: 7),
              SizedBox(width: 14),
              SkeletonBox(width: 64, height: 13, radius: 7),
            ]),
            const SizedBox(height: 18),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final h in const [
                    18.0,
                    30.0,
                    24.0,
                    38.0,
                    20.0,
                    32.0,
                    26.0,
                    42.0,
                    22.0,
                    34.0,
                    28.0,
                    46.0,
                  ])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: SkeletonBox(height: h, radius: 4),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(children: const [
              SkeletonBox(width: 80, height: 32, radius: 16),
              SizedBox(width: 12),
              SkeletonBox(width: 200, height: 14, radius: 7),
            ]),
          ],
        ),
      ),
    );
  }
}
