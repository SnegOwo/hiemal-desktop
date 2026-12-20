import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/api/anilist/anilist_user.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/api/made_up_dates.dart';
import 'package:hiemal/main.dart' as app;
import 'package:hiemal/user/user.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});

Map<String, int?> _fuzzy(String? date) {
  final parts = date?.split('-').map(int.parse).toList();
  return {'year': parts?[0], 'month': parts?[1], 'day': parts?[2]};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const synced = '2026-12-20';
  final wrote = DateTime.utc(2026, 12, 20, 19).millisecondsSinceEpoch ~/ 1000;

  // id: (finish date, when MyAnimeList was last changed)
  final list = <int, (String?, String)>{
    for (var id = 1; id <= 6; id++) id: (synced, '2026-12-20T20:00:00+00:00'),
    // Typed in by hand that same day, before the sync.
    20: (synced, '2026-12-20T10:00:00+00:00'),
    // A real one from another year.
    21: ('2025-03-28', '2026-12-20T20:00:00+00:00'),
  };

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test');
    AuthResponse token() => AuthResponse(
        accessToken: 'token',
        tokenType: 'Bearer',
        expiresIn: 31536000,
        createdTime: DateTime.now());
    app.user = User.fromJson({
      'auth_status': AuthStatus.AUTHENTICATED.index,
      'provider': 'mal',
      'preferences': <String, dynamic>{},
    })
      ..malAuthResponse = token()
      ..malAuthValid = true
      ..anilistAuthResponse = token()
      ..anilistAuthValid = true;
    AniListUser.reset();
  });

  Future<T> withLists<T>(Future<T> Function() body,
          {required List<String> malWrites, required List<Map> aniWrites}) =>
      http.runWithClient(
        body,
        () => MockClient((request) async {
          final url = '${request.url}';
          if (request.method == 'PUT') {
            malWrites.add('${request.url.pathSegments} ${request.body}');
            return _json({'status': 'completed', 'score': 9});
          }
          if (url.contains('/animelist')) {
            return _json({
              'data': [
                for (final item in list.entries)
                  {
                    'node': {'id': item.key, 'title': 'Show ${item.key}'},
                    'list_status': {
                      'status': 'completed',
                      'score': 9,
                      'num_episodes_watched': 12,
                      'finish_date': item.value.$1,
                      'updated_at': item.value.$2,
                    },
                  }
              ],
              'paging': {},
            });
          }
          if (url.contains('/mangalist')) {
            return _json({'data': [], 'paging': {}});
          }
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final query = '${body['query']}';
          final variables = (body['variables'] as Map?) ?? const {};
          if (query.contains('SaveMediaListEntry')) {
            aniWrites.add(variables);
            return _json({
              'data': {
                'SaveMediaListEntry': {
                  'id': 1,
                  'status': 'COMPLETED',
                  'completedAt': variables['completedAt'],
                }
              }
            });
          }
          if (query.contains('UserList')) {
            return _json({
              'data': {
                'MediaListCollection': {
                  'lists': [
                    {
                      'entries': [
                        if (variables['type'] != 'MANGA')
                          for (final item in list.entries)
                            {
                              'id': item.key,
                              'status': 'COMPLETED',
                              'updatedAt': wrote,
                              'completedAt': _fuzzy(item.value.$1),
                              'media': {
                                'id': item.key + 100,
                                'idMal': item.key,
                              },
                            },
                      ],
                    }
                  ],
                }
              }
            });
          }
          return _json({
            'data': {
              'Media': {
                'id': ((variables['idMal'] as num?) ?? 0).toInt() + 100,
                'idMal': variables['idMal'],
              },
              'Viewer': {
                'id': 1,
                'name': 'me',
                'mediaListOptions': {'scoreFormat': 'POINT_10'},
              },
            }
          });
        }),
      );

  test('finds what sync made up and leaves real dates alone', () async {
    final found =
        await withLists(MadeUpDates.find, malWrites: [], aniWrites: []);
    expect(found.map((it) => it.malId), [1, 2, 3, 4, 5, 6]);
  });

  test('removing one touches its finish date and nothing else', () async {
    final mal = <String>[];
    final ani = <Map>[];
    final gone = await withLists(
        () => MadeUpDates.remove(
            MadeUpDate('anime', 3, 'Show 3', DateTime(2026, 12, 20))),
        malWrites: mal,
        aniWrites: ani);
    expect(gone, isTrue);
    expect(mal.single, contains('3'));
    expect(mal.single, endsWith('finish_date='));
    expect(ani.single, {
      'mediaId': 103,
      'completedAt': {'year': null, 'month': null, 'day': null},
    });
  });
}
