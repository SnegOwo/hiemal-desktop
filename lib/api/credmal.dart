import 'dart:io';
import 'package:hiemal_commons/commons.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class CredMal {
  static Map<String, Object> get environment {
    return dotenv.env;
  }

  ///EndPoint
  static final String endPoint = "https://api.myanimelist.net/v2/";

  /// User EndPoint
  static final String userEndPoint = endPoint + "users/";

  /// Me EndPoint
  static final String myEndPoint = userEndPoint + "@me/";

  ///Html EndPoint
  static final String htmlEnd = "https://myanimelist.net/";

  ///Html EndPoint
  static final String dbChangesEnd = "https://myanimelist.net/dbchanges.php";

  ///Character Endpoint
  static final String charaEnd = "${htmlEnd}character.php";

  /// Client id of the public MAL app (App Type Android/iOS/Other).
  /// Not a secret: MAL treats it as distributable, and public clients
  /// receive no secret at all. Fill once the app is registered.
  static const String bundledClientId = '9d3630b3d38af078de23a0249e963b50';

  ///Client Id
  static String get clientId {
    final fromEnv = environment['MAL_CLIENT_ID'] as String? ?? '';
    return fromEnv.isNotEmpty ? fromEnv : bundledClientId;
  }

  ///Client Secret
  static String get clientSecret {
    return environment['MAL_CLIENT_SECRET'] as String? ?? '';
  }

  /// Mobile OAuth callback: custom URL scheme, registered on MainActivity
  /// (AndroidManifest intent-filter; iOS CFBundleURLTypes). Must be added
  /// to the MAL app panel as a SECOND redirect URI next to
  /// [registeredRedirectUri] (MAL accepts any pre-registered URI); until
  /// it is added there, MAL answers the authorize request with 401.
  static const String mobileRedirectScheme = 'com.sneg.hiemal';
  static const String mobileRedirectHost = 'login-callback';
  static const String mobileRedirectUri =
      '$mobileRedirectScheme://$mobileRedirectHost';

  /// Redirect URI already registered in the MAL app panel for this
  /// client_id. Probed live only up to the pre-login redirect (303 to
  /// the login form); the consent POST itself was never probe-verified.
  /// Still the primary URI on desktop/web, where flutter_web_auth_2
  /// captures the callback on localhost.
  static const String registeredRedirectUri = 'http://localhost:8585/callback';

  /// Primary redirect URI for this platform: the custom scheme on
  /// mobile (Auth Tab + MainActivity deep link), localhost elsewhere.
  /// The token exchange must send the value used in the authorize
  /// request (see MalAuth.onCodeReceived / redirectUriForCallback).
  static String get redirectUri {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      return mobileRedirectUri;
    }
    return registeredRedirectUri;
  }

  /// Callback URL scheme for flutter_web_auth_2 (desktop only; mobile
  /// returns via [mobileRedirectUri] deep link, see MalAuth.oAuthSignIn)
  static String get callbackUrlScheme {
    if (!kIsWeb &&
        (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      return "http://localhost:8585";
    }
    return mobileRedirectScheme;
  }

  //oauthEndPoint
  static final String oauthEndPoint =
      "https://myanimelist.net/v1/oauth2/authorize";

  //oTokenEndPoint
  static final String otokenEndPoint =
      "https://myanimelist.net/v1/oauth2/token";

  static final String authority = "myanimelist.net";

  static final String unencodedPath = "/v1/oauth2/authorize";

  //CDN EndPoint
  static final String cdnEndPoint = "https://cdn.myanimelist.net/";

  static final String apiCdnEP = "https://api-cdn-dev1.al.myanimelist.net/";

  //UserImage EndPoint
  static final String userImageEndPoint = "${cdnEndPoint}images/userimages/";

  static final String apiUserAvatar = cdnEndPoint + "images/useravatars/";

  /// Third-party, no-login MAL data API. Responses use the Jikan v4 shape.
  static const String externalApiUrl = "https://api.tenrai.org/v1/";

  static String get errorReportingUrl {
    return environment['ERROR_REPORT_URL'] as String? ?? '';
  }

  static String get defaultConfig {
    return '''
        {
          "bmacLink": false,
          "errorLogging": false,
          "maxLoad": 20,
          "preferredServers": [],
          "strategy": "load"
        }
''';
  }

  static String get apiURL {
    return 'http://127.0.0.1:8080';
  }

  static String get apiSecret {
    return environment['API_SECRET'] as String? ?? '';
  }
}
