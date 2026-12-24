import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/widgets/shell/season_picker.dart';
import 'package:hiemal/widgets/shell/dig_up.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/animedetailed/intereststackwidget.dart';
import 'package:hiemal/pages/animedetailed/reviewpage.dart';
import 'package:hiemal/pages/search/all_genre_widget.dart';
import 'package:hiemal/pages/search/allrankingwidget.dart';
import 'package:hiemal/pages/search/seasonalwidget.dart';
import 'package:hiemal/screens/characterscreen.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/screens/plainscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/image_decode.dart';
import 'package:hiemal/util/responsive_helper.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/section_header.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/widgets/home/animecard.dart';
import 'package:hiemal/widgets/homeappbar.dart';
import 'package:hiemal/widgets/random_loading_sheet.dart';
import 'package:hiemal/widgets/loading/loadingcard.dart';
import 'package:hiemal/pages/userpage.dart' show AnimeMangaChangeWidget;
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/widgets/shimmecolor.dart';
import 'package:hiemal/widgets/translator.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';

class ExplorePage extends StatefulWidget {
  const ExplorePage({Key? key}) : super(key: key);

  @override
  _ExplorePageState createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  double get horizPadding => ResponsiveHelper.isExpandedOrLarger(context)
      ? ResponsiveHelper.getHorizontalPadding(context)
      : HiemalShape.padScreen;
  UserProf? userProf;
  String category = 'anime';

  @override
  void initState() {
    super.initState();
    if (user.status == AuthStatus.AUTHENTICATED) getUserProfile();
    user.addListener(_userListener);
  }

  void _userListener() {
    if (user.status == AuthStatus.AUTHENTICATED) getUserProfile();
  }

  @override
  void dispose() {
    user.removeListener(_userListener);
    super.dispose();
  }

  bool get isAnime => category.equals('anime');

