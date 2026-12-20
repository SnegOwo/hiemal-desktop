import 'dart:async';
import 'dart:convert';

import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/account_sync.dart';
import 'package:hiemal/api/anilist/anilist_user.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/api/external_api.dart';
import 'package:hiemal/api/malconnect.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/search/filtermodal.dart';
import 'package:hiemal_commons/hiemal_commons.dart';

class MalUser {
  static Future<UserProf> getUserInfo(
      {List<String>? fields,
      bool fromCache = false,
      String username = "@me"}) async {
    if (user.provider == AccountProvider.anilist) {
      return AniListUser.getUserInfo(
          fromCache: fromCache, username: username);
    }
    if (username.notEquals('@me')) {
      // Throwing (not an empty UserProf) lets callers show their error
      // banner instead of a generic avatar with no name/stats.
      final prof = await adaptFromExternal(username, fromCache: fromCache);
      if (prof == null) throw StateError('user profile unavailable: $username');
      return prof;
    }
    String url = CredMal.endPoint + "users/$username";
    if (fields != null && fields.length != 0) {
      url += "?fields=" +
          fields.reduce((value, element) => (value + "," + element));
    }
    var json = await MalConnect.getContent(url,
        fromCache: fromCache,
        includeNsfw: false,
        retryOnFail: false) as Map<String, dynamic>?;
    if (json == null) throw Error();
    return UserProf.fromJson(json);
  }

  /// Jikan v4 profile (statistics incl. manga). Tenrai dropped /users
  /// entirely (404 ROUTE_NOT_FOUND), so the old ExternalApi path always
  /// returned null and friend/self manga stats read as zero.
  static Future<ExternalUserProfile?> fetchExternalUserProfile(
    String username, {
    bool fromCache = false,
  }) async {
    // Jikan profiles are MAL data and do not describe an AniList account.
    if (user.provider == AccountProvider.anilist) return null;
    final json = await MalConnect.getContent(
      'https://api.jikan.moe/v4/users/${Uri.encodeComponent(username)}/full',
      withNoHeaders: true,
      fromCache: fromCache,
    );
    final raw = json as Map<String, dynamic>?;
    final data = ExternalResult<ExternalUserProfile>.fromJson(
            DataUnionType.user, raw)
        .data;
    // Jikan user images carry image_url + large_image_url, and some
    // payloads null the former; ImageUrl only parses image_url, so a
    // large-only payload mapped to a null picture (blank sheet avatar
    // while the HTML-scraped friends list showed the same avatar).
    // Prefer large: the sheet banner uses it, avatars decode it bounded.
    final rawData = raw?['data'];
    final rawImages = rawData is Map ? rawData['images'] : null;
    if (data != null && rawImages is Map) {
      String? pick(Object? section) => section is Map
          ? (section['large_image_url'] ?? section['image_url']) as String?
          : null;
      final jpg = pick(rawImages['jpg']);
      if (jpg != null && jpg.isNotEmpty) {
        data.images ??= Images();
        data.images!.jpg ??= ImageUrl();
        data.images!.jpg!.imageUrl = jpg;
      }
      final webp = pick(rawImages['webp']);
      if (webp != null && webp.isNotEmpty) {
        data.images ??= Images();
        data.images!.webp ??= ImageUrl();
        data.images!.webp!.imageUrl = webp;
      }
    }
    return data;
  }

