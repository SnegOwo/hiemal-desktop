import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/anilist/anilist_client.dart';
import 'package:hiemal/api/anilist/anilist_models.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal_commons/hiemal_commons.dart';

class _AniListAccount {
  final int id;
  final String name;
  final String scoreFormat;
  _AniListAccount(
      {required this.id, required this.name, required this.scoreFormat});
}

class _ListCacheEntry {
  final DateTime at;
  final List<Map<String, dynamic>> entries;
  _ListCacheEntry(this.at, this.entries);
}

class _ListFlight {
  final int generation;
  final Future<List<Map<String, dynamic>>> future;
  _ListFlight(this.generation, this.future);
}

class _ProfileFlight {
  final int generation;
  final Future<UserProf> future;
  _ProfileFlight(this.generation, this.future);
}

class _StatusCacheEntry {
  final DateTime at;
  final Map<String, dynamic>? entry;
  _StatusCacheEntry(this.at, this.entry);
}

String? _malStatusOf(MyListStatus? status) {
  if (status is MyAnimeListStatus) return status.status;
  if (status is MyMangaListStatus) return status.status;
  return null;
}

/// AniList account backend, shaped to satisfy the existing `MalUser` API.
///
/// Everything the UI reads (list entries, profile statistics, list statuses)
/// is mapped back into the app's MAL-shaped models here, so the screens keep
/// working unchanged.
class AniListUser {
  static const Duration _listTtl = Duration(seconds: 45);
  static const Duration _profileTtl = Duration(seconds: 30);
  static const Duration _statusTtl = Duration(seconds: 20);

  static Map<String, dynamic>? _viewer;
  static String _sessionToken = '';
  static String _scoreFormat = anilistDefaultScoreFormat;
  static final Map<String, _AniListAccount> _accountCache = {};
  static final Map<String, _ListCacheEntry> _listCache = {};
  static final Map<String, _ListFlight> _listFlights = {};
  static final Map<String, _StatusCacheEntry> _statusCache = {};
  static final Map<String, int> _mediaIdCache = {};
  static int _listGeneration = 0;
  static int _profileGeneration = 0;
  static UserProf? _selfProfileCache;
  static DateTime? _selfProfileAt;
  static _ProfileFlight? _selfProfileFlight;

  static bool get isActive =>
      user.provider == AccountProvider.anilist &&
      user.isAniListConnected;

  /// Drops per-session caches (called on sign-in/sign-out).
  static void reset() {
    _viewer = null;
    _sessionToken = '';
    _scoreFormat = anilistDefaultScoreFormat;
    _accountCache.clear();
    _listCache.clear();
    _listFlights.clear();
    _listGeneration++;
    _clearSelfProfileCache();
    _statusCache.clear();
    _mediaIdCache.clear();
  }

  static void _syncSession() {
    final token = user.anilistAuthResponse?.accessToken ?? '';
    if (token != _sessionToken) {
      _viewer = null;
      _scoreFormat = anilistDefaultScoreFormat;
      _accountCache.clear();
      _listCache.clear();
      _listFlights.clear();
      _listGeneration++;
      _clearSelfProfileCache();
      _statusCache.clear();
      _mediaIdCache.clear();
      _sessionToken = token;
    }
  }

  static void _invalidateAccountCaches() {
    _listGeneration++;
    _listCache.clear();
    _statusCache.clear();
    _clearSelfProfileCache();
  }

  static void _clearSelfProfileCache() {
    _profileGeneration++;
    _selfProfileCache = null;
    _selfProfileAt = null;
    _selfProfileFlight = null;
  }

  /// The active account's profile is cached for a few seconds; drop it when
  /// switching profiles so the next root cannot show the old provider.
  static void clearSelfProfileCache() => _clearSelfProfileCache();