  getUserProfile() async {
    try {
      userProf = await MalUser.getUserInfo(
          fields: ["anime_statistics", "manga_statistics"], fromCache: true);
      if (mounted) setState(() {});
    } catch (e) {
      logHiemal(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Use isExpandedOrLarger for consistency with homescreen navigation logic
    // Medium screens (600-839dp) should still show AppBarHome
    final isTablet = ResponsiveHelper.isExpandedOrLarger(context);
    final seasonsFirst = isAnime && ShellScope.of(context);
    return CustomScrollView(
      slivers: [
        if (ShellScope.of(context))
          _wrapSliver(_shellHeader())
        else
          _buildAnimeMangaPicker(isTablet),
        _wrapSliver(_randomPickerWidget),
        // The seasons come first where they are worth looking at.
        if (seasonsFirst) _wrapSliver(slivers.first),
        _wrapSliver(_leadingWidget(VisibleSection(
            S.current.Categories, AllRankingWidget(category: category)))),
        _wrapSliver(AllGenreWidget(category: category)),
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) =>
                slivers.elementAt(index + (seasonsFirst ? 1 : 0)),
            childCount: slivers.length - (seasonsFirst ? 1 : 0),
          ),
        ),
        SB.lh80,
      ],
    );
  }

  List<Widget> get slivers => isAnime ? _animeSlivers : _mangaSlivers;

  List<Widget> get _animeSlivers => [
        _leadingWidget(
          VisibleSection(S.current.Seasonal, ShellScope.of(context)
              ? const SeasonPicker()
              : LayoutBuilder(
            builder: (context, bounds) {
              // The shared seasonal row has two unconstrained buttons.
              final width = (bounds.maxWidth - 2 * horizPadding - 10) / 2;
              final style =
                  ElevatedButtonTheme.of(context).style ?? const ButtonStyle();
              return ElevatedButtonTheme(
                data: ElevatedButtonThemeData(
                    style: style.copyWith(
                  maximumSize:
                      WidgetStatePropertyAll(Size(width, double.infinity)),
                  padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 10, vertical: 10)),
                )),
                child: SeasonalWidget(),
              );
            },
          )),
        ),
        _leadingWidget(
          VisibleSection(
            S.current.Recommendations,
            RecomBuilderWidget('anime'),
            onViewAll: () => gotoPage(
              context: context,
              newPage: TitlebarScreen(
                RecomBuilderWidget(
                  'anime',
                  axis: Axis.vertical,
                  verticalPadding: 30,
                ),
                appbarTitle: S.current.Recommendations,
              ),
            ),
          ),
        ),
        _leadingWidget(
          VisibleSection(S.current.Reviews, _reviewsBuilder('anime'),
              onViewAll: () => _reviewsShowAll('anime')),
        ),
        _leadingWidget(VisibleSection(
          S.current.Interest_Stacks,
          _interestStackBuilder('anime'),
          onViewAll: () => _onInterestStackAll('anime'),
        )),
        _leadingWidget(
          VisibleSection(S.current.Characters, _characterBuilder),
        ),
        _leadingWidget(
          VisibleSection(S.current.Seiyuu, _seiyuuBuilder),
        ),
      ];

  List<Widget> get _mangaSlivers => [
        _leadingWidget(
          VisibleSection(
            S.current.Recommendations,
            RecomBuilderWidget('manga'),
            onViewAll: () => gotoPage(
              context: context,
              newPage: TitlebarScreen(
                RecomBuilderWidget(
                  'manga',
                  axis: Axis.vertical,
                  verticalPadding: 30,
                ),
                appbarTitle: S.current.Recommendations,
              ),
            ),
          ),
        ),
        _leadingWidget(
          VisibleSection(S.current.Reviews, _reviewsBuilder('manga'),
              onViewAll: () => _reviewsShowAll('manga')),
        ),
        _leadingWidget(
          VisibleSection(
            S.current.Interest_Stacks,
            _interestStackBuilder('manga'),
            onViewAll: () => _onInterestStackAll('manga'),
          ),
        ),
        _leadingWidget(
          VisibleSection(S.current.Characters, _characterBuilder),
        ),
        _leadingWidget(
          VisibleSection(S.current.Seiyuu, _seiyuuBuilder),
        ),
      ];

  Widget _reviewsBuilder(String revCat, [Axis axis = Axis.horizontal]) {
    return StateFullFutureWidget<List<AnimeReviewHtml>>(
      done: (p0) => ContentReviewPage(
        reviews: p0.data ?? [],
        horizPadding: horizPadding,
        category: revCat,
        axis: axis,
        selectSortBy: S.current.Date,
      ),
      loadingChild: loadingCardList(
        axis: axis,
        containerHeight: axis == Axis.horizontal ? 330 : null,
        height: 300,
        width: 300,
        listPadding: EdgeInsets.symmetric(horizontal: horizPadding),
      ),
      future: () => HiemalApi.i.getReviews(category: revCat),
      refKey: revCat,
    );
  }

  void _reviewsShowAll(String revCat) {
    gotoPage(
        context: context,
        newPage: TitlebarScreen(
          _reviewsBuilder(revCat, Axis.vertical),
          useAppbar: false,
        ));
  }

  Widget get _characterBuilder {
    return StateFullFutureWidget<CharacterListData>(
      future: () => HiemalApi.i.getCharacters(),
      done: (data) => _characterPeopleListWidget(
          data.data?.data?.map((e) => CharPeopleCommon.fromChar(e)).toList()),
      loadingChild: _characterPeopleListWidget(null),
    );
  }

  Widget get _seiyuuBuilder {
    return StateFullFutureWidget<PeopleListData>(
      future: () => HiemalApi.i.getPeople(),
      done: (data) => _characterPeopleListWidget(
          data.data?.data?.map((e) => CharPeopleCommon.fromPerson(e)).toList(),
          'person'),
      loadingChild: _characterPeopleListWidget(null),
    );
  }

  Widget _characterPeopleListWidget(List<CharPeopleCommon?>? charData,
      [String extraCategory = 'character']) {
    if (nullOrEmpty(charData)) {
      charData = List.generate(12, (index) => null);
    }

    final palette = HiemalPalette.of(context);
    final meta = TextStyle(
        fontFamily: 'Geist',
        fontSize: 12,
        height: 1.3,
        fontWeight: FontWeight.w500,
        color: palette.flurry);
    final scaler = MediaQuery.textScalerOf(context);
    return SizedBox(
      height: 182 + 1.3 * (scaler.scale(14) + 2 * scaler.scale(12)),
      child: ListView.separated(
        separatorBuilder: (_, __) => SB.w10,
        itemCount: charData!.length,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: horizPadding),
        itemBuilder: (context, index) {
          final data = charData![index];
          if (data == null) {
            return Align(
                alignment: Alignment.topCenter,
                child: ShimmerColor(
                  Container(
                      width: 108,
                      height: 162,
                      decoration: BoxDecoration(
                          color: palette.drift,
                          borderRadius: HiemalShape.poster)),
                ));
          }
          final imageUrl = data.image?.large ?? data.image?.medium;
          return HiemalStagger(
            index: index,
            child: HiemalPressScale(
              child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: HiemalShape.poster,
                    onTap: () => gotoPage(
                      context: context,
                      newPage: CharacterScreen(
                          charaCategory: extraCategory, id: data.id),
                    ),
                    child: SizedBox(
                      width: 108,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 108,
                            height: 162,
                            child: cachedImage(HiemalShape.poster, imageUrl,
                                userRoundBorderforLoading: false),
                          ),
                          SB.h10,
                          Text(
                            data.name ?? '',
                            maxLines: 1,
                            style: meta.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: palette.glacier),
                            overflow: TextOverflow.ellipsis,
                          ),
                          SB.h5,
                          Row(children: [
                            if (data.rank != null) ...[
                              Flexible(
                                  child: Text('#${data.rank}',
                                      style: meta,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis)),
                              SB.w10,
                            ],
                            Icon(Icons.favorite,
                                size: 12, color: palette.flurry),
                            const SizedBox(width: 3),
                            Flexible(
                                child: Text(
                                    userCountFormat.format(data.favorites ?? 0),
                                    style: meta,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis)),
                          ]),
                          if (data.otherName != null &&
                              data.otherName!.isNotBlank) ...[
                            SB.h5,
                            Text(
                              data.otherName ?? '',
                              maxLines: 1,
                              style: meta,
                              overflow: TextOverflow.ellipsis,
                            )
                          ]
                        ],
                      ),
                    ),
                  )),
            ),
          );
        },
      ),
    );
  }

  // Picker content height: 10 top pad + 48 row + 10 bottom pad.
  static const double _pickerHeight = 68;

  Widget _shellHeader() => Padding(
        padding: EdgeInsets.fromLTRB(horizPadding, 6, horizPadding, 18),
        child: Row(children: [
          Expanded(
            child: Text(
              S.current.Explore,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
                color: HiemalPalette.of(context).glacier,
              ),
            ),
          ),
          AnimeMangaChangeWidget(
            dense: true,
            category: category,
            onCategoryChange: (value) => setState(() => category = value),
          ),
        ]),
      );

  Widget _buildAnimeMangaPicker(bool isTablet) {
    final palette = HiemalPalette.of(context);
    Widget pill(String label) {
      final value = label.toLowerCase();
      final selected = category == value;
      void select() => setState(() => category = value);
      final text = Text(label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontFamily: 'Geist',
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: selected ? palette.glacier : palette.flurry));
      return Expanded(
          child: Semantics(
              selected: selected,
              child: selected
                  ? ShadowButton(
                      onPressed: select,
                      backgroundColor: palette.snowbank,
                      shape: StadiumBorder(
                          side: BorderSide(color: palette.ice, width: 1.5)),
                      padding: EdgeInsets.zero,
                      child: text)
                  : BorderButton(
                      onPressed: select,
                      buttonColor: Colors.transparent,
                      borderRadius: HiemalShape.radiusPill,
                      borderWidth: 1,
                      borderColor: palette.rimeStrong,
                      padding: EdgeInsets.zero,
                      child: text)));
    }

    // One continuous pinned layer, static at every scroll offset (no
    // floating shrink): the frost backdrop covers the status inset, the
    // title row and the picker edge-to-edge; the picker's gradient then
    // fades 36dp over the content scrolling under it in this same
    // viewport. Height of the solid run ends where the fade begins.
    final topInset = MediaQuery.paddingOf(context).top;
    final toolbarHeight = isTablet ? 0.0 : kToolbarHeight;
    return SliverAppBar(
      automaticallyImplyLeading: false,
      // Static pinned: floating+pinned would shrink/hide the bar while
      // scrolling and strand the uncovered status-inset strip at the top.
      pinned: true,
      // Transparent: the backdrop + picker gradient own the bar.
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(children: [
          HiemalTitleRowBackdrop(
            height: topInset + toolbarHeight + _pickerHeight,
          ),
        ]),
      ),
      title: isTablet
          ? SB.z
          : Padding(
              padding: const EdgeInsets.only(bottom: 5.0),
              child: AppBarHome(
                onUiChange: () {
                  if (mounted) setState(() {});
                },
              ),
            ),
      actions: <Widget>[SB.z],
      titleSpacing: 0.0,
      toolbarHeight: toolbarHeight,
      bottom: PreferredSize(
        preferredSize:
            const Size.fromHeight(_pickerHeight + HiemalFadeStrip.defaultTail),
        child: HiemalFadeStrip.pinnedBar(
          child: Padding(
            padding: EdgeInsets.symmetric(
                horizontal: horizPadding, vertical: 10),
            child: SizedBox(
              height: 48,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [pill('Anime'), SB.w10, pill('Manga')],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _wrapSliver(Widget child) {
    return SliverToBoxAdapter(child: child);
  }

  Widget get _randomPickerWidget {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: horizPadding),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (isAnime && ShellScope.of(context)) ...[
            _randomButton(
              'Dig one up',
              Icons.ac_unit,
              () => gotoPage(context: context, newPage: const DigUpPage()),
              primary: true,
            ),
            SB.w10,
          ],
          _randomButton(
            S.current.Random,
            Icons.shuffle,
            () {
              final text = isAnime
                  ? S.current.Loading_Random_Anime
                  : S.current.Loading_Random_Manga;
              openFutureAndNavigate<int?>(
                text: text,
                future: HiemalApi.i.getRandom(category),
                onData: _onGetId,
                context: context,
                loadingBuilder: (_) => RandomLoadingSheet(text: text),
              );
            },
            primary: !(isAnime && ShellScope.of(context)),
          ),
          SB.w10,
          _randomButton(
            isAnime ? S.current.Watching : S.current.Reading,
            isAnime ? Icons.tv : Icons.book,
            () => _openRandomWithStatus(
                isAnime ? MyStatus.watching : MyStatus.reading),
          ),
          SB.w10,
          _randomButton(
            isAnime ? S.current.Plan_To_Watch : S.current.Plan_To_Read,
            Icons.history,
            () => _openRandomWithStatus(
                isAnime ? MyStatus.planToWatch : MyStatus.planToRead),
          ),
        ],
      ),
    );
  }

  Widget? _onGetId(id) {
    if (id == null) {
      showToast(S.current.Couldnt_connect_network);
      return null;
    }
    return ContentDetailedScreen(id: id, category: category);
  }

  void _openRandomWithStatus(String status) {
    if (user.status == AuthStatus.AUTHENTICATED) {
      final text =
          '${isAnime ? S.current.Loading_Random_Anime_From : S.current.Loading_Random_Manga_From} \'$status\' list';
      openFutureAndNavigate<int?>(
        text: text,
        future: HiemalApi.i.getRandomFromList(category, status),
        onData: _onGetId,
        context: context,
        loadingBuilder: (_) => RandomLoadingSheet(text: text, listName: status),
        customError: '${S.current.No_Item_Found_In_Your} \'$status\' list',
      );
    } else {
      showToast(S.current.User_not_Logged_in);
    }
  }

  Widget _randomButton(String text, IconData iconData, VoidCallback onPressed,
      {bool primary = false}) {
    final palette = HiemalPalette.of(context);
    final ink = primary ? palette.frost : palette.glacier;
    return HiemalPressable(
      onTap: onPressed,
      depth: const [],
      child: Container(
          constraints:
              BoxConstraints(minHeight: ShellScope.of(context) ? 36 : 48),
          decoration: BoxDecoration(
              color: primary ? palette.glacier : palette.drift,
              borderRadius: HiemalShape.pill,
              border: primary ? null : Border.all(color: palette.rimeStrong)),
          padding: EdgeInsets.symmetric(
              horizontal: ShellScope.of(context) ? 16 : 20,
              vertical: ShellScope.of(context) ? 6 : 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(iconData, size: 20, color: ink),
              SB.w10,
              Text(
                text,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontFamily: 'Geist',
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                    color: ink),
              ),
            ],
          )),
    );
  }

  Widget _leadingWidget(VisibleSection section) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        HiemalSectionHeader(title: section.title, onTap: section.onViewAll),
        section.child,
      ],
    );
  }

  void _onInterestStackAll(String category) {
    gotoPage(
      context: context,
      newPage: TitlebarScreen(
        _interestStackBuilder(category, Axis.vertical),
        appbarTitle: S.current.Interest_Stacks,
      ),
    );
  }

  Widget _interestStackBuilder(String category, [Axis axis = Axis.horizontal]) {
    return StateFullFutureWidget<List<InterestStack>>(
      done: (sp) => _interestStackList(sp.data ?? [], axis),
      loadingChild: _interestStackList([], axis),
      future: () => HiemalApi.i.searchInterestStacksAsList(type: category),
    );
  }

  Widget _interestStackList(List<InterestStack> interestStacks,
      [Axis axis = Axis.horizontal]) {
    if (nullOrEmpty(interestStacks))
      return axis != Axis.horizontal
          ? loadingCenterColored
          : loadingCardList(
              axis: Axis.horizontal,
              containerHeight: 240.0,
              height: 220,
              width: 260,
              listPadding: EdgeInsets.symmetric(horizontal: horizPadding),
            );

    return InterestStackContentList(
      horizPadding: horizPadding,
      interestStacks: interestStacks,
      type: axis == Axis.horizontal
          ? DisplayType.list_horiz
          : DisplayType.list_vert,
    );
  }
}

