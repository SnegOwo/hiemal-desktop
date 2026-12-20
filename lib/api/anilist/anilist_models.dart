import 'package:hiemal_commons/hiemal_commons.dart';

/// Default when the viewer's score format is unknown.
const String anilistDefaultScoreFormat = 'POINT_10';

Map<String, dynamic> _asMap(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

DateTime? _tryDate(String? value) =>
    value == null ? null : DateTime.tryParse(value);

// ---------------------------------------------------------------------------
// List status / score conversion
// ---------------------------------------------------------------------------

/// MAL list status -> AniList [MediaListStatus].
///
/// MAL models a rewatch as `status: watching` + `is_rewatching: true`; AniList
/// has a dedicated REPEATING status. When a caller changes only the rewatch
/// flag we need the current status to decide (see AniListUser), so pass it in.
String? malListStatusToAniListStatus(
  String? status, {
  String category = 'anime',
  bool? isRewatching,
}) {
  final isManga = category == 'manga';
  final mightRepeat = status == null ||
      status.toLowerCase() == (isManga ? 'reading' : 'watching');
  if (status == null) {
    if (isRewatching == true) return 'REPEATING';
    if (isRewatching == false) return null;
    return null;
  }
  switch (status.toLowerCase()) {
    case 'watching':
    case 'reading':
      return mightRepeat && isRewatching == true ? 'REPEATING' : 'CURRENT';
    case 'completed':
      return 'COMPLETED';
    case 'on_hold':
      return 'PAUSED';
    case 'dropped':
      return 'DROPPED';
    case 'plan_to_watch':
    case 'plan_to_read':
      return 'PLANNING';
  }
  return null;
}

/// AniList [MediaListStatus] -> MAL list status.
String? anilistStatusToMalStatus(String? status, String category) {
  final isManga = category == 'manga';
  switch (status) {
    case 'CURRENT':
      return isManga ? 'reading' : 'watching';
    case 'REPEATING':
      return isManga ? 'reading' : 'watching';
    case 'PLANNING':
      return isManga ? 'plan_to_read' : 'plan_to_watch';
    case 'COMPLETED':
      return 'completed';
    case 'DROPPED':
      return 'dropped';
    case 'PAUSED':
      return 'on_hold';
  }
  return null;
}

/// MAL scores are integers 0-10; AniList stores a float in the user's own
/// score format (POINT_100 / POINT_10_DECIMAL / POINT_10 / POINT_5).
num? malScoreToAniList(int? score, String? scoreFormat) {
  if (score == null) return null;
  switch (scoreFormat ?? anilistDefaultScoreFormat) {
    case 'POINT_100':
      return score * 10;
    case 'POINT_10_DECIMAL':
      return score.toDouble();
    case 'POINT_5':
      return (score / 2).round();
    case 'POINT_10':
    default:
      return score;
  }
}

int? anilistScoreToMal(num? score, String? scoreFormat) {
  if (score == null) return null;
  switch (scoreFormat ?? anilistDefaultScoreFormat) {
    case 'POINT_100':
      return (score / 10).round();
    case 'POINT_5':
      return (score * 2).round();
    case 'POINT_10_DECIMAL':
    case 'POINT_10':
    default:
      return score.round();
  }
}

// ---------------------------------------------------------------------------
// Fuzzy dates
// ---------------------------------------------------------------------------

/// AniList FuzzyDate -> a value MAL's `DateTime.tryParse` accepts.
String? fuzzyDateToMalString(Map<String, dynamic>? date) {
  if (date == null) return null;
  final year = _asInt(date['year']);
  if (year == null) return null;
  final y = year.toString().padLeft(4, '0');
  final month = _asInt(date['month']);
  if (month == null) return y;
  final m = month.toString().padLeft(2, '0');
  final day = _asInt(date['day']);
  if (day == null) return '$y-$m';
  return '$y-$m-${day.toString().padLeft(2, '0')}';
}

/// MAL date string (`yyyy-MM-dd`) -> AniList FuzzyDateInput, or null when the
/// string does not parse (an unparseable date is left untouched, not guessed).
Map<String, dynamic>? malDateStringToFuzzyDate(String? date) {
  if (date == null || date.trim().isEmpty) return null;
  final parsed = DateTime.tryParse(date.trim());
  if (parsed == null) return null;
  return {'year': parsed.year, 'month': parsed.month, 'day': parsed.day};
}

// ---------------------------------------------------------------------------
// Content mapping (AniList media -> MAL-shaped node JSON)
// ---------------------------------------------------------------------------

String? anilistFormatToMalMediaType(Object? format) {
  switch (format) {
    case 'TV':
    case 'TV_SHORT':
      return 'tv';
    case 'MOVIE':
      return 'movie';
    case 'SPECIAL':
      return 'special';
    case 'OVA':
      return 'ova';
    case 'ONA':
      return 'ona';
    case 'MUSIC':
      return 'music';
    case 'MANGA':
      return 'manga';
    case 'NOVEL':
      return 'novel';
    case 'ONE_SHOT':
      return 'one_shot';
    default:
      return null;
  }
}

String? anilistMediaStatusToMal(Object? status, bool isAnime) {
  switch (status) {
    case 'FINISHED':
      return isAnime ? 'finished_airing' : 'finished';
    case 'RELEASING':
      return isAnime ? 'currently_airing' : 'currently_publishing';
    case 'NOT_YET_RELEASED':
      return isAnime ? 'not_yet_aired' : 'not_yet_published';
    case 'HIATUS':
      return isAnime ? 'currently_airing' : 'currently_publishing';
    case 'CANCELLED':
      return isAnime ? 'finished_airing' : 'finished';
    default:
      return null;
  }
}

/// AniList source enum -> the lowercase source token MAL's API uses.
String? anilistSourceToMalSource(String? source) {
  if (source == null || source.isEmpty) return null;
  return switch (source.toUpperCase()) {
    'ORIGINAL' => 'original',
    'MANGA' => 'manga',
    'LIGHT_NOVEL' => 'light_novel',
    'VISUAL_NOVEL' => 'visual_novel',
    'VIDEO_GAME' || 'GAME' => 'game',
    'OTHER' => 'other',
    'NOVEL' => 'novel',
    'DOUJINSHI' => 'doujinshi',
    'ANIME' => 'anime',
    'WEB_NOVEL' => 'web_novel',
    'LIVE_ACTION' => 'live_action',
    'MULTIMEDIA' => 'multimedia',
    '4_KOMA_MANGA' => '4_koma_manga',
    'MANHWA' => 'manhwa',
    'MANHUA' => 'manhua',
    'COMIC' => 'comic',
    'BRANCHING' => 'branching',
    _ => source.toLowerCase(),
  };
}

/// Build the MAL API-shaped node JSON the existing `AnimeDetailed` /
/// `MangaDetailed` parsers already understand. The app's detail pages still
/// fetch full MAL/Tenrai content by MAL id; this is the list-card shape.
Map<String, dynamic> anilistMediaToMalNodeJson(
    Map<String, dynamic> media, String category) {
  final isAnime = category != 'manga';
  final title = _asMap(media['title']);
  String? titleOf(String key) =>
      title[key] is String && (title[key] as String).isNotEmpty
          ? title[key] as String
          : null;
  final cover = _asMap(media['coverImage']);
  String coverUrl(List<String> keys) {
    for (final key in keys) {
      final value = cover[key];
      if (value is String && value.isNotEmpty) return value;
    }
    return '';
  }

  // Desktop posters are drawn large; AniList's 'large' is only 230px wide.
  final large = coverUrl(const ['extraLarge', 'large', 'medium']);
  final medium = coverUrl(const ['medium', 'large', 'extraLarge']);

  final rawGenres = media['genres'];
  final genres = <Map<String, dynamic>>[
    if (rawGenres is List)
      for (final genre in rawGenres) {'id': -1, 'name': '$genre'},
  ];

  final meanScore = media['meanScore'];
  final sourceContainer = media['source'];
  final source = sourceContainer is String && sourceContainer.isNotEmpty
      ? anilistSourceToMalSource(sourceContainer)
      : null;
  final studios = <Map<String, dynamic>>[];
  final studiosContainer = media['studios'];
  final studioNodes = studiosContainer is Map ? studiosContainer['nodes'] : null;
  if (studioNodes is List) {
    for (final studio in studioNodes) {
      if (studio is! Map) continue;
      final id = studio['id'];
      final name = studio['name'];
      if (studio['isAnimationStudio'] == false) continue;
      if (name is String && name.isNotEmpty) {
        studios.add({'id': id is num ? id.toInt() : null, 'name': name});
      }
    }
  }
  final authors = <Map<String, dynamic>>[];
  final staffContainer = media['staff'];
  final staffNodes =
      staffContainer is Map ? staffContainer['nodes'] : null;
  if (staffNodes is List) {
    for (final staff in staffNodes) {
      if (staff is! Map) continue;
      final name = _asMap(staff['name']);
      final full = name['full'] is String ? name['full'] as String : '';
      final first = name['first'] is String ? name['first'] as String : '';
      final last = name['last'] is String ? name['last'] as String : '';
      final display = full.isNotEmpty
          ? full
          : [first, last].where((part) => part.isNotEmpty).join(' ');
      if (display.isEmpty) continue;
      authors.add({
        'role': 'Story',
        'node': {
          'id': staff['id'],
          'first_name': display,
          'last_name': '',
        },
      });
    }
  }
  final node = <String, dynamic>{
    // The two sites count on their own: a bare AniList id would be somebody
    // else's id on MyAnimeList. Below zero it can't be mistaken for one.
    'id': media['idMal'] ??
        (media['id'] is num ? -(media['id'] as num).toInt() : null),
    'title': titleOf('romaji') ??
        titleOf('english') ??
        titleOf('userPreferred') ??
        titleOf('native') ??
        '',
    'main_picture': {'large': large, 'medium': medium},
    'alternative_titles': {
      'synonyms': <String>[],
      'en': titleOf('english') ?? '',
      'ja': titleOf('native') ?? '',
    },
    'start_date': fuzzyDateToMalString(_asMap(media['startDate'])),
    'end_date': fuzzyDateToMalString(_asMap(media['endDate'])),
    'mean': meanScore is num && meanScore > 0 ? meanScore / 10 : null,
    'source': source,
    'studios': studios,
    'authors': authors,
    'num_list_users': media['popularity'],
    'nsfw': media['isAdult'] == true ? 'gray' : 'white',
    'media_type': anilistFormatToMalMediaType(media['format']),
    'status': anilistMediaStatusToMal(media['status'], isAnime),
    'genres': genres,
    'url': media['siteUrl'],
  };

  if (isAnime) {
    node['num_episodes'] = media['episodes'];
    final duration = media['duration'];
    node['average_episode_duration'] =
        duration is num ? duration * 60 : null;
  } else {
    node['num_chapters'] = media['chapters'];
    node['num_volumes'] = media['volumes'];
  }
  return node;
}

// ---------------------------------------------------------------------------
// List entry -> MAL status / BaseNode
// ---------------------------------------------------------------------------

/// AniList list entry -> MAL list status object (typed by [category]).
MyListStatus anilistEntryToListStatus(
  Map<String, dynamic> entry,
  String category,
  String? scoreFormat,
) {
  final entryStatus = entry['status'] is String ? entry['status'] as String : null;
  final malStatus = anilistStatusToMalStatus(entryStatus, category);
  final score = anilistScoreToMal(
      entry['score'] is num ? entry['score'] as num : null, scoreFormat);
  final progress = _asInt(entry['progress']);
  final repeat = _asInt(entry['repeat']);
  final notes = entry['notes'] is String ? entry['notes'] as String : null;
  final updatedAt = _asInt(entry['updatedAt']);
  final updated = updatedAt == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(updatedAt * 1000, isUtc: true)
          .toLocal();
  final startDate =
      _tryDate(fuzzyDateToMalString(_asMap(entry['startedAt'])));
  final finishDate =
      _tryDate(fuzzyDateToMalString(_asMap(entry['completedAt'])));
  final repeating = entryStatus == 'REPEATING';

  if (category == 'manga') {
    return MyMangaListStatus(
      status: malStatus,
      score: score,
      numChaptersRead: progress,
      numVolumesRead: _asInt(entry['progressVolumes']),
      isRereading: repeating,
      numTimesReread: repeat,
      tags: const [],
      comments: notes,
      updatedAt: updated,
      startDate: startDate,
      finishDate: finishDate,
    );
  }
  return MyAnimeListStatus(
    status: malStatus,
    score: score,
    numEpisodesWatched: progress,
    isRewatching: repeating,
    numTimesRewatched: repeat,
    tags: const [],
    comments: notes,
    updatedAt: updated,
    startDate: startDate,
    finishDate: finishDate,
  );
}

/// AniList list entry -> the app's existing [BaseNode] so every list widget
/// keeps working unchanged.
BaseNode anilistEntryToBaseNode(
  Map<String, dynamic> entry,
  String category,
  String? scoreFormat,
) {
  final media = _asMap(entry['media']);
  final nodeJson = anilistMediaToMalNodeJson(media, category);
  final status = anilistEntryToListStatus(entry, category, scoreFormat);
  final Node node;
  if (category == 'manga') {
    final detailed = MangaDetailed.fromJson(nodeJson);
    detailed.myListStatus = status as MyMangaListStatus;
    node = detailed;
  } else {
    final detailed = AnimeDetailed.fromJson(nodeJson);
    detailed.myListStatus = status as MyAnimeListStatus;
    node = detailed;
  }
  return BaseNode(content: node, myListStatus: status);
}

/// A bare media item (discovery/trending results, not a list entry).
BaseNode anilistMediaToBaseNode(
  Map<String, dynamic> media,
  String category, {
  String? scoreFormat,
}) {
  return anilistEntryToBaseNode(
    {
      'status': null,
      'media': media,
    },
    category,
    scoreFormat,
  );
}

int? _malScoreOf(MyListStatus? status) {
  if (status is MyAnimeListStatus) return status.score;
  if (status is MyMangaListStatus) return status.score;
  return null;
}

DateTime? _malUpdatedAtOf(MyListStatus? status) {
  if (status is MyAnimeListStatus) return status.updatedAt;
  if (status is MyMangaListStatus) return status.updatedAt;
  return null;
}

int _compareDesc(int? a, int? b) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  return b.compareTo(a);
}

