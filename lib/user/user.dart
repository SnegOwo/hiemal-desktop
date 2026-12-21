import 'dart:async';
import 'dart:convert';

import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/account_sync.dart';
import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/theme/theme.dart';
import 'package:hiemal/theme/themedata.dart';
import 'package:hiemal/user/hompagepref.dart';
import 'package:hiemal/user/userpref.dart';
import 'package:hiemal/util/homepageutils.dart';
import 'package:hiemal_api/hiemal_local_api.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:intl/intl_standalone.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AuthStatus { UNAUTHENTICATED, AUTHENTICATED, INPROGRESS }

class User with ChangeNotifier {
  AuthStatus status;
  AuthResponse? malAuthResponse;
  AuthResponse? anilistAuthResponse;
  bool malAuthValid = false;
  bool anilistAuthValid = false;
  /// Active account service. Persisted with the user JSON so the app knows
  /// where list reads/writes go after a restart.
  AccountProvider provider;
  /// When both accounts are connected, mirror every list edit to both.
  bool syncBothAccounts;
  /// Show the quick account-switch buttons (top bar + profile header).
  bool showAccountSwitch;
  /// Bumped after a list mutation so cached profile screens can refetch
  /// without an app restart. Not persisted.
  int profileRevision = 0;
  UserTheme theme;
  UserThemeV2? themeV2;
  String? themeNameV2;
  UserPreferences pref;

  User({
    required this.pref,
    this.status = AuthStatus.UNAUTHENTICATED,
    this.provider = AccountProvider.mal,
    this.syncBothAccounts = true,
    this.showAccountSwitch = true,
    required this.theme,
    this.themeV2,
    this.themeNameV2,
  });

  /// The active provider's token. Existing call sites that read the active
  /// session keep working; auth code sets the per-provider fields directly.
  AuthResponse? get authResponse => provider == AccountProvider.anilist
      ? anilistAuthResponse
      : malAuthResponse;

  set authResponse(AuthResponse? value) {
    final hasToken = (value?.accessToken ?? '').isNotEmpty;
    if (provider == AccountProvider.anilist) {
      anilistAuthResponse = value;
      anilistAuthValid = hasToken;
    } else {
      malAuthResponse = value;
      malAuthValid = hasToken;
    }
  }

  bool get hasMalAccount => (malAuthResponse?.accessToken ?? '').isNotEmpty;
  bool get hasAniListAccount =>
      (anilistAuthResponse?.accessToken ?? '').isNotEmpty;
  bool get isMalConnected => hasMalAccount && malAuthValid;
  bool get isAniListConnected => hasAniListAccount && anilistAuthValid;
  bool get hasBothAccounts => isMalConnected && isAniListConnected;
  bool get hasAnyAccount => isMalConnected || isAniListConnected;
  bool isConnected(AccountProvider p) =>
      p == AccountProvider.anilist ? isAniListConnected : isMalConnected;
  bool get isActiveConnected => isConnected(provider);

  /// Kept for older call sites: whether a valid MAL session exists,
  /// regardless of which profile is currently displayed.
  bool get isMalAuthenticated => isMalConnected;

  /// Recompute [status] from the stored accounts (does not notify).
  void restoreSessionStatus() {
    if (isActiveConnected) {
      status = AuthStatus.AUTHENTICATED;
    } else if (isMalConnected) {
      provider = AccountProvider.mal;
      status = AuthStatus.AUTHENTICATED;
    } else if (isAniListConnected) {
      provider = AccountProvider.anilist;
      status = AuthStatus.AUTHENTICATED;
    } else {
      status = AuthStatus.UNAUTHENTICATED;
    }
  }

  /// A provider rejected or lost its grant. Tokens stay for diagnostics, but
  /// the account is no longer used until re-authenticated. If it was active,
  /// fall back to the other connected account.
  void markAccountUnavailable(AccountProvider p) {
    if (p == AccountProvider.anilist) {
      anilistAuthValid = false;
    } else {
      malAuthValid = false;
    }
    final wasActive = provider == p;
    if (wasActive || !isActiveConnected) restoreSessionStatus();
    unawaited(setIntance(updateAuth: false, shouldNotify: false));
    notifyListeners();
  }

