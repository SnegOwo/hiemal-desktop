import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/settings/settingheader.dart';
import 'package:hiemal/pages/settings/themesettings.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/theme/theme.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/user/userpref.dart';
import 'package:hiemal/widgets/background.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/bottomnavbar.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  group('theme preset persistence', () {
    test('fresh and legacy prefs default grain and glass on', () {
      final fresh = UserPreferences.fromJson(null);
      expect(fresh.grainEnabled, isTrue);
      expect(fresh.glassEnabled, isTrue);
      final legacy = UserPreferences.fromJson({});
      expect(legacy.grainEnabled, isTrue);
      expect(legacy.glassEnabled, isTrue);
    });

    test('stored choices and bgPath round-trip', () {
      final stored = UserPreferences.fromJson({
        'grainEnabled': false,
        'glassEnabled': false,
        'bgPath': '/tmp/bg.jpg',
      });
      expect(stored.grainEnabled, isFalse);
      expect(stored.glassEnabled, isFalse);
      expect(stored.bgPath, '/tmp/bg.jpg');
      final json = stored.toJson();
      expect(json['grainEnabled'], isFalse);
      expect(json['glassEnabled'], isFalse);
      expect(json['bgPath'], '/tmp/bg.jpg');
    });
  });

  group('accent colour', () {
    test('defaults stay mono, a picked colour only tints accents', () {
      expect(hiemalAccentColor(UserThemeColor.Grey.name), isNull);
      expect(hiemalAccentColor(UserThemeColor.Black.name), isNull);
      expect(hiemalAccentColor(UserThemeColor.Auto.name), isNull);
      expect(
        hiemalAccentColor(UserThemeColor.Auto.name, dynamicColor: Colors.teal),
        Colors.teal,
      );
      expect(hiemalAccentColor(UserThemeColor.Blue.name), Colors.blue);

      final mono = hiemalColorScheme(Brightness.dark);
      expect(mono.primary, HiemalPalette.dark.glacier);
      expect(mono.surface, HiemalPalette.dark.frost);

      final tinted = hiemalColorScheme(Brightness.dark, accent: Colors.blue);
      final seeded = ColorScheme.fromSeed(
          seedColor: Colors.blue, brightness: Brightness.dark);
      expect(tinted.primary, seeded.primary);
      expect(tinted.secondaryContainer, seeded.secondaryContainer);
      expect(tinted.surface, mono.surface);
      expect(tinted.onSurface, mono.onSurface);
      expect(tinted.surfaceContainerLow, mono.surfaceContainerLow);

      final lightTint =
          hiemalColorScheme(Brightness.light, accent: Colors.blue);
      expect(lightTint.surface, HiemalPalette.light.frost);
      expect(lightTint.onSurface, HiemalPalette.light.glacier);
      expect(lightTint.primary, isNot(HiemalPalette.light.glacier));
    });

    test('a custom picked colour resolves through userDefinedColors', () {
      user.theme.userDefinedColors['4278190335'] = 0xFF00AA55;
      expect(hiemalAccentColor('4278190335'), const Color(0xFF00AA55));
    });
  });

  testWidgets('light settings viewport is frost, not a dark photo',
      (tester) async {
    user.pref.showBg = true; // would previously render the asset photo
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.light),
      home: Scaffold(
        body: SettingsViewport(child: SizedBox.expand()),
      ),
    ));

    expect(find.byType(Image), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is Container && w.color == HiemalPalette.light.frost,
      ),
      findsOneWidget,
    );
    // Glass and grain default on: one blur layer, one grain painter.
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SettingsViewport),
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.foregroundPainter != null,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('glass and grain off remove the blur and the grain',
      (tester) async {
    user.pref
      ..glassEnabled = false
      ..grainEnabled = false;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.light),
      home: Scaffold(
        body: SettingsViewport(child: SizedBox.expand()),
      ),
    ));

    expect(find.byType(BackdropFilter), findsNothing);
    expect(
      find.descendant(
        of: find.byType(SettingsViewport),
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.foregroundPainter != null,
        ),
      ),
      findsNothing,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is Container && w.color == HiemalPalette.light.frost,
      ),
      findsOneWidget,
    );
  });

  testWidgets('sliver header bar is transparent over frost fade in light mode',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.light),
      home: CustomScrollView(
        slivers: [SettingsSliverHeader(title: 'settings')],
      ),
    ));
    final bar = tester.widget<SliverAppBar>(find.byType(SliverAppBar));
    // Transparent app bar: frost canvas backs it, content fades out below.
    expect(bar.backgroundColor, Colors.transparent);
    expect(find.byType(HiemalFadeStrip), findsWidgets);
  });

  testWidgets('custom local background is dimmed by frost at 72%',
      (tester) async {
    final file = File('${Directory.systemTemp.path}/theme_bg_test.jpg')
      ..writeAsBytesSync(File('assets/images/summer.jpg').readAsBytesSync());
    addTearDown(file.deleteSync);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.light),
      home: Builder(
        builder: (c) => Background(
          context: c,
          url: file.path,
          showLocalFile: true,
        ),
      ),
    ));

    expect(find.byType(Image), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.color == HiemalPalette.light.frost.withValues(alpha: .72),
      ),
      findsOneWidget,
    );
  });

  testWidgets('bottom nav capsule is solid frosted pill with shadow',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.light),
      home: Scaffold(bottomNavigationBar: BottomNavBar()),
    ));
    await tester.pump();

    final capsule = tester.widget<Container>(find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).borderRadius == HiemalShape.pill &&
          (w.decoration as BoxDecoration).boxShadow != null &&
          (w.decoration as BoxDecoration).boxShadow!.isNotEmpty &&
          w.constraints?.minHeight == 60,
    ));
    final box = capsule.decoration as BoxDecoration;
    // Single outline lives on foregroundDecoration (exact pill bounds).
    final fg = capsule.foregroundDecoration as BoxDecoration;
    expect((fg.border as Border).top.width, 1);
    expect(box.border, isNull);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.color == HiemalPalette.light.drift.withValues(alpha: .94),
      ),
      findsOneWidget,
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('theme settings exposes bg image, dithering and glass toggles',
      (tester) async {
    tester.view.physicalSize = const Size(400, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      theme: ThemeData(brightness: Brightness.light),
      home: const ThemeSettings(),
    ));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('background image'), findsOneWidget);
    expect(find.text('dithering'), findsOneWidget);
    expect(find.text('glass'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 100));
    final glassRow = find.ancestor(
      of: find.text('glass'),
      matching: find.byType(Row),
    );
    final glassSwitch = find.descendant(
      of: glassRow,
      matching: find.byType(Switch),
    );
    expect(tester.widget<Switch>(glassSwitch).value, isTrue);
    await tester.tap(glassSwitch);
    await tester.pump(const Duration(milliseconds: 100));
    expect(user.pref.glassEnabled, isFalse);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('bottom nav stays solid (fully opaque) with glass off',
      (tester) async {
    user.pref.glassEnabled = false;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.light),
      home: Scaffold(bottomNavigationBar: BottomNavBar()),
    ));
    await tester.pump();

    final capsule = tester.widget<Container>(find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).borderRadius == HiemalShape.pill &&
          (w.decoration as BoxDecoration).boxShadow != null &&
          (w.decoration as BoxDecoration).boxShadow!.isNotEmpty &&
          w.constraints?.minHeight == 60,
    ));
    final box = capsule.decoration as BoxDecoration;
    final fg = capsule.foregroundDecoration as BoxDecoration;
    expect((fg.border as Border).top.width, 1);
    expect(box.border, isNull);
    expect(
      find.byWidgetPredicate(
        (w) => w is Container && w.color == HiemalPalette.light.drift,
      ),
      findsOneWidget,
    );
    expect(find.byType(BackdropFilter), findsNothing);
  });
}