/// MAL's list sort names, applied client-side because AniList's list
/// collection is fetched whole. The UI reverses for non-default order, so
/// sort in each sort type's MAL default order here.
List<BaseNode> sortListNodes(List<BaseNode> nodes, String? sortType) {
  if (sortType == null || sortType.isEmpty) return nodes;
  final list = [...nodes];
  switch (sortType) {
    case 'list_score':
      list.sort((a, b) => _compareDesc(
          _malScoreOf(a.myListStatus), _malScoreOf(b.myListStatus)));
      break;
    case 'list_updated_at':
      int updatedMs(BaseNode node) =>
          _malUpdatedAtOf(node.myListStatus)?.millisecondsSinceEpoch ?? -1;
      list.sort((a, b) => _compareDesc(updatedMs(a), updatedMs(b)));
      break;
    case 'anime_title':
    case 'manga_title':
      list.sort((a, b) => (a.content?.title ?? '')
          .toLowerCase()
          .compareTo((b.content?.title ?? '').toLowerCase()));
      break;
    case 'anime_start_date':
    case 'manga_start_date':
      int? startMs(BaseNode node) {
        final content = node.content;
        final date = content is AnimeDetailed
            ? content.startDate
            : content is MangaDetailed
                ? content.startDate
                : null;
        return date?.millisecondsSinceEpoch;
      }

      list.sort((a, b) => _compareDesc(startMs(a), startMs(b)));
      break;
  }
  return list;
}

