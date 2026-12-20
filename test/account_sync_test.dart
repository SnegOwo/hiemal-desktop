import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/api/account_sync.dart';
import 'package:hiemal/api/anilist/anilist_user.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/main.dart' as app;
import 'package:hiemal/user/user.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});

Map<String, dynamic> _malNode(int id, String title) => {
      'node': {
        'id': id,
        'title': title,
        'main_picture': {
          'medium': 'https://example.test/m.jpg',
          'large': 'https://example.test/l.jpg',
        },
        'num_episodes': 26,
        'media_type': 'tv',
      },
    };

Map<String, dynamic> _aniEntry(
        int malId, int aniId, String status, num score, int progress, int ts) =>
    {
      'id': aniId + 1000,
      'status': status,
      'score': score,
      'progress': progress,
      'progressVolumes': null,
      'repeat': 0,
      'notes': null,
      'updatedAt': ts,
      'startedAt': null,
      'completedAt': null,
      'media': {
        'id': aniId,
        'idMal': malId,
        'title': {'romaji': 'Title $malId'},
        'coverImage': {'large': 'https://example.test/l.jpg'},
        'format': 'TV',
        'episodes': 26,
        'chapters': null,
        'volumes': null,
        'duration': 24,
        'status': 'FINISHED',
        'meanScore': 80,
        'popularity': 100,
        'isAdult': false,
        'genres': ['Action'],
        'startDate': {'year': 2020, 'month': 1, 'day': 1},
        'endDate': null,
        'siteUrl': 'https://anilist.co/anime/$aniId',
      },
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('first sync merges newest entries and adds one-sided entries', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test');
    final user = User.fromJson({
      'auth_status': AuthStatus.AUTHENTICATED.index,
      'provider': 'anilist',
      'preferences': <String, dynamic>{},
    });
    user.malAuthResponse = AuthResponse(
        accessToken: 'mal-token',
        tokenType: 'Bearer',
        expiresIn: 3600,
        createdTime: DateTime.now());
    user.malAuthValid = true;
    user.anilistAuthResponse = AuthResponse(
        accessToken: 'anilist-token',
        tokenType: 'Bearer',
        expiresIn: 31536000,
        createdTime: DateTime.now());
    user.anilistAuthValid = true;
    app.user = user;
    AniListUser.reset();

    final malWrites = <int>[];
    final aniWrites = <int>[];
    final client = MockClient((request) async {
      final url = request.url.toString();
      if (url.contains('/users/@me/animelist')) {
        return _json({
          'data': [
            {
              ..._malNode(1, 'MAL newer'),
              'list_status': {
                'status': 'watching',
                'score': 8,
                'num_episodes_watched': 5,
                'is_rewatching': false,
                'updated_at': '2026-02-01T00:00:00+00:00',
              },
            },
            {
              ..._malNode(3, 'Only MAL'),
              'list_status': {
                'status': 'completed',
                'score': 7,
                'num_episodes_watched': 26,
                'is_rewatching': false,
                'updated_at': '2026-01-01T00:00:00+00:00',
              },
            },
            {
              ..._malNode(4, 'AniList newer'),
              'list_status': {
                'status': 'watching',
                'score': 4,
                'num_episodes_watched': 1,
                'is_rewatching': false,
                'updated_at': '2026-01-01T00:00:00+00:00',
              },
            },
          ],
          'paging': {},
        });
      }
      if (url.contains('/users/@me/mangalist')) {
        return _json({'data': [], 'paging': {}});
      }
      final putMatch =
          RegExp(r'/anime/(\d+)/my_list_status').firstMatch(url);
      if (request.method == 'PUT' && putMatch != null) {
        malWrites.add(int.parse(putMatch.group(1)!));
        return _json({
          'status': 'completed',
          'score': 7,
          'num_episodes_watched': 26,
        });
      }
      if (url == 'https://graphql.anilist.co') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final query = '${body['query']}';
        final variables = (body['variables'] as Map?) ?? const {};
        if (query.contains('ViewerProfile')) {
          return _json({
            'data': {
              'Viewer': {
                'id': 7027549,
                'name': 'SnegOwo',
                'avatar': {'large': null, 'medium': null},
                'createdAt': 0,
                'mediaListOptions': {'scoreFormat': 'POINT_10'},
                'statistics': {
                  'anime': {
                    'count': 0,
                    'meanScore': 0,
                    'minutesWatched': 0,
                    'episodesWatched': 0,
                    'statuses': []
                  },
                  'manga': {
                    'count': 0,
                    'meanScore': 0,
                    'chaptersRead': 0,
                    'volumesRead': 0,
                    'statuses': []
                  },
                },
              }
            }
          });
        }
        if (query.contains('UserList')) {
          final isManga = variables['type'] == 'MANGA';
          return _json({
            'data': {
              'MediaListCollection': {
                'lists': isManga
                    ? []
                    : [
                        {
                          'entries': [
                            _aniEntry(1, 16498, 'CURRENT', 10, 10, 1700000000),
                            _aniEntry(2, 5114, 'COMPLETED', 7, 26, 1735689600),
                            _aniEntry(4, 21, 'COMPLETED', 9, 26, 1790000000),
                          ],
                        }
                      ],
              }
            }
          });
        }
        if (query.contains('MediaByMalId')) {
          final idMal = (variables['idMal'] as num).toInt();
          return _json({
            'data': {
              'Media': {'id': 50000 + idMal, 'idMal': idMal}
            }
          });
        }
        if (query.contains('PrefetchMediaIds')) {
          final ids = (variables['ids'] as List?) ?? const [];
          return _json({
            'data': {
              'Page': {
                'media': [
                  for (final id in ids)
                    if (id is num) {'id': 50000 + id.toInt(), 'idMal': id.toInt()}
                ]
              }
            }
          });
        }
        if (query.contains('SaveMediaListEntry')) {
          final mediaId = (variables['mediaId'] as num).toInt();
          aniWrites.add(mediaId);
          return _json({
            'data': {
              'SaveMediaListEntry': {
                'id': 900 + mediaId,
                'status': variables['status'],
                'score': variables['score'],
                'progress': variables['progress'],
                'progressVolumes': null,
                'repeat': null,
                'notes': null,
                'updatedAt': 1770000000,
                'startedAt': null,
                'completedAt': null,
              }
            }
          });
        }
        fail('unexpected GraphQL query');
      }
      fail('unexpected request: ${request.method} $url');
    });

    await http.runWithClient(
        () => AccountSync.instance.syncNow(), () => client);
    expect(AccountSync.instance.failed, 0);
    expect(AccountSync.instance.total, 4);
    // MAL's id 1 is newer -> written to AniList. AniList's id 2 is newer ->
    // written to MAL. MAL's id 3 exists only on MAL -> written to AniList.
    // AniList's id 4 is newer than MAL's copy -> written to MAL.
    expect(malWrites..sort(), [2, 4]);
    // id 1 is already on AniList (media id 16498 from the list); id 3 was
        // not, so it was resolved by MediaByMalId to 50003.
    expect(aniWrites..sort(), [16498, 50003]);
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('a 429 during a write waits and retries the same entry', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test');
    final user = User.fromJson({
      'auth_status': AuthStatus.AUTHENTICATED.index,
      'provider': 'anilist',
      'preferences': <String, dynamic>{},
    });
    user.malAuthResponse = AuthResponse(
        accessToken: 'mal-token',
        tokenType: 'Bearer',
        expiresIn: 3600,
        createdTime: DateTime.now());
    user.malAuthValid = true;
    user.anilistAuthResponse = AuthResponse(
        accessToken: 'anilist-token',
        tokenType: 'Bearer',
        expiresIn: 31536000,
        createdTime: DateTime.now());
    user.anilistAuthValid = true;
    app.user = user;
    AniListUser.reset();

    var saveCalls = 0;
    final client = MockClient((request) async {
      final url = request.url.toString();
      if (url.contains('/users/@me/animelist')) {
        return _json({
          'data': [
            {
              ..._malNode(1, 'MAL newer'),
              'list_status': {
                'status': 'watching',
                'score': 9,
                'num_episodes_watched': 5,
                'is_rewatching': false,
                'updated_at': '2026-02-01T00:00:00+00:00',
              },
            },
          ],
          'paging': {},
        });
      }
      if (url.contains('/users/@me/mangalist')) {
        return _json({'data': [], 'paging': {}});
      }
      if (url == 'https://graphql.anilist.co') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final query = '${body['query']}';
        final variables = (body['variables'] as Map?) ?? const {};
        if (query.contains('ViewerProfile')) {
          return _json({
            'data': {
              'Viewer': {
                'id': 7027549,
                'name': 'SnegOwo',
                'avatar': {'large': null, 'medium': null},
                'createdAt': 0,
                'mediaListOptions': {'scoreFormat': 'POINT_10'},
                'statistics': {
                  'anime': {
                    'count': 0,
                    'meanScore': 0,
                    'minutesWatched': 0,
                    'episodesWatched': 0,
                    'statuses': []
                  },
                  'manga': {
                    'count': 0,
                    'meanScore': 0,
                    'chaptersRead': 0,
                    'volumesRead': 0,
                    'statuses': []
                  },
                },
              }
            }
          });
        }
        if (query.contains('UserList')) {
          final isManga = variables['type'] == 'MANGA';
          return _json({
            'data': {
              'MediaListCollection': {
                'lists': isManga
                    ? []
                    : [
                        {
                          'entries': [
                            _aniEntry(1, 16498, 'CURRENT', 8, 5, 1700000000),
                          ],
                        }
                      ],
              }
            }
          });
        }
        if (query.contains('MediaByMalId')) {
          final idMal = (variables['idMal'] as num).toInt();
          return _json({
            'data': {
              'Media': {'id': 50000 + idMal, 'idMal': idMal}
            }
          });
        }
        if (query.contains('PrefetchMediaIds')) {
          final ids = (variables['ids'] as List?) ?? const [];
          return _json({
            'data': {
              'Page': {
                'media': [
                  for (final id in ids)
                    if (id is num) {'id': 50000 + id.toInt(), 'idMal': id.toInt()}
                ]
              }
            }
          });
        }
        if (query.contains('SaveMediaListEntry')) {
          saveCalls++;
          if (saveCalls <= 2) {
            return http.Response('', 429, headers: {'retry-after': '0'});
          }
          return _json({
            'data': {
              'SaveMediaListEntry': {
                'id': 9050001,
                'status': variables['status'],
                'score': variables['score'],
                'progress': variables['progress'],
                'progressVolumes': null,
                'repeat': null,
                'notes': null,
                'updatedAt': 1770000000,
                'startedAt': null,
                'completedAt': null,
              }
            }
          });
        }
        fail('unexpected GraphQL query');
      }
      fail('unexpected request: ${request.method} $url');
    });

    await http.runWithClient(
        () => AccountSync.instance.syncNow(), () => client);
    expect(saveCalls, 3);
    expect(AccountSync.instance.failed, 0);
    expect(AccountSync.instance.done, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('accountSyncDirty'), isFalse);
  }, timeout: const Timeout(Duration(minutes: 1)));
}