class CharPeopleCommon {
  late int id;
  int? rank;
  String? name;
  String? otherName;
  RefImage? image;
  int? favorites;

  CharPeopleCommon({
    required this.id,
    this.rank,
    this.name,
    this.otherName,
    this.image,
    this.favorites,
  });

  CharPeopleCommon.fromChar(CharData data) {
    id = data.id!;
    rank = data.rank;
    name = data.name;
    otherName = data.otherName;
    image = data.image;
    favorites = data.favorites;
  }

  CharPeopleCommon.fromPerson(PeopleData data) {
    id = data.id!;
    rank = data.rank;
    name = data.name;
    otherName = data.birthday;
    image = data.image;
    favorites = data.favorites;
  }
}

class RecomBuilderWidget extends StatelessWidget {
  final String category;
  final Axis axis;
  final double verticalPadding;
  const RecomBuilderWidget(
    this.category, {
    Key? key,
    this.axis = Axis.horizontal,
    this.verticalPadding = 0.0,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return StateFullFutureWidget<List<RecomCompare?>?>(
      done: (data) => _recommendationsWidget(context, data.data),
      loadingChild: _recommendationsWidget(context),
      future: () => HiemalApi.i.getRecommendations(category),
      refKey: category,
    );
  }

  bool get isHoriz => axis == Axis.horizontal;

  Widget _recommendationsWidget(BuildContext context,
      [List<RecomCompare?>? list]) {
    if (nullOrEmpty(list)) {
      list = List.generate(6, (index) => null).toList();
    }
    final palette = HiemalPalette.of(context);
    final height = 200 + 10 * MediaQuery.textScalerOf(context).scale(16);
    final shape = RoundedRectangleBorder(
        borderRadius: HiemalShape.card, side: BorderSide(color: palette.rime));
    final eyebrow = TextStyle(
        fontFamily: 'Geist',
        fontWeight: FontWeight.w500,
        fontSize: 12,
        color: palette.flurry);
    Widget meta(String? text) => Text(text ?? '',
        style: eyebrow, maxLines: 1, overflow: TextOverflow.ellipsis);
    return SizedBox(
      height: isHoriz ? height : null,
      child: ListView.separated(
        separatorBuilder: (_, __) => isHoriz ? SB.w10 : SB.h10,
        itemCount: list!.length,
        scrollDirection: axis,
        padding: EdgeInsets.symmetric(
            horizontal: HiemalShape.padScreen, vertical: verticalPadding),
        itemBuilder: (context, index) {
          final item = list![index];
          if (item == null) {
            return ShimmerColor(SizedBox(
                width: 300,
                height: height,
                child: Material(color: palette.drift, shape: shape)));
          }
          final imageProvider = (Node node) => CachedNetworkImageProvider(
              node.mainPicture?.large ?? node.mainPicture?.medium ?? '',
              maxWidth: decodeWidthFor(context, width: 80));
          final inkwellNode = (Node node) => InkWell(
                borderRadius: HiemalShape.tile,
                onTap: () => gotoPage(
                  context: context,
                  newPage: ContentDetailedScreen(
                    id: node.id,
                    category: category,
                  ),
                ),
                child: ConstrainedBox(
                  constraints:
              BoxConstraints(minHeight: ShellScope.of(context) ? 36 : 48),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: palette.snowbank,
                        backgroundImage: imageProvider(node),
                      ),
                      SB.w10,
                      Expanded(
                        child: Text(
                          node.title ?? '',
                          maxLines: 2,
                          style: eyebrow.copyWith(
                              color: palette.glacier,
                              fontSize: 16,
                              fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                      )
                    ],
                  ),
                ),
              );

          return HiemalStagger(
            index: index,
            child: HiemalPressScale(
                child: SizedBox(
              width: isHoriz ? 300 : double.infinity,
              child: Material(
                shape: shape,
                color: palette.drift,
                child: Padding(
                  padding: const EdgeInsets.all(HiemalShape.padCard),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      meta(S.current.If_You_Liked),
                      SB.h10,
                      inkwellNode(item.first!),
                      SB.h10,
                      meta(S.current.Then_You_Might),
                      SB.h10,
                      inkwellNode(item.second!),
                      SB.h10,
                      ToolTipButton(
                        message:
                            '${S.current.Recommendation_made_by} ${item.username}',
                        onTap: () => showUserPage(
                            context: context, username: item.username!),
                        child: meta('by ${item.username ?? '?'}'),
                      ),
                      SB.h10,
                      conditional(
                        on: isHoriz,
                        parent: (child) => Expanded(child: child),
                        child: TranslaterWidget(
                          content: item.text,
                          buttonPadding: EdgeInsets.zero,
                          done: (data) => conditional(
                            on: isHoriz,
                            child: title(
                              data,
                              textOverflow: TextOverflow.fade,
                              selectable: true,
                              opacity: .9,
                            ),
                            parent: (child) => Expanded(child: child),
                          ),
                        ),
                      ),
                      SB.h5,
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(child: meta(item.timeAgo)),
                          Flexible(
                              child: ToolTipButton(
                            message: S.current.Report_Recommendation,
                            onTap: () => reportWithConfirmation(
                              type: ReportType.recommendation,
                              context: context,
                              content: title(
                                  '${S.current.Recommendation_made_by} ${item.username} & id: ${item.id}'),
                              optionalUrl:
                                  '${CredMal.htmlEnd}dbchanges.php?go=reportanimerecommendation&id=${item.id}',
                            ),
                            child: meta(S.current.Report),
                          )),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            )),
          );
        },
      ),
    );
  }
}
