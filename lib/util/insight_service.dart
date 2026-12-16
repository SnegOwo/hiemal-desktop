import 'dart:collection';

import 'package:collection/collection.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal_commons/hiemal_commons.dart';

enum Distribution {
  genre,
  studio_author,
  mediaType,
  source,
}

class ScoreItem {
  int count;
  int sum;
  double mean;
  // Entries with a score; unscored entries count toward [count] (full-list
  // totals) but must not drag [mean] toward zero.
  int scored = 0;
  final MalGenre? genre;
  final String? status;
  final AnimeStudio? studio;
  final MangaAuthors? author;
  final String? mediaType;
  final String? source;
  ScoreItem(
    this.count,
    this.sum,
    this.mean, {
    this.genre,
    this.status,
    this.studio,
    this.author,
    this.mediaType,
    this.source,
  });
}

/// Bucket key for a studio: the MAL id when present, else the trimmed,
/// case-folded name. MAL returns the same studio as "CloverWorks" and
/// "CloverWorks " (and in varying case), which used to open two buckets.
String? studioBucketKey(AnimeStudio studio) {
  if (studio.id != null) return '${studio.id}';
  final name = studio.name?.trim().toLowerCase();
  return (name == null || name.isEmpty) ? null : name;
}

class ScoreDiffNode implements Comparable<ScoreDiffNode> {
  static final validStatus = ['reading', 'watching', 'completed'];
  final double scoreDiff;
  final BaseNode baseNode;
  ScoreDiffNode(this.scoreDiff, this.baseNode);

  @override
  int compareTo(ScoreDiffNode other) {
    return other.scoreDiff.compareTo(this.scoreDiff);
  }
}

class UserInsights {
  final Map<int, Map<String, int>> statusScoreDistributionMap = {};
  // final Map<String, Map<String, ScoreItem>> genreStatusScoreMap = {};
  // final Map<String, Map<String, ScoreItem>> studioAuthorStatusScoreMap = {};
  // final Map<String, Map<String, ScoreItem>> mediaTypeStatusScoreMap = {};
  // final Map<String, Map<String, ScoreItem>> sourceStatusScoreMap = {};
  final Map<Distribution, Map<String, Map<String, ScoreItem>>> distributionMap =
      {};
  final Set<ScoreDiffNode> iLikeItTheyHateIt = SplayTreeSet();
  final Set<int> _idSet = {};
  int? unrankedShows;
  // Unique entries seen, scored or not: the denominator for % of entries.
  int entryCount = 0;
  // List-derived hero aggregates (deduped): scored mean + read totals.
  int scoreSum = 0;
  int scoredEntries = 0;
  int chaptersRead = 0;
  int volumesRead = 0;
  double? get meanScore => scoredEntries > 0 ? scoreSum / scoredEntries : null;
  final List<BaseNode> _basenodes;
  final String category;

  static Iterable<MapEntry<String, Map<String, ScoreItem>>> _getEmptyMap(
      String category) {
    return (category.equals('anime') ? myAnimeStatusMap : myMangaStatusMap)
        .keys
        .map((e) => MapEntry(e, {}));
  }

