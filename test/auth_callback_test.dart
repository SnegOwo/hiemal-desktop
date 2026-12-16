import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nMAL_CLIENT_SECRET=secret',
    );
    user = User.fromJson({});
    user.status = AuthStatus.UNAUTHENTICATED;
    await CacheManager.instance.setValue('cc', 'verifier-123');
  });

  group('redirect URI consistency', () {
    test('mobile redirect URI is scheme://host', () {
      expect(CredMal.mobileRedirectScheme, 'com.sneg.hiemal');
      expect(CredMal.mobileRedirectHost, 'login-callback');
      expect(
        CredMal.mobileRedirectUri,
        '${CredMal.mobileRedirectScheme}://${CredMal.mobileRedirectHost}',
      );
      expect(CredMal.mobileRedirectUri, 'com.sneg.hiemal://login-callback');
    });

    test('AndroidManifest registers the callback for that URI', () {
      final manifestFile = File('android/app/src/main/AndroidManifest.xml');
      // Android lives in the sibling repo (SnegOwo/hiemal).
      if (!manifestFile.existsSync()) return;
      final manifest = manifestFile.readAsStringSync();
      // Mobile returns via the MainActivity deep link, not
      // flutter_web_auth_2's CallbackActivity (it drops the code when no
      // authenticate() call is pending).
      expect(
        manifest,
        isNot(contains('com.linusu.flutter_web_auth_2.CallbackActivity')),
      );
      expect(manifest,
          contains('android:scheme="${CredMal.mobileRedirectScheme}"'));
      expect(
          manifest, contains('android:host="${CredMal.mobileRedirectHost}"'));
    });

    test('iOS Info.plist registers the callback URL scheme', () {
      final plistFile = File('ios/Runner/Info.plist');
      // iOS lives in the sibling repo (SnegOwo/hiemal).
      if (!plistFile.existsSync()) return;
      final plist = plistFile.readAsStringSync();
      expect(plist, contains(CredMal.mobileRedirectScheme));
    });

    test('authorize URL carries the same redirect_uri as token exchange', () {
      final uri = Uri.parse(MalAuth.buildAuthorizeUrl('challenge-1',
          redirectUri: CredMal.mobileRedirectUri));
      expect(uri.queryParameters['response_type'], 'code');
      expect(uri.queryParameters['code_challenge'], 'challenge-1');
      expect(uri.queryParameters['redirect_uri'], CredMal.mobileRedirectUri);
    });

    test('the two MAL-panel redirect URIs are localhost and the scheme', () {
      // Both lines stay registered in the panel: localhost for
      // desktop/web, the custom scheme for mobile (primary there).
      expect(CredMal.registeredRedirectUri, 'http://localhost:8585/callback');
      expect(CredMal.mobileRedirectUri, 'com.sneg.hiemal://login-callback');
      // This test host is not Android/iOS, so the platform primary is
      // the localhost URI.
      expect(CredMal.redirectUri, CredMal.registeredRedirectUri);
    });

    test('authorize URL golden (exact string, mobile scheme)', () {
      expect(
        MalAuth.buildAuthorizeUrl('challenge-1',
            redirectUri: CredMal.mobileRedirectUri),
        'https://myanimelist.net/v1/oauth2/authorize'
        '?response_type=code&client_id=test&code_challenge=challenge-1'
        '&code_challenge_method=plain&state=OAuthLogin'
        '&redirect_uri=com.sneg.hiemal%3A%2F%2Flogin-callback',
      );
    });

    test('authorize URL params are exact for MAL', () {
      final url = MalAuth.buildAuthorizeUrl('challenge-1',
          redirectUri: CredMal.mobileRedirectUri);
      final uri = Uri.parse(url);
      expect(uri.scheme, 'https');
      expect(uri.host, 'myanimelist.net');
      expect(uri.path, '/v1/oauth2/authorize');
      expect(uri.queryParameters['response_type'], 'code');
      expect(uri.queryParameters['client_id'], 'test');
      expect(uri.queryParameters['redirect_uri'], CredMal.mobileRedirectUri);
      expect(uri.queryParameters['state'], 'OAuthLogin');
      // MAL docs: code_challenge_method is optional, defaults to
      // `plain` (the only supported method) and shown in the step-2
      // example. Only the pre-login redirect was probe-verified,
      // never the consent POST.
      expect(uri.queryParameters['code_challenge_method'], 'plain');
      // redirect_uri must arrive percent-encoded exactly once.
      expect(
        url,
        contains(
            'redirect_uri=${Uri.encodeQueryComponent(CredMal.mobileRedirectUri)}'),
      );
    });
  });

  group('missing credentials', () {
    test('absent env keys: bundled public id, no secrets, never "null"', () {
      dotenv.testLoad(fileInput: '');
      // clientId falls back to the shipped public app id (not a secret).
      expect(CredMal.clientId, CredMal.bundledClientId);
      expect(CredMal.bundledClientId, isNotEmpty);
      expect(CredMal.apiSecret, '');
    });
  });

  group('auth code parsing', () {
    test('code is read from the mobile callback URI', () {
      final uri = Uri.parse(
        '${CredMal.mobileRedirectUri}?code=abc123&state=OAuthLogin',
      );
      expect(MalAuth.authCodeFrom(uri), 'abc123');
    });

    test('missing code or URI yields null', () {
      expect(
          MalAuth.authCodeFrom(Uri.parse(CredMal.mobileRedirectUri)), isNull);
      expect(MalAuth.authCodeFrom(null), isNull);
    });

    test('external-browser deep link returns the code', () {
      final uri = Uri.parse('${CredMal.mobileRedirectUri}?code=xyz789');
      expect(MalAuth.authCodeFrom(uri), 'xyz789');
    });

    test('an error callback yields no code', () {
      final uri = Uri.parse(
        '${CredMal.mobileRedirectUri}?error=access_denied&state=OAuthLogin',
      );
      expect(MalAuth.authCodeFrom(uri), isNull);
    });
  });

  test('a callback code exchanges for tokens with matching redirect_uri',
      () async {
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test');
    String? sentBody;
    Uri? sentUrl;
    final ok = await http.runWithClient(
      () => MalAuth.checkIfSignIn(
        Uri.parse('${CredMal.mobileRedirectUri}?code=abc123&state=OAuthLogin'),
      ),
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

    expect(ok, isTrue);
    expect(user.status, AuthStatus.AUTHENTICATED);
    expect(user.authResponse?.accessToken, 'new-access');
    final body = Uri.splitQueryString(sentBody!);
    expect(body['grant_type'], 'authorization_code');
    expect(body['code'], 'abc123');
    expect(body['code_verifier'], 'verifier-123');
    // Inferred from the scheme callback, not the desktop default.
    expect(body['redirect_uri'], CredMal.mobileRedirectUri);
    // Public client: direct exchange, authenticated by client_id alone.
    expect(sentUrl.toString(), CredMal.otokenEndPoint);
    expect(body['client_id'], 'test');
    expect(body.containsKey('client_secret'), isFalse);
  });

  test('a configured secret (BYO web app) is still sent', () async {
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nMAL_CLIENT_SECRET=secret',
    );
    String? sentBody;
    Uri? sentUrl;
    final ok = await http.runWithClient(
      () => MalAuth.checkIfSignIn(
        Uri.parse('${CredMal.mobileRedirectUri}?code=direct123'),
      ),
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

    expect(ok, isTrue);
    expect(sentUrl.toString(), CredMal.otokenEndPoint);
    final body = Uri.splitQueryString(sentBody!);
    expect(body['client_id'], 'test');
    expect(body['client_secret'], 'secret');
  });

  test('a rejected code exchange does not authenticate', () async {
    final ok = await http.runWithClient(
      () => MalAuth.checkIfSignIn(
        Uri.parse('${CredMal.mobileRedirectUri}?code=abc123'),
      ),
      () => MockClient((_) async => http.Response(
            jsonEncode({'error': 'invalid_grant'}),
            400,
          )),
    );

    expect(ok, isFalse);
    expect(user.status, AuthStatus.UNAUTHENTICATED);
    expect(user.authResponse?.accessToken, isNull);
  });

  test('warm-start route rewritten to /?code=... still yields the code', () {
    // WidgetsApp.didPushRouteInformation drops scheme/host for deep links
    // delivered while the app is alive, keeping only path + query.
    expect(
      MalAuth.authCodeFrom(Uri.parse('/?code=warm123&state=OAuthLogin')),
      'warm123',
    );
  });

  test('warm-start callback exchanges with the stored redirect_uri', () async {
    // Scheme/host stripped by the warm route rewrite, so the exchange
    // must use the redirect_uri persisted when sign-in started.
    await CacheManager.instance
        .setValue('redirect_uri', CredMal.mobileRedirectUri);
    String? sentBody;
    final ok = await http.runWithClient(
      () => MalAuth.checkIfSignIn(Uri.parse('/?code=warm999&state=OAuthLogin')),
      () => MockClient((req) async {
        sentBody = req.body;
        return http.Response(
          jsonEncode({
            'access_token': 'warm-access',
            'refresh_token': 'warm-refresh',
            'token_type': 'Bearer',
            'expires_in': 3600,
          }),
          200,
        );
      }),
    );

    expect(ok, isTrue);
    final body = Uri.splitQueryString(sentBody!);
    expect(body['code'], 'warm999');
    expect(body['code_verifier'], 'verifier-123');
    expect(body['redirect_uri'], CredMal.mobileRedirectUri);
  });

  test('stored verifier survives a cold start (fresh prefs handle)', () async {
    await CacheManager.instance.setValue('cc', 'cold-verifier');
    CacheManager.pref = null; // simulate a new process reading from disk
    expect(await CacheManager.instance.getValue('cc'), 'cold-verifier');
  });

  test('same code delivered twice (concurrently, then again) exchanges once',
      () async {
    var requests = 0;
    final uri = Uri.parse('${CredMal.mobileRedirectUri}?code=dedupe123');
    final results = await http.runWithClient(
      () async {
        final pair = await Future.wait([
          MalAuth.checkIfSignIn(uri),
          MalAuth.checkIfSignIn(uri),
        ]);
        // Re-delivery after success (route rebuild) must not re-exchange.
        final again = await MalAuth.checkIfSignIn(uri);
        return [...pair, again];
      },
      () => MockClient((_) async {
        requests++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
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

    expect(results, [isTrue, isTrue, isTrue]);
    expect(requests, 1);
    expect(user.status, AuthStatus.AUTHENTICATED);
  });

  test('a callback code with no stored verifier makes no exchange', () async {
    await (CacheManager.pref ?? await SharedPreferences.getInstance())
        .remove('cc');
    var requests = 0;
    final ok = await http.runWithClient(
      () => MalAuth.checkIfSignIn(
        Uri.parse('${CredMal.mobileRedirectUri}?code=novar123'),
      ),
      () => MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      }),
    );

    expect(ok, isFalse);
    expect(requests, 0);
    expect(user.status, AuthStatus.UNAUTHENTICATED);
  });

  test('a localhost callback still exchanges with the registered URI',
      () async {
    // Desktop/web (and any manually pasted debug callback) inference.
    String? sentBody;
    final ok = await http.runWithClient(
      () => MalAuth.checkIfSignIn(
        Uri.parse('http://localhost:8585/callback?code=local123'),
      ),
      () => MockClient((req) async {
        sentBody = req.body;
        return http.Response(
          jsonEncode({
            'access_token': 'local-access',
            'refresh_token': 'local-refresh',
            'token_type': 'Bearer',
            'expires_in': 3600,
          }),
          200,
        );
      }),
    );

    expect(ok, isTrue);
    final body = Uri.splitQueryString(sentBody!);
    expect(body['code'], 'local123');
    expect(body['redirect_uri'], CredMal.registeredRedirectUri);
  });

  test('cold-start scheme callback exchanges with the persisted verifier',
      () async {
    await CacheManager.instance.setValue('cc', 'cold-verifier-999');
    CacheManager.pref = null; // simulate a new process reading from disk
    String? sentBody;
    final ok = await http.runWithClient(
      () => MalAuth.checkIfSignIn(
        Uri.parse('${CredMal.mobileRedirectUri}?code=coldcode999'),
      ),
      () => MockClient((req) async {
        sentBody = req.body;
        return http.Response(
          jsonEncode({
            'access_token': 'cold-access',
            'refresh_token': 'cold-refresh',
            'token_type': 'Bearer',
            'expires_in': 3600,
          }),
          200,
        );
      }),
    );

    expect(ok, isTrue);
    expect(user.status, AuthStatus.AUTHENTICATED);
    final body = Uri.splitQueryString(sentBody!);
    expect(body['code'], 'coldcode999');
    expect(body['code_verifier'], 'cold-verifier-999');
    expect(body['redirect_uri'], CredMal.mobileRedirectUri);
  });

  test('a URI without a code makes no exchange', () async {
    var requests = 0;
    final ok = await http.runWithClient(
      () => MalAuth.checkIfSignIn(Uri.parse(CredMal.mobileRedirectUri)),
      () => MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      }),
    );

    expect(ok, isFalse);
    expect(requests, 0);
  });

  group('sign-in attempt guard reset (dead Connect button regression)', () {
    test('a failed attempt releases the guard; the next attempt runs',
        () async {
      final failed = await MalAuth.runSignInAttempt(() async {
        throw StateError('browser launch failed');
      });
      expect(failed, isFalse);
      expect(MalAuth.signInInFlight, isFalse);
      expect(user.status, AuthStatus.UNAUTHENTICATED);

      final retried = await MalAuth.runSignInAttempt(() async {
        user.status = AuthStatus.AUTHENTICATED;
      });
      expect(retried, isTrue);
      expect(MalAuth.signInInFlight, isFalse);
      expect(user.status, AuthStatus.AUTHENTICATED);
    });

    test('a second tap cancels a stuck attempt, then a retry works', () async {
      // First attempt stuck waiting in the browser.
      final first = MalAuth.runSignInAttempt(() async {
        await MalAuth.signInCancelSignal;
      });
      expect(MalAuth.signInInFlight, isTrue);
      expect(user.status, AuthStatus.INPROGRESS);

      // Second tap: cancels the stuck attempt instead of being ignored.
      final second = await MalAuth.runSignInAttempt(() async {});
      expect(second, isFalse);
      expect(await first, isFalse);
      expect(MalAuth.signInInFlight, isFalse);
      expect(user.status, AuthStatus.UNAUTHENTICATED);

      // Third tap starts a fresh attempt without an app restart.
      final third = await MalAuth.runSignInAttempt(() async {
        user.status = AuthStatus.AUTHENTICATED;
      });
      expect(third, isTrue);
      expect(user.status, AuthStatus.AUTHENTICATED);
    });
  });
}