  static Future<UserProf?> adaptFromExternal(
    String username, {
    bool fromCache = true,
  }) async {
    final result =
        await fetchExternalUserProfile(username, fromCache: fromCache);
    if (result != null) {
      final a = result.statistics?.anime;
      final m = result.statistics?.manga;
      return UserProf(
        name: result.username,
        birthday: DateTime.tryParse(result.birthday ?? ''),
        gender: result.gender,
        id: result.malId,
        joinedAt: result.joined,
        location: result.location,
        picture: result.images?.jpg?.imageUrl ?? result.images?.webp?.imageUrl,
        // Friend hero/chips read animeStatistics; without this the profile
        // showed "?" even when the external fetch succeeded.
        animeStatistics: a == null
            ? null
            : UserAnimeStatistics(
                numItemsWatching: a.watching?.toDouble(),
                numItemsCompleted: a.completed?.toDouble(),
                numItemsOnHold: a.onHold?.toDouble(),
                numItemsDropped: a.dropped?.toDouble(),
                numItemsPlanToWatch: a.planToWatch?.toDouble(),
                numItems: a.totalEntries?.toDouble(),
                numDaysWatched: a.daysWatched,
                numEpisodes: a.episodesWatched?.toDouble(),
                numTimesRewatched: a.rewatched?.toDouble(),
                meanScore: a.meanScore,
              ),
        mangaStatistics: m == null
            ? null
            : UserMangaStatistics(
                numItemsReading: m.reading?.toDouble(),
                numItemsCompleted: m.completed?.toDouble(),
                numItemsOnHold: m.onHold?.toDouble(),
                numItemsDropped: m.dropped?.toDouble(),
                numItemsPlanToRead: m.planToRead?.toDouble(),
                numItems: m.totalEntries?.toDouble(),
                numDaysRead: m.daysRead,
                numChapters: m.chaptersRead?.toDouble(),
                numVolumes: m.volumesRead?.toDouble(),
                numTimesReread: m.reread?.toDouble(),
                meanScore: m.meanScore,
              ),
      );
    }
    return null;
  }

  static Future<MyAnimeListStatus?> updateMyAnimeListStatusMal(int animeId,
      {String? status,
      int? score,
      bool? isRewatching,
      int? priority,
      int? numTimesRewatched,
      int? rewatchValue,
      String? tags,
      String? comments,
      int? numEpisodesWatched,
      String? startDate,
      String? endDate}) async {
    String url =
        CredMal.endPoint + "anime/" + animeId.toString() + "/my_list_status";
    Map<String, dynamic> body = {};
    if (status != null) body["status"] = status;
    if (score != null) body["score"] = score.toString();
    if (numEpisodesWatched != null)
      body["num_watched_episodes"] = numEpisodesWatched.toString();
    if (rewatchValue != null) body["rewatch_value"] = rewatchValue.toString();
    if (isRewatching != null) body["is_rewatching"] = isRewatching.toString();
    if (numTimesRewatched != null)
      body["num_times_rewatched"] = numTimesRewatched.toString();
    if (tags != null) body["tags"] = tags;
    if (comments != null) body["comments"] = comments;
    if (startDate != null) body["start_date"] = startDate.toString();
    if (endDate != null) body["finish_date"] = endDate.toString();
    if (priority != null) body["priority"] = priority.toString();

    try {
      var response = await MalConnect.httpPutAsync(url, body: body);
      if (response.statusCode == 200 && response.body != null) {
        return MyAnimeListStatus.fromJson(jsonDecode(response.body));
      }
    } catch (e) {
      logHiemal(e);
    }
    return null;
  }

  /// Public anime write: goes to the active account, and to both accounts
  /// when both are connected and Sync both lists is enabled.
  static Future<MyAnimeListStatus?> updateMyAnimeListStatus(int animeId,
      {String? status,
      int? score,
      bool? isRewatching,
      int? priority,
      int? numTimesRewatched,
      int? rewatchValue,
      String? tags,
      String? comments,
      int? numEpisodesWatched,
      String? startDate,
      String? endDate}) async {
    final malConnected = user.isMalConnected;
    final anilistConnected = user.isAniListConnected;
    // Below zero it is only on AniList.
    if (user.syncBothAccounts &&
        malConnected &&
        anilistConnected &&
        animeId > 0) {
      final results = await Future.wait<MyAnimeListStatus?>([
        updateMyAnimeListStatusMal(animeId,
            status: status,
            score: score,
            isRewatching: isRewatching,
            priority: priority,
            numTimesRewatched: numTimesRewatched,
            rewatchValue: rewatchValue,
            tags: tags,
            comments: comments,
            numEpisodesWatched: numEpisodesWatched,
            startDate: startDate,
            endDate: endDate),
        AniListUser.updateMyAnimeListStatus(animeId,
            status: status,
            score: score,
            isRewatching: isRewatching,
            priority: priority,
            numTimesRewatched: numTimesRewatched,
            rewatchValue: rewatchValue,
            tags: tags,
            comments: comments,
            numEpisodesWatched: numEpisodesWatched,
            startDate: startDate,
            endDate: endDate),
      ]);
      if (results[0] == null || results[1] == null) {
        await AccountSync.markDirty();
      }
      if (results[0] != null || results[1] != null) {
        user.notifyProfileChanged();
      }
      return user.provider == AccountProvider.anilist
          ? (results[1] ?? results[0])
          : (results[0] ?? results[1]);
    }
    final result = (user.provider == AccountProvider.anilist ||
            (!malConnected && anilistConnected))
        ? await AniListUser.updateMyAnimeListStatus(animeId,
          status: status,
          score: score,
          isRewatching: isRewatching,
          priority: priority,
          numTimesRewatched: numTimesRewatched,
          rewatchValue: rewatchValue,
          tags: tags,
          comments: comments,
          numEpisodesWatched: numEpisodesWatched,
          startDate: startDate,
          endDate: endDate)
        : await updateMyAnimeListStatusMal(animeId,
            status: status,
            score: score,
            isRewatching: isRewatching,
            priority: priority,
            numTimesRewatched: numTimesRewatched,
            rewatchValue: rewatchValue,
            tags: tags,
            comments: comments,
            numEpisodesWatched: numEpisodesWatched,
            startDate: startDate,
            endDate: endDate);
    if (result != null) user.notifyProfileChanged();
    return result;
  }

