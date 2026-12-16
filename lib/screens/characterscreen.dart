import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/cache/topcharactermanager.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/plainscreen.dart';
import 'package:hiemal/util/pathutils.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/common/image_preview.dart';
import 'package:hiemal/widgets/common/share_builder.dart';
import 'package:hiemal/widgets/customappbar.dart';
import 'package:hiemal/widgets/headerwidget.dart';
import 'package:hiemal/widgets/home/animecard.dart';
import 'package:hiemal/widgets/home/bookmarks_widget.dart';
import 'package:hiemal/widgets/shimmecolor.dart';
import 'package:hiemal/widgets/translator.dart';
import 'package:hiemal/util/image_decode.dart';
import 'package:hiemal/util/responsive_helper.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';

enum VoiceSortType { mostRecent, favorites, title }

final Map<int, int> _favoritesCache = {};

class CharacterScreen extends StatefulWidget {
  final int id;
  final String charaCategory;
  const CharacterScreen(
      {Key? key, required this.id, this.charaCategory = "character"})
      : super(key: key);

  @override
  _CharacterScreenState createState() => _CharacterScreenState();
}

class _CharacterScreenState extends State<CharacterScreen> {
  late int id;
  ExternalCharacterData? characterInfo;
  ExternalPeopleData? personInfo;
  int pageIndex = 0;
  String chara = "character";
  List<String> characterPics = [];
  StreamListener listener = StreamListener(0);
  VoiceSortType _voiceSort = VoiceSortType.mostRecent;
  bool _isSortingFavorites = false;
  List<VoicesFull> _originalVoices = [], _sortedVoices = [];
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    id = widget.id;
    chara = widget.charaCategory;

