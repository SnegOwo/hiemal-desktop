import 'dart:convert';
import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test');
    CacheManager.cacheDirectoryProvider =
        () async => Directory.systemTemp.createTempSync('hiemal_cache_');
    user = User.fromJson({});
    user.status = AuthStatus.AUTHENTICATED;
    user.authResponse = AuthResponse(
      accessToken: 'a',
      refreshToken: 'r',
      tokenType: 'Bearer',
      expiresIn: 3600,
      createdTime: DateTime.now(),
    );
    user.pref.nsfw = false;
  });

  // MAL drops grey/black entries from a list request with nsfw=0, so a show
  // the user is watching vanishes from their own list (Fool Night).
  test('the user list is fetched with nsfw=1 even with the nsfw pref off',
      () async {
    final urls = <Uri>[];
    await http.runWithClient(
      () => MalUser.getMyContentList(fromCache: false, fields: const []),
      () => MockClient((req) async {
        urls.add(req.url);
        return http.Response(jsonEncode({'data': []}), 200);
      }),
    );

    expect(urls, isNotEmpty);
    expect(urls.first.queryParameters['nsfw'], '1');
  });
}