// ---------------------------------------------------------------------------
// User profile / statistics mapping
// ---------------------------------------------------------------------------

Map<String, int> _statusCounts(Object? statuses) {
  final counts = <String, int>{};
  if (statuses is List) {
    for (final item in statuses) {
      if (item is Map) {
        final status = item['status'];
        final count = _asInt(item['count']) ?? 0;
        if (status is String) counts[status] = (counts[status] ?? 0) + count;
      }
    }
  }
  return counts;
}

double? _meanScoreOf(Map<String, dynamic> stats) {
  final count = _asInt(stats['count']) ?? 0;
  final mean = stats['meanScore'];
  if (count <= 0 || mean is! num || mean <= 0) return null;
  // AniList means are 0-100, MAL means are 0-10.
  return mean / 10;
}

UserAnimeStatistics _animeStatistics(Map<String, dynamic> stats) {
  final counts = _statusCounts(stats['statuses']);
  final episodes = _asInt(stats['episodesWatched']);
  final minutes = _asInt(stats['minutesWatched']);
  return UserAnimeStatistics(
    numItemsWatching: (counts['CURRENT'] ?? 0).toDouble() +
        (counts['REPEATING'] ?? 0).toDouble(),
    numItemsCompleted: (counts['COMPLETED'] ?? 0).toDouble(),
    numItemsOnHold: (counts['PAUSED'] ?? 0).toDouble(),
    numItemsDropped: (counts['DROPPED'] ?? 0).toDouble(),
    numItemsPlanToWatch: (counts['PLANNING'] ?? 0).toDouble(),
    numItems: _asInt(stats['count'])?.toDouble(),
    numDaysWatched: minutes == null ? null : minutes / 1440,
    numEpisodes: episodes?.toDouble(),
    meanScore: _meanScoreOf(stats),
  );
}

