import 'package:collection/collection.dart';
import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/screens/seasonal_screen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';
import 'package:hiemal_commons/hiemal_commons.dart';

void onStudioTap(AnimeStudio e, BuildContext context) {
  final animeStudio = Mal.animeStudios[e.id];
  if (animeStudio == null) {
    // Not in the generated studio list: fall back to a plain text search
    // instead of an invalid studio filter.
    gotoPage(
        context: context,
        newPage: GeneralSearchScreen(
          searchQuery: e.name ?? '',
          autoFocus: false,
          showBackButton: true,
          category: 'anime',
        ));
    return;
  }
  gotoPage(
      context: context,
      newPage: GeneralSearchScreen(
        autoFocus: false,
        showBackButton: true,
        category: 'anime',
        filterOutputs: {
          CustomFilters.animeStudiosFilter.apiFieldName!:
              CustomFilters.animeStudiosFilter..value = animeStudio
        },
      ));
}

void onMediaTypeTap(
  String mediaType,
  String category,
  BuildContext context,
) {
  bool isValidSearchableType = rankingMap.values.contains(mediaType);
  if (isValidSearchableType) {
    gotoPage(
        context: context,
        newPage: GeneralSearchScreen(
          searchQuery: "#$mediaType",
          autoFocus: false,
          category: category,
          showBackButton: true,
        ));
  }
}

