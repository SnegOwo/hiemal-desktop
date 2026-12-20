import 'package:hiemal/api/anilist/anilist_auth.dart';
import 'package:hiemal/api/anilist/anilist_models.dart';
import 'package:hiemal/api/credanilist.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _animeEntry({
  num score = 8,
  int progress = 5,
  String entryStatus = 'CURRENT',
  bool repeating = false,
  int repeat = 0,
}) =>
    {
      'id': 9001,
      'status': repeating ? 'REPEATING' : entryStatus,
      'score': score,
      'progress': progress,
      'progressVolumes': null,
      'repeat': repeat,
      'notes': 'great so far',
      'updatedAt': 1700000000,
      'startedAt': {'year': 2024, 'month': 4, 'day': 7},
      'completedAt': null,
      'media': {
        'id': 16498,
        'idMal': 16498,
        'title': {
          'romaji': 'Shingeki no Kyojin',
          'english': 'Attack on Titan',
          'native': '進撃の巨人',
          'userPreferred': 'Shingeki no Kyojin',
        },
        'coverImage': {
          'extraLarge': 'https://img.example/xl.jpg',
          'large': 'https://img.example/l.jpg',
          'medium': 'https://img.example/m.jpg',
        },
        'format': 'TV',
        'episodes': 25,
        'chapters': null,
        'volumes': null,
        'duration': 24,
        'status': 'FINISHED',
        'meanScore': 85,
        'averageScore': 85,
        'popularity': 100000,
        'isAdult': false,
        'genres': ['Action', 'Drama'],
        'startDate': {'year': 2013, 'month': 4, 'day': 7},
        'endDate': {'year': 2013, 'month': 9, 'day': 28},
        'siteUrl': 'https://anilist.co/anime/16498',
      },
    };

Map<String, dynamic> _mangaEntry() => {
      'id': 9002,
      'status': 'REPEATING',
      'score': 80,
      'progress': 12,
      'progressVolumes': 2,
      'repeat': 1,
      'notes': null,
      'updatedAt': 1700000000,
      'startedAt': null,
      'completedAt': null,
      'media': {
        'id': 30002,
        'idMal': 2,
        'title': {
          'romaji': 'Berserk',
          'english': 'Berserk',
          'native': 'ベルセルク',
          'userPreferred': 'Berserk',
        },
        'coverImage': {'large': 'https://img.example/b.jpg', 'medium': null},
        'format': 'MANGA',
        'episodes': null,
        'chapters': 364,
        'volumes': 41,
        'duration': null,
        'status': 'FINISHED',
        'meanScore': 90,
        'popularity': 50000,
        'isAdult': false,
        'genres': ['Action', 'Horror'],
        'startDate': {'year': 1989},
        'endDate': null,
        'siteUrl': 'https://anilist.co/manga/30002',
      },
    };

