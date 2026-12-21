import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/account_sync.dart';
import 'package:hiemal/api/anilist/anilist_user.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_mal_sync.dart';
import 'package:hiemal/util/account_merge_prompt.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/widgets/web/c_webview.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:http/http.dart' as http;

import '../../constant.dart';

class MalAuth {
  String _chars =
      'AaBbCcDdEeFfGgHhIiJjKkLlMmNnOoPpQqRrSsTtUuVvWwXxYyZz1234567890-._~';
  Random _rnd = Random.secure();

  String getRandomString(int length) => String.fromCharCodes(Iterable.generate(
      length, (_) => _chars.codeUnitAt(_rnd.nextInt(_chars.length))));

  static String codeChallenge(int length) {
    return new MalAuth().getRandomString(length);
  }

  /// Standard Http POST Request with Auth Header
  static Future<http.Response> httpPostAsync(String url,
      {Map<String, String>? headers, Map<String, String>? body}) {
    if (headers == null) {
      headers = new Map();
    }
    body = body ?? {};
    headers["Accept"] = "application/json";
    headers["Content-Type"] = "application/x-www-form-urlencoded";

    return http.post(Uri.parse(url), headers: headers, body: body);
  }

  static bool checkIfTokenExpired(AuthResponse authResponse) {
    DateTime expiryDate = authResponse.createdTime!
        .add(Duration(seconds: authResponse.expiresIn!));
    return expiryDate.isBefore(DateTime.now());
  }

  static Future<void>? _refreshInFlight;

  static Future<void> refreshToken() {
    // MAL refresh runs whenever a MAL account is connected, even while the
    // AniList profile is the one being displayed.
    if (user.malAuthResponse == null) return Future.value();
    return _refreshInFlight ??=
        _refreshToken().whenComplete(() => _refreshInFlight = null);
  }

  static Future<void> _refreshToken() async {
    Map<String, String> body = {
      "client_id": CredMal.clientId,
      // Public MAL clients (App Type Android/iOS/Other) have no secret;
      // only a BYO web-app key sets one.
      if (CredMal.clientSecret.isNotEmpty)
        "client_secret": CredMal.clientSecret,
      "grant_type": "refresh_token",
      // MAL's refresh docs list no redirect_uri; keep the exact value
      // sent before the mobile scheme switch (still panel-registered).
      "redirect_uri": CredMal.registeredRedirectUri,
      "refresh_token": user.malAuthResponse?.refreshToken ?? ''
    };

    try {
      var response = await httpPostAsync(CredMal.otokenEndPoint, body: body);
      if (response.statusCode != 200) {
        logHiemal('token refresh failed: ${response.statusCode}');
        // invalid_grant / unauthenticated = the grant is dead (app deleted,
        // access revoked). Drop to signed-out so the UI offers sign-in again
        // instead of keeping a session that can never recover. Tokens stay in
        // storage: a transient failure must never destroy them.
        if (response.statusCode == 400 || response.statusCode == 401) {
          user.markAccountUnavailable(AccountProvider.mal);
        }
        return;
      }
      AuthResponse authResponse =
          AuthResponse.fromJson(jsonDecode(response.body));
      if (authResponse.accessToken == null) {
        logHiemal('token refresh returned no access token');
        return;
      }
      user.malAuthResponse = authResponse;
      user.malAuthValid = true;
      user.restoreSessionStatus();
      user.updateUserStatus();
      await user.setIntance();
    } catch (e) {
      logHiemal(e);
    }
  }

  // In-flight sign-in guard, kept separate from user.status so every exit
  // (success, cancel, failure, timeout) releases it in `finally` — a failed
  // browser attempt must never leave Connect dead until app restart. A
  // second tap while an attempt is in flight cancels its signal
  // (see cancelSignIn) instead of being silently ignored; closing the
  // browser tab ends the pending authenticate() call the same way.
  static bool _authenticating = false;
  static Completer<void>? _signInCancel;

  static bool get signInInFlight => _authenticating;

  /// Future completed when the current sign-in attempt is aborted.
  static Future<void> get signInCancelSignal =>
      _signInCancel?.future ?? Future.value();

  static void cancelSignIn() {
    final cancel = _signInCancel;
    if (cancel != null && !cancel.isCompleted) cancel.complete();
  }