  static void _rememberEntries(
    _AniListAccount account,
    String category,
    List<Map<String, dynamic>> entries,
  ) {
    for (final entry in entries) {
      final media = entry['media'];
      if (media is! Map) continue;
      final malId = media['idMal'];
      final mediaId = media['id'];
      if (malId is! num) continue;
      if (mediaId is num) {
        _mediaIdCache['$category:${malId.toInt()}'] = mediaId.toInt();
      }
      _statusCache['${account.id}:$category:${malId.toInt()}'] = _StatusCacheEntry(
        DateTime.now(),
        entry,
      );
    }
  }

  static Future<Map<String, dynamic>> _getViewer() async {
    _syncSession();
    if (_viewer != null) return _viewer!;
    final data = await AniListClient.query(_viewerProfileQuery);
    final viewer = data['Viewer'];
    if (viewer is! Map) throw AniListException('Viewer missing from response');
    final map = Map<String, dynamic>.from(viewer);
    _viewer = map;
    _scoreFormat = scoreFormatOf(map);
    return map;
  }

  /// The YouTube id of an anime's trailer, by its MAL id.
  static Future<String?> trailerOf(int malId) async {
    final data = await AniListClient.query(
      'query (\$id: Int) { Media(idMal: \$id, type: ANIME) { trailer { id site } } }',
      {'id': malId},
    );
    final media = data['Media'];
    final trailer = media is Map ? media['trailer'] : null;
    if (trailer is! Map || trailer['site'] != 'youtube') return null;
    final id = '${trailer['id'] ?? ''}';
    // It ends up in a web page, so nothing but an id gets through.
    return RegExp(r'^[\w-]{6,20}$').hasMatch(id) ? id : null;
  }

  /// The MAL id of an AniList title, or null when MAL doesn't have it.
  static Future<int?> malIdOf(int aniListId, {required String category}) async {
    final data = await AniListClient.query(
      'query (\$id: Int, \$type: MediaType) { Media(id: \$id, type: \$type) { idMal } }',
      {'id': aniListId, 'type': category == 'manga' ? 'MANGA' : 'ANIME'},
    );
    final media = data['Media'];
    return media is Map ? (media['idMal'] as num?)?.toInt() : null;
  }

  /// Raw list entries for the account sync/merge (includes media.idMal).
  static Future<List<Map<String, dynamic>>> fetchEntriesForSync(
      String category,
      {bool forceRefresh = false}) async {
    final account = await _resolveAccount('@me');
    return _fetchList(account, category, forceRefresh: forceRefresh);
  }

  /// Resolve AniList media ids for a batch of MAL ids in a few GraphQL calls.
  ///
  /// A large first merge would otherwise spend one extra request per entry
  /// just looking up its media id, which doubles the rate-limit cost. A
  /// single Page query tolerates missing ids (they are simply omitted);
  /// unresolved ids stay uncached for the single-entry fallback.
  static Future<void> prefetchMediaIdsForSync(
      List<int> malIds, String category) async {
    _syncSession();
    final seen = <int>{};
    final missing = <int>[];
    for (final id in malIds) {
      if (!seen.add(id)) continue;
      if (!_mediaIdCache.containsKey('$category:$id')) missing.add(id);
    }
    if (missing.isEmpty) return;
    final type = category == 'manga' ? 'MANGA' : 'ANIME';
    const chunkSize = 50;
    for (var start = 0; start < missing.length; start += chunkSize) {
      final end = start + chunkSize > missing.length
          ? missing.length
          : start + chunkSize;
      final chunk = missing.sublist(start, end);
      final data = await AniListClient.query(
        'query PrefetchMediaIds(\$ids: [Int], \$type: MediaType) {'
        ' Page(page: 1, perPage: $chunkSize) {'
        ' media(idMal_in: \$ids, type: \$type) { id idMal } } }',
        {'ids': chunk, 'type': type},
      );
      final page = data['Page'];
      final mediaList = page is Map ? page['media'] : null;
      var matched = 0;
      if (mediaList is List) {
        for (final media in mediaList) {
          if (media is! Map) continue;
          final malId = media['idMal'];
          final mediaId = media['id'];
          if (malId is num && mediaId is num) {
            _mediaIdCache['$category:${malId.toInt()}'] =
                mediaId.toInt();
            matched++;
          }
        }
      }
      logHiemal('AniList id prefetch $category: '
          '${chunk.length} requested, $matched matched');
    }
  }