  static Future<MyMangaListStatus?> updateMyMangaListStatusMal(int mangaId,
      {String? status,
      final int? score,
      final int? numVolumesRead,
      final bool? isRereading,
      final DateTime? updatedAt,
      final int? numChaptersRead,
      final int? priority,
      int? numTimesReread,
      int? rereadValue,
      String? tags,
      String? comments,
      String? startDate,
      String? endDate}) async {
    String url =
        CredMal.endPoint + "manga/" + mangaId.toString() + "/my_list_status";
    Map<String, dynamic> body = {};
    if (status != null) body["status"] = status;
    if (score != null) body["score"] = score.toString();
    if (numVolumesRead != null)
      body["num_volumes_read"] = numVolumesRead.toString();
    if (numChaptersRead != null)
      body["num_chapters_read"] = numChaptersRead.toString();
    if (isRereading != null) body["is_rereading"] = isRereading.toString();
    if (numTimesReread != null)
      body["num_times_reread"] = numTimesReread.toString();
    if (tags != null) body["tags"] = tags;
    if (comments != null) body["comments"] = comments;
    if (startDate != null) body["start_date"] = startDate.toString();
    if (endDate != null) body["finish_date"] = endDate.toString();
    if (priority != null) body["priority"] = priority.toString();
    if (rereadValue != null) body["reread_value"] = rereadValue.toString();

    try {
      var response = await MalConnect.httpPutAsync(url, body: body);
      if (response.statusCode == 200 && response.body != null) {
        return MyMangaListStatus.fromJson(jsonDecode(response.body));
      } else {
        logHiemal(response.body);
      }
    } catch (e) {
      logHiemal(e);
    }
    return null;
  }

