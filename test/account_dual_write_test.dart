import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/anilist/anilist_user.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/main.dart' as app;
import 'package:hiemal/user/user.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});

Map<String, dynamic> _viewerJson() => {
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
    };

/// Which title AniList was last told to change.
Object? _changed;

MockClient _client(List<String> calls, {List<String>? auth}) =>
    MockClient((request) async {
      if (auth != null) {
        auth.add(
            '${request.method} ${request.url.host} ${request.headers['authorization']}');
      }
      final url = request.url.toString();
      if (request.method == 'PUT' &&
          url.contains('/anime/1/my_list_status')) {
        calls.add('mal-write');
        return _json({
          'status': 'watching',
          'score': 8,
          'num_episodes_watched': 5,
        });
      }
      if (url == 'https://graphql.anilist.co') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final query = '${body['query']}';
        final variables = (body['variables'] as Map?) ?? const {};
        if (query.contains('ViewerProfile')) return _json(_viewerJson());
        if (query.contains('MediaByMalId')) {
          return _json({
            'data': {
              'Media': {'id': 16498, 'idMal': 1}
            }
          });
        }
        if (query.contains('SaveMediaListEntry')) {
          calls.add('anilist-write');
          _changed = variables['mediaId'];
          return _json({
            'data': {
              'SaveMediaListEntry': {
                'id': 99,
                'status': variables['status'],
                'score': variables['score'],
                'progress': variables['progress'],
                'progressVolumes': variables['progressVolumes'],
                'repeat': variables['repeat'],
                'notes': variables['notes'],
                'updatedAt': 1700000000,
                'startedAt': variables['startedAt'],
                'completedAt': variables['completedAt'],
              }
            }
          });
        }
        fail('unexpected GraphQL query');
      }
      fail('unexpected request: ${request.method} $url');
    });

void main() {
  setUp(() {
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
      refreshToken: 'mal-refresh',
      createdTime: DateTime.now(),
    );
    user.malAuthValid = true;
    user.anilistAuthResponse = AuthResponse(
      accessToken: 'anilist-token',
      tokenType: 'Bearer',
      expiresIn: 31536000,
      createdTime: DateTime.now(),
    );
    user.anilistAuthValid = true;
    app.user = user;
    AniListUser.reset();
  });

  test('a title that is only on AniList is changed there, and only there',
      () async {
    final calls = <String>[];
    await http.runWithClient(
        () => MalUser.updateMyAnimeListStatus(-105398,
            status: 'watching', numEpisodesWatched: 5),
        () => _client(calls));
    expect(calls, ['anilist-write']);
    expect(_changed, 105398);
  });

  test('an edit with both accounts connected writes to both', () async {
    final calls = <String>[];
    final auth = <String>[];
    final saved = await http.runWithClient(
      () => MalUser.updateMyAnimeListStatus(1,
          status: 'watching', score: 8, numEpisodesWatched: 5),
      () => _client(calls, auth: auth),
    );
    expect(calls, containsAll(['mal-write', 'anilist-write']));
    expect(auth, contains('PUT api.myanimelist.net Bearer mal-token'));
    expect(auth, contains('POST graphql.anilist.co Bearer anilist-token'));
    expect(saved, isNotNull);
    expect(saved!.status, 'watching');
    expect(saved.score, 8);
    expect(saved.numEpisodesWatched, 5);
  });

  test('sync off writes only the active account', () async {
    app.user.syncBothAccounts = false;
    final calls = <String>[];
    await http.runWithClient(
      () => MalUser.updateMyAnimeListStatus(1,
          status: 'watching', score: 8, numEpisodesWatched: 5),
      () => _client(calls),
    );
    expect(calls, ['anilist-write']);
  });

  test('active MAL still mirrors the edit to AniList', () async {
    app.user.provider = AccountProvider.mal;
    final calls = <String>[];
    final saved = await http.runWithClient(
      () => MalUser.updateMyAnimeListStatus(1,
          status: 'watching', score: 8, numEpisodesWatched: 5),
      () => _client(calls),
    );
    expect(calls, containsAll(['mal-write', 'anilist-write']));
    expect(saved, isNotNull);
  });
}