  UserInsights(this._basenodes, this.category) {
    unrankedShows = 0;
    Map<int, Map<String, int>> _statusScoreDistributionMap = {};

    final Map<Distribution, Map<String, Map<String, ScoreItem>>>
        _distributionMap = Map.fromEntries(Distribution.values
            .map((e) => MapEntry(e, Map.fromEntries(_getEmptyMap(category)))));
    Map<String, int> getInnerMap() => Map.fromEntries(
        (category.equals('anime') ? myAnimeStatusMap : myMangaStatusMap)
            .keys
            .map((e) => MapEntry(e, 0)));
    for (final item in _basenodes) {
      final myListStatus = item.myListStatus;
      final node = item.content;
      String? statusKey = null;
      int? scoreKey = null;
      List<MalGenre>? _genres;
      List<AnimeStudio>? studios;
      List<MangaAuthors>? authors;
      String? mediaType;
      String? source;
      int? id = null;
      double? mean = null;

      if (myListStatus is MyAnimeListStatus) {
        statusKey = myListStatus.status;
        scoreKey = myListStatus.score;
      } else if (myListStatus is MyMangaListStatus) {
        statusKey = myListStatus.status;
        scoreKey = myListStatus.score;
      }
      if (node is AnimeDetailed) {
        // meanKey = node.mean;
        _genres = node.genres;
        id = node.id;
        mean = node.mean;
        studios = node.studios;
        mediaType = node.mediaType;
        source = node.source;
      } else if (node is MangaDetailed) {
        // meanKey = node.mean;
        _genres = node.genres;
        mean = node.mean;
        id = node.id;
        authors = node.authors;
        mediaType = node.mediaType;
      }

      if (id != null) {
        if (_idSet.lookup(id) != null) {
          continue;
        } else {
          _idSet.add(id);
        }
      }
      entryCount++;
      if ((scoreKey ?? 0) > 0) {
        scoredEntries++;
        scoreSum += scoreKey!;
      }
      if (myListStatus is MyMangaListStatus) {
        chaptersRead += myListStatus.numChaptersRead ?? 0;
        volumesRead += myListStatus.numVolumesRead ?? 0;
      }

      // Unscored entries still belong in every distribution count (media
      // type totals must sum to the full list); only score-based views skip
      // them, and ScoreItem.scored keeps their mean honest.
      final score = scoreKey ?? 0;
      if (score == 0) {
        unrankedShows = (unrankedShows ?? 0) + 1;
      }
      if (mean != null &&
          mean > 0 &&
          mean < 7.05 &&
          score > 7 &&
          ScoreDiffNode.validStatus.contains(statusKey)) {
        iLikeItTheyHateIt.add(ScoreDiffNode(score - mean, item));
      }
      if (statusKey != null) {
        if (!nullOrEmpty(_genres)) {
          _genres?.forEach((genre) {
            final itemName = convertGenre(genre, category);
            if (itemName.notEquals('?')) {
              addToGlobalScoreMap(_distributionMap[Distribution.genre]!,
                  statusKey!, itemName, score,
                  genre: genre);
            }
          });
        }
        if (!nullOrEmpty(studios)) {
          studios?.forEach((studio) {
            final itemName = studioBucketKey(studio);
            if (itemName != null) {
              addToGlobalScoreMap(
                  _distributionMap[Distribution.studio_author]!,
                  statusKey!,
                  itemName,
                  score,
                  studio: studio);
            }
          });
        }
        if (!nullOrEmpty(authors)) {
          authors?.forEach((author) {
            final itemName = author.author?.id?.toString();
            if (itemName != null) {
              addToGlobalScoreMap(
                  _distributionMap[Distribution.studio_author]!,
                  statusKey!,
                  itemName,
                  score,
                  author: author);
            }
          });
        }
        if (mediaType != null) {
          addToGlobalScoreMap(_distributionMap[Distribution.mediaType]!,
              statusKey, mediaType, score,
              mediaType: mediaType);
        }
        if (source != null) {
          addToGlobalScoreMap(_distributionMap[Distribution.source]!,
              statusKey, source, score,
              source: source);
        }
        if (score > 0) {
          _statusScoreDistributionMap[score] ??= getInnerMap();
          _statusScoreDistributionMap[score]![statusKey] ??= 0;
          _statusScoreDistributionMap[score]![statusKey] =
              _statusScoreDistributionMap[score]![statusKey]! + 1;
        }
      }
    }

    for (var i = 1; i <= 10; i++) {
      _statusScoreDistributionMap.putIfAbsent(i, () => getInnerMap());
    }
    statusScoreDistributionMap.addEntries(
        _statusScoreDistributionMap.entries.sorted((a, b) => b.key - a.key));

    _distributionMap.forEach((key, value) {
      Map<String, Map<String, ScoreItem>> _value = {};
      _value.addEntries(
        value.entries.map(
          (f) => MapEntry(
            f.key,
            Map.fromEntries(f.value.entries.map(_calculateMeanScore)),
          ),
        ),
      );
      distributionMap[key] = value;
    });
  }

  static void addToGlobalScoreMap(
    Map<String, Map<String, ScoreItem>> map,
    String statusKey,
    String itemName,
    int scoreKey, {
    MalGenre? genre,
    AnimeStudio? studio,
    MangaAuthors? author,
    String? mediaType,
    String? source,
  }) {
    final _scoreMap = map[statusKey] ?? {};
    var _scoreItem = _scoreMap[itemName];
    if (_scoreItem == null) {
      _scoreItem = ScoreItem(1, scoreKey, 0.0,
          genre: genre,
          status: statusKey,
          author: author,
          studio: studio,
          mediaType: mediaType,
          source: source);
      _scoreItem.scored = scoreKey > 0 ? 1 : 0;
    } else {
      _scoreItem.count++;
      _scoreItem.sum += scoreKey;
      if (scoreKey > 0) _scoreItem.scored++;
    }
    _scoreMap[itemName] = _scoreItem;
    map[statusKey] = _scoreMap;
  }

  MapEntry<String, ScoreItem> _calculateMeanScore(
    MapEntry<String, ScoreItem> e,
  ) {
    final _scoreItem = e.value;
    final mean =
        _scoreItem.scored > 0 ? _scoreItem.sum / _scoreItem.scored : 0.0;
    _scoreItem.mean = (mean.isNaN || mean.isInfinite) ? 0.0 : mean;
    return e;
  }
}
