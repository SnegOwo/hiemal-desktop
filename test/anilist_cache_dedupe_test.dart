import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/anilist/anilist_user.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/main.dart' as app;
import 'package:hiemal/user/user.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});

Map<String, dynamic> _entry() => {
      'id': 9001,
      'status': 'CURRENT',
      'score': 8,
      'progress': 5,
      'progressVolumes': null,
      'repeat': 0,
      'notes': null,
      'updatedAt': 1700000000,
      'startedAt': null,
      'completedAt': null,
      'media': {
        'id': 2,
        'idMal': 1,
        'title': {'romaji': 'Test', 'english': 'Test', 'native': 'Test'},
        'coverImage': {
          'extraLarge': 'https://example.test/x.jpg',
          'large': 'https://example.test/l.jpg',
          'medium': 'https://example.test/m.jpg',
        },
        'format': 'TV',
        'episodes': 12,
        'chapters': null,
        'volumes': null,
        'duration': 24,
        'status': 'FINISHED',
        'meanScore': 80,
        'averageScore': 80,
        'popularity': 10,
        'isAdult': false,
        'genres': ['Action'],
        'source': 'MANGA',
        'studios': {
          'nodes': [
            {'id': 5, 'name': 'Studio'}
          ]
        },
        'staff': {'nodes': []},
        'startDate': {'year': 2024, 'month': 1, 'day': 1},
        'endDate': null,
        'siteUrl': 'https://anilist.co/anime/2',
      },
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('concurrent list reads share one AniList request', () async {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test');
    final user = User.fromJson({
      'auth_status': AuthStatus.AUTHENTICATED.index,
      'provider': AccountProvider.anilist.name,
      'preferences': <String, dynamic>{},
    });
    user.anilistAuthResponse = AuthResponse(
      accessToken: 'token',
      tokenType: 'Bearer',
      expiresIn: 31536000,
      createdTime: DateTime.now(),
    );
    user.anilistAuthValid = true;
    app.user = user;
    AniListUser.reset();

    var listCalls = 0;
    final client = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final query = '${body['query']}';
      if (query.contains('ViewerProfile')) {
        return _json({
          'data': {
            'Viewer': {
              'id': 1,
              'name': 'Test',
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
        listCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 80));
        return _json({
          'data': {
            'MediaListCollection': {
              'lists': [
                {
                  'entries': [_entry()]
                }
              ]
            }
          }
        });
      }
      fail('unexpected GraphQL query');
    });

    await http.runWithClient(() async {
      final results = await Future.wait([
        AniListUser.getMyContentList(
            category: 'anime', username: '@me', fromCache: false),
        AniListUser.getAllUserList('@me', 'anime', fromCache: false),
      ]);
      expect(results[0].data, hasLength(1));
      expect(results[1].data, hasLength(1));
    }, () => client);
    expect(listCalls, 1);
  });
}
