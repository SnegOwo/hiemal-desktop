import 'package:auto_size_text/auto_size_text.dart';

import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/maps.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/search/allrankingwidget.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/widgets/home/animecard.dart';
import 'package:hiemal/widgets/loading/loadingcard.dart';
import 'package:hiemal/widgets/shimmecolor.dart';
import 'package:hiemal/widgets/translator.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';

class AllGenreWidget extends StatelessWidget {
  final String category;
  const AllGenreWidget({
    super.key,
    required this.category,
  });

  @override
  Widget build(BuildContext context) {
    return StateFullFutureWidget<List<GenreType>>(
      done: (data) => _buildExpandableGenreCategories(data.data ?? [], context),
      loadingChild: _loading(),
      future: () => HiemalApi.i.getGenreTypes(category),
    );
  }

  Widget _loading() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          for (int i = 0; i < 3; ++i)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0),
              child: ShimmerColor(
                LoadingCard(
                  height: 120.0,
                  width: 140,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildExpandableGenreCategories(
    List<GenreType> genreTypes,
    BuildContext context,
  ) {
    final map = genreTypes
        .where((e) => user.pref.nsfw || 'Explicit Genres'.notEquals(e.type))
        .fold(<String, List<MalGenre>>{}, (map, element) {
      var type = element.type ?? '';
      if (map.containsKey(type)) {
        map[type]!.addAll(element.genres ?? []);
      } else {
        map[type] = element.genres ?? [];
      }
      return map;
    });

    final cards = [
      for (final entry in map.entries)
        imageTextCard(
          context: context,
          onTap: () =>
              _showGenresDialog(context, entry.key, entry.value, category),
          icon: switch (entry.key) {
            'Genres' => Icons.category_outlined,
            'Themes' => Icons.layers_outlined,
            'Demographics' => Icons.people_outline,
            _ => Icons.ac_unit_rounded,
          },
          text: entry.key,
          meta: '${entry.value.length}',
        ),
    ];
    if (ShellScope.of(context)) return cardGrid(cards);
    return SizedBox(
      height: 108,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20.0),
        children: [
          for (final card in cards)
            Padding(
                padding: const EdgeInsets.fromLTRB(5, 0, 5, 12), child: card),
        ],
      ),
    );
  }

  void _showGenresDialog(
    BuildContext context,
    String genreType,
    List<MalGenre> genres,
    String category,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => GenreSheet(
        genreType: genreType,
        genres: genres,
        category: category,
      ),
    );
  }
}

/// The genre picker sheet body. Public so widget tests can pump it without
/// going through the network-backed [AllGenreWidget].
class GenreSheet extends StatelessWidget {
  const GenreSheet({
    super.key,
    required this.genreType,
    required this.genres,
    required this.category,
  });

  final String genreType;
  final List<MalGenre> genres;
  final String category;

  @override
  Widget build(BuildContext context) {
    // Bars are proportional to the largest genre, so the biggest one fills.
    final maxCount =
        genres.fold<int>(0, (m, g) => (g.count ?? 0) > m ? g.count! : m);
    return SizedBox(
      width: double.infinity,
      child: Material(
        child: Padding(
          padding: const EdgeInsets.all(HiemalShape.padScreen),
          child: CustomScrollView(
            slivers: [
              SB.lh30,
              SliverAppBar(
                title: Text(genreType),
                pinned: true,
                automaticallyImplyLeading: false,
                elevation: 0,
                floating: true,
                // Transparent (theme): bottom fade dissolves grid under it.
                bottom: HiemalFadeStrip.bottomFade(),
                actions: [HiemalPressScale(child: CloseButton())],
              ),
              SB.lh20,
              SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount:
                      (MediaQuery.sizeOf(context).width ~/ 260).clamp(2, 6),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  // 128 (was 104): room for the 48dp info hit area in tiles.
                  mainAxisExtent: 128,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final tile = GenreTile(
                      genre: genres[i],
                      category: category,
                      maxCount: maxCount,
                    );
                    // Only the opening viewport cascades; tiles built later by
                    // the sliver would otherwise re-run the delay mid-scroll.
                    return i < 10
                        ? HiemalStagger(
                            index: i, beginScale: 0.98, child: tile)
                        : tile;
                  },
                  childCount: genres.length,
                ),
              ),
              SB.lh40,
            ],
          ),
        ),
      ),
    );
  }
}

/// One genre tile: name, quiet count, and a proportional bar.
class GenreTile extends StatelessWidget {
  const GenreTile({
    super.key,
    required this.genre,
    required this.category,
    required this.maxCount,
  });

  final MalGenre genre;
  final String category;
  final int maxCount;

  void _showDescription(BuildContext context, String name, String desc) {
    HiemalHaptics.tap();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(name),
        content: SingleChildScrollView(
            child: TranslaterWidget(
          reversed: true,
          content: desc,
          done: (p0) => Text(p0 ?? ''),
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: Text('Close'))
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final reduceMotion = HiemalMotion.reduceMotion(context);
    final name = convertGenre(genre, category).replaceAll('_', ' ');
    final desc = (category.equals('anime') ? genreAnimeDescMap : genreMangaDescMap)
        ['${genre.id}'];
    final count = genre.count ?? 0;
    final fraction = maxCount <= 0 ? 0.0 : (count / maxCount).clamp(0.0, 1.0);
    final countText = _GenreCount(count: count, color: palette.flurry);

    return HiemalPressable(
      borderRadius: HiemalShape.tile,
      onTap: () => onGenrePress(genre, category, context),
      semanticLabel: '$name, ${userCountFormat.format(count)} titles',
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        decoration: BoxDecoration(
          color: palette.snowbank,
          borderRadius: HiemalShape.tile,
          border: Border.all(color: palette.rime),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AutoSizeText(
              name,
              maxLines: 2,
              minFontSize: 10,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontSize: 17,
                    height: 1.15,
                    color: palette.glacier,
                  ),
            ),
            const SizedBox(height: 4),
            if (desc == null)
              countText
            else
              Semantics(
                button: true,
                label: 'About $name',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _showDescription(context, name, desc),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: countText),
                      const SizedBox(width: 4),
                      // A7: 48dp transparent hit area, glyph stays 12dp.
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: Center(
                          child: Icon(Icons.info_outline,
                              size: 12, color: palette.flurry),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const Spacer(),
            const SizedBox(height: 8),
            Container(
              height: 3,
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                color: palette.rime,
                borderRadius: HiemalShape.pill,
              ),
              child: reduceMotion
                  ? _bar(fraction, palette.glacier)
                  : TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: fraction),
                      duration: HiemalMotion.large,
                      curve: HiemalMotion.enter,
                      builder: (context, value, _) =>
                          _bar(value, palette.glacier),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bar(double widthFactor, Color color) {
    return FractionallySizedBox(
      heightFactor: 1,
      widthFactor: widthFactor,
      child: ClipRRect(
        borderRadius: HiemalShape.pill,
        child: ColoredBox(color: color),
      ),
    );
  }
}

/// `5.08K titles`, counted up once when the tile first paints.
class _GenreCount extends StatelessWidget {
  const _GenreCount({required this.count, required this.color});

  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: 11,
          color: color,
        );
    Widget text(double value) => Text(
          '${userCountFormat.format(value)} titles',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
    if (HiemalMotion.reduceMotion(context)) return text(count.toDouble());
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: count.toDouble()),
      duration: HiemalMotion.large,
      curve: HiemalMotion.air,
      builder: (context, value, _) => text(value),
    );
  }
}
