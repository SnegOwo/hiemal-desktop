import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hiemal/api/anilist/anilist_client.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart' show TitleLang;
import 'package:hiemal/util/upcoming_releases.dart';
import 'package:hiemal_commons/hiemal_commons.dart';

/// One episode going on air.
class Airing {
  const Airing({
    required this.id,
    required this.title,
    required this.at,
    this.episode,
    this.from,
    this.total,
    this.picture,
    this.banner,
    this.score,
    this.popularity = 0,
  });

  /// MAL id, or the AniList id made negative for a title only AniList has:
  /// the rest of the app reads ids the same way.
  final int id;
  final String title;
  final DateTime at;
  final int? episode;

  /// First episode, when several came out at once. [episode] is the last.
  final int? from;
  final int? total;
  final String? picture;
  final String? banner;
  final double? score;
  final int popularity;

  bool get isPremiere => episode == 1 && total != 1;
  bool get isFinale =>
      episode != null && total != null && total! > 1 && episode == total;

  /// "Premiere", "Finale", "Ep 7", or nothing when the number is unknown.
  String get episodeLabel => from != null
      ? 'Ep $from\u2013$episode'
      : isPremiere
          ? 'Premiere'
          : isFinale
              ? 'Finale'
              : episode == null
                  ? ''
                  : 'Ep $episode';

  Node get node => Node(
        id: id,
        title: title,
        nodeCategory: 'anime',
        mainPicture: Picture(large: picture, medium: picture),
      );

  static Airing? fromAniList(dynamic json, {TitleLang? language}) {
    if (json is! Map) return null;
    final media = json['media'];
    final at = json['airingAt'];
    if (media is! Map || media['id'] is! int || at is! int) return null;
    final titles = media['title'];
    String? name(String key) {
      final value = titles is Map ? titles[key] : null;
      return value is String && value.isNotEmpty ? value : null;
    }

    final cover = media['coverImage'];
    final title = switch (language) {
          TitleLang.en => name('english'),
          TitleLang.ja => name('native'),
          _ => null,
        } ??
        name('romaji') ??
        name('english') ??
        name('native');
    if (title == null) return null;
    return Airing(
      id: media['idMal'] as int? ?? -(media['id'] as int),
      title: title,
      at: DateTime.fromMillisecondsSinceEpoch(at * 1000),
      episode: json['episode'] as int?,
      total: media['episodes'] as int?,
      picture: cover is Map ? cover['extraLarge'] as String? : null,
      banner: media['bannerImage'] as String?,
      score: (media['averageScore'] as num?)?.toDouble(),
      popularity: media['popularity'] as int? ?? 0,
    );
  }

  /// Episodes of one show released in the same minute, as one.
  static List<Airing> batched(List<Airing> list) {
    final out = <(int, DateTime), Airing>{};
    for (final e in list) {
      final had = out[(e.id, e.at)];
      final a = had?.episode, b = e.episode;
      out[(e.id, e.at)] = had == null || a == null || b == null || a == b
          ? had ?? e
          : Airing(
              id: e.id,
              title: e.title,
              at: e.at,
              from: math.min(had.from ?? a, b),
              episode: math.max(a, b),
              total: e.total,
              picture: e.picture,
              banner: e.banner,
              score: e.score,
              popularity: e.popularity,
            );
    }
    return out.values.toList();
  }

  static Airing fromRelease(UpcomingRelease release) => Airing(
        id: release.node.id!,
        title: release.node.title ?? '',
        at: release.airTime,
        episode: release.episode,
        total: release.node.numEpisodes,
        picture: release.node.mainPicture?.large,
      );
}

