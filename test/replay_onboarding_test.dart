import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/settings_page.dart';
import 'package:hiemal/screens/intro/introscreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';

Widget _host() => MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: const SettingsPage(),
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    CacheManager.pref = await SharedPreferences.getInstance();
    user = User.fromJson({});
    user.pref.firstTime = false; // onboarding already seen
    user.pref.userLanguage = 'fr_FR'; // sentinel pref: must survive replay
    await user.setMetadata();
  });

  testWidgets('replay tile reopens intro, keeps local profile/list intact',
      (tester) async {
    // Tall phone viewport so the whole settings sliver (incl. App & data) builds.
    tester.view.physicalSize = const Size(400, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late Directory tmp;
    late String libraryBefore;
    await tester.runAsync(() async {
      tmp = await Directory.systemTemp.createTemp('hiemal_replay_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tmp.path,
      );
      final dir = Directory('${tmp.path}/hiemal')..createSync(recursive: true);
      File('${dir.path}/profile.json').writeAsStringSync(jsonEncode({
        'name': 'replaytester',
        'avatar': 'person',
        'createdAt': '2026-01-01T00:00:00.000',
      }));
      libraryBefore = jsonEncode({
        'schema': 1,
        'watched': {
          '1': {
            'id': 1,
            'title': 'Cold Show',
            'episodes': 3,
            'status': 'watching',
            'score': 8,
            'updatedAt': '2026-01-02T00:00:00.000',
          },
        },
      });
      File('${dir.path}/library.json').writeAsStringSync(libraryBefore);
      await LocalProfileService.i.load();
    });
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    expect(LocalProfileService.i.profile?['name'], 'replaytester');

    await tester.pumpWidget(_host());
    await tester.pump(const Duration(milliseconds: 100));
    tester.takeException();

    expect(find.text(S.current.Replay_onboarding), findsOneWidget);
    await tester.tap(find.text(S.current.Replay_onboarding));
    // IntroScreen loops a snow animation: pump manually, never pumpAndSettle.
    for (var i = 0; i < 50 && find.byType(IntroScreen).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(IntroScreen), findsOneWidget);
    tester.takeException();

    // Only first_time flipped; other prefs and local files untouched.
    bool? firstTime;
    String? language;
    String? libraryAfter;
    String? profileAfter;
    await tester.runAsync(() async {
      final prefs = await SharedPreferences.getInstance();
      final decoded =
          jsonDecode(prefs.getString('user')!) as Map<String, dynamic>;
      final preferences = decoded['preferences'] as Map<String, dynamic>;
      firstTime = preferences['first_time'] as bool?;
      language = preferences['userLanguage'] as String?;
      libraryAfter =
          await File('${tmp.path}/hiemal/library.json').readAsString();
      profileAfter =
          await File('${tmp.path}/hiemal/profile.json').readAsString();
    });
    expect(firstTime, isTrue);
    expect(language, 'fr_FR');
    expect(libraryAfter, libraryBefore);
    expect(profileAfter, contains('replaytester'));
    expect(LocalProfileService.i.profile?['name'], 'replaytester');
    expect(LocalProfileService.i.watchedCount, 1);
  });
}
