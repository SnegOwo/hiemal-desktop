import 'dart:convert';

import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nMAL_CLIENT_SECRET=secret',
    );
    user = User.fromJson({});
    user.status = AuthStatus.AUTHENTICATED;
    user.authResponse = AuthResponse(
      accessToken: 'old-access',
      refreshToken: 'old-refresh',
      tokenType: 'Bearer',
      expiresIn: 1,
      createdTime: DateTime(2020),
    );
  });

  test('a rejected refresh drops to signed-out but keeps the tokens', () async {
    await http.runWithClient(
      () => MalAuth.refreshToken(),
      () => MockClient((_) async => http.Response(
            jsonEncode({'error': 'invalid_grant'}),
            400,
          )),
    );

    // Tokens are kept (a transient failure must not destroy them)...
    expect(user.authResponse?.accessToken, 'old-access');
    expect(user.authResponse?.refreshToken, 'old-refresh');
    // ...but a dead grant no longer counts as signed in.
    expect(user.status, AuthStatus.UNAUTHENTICATED);
  });

  test('a successful refresh replaces the tokens', () async {
    String? sentBody;
    Uri? sentUrl;
    await http.runWithClient(
      () => MalAuth.refreshToken(),
      () => MockClient((req) async {
        sentUrl = req.url;
        sentBody = req.body;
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

    expect(user.authResponse?.accessToken, 'new-access');
    expect(user.authResponse?.refreshToken, 'new-refresh');
    expect(sentUrl.toString(), CredMal.otokenEndPoint);
    final body = Uri.splitQueryString(sentBody!);
    expect(body['grant_type'], 'refresh_token');
    expect(body['refresh_token'], 'old-refresh');
    expect(body['redirect_uri'], CredMal.registeredRedirectUri);
    expect(body['client_id'], 'test');
    expect(body['client_secret'], 'secret');
  });

  test('public client refresh sends client_id and no secret', () async {
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test');
    String? sentBody;
    Uri? sentUrl;
    await http.runWithClient(
      () => MalAuth.refreshToken(),
      () => MockClient((req) async {
        sentUrl = req.url;
        sentBody = req.body;
        return http.Response(
          jsonEncode({
            'access_token': 'direct-access',
            'refresh_token': 'direct-refresh',
            'token_type': 'Bearer',
            'expires_in': 3600,
          }),
          200,
        );
      }),
    );

    expect(sentUrl.toString(), CredMal.otokenEndPoint);
    final body = Uri.splitQueryString(sentBody!);
    expect(body['client_id'], 'test');
    expect(body.containsKey('client_secret'), isFalse);
    expect(user.authResponse?.accessToken, 'direct-access');
  });

  test('concurrent refreshes send a single request', () async {
    var requests = 0;
    await http.runWithClient(
      () => Future.wait([MalAuth.refreshToken(), MalAuth.refreshToken()]),
      () => MockClient((_) async {
        requests++;
        await Future<void>.delayed(const Duration(milliseconds: 50));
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

    expect(requests, 1);
  });
}