  Future<void> switchProvider(AccountProvider target) async {
    if (target == provider || !isConnected(target)) return;
    provider = target;
    status = AuthStatus.AUTHENTICATED;
    await setIntance(updateAuth: false, shouldNotify: false);
    notifyProfileChanged();
  }

  Future<void> disconnectAccount(AccountProvider target) async {
    await AccountSync.forget();
    if (target == AccountProvider.anilist) {
      anilistAuthResponse = null;
      anilistAuthValid = false;
    } else {
      malAuthResponse = null;
      malAuthValid = false;
    }
    if (!isActiveConnected) restoreSessionStatus();
    await setIntance(updateAuth: true, shouldNotify: false);
    notifyProfileChanged();
  }

  void updateUserStatus() {
    notifyListeners();
  }

  /// Tell listeners (profile/stats screens) that list-derived profile data
  /// changed.
  void notifyProfileChanged() {
    profileRevision++;
    notifyListeners();
  }

  static Future<User> getInstance() async {
    var sharedPref = await SharedPreferences.getInstance();
    final raw = sharedPref.getString("user");
    User newUser;
    try {
      newUser = User.fromJson(raw == null ? null : jsonDecode(raw));
    } catch (e) {
      // A payload saved by an older build can hold values this one no longer
      // parses; never let it blank the app (keys survive, next save rewrites).
      logHiemal('stored user unreadable, starting from defaults: $e');
      newUser = User.fromJson(null);
    }
    if (!kIsWeb) {
      await _loadAuthResponses(newUser);
    }
    newUser.restoreSessionStatus();
    return newUser;
  }

  static bool _expired(AuthResponse response) {
    final created = response.createdTime;
    final expires = response.expiresIn;
    return created != null &&
        expires != null &&
        created.add(Duration(seconds: expires)).isBefore(DateTime.now());
  }

  static Future<void> _loadAuthResponses(User newUser) async {
    var ss = FlutterSecureStorage();
    Future<AuthResponse?> read(String key) async {
      try {
        final raw = await ss.read(key: key);
        if (raw == null || raw.isEmpty) return null;
        final response = AuthResponse.fromJson(jsonDecode(raw));
        return (response.accessToken ?? '').isEmpty ? null : response;
      } catch (e) {
        logHiemal('stored auth response unreadable ($key): $e');
        return null;
      }
    }

    var mal = await read('authResponse_mal');
    var anilist = await read('authResponse_anilist');
    if (mal == null && anilist == null) {
      // Pre-dual-account installs stored one token under "authResponse".
      final legacy = await read('authResponse');
      if (legacy != null) {
        if (newUser.provider == AccountProvider.anilist) {
          anilist = legacy;
        } else {
          mal = legacy;
        }
      }
    }
    newUser.malAuthResponse = mal;
    newUser.malAuthValid = mal != null;
    newUser.anilistAuthResponse = anilist;
    // AniList has no refresh tokens: an expired one-year token is unusable.
    newUser.anilistAuthValid = anilist != null && !_expired(anilist);
  }

  Future<User> runPostInitialization() async {
    await setLocale(this);
    await initializeDateFormatting(this.pref.userLanguage, null);
    await updateFirstTimePref(this);
    return this;
  }

  static Future<void> setLocale(User newUser) async {
    var languageCode = "en_US";
    if (newUser.pref.userLanguage.equals("sys")) {
      var locale = await findSystemLocale();
      if (getLanguageCodes(S.delegate.supportedLocales)
          .contains(Intl.shortLocale(locale))) {
        languageCode = locale;
      }
      newUser.pref.hpApiPrefList =
          HomePageUtils().translateTitle(newUser.pref.hpApiPrefList);
    } else {
      languageCode = newUser.pref.userLanguage;
    }
    await S.load(Locale.fromSubtags(languageCode: languageCode));
  }

  static List<String> getLanguageCodes(List<Locale> locales) =>
      locales.map((e) => e.languageCode).toList();

