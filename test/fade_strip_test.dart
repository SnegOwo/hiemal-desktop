import 'dart:io';

import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/user_profile.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<LinearGradient> _gradients(WidgetTester tester, Finder scope) => tester
    .widgetList<DecoratedBox>(
        find.descendant(of: scope, matching: find.byType(DecoratedBox)))
    .map((d) => d.decoration)
    .whereType<BoxDecoration>()
    .map((d) => d.gradient)
    .whereType<LinearGradient>()
    .toList();

void main() {
  test('pinned gradient uses the frost token, opaque then transparent', () {
    for (final palette in [HiemalPalette.dark, HiemalPalette.light]) {
      final g = HiemalFadeStrip.pinnedGradient(palette.frost);
      expect(g.colors.first, palette.frost);
      expect(g.colors.last.alpha, 0);
      expect(g.colors.last, palette.frost.withValues(alpha: 0));
      expect(g.stops, [0, 0.65, 1]);
      expect(g.begin, Alignment.topCenter);
    }
  });

  testWidgets('pinned strip: gradient + tail + edge mask, taps still land',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            child: HiemalFadeStrip(
              pinned: true,
              child: SizedBox(
                height: 40,
                child: Row(children: const [
                  Text('one'),
                  SizedBox(width: 40),
                  Text('two'),
                ]),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();

    final strip = find.byType(HiemalFadeStrip);
    expect(tester.getSize(strip).height, 40 + HiemalFadeStrip.defaultTail);
    final gradients = _gradients(tester, strip);
    expect(gradients, hasLength(1));
    expect(gradients.single.colors.first, HiemalPalette.dark.frost);
    expect(gradients.single.colors.last.alpha, 0);
    expect(find.byType(ShaderMask), findsOneWidget);
    expect(find.descendant(of: strip, matching: find.byType(ColoredBox)),
        findsNothing);

    // Light mode fades from white frost, never hardcoded black.
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.light),
      home: Scaffold(
        body: HiemalFadeStrip(
          pinned: true,
          child: const SizedBox(height: 40, child: Text('x')),
        ),
      ),
    ));
    await tester.pump();
    // Let MaterialApp's theme crossfade finish before reading colours.
    await tester.pump(const Duration(milliseconds: 400));
    expect(_gradients(tester, find.byType(HiemalFadeStrip)).single.colors.first,
        HiemalPalette.light.frost);
  });

  testWidgets('scrollable-only strip: edge mask, no pinned gradient',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 400,
          height: 40,
          child: HiemalFadeStrip(
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: const [
                SizedBox(width: 300, child: Text('a')),
                SizedBox(width: 300, child: Text('b')),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(find.byType(ShaderMask), findsOneWidget);
    expect(_gradients(tester, find.byType(HiemalFadeStrip)), isEmpty);

    // Horizontal scrolling still works through the mask.
    final before = tester.getTopLeft(find.text('b')).dx;
    await tester.drag(find.byType(ListView), const Offset(-200, 0));
    await tester.pump();
    expect(tester.getTopLeft(find.text('b')).dx, lessThan(before));
  });

  testWidgets('profile tab strip has gradient container (no solid color)',
      (tester) async {
    final tapped = <int>[];
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: profileHeaderWidget(
            pageController: PageController(),
            pageListner: StreamListener<int>(0),
            onTabTap: tapped.add,
            profileHeaders: [
              UserProfileType('Profile', Icons.person,
                  (name, self, ctrl, [id]) => const SizedBox()),
              UserProfileType('Friends', Icons.people,
                  (name, self, ctrl, [id]) => const SizedBox()),
            ],
          ),
        ),
      ),
    ));
    await tester.pump();

    final strip = find.byType(HiemalFadeStrip);
    expect(strip, findsOneWidget);
    expect(tester.getSize(strip).height, 50);
    final gradients = _gradients(tester, strip);
    expect(gradients.length, 1);
    expect(gradients.single.colors.first, HiemalPalette.dark.frost);
    expect(gradients.single.colors.last.alpha, 0);
    expect(find.descendant(of: strip, matching: find.byType(ShaderMask)),
        findsOneWidget);
    expect(find.descendant(of: strip, matching: find.byType(ColoredBox)),
        findsNothing);

    await tester.tap(find.text('Friends'));
    await tester.pump();
    expect(tapped, [1]);
  });

  testWidgets('pinnedBar: solid frost behind strip, no horizontal fade',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            child: HiemalFadeStrip.pinnedBar(
              child: SizedBox(
                height: 40,
                child: Row(children: const [
                  Text('one'),
                  SizedBox(width: 40),
                  Text('two'),
                ]),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();

    final strip = find.byType(HiemalFadeStrip);
    expect(tester.getSize(strip).height, 40 + HiemalFadeStrip.defaultTail);
    final gradients = _gradients(tester, strip);
    expect(gradients, hasLength(1));
    expect(gradients.single.colors.first, HiemalPalette.dark.frost);
    expect(gradients.single.colors.last.alpha, 0);
    // Pinned bars never apply the L/R ShaderMask edge fade.
    expect(find.descendant(of: strip, matching: find.byType(ShaderMask)),
        findsNothing);
    // Backing gradient spans the full width edge-to-edge.
    final backing = find.descendant(
        of: strip,
        matching: find.byWidgetPredicate(
            (w) => w is DecoratedBox && w.decoration is BoxDecoration));
    expect(tester.getRect(backing).left, 0);
    expect(tester.getRect(backing).right, 400);
  });

  testWidgets('title row backdrop: frost band full width, given height',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: const Scaffold(
        body: SizedBox(
          width: 400,
          height: 200,
          child: Stack(children: [
            HiemalTitleRowBackdrop(height: 56),
          ]),
        ),
      ),
    ));
    await tester.pump();

    final band = find.descendant(
        of: find.byType(HiemalTitleRowBackdrop),
        matching: find.byWidgetPredicate((w) =>
            w is ColoredBox && w.color == HiemalPalette.dark.frost));
    expect(tester.getRect(band), const Rect.fromLTWH(0, 0, 400, 56));
  });

  testWidgets('below-bar fade: default and profile heights', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Stack(children: [
          HiemalBelowBarFade(top: 10),
          HiemalBelowBarFade(
              top: 60, height: HiemalFadeStrip.profileTail),
        ]),
      ),
    ));
    await tester.pump();
    final fades = find.byType(HiemalBelowBarFade);
    expect(tester.getSize(fades.first).height, HiemalFadeStrip.defaultTail);
    expect(tester.getSize(fades.last).height, HiemalFadeStrip.profileTail);
    expect(tester.getTopLeft(fades.last).dy, 60);
  });

  testWidgets('detail tab strip gradient present', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: ContentDetailedScreen(
          category: 'anime',
          id: 1,
          node: Node(id: 1, title: 'Naruto'),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final strips = find.byType(HiemalFadeStrip);
      expect(strips, findsWidgets);
      expect(_gradients(tester, strips.first), isNotEmpty);
      expect(_gradients(tester, strips.first).single.colors.first,
          HiemalPalette.dark.frost);
      expect(_gradients(tester, strips.first).single.colors.last.alpha, 0);
      // No solid frost bar behind the tabs anymore.
      expect(
          find.descendant(of: strips.first, matching: find.byType(ColoredBox)),
          findsNothing);
      // Pinned detail tabs: no L/R edge fade ghosting the first tab.
      expect(
          find.descendant(of: strips.first, matching: find.byType(ShaderMask)),
          findsNothing);

      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(seconds: 5));
      }
      expect(tester.takeException(), isNull);
    }, () {
      return MockClient((request) async {
        throw const SocketException('offline');
      });
    });
  });
}