  static Future<MyMangaListStatus?> updateMyMangaListStatus(int mangaId,
      {String? status,
      final int? score,
      final int? numVolumesRead,
      final bool? isRereading,
      final DateTime? updatedAt,
      final int? numChaptersRead,
      final int? priority,
      int? numTimesReread,
      int? rereadValue,
      String? tags,
      String? comments,
      String? startDate,
      String? endDate}) async {
    final malConnected = user.isMalConnected;
    final anilistConnected = user.isAniListConnected;
    // Below zero it is only on AniList.
    if (user.syncBothAccounts &&
        malConnected &&
        anilistConnected &&
        mangaId > 0) {
      final results = await Future.wait<MyMangaListStatus?>([
        updateMyMangaListStatusMal(mangaId,
            status: status,
            score: score,
            numVolumesRead: numVolumesRead,
            isRereading: isRereading,
            updatedAt: updatedAt,
            numChaptersRead: numChaptersRead,
            priority: priority,
            numTimesReread: numTimesReread,
            rereadValue: rereadValue,
            tags: tags,
            comments: comments,
            startDate: startDate,
            endDate: endDate),
        AniListUser.updateMyMangaListStatus(mangaId,
            status: status,
            score: score,
            numVolumesRead: numVolumesRead,
            isRereading: isRereading,
            updatedAt: updatedAt,
            numChaptersRead: numChaptersRead,
            priority: priority,
            numTimesReread: numTimesReread,
            rereadValue: rereadValue,
            tags: tags,
            comments: comments,
            startDate: startDate,
            endDate: endDate),
      ]);
      if (results[0] == null || results[1] == null) {
        await AccountSync.markDirty();
      }
      if (results[0] != null || results[1] != null) {
        user.notifyProfileChanged();
      }
      return user.provider == AccountProvider.anilist
          ? (results[1] ?? results[0])
          : (results[0] ?? results[1]);
    }
    final result = (user.provider == AccountProvider.anilist ||
            (!malConnected && anilistConnected))
        ? await AniListUser.updateMyMangaListStatus(mangaId,
          status: status,
          score: score,
          numVolumesRead: numVolumesRead,
          isRereading: isRereading,
          updatedAt: updatedAt,
          numChaptersRead: numChaptersRead,
          priority: priority,
          numTimesReread: numTimesReread,
          rereadValue: rereadValue,
          tags: tags,
          comments: comments,
          startDate: startDate,
          endDate: endDate)
        : await updateMyMangaListStatusMal(mangaId,
            status: status,
            score: score,
            numVolumesRead: numVolumesRead,
            isRereading: isRereading,
            updatedAt: updatedAt,
            numChaptersRead: numChaptersRead,
            priority: priority,
            numTimesReread: numTimesReread,
            rereadValue: rereadValue,
            tags: tags,
            comments: comments,
            startDate: startDate,
            endDate: endDate);
    if (result != null) user.notifyProfileChanged();
    return result;
  }

  /// Get Animelist using query with default values limit=100, offset=0
  static Future<SearchResult> getContentSuggestions(
      {int limit = 100,
      int offset = 0,
      String category = "anime",
      List<String>? fields,
      bool fromCache = false}) async {
    if (user.provider == AccountProvider.anilist) {
      return AniListUser.getContentSuggestions(
          limit: limit, offset: offset, category: category);
    }
    String url = CredMal.endPoint +
        "$category/suggestions?limit=" +
        limit.toString() +
        "&offset=" +
        offset.toString();

    if (fields != null && fields.length != 0) {
      url += "&fields=" +
          fields.reduce((value, element) => (value + "," + element));
    }

    return SearchResult.fromJson(
        await MalConnect.getContent(url, fromCache: fromCache));
  }

  /// Get User Anime Status
  static Future<SearchResult> getMyContentList(
      {int limit = 100,
      int offset = 0,
      String category = "anime",
      String? status = "all",
      String? sortType,
      List<String>? fields,
      String username = "@me",
      bool fromCache = false}) async {
    if (user.provider == AccountProvider.anilist) {
      return AniListUser.getMyContentList(
        limit: limit,
        offset: offset,
        category: category,
        status: status,
        sortType: sortType,
        fields: fields,
        username: username,
        fromCache: fromCache,
      );
    }
    if (user.status != AuthStatus.AUTHENTICATED &&
        username != null &&
        username.notEquals("@me")) {
      return SearchResult();
    }
    String? fieldsString = !nullOrEmpty(fields)
        ? fields!.reduce((value, element) => (value + "," + element))
        : null;
    // Anime-only fields (num_episodes/broadcast) on the mangalist
    // endpoint make MAL reject the request, so manga came back empty.
    final baseFields = category.equals('manga')
        ? 'alternative_titles,start_date,status,mean,num_list_users,genres,media_type,num_volumes,num_chapters'
        : 'num_episodes,alternative_titles,broadcast,start_date,status,mean,num_list_users,genres,media_type,num_volumes';
    String url =
        "${CredMal.userEndPoint}$username/${category}list?fields=$baseFields,${fieldsString != null ? (fieldsString + ',') : ''}list_status{status,score,is_rewatching,is_rereading,num_episodes_watched,num_chapters_read,num_volumes_read,num_times_rewatched,num_times_reread,priority,rewatch_value,reread_value,start_date,finish_date,tags,comments,updated_at}&limit=$limit&offset=$offset";
    if (status != null) {
      url += "&status=$status";
    }
    if (sortType != null) {
      url += "&sort=$sortType";
    }

    return SearchResult.fromJson(
      await MalConnect.getContent(url, fromCache: fromCache, forceNsfw: true),
      category: category,
    );
  }