  Future<void> setIntance({
    bool shouldNotify = false,
    bool updateAuth = true,
  }) async {
    var sharedPref = await SharedPreferences.getInstance();
    var ss = FlutterSecureStorage();
    await sharedPref.setString("user", jsonEncode(this));
    if (!kIsWeb && updateAuth) {
      await ss.write(
          key: "authResponse_mal",
          value: jsonEncode(malAuthResponse ?? AuthResponse()));
      await ss.write(
          key: "authResponse_anilist",
          value: jsonEncode(anilistAuthResponse ?? AuthResponse()));
      // The single-account key is only read when both of these are empty. Left
      // behind, it would sign a signed-out user back in on the next start.
      await ss.delete(key: "authResponse");
    }
    if (kDebugMode) logHiemal("Updated User Instance -> ${this.toJson()}");
    if (shouldNotify) {
      notifyListeners();
    }
  }

  Future<void> setMetadata() {
    return setIntance(shouldNotify: false, updateAuth: false);
  }

  Future<void> refreshAuthStatus() async {
    await _loadAuthResponses(this);
    restoreSessionStatus();
    await setIntance(shouldNotify: false, updateAuth: false);
  }

  static Future<void> updateFirstTimePref(User newUser) async {
    final userPref = newUser.pref;
    if (userPref.hpApiPrefList.isEmpty) {
      userPref.hpApiPrefList = defaultHPPrefList;
    }
    if (!userPref.firstTime) {
      bool hasChanged = false;
      if (userPref.firstTimePref.bg) {
        newUser.pref.showBg = true;
        newUser.pref.firstTimePref.bg = false;
        hasChanged = true;
      }
      if (userPref.firstTimePref.news) {
        newUser.pref.hpApiPrefList.insert(0, defaultHPPrefList[0]);
        newUser.pref.firstTimePref.news = false;
        hasChanged = true;
      }
      if (userPref.firstTimePref.themeV3) {
        newUser.pref.firstTimePref.themeV3 = false;
        hasChanged = _migrateV2ToV3(newUser);
      }
      if (hasChanged) {
        await newUser.setIntance();
      }
    }
  }

  static AuthStatus getAuthStatus(int index) {
    final status = AuthStatus.values.elementAt(index);
    return status == AuthStatus.INPROGRESS
        ? AuthStatus.UNAUTHENTICATED
        : status;
  }

  static User fromJson(Map<String, dynamic>? json) {
    UserTheme userTheme;
    if (json == null || !json.containsKey('theme_v3')) {
      userTheme = UserTheme.defaultTheme();
    } else {
      userTheme = UserTheme.fromJson(json['theme_v3']);
    }
    if (json != null) {
      final providerName = json["provider"];
      final provider = AccountProvider.values.firstWhere(
        (value) => value.name == providerName,
        orElse: () => AccountProvider.mal,
      );
      return User(
        theme: userTheme,
        pref: UserPreferences.fromJson(json["preferences"]),
        status: getAuthStatus(json["auth_status"] ?? 0),
        provider: provider,
        syncBothAccounts: json["sync_both_accounts"] != false,
        showAccountSwitch: json["show_account_switch"] != false,
        themeV2: UserThemeV2.fromJson(json['theme_v2'] ?? {}),
        themeNameV2: json['theme_name_v2'],
      );
    } else {
      return User(
        pref: UserPreferences.fromJson(null),
        theme: userTheme,
      );
    }
  }

  Map<String, dynamic> toJson() {
    return {
      "auth_status": status.index,
      "provider": provider.name,
      "sync_both_accounts": syncBothAccounts,
      "show_account_switch": showAccountSwitch,
      "preferences": pref.toJson(),
      "theme_v3": theme.toJson(),
    };
  }

  static bool _migrateV2ToV3(User newUser) {
    final v2 = newUser.themeV2;
    final v2Name = newUser.themeNameV2;
    bool hasChanged = false;
    if (v2Name != null) {
      final convertedTheme = UserThemeData.v2ToV3ThemeMap[v2Name];
      if (convertedTheme != null) {
        newUser.theme..color = convertedTheme;
        hasChanged = true;
      }
      if (v2 != null) {
        final color = v2.buttonColor;
        if (color != null && v2Name.equals('custom')) {
          newUser.theme.userDefinedColors['${color}'] = color;
          newUser.theme.color = '${color}';
          return true;
        }
        if (v2.bg != null) {
          int index = backgroundMap.values.toList().indexOf(v2.bg!);
          if (index != -1) {
            newUser.theme.background = backgroundMap.keys.toList()[index];
          }
        }
      }
    }
    return hasChanged;
  }
}