  /// Runs one sign-in [attempt] under the in-flight guard. The guard is
  /// always released in `finally`, and INPROGRESS falls back to
  /// UNAUTHENTICATED unless the attempt authenticated. Returns true only
  /// when the attempt ended AUTHENTICATED; a call made while another
  /// attempt is in flight cancels that attempt and returns false.
  static Future<bool> runSignInAttempt(Future<void> Function() attempt) async {
    if (_authenticating) {
      cancelSignIn();
      return false;
    }
    _authenticating = true;
    _signInCancel = Completer<void>();
    user.status = AuthStatus.INPROGRESS;
    user.updateUserStatus();
    try {
      await attempt();
      return user.status == AuthStatus.AUTHENTICATED;
    } catch (e) {
      logHiemal(e);
      return false;
    } finally {
      _authenticating = false;
      _signInCancel = null;
      if (user.status == AuthStatus.INPROGRESS) {
        user.restoreSessionStatus();
        user.updateUserStatus();
      }
    }
  }

  static void handleSignIn() {
    runSignInAttempt(oAuthSignIn);
  }

  static Future<bool> onCodeReceived(String code, String cc,
      {String? redirectUri}) async {
    Map<String, String> body = {
      "client_id": CredMal.clientId,
      // Public MAL clients (App Type Android/iOS/Other) have no secret;
      // only a BYO web-app key sets one.
      if (CredMal.clientSecret.isNotEmpty)
        "client_secret": CredMal.clientSecret,
      "grant_type": "authorization_code",
      "code": code,
      "code_verifier": cc,
      // MAL requires the token exchange to repeat the authorize
      // request's redirect_uri exactly (scheme on mobile, localhost
      // on desktop / loopback-registered callbacks).
      "redirect_uri": redirectUri ?? CredMal.redirectUri
    };

    try {
      var response = await httpPostAsync(CredMal.otokenEndPoint, body: body);
      if (response.statusCode != 200) {
      logHiemal('code exchange failed: ${response.statusCode}');
      user.restoreSessionStatus();
      user.updateUserStatus();
        return false;
      }
      AuthResponse authResponse =
          AuthResponse.fromJson(jsonDecode(response.body));
      if (authResponse.accessToken == null) {
        logHiemal('code exchange returned no access token');
        user.restoreSessionStatus();
        user.updateUserStatus();
        return false;
      }
      await AccountSync.forget();
      user.malAuthResponse = authResponse;
      user.malAuthValid = true;
      // Connecting MAL while AniList is the active profile must not switch
      // the visible profile; first sign-in picks MAL as active.
      if (!(user.provider == AccountProvider.anilist &&
          user.isAniListConnected)) {
        user.provider = AccountProvider.mal;
      }
      user.status = AuthStatus.AUTHENTICATED;
      user.updateUserStatus();
      await user.setIntance();
      user.notifyProfileChanged();
      // Just connected MAL: push any local library first (backup export
      // is written inside, flag cleared only on a successful push).
      try {
        await LocalMalSync.syncLocalToMal();
      } catch (e) {
        logHiemal(e);
      }
      if (user.hasBothAccounts && user.syncBothAccounts) {
        unawaited(confirmAndStartMerge());
      }
      return true;
    } catch (e) {
      user.restoreSessionStatus();
      user.updateUserStatus();
      logHiemal(e);
      return false;
    }
  }

  /// Authorize URL with every value query-encoded, so the redirect_uri
  /// MAL sees (and validates against its app registration) is exactly
  /// the one sent in the token exchange. `code_challenge_method=plain`
  /// is kept: MAL's OAuth docs list it as optional (default `plain`,
  /// the only supported method) and show it in the step-2 example, so
  /// nothing documents it causing the consent-POST 400. Honest limit:
  /// only the pre-login redirect was ever probe-verified, never the
  /// consent submission itself.
  static String buildAuthorizeUrl(String cc, {String? redirectUri}) {
    return Uri.parse(CredMal.oauthEndPoint).replace(queryParameters: {
      'response_type': 'code',
      'client_id': CredMal.clientId,
      'code_challenge': cc,
      'code_challenge_method': 'plain',
      'state': 'OAuthLogin',
      'redirect_uri': redirectUri ?? CredMal.redirectUri,
    }).toString();
  }

  /// Extracts the authorization code from an OAuth callback URI.
  static String? authCodeFrom(Uri? uri) => uri?.queryParameters['code'];

  /// The redirect URI a callback arrived on, inferred from its origin
  /// (custom scheme on mobile, localhost on desktop). Null when the
  /// origin was stripped (warm-start route rewritten to `/?code=...`);
  /// callers then fall back to the redirect stored at sign-in start.
  static String? redirectUriForCallback(Uri? uri) {
    if (uri == null) return null;
    if (uri.scheme == CredMal.mobileRedirectScheme) {
      return CredMal.mobileRedirectUri;
    }
    if (uri.scheme == 'http' && uri.host == 'localhost') {
      return CredMal.registeredRedirectUri;
    }
    return null;
  }