  static Future<String> get viewerScoreFormat async {
    final viewer = await _getViewer();
    return scoreFormatOf(viewer);
  }

  static Future<_AniListAccount> _resolveAccount(String username) async {
    _syncSession();
    final name = username.trim();
    if (name.isEmpty || name == '@me') {
      final viewer = await _getViewer();
      return _AniListAccount(
        id: (viewer['id'] as num).toInt(),
        name: '${viewer['name'] ?? ''}',
        scoreFormat: scoreFormatOf(viewer),
      );
    }
    if (_viewer != null && _viewer!['name'] == name) {
      return _AniListAccount(
        id: (_viewer!['id'] as num).toInt(),
        name: '${_viewer!['name'] ?? name}',
        scoreFormat: scoreFormatOf(_viewer!),
      );
    }
    final cached = _accountCache[name];
    if (cached != null) return cached;
    final data = await AniListClient.query(_userLookupQuery, {'name': name});
    final found = data['User'];
    if (found is! Map) throw StateError('AniList user not found: $name');
    final map = Map<String, dynamic>.from(found);
    final account = _AniListAccount(
      id: (map['id'] as num).toInt(),
      name: '${map['name'] ?? name}',
      scoreFormat: scoreFormatOf(map),
    );
    _accountCache[name] = account;
    return account;
  }

  static int _updatedAtOf(Map<String, dynamic> entry) {
    final updatedAt = entry['updatedAt'];
    return updatedAt is num ? updatedAt.toInt() : 0;
  }

