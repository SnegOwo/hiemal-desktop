import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_mal_sync.dart';
import 'package:hiemal/util/local_profile_service.dart';

const _chosenKey = 'hiemal_local_chosen';

void _useTmpDocs(String path) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => path,
  );
}

/// Fresh tmp docs + empty on-disk library, then a fresh local profile.
/// (The service is a singleton: seeding library.json is what resets its
/// in-memory library between tests.)
Future<Directory> _freshLocalProfile() async {
  final tmp = await Directory.systemTemp.createTemp('hiemal_sync_');
  _useTmpDocs(tmp.path);
  final dir = Directory('${tmp.path}/hiemal')..createSync(recursive: true);
  File('${dir.path}/library.json')
      .writeAsStringSync('{"schema":1,"watched":{}}');
  SharedPreferences.setMockInitialValues({});
  CacheManager.pref = await SharedPreferences.getInstance();
  await LocalProfileService.i.load();
  await LocalProfileService.i.createProfile(name: 'syncer');
  return tmp;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nMAL_CLIENT_SECRET=secret',
    );
    user = User.fromJson({});
    user.status = AuthStatus.AUTHENTICATED;
    user.authResponse = AuthResponse(
      accessToken: 'tok',
      tokenType: 'Bearer',
      expiresIn: 3600,
      createdTime: DateTime.now(),
    );
  });

  // Runs first, before any test creates a profile in this isolate.
  test('disconnect with no local profile does not set the local flag',
      () async {
    final tmp = await Directory.systemTemp.createTemp('hiemal_sync_none_');
    _useTmpDocs(tmp.path);
    SharedPreferences.setMockInitialValues({});
    CacheManager.pref = await SharedPreferences.getInstance();
    await LocalProfileService.i.load();
    expect(LocalProfileService.i.hasProfile, isFalse);

    await MalAuth.signOut();

    expect(LocalProfileService.i.choseLocal, isFalse);
    // Nothing persisted: the flag was never set to true for this user.
    expect(
        (await SharedPreferences.getInstance()).getBool(_chosenKey),
        isNot(isTrue));
  });

  test('pushes entries with correct bodies, backs up, clears flag', () async {
    final tmp = await _freshLocalProfile();
    await LocalProfileService.i
        .recordWatched(11, 'A', episodes: 3, status: 'watching', score: 8);
    await LocalProfileService.i.recordWatched(12, 'B', episodes: 12);

    final requests = <http.Request>[];
    final result = await http.runWithClient(
      () => LocalMalSync.syncLocalToMal(),
      () => MockClient((req) async {
        requests.add(req);
        return http.Response('{}', 200);
      }),
    );

    expect(result.pushed, 2);
    expect(result.failed, 0);
    expect(requests, hasLength(2));

    final a = requests.firstWhere((r) => r.url.path.contains('/anime/11/'));
    expect(a.method, 'PUT');
    expect(a.url.path, '/v2/anime/11/my_list_status');
    expect(a.headers['Authorization'], 'Bearer tok');
    expect(Uri.splitQueryString(a.body), {
      'status': 'watching',
      'score': '8',
      'num_watched_episodes': '3',
    });

    // No stored status -> local 'watched' maps to MAL 'completed';
    // score 0 is omitted.
    final b = requests.firstWhere((r) => r.url.path.contains('/anime/12/'));
    expect(Uri.splitQueryString(b.body), {
      'status': 'completed',
      'num_watched_episodes': '12',
    });

    // Flag cleared (in memory + persisted), local files intact.
    expect(LocalProfileService.i.choseLocal, isFalse);
    expect(LocalProfileService.i.useLocal, isFalse);
    expect(
        (await SharedPreferences.getInstance()).getBool(_chosenKey), isFalse);
    expect(LocalProfileService.i.watchedCount, 2);
    final folder = Directory('${tmp.path}/hiemal');
    expect(File('${folder.path}/library.json').existsSync(), isTrue);
    final backup =
        File('${folder.path}/hiemal_local_profile.json').readAsStringSync();
    expect((jsonDecode(backup) as Map)['watched'], contains('11'));
    expect((jsonDecode(backup) as Map)['watched'], contains('12'));
  });

  test('partial failure still pushes the rest and clears the flag', () async {
    await _freshLocalProfile();
    await LocalProfileService.i
        .recordWatched(21, 'A', episodes: 1, status: 'watching');
    await LocalProfileService.i
        .recordWatched(22, 'B', episodes: 2, status: 'completed', score: 5);

    final result = await http.runWithClient(
      () => LocalMalSync.syncLocalToMal(),
      () => MockClient((req) async =>
          http.Response('{}', req.url.path.contains('/anime/22/') ? 500 : 200)),
    );

    expect(result.pushed, 1);
    expect(result.failed, 1);
    expect(LocalProfileService.i.choseLocal, isFalse);
  });

  test('all entries failing keeps the local flag', () async {
    await _freshLocalProfile();
    await LocalProfileService.i.recordWatched(31, 'A', episodes: 1);
    await LocalProfileService.i.recordWatched(32, 'B', episodes: 1);

    final result = await http.runWithClient(
      () => LocalMalSync.syncLocalToMal(),
      () => MockClient((_) async => http.Response('{}', 500)),
    );

    expect(result.pushed, 0);
    expect(result.failed, 2);
    expect(LocalProfileService.i.choseLocal, isTrue);
    expect(LocalProfileService.i.useLocal, isTrue);
    expect((await SharedPreferences.getInstance()).getBool(_chosenKey), isTrue);
  });

  // Regression (real phone): sync is only called after MAL auth succeeds,
  // so an empty library must still clear the flag — otherwise every
  // useLocal gate keeps showing the local profile despite a valid login.
  test('empty local library clears the flag, pushes nothing', () async {
    final tmp = await _freshLocalProfile();
    var calls = 0;
    final result = await http.runWithClient(
      () => LocalMalSync.syncLocalToMal(),
      () => MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      }),
    );

    expect(result.total, 0);
    expect(calls, 0);
    expect(LocalProfileService.i.choseLocal, isFalse);
    expect(LocalProfileService.i.useLocal, isFalse);
    expect((await SharedPreferences.getInstance()).getBool(_chosenKey),
        isFalse);
    // Local files stay on disk (disconnect restores local mode).
    expect(File('${tmp.path}/hiemal/profile.json').existsSync(), isTrue);
    expect(File('${tmp.path}/hiemal/library.json').existsSync(), isTrue);
  });

  test('MAL auth success (mock exchange) + empty library clears the flag',
      () async {
    final tmp = await _freshLocalProfile();
    expect(LocalProfileService.i.useLocal, isTrue);
    expect(LocalProfileService.i.watchedCount, 0);
    user.status = AuthStatus.UNAUTHENTICATED;

    final ok = await http.runWithClient(
      () => MalAuth.onCodeReceived('code-1', 'verifier-1'),
      () => MockClient((req) async {
        expect(req.url, Uri.parse(CredMal.otokenEndPoint));
        return http.Response(
          jsonEncode({
            'access_token': 'new-access',
            'refresh_token': 'new-refresh',
            'token_type': 'Bearer',
            'expires_in': 3600,
          }),
          200,
        );
      }),
    );

    expect(ok, isTrue);
    expect(user.status, AuthStatus.AUTHENTICATED);
    expect(user.authResponse?.accessToken, 'new-access');
    // Flag cleared: useLocal gates now fall through to the MAL profile.
    expect(LocalProfileService.i.choseLocal, isFalse);
    expect(LocalProfileService.i.useLocal, isFalse);
    expect(File('${tmp.path}/hiemal/profile.json').existsSync(), isTrue);
  });

  test('createProfile rejects empty/whitespace names, trims valid ones',
      () async {
    // Singleton service: start from a known profile (order-independent).
    await _freshLocalProfile();
    expect(LocalProfileService.i.profile?['name'], 'syncer');

    await LocalProfileService.i.createProfile(name: '');
    expect(LocalProfileService.i.profile?['name'], 'syncer');
    await LocalProfileService.i.createProfile(name: '   ');
    expect(LocalProfileService.i.profile?['name'], 'syncer');

    await LocalProfileService.i.createProfile(name: '  ada  ');
    expect(LocalProfileService.i.profile?['name'], 'ada');
    expect(LocalProfileService.i.useLocal, isTrue);
  });

  test('disconnect after sync restores local mode with data intact', () async {
    final tmp = await _freshLocalProfile();
    await LocalProfileService.i
        .recordWatched(41, 'A', episodes: 4, status: 'watching', score: 7);

    final result = await http.runWithClient(
      () => LocalMalSync.syncLocalToMal(),
      () => MockClient((_) async => http.Response('{}', 200)),
    );
    expect(result.pushed, 1);
    expect(LocalProfileService.i.choseLocal, isFalse);

    await MalAuth.signOut();

    expect(user.status, AuthStatus.UNAUTHENTICATED);
    expect(LocalProfileService.i.choseLocal, isTrue);
    expect(LocalProfileService.i.useLocal, isTrue);
    expect((await SharedPreferences.getInstance()).getBool(_chosenKey), isTrue);
    expect(LocalProfileService.i.watchedCount, 1);
    expect(File('${tmp.path}/hiemal/library.json').existsSync(), isTrue);
    expect(File('${tmp.path}/hiemal/profile.json').existsSync(), isTrue);
  });
}
