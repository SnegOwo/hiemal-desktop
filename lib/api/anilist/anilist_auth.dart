import 'dart:async';

import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/account_sync.dart';
import 'package:hiemal/api/anilist/anilist_client.dart';
import 'package:hiemal/api/anilist/anilist_user.dart';
import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/api/credanilist.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/util/account_merge_prompt.dart';
import 'package:hiemal/util/single_instance.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// AniList OAuth (implicit grant).
///
/// The token arrives in the redirect fragment, so no client secret and no
/// token exchange endpoint are needed. AniList tokens live one year and there
/// are no refresh tokens; an expired session signs the user out for re-login.
class AniListAuth {
  static String buildAuthorizeUrl({String? clientId}) {
    return Uri.parse(CredAniList.oauthEndPoint).replace(queryParameters: {
      'client_id': clientId ?? CredAniList.clientId,
      'response_type': 'token',
    }).toString();
  }

  /// Reads an implicit-grant callback (`#access_token=...`) or a pin-style
  /// query callback into the app's shared [AuthResponse] shape.
  static AuthResponse? authResponseFromCallback(Uri? uri) {
    if (uri == null) return null;
    final fragment = uri.fragment;
    final params =
        fragment.isNotEmpty ? Uri.splitQueryString(fragment) : uri.queryParameters;
    final token = params['access_token'];
    if (token == null || token.isEmpty) return null;
    final expiresIn = int.tryParse(params['expires_in'] ?? '') ??
        365 * 24 * 60 * 60; // AniList documents a one-year lifetime.
    return AuthResponse(
      accessToken: token,
      tokenType: params['token_type'] ?? 'Bearer',
      expiresIn: expiresIn,
      createdTime: DateTime.now(),
    );
  }

  static void handleSignIn() {
    MalAuth.runSignInAttempt(_oAuthSignIn);
  }

  static Future<void> _oAuthSignIn() async {
    if (CredAniList.clientId.isEmpty) {
      logHiemal('ANILIST_CLIENT_ID missing: cannot start AniList sign-in');
      user.restoreSessionStatus();
      user.updateUserStatus();
      return;
    }
    final url = buildAuthorizeUrl();
    try {
      final link = await _browserSignIn(url);
      if (!await _isWanted(link) || !await checkIfSignIn(link)) {
        logHiemal('No AniList token received from OAuth callback');
        user.restoreSessionStatus();
        user.updateUserStatus();
      }
    } catch (e) {
      if (user.status != AuthStatus.AUTHENTICATED) {
        logHiemal('AniList OAuth error: $e');
        user.restoreSessionStatus();
        user.updateUserStatus();
      }
    }
  }

  /// A link like this can come from any web page, with somebody else's token
  /// in it, and AniList offers nothing to tie it to our request. So the
  /// account is named, and only a yes stores it.
  static Future<bool> _isWanted(Uri? link) async {
    final token = authResponseFromCallback(link)?.accessToken;
    if (token == null) return false;
    final name = await AniListClient.nameFor(token);
    final context = MyApp.navigatorKey.currentContext;
    if (name == null || context == null || !context.mounted) return false;
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: Text('Are you $name on AniList?'),
            content: const Text(
                'Hiemal will read and change the list of this account.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('No, stop'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text("Yes, that's me"),
              ),
            ],
          ),
        ) ??
        false;
  }

  /// AniList allows one return address per app, and this one is a link only
  /// the app itself can open. Windows is told to open it with Hiemal, and the
  /// copy it starts passes the link on to this one.
  static Future<Uri?> _browserSignIn(String url) async {
    final instance = SingleInstance.current;
    if (instance == null) throw StateError('no way back from the browser');
    await SingleInstance.registerScheme(CredAniList.callbackScheme);
    final link = instance.waitForLink(CredAniList.redirectUri,
        cancel: MalAuth.signInCancelSignal);
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    return link;
  }

  static final Map<String, Future<bool>> _inFlightExchanges = {};
  static String? _lastAppliedToken;

  static Future<bool> applyAuthResponse(AuthResponse response) async {
    final token = response.accessToken;
    if (token == null || token.isEmpty) return false;
    await AccountSync.forget();
    user.anilistAuthResponse = response;
    user.anilistAuthValid = true;
    // Connecting AniList while MAL is active keeps MAL visible; first sign-in
    // makes AniList active.
    if (!(user.provider == AccountProvider.mal && user.isMalConnected)) {
      user.provider = AccountProvider.anilist;
    }
    user.status = AuthStatus.AUTHENTICATED;
    user.updateUserStatus();
    AniListUser.reset();
    await user.setIntance();
    user.notifyProfileChanged();
    if (user.hasBothAccounts && user.syncBothAccounts) {
      unawaited(confirmAndStartMerge());
    }
    return true;
  }

  /// Handles the callback either from flutter_web_auth_2 or from a deep link
  /// opened through Windows. Repeated deliveries of the same token are
  /// ignored so a warm-start intent cannot restart the app twice.
  static Future<bool> checkIfSignIn(Uri? uri) {
    final response = authResponseFromCallback(uri);
    if (response == null) return Future.value(false);
    final token = response.accessToken!;
    if (token == _lastAppliedToken &&
        user.status == AuthStatus.AUTHENTICATED &&
        user.provider == AccountProvider.anilist) {
      return Future.value(true);
    }
    return _inFlightExchanges.putIfAbsent(token, () async {
      try {
        final ok = await applyAuthResponse(response);
        if (ok) _lastAppliedToken = token;
        return ok;
      } finally {
        _inFlightExchanges.remove(token);
      }
    });
  }
}