  static Future<List<Map<String, dynamic>>> _fetchList(
    _AniListAccount account,
    String category, {
    bool forceRefresh = false,
  }) async {
    _syncSession();
    final key = '${account.id}:$category';
    final cached = _listCache[key];
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.at) < _listTtl) {
      return cached.entries;
    }
    // List-page rendering and profile statistics ask for the same list at the
    // same time. Coalesce those requests instead of downloading a 300+ entry
    // list twice. The generation check makes sure a request started before
    // an edit is never reused after the cache was invalidated.
    final generation = _listGeneration;
    final existing = _listFlights[key];
    if (existing != null && existing.generation == generation) {
      return existing.future;
    }
    final future = _fetchListRemote(account, category, key, generation);
    final flight = _ListFlight(generation, future);
    _listFlights[key] = flight;
    future.then<void>((_) {
      if (identical(_listFlights[key], flight)) _listFlights.remove(key);
    }, onError: (_, __) {
      if (identical(_listFlights[key], flight)) _listFlights.remove(key);
    });
    return future;
  }

  static Future<List<Map<String, dynamic>>> _fetchListRemote(
      _AniListAccount account, String category, String key, int generation) async {
    final data = await AniListClient.query(_listQueryFor(category), {
      'userId': account.id,
      'type': category == 'manga' ? 'MANGA' : 'ANIME',
    });
    final collection = data['MediaListCollection'];
    final lists = collection is Map ? collection['lists'] : null;
    final seen = <int>{};
    final entries = <Map<String, dynamic>>[];
    if (lists is List) {
      for (final list in lists) {
        if (list is! Map) continue;
        final rawEntries = list['entries'];
        if (rawEntries is! List) continue;
        for (final raw in rawEntries) {
          if (raw is! Map) continue;
          final entry = Map<String, dynamic>.from(raw);
          final id = entry['id'];
          // Custom lists repeat entries that also live in a status list.
          if (id is int && !seen.add(id)) continue;
          entries.add(entry);
        }
      }
    }
    entries.sort((a, b) => _updatedAtOf(b).compareTo(_updatedAtOf(a)));
    if (_listGeneration == generation) {
      _listCache[key] = _ListCacheEntry(DateTime.now(), entries);
      _rememberEntries(account, category, entries);
    }
    return entries;
  }

  static Future<Map<String, dynamic>?> _fetchMediaEntry(
    _AniListAccount account,
    String category,
    int malId, {
    bool force = false,
  }) async {
    _syncSession();
    final key = '${account.id}:$category:$malId';
    final cached = _statusCache[key];
    if (!force &&
        cached != null &&
        DateTime.now().difference(cached.at) < _statusTtl) {
      return cached.entry;
    }
    final data = await AniListClient.query(
        malId < 0 ? _entryByIdQuery : _entryByMalIdQuery, {
      malId < 0 ? 'id' : 'idMal': malId.abs(),
      'type': category == 'manga' ? 'MANGA' : 'ANIME',
    });
    final media = data['Media'];
    final rawEntry = media is Map ? media['mediaListEntry'] : null;
    final entry =
        rawEntry is Map ? Map<String, dynamic>.from(rawEntry) : null;
    if (media is Map) {
      final mediaId = media['id'];
      if (mediaId is num) _mediaIdCache['$category:$malId'] = mediaId.toInt();
    }
    _statusCache[key] = _StatusCacheEntry(DateTime.now(), entry);
    return entry;
  }

  /// A title that is only on AniList, for its page. [id] is below zero.
  static Future<Map<String, dynamic>> detailsOf(int id, String category) async {
    final data = await AniListClient.query(_mediaByIdQuery, {
      'id': id.abs(),
      'type': category == 'manga' ? 'MANGA' : 'ANIME',
    });
    final media = Map<String, dynamic>.from(data['Media'] as Map);
    final text = '${media['description'] ?? ''}'
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return anilistMediaToMalNodeJson(media, category)
      ..['synopsis'] = text.trim();
  }

  /// Current list status for one item, used to merge AniList state into the
  /// MAL content detail pages (`MalApi.getAnimeDetails` / `getMangaDetails`).
  static Future<MyListStatus?> listStatusForMalId(
      int malId, String category) async {
    if (!isActive) return null;
    try {
      final account = await _resolveAccount('@me');
      final entry = await _fetchMediaEntry(account, category, malId);
      if (entry == null) return null;
      return anilistEntryToListStatus(entry, category, account.scoreFormat);
    } catch (e) {
      logHiemal(e);
      return null;
    }
  }

  static Future<SearchResult> getMyContentList({
    int limit = 100,
    int offset = 0,
    String category = 'anime',
    String? status = 'all',
    String? sortType,
    List<String>? fields,
    String username = '@me',
    bool fromCache = false,
  }) async {
    final account = await _resolveAccount(username);
    final entries =
        await _fetchList(account, category, forceRefresh: !fromCache);
    var nodes = [
      for (final entry in entries)
        anilistEntryToBaseNode(entry, category, account.scoreFormat)
    ];
    nodes = sortListNodes(nodes, sortType);
    if (status != null && status.isNotEmpty && status != 'all') {
      nodes = nodes
          .where((node) => _malStatusOf(node.myListStatus) == status)
          .toList();
    }
    final safeOffset = offset < 0 ? 0 : offset;
    final safeLimit = limit < 0 ? 0 : limit;
    return SearchResult(data: nodes.skip(safeOffset).take(safeLimit).toList());
  }

  static Future<SearchResult> getAllUserList(
    String username,
    String category, {
    String? status,
    String? sortType,
    bool fromCache = true,
    String? fields,
  }) async {
    try {
      final account = await _resolveAccount(username);
      final entries =
          await _fetchList(account, category, forceRefresh: !fromCache);
      var nodes = [
        for (final entry in entries)
          anilistEntryToBaseNode(entry, category, account.scoreFormat)
      ];
      nodes = sortListNodes(nodes, sortType);
      if (status != null && status.isNotEmpty && status != 'all') {
        nodes = nodes
            .where((node) => _malStatusOf(node.myListStatus) == status)
            .toList();
      }
      return SearchResult(data: nodes);
    } catch (e) {
      logHiemal(e);
      return SearchResult();
    }
  }

  static Future<UserProf> getUserInfo({
    List<String>? fields,
    bool fromCache = false,
    String username = '@me',
  }) async {
    _syncSession();
    final trimmed = username.trim();
    final selfName = trimmed.isEmpty || trimmed == '@me';
    final self = trimmed.isEmpty ||
        trimmed == '@me' ||
        (_viewer != null && _viewer!['name'] == trimmed);
    if (self && selfName) {
      final cached = _selfProfileCache;
      if (fromCache &&
          cached != null &&
          _selfProfileAt != null &&
          DateTime.now().difference(_selfProfileAt!) < _profileTtl) {
        return cached;
      }
      final generation = _profileGeneration;
      final existing = _selfProfileFlight;
      if (existing != null && existing.generation == generation) {
        return existing.future;
      }
      final future = _fetchUserInfoRaw(username: username, self: true);
      final flight = _ProfileFlight(generation, future);
      _selfProfileFlight = flight;
      future.then<void>((profile) {
        if (identical(_selfProfileFlight, flight)) _selfProfileFlight = null;
        if (generation == _profileGeneration) {
          _selfProfileCache = profile;
          _selfProfileAt = DateTime.now();
        }
      }, onError: (_, __) {
        if (identical(_selfProfileFlight, flight)) _selfProfileFlight = null;
      });
      return future;
    }
    return _fetchUserInfoRaw(username: username, self: self);
  }

  static Future<UserProf> _fetchUserInfoRaw({
    required String username,
    required bool self,
  }) async {
    final data = await AniListClient.query(
      self ? _viewerProfileQuery : _userProfileQuery,
      self ? null : {'name': username},
    );
    final raw = self ? data['Viewer'] : data['User'];
    if (raw is! Map) {
      throw StateError('AniList user profile unavailable: $username');
    }
    final map = Map<String, dynamic>.from(raw);
    if (self) {
      _viewer = map;
      _scoreFormat = scoreFormatOf(map);
    }
    final profile = anilistUserToUserProf(map);
    var animeStats = profile.animeStatistics;
    var mangaStats = profile.mangaStatistics;
    final id = map['id'];
    if (id is num) {
      final account = _AniListAccount(
        id: id.toInt(),
        name: '${map['name'] ?? ''}',
        scoreFormat: scoreFormatOf(map),
      );
      // AniList's User.statistics can be empty, lag behind the list, or
      // return a total with no usable per-status counts. The list itself is
      // authoritative for the app's counters and charts.
      if (anilistAnimeStatsIncomplete(animeStats)) {
        try {
          final entries = await _fetchList(account, 'anime');
          if (entries.isNotEmpty) {
            animeStats =
                anilistAnimeStatisticsFromEntries(entries, account.scoreFormat);
          }
        } catch (e) {
          logHiemal(e);
        }
      }
      if (anilistMangaStatsIncomplete(mangaStats)) {
        try {
          final entries = await _fetchList(account, 'manga');
          if (entries.isNotEmpty) {
            mangaStats =
                anilistMangaStatisticsFromEntries(entries, account.scoreFormat);
          }
        } catch (e) {
          logHiemal(e);
        }
      }
    }
    return UserProf(
      id: profile.id,
      name: profile.name,
      location: profile.location,
      gender: profile.gender,
      birthday: profile.birthday,
      timezone: profile.timezone,
      isSupporter: profile.isSupporter,
      joinedAt: profile.joinedAt,
      picture: profile.picture,
      animeStatistics: animeStats,
      mangaStatistics: mangaStats,
      fromCache: profile.fromCache,
    );
  }

  /// Stand-in for MAL's authenticated "suggested anime" home section:
  /// AniList's currently trending titles, shaped like MAL search results.
  static Future<SearchResult> getContentSuggestions({
    int limit = 100,
    int offset = 0,
    String category = 'anime',
  }) async {
    _syncSession();
    final perPage = limit.clamp(1, 50);
    final page = (offset ~/ perPage) + 1;
    final data = await AniListClient.query(_trendingQuery, {
      'page': page,
      'perPage': perPage,
      'type': category == 'manga' ? 'MANGA' : 'ANIME',
    });
    final pageData = data['Page'];
    final media = pageData is Map ? pageData['media'] : null;
    final nodes = <BaseNode>[];
    if (media is List) {
      for (final item in media) {
        if (item is! Map) continue;
        nodes.add(anilistMediaToBaseNode(
          Map<String, dynamic>.from(item),
          category,
          scoreFormat: _scoreFormat,
        ));
      }
    }
    return SearchResult(data: nodes);
  }

  static Future<int> _mediaIdFor(String category, int malId) async {
    // Only on AniList: see [anilistMediaToMalNodeJson].
    if (malId < 0) return -malId;
    final key = '$category:$malId';
    final cached = _mediaIdCache[key];
    if (cached != null) return cached;
    final data = await AniListClient.query(_mediaByMalIdQuery, {
      'idMal': malId,
      'type': category == 'manga' ? 'MANGA' : 'ANIME',
    });
    final media = data['Media'];
    if (media is Map && media['id'] is num) {
      final id = (media['id'] as num).toInt();
      _mediaIdCache[key] = id;
      return id;
    }
    // 404 like AniList's own answer: nothing to retry, so a sync can finish.
    throw AniListException('no AniList media for MAL id $malId ($category)',
        statusCode: 404);
  }

  static const _noDate = {'year': null, 'month': null, 'day': null};
  static bool _hasDate(Object? date) => date is Map && date['year'] != null;

  /// Forgets when something was finished; true when it really is forgotten.
  static Future<bool> clearFinishDate(int malId, String category) async {
    final data = await AniListClient.query(_saveMutation, {
      'mediaId': await _mediaIdFor(category, malId),
      'completedAt': _noDate,
    });
    final saved = data['SaveMediaListEntry'];
    _invalidateAccountCaches();
    return saved is Map && !_hasDate(saved['completedAt']);
  }

  /// [exactDates]: a date that isn't given is a date that isn't known, and
  /// AniList must not make one up.
  static Future<MyListStatus?> _saveEntry({
    required String category,
    required int malId,
    String? status,
    int? score,
    int? progress,
    int? progressVolumes,
    bool? repeating,
    int? repeat,
    String? notes,
    String? startDate,
    String? endDate,
    bool exactDates = false,
    bool throwOnRateLimit = false,
    bool throwOnNotFound = false,
  }) async {
    try {
      final account = await _resolveAccount('@me');
      final mediaId = await _mediaIdFor(category, malId);
      String? anilistStatus = malListStatusToAniListStatus(
        status,
        category: category,
        isRewatching: repeating,
      );
      if (status == null && repeating != null) {
        // The edit screen can flip "rewatching" without resending status.
        final current =
            await _fetchMediaEntry(account, category, malId, force: true);
        final currentStatus = current == null ? null : current['status'];
        if (repeating) {
          anilistStatus = 'REPEATING';
        } else if (currentStatus == 'REPEATING') {
          anilistStatus = 'CURRENT';
        }
      }
      final variables = <String, dynamic>{
        'mediaId': mediaId,
        if (anilistStatus != null) 'status': anilistStatus,
        if (score != null) 'score': malScoreToAniList(score, account.scoreFormat),
        if (progress != null) 'progress': progress,
        if (progressVolumes != null) 'progressVolumes': progressVolumes,
        if (repeat != null) 'repeat': repeat,
        if (notes != null) 'notes': notes,
        if (startDate != null)
          'startedAt': malDateStringToFuzzyDate(startDate)
        else if (exactDates)
          'startedAt': _noDate,
        if (endDate != null)
          'completedAt': malDateStringToFuzzyDate(endDate)
        else if (exactDates)
          'completedAt': _noDate,
      };
      variables.removeWhere((key, value) => value == null);
      final data = await AniListClient.query(_saveMutation, variables);
      var saved = data['SaveMediaListEntry'];
      if (saved is! Map) return null;
      if (exactDates &&
          ((startDate == null && _hasDate(saved['startedAt'])) ||
              (endDate == null && _hasDate(saved['completedAt'])))) {
        // It guessed all the same. The status no longer changes, so this time
        // there is nothing to guess about.
        final again = await AniListClient.query(_saveMutation, {
          'mediaId': mediaId,
          if (startDate == null) 'startedAt': _noDate,
          if (endDate == null) 'completedAt': _noDate,
        });
        if (again['SaveMediaListEntry'] is Map) {
          saved = again['SaveMediaListEntry'] as Map;
        }
      }
      _invalidateAccountCaches();
      return anilistEntryToListStatus(
        Map<String, dynamic>.from(saved),
        category,
        account.scoreFormat,
      );
    } on AniListException catch (e) {
      if (throwOnRateLimit && e.statusCode == 429) rethrow;
      if (throwOnNotFound && e.statusCode == 404) rethrow;
      logHiemal('AniList save failed for $category MAL id $malId: $e');
      return null;
    } catch (e) {
      logHiemal(e);
      return null;
    }
  }

  static Future<MyAnimeListStatus?> updateMyAnimeListStatus(
    int animeId, {
    String? status,
    int? score,
    bool? isRewatching,
    int? priority,
    int? numTimesRewatched,
    int? rewatchValue,
    String? tags,
    String? comments,
    int? numEpisodesWatched,
    String? startDate,
    String? endDate,
    bool exactDates = false,
    bool throwOnRateLimit = false,
    bool throwOnNotFound = false,
  }) async {
    final saved = await _saveEntry(
      category: 'anime',
      malId: animeId,
      status: status,
      score: score,
      progress: numEpisodesWatched,
      repeating: isRewatching,
      repeat: numTimesRewatched,
      notes: comments,
      startDate: startDate,
      endDate: endDate,
      exactDates: exactDates,
      throwOnRateLimit: throwOnRateLimit,
      throwOnNotFound: throwOnNotFound,
    );
    return saved is MyAnimeListStatus ? saved : null;
  }

  static Future<MyMangaListStatus?> updateMyMangaListStatus(
    int mangaId, {
    String? status,
    int? score,
    int? numVolumesRead,
    bool? isRereading,
    DateTime? updatedAt,
    int? numChaptersRead,
    int? priority,
    int? numTimesReread,
    int? rereadValue,
    String? tags,
    String? comments,
    String? startDate,
    String? endDate,
    bool exactDates = false,
    bool throwOnRateLimit = false,
    bool throwOnNotFound = false,
  }) async {
    final saved = await _saveEntry(
      category: 'manga',
      malId: mangaId,
      status: status,
      score: score,
      progress: numChaptersRead,
      progressVolumes: numVolumesRead,
      repeating: isRereading,
      repeat: numTimesReread,
      notes: comments,
      startDate: startDate,
      endDate: endDate,
      exactDates: exactDates,
      throwOnRateLimit: throwOnRateLimit,
      throwOnNotFound: throwOnNotFound,
    );
    return saved is MyMangaListStatus ? saved : null;
  }

  static Future<bool> deleteFromList(int id, {String category = 'anime'}) async {
    try {
      final account = await _resolveAccount('@me');
      final entry = await _fetchMediaEntry(account, category, id, force: true);
      if (entry == null) return false;
      final entryId = entry['id'];
      if (entryId is! num) return false;
      final data = await AniListClient.query(_deleteMutation, {
        'id': entryId.toInt(),
      });
      final deleted = data['DeleteMediaListEntry'];
      final ok = deleted is Map && deleted['deleted'] == true;
      if (ok) {
        _invalidateAccountCaches();
      }
      return ok;
    } catch (e) {
      logHiemal(e);
      return false;
    }
  }
}