  static Future<MyAnimeListStatus?> updateEpisodeCount(content,
      {int? episodes, int? add}) async {
    int _episodes = (episodes ?? 0) + (add ?? 0);
    String? watchStatus;
    if (_episodes < 0) {
      return null;
    }

    var _content = content;
    if (content is BaseNode) {
      _content = content.content;
    }

    if ((_content is AnimeDetailed) &&
        _content.numEpisodes != null &&
        (_content.numEpisodes != 0)) {
      if (_episodes > _content.numEpisodes!) {
        showToast("that's the max :3");
        return null;
      }
      if (_episodes == _content.numEpisodes) {
        watchStatus = "completed";
      }
    }

    var status = await MalUser.updateMyAnimeListStatus(_content.id,
        numEpisodesWatched: _episodes, status: watchStatus);
    if (status == null) {
      showToast("oopsie, couldn't save that 🪶");
    }
    return status;
  }

  static Future<bool> deleteFromListMal(int id,
      {String category = "anime"}) async {
    try {
      var response = await MalConnect.delete(
          '${CredMal.endPoint}$category/$id/my_list_status');
      if (response != null && response.statusCode == 200) {
        return true;
      }
    } catch (e) {
      logHiemal(e);
    }
    return false;
  }

  static Future<bool> deleteFromList(int id,
      {String category = "anime"}) async {
    final malConnected = user.isMalConnected;
    final anilistConnected = user.isAniListConnected;
    // Below zero it is only on AniList.
    if (user.syncBothAccounts &&
        malConnected &&
        anilistConnected &&
        id > 0) {
      final results = await Future.wait<bool>([
        deleteFromListMal(id, category: category),
        AniListUser.deleteFromList(id, category: category),
      ]);
      if (!results[0] || !results[1]) {
        await AccountSync.markDirty();
      }
      final result = user.provider == AccountProvider.anilist
          ? (results[1] || results[0])
          : (results[0] || results[1]);
      if (result) user.notifyProfileChanged();
      return result;
    }
    final result = (user.provider == AccountProvider.anilist ||
            (!malConnected && anilistConnected))
        ? await AniListUser.deleteFromList(id, category: category)
        : await deleteFromListMal(id, category: category);
    if (result) user.notifyProfileChanged();
    return result;
  }

  static Future<UserResult?> searchUser(String q,
      {Map<String, FilterOption>? filters, int offset = 0}) async {
    String url = '${CredMal.htmlEnd}users.php?cat=user&q=$q&show=$offset' +
        (ExternalApi.filterUrlBuilder(filters, category: "user") ?? '');
    return await MalConnect.htmlListPage(url, '${offset + 24}',
        (document) => HtmlParsers.userResultfromHtml(document),
        validCodes: [200, 404]) as UserResult?;
  }

  static Future<SearchResult> getAllUserListMal(
    String username,
    String category, {
    String? status,
    String? sortType,
    bool fromCache = true,
    String? fields,
  }) async {
    final limit = 1000;
    const listStatus =
        'list_status{status,score,is_rewatching,is_rereading,num_episodes_watched,num_chapters_read,num_volumes_read,num_times_rewatched,num_times_reread,priority,rewatch_value,reread_value,start_date,finish_date,tags,comments,updated_at}';
    final baseFields = category.equals('manga')
        ? 'alternative_titles,genres,media_type,start_date,source,$listStatus,mean,num_list_users,num_volumes,num_chapters,authors{role,node{id,first_name,last_name}}'
        : 'alternative_titles,genres,media_type,start_date,start_season,broadcast,source,studios,average_episode_duration,$listStatus,mean,num_list_users';
    String url =
        '${CredMal.userEndPoint}$username/${category}list?fields=$baseFields${fields == null ? '' : ',${fields}'}&limit=$limit';
    if (status != null) {
      url += "&status=$status";
    }
    if (sortType != null) {
      url += "&sort=$sortType";
    }
    List<BaseNode> allNodes = [];
    final firstResult = SearchResult.fromJson(
        await MalConnect.getContent(url,
            retryOnFail: false, fromCache: fromCache, forceNsfw: true),
        category: category);
    if (!nullOrEmpty(firstResult.data)) {
      allNodes.addAll(firstResult.data?.toList() ?? []);
    }
    // Follow paging.next to the end regardless of page size: the server may
    // cap the page below [limit], and stopping there truncates the list.
    var nextUrl = firstResult.paging?.next;
    while (nextUrl != null && nextUrl.isNotBlank) {
      final nextResult = SearchResult.fromJson(
          await MalConnect.getContent(nextUrl,
              retryOnFail: false, fromCache: fromCache, forceNsfw: true),
          category: category);
      nextUrl = nextResult.paging?.next;
      final list = nextResult.data?.toList() ?? [];
      if (list.isEmpty) break;
      allNodes.addAll(list);
    }
    return SearchResult(data: allNodes);
  }

