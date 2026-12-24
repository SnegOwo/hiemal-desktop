import 'dart:math' as math;

import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:flutter/material.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/main.dart' show user;
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart' show AuthStatus;
import 'package:hiemal/util/image_decode.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/util/responsive_helper.dart';

class AllRankingWidget extends StatelessWidget {
  final String category;
  final bool fullScreen;
  static const horizPadding = 20.0;
  const AllRankingWidget({
    required this.category,
    this.fullScreen = false,
    Key? key,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final bool isAnime = category.equals('anime');
    void _onCategoryTap(String? type, BuildContext context) {
      if (type != null && type.equals('ona')) {
        gotoPage(
          context: context,
          newPage: GeneralSearchScreen(
            filterOutputs: {
              CustomFilters.animeTypeFilter.apiFieldName!:
                  CustomFilters.animeTypeFilter..value = type
            },
            category: category,
            autoFocus: false,
          ),
        );
      } else {
        gotoPage(
          context: context,
          newPage: GeneralSearchScreen(
            category: category,
            searchQuery: '#$type' + (isAnime ? '' : '@manga'),
            autoFocus: false,
          ),
        );
      }
    }

    Widget rankingTile(BuildContext context, String? type, String text) {
      // Match HomePageUtils' ranking request without fetching on a cache miss.
      final fields = user.status == AuthStatus.AUTHENTICATED ? 'my_list_status,' : '';
      final key = '${CredMal.endPoint}$category/ranking?ranking_type=$type'
          '&limit=${user.pref.homePageItemsPerCategory}&offset=0'
          '&fields=${fields}mean,num_list_users,genres,alternative_titles,num_episodes'
          '&nsfw=${user.pref.nsfw ? 1 : 0}';
      return FutureBuilder<dynamic>(
        key: ValueKey(key),
        future: CacheManager.instance.getCachedContent(key),
        builder: (context, snapshot) {
          String? poster;
          if (snapshot.data case {'data': List entries}) {
            for (final entry in entries) {
              if (entry case {'node': {'main_picture': Map picture}}) {
                final url = picture['medium'] ?? picture['large'];
                if (url is String && url.startsWith('https://')) {
                  poster = url;
                  break;
                }
              }
            }
          }
          return imageTextCard(
            context: context,
            onTap: () => _onCategoryTap(type, context),
            imageUrl: poster,
            icon: switch (type) {
              'upcoming' => Icons.event_outlined,
              'bypopularity' => Icons.trending_up_rounded,
              'favorite' => Icons.favorite_border,
              'all' => Icons.star_outline_rounded,
              'airing' => Icons.sensors_rounded,
              'movie' => Icons.movie_outlined,
              'tv' => Icons.tv_rounded,
              'ova' => Icons.album_outlined,
              'ona' => Icons.language_rounded,
              'special' => Icons.auto_awesome_outlined,
              _ => Icons.ac_unit_rounded,
            },
            text: text,
          );
        },
      );
    }

    /// Get adaptive grid column count for category cards
    int _getCategoryGridCount(BuildContext context) {
      final screenSize = ResponsiveHelper.getScreenSize(context);
      return switch (screenSize) {
        ScreenSize.compact => MediaQuery.sizeOf(context).width < 480 ? 1 : 2,
        ScreenSize.medium => 3, // Small tablet: 3 columns
        ScreenSize.expanded => 4, // Large tablet: 4 columns
        ScreenSize.large => 5, // Desktop: 5 columns
        ScreenSize.extraLarge => 6, // Ultra-wide: 6 columns
      };
    }

    Widget _buildBody(BuildContext context, Map<Enum, String> rankingMap,
        Map<Enum, String> rankingTypeMap) {
      final entries = rankingMap.entries.toList();
      final horizontalPadding = ResponsiveHelper.getHorizontalPadding(context);
      final crossAxisCount = _getCategoryGridCount(context);

      return GridView.builder(
        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: 20.0,
        ),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          mainAxisExtent: 96,
        ),
        itemCount: entries.length,
        itemBuilder: (context, index) {
          final entry = entries[index];
          final type = rankingTypeMap[entry.key];
          return rankingTile(context, type, entry.value);
        },
      );
    }

    final _rankingMap = isAnime ? desiredTopAnimeOrder : desiredMangaRankingMap;
    final _rankingTypeMap = isAnime ? rankingMap : mangaRankingMap;
    if (fullScreen) {
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !ShellScope.of(context),
          title: Text(
            '${S.current.Categories} $category',
          ),
        ),
        body: _buildBody(context, _rankingMap, _rankingTypeMap),
      );
    }

    if (ShellScope.of(context)) {
      return cardGrid([
        for (final entry in _rankingMap.entries)
          rankingTile(context, _rankingTypeMap[entry.key], entry.value),
      ]);
    }

    return Container(
      height: 108,
      child: ListView.builder(
        itemCount: _rankingMap.length,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: horizPadding),
        itemBuilder: (context, index) {
          final entry = _rankingMap.entries.elementAt(index);
          final type = _rankingTypeMap[entry.key];
          return Padding(
            padding: const EdgeInsets.fromLTRB(5, 0, 5, 12),
            child: rankingTile(context, type, entry.value),
          );
        },
      ),
    );
  }
}

/// Desktop: all of them in view, in even columns, nothing off the edge.
Widget cardGrid(List<Widget> cards) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: LayoutBuilder(builder: (context, box) {
        const gap = 12.0;
        final across = math.max(1, (box.maxWidth + gap) ~/ (190 + gap));
        final width = (box.maxWidth - gap * (across - 1)) / across - .01;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final card in cards)
            SizedBox(width: width, height: 60, child: card),
        ]);
      }),
    );

Widget imageTextCard({
  required BuildContext context,
  IconData icon = Icons.ac_unit_rounded,
  BorderRadius borderRadius = HiemalShape.tile,
  required VoidCallback onTap,
  String? imageUrl,
  required String text,
  String? meta,
}) {
  final palette = HiemalPalette.of(context);
  final dense = ShellScope.of(context);
  final fallback = ColoredBox(
    color: palette.drift,
    child: Icon(icon, size: dense ? 18 : null, color: palette.glacier),
  );
  return SizedBox(
    width: 232,
    child: HiemalPressable(
      onTap: onTap,
      borderRadius: borderRadius,
      child: Container(
        decoration: BoxDecoration(
          color: palette.snowbank,
          borderRadius: borderRadius,
        ),
        padding: EdgeInsets.all(dense ? 8 : 12),
        child: Row(
          children: [
            SizedBox(
              width: dense ? 34 : 56,
              height: dense ? 44 : 72,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(dense ? 8 : 16),
                child: imageUrl == null
                    ? fallback
                    : Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        cacheWidth: decodeWidthFor(context, width: 140),
                        errorBuilder: (_, __, ___) => fallback,
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(child: Text(text, maxLines: dense ? 1 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall)),
                  if (meta != null)
                    Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