/// Midnight [days] after [day]. Calendar arithmetic, not +24h: a clock change
/// must not skip or repeat a day.
DateTime dayAfter(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

/// Everything that airs, from AniList's public schedule. No account needed.
class AiringSchedule {
  AiringSchedule._();

  static const _query = r'''
query ($page: Int, $from: Int, $to: Int) {
  Page(page: $page, perPage: 50) {
    pageInfo { hasNextPage }
    airingSchedules(airingAt_greater: $from, airingAt_lesser: $to, sort: TIME) {
      airingAt
      episode
      media {
        id idMal episodes isAdult bannerImage averageScore popularity
        title { romaji english native }
        coverImage { extraLarge }
      }
    }
  }
}''';

  /// A busy week is about 200 episodes. The cap only stops a runaway answer.
  static const int _maxPages = 10;
  static const Duration _keep = Duration(minutes: 20);
  static final Map<DateTime, ({DateTime read, List<Airing> list})> _weeks = {};

  static const _nextQuery = r'''
query ($page: Int, $mal: [Int], $own: [Int]) {
  Page(page: $page, perPage: 50) {
    pageInfo { hasNextPage }
    media(type: ANIME, idMal_in: $mal, id_in: $own) {
      id idMal episodes isAdult bannerImage averageScore popularity
      title { romaji english native }
      coverImage { extraLarge }
      nextAiringEpisode { airingAt episode }
    }
  }
}''';

  static ({DateTime read, String of, List<Airing> list})? _next;

  /// The next episode of each of [ids] that has one, soonest first, however
  /// far ahead it is.
  static Future<List<Airing>> nextOf(Set<int> ids, {bool fresh = false}) async {
    final sorted = ids.toList()..sort();
    final key = sorted.join(',');
    final kept = _next;
    if (!fresh &&
        kept != null &&
        kept.of == key &&
        DateTime.now().difference(kept.read) < _keep) {
      return kept.list;
    }
    final found = <Airing>[];
    Future<void> ask(String name, List<int> ids) async {
      for (var i = 0; i < ids.length; i += 50) {
        final data = await AniListClient.query(_nextQuery, {
          'page': 1,
          name: ids.sublist(i, i + 50 > ids.length ? ids.length : i + 50),
        });
        final page = data['Page'];
        final media = page is Map ? page['media'] : null;
        if (media is! List) continue;
        found.addAll(parse([
          for (final show in media)
            if (show is Map && show['nextAiringEpisode'] is Map)
              {...show['nextAiringEpisode'] as Map, 'media': show},
        ], adult: true, language: user.pref.preferredAnimeTitle));
      }
    }

    await ask('mal', sorted.where((id) => id > 0).toList());
    await ask('own', [
      for (final id in sorted)
        if (id < 0) -id
    ]);
    found.sort((a, b) => a.at.compareTo(b.at));
    _next = (read: DateTime.now(), of: key, list: found);
    return found;
  }

  /// The seven days from [start], in order.
  static Future<List<Airing>> week(DateTime start, {bool fresh = false}) async {
    final kept = _weeks[start];
    if (!fresh &&
        kept != null &&
        DateTime.now().difference(kept.read) < _keep) {
      return kept.list;
    }
    final found = <Airing>[];
    for (var page = 1; page <= _maxPages; page++) {
      final data = await AniListClient.query(_query, {
        'page': page,
        'from': start.millisecondsSinceEpoch ~/ 1000 - 1,
        'to': dayAfter(start, 7).millisecondsSinceEpoch ~/ 1000,
      });
      final body = data['Page'];
      if (body is! Map) break;
      found.addAll(parse(body['airingSchedules'],
          adult: user.pref.nsfw, language: user.pref.preferredAnimeTitle));
      final info = body['pageInfo'];
      if (info is! Map || info['hasNextPage'] != true) break;
    }
    final list = Airing.batched(found);
    _weeks[start] = (read: DateTime.now(), list: list);
    return list;
  }

  @visibleForTesting
  static List<Airing> parse(dynamic list,
          {bool adult = false, TitleLang? language}) =>
      [
        if (list is List)
          for (final item in list)
            if (adult ||
                !(item is Map &&
                    item['media'] is Map &&
                    item['media']['isAdult'] == true))
              if (Airing.fromAniList(item, language: language)
                  case final airing?)
                airing,
      ];
}
