import 'package:flutter_dotenv/flutter_dotenv.dart';

/// AniList OAuth / GraphQL endpoints.
///
/// AniList's implicit grant needs only the public client id (no secret), so
/// nothing confidential ships in the app. Register the app at
/// https://anilist.co/settings/developer with the redirect URL below and put
/// the client id in [bundledClientId] (or ANILIST_CLIENT_ID in env.local).
class CredAniList {
  static Map<String, Object> get environment => dotenv.env;

  /// Public AniList client id ("hiemal" app, created 2026-12-20).
  /// Public identifier only — the implicit grant never uses the client secret.
  static const String bundledClientId = '60839';

  static String get clientId {
    final fromEnv = environment['ANILIST_CLIENT_ID'] as String? ?? '';
    return fromEnv.isNotEmpty ? fromEnv : bundledClientId;
  }

  static const String oauthEndPoint = 'https://anilist.co/api/v2/oauth/authorize';
  static const String apiEndPoint = 'https://graphql.anilist.co';

  /// Custom-scheme callback registered with Windows when a sign-in starts.
  static const String callbackScheme = 'com.sneg.hiemal';
  static const String callbackHost = 'anilist-callback';
  static const String redirectUri = '$callbackScheme://$callbackHost';
}
