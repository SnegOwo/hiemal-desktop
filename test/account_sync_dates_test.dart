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

/// An AniList that behaves like the real one: save something as completed
/// without a date, and it writes down today.
class _AniList {
  final entries = <int, Map<String, dynamic>>{};
  static const none = {'year': null, 'month': null, 'day': null};

  Map<String, dynamic> get today {
    final now = DateTime.now();
    return {'year': now.year, 'month': now.month, 'day': now.day};
  }

  Object? save(Map variables) {
    final id = (variables['mediaId'] as num).toInt();
    final entry = entries.putIfAbsent(
        id, () => {'startedAt': none, 'completedAt': none, 'score': 0});
    final completes = variables['status'] == 'COMPLETED' &&
        entry['status'] != 'COMPLETED';
    entry.addAll({
      for (final item in variables.entries)
        if (item.key != 'mediaId') '${item.key}': item.value,
      if (completes &&
          (variables['completedAt'] as Map?)?['year'] == null)
        'completedAt': today,
      'updatedAt': DateTime.now().millisecondsSinceEpoch ~/ 1000,
    });
    return {'id': id, ...entry};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _AniList aniList;
  late List<Uri> malWrites;
  final mal = {
    'status': 'completed',
    'score': 10,
    'num_episodes_watched': 20,
    'is_rewatching': false,
    'start_date': '2024-10-31',
    'updated_at': '2024-12-01T00:00:00+00:00',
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
    aniList = _AniList();
    malWrites = [];
  });

  Future<void> sync() => http.runWithClient(
        () => AccountSync.instance.syncNow(),
        () => MockClient((request) async {
          final url = '${request.url}';
          if (request.method == 'PUT') {
            malWrites.add(request.url);
            return _json(mal);
          }
          if (url.contains('/animelist')) {
            return _json({
              'data': [
                {
                  'node': {'id': 7, 'title': 'Seen in 2024'},
                  'list_status': mal,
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
            return _json({
              'data': {'SaveMediaListEntry': aniList.save(variables)}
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
                          for (final item in aniList.entries.entries)
                            {
                              'id': item.key,
                              ...item.value,
                              'media': {'id': item.key, 'idMal': 7},
                            },
                      ],
                    }
                  ],
                }
              }
            });
          }
          if (query.contains('PrefetchMediaIds')) {
            return _json({
              'data': {
                'Page': {
                  'media': [
                    {'id': 70, 'idMal': 7}
                  ]
                }
              }
            });
          }
          return _json({
            'data': {
              'Media': {'id': 70, 'idMal': 7},
              'Viewer': {
                'id': 1,
                'name': 'me',
                'mediaListOptions': {'scoreFormat': 'POINT_10'},
              },
            }
          });
        }),
      );

  test('a finish date nobody knows stays unknown on both sides', () async {
    await sync();
    expect(aniList.entries[70]?['status'], 'COMPLETED');
    expect(aniList.entries[70]?['completedAt'], _AniList.none);
    expect((aniList.entries[70]?['startedAt'] as Map)['year'], 2024);

    await sync();
    expect(malWrites, isEmpty);
  });

  test('a date AniList already made up is not copied to MAL', () async {
    aniList.save({
      'mediaId': 70,
      'status': 'COMPLETED',
      'score': 10,
      'progress': 20,
      'startedAt': {'year': 2024, 'month': 10, 'day': 31},
    });
    expect(aniList.entries[70]?['completedAt'], aniList.today);
    await sync();
    expect(malWrites, isEmpty);
  });
}