double? _scoreOnTen(num? raw, String? scoreFormat) {
  if (raw == null) return null;
  switch (scoreFormat ?? anilistDefaultScoreFormat) {
    case 'POINT_100':
      return raw / 10;
    case 'POINT_5':
      return raw * 2;
    case 'POINT_10_DECIMAL':
    case 'POINT_10':
    default:
      return raw.toDouble();
  }
}

Map<String, int> _entryStatusCounts(List<Map<String, dynamic>> entries) {
  final counts = <String, int>{};
  for (final entry in entries) {
    final status = entry['status'];
    if (status is! String) continue;
    counts[status] = (counts[status] ?? 0) + 1;
  }
  return counts;
}

double? _meanEntryScore(
    List<Map<String, dynamic>> entries, String? scoreFormat) {
  var sum = 0.0;
  var scored = 0;
  for (final entry in entries) {
    final score =
        _scoreOnTen(entry['score'] is num ? entry['score'] as num : null, scoreFormat);
    if (score != null && score > 0) {
      sum += score;
      scored++;
    }
  }
  return scored == 0 ? null : sum / scored;
}

/// Whether API anime statistics need to be derived from list entries.
///
/// AniList can return a non-zero total count together with an empty
/// `statuses` list (or status totals that do not add up). The per-status
/// numbers drive the list header tabs, so treat those statistics as
/// incomplete and derive them from the list instead.
bool anilistAnimeStatsIncomplete(UserAnimeStatistics? stats) {
  if (stats == null) return true;
  final items = stats.numItems ?? 0;
  final statusTotal = (stats.numItemsWatching ?? 0) +
      (stats.numItemsCompleted ?? 0) +
      (stats.numItemsOnHold ?? 0) +
      (stats.numItemsDropped ?? 0) +
      (stats.numItemsPlanToWatch ?? 0);
  return items <= 0 || statusTotal <= 0 || statusTotal != items;
}