class MoreInfoAnime extends StatelessWidget {
  final dynamic contentDetailed;
  final String category;
  final double horizPadding;
  final bool isModal;
  final List<AdditionalTitle>? additionalTitles;
  MoreInfoAnime({
    this.contentDetailed,
    this.category = "anime",
    this.horizPadding = 15.0,
    this.isModal = false,
    this.additionalTitles,
  });
  @override
  Widget build(BuildContext context) {
    String? broadcastTime;

    if (category.equals('anime') && contentDetailed?.broadcast != null) {
      broadcastTime = MalApi.getFormattedAiringDate(contentDetailed.broadcast);
    }

    void _onPremierTap() {
      if (category.equals("anime")) {
        final seasonType =
            seasonMapInverse[contentDetailed?.startSeason?.season?.toString()];
        final year =
            int.tryParse(contentDetailed?.startSeason?.year?.toString() ?? '');
        if (seasonType != null && year != null)
          gotoPage(
            context: context,
            newPage: SeasonalScreen(seasonType: seasonType, year: year),
          );
      }
    }

    Widget _fieldChild(
      String label,
      Widget child, [
      VoidCallback? onTap,
    ]) {
      final palette = HiemalPalette.of(context);
      return Container(
        decoration: BoxDecoration(
          color: palette.drift,
          border: Border.all(color: palette.rime),
          borderRadius: HiemalShape.tile,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: HiemalShape.tile,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.4,
                      color: palette.flurry,
                    ),
                  ),
                  const SizedBox(height: 6),
                  child,
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget _field(
      String label,
      String content, [
      VoidCallback? onTap,
    ]) {
      return _fieldChild(
        label,
        Text(content),
        onTap,
      );
    }

    // Full-width card with one value per line (synonyms, titles).
    Widget _fieldLines(String label, List<String> lines) {
      return _fieldChild(
        label,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < lines.length; i++) ...[
              if (i > 0) const SizedBox(height: 4),
              Text(lines[i]),
            ],
          ],
        ),
      );
    }

    Widget _fieldList<T>(
      String label,
      List<T> list,
      void Function(T item) onItemTap,
      String Function(T item) itemName,
    ) {
      final palette = HiemalPalette.of(context);
      // Same chip as the synopsis genre chips: dark surface, subtle border,
      // light text (ShadowButton rendered white-on-white here).
      final child = Wrap(
        alignment: WrapAlignment.start,
        spacing: 8,
        runSpacing: 8,
        children: list
            .map((e) => HiemalPressable(
                  onTap: () => onItemTap(e),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: palette.drift,
                      border: Border.all(color: palette.rimeStrong),
                      borderRadius: HiemalShape.pill,
                    ),
                    child: Text(
                      itemName(e),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: palette.glacier,
                      ),
                    ),
                  ),
                ))
            .toList(),
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: palette.glacier,
            ),
          ),
          SB.h10,
          child,
        ],
      );
    }

    List<Widget> _genreWidgets() {
      final List<MalGenre> genres = contentDetailed.genres ?? [];
      final items = genres
          .map((e) =>
              MapEntry(e, Mal.getGenreCategory(convertGenre(e, category))))
          .toList();
      final typeMap = groupBy<MapEntry<MalGenre, String>, String>(
          items, (item) => item.value);
      return typeMap.entries
          .map((e) => _fieldList<MalGenre>(
                e.key,
                e.value.map((e_) => e_.key).toList(),
                (e_) => onGenrePress(e_, category, context),
                (e_) => convertGenre(e_, category).replaceAll('_', ' '),
              ))
          .toList();
    }

    final gridFields = <Widget>[
      _field(
        S.current.Media,
        ((contentDetailed.mediaType?.toString().toUpperCase() ?? "?")),
        () => onMediaTypeTap(
            contentDetailed.mediaType?.toString() ?? "", category, context),
      ),
      _field(
        category.equals("anime") ? "Episodes" : "Volumes",
        (category.equals("anime")
            ? (contentDetailed.numEpisodes != 0
                ? (contentDetailed.numEpisodes?.toString() ??
                    S.current.UNKNOWN)
                : S.current.UNKNOWN)
            : (contentDetailed.numVolumes != 0
                ? (contentDetailed.numVolumes?.toString() ??
                    S.current.UNKNOWN)
                : S.current.UNKNOWN)),
      ),
      _field(
        S.current.Status,
        (contentDetailed.status.toString().standardize() ??
            S.current.UNKNOWN),
      ),
      _field(
        category.equals("anime")
            ? "${S.current.Premiered} "
            : "${S.current.Chapters} ",
        category.equals("anime")
            ? (((contentDetailed?.startSeason?.season
                        ?.toString()
                        .capitalize() ??
                    "?") +
                " " +
                (contentDetailed?.startSeason?.year?.toString() ?? "?")))
            : (contentDetailed.numChapters != 0
                ? (contentDetailed.numChapters?.toString() ??
                    S.current.UNKNOWN)
                : S.current.UNKNOWN),
        category.equals("anime") ? _onPremierTap : null,
      ),
      _field(
        category.equals("anime")
            ? "${S.current.Aired} "
            : "${S.current.Published} ",
        _getAiredText(),
      ),
      if (category.equals('anime')) ...[
        _field(
          S.current.Source,
          (contentDetailed?.source?.toString().standardize() ?? "?"),
        ),
        if (broadcastTime != null)
          _field(
            S.current.Broadcast,
            broadcastTime,
          ),
        _field(
          S.current.Duration,
          _getContentDuration(),
        ),
        _field(
          S.current.Rating,
          (contentDetailed?.rating
                  ?.toString()
                  .standardize()
                  ?.capitalize() ??
              "?"),
        ),
      ] else
        _field(
          S.current.Serialization,
          ((contentDetailed.serialization == null ||
                  contentDetailed.serialization.length == 0)
              ? "?"
              : (contentDetailed.serialization?.map((e) => e.name)?.reduce(
                      (value, element) => value + "," + element)) ??
                  "?"),
        ),
    ];

    final fullWidthFields = <Widget>[
      if (!nullOrEmpty(contentDetailed.alternateTitles?.synonyms))
        _fieldLines(
          S.current.Synonyms,
          (contentDetailed.alternateTitles.synonyms as List)
              .map((e) => e.toString())
              .toList(),
        ),
      _fieldLines(
        S.current.Title,
        [
          contentDetailed.title,
          contentDetailed.alternateTitles?.en,
          contentDetailed.alternateTitles?.ja,
        ]
            .where((e) => e != null && e.toString().isNotEmpty)
            .map((e) => e.toString())
            .toList(),
      ),
      if (category.equals('anime') && !nullOrEmpty(contentDetailed.studios))
        _fieldList<AnimeStudio>(
          S.current.Studios,
          contentDetailed.studios,
          (item) => onStudioTap(item, context),
          (item) => item.name ?? '?',
        ),
      if (category.equals('manga') && !nullOrEmpty(contentDetailed.authors))
        _fieldList<MangaAuthors>(
          S.current.Studios,
          contentDetailed.authors,
          (_) {},
          (e) =>
              (e.author?.firstName ?? "?") +
              " " +
              (e.author?.lastName ?? "?") +
              " (" +
              (e.role ?? '?') +
              " ) ",
        ),
      ..._genreWidgets(),
      if (_hasValidAlternateTitles())
        _fieldLines(
          S.current.AdditionalTitles,
          additionalTitles!
              .map((e) => '${e.language} ${e.title}')
              .toList(),
        ),
    ];

    // Two equal columns; IntrinsicHeight + stretch gives each row one height.
    final gridRows = <Widget>[];
    for (var i = 0; i < gridFields.length; i += 2) {
      if (i > 0) gridRows.add(const SizedBox(height: 12));
      gridRows.add(IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: gridFields[i]),
            const SizedBox(width: 12),
            Expanded(
              child: i + 1 < gridFields.length
                  ? gridFields[i + 1]
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ));
    }

    final scrollView = SingleChildScrollView(
        child: Padding(
      padding:
          EdgeInsets.only(left: horizPadding, right: horizPadding, top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...gridRows,
          for (final field in fullWidthFields) ...[
            const SizedBox(height: 16),
            field,
          ],
        ],
      ),
    ));


    if (isModal)
      return Scrollbar(
        interactive: true,
        child: scrollView,
      );
    else
      return scrollView;
  }

  bool _hasValidAlternateTitles() {
    return additionalTitles != null &&
        additionalTitles!.where((e) => e.title.notEquals('N/A')).isNotEmpty;
  }

  String _getAiredText() {
    final startDate = contentDetailed?.startDate?.toString().toDate() ?? "?";
    final endDate = contentDetailed?.endDate?.toString().toDate() ?? '?';
    if (startDate.equals(endDate)) return startDate;
    return startDate + " to " + endDate;
  }

  String _getContentDuration() {
    final durationInSeconds = contentDetailed?.averageEpisodeDuration;
    if (durationInSeconds != null && durationInSeconds > 0) {
      Duration duration = Duration(seconds: durationInSeconds);
      final minDiff = duration.inMinutes.remainder(60);
      return '${duration.inHours > 0 ? duration.inHours.toString() + '${duration.inHours == 1 ? 'hr' : 'hrs'} ' : ''}${minDiff.toString().padLeft(2, '0')}${minDiff == 1 ? 'min' : 'mins'}';
    }
    return "?";
  }
}