const String _profileFields = '''
    id
    name
    avatar { large medium }
    createdAt
    mediaListOptions { scoreFormat }
    statistics {
      anime { count meanScore minutesWatched episodesWatched statuses { status count } }
      manga { count meanScore chaptersRead volumesRead statuses { status count } }
    }
''';

const String _viewerProfileQuery = 'query ViewerProfile {\n  Viewer {\n$_profileFields  }\n}';

const String _userProfileQuery =
    'query UserProfile(\$name: String) {\n  User(name: \$name) {\n$_profileFields  }\n}';

const String _userLookupQuery = '''
query UserLookup(\$name: String) {
  User(name: \$name) {
    id
    name
    mediaListOptions { scoreFormat }
  }
}
''';

String _listQueryFor(String category) => _listQuery.replaceFirst(
      '__STAFF__',
      category == 'manga'
          ? 'staff(perPage: 5) { nodes { id name { full } } }'
          : '',
    );

const String _listQuery = '''
query UserList(\$userId: Int, \$type: MediaType) {
  MediaListCollection(userId: \$userId, type: \$type) {
    lists {
      entries {
        id
        status
        score
        progress
        progressVolumes
        repeat
        notes
        updatedAt
        startedAt { year month day }
        completedAt { year month day }
        media {
          id
          idMal
          title { romaji english native userPreferred }
          coverImage { extraLarge large medium }
          format
          episodes
          chapters
          volumes
          duration
          source
          status
          meanScore
          averageScore
          popularity
          isAdult
          genres
          studios { nodes { id name isAnimationStudio } }
          __STAFF__
          startDate { year month day }
          endDate { year month day }
          siteUrl
        }
      }
    }
  }
}
''';