    if (chara.equals("character")) {
      getCharacterDetails();
      getCharacterPictures();
    } else {
      getSeiyuuDetails();
      getSeiyuuPics();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  getSeiyuuDetails() async {
    var _personInfo =
        await HiemalApi.i.getCharaPeopleInfo(id, DataUnionType.people);
    if (_personInfo != null) {
      personInfo = _personInfo as ExternalPeopleData;

      // add voiced characters excluding duplicates
      final seen = <int>{};
      _originalVoices = [];
      for (final v in personInfo?.voices ?? []) {
        final id = v.character?.malId;
        if (id != null && !seen.contains(id)) {
          seen.add(id);
          _originalVoices.add(v);
        }
      }
      _sortedVoices = List.from(_originalVoices);

      characterPics.insert(0, personInfo!.images?.jpg?.imageUrl ?? '');
      applyChanges();
    } else {
      showToast(S.current.Couldnt_retreive_Content);
    }
  }

  getSeiyuuPics() async {
    var _characterPics = await HiemalApi.i.getPictures(id, 'people');
    if (_characterPics != null && _characterPics.isNotEmpty) {
      characterPics.addAll(_characterPics);
      applyChanges();
    }
  }

  getCharacterDetails() async {
    var _characterInfo =
        await HiemalApi.i.getCharaPeopleInfo(id, DataUnionType.character);
    if (_characterInfo != null) {
      characterInfo = _characterInfo as ExternalCharacterData;
      characterPics.insert(0, characterInfo!.images?.jpg?.imageUrl ?? '');
      applyChanges();
    } else {
      showToast(S.current.Couldnt_retreive_Content);
    }
  }

  getCharacterPictures() async {
    var _characterPics = await HiemalApi.i.getPictures(id, 'character');
    if (_characterPics != null && _characterPics.isNotEmpty) {
      characterPics.addAll(_characterPics);
      applyChanges();
    }
  }

  applyChanges() {
    if (mounted) setState(() {});
  }

  String get appbarTitle =>
      characterInfo?.name ??
      personInfo?.name ??
      (chara.equals('character') ? S.current.Character : S.current.Seiyuu);

  @override
  Widget build(BuildContext context) {
    return TitlebarScreen(
      (characterInfo != null || personInfo != null)
          ? content()
          : ShimmerColor(content()),
      appbarTitle: '',
      floatingActionButton: (characterInfo != null || personInfo != null)
          ? BookMarkFloatingButton(
              type: BookmarkType.values.byName(
                  widget.charaCategory.equals('character')
                      ? 'character'
                      : 'person'),
              id: id,
              data: chara.equals("character") ? characterInfo : personInfo,
            )
          : null,
      actions: [
        PopupMenuBuilder(
          menuItems: [
            shareMenuItem()
              ..onTap = () => openShareBuilder(
                    context,
                    buildShareInputs(
                        characterInfo ?? personInfo, _buildNode.toUrl()),
                    '${S.current.Share} $appbarTitle',
                  ),
            browserMenuItem()
              ..onTap = () => launchURLWithConfirmation(_buildNode.toUrl(),
                  context: context)
          ],
        )
      ],
    );
  }

  HiemalNode get _buildNode {
    return HiemalNode(
      category: chara.equals("character") ? "character" : "people",
      id: id,
    );
  }

  Widget content() {
    if (ResponsiveHelper.isTabletOrLarger(context)) {
      return _buildTabletLayout();
    }
    return _buildMobileLayout();
  }

  Widget _buildTabletLayout() {
    final screenWidth = MediaQuery.of(context).size.width;
    // For foldable devices or narrow screens, use smaller left panel
    final leftPanelWidth = screenWidth < 800 ? 280.0 : 400.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: leftPanelWidth,
          color: HiemalPalette.of(context).frost,
          child: SingleChildScrollView(
            child: _profile(tablet: true),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 24),
            child: _sections(),
          ),
        )
      ],
    );
  }

  Widget _buildMobileLayout() {
    return SingleChildScrollView(
      child: Column(children: [_profile(), _sections()]),
    );
  }

  Widget _profile({bool tablet = false}) {
    final palette = HiemalPalette.of(context);
    final character = chara.equals('character');
    final name = character ? characterInfo?.name : personInfo?.name;
    final alternate = character
        ? characterInfo?.nameKanji
        : [personInfo?.givenName, personInfo?.familyName]
            .whereType<String>()
            .where((part) => part.isNotEmpty)
            .join(', ');
    final favorites =
        character ? characterInfo?.favorites : personInfo?.favorites;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        children: [
          Text(name ?? S.current.Loading_Content,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w700,
                  fontSize: tablet ? 40 : 36,
                  letterSpacing: -1.4,
                  color: palette.glacier)),
          if (alternate != null && alternate.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(alternate,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontFamily: 'Geist',
                    fontWeight: FontWeight.w500,
                    fontSize: 16,
                    color: palette.flurry)),
          ],
          const SizedBox(height: 24),
          if (tablet)
            _imageSlider(viewportFraction: .75, aspectRatio: .9)
          else
            _imageSlider(),
          const SizedBox(height: 24),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.favorite, color: palette.glacier),
            const SizedBox(width: 12),
            Flexible(
                child: Text(favorites?.toString() ?? '?',
                    style: TextStyle(
                        fontFamily: 'Geist',
                        fontWeight: FontWeight.w700,
                        fontSize: 24,
                        color: palette.glacier))),
            const SizedBox(width: 12),
            Icon(Icons.people, color: palette.glacier),
          ]),
          Text(S.current.Favorites,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontFamily: 'Geist',
                  fontWeight: FontWeight.w500,
                  fontSize: 12,
                  color: palette.flurry)),
        ],
      ),
    );
  }

  Widget _sections() {
    final reduced = HiemalMotion.reduceMotion(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HeaderWidget(
        header: [S.current.About, S.current.Details],
        selectedIndex: pageIndex,
        onPressed: (index) => setState(() => pageIndex = index),
      ),
      Container(
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
            color: HiemalPalette.of(context).drift,
            borderRadius: HiemalShape.card),
        child: AnimatedSwitcher(
          duration: Duration(milliseconds: reduced ? 150 : 300),
          switchInCurve: HiemalMotion.enter,
          switchOutCurve: HiemalMotion.air,
          layoutBuilder: (current, previous) => Stack(
            alignment: AlignmentDirectional.topStart,
            children: [...previous, if (current != null) current],
          ),
          child: KeyedSubtree(
              key: ValueKey(pageIndex),
              child: pageIndex == 0 ? _aboutWidget() : _detailsWidget()),
        ),
      ),
    ]);
  }

  Widget _imageSlider(
      {double viewportFraction = 0.45, double aspectRatio = 2}) {
    var isEmpty = characterPics.isEmpty;
    return HiemalPressable(
      borderRadius: HiemalShape.poster,
      onTap: () {
        if (isEmpty) return;
        zoomInImageList(context, characterPics, listener.currentValue);
      },
      child: CarouselSlider(
          items: isEmpty
              ? [
                  ClipRRect(
                    borderRadius: HiemalShape.poster,
                    child: AspectRatio(
                      aspectRatio: 1.5,
                      child: Image.asset("assets/images/user-unknown.jpg"),
                    ),
                  )
                ]
              : characterPics
                  .map((e) => ClipRRect(
                        borderRadius: HiemalShape.poster,
                        child: AspectRatio(
                          aspectRatio: 1.5,
                          child: CachedNetworkImage(
                              imageUrl: e,
                              fit: BoxFit.cover,
                              // Screen width overestimates the padded
                              // carousel box, so this never undersizes.
                              memCacheWidth: decodeWidthFor(context,
                                  width: MediaQuery.sizeOf(context).width *
                                      viewportFraction)),
                        ),
                      ))
                  .toList(),
          options: CarouselOptions(
              onPageChanged: (index, reason) {
                listener.update(index);
              },
              aspectRatio: aspectRatio,
              viewportFraction: viewportFraction,
              autoPlay: true,
              enableInfiniteScroll: true,
              enlargeCenterPage: true)),
    );
  }

  Widget _aboutWidget() {
    final content = chara.equals("character")
        ? (characterInfo?.about ?? "...")
        : (personInfo?.about ?? "...");
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TranslaterWidget(
          content: content,
          reversed: true,
          done: (text) => Text(
            text ?? '...',
            style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: HiemalPalette.of(context).glacier),
          ),
        ),
      ],
    );
  }

  Widget _detailsWidget() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chara.equals("character"))
          _detailBuilder(
            title: "Animeography",
            category: "anime",
            rawList: characterInfo?.anime?.map((e) => e.anime).toList(),
          )
        else
          _detailBuilder(
            title: S.current.Voice_Acting_Roles,
            category: "character",
            rawList: _sortedVoices,
            showSort: true,
          ),
        _detailBuilder(
          title: chara.equals("character")
              ? "Mangaography"
              : S.current.Published_Manga,
          category: "manga",
          rawList: chara.equals("character")
              ? characterInfo?.manga?.map((e) => e.manga).toList()
              : personInfo?.manga?.map((e) => e.manga).toList(),
        ),
        _detailBuilder(
          title: chara.equals("character")
              ? S.current.Voice_Actors
              : S.current.Anime_Staff,
          category: chara.equals("character") ? "person" : "anime",
          rawList: chara.equals("character")
              ? characterInfo?.voices?.map((e) => e.person).toList()
              : personInfo?.anime?.map((e) => e.anime).toList(),
        ),
      ],
    );
  }

  Widget titleWidget(String value) {
    if (value.isEmpty) return SizedBox.shrink();
    return Text(value,
        style: TextStyle(
            fontFamily: 'Geist',
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: HiemalPalette.of(context).glacier));
  }

  Widget _detailBuilder({
    required String title,
    required String category,
    required List? rawList,
    bool showSort = false,
  }) {
    List list = rawList ?? [];

    if (showSort) {
      list = _sortedVoices;
    }

    return Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: HiemalPalette.of(context).snowbank,
            borderRadius: HiemalShape.tile),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: titleWidget(title)),
                if (showSort)
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: _isSortingFavorites
                        ? Padding(
                            padding: const EdgeInsets.all(4),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : PopupMenuButton<VoiceSortType>(
                            enabled: !_isSortingFavorites,
                            padding: EdgeInsets.zero,
                            tooltip: 'Sort',
                            icon: Icon(Icons.sort, size: 20),
                            onSelected: (sort) async {
                              if (_isSortingFavorites) return;

                              if (sort == VoiceSortType.favorites) {
                                if (mounted)
                                  setState(() => _isSortingFavorites = true);

                                // Preload top favorites for instant counts
                                try {
                                  final tcm = TopCharactersManager();
                                  await tcm.ensureLoaded();
                                  for (final v in _originalVoices) {
                                    final id = v.character?.malId;
                                    if (id != null) {
                                      final fav = tcm.getFavoriteCount(id);
                                      if (fav != null)
                                        _favoritesCache[id] = fav;
                                    }
                                  }
                                } catch (_) {}

                                // Instant sort using what we have
                                if (mounted) {
                                  setState(() {
                                    _voiceSort = sort;
                                  });
                                  _sortVoices();
                                }

                                // Keep the spinner visible while finishing the rest
                                await _fetchMissingFavorites();

                                if (mounted)
                                  setState(() => _isSortingFavorites = false);
                                return;
                              }

                              if (mounted) {
                                setState(() {
                                  _voiceSort = sort;
                                });
                                _sortVoices();
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                  value: VoiceSortType.mostRecent,
                                  child: Text('Most Recent')),
                              PopupMenuItem(
                                  value: VoiceSortType.favorites,
                                  child: Text('Favorites')),
                              PopupMenuItem(
                                  value: VoiceSortType.title,
                                  child: Text('Title')),
                            ],
                          ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            list.isEmpty
                ? Padding(
                    padding: EdgeInsets.only(bottom: 30),
                    child: showNoContent(),
                  )
                : SizedBox(
                    height: 180,
                    child: ListView.builder(
                      key: showSort ? ValueKey(_voiceSort) : null,
                      itemCount: list.length,
                      scrollDirection: Axis.horizontal,
                      itemBuilder: (_, index) {
                        final item = list[index];
                        final role = showSort ? item.character : item;

                        if (role == null) return SizedBox.shrink();
                        return Padding(
                          padding: EdgeInsets.symmetric(horizontal: 5),
                          child: HiemalStagger(
                              index: index,
                              child: HiemalPressScale(
                                  child: CharacterCardLoader(
                                role: role,
                                category: category,
                              ))),
                        );
                      },
                    ),
                  ),
          ],
        ));
  }

  Future<bool> _fetchFavorites(List<VoicesFull> voices) async {
    for (var voice in voices) {
      if (_disposed) return false;

      final id = voice.character?.malId;
      if (id != null && !_favoritesCache.containsKey(id)) {
        try {
          final data =
              await HiemalApi.i.getCharaPeopleInfo(id, DataUnionType.character);
          if (data is ExternalCharacterData) {
            _favoritesCache[id] = data.favorites ?? 0;
          } else {
            showToast(S.current.Rate_limit_reached);
            return false;
          }
        } catch (_) {}
      }
    }
    return true;
  }

  Future<void> _fetchMissingFavorites() async {
    // 1) Fill from TopCharactersManager if available
    try {
      final tcm = TopCharactersManager();
      await tcm.ensureLoaded();
      for (final v in _originalVoices) {
        final id = v.character?.malId;
        if (id != null && !_favoritesCache.containsKey(id)) {
          final fav = tcm.getFavoriteCount(id);
          if (fav != null) _favoritesCache[id] = fav;
        }
      }
    } catch (_) {}

    // 2) Fetch the rest via HiemalApi (characters not present in the top dataset)
    final remaining = <VoicesFull>[];
    for (final v in _originalVoices) {
      final id = v.character?.malId;
      if (id != null && !_favoritesCache.containsKey(id)) {
        remaining.add(v);
      }
    }

    if (await _fetchFavorites(remaining)) {
      showToast(S.current.Sorting_finished);
    }
  }

  void _sortVoices() {
    if (_originalVoices.isEmpty) return;

    List<VoicesFull> voices = List.from(_originalVoices);

    if (_voiceSort == VoiceSortType.title) {
      voices.sort((a, b) =>
          (a.character?.name ?? '').compareTo(b.character?.name ?? ''));
    } else if (_voiceSort == VoiceSortType.favorites) {
      voices.sort((a, b) {
        final favA = _favoritesCache[a.character?.malId ?? -1] ?? 0;
        final favB = _favoritesCache[b.character?.malId ?? -1] ?? 0;
        return favB.compareTo(favA);
      });
    } else {
      // no sorting needed as Most Recent is the default order
    }

    setState(() {
      _sortedVoices = voices;
    });
  }
}

