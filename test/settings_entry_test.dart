import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/settings/optiontile.dart';
import 'package:hiemal/pages/settings_page.dart';
import 'package:hiemal/screens/local_profile_screen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/widgets/homeappbar.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(Widget home) => MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: home,
    );

/// 1x1 transparent PNG, enough for Image.file to decode.
const _png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8'
    'z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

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

  testWidgets('local profile shows a labeled settings row in the header area',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(const LocalProfileScreen()));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('settings'), findsOneWidget);
    expect(find.byTooltip('settings'), findsOneWidget);
    // Header area: the row sits above the stats section.
    expect(
      tester.getTopLeft(find.text('settings')).dy,
      lessThan(tester.getTopLeft(find.text('your stuff')).dy),
    );
  });

  testWidgets('tapping the local settings row opens SettingsPage',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(const LocalProfileScreen()));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('settings'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsPage), findsOneWidget);
  });

  testWidgets('ticket card renders the chosen avatar icon', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final tmp = await Directory.systemTemp.createTemp('hiemal_avatar_test_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tmp.path,
      );
      await LocalProfileService.i
          .createProfile(name: 'icontester', avatar: 'star');
    });
    await tester.pumpWidget(_host(const LocalProfileScreen()));
    for (var i = 0;
        i < 50 && find.byIcon(Icons.star_rounded).evaluate().isEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }

    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    expect(find.byIcon(Icons.person_rounded), findsNothing);
  });

  testWidgets('ticket card prefers the profile picture over the avatar icon',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final tmp = await Directory.systemTemp.createTemp('hiemal_picture_test_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tmp.path,
      );
      await LocalProfileService.i
          .createProfile(name: 'phototester', avatar: 'star');
      final source = File('${tmp.path}/picked.png')
        ..writeAsBytesSync(base64Decode(_png));
      await LocalProfileService.i.setPicture(source.path);
    });
    await tester.pumpWidget(_host(const LocalProfileScreen()));
    // Let _load's real file IO (avatar file) finish.
    await tester.runAsync(() async {
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    final photo = find.byWidgetPredicate(
        (w) => w is Image && w.image is FileImage);
    for (var i = 0; i < 50 && photo.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(photo, findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsNothing);
  });

  testWidgets('settings option tiles use a 22dp icon and a fixed title gap',
      (tester) async {
    tester.view.physicalSize = const Size(320, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(Scaffold(
      body: OptionTile(
        text: 'dub settings',
        desc: 'a long description that would collide with a wide glyph',
        iconData: Icons.mic,
        onPressed: () {},
      ),
    )));

    expect(tester.takeException(), isNull);
    expect(tester.widget<Icon>(find.byIcon(Icons.mic)).size, 22);
    final tile = tester.widget<ListTile>(find.byType(ListTile));
    expect(tile.horizontalTitleGap, 12);
    expect(tile.minLeadingWidth, 22);
    final icon = tester.getRect(find.byIcon(Icons.mic));
    final title = tester.getRect(find.text('dub settings'));
    expect(title.left, greaterThanOrEqualTo(icon.right));
  });

  testWidgets('home app bar gear keeps its Settings tooltip',
      (tester) async {
    await tester.pumpWidget(_host(const Scaffold(body: AppBarHome())));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byTooltip(S.current.Settings), findsOneWidget);
  });
}