const String _mediaByMalIdQuery = '''
query MediaByMalId(\$idMal: Int, \$type: MediaType) {
  Media(idMal: \$idMal, type: \$type) { id idMal }
}
''';

const String _trendingQuery = '''
query Trending(\$page: Int, \$perPage: Int, \$type: MediaType) {
  Page(page: \$page, perPage: \$perPage) {
    media(sort: TRENDING_DESC, type: \$type) {
      id
      idMal
      title { romaji english native userPreferred }
      coverImage { extraLarge large medium }
      format
      episodes
      chapters
      volumes
      duration
      status
      meanScore
      averageScore
      popularity
      isAdult
      genres
      startDate { year month day }
      endDate { year month day }
      siteUrl
    }
  }
}
''';

const String _entryByMalIdQuery = '''
query MediaEntryByMalId(\$idMal: Int, \$type: MediaType) {
  Media(idMal: \$idMal, type: \$type) {
    id
    idMal
    mediaListEntry {
      id
      status
      score
      progress
      progressVolumes
      repeat
      notes
      updatedAt
      startedAt { year month day }
      completedAt { year month day }
    }
  }
}
''';

final String _entryByIdQuery = _entryByMalIdQuery
    .replaceFirst(r'$idMal: Int', r'$id: Int')
    .replaceFirst(r'idMal: $idMal', r'id: $id');