  static Future<void> oAuthSignIn() async {
    String cc = codeChallenge(127);
    String url = buildAuthorizeUrl(cc);

    // Boundary guard: with no client id at all, MAL rejects the authorize
    // request outright.
    if (CredMal.clientId.isEmpty) {
      logHiemal('MAL_CLIENT_ID missing: cannot start MAL sign-in');
      showSnackBar(const Text(
          "Sign-in isn't set up in this build. You can keep using hiemal without an account."));
      user.restoreSessionStatus();
      user.updateUserStatus();
      return;
    }
    // Awaited: a cold-start deep link must find the verifier (and the
    // redirect_uri it was paired with) already persisted.
    await CacheManager.instance.setValue('cc', cc);
    await CacheManager.instance.setValue('redirect_uri', CredMal.redirectUri);

    if (kIsWeb) {
      launchWebView(url);
      return;
    }

    // One flow everywhere: flutter_web_auth_2 Auth Tab / Custom Tab on
    // mobile (custom-scheme redirect), system browser on desktop
    // (localhost callback). The old mobile loopback-server flow is
    // dropped: authenticate() errors (CANCELED) are indistinguishable
    // for "user closed the tab", "MAL rejected the scheme (401 page)"
    // and "a MainActivity deep link already delivered the code", so a
    // loopback fallback on error would reopen the browser after a
    // deliberate cancel and race the in-flight exchange below.
    // The callback can arrive twice — as the authenticate() result and
    // as a MainActivity deep link (HiemalPathUtils.handleUri) — so both
    // go through checkIfSignIn, whose single-exchange guard dedupes.
    try {
      final result = await FlutterWebAuth2.authenticate(
        url: url,
        callbackUrlScheme: CredMal.callbackUrlScheme,
        options: const FlutterWebAuth2Options(useWebview: false),
      );

      if (!await checkIfSignIn(Uri.tryParse(result))) {
        logHiemal('No code received from OAuth callback');
        user.restoreSessionStatus();
        user.updateUserStatus();
      }
    } catch (e) {
      // The plugin also errors CANCELED when the app resumes after a
      // deep link already delivered the code; that exchange may still
      // be in flight, so wait for it before declaring failure.
      if (_inFlightExchanges.isNotEmpty) {
        await Future.wait(List.of(_inFlightExchanges.values));
      }
      if (user.status != AuthStatus.AUTHENTICATED) {
        logHiemal('OAuth error: $e');
        user.restoreSessionStatus();
        user.updateUserStatus();
      }
    }
  }

  static Future<void> signOut() async {
    // All of it. One account at a time is "Disconnect" in Accounts and sync.
    await AccountSync.forget();
    user.anilistAuthResponse = null;
    user.anilistAuthValid = false;
    user.malAuthResponse = null;
    user.malAuthValid = false;
    AniListUser.reset();
    user.restoreSessionStatus();
    await user.setIntance();
    await CacheManager.instance.resetAccountData();
    // After the wipe above (it drops the local-choice key too): a local
    // profile still on disk becomes active again.
    await LocalProfileService.i.restoreLocalChoiceIfProfileExists();
  }

  // The route builder that calls checkIfSignIn can run again on rebuilds,
  // and a deep link can be re-delivered, but MAL authorization codes are
  // single-use: a second exchange fails and flips the user back to
  // UNAUTHENTICATED. Share one in-flight exchange per code and remember
  // the code that already succeeded while authenticated.
  static final Map<String, Future<bool>> _inFlightExchanges = {};
  static String? _lastExchangedCode;

  static Future<bool> checkIfSignIn(Uri? uri) {
    final code = authCodeFrom(uri);
    if (code == null) return Future.value(false);
    if (code == _lastExchangedCode && user.status == AuthStatus.AUTHENTICATED) {
      return Future.value(true);
    }
    return _inFlightExchanges.putIfAbsent(code, () async {
      try {
        final ok = await _exchangeWithStoredVerifier(code, uri);
        if (ok) _lastExchangedCode = code;
        return ok;
      } finally {
        _inFlightExchanges.remove(code);
      }
    });
  }

  static Future<bool> _exchangeWithStoredVerifier(String code, Uri? uri) async {
    final cc = await CacheManager.instance.getValue('cc');
    if (cc == null) {
      logHiemal('MAL callback code received but no stored code_verifier; '
          'sign-in cannot complete');
      return false;
    }
    // The exchange must repeat the authorize request's redirect_uri:
    // infer it from the callback origin when present (cold start),
    // else use the one persisted when sign-in started (warm start,
    // where scheme/host were stripped from the route).
    final redirectUri = redirectUriForCallback(uri) ??
        await CacheManager.instance.getValue('redirect_uri') ??
        CredMal.redirectUri;
    return onCodeReceived(code, cc, redirectUri: redirectUri);
  }
}
