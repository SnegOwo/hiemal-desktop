import 'dart:async';
import 'dart:io';

import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/side_bar.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/pages/userpop.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host() => MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: const UserPopSlideOpenPage(isSelf: true, isFullScreen: true),
    );

Future<void> _pumpUntil(
    WidgetTester tester, Finder finder, int maxSteps) async {
  for (var i = 0; i < maxSteps && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});
  });

  // Declared first: runs before any local profile exists (singleton state).
  // A never-completing MAL future must hit the 30s timeout and show the
  // error banner instead of spinning forever.
  testWidgets('hanging MAL profile times out to error, not spinner',
      (tester) async {
    UserProfService.i.userProf = Completer<UserProf?>().future;
    await http.runWithClient(() async {
      await tester.pumpWidget(_host());
      await tester.pump(const Duration(seconds: 31));
      await _pumpUntil(
          tester, find.text(S.current.Error_Loading_Content), 50);
      tester.takeException();
    }, () => MockClient((_) async => throw Exception('offline')));

    expect(find.text(S.current.Error_Loading_Content), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('local profile tab resolves locally with no network',
      (tester) async {
    // Tall surface: the header settings row pushes 'your stuff' below the
    // default 800x600 viewport, where the lazy ListView would not build it.
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // Real file IO must run outside the fake-async zone.
    await tester.runAsync(() async {
      final tmp = await Directory.systemTemp.createTemp('hiemal_local_test_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tmp.path,
      );
      await LocalProfileService.i.createProfile(name: 'localtester');
      await LocalProfileService.i.recordWatched(
        1,
        'Test Show',
        episodes: 3,
        status: 'watching',
        score: 8,
      );
    });

    var calls = 0;
    await http.runWithClient(() async {
      await tester.pumpWidget(_host());
      await _pumpUntil(tester, find.text('localtester'), 50);
      tester.takeException();
    }, () => MockClient((_) async {
          calls++;
          throw Exception('offline');
        }));

    expect(find.text('localtester'), findsOneWidget);
    expect(find.text('your stuff'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Test Show'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    tester.takeException();
    expect(find.text('Test Show'), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(calls, 0);
  });

  testWidgets('center list tab opens the local lists, not the profile card',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final tmp = await Directory.systemTemp.createTemp('hiemal_list_test_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tmp.path,
      );
      await LocalProfileService.i.createProfile(name: 'listtester');
      await LocalProfileService.i.recordWatched(
        2,
        'List Show',
        episodes: 5,
        status: 'watching',
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const UserPage(),
      ));
      await _pumpUntil(tester, find.text('List Show'), 50);
      tester.takeException();
    }, () => MockClient((_) async => throw Exception('offline')));

    expect(find.text('your lists'), findsOneWidget);
    expect(find.text('List Show'), findsOneWidget);
    // The profile card (ticket stub) belongs to the profile tab, not this one.
    expect(find.text('local profile'), findsNothing);
    // Let UserPage's opening animation and listener timers finish.
    await tester.pump(const Duration(milliseconds: 20));
  });
}
