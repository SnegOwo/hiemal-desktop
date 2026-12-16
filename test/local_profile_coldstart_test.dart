import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/homescreen.dart';
import 'package:hiemal/user/user.dart';

Widget _host() => MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: HomeScreen(pageIndex: phoneProfileIndex),
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});
    // Post-onboarding state (IntroScreen._finish): no feature showcase.
    user.pref.firstTime = false;
    user.pref.firstTimePref.bg = false;
    user.pref.firstTimePref.news = false;
    user.pref.firstTimePref.homePageSize = false;
    user.pref.firstTimePref.prefferedTitle = false;
    user.pref.firstTimePref.startUpPage = false;
    user.pref.firstTimePref.themeV3 = false;
  });

  // Cold start on a real phone: profile.json exists on disk (written at
  // onboarding) but main()'s load() never populated the in-memory service
  // (it shares a try/catch with dotenv/StreamUtils). The real phone tab
  /// route (HomeScreen pageIndex 4) must still find the local profile
  // without any HTTP.
  testWidgets('cold-start disk-only local profile opens via real tab route',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.runAsync(() async {
      final tmp = await Directory.systemTemp.createTemp('hiemal_cold_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tmp.path,
      );
      // Disk-only profile: deliberately no createProfile()/load() call,
      // so LocalProfileService.hasProfile is still false here.
      final dir = Directory('${tmp.path}/hiemal')..createSync(recursive: true);
      File('${dir.path}/profile.json').writeAsStringSync(jsonEncode({
        'name': 'coldtester',
        'avatar': 'person',
        'createdAt': '2026-01-01T00:00:00.000',
      }));
      File('${dir.path}/library.json').writeAsStringSync(jsonEncode({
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
      }));
      // Warm HiemalApi's singleton (HomeScreen post-frame touches the schedule
      // future) so its one-off background fetch is not counted below.
      await http.runWithClient(() async {
        await HiemalApi.i.scheduleForMalIds.then((_) {}, onError: (_) {});
      }, () => MockClient((_) async => throw Exception('offline')));
    });

    var calls = 0;
    await tester.runAsync(() =>
        http.runWithClient(() async {
          await tester.pumpWidget(_host());
          for (var i = 0;
              i < 200 && find.text('coldtester').evaluate().isEmpty;
              i++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await tester.pump();
          }
          await tester.pump(const Duration(milliseconds: 50));
        }, () => MockClient((_) async {
              calls++;
              throw Exception('offline');
            })));
    tester.takeException();

    expect(find.text('coldtester'), findsOneWidget);
    expect(find.text('your stuff'), findsOneWidget);
    expect(find.text(S.current.Error_Loading_Content), findsNothing);
    expect(calls, 0);
  });
}
