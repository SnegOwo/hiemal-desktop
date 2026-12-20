import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/account_links.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('account provider persistence', () {
    test('anilist provider round-trips through the stored user JSON', () {
      final user = User.fromJson({
        'auth_status': AuthStatus.AUTHENTICATED.index,
        'provider': 'anilist',
        'preferences': <String, dynamic>{},
      });
      expect(user.provider, AccountProvider.anilist);
      expect(user.toJson()['provider'], 'anilist');
    });

    test('legacy JSON without a provider defaults to MyAnimeList', () {
      final user = User.fromJson({
        'auth_status': AuthStatus.AUTHENTICATED.index,
        'preferences': <String, dynamic>{},
      });
      expect(user.provider, AccountProvider.mal);
    });

    test('unknown provider name falls back to MyAnimeList', () {
      final user = User.fromJson({
        'auth_status': AuthStatus.UNAUTHENTICATED.index,
        'provider': 'kitsu',
        'preferences': <String, dynamic>{},
      });
      expect(user.provider, AccountProvider.mal);
    });

    test('an AniList token never counts as a MAL session', () {
      final user = User.fromJson({
        'auth_status': AuthStatus.AUTHENTICATED.index,
        'provider': 'anilist',
        'preferences': <String, dynamic>{},
      });
      user.authResponse = AuthResponse(
        accessToken: 'anilist-token',
        tokenType: 'Bearer',
        expiresIn: 3600,
        createdTime: DateTime.now(),
      );
      expect(user.status, AuthStatus.AUTHENTICATED);
      expect(user.isMalAuthenticated, isFalse);

      // Switching the visible provider does not move the stored token.
      user.provider = AccountProvider.mal;
      expect(user.isMalAuthenticated, isFalse);
      expect(user.authResponse, isNull);
    });

    test('both accounts keep separate tokens and switch the active one', () {
      final user = User.fromJson({
        'auth_status': AuthStatus.AUTHENTICATED.index,
        'provider': 'mal',
        'preferences': <String, dynamic>{},
      });
      user.malAuthResponse = AuthResponse(
        accessToken: 'mal-token',
        tokenType: 'Bearer',
        expiresIn: 3600,
        createdTime: DateTime.now(),
      );
      user.malAuthValid = true;
      user.anilistAuthResponse = AuthResponse(
        accessToken: 'anilist-token',
        tokenType: 'Bearer',
        expiresIn: 3600,
        createdTime: DateTime.now(),
      );
      user.anilistAuthValid = true;
      expect(user.hasBothAccounts, isTrue);
      expect(user.authResponse?.accessToken, 'mal-token');
      user.provider = AccountProvider.anilist;
      expect(user.authResponse?.accessToken, 'anilist-token');
      expect(user.malAuthResponse?.accessToken, 'mal-token');
    });

    test('sync setting round-trips through user JSON', () {
      final user = User.fromJson({
        'auth_status': AuthStatus.UNAUTHENTICATED.index,
        'provider': 'mal',
        'preferences': <String, dynamic>{},
        'sync_both_accounts': false,
      });
      expect(user.syncBothAccounts, isFalse);
      final json = user.toJson();
      expect(json['sync_both_accounts'], isFalse);
      // Sync is on by default.
      final defaults = User.fromJson({
        'preferences': <String, dynamic>{},
      });
      expect(defaults.syncBothAccounts, isTrue);
      expect(defaults.showAccountSwitch, isTrue);
    });

    test('profile links follow the active provider', () {
      expect(accountProfileUrl('SnegOwo', provider: AccountProvider.anilist),
          'https://anilist.co/user/SnegOwo');
      expect(accountProfileUrl('SnegOwo', provider: AccountProvider.mal),
          'https://myanimelist.net/profile/SnegOwo');
    });

    test('signed-out user is not MAL-authenticated', () {
      final user = User.fromJson({
        'auth_status': AuthStatus.UNAUTHENTICATED.index,
        'provider': 'mal',
        'preferences': <String, dynamic>{},
      });
      expect(user.isMalAuthenticated, isFalse);
    });
  });
}
