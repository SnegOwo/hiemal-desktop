import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/screens/intro/introscreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 1x1 transparent PNG, enough for Image.file to decode.
const _png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8'
    'z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    user = User.fromJson({});
  });

  testWidgets('onboarding preview card shows the local profile picture',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final tmp = await Directory.systemTemp.createTemp('hiemal_intro_pic_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tmp.path,
      );
      await LocalProfileService.i.createProfile(name: 'Tester', avatar: 'star');
      final source = File('${tmp.path}/picked.png')
        ..writeAsBytesSync(base64Decode(_png));
      await LocalProfileService.i.setPicture(source.path);
    });

    await S.load(const Locale('en'));
    await tester.pumpWidget(const MaterialApp(home: IntroScreen(index: 1)));
    // Let initState's real file IO (profile + avatar) finish.
    await tester.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    final preview = find.byWidgetPredicate(
        (w) => w is CircleAvatar && w.radius == 26);
    for (var i = 0; i < 50 && preview.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(
        tester.widget<CircleAvatar>(preview).backgroundImage, isA<FileImage>());
  });

  // Blank ticket regression: an existing profile with an empty name must
  // reopen as "not created" — create stays disabled until a name is typed.
  testWidgets('create button disabled until name non-empty',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final tmp = await Directory.systemTemp.createTemp('hiemal_intro_name_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tmp.path,
      );
      final dir = Directory('${tmp.path}/hiemal')
        ..createSync(recursive: true);
      File('${dir.path}/profile.json')
          .writeAsStringSync('{"name":"","avatar":"person"}');
      await LocalProfileService.i.load();
    });

    await S.load(const Locale('en'));
    await tester.pumpWidget(const MaterialApp(home: IntroScreen(index: 1)));
    await tester.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });

    final button = find.ancestor(
      of: find.text(S.current.intro_create_profile),
      matching: find.byType(HiemalPressable),
    );
    expect(button, findsOneWidget);
    expect(tester.widget<HiemalPressable>(button).onTap, isNull);

    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).maxLength, 24);
    await tester.enterText(field, 'ada');
    await tester.pump();
    expect(tester.widget<HiemalPressable>(button).onTap, isNotNull);

    await tester.tap(button);
    await tester.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    expect(LocalProfileService.i.profile?['name'], 'ada');
  });
}