void main() {
  group('AniList score conversion', () {
    test('maps MAL 0-10 to each AniList score format', () {
      expect(malScoreToAniList(8, 'POINT_100'), 80);
      expect(malScoreToAniList(8, 'POINT_10_DECIMAL'), 8.0);
      expect(malScoreToAniList(8, 'POINT_10'), 8);
      expect(malScoreToAniList(8, 'POINT_5'), 4);
      expect(malScoreToAniList(null, 'POINT_10'), isNull);
    });

    test('maps AniList scores back to MAL 0-10', () {
      expect(anilistScoreToMal(80, 'POINT_100'), 8);
      expect(anilistScoreToMal(8.4, 'POINT_10_DECIMAL'), 8);
      expect(anilistScoreToMal(8, 'POINT_10'), 8);
      expect(anilistScoreToMal(4, 'POINT_5'), 8);
      expect(anilistScoreToMal(null, 'POINT_10'), isNull);
    });
  });

  group('AniList list status conversion', () {
    test('MAL watching/reading map to CURRENT, rewatch maps to REPEATING', () {
      expect(malListStatusToAniListStatus('watching'), 'CURRENT');
      expect(malListStatusToAniListStatus('reading'), 'CURRENT');
      expect(malListStatusToAniListStatus('watching', isRewatching: true),
          'REPEATING');
      expect(malListStatusToAniListStatus('completed', isRewatching: true),
          'COMPLETED');
      expect(malListStatusToAniListStatus('plan_to_watch'), 'PLANNING');
      expect(malListStatusToAniListStatus('plan_to_read'), 'PLANNING');
      expect(malListStatusToAniListStatus('on_hold'), 'PAUSED');
      expect(malListStatusToAniListStatus('dropped'), 'DROPPED');
    });

    test('AniList statuses map back to MAL strings', () {
      expect(anilistStatusToMalStatus('CURRENT', 'anime'), 'watching');
      expect(anilistStatusToMalStatus('REPEATING', 'anime'), 'watching');
      expect(anilistStatusToMalStatus('CURRENT', 'manga'), 'reading');
      expect(anilistStatusToMalStatus('REPEATING', 'manga'), 'reading');
      expect(anilistStatusToMalStatus('PLANNING', 'manga'), 'plan_to_read');
      expect(anilistStatusToMalStatus('COMPLETED', 'anime'), 'completed');
      expect(anilistStatusToMalStatus('PAUSED', 'anime'), 'on_hold');
      expect(anilistStatusToMalStatus('DROPPED', 'manga'), 'dropped');
    });
  });

  group('AniList fuzzy dates', () {
    test('full and partial dates become parseable MAL date strings', () {
      expect(fuzzyDateToMalString({'year': 2024, 'month': 4, 'day': 7}),
          '2024-04-07');
      expect(fuzzyDateToMalString({'year': 2024, 'month': 4}), '2024-04');
      expect(fuzzyDateToMalString({'year': 2024}), '2024');
      expect(fuzzyDateToMalString(null), isNull);
    });

    test('MAL date strings become fuzzy dates and bad strings stay null', () {
      expect(malDateStringToFuzzyDate('2024-04-07'),
          {'year': 2024, 'month': 4, 'day': 7});
      expect(malDateStringToFuzzyDate('not a date'), isNull);
      expect(malDateStringToFuzzyDate(''), isNull);
    });
  });

  group('AniList entry mapping to MAL models', () {
    test('anime entry yields an AnimeDetailed node with status and content', () {
      final node = anilistEntryToBaseNode(_animeEntry(), 'anime', 'POINT_10');
      final content = node.content as AnimeDetailed;
      expect(content.id, 16498);
      expect(content.title, 'Shingeki no Kyojin');
      expect(content.numEpisodes, 25);
      expect(content.mainPicture?.large, 'https://img.example/xl.jpg');
      expect(content.mean, 8.5);
      expect(content.status, 'finished_airing');
      expect(content.mediaType, 'tv');
      expect(content.startDate, DateTime(2013, 4, 7));
      expect(content.genres, hasLength(2));

      final status = node.myListStatus as MyAnimeListStatus;
      expect(status.status, 'watching');
      expect(status.score, 8);
      expect(status.numEpisodesWatched, 5);
      expect(status.isRewatching, false);
      expect(status.startDate, DateTime(2024, 4, 7));
      expect(status.comments, 'great so far');
      // The node itself also carries the list status (detail pages read it).
      expect(content.myListStatus?.numEpisodesWatched, 5);
    });

    test('a repeating entry maps to watching + isRewatching', () {
      final node = anilistEntryToBaseNode(
          _animeEntry(repeating: true, repeat: 2), 'anime', 'POINT_10');
      final status = node.myListStatus as MyAnimeListStatus;
      expect(status.status, 'watching');
      expect(status.isRewatching, true);
      expect(status.numTimesRewatched, 2);
    });

    test('manga entry yields MangaDetailed + MyMangaListStatus', () {
      final node = anilistEntryToBaseNode(_mangaEntry(), 'manga', 'POINT_100');
      final content = node.content as MangaDetailed;
      expect(content.id, 2);
      expect(content.numChapters, 364);
      expect(content.numVolumes, 41);
      expect(content.mediaType, 'manga');
      expect(content.status, 'finished');

      final status = node.myListStatus as MyMangaListStatus;
      expect(status.status, 'reading');
      expect(status.isRereading, true);
      expect(status.numChaptersRead, 12);
      expect(status.numVolumesRead, 2);
      expect(status.numTimesReread, 1);
      expect(status.score, 8);
    });
  });

  group('AniList profile mapping', () {
    test('viewer statistics become UserProf with status counts', () {
      final prof = anilistUserToUserProf({
        'id': 7027549,
        'name': 'SnegOwo',
        'avatar': {'large': 'https://img.example/avatar.jpg'},
        'createdAt': 1600000000,
        'mediaListOptions': {'scoreFormat': 'POINT_10'},
        'statistics': {
          'anime': {
            'count': 100,
            'meanScore': 82.5,
            'minutesWatched': 2880,
            'episodesWatched': 120,
            'statuses': [
              {'status': 'CURRENT', 'count': 4},
              {'status': 'REPEATING', 'count': 1},
              {'status': 'COMPLETED', 'count': 80},
              {'status': 'PAUSED', 'count': 3},
              {'status': 'DROPPED', 'count': 2},
              {'status': 'PLANNING', 'count': 10},
            ],
          },
          'manga': {
            'count': 20,
            'meanScore': 78,
            'chaptersRead': 500,
            'volumesRead': 60,
            'statuses': [
              {'status': 'CURRENT', 'count': 2},
              {'status': 'COMPLETED', 'count': 15},
              {'status': 'PLANNING', 'count': 3},
            ],
          },
        },
      });

      expect(prof.id, 7027549);
      expect(prof.name, 'SnegOwo');
      expect(prof.picture, 'https://img.example/avatar.jpg');

      final anime = prof.animeStatistics!;
      expect(anime.numItemsWatching, 5); // CURRENT + REPEATING
      expect(anime.numItemsCompleted, 80);
      expect(anime.numItemsOnHold, 3);
      expect(anime.numItemsDropped, 2);
      expect(anime.numItemsPlanToWatch, 10);
      expect(anime.numItems, 100);
      expect(anime.numEpisodes, 120);
      expect(anime.numDaysWatched, 2); // 2880 minutes
      expect(anime.meanScore, 8.25);

      final manga = prof.mangaStatistics!;
      expect(manga.numItemsReading, 2);
      expect(manga.numItemsCompleted, 15);
      expect(manga.numItemsPlanToRead, 3);
      expect(manga.numChapters, 500);
      expect(manga.numVolumes, 60);
      expect(manga.meanScore, 7.8);
    });

    test('empty statistics map to null means, not crashes', () {
      final prof = anilistUserToUserProf({
        'id': 1,
        'name': 'empty',
        'statistics': {
          'anime': {'count': 0, 'meanScore': 0, 'statuses': []},
          'manga': {'count': 0, 'meanScore': 0, 'statuses': []},
        },
      });
      expect(prof.animeStatistics?.meanScore, isNull);
      expect(prof.mangaStatistics?.meanScore, isNull);
    });

    test('statistics with a count but no statuses need the list fallback', () {
      final prof = anilistUserToUserProf({
        'id': 1,
        'name': 'stale',
        'statistics': {
          'anime': {'count': 31, 'meanScore': 0, 'statuses': []},
          'manga': {'count': 0, 'meanScore': 0, 'statuses': []},
        },
      });
      expect(anilistAnimeStatsIncomplete(prof.animeStatistics), isTrue);
      expect(anilistMangaStatsIncomplete(prof.mangaStatistics), isTrue);
    });

    test('consistent statistics do not need the list fallback', () {
      final prof = anilistUserToUserProf({
        'id': 1,
        'name': 'fresh',
        'statistics': {
          'anime': {
            'count': 3,
            'statuses': [
              {'status': 'COMPLETED', 'count': 2},
              {'status': 'CURRENT', 'count': 1},
            ],
          },
          'manga': {
            'count': 1,
            'statuses': [
              {'status': 'PLANNING', 'count': 1},
            ],
          },
        },
      });
      expect(anilistAnimeStatsIncomplete(prof.animeStatistics), isFalse);
      expect(anilistMangaStatsIncomplete(prof.mangaStatistics), isFalse);
    });
  });

  group('AniList entry-derived statistics fallback', () {
    test('two completed anime fill entries/episodes/mean/days', () {
      final first =
          _animeEntry(score: 10, progress: 28, entryStatus: 'COMPLETED');
      final second =
          _animeEntry(score: 7, progress: 26, entryStatus: 'COMPLETED');
      final stats = anilistAnimeStatisticsFromEntries(
          [first, second], 'POINT_10');
      expect(stats.numItems, 2);
      expect(stats.numItemsCompleted, 2);
      expect(stats.numEpisodes, 54);
      expect(stats.meanScore, 8.5);
      // (28 + 26) * 24 minutes / 1440 = 0.9 days
      expect(stats.numDaysWatched, closeTo(0.9, 0.0001));
    });

    test('manga entries sum chapters/volumes and map statuses', () {
      final first = _mangaEntry(); // REPEATING, 12 chapters, 2 volumes
      final second = _mangaEntry();
      second['status'] = 'COMPLETED';
      second['progress'] = 100;
      second['progressVolumes'] = 10;
      second['score'] = 60; // POINT_100 -> 6.0
      second['repeat'] = 0;
      final stats = anilistMangaStatisticsFromEntries(
          [first, second], 'POINT_100');
      expect(stats.numItems, 2);
      expect(stats.numItemsReading, 1);
      expect(stats.numItemsCompleted, 1);
      expect(stats.numChapters, 112);
      expect(stats.numVolumes, 12);
      expect(stats.meanScore, 7.0); // (8.0 + 6.0) / 2
      expect(stats.numTimesReread, 1);
    });
  });

  group('AniList list sorting', () {
    Map<String, dynamic> entry(
        int malId, String title, int score, int updatedAt, int startYear) {
      final e = _animeEntry(score: score, entryStatus: 'COMPLETED');
      e['updatedAt'] = updatedAt;
      final media = e['media'] as Map<String, dynamic>;
      media['id'] = malId;
      media['idMal'] = malId;
      media['title'] = {
        'romaji': title,
        'english': title,
        'native': title,
        'userPreferred': title,
      };
      media['startDate'] = {'year': startYear, 'month': 1, 'day': 1};
      return e;
    }

    final nodes = [
      anilistEntryToBaseNode(entry(1, 'beta', 9, 100, 2020), 'anime', 'POINT_10'),
      anilistEntryToBaseNode(entry(2, 'Alpha', 5, 300, 2010), 'anime', 'POINT_10'),
      anilistEntryToBaseNode(entry(3, 'gamma', 7, 200, 2024), 'anime', 'POINT_10'),
    ];

    List<String> titles(List<BaseNode> list) =>
        list.map((node) => node.content?.title ?? '').toList();

    test('list_score is descending', () {
      expect(titles(sortListNodes(nodes, 'list_score')),
          ['beta', 'gamma', 'Alpha']);
    });

    test('list_updated_at is descending', () {
      expect(titles(sortListNodes(nodes, 'list_updated_at')),
          ['Alpha', 'gamma', 'beta']);
    });

    test('title sort is ascending and case-insensitive', () {
      expect(titles(sortListNodes(nodes, 'anime_title')),
          ['Alpha', 'beta', 'gamma']);
    });

    test('start date is descending', () {
      expect(titles(sortListNodes(nodes, 'anime_start_date')),
          ['gamma', 'beta', 'Alpha']);
    });

    test('unknown sort leaves the order alone', () {
      expect(titles(sortListNodes(nodes, 'something_else')),
          ['beta', 'Alpha', 'gamma']);
    });
  });

group('AniList auth', () {
    test('authorize URL uses the implicit grant and the public client id', () {
      final url = AniListAuth.buildAuthorizeUrl(clientId: '1234');
      final uri = Uri.parse(url);
      expect(uri.host, 'anilist.co');
      expect(uri.path, '/api/v2/oauth/authorize');
      expect(uri.queryParameters['client_id'], '1234');
      expect(uri.queryParameters['response_type'], 'token');
      expect(uri.queryParameters.containsKey('client_secret'), false);
    });

    test('token is read from the redirect fragment', () {
      final response = AniListAuth.authResponseFromCallback(Uri.parse(
          '${CredAniList.redirectUri}#access_token=abc123&token_type=Bearer&expires_in=3600'));
      expect(response, isNotNull);
      expect(response!.accessToken, 'abc123');
      expect(response.tokenType, 'Bearer');
      expect(response.expiresIn, 3600);
      expect(response.refreshToken, isNull);
      expect(response.createdTime, isNotNull);
    });

    test('token is read from query parameters too and missing token is null',
        () {
      final response = AniListAuth.authResponseFromCallback(
          Uri.parse('${CredAniList.redirectUri}?access_token=xyz&expires_in=60'));
      expect(response?.accessToken, 'xyz');
      expect(response?.expiresIn, 60);
      expect(
          AniListAuth.authResponseFromCallback(
              Uri.parse('${CredAniList.redirectUri}#error=access_denied')),
          isNull);
      expect(AniListAuth.authResponseFromCallback(null), isNull);
  });
});

group('AniList list metadata for profile charts', () {
  test('source and studios map to MAL-shaped values', () {
    final node = anilistMediaToMalNodeJson({
      'idMal': 1,
      'title': {'romaji': 'Test'},
      'source': 'LIGHT_NOVEL',
      'studios': {
        'nodes': [
          {'id': 42, 'name': 'A-1 Pictures'},
        ],
      },
    }, 'anime');
    expect(node['source'], 'light_novel');
    expect(node['studios'], [
      {'id': 42, 'name': 'A-1 Pictures'},
    ]);
  });

  test('staff nodes become manga authors', () {
    final node = anilistMediaToMalNodeJson({
      'idMal': 2,
      'title': {'romaji': 'Test Manga'},
      'staff': {
        'nodes': [
          {
            'id': 77,
            'name': {'full': 'Author Name', 'first': 'Author', 'last': 'Name'},
          },
        ],
      },
    }, 'manga');
    expect(node['authors'], [
      {
        'role': 'Story',
        'node': {'id': 77, 'first_name': 'Author Name', 'last_name': ''},
      },
    ]);
  });
});
}