/// Manga counterpart of [anilistAnimeStatsIncomplete].
bool anilistMangaStatsIncomplete(UserMangaStatistics? stats) {
  if (stats == null) return true;
  final items = stats.numItems ?? 0;
  final statusTotal = (stats.numItemsReading ?? 0) +
      (stats.numItemsCompleted ?? 0) +
      (stats.numItemsOnHold ?? 0) +
      (stats.numItemsDropped ?? 0) +
      (stats.numItemsPlanToRead ?? 0);
  return items <= 0 || statusTotal <= 0 || statusTotal != items;
}

/// Derive MAL-shaped anime statistics from mapped AniList list entries.
///
/// AniList's `User.statistics` can lag behind a freshly edited list (or come
/// back as all zeroes for a new account), which left the profile hero cards
/// blank while the list-derived charts had data. This is the fallback used
/// when the API statistics are empty.
UserAnimeStatistics anilistAnimeStatisticsFromEntries(
    List<Map<String, dynamic>> entries, String? scoreFormat) {
  final counts = _entryStatusCounts(entries);
  var episodes = 0;
  var minutes = 0;
  var repeats = 0;
  for (final entry in entries) {
    final progress = _asInt(entry['progress']) ?? 0;
    episodes += progress;
    final media = _asMap(entry['media']);
    final duration = _asInt(media['duration']);
    if (duration != null && duration > 0) minutes += progress * duration;
    repeats += _asInt(entry['repeat']) ?? 0;
  }
  return UserAnimeStatistics(
    numItemsWatching: ((counts['CURRENT'] ?? 0) + (counts['REPEATING'] ?? 0))
        .toDouble(),
    numItemsCompleted: (counts['COMPLETED'] ?? 0).toDouble(),
    numItemsOnHold: (counts['PAUSED'] ?? 0).toDouble(),
    numItemsDropped: (counts['DROPPED'] ?? 0).toDouble(),
    numItemsPlanToWatch: (counts['PLANNING'] ?? 0).toDouble(),
    numItems: entries.length.toDouble(),
    numDaysWatched: minutes / 1440,
    numEpisodes: episodes.toDouble(),
    numTimesRewatched: repeats.toDouble(),
    meanScore: _meanEntryScore(entries, scoreFormat),
  );
}