const String _mediaByIdQuery = r'''
query MediaById($id: Int, $type: MediaType) {
  Media(id: $id, type: $type) {
    id
    idMal
    description
    title { romaji english native userPreferred }
    coverImage { extraLarge large medium }
    format
    episodes
    chapters
    volumes
    duration
    source
    status
    meanScore
    popularity
    isAdult
    genres
    studios { nodes { id name isAnimationStudio } }
    startDate { year month day }
    endDate { year month day }
    siteUrl
  }
}
''';

const String _saveMutation = r'''
mutation SaveMediaListEntry(
  $mediaId: Int,
  $status: MediaListStatus,
  $score: Float,
  $progress: Int,
  $progressVolumes: Int,
  $repeat: Int,
  $notes: String,
  $startedAt: FuzzyDateInput,
  $completedAt: FuzzyDateInput
) {
  SaveMediaListEntry(
    mediaId: $mediaId,
    status: $status,
    score: $score,
    progress: $progress,
    progressVolumes: $progressVolumes,
    repeat: $repeat,
    notes: $notes,
    startedAt: $startedAt,
    completedAt: $completedAt
  ) {
    id
    status
    score
    progress
    progressVolumes
    repeat
    notes
    updatedAt
    startedAt { year month day }
    completedAt { year month day }
  }
}
''';

const String _deleteMutation = r'''
mutation DeleteMediaListEntry($id: Int) {
  DeleteMediaListEntry(id: $id) { deleted }
}
''';