  static Future<SearchResult> getAllUserList(
    String username,
    String category, {
    String? status,
    String? sortType,
    bool fromCache = true,
    String? fields,
  }) async {
    if (user.provider == AccountProvider.anilist) {
      return AniListUser.getAllUserList(
        username,
        category,
        status: status,
        sortType: sortType,
        fromCache: fromCache,
        fields: fields,
      );
    }
    return getAllUserListMal(username, category,
        status: status,
        sortType: sortType,
        fromCache: fromCache,
        fields: fields);
  }
}
// {"id":7157100,"name":"OV3RKILL","gender":"male","birthday":"2022-09-29","location":"In Abyss","joined_at":"2018-04-12T06:33:38+00:00","picture":"https:\/\/api-cdn.myanimelist.net\/images\/userimages\/7157100.jpg?t=1610616600"}
// {"id":7157100,"name":"OV3RKILL","gender":"male","birthday":"2022-09-29","location":"In Abyss","joined_at":"2018-04-12T06:33:38+00:00","picture":"https:\/\/api-cdn.myanimelist.net\/images\/userimages\/7157100.jpg?t=1610616600"}
// {"id":7157100,"name":"OV3RKILL","gender":"male","birthday":"2022-09-29","location":"In Abyss","joined_at":"2018-04-12T06:33:38+00:00","picture":"https:\/\/api-cdn.myanimelist.net\/images\/userimages\/7157100.jpg?t=1610616600"}
// {"id":7157100,"name":"OV3RKILL","gender":"male","birthday":"2022-09-29","location":"In Abyss","joined_at":"2018-04-12T06:33:38+00:00","picture":"https:\/\/api-cdn.myanimelist.net\/images\/userimages\/7157100.jpg?t=1610616600","anime_statistics":{"num_items_watching":60,"num_items_completed":344,"num_items_on_hold":39,"num_items_dropped":71,"num_items_plan_to_watch":62,"num_items":576,"num_days_watched":157.29,"num_days_watching":26.4,"num_days_completed":120.93,"num_days_on_hold":3.58,"num_days_dropped":6.38,"num_days":157.29,"num_episodes":9758,"num_times_rewatched":0,"mean_score":8.09}}
// {"id":7157100,"name":"OV3RKILL","gender":"male","birthday":"2022-09-29","location":"In Abyss","joined_at":"2018-04-12T06:33:38+00:00","picture":"https:\/\/api-cdn.myanimelist.net\/images\/userimages\/7157100.jpg?t=1610616000","anime_statistics":{"num_items_watching":60,"num_items_completed":344,"num_items_on_hold":39,"num_items_dropped":71,"num_items_plan_to_watch":62,"num_items":576,"num_days_watched":157.29,"num_days_watching":26.4,"num_days_completed":120.93,"num_days_on_hold":3.58,"num_days_dropped":6.38,"num_days":157.29,"num_episodes":9758,"num_times_rewatched":0,"mean_score":8.09}}
// {"id":7157100,"name":"OV3RKILL","gender":"male","birthday":"2022-09-29","location":"In Abyss","joined_at":"2018-04-12T06:33:38+00:00","picture":"https:\/\/api-cdn.myanimelist.net\/images\/userimages\/7157100.jpg?t=1619960400","anime_statistics":{"num_items_watching":67,"num_items_completed":347,"num_items_on_hold":39,"num_items_dropped":71,"num_items_plan_to_watch":64,"num_items":588,"num_days_watched":157.71,"num_days_watching":26.48,"num_days_completed":121.28,"num_days_on_hold":3.58,"num_days_dropped":6.38,"num_days":157.72,"num_episodes":9785,"num_times_rewatched":0,"mean_score":8.1}}