/// Manga counterpart of [anilistAnimeStatisticsFromEntries].
UserMangaStatistics anilistMangaStatisticsFromEntries(
    List<Map<String, dynamic>> entries, String? scoreFormat) {
  final counts = _entryStatusCounts(entries);
  var chapters = 0;
  var volumes = 0;
  var rereads = 0;
  for (final entry in entries) {
    chapters += _asInt(entry['progress']) ?? 0;
    volumes += _asInt(entry['progressVolumes']) ?? 0;
    rereads += _asInt(entry['repeat']) ?? 0;
  }
  return UserMangaStatistics(
    numItemsReading: ((counts['CURRENT'] ?? 0) + (counts['REPEATING'] ?? 0))
        .toDouble(),
    numItemsCompleted: (counts['COMPLETED'] ?? 0).toDouble(),
    numItemsOnHold: (counts['PAUSED'] ?? 0).toDouble(),
    numItemsDropped: (counts['DROPPED'] ?? 0).toDouble(),
    numItemsPlanToRead: (counts['PLANNING'] ?? 0).toDouble(),
    numItems: entries.length.toDouble(),
    numChapters: chapters.toDouble(),
    numVolumes: volumes.toDouble(),
    numTimesReread: rereads.toDouble(),
    meanScore: _meanEntryScore(entries, scoreFormat),
  );
}

UserMangaStatistics _mangaStatistics(Map<String, dynamic> stats) {
  final counts = _statusCounts(stats['statuses']);
  return UserMangaStatistics(
    numItemsReading: (counts['CURRENT'] ?? 0).toDouble() +
        (counts['REPEATING'] ?? 0).toDouble(),
    numItemsCompleted: (counts['COMPLETED'] ?? 0).toDouble(),
    numItemsOnHold: (counts['PAUSED'] ?? 0).toDouble(),
    numItemsDropped: (counts['DROPPED'] ?? 0).toDouble(),
    numItemsPlanToRead: (counts['PLANNING'] ?? 0).toDouble(),
    numItems: _asInt(stats['count'])?.toDouble(),
    numChapters: _asInt(stats['chaptersRead'])?.toDouble(),
    numVolumes: _asInt(stats['volumesRead'])?.toDouble(),
    meanScore: _meanScoreOf(stats),
  );
}

/// AniList user -> the app's existing [UserProf].
UserProf anilistUserToUserProf(Map<String, dynamic> user) {
  final stats = _asMap(user['statistics']);
  final avatar = _asMap(user['avatar']);
  final picture = avatar['large'] ?? avatar['medium'];
  final createdAt = user['createdAt'];
  final joinedAt = createdAt is num
      ? DateTime.fromMillisecondsSinceEpoch(createdAt.toInt() * 1000, isUtc: true)
          .toIso8601String()
      : null;
  return UserProf(
    id: _asInt(user['id']),
    name: user['name'] is String ? user['name'] as String : null,
    picture: picture is String ? picture : null,
    joinedAt: joinedAt,
    isSupporter: false,
    animeStatistics: _animeStatistics(_asMap(stats['anime'])),
    mangaStatistics: _mangaStatistics(_asMap(stats['manga'])),
  );
}

/// Score format of a user map (Viewer / User query result).
String scoreFormatOf(Map<String, dynamic> user) {
  final options = _asMap(user['mediaListOptions']);
  final format = options['scoreFormat'];
  return format is String && format.isNotEmpty
      ? format
      : anilistDefaultScoreFormat;
}
