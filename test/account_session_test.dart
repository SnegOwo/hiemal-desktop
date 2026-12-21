import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/account_sync.dart';
import 'package:hiemal/main.dart' as app;
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/user/user.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _tokenJson({bool expired = false}) => jsonEncode(AuthResponse(
      accessToken: 'token',
      tokenType: 'Bearer',
      expiresIn: 3600,
      refreshToken: 'refresh',
      createdTime: expired
          ? DateTime.now().subtract(const Duration(days: 2))
          : DateTime.now(),
    ).toJson());

String _userJson({String provider = 'mal'}) => jsonEncode({
      'auth_status': AuthStatus.AUTHENTICATED.index,
      'provider': provider,
      'preferences': <String, dynamic>{},
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test');
  });

  test('legacy single token migrates to the AniList account', () async {
    SharedPreferences.setMockInitialValues({'user': _userJson(provider: 'anilist')});
    FlutterSecureStorage.setMockInitialValues({'authResponse': _tokenJson()});
    final user = await User.getInstance();
    expect(user.provider, AccountProvider.anilist);
    expect(user.isAniListConnected, isTrue);
    expect(user.isMalConnected, isFalse);
    expect(user.authResponse?.accessToken, 'token');
    expect(user.status, AuthStatus.AUTHENTICATED);
  });

  test('signing out survives a restart, even after an update', () async {
    SharedPreferences.setMockInitialValues({'user': _userJson()});
    FlutterSecureStorage.setMockInitialValues({'authResponse': _tokenJson()});
    final user = await User.getInstance();
    expect(user.isMalConnected, isTrue);
    await user.disconnectAccount(AccountProvider.mal);
    final next = await User.getInstance();
    expect(next.hasAnyAccount, isFalse);
    expect(next.status, AuthStatus.UNAUTHENTICATED);
  });

  test('a leftover sync never merges without a yes to these two accounts',
      () async {
    SharedPreferences.setMockInitialValues({'user': _userJson()});
    FlutterSecureStorage.setMockInitialValues({
      'authResponse_mal': _tokenJson(),
      'authResponse_anilist': _tokenJson(),
    });
    app.user = await User.getInstance();
    await AccountSync.markDirty();
    await AccountSync.instance.syncIfDirty();
    expect(AccountSync.instance.lastFinished, isNull);
    expect(AccountSync.instance.message, isNull);

    await AccountSync.agree();
    await app.user.disconnectAccount(AccountProvider.anilist);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('accountSyncDirty'), isNull);
    expect(prefs.getBool('accountSyncAgreed'), isNull);
  });

  test('both stored tokens load and the active one switches', () async {
    SharedPreferences.setMockInitialValues({'user': _userJson()});
    FlutterSecureStorage.setMockInitialValues({
      'authResponse_mal': _tokenJson(),
      'authResponse_anilist': _tokenJson(),
    });
    final user = await User.getInstance();
    expect(user.hasBothAccounts, isTrue);
    expect(user.authResponse?.accessToken, 'token');
    await user.switchProvider(AccountProvider.anilist);
    expect(user.provider, AccountProvider.anilist);
    expect(user.authResponse?.accessToken, 'token');
    expect(user.malAuthResponse?.accessToken, 'token');
  });

  test('an expired AniList token falls back to the connected MAL account',
      () async {
    SharedPreferences.setMockInitialValues({'user': _userJson(provider: 'anilist')});
    FlutterSecureStorage.setMockInitialValues({
      'authResponse_mal': _tokenJson(),
      'authResponse_anilist': _tokenJson(expired: true),
    });
    final user = await User.getInstance();
    expect(user.isAniListConnected, isFalse);
    expect(user.isMalConnected, isTrue);
    expect(user.provider, AccountProvider.mal);
    expect(user.status, AuthStatus.AUTHENTICATED);
  });

  test('expired AniList-only session starts signed out', () async {
    SharedPreferences.setMockInitialValues({'user': _userJson(provider: 'anilist')});
    FlutterSecureStorage.setMockInitialValues({
      'authResponse_anilist': _tokenJson(expired: true),
    });
    final user = await User.getInstance();
    expect(user.isAniListConnected, isFalse);
    expect(user.status, AuthStatus.UNAUTHENTICATED);
  });

  test('losing the active account falls back to the other one', () async {
    SharedPreferences.setMockInitialValues({'user': _userJson(provider: 'anilist')});
    FlutterSecureStorage.setMockInitialValues({
      'authResponse_mal': _tokenJson(),
      'authResponse_anilist': _tokenJson(),
    });
    final user = await User.getInstance();
    user.markAccountUnavailable(AccountProvider.anilist);
    expect(user.isAniListConnected, isFalse);
    expect(user.provider, AccountProvider.mal);
    expect(user.status, AuthStatus.AUTHENTICATED);
    expect(user.authResponse?.accessToken, 'token');
  });

  test('losing the inactive account keeps the active one', () async {
    SharedPreferences.setMockInitialValues({'user': _userJson(provider: 'anilist')});
    FlutterSecureStorage.setMockInitialValues({
      'authResponse_mal': _tokenJson(),
      'authResponse_anilist': _tokenJson(),
    });
    final user = await User.getInstance();
    user.markAccountUnavailable(AccountProvider.mal);
    expect(user.provider, AccountProvider.anilist);
    expect(user.isAniListConnected, isTrue);
    expect(user.isMalConnected, isFalse);
    expect(user.status, AuthStatus.AUTHENTICATED);
  });

  test('disconnecting the active account leaves the other active', () async {
    SharedPreferences.setMockInitialValues({'user': _userJson(provider: 'mal')});
    FlutterSecureStorage.setMockInitialValues({
      'authResponse_mal': _tokenJson(),
      'authResponse_anilist': _tokenJson(),
    });
    final user = await User.getInstance();
    await user.disconnectAccount(AccountProvider.mal);
    expect(user.provider, AccountProvider.anilist);
    expect(user.isMalConnected, isFalse);
    expect(user.isAniListConnected, isTrue);
    expect(user.status, AuthStatus.AUTHENTICATED);
    await user.disconnectAccount(AccountProvider.anilist);
    expect(user.status, AuthStatus.UNAUTHENTICATED);
    expect(user.hasAnyAccount, isFalse);
  });
}