class CharacterCardLoader extends StatefulWidget {
  final dynamic role;
  final String category;

  const CharacterCardLoader(
      {required this.role, required this.category, super.key});

  @override
  State<CharacterCardLoader> createState() => _CharacterCardLoaderState();
}

class _CharacterCardLoaderState extends State<CharacterCardLoader> {
  late Node _node;

  @override
  void initState() {
    super.initState();
    final String? title = (widget.category.equals("character") ||
            widget.category.equals("person"))
        ? widget.role?.name
        : widget.role?.title;
    final imageUrl =
        widget.role.images?.webp?.imageUrl ?? widget.role.images?.jpg?.imageUrl;

    _node = Node(
      id: widget.role.malId,
      title: title,
      mainPicture: Picture(
        large: imageUrl,
        medium: imageUrl,
      ),
      favorites: null,
    );

    _loadFavoritesIfNeeded();
  }

  void _loadFavoritesIfNeeded() async {
    if (_node.favorites != null || _node.id == null) return;
    if (widget.category != "character") return;

    // 1) Try TopCharactersManager first for instant cached counts
    try {
      final tcm = TopCharactersManager();
      await tcm.ensureLoaded();
      final fav = tcm.getFavoriteCount(_node.id!);
      if (fav != null && mounted) {
        _favoritesCache[_node.id!] = fav;
        setState(() {
          _node = Node(
            id: _node.id,
            title: _node.title,
            mainPicture: _node.mainPicture,
            favorites: fav,
          );
        });
      }
    } catch (_) {}

    // 2) Refresh via HiemalApi (also updates image if needed)
    try {
      final data =
          await HiemalApi.i.getCharaPeopleInfo(_node.id!, DataUnionType.character);
      if (data is ExternalCharacterData && mounted) {
        final imageUrl =
            data.images?.webp?.imageUrl ?? data.images?.jpg?.imageUrl;
        _favoritesCache[_node.id!] = data.favorites ?? 0;
        setState(() {
          _node = Node(
            id: _node.id,
            title: _node.title,
            mainPicture: Picture(
              large: imageUrl,
              medium: imageUrl,
            ),
            favorites: data.favorites,
          );
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return AnimeGridCard(
      category: widget.category,
      height: 140,
      width: 105,
      onTap: () {
        if (widget.category.equals("character") ||
            widget.category.equals("person")) {
          gotoPage(
            context: context,
            newPage: CharacterScreen(
              id: _node.id!,
              charaCategory: widget.category,
            ),
          );
        } else {
          gotoPage(
            context: context,
            newPage: ContentDetailedScreen(
              category: widget.category,
              id: _node.id,
              node: _node,
            ),
          );
        }
      },
      node: _node,
    );
  }
}
