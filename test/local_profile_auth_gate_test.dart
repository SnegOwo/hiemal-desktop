import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/userpop.dart';
import 'package:hiemal/screens/local_profile_screen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';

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

void _useTmpDocs(String path) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => path,
  );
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

  // Real-phone bug: an earlier MAL login left status AUTHENTICATED, so the
  // old `status != AUTHENTICATED` local gate was bypassed and the MAL @me
  // future errored ("oopsie, something is broke twin"). The explicit
  // chose-local flag must win regardless of auth status, with zero HTTP.
  testWidgets('authenticated + local flag shows local profile, no HTTP',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    user.status = AuthStatus.AUTHENTICATED;
    await tester.runAsync(() async {
      final tmp = await Directory.systemTemp.createTemp('hiemal_authgate_');
      _useTmpDocs(tmp.path);
      await LocalProfileService.i.createProfile(name: 'authtester');
    });
    expect(LocalProfileService.i.useLocal, isTrue);
    expect(user.status, AuthStatus.AUTHENTICATED);

    var calls = 0;
    await http.runWithClient(() async {
      await tester.pumpWidget(_host());
      await _pumpUntil(
          tester, find.byType(LocalProfileScreen), 50);
      tester.takeException();
    }, () => MockClient((_) async {
          calls++;
          throw Exception('offline');
        }));

    expect(find.byType(LocalProfileScreen), findsOneWidget);
    expect(find.text('authtester'), findsOneWidget);
    expect(find.text(S.current.Error_Loading_Content), findsNothing);
    expect(calls, 0);
  });

  // Corrupt profile.json with the flag set: local screen with a default
  // profile, never a fall-through to the MAL error.
  testWidgets('corrupt profile.json + flag shows local screen, no MAL error',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    user.status = AuthStatus.AUTHENTICATED;
    await tester.runAsync(() async {
      final tmp = await Directory.systemTemp.createTemp('hiemal_corrupt_');
      _useTmpDocs(tmp.path);
      final dir = Directory('${tmp.path}/hiemal')
        ..createSync(recursive: true);
      File('${dir.path}/profile.json').writeAsStringSync('{not json!!');
      await LocalProfileService.i.load();
    });
    expect(LocalProfileService.i.useLocal, isTrue);

    var calls = 0;
    await http.runWithClient(() async {
      await tester.pumpWidget(_host());
      await _pumpUntil(tester, find.byType(LocalProfileScreen), 50);
      tester.takeException();
    }, () => MockClient((_) async {
          calls++;
          throw Exception('offline');
        }));

    expect(find.byType(LocalProfileScreen), findsOneWidget);
    expect(find.text(S.current.Error_Loading_Content), findsNothing);
    expect(calls, 0);
  });

  // The fix's other half: once MAL auth cleared the flag, the same gate
  // must fall through to the MAL profile even though a local profile
  // still exists on disk.
  testWidgets('authenticated + cleared flag shows MAL profile, not local',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    user.status = AuthStatus.AUTHENTICATED;
    user.authResponse = AuthResponse(
      accessToken: 'tok',
      tokenType: 'Bearer',
      expiresIn: 3600,
      createdTime: DateTime.now(),
    );
    await tester.runAsync(() async {
      final tmp = await Directory.systemTemp.createTemp('hiemal_malgate_');
      _useTmpDocs(tmp.path);
      await LocalProfileService.i.createProfile(name: 'localtester');
      await LocalProfileService.i.clearLocalChoice();
    });
    expect(LocalProfileService.i.hasProfile, isTrue);
    expect(LocalProfileService.i.useLocal, isFalse);

    await http.runWithClient(() async {
      await tester.pumpWidget(_host());
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      tester.takeException();
    }, () => MockClient((_) async => http.Response('{}', 500)));

    expect(find.byType(LocalProfileScreen), findsNothing);
  });
}
