import 'dart:ui' show ImageByteFormat;

import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/explorepage.dart';
import 'package:hiemal/pages/forumpage.dart';
import 'package:hiemal/pages/homepage.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Brightness of one pixel column of the [key] boundary, rows [y0]..[y1].
Future<List<int>> _column(
    WidgetTester tester, GlobalKey key, int x, int y0, int y1) async {
  late List<int> out;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    final data = (await image.toByteData(format: ImageByteFormat.rawRgba))!;
    final w = image.width;
    out = [
      for (var y = y0; y <= y1; y++)
        (0.299 * data.getUint8((y * w + x) * 4) +
                0.587 * data.getUint8((y * w + x) * 4 + 1) +
                0.114 * data.getUint8((y * w + x) * 4 + 2))
            .round()
    ];
  });
  return out;
}

int _maxDrop(List<int> c) {
  var worst = 0;
  for (var i = 1; i < c.length; i++) {
    final d = c[i - 1] - c[i];
    if (d > worst) worst = d;
  }
  return worst;
}

Rect _barRect(WidgetTester tester) => tester.getRect(
    find.descendant(of: find.byType(SliverAppBar), matching: find.byType(AppBar)));

/// The painted gradient box of a [HiemalBelowBarFade] (its rect may paint
/// above the widget's own rect when an overlap is set).
Rect _fadePaintedRect(WidgetTester tester, Finder fade) => tester.getRect(
    find.descendant(of: fade, matching: find.byType(DecoratedBox)).first);

void main() {
  testWidgets('overlap fade paints over the joint: no slit at fractional bar bottom',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
        fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://x.test');
    await S.load(const Locale('en'));
    user = User.fromJson({});

    final key = GlobalKey();
    // Fractional bar bottom (120.3): on a real phone inset x DPR lands
    // here, and two layers ending/starting at the same fractional edge
    // anti-alias against the bright page behind them, opening a slit.
    const stripHeight = 84.0;
    const barBottom = stripHeight + HiemalFadeStrip.defaultTail + 0.3;
    await tester.pumpWidget(MaterialApp(
      theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
      home: RepaintBoundary(
        key: key,
        child: const SizedBox(
          width: 200,
          height: 260,
          child: Stack(children: [
            Positioned.fill(child: ColoredBox(color: Colors.white)),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: barBottom,
              child: HiemalFadeStrip.pinnedBar(
                solidToBottom: true,
                child: SizedBox(height: stripHeight),
              ),
            ),
            HiemalBelowBarFade(top: barBottom, overlap: 2),
          ]),
        ),
      ),
    ));
    await tester.pump();

    final fade = find.byType(HiemalBelowBarFade);
    expect(tester.getRect(fade).top, barBottom,
        reason: 'widget rect stays flush with the bar bottom');
    final painted = _fadePaintedRect(tester, fade);
    expect(painted.top, closeTo(barBottom - 2, 0.01),
        reason: 'paint overlaps the bar bottom edge');
    expect(painted.bottom, closeTo(barBottom + HiemalFadeStrip.defaultTail, 0.01));

    final column =
        await _column(tester, key, 100, barBottom.toInt() - 20, barBottom.toInt() + 45);
    expect(_maxDrop(column), lessThanOrEqualTo(2),
        reason: 'alpha must fall monotonically through the joint: $column');
    expect(column[22], lessThanOrEqualTo(20),
        reason: 'no bright slit row at the joint: $column');
    await tester.pumpWidget(const SizedBox());
  });

  Future<void> probeHost(
    WidgetTester tester, {
    required String name,
    required Widget host,
    required Finder Function() dragTarget,
    required bool expectBelowFade,
  }) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    final key = GlobalKey();
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: Scaffold(
          body: RepaintBoundary(
            key: key,
            child: Stack(children: [
              // Bright page behind the host: any uncovered row or alpha
              // jump at the seam shows up as a bright pixel.
              const Positioned.fill(child: ColoredBox(color: Colors.white)),
              host,
            ]),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(seconds: 1));
      while (tester.takeException() != null) {}

      Rect? restBar;
      for (var offset = 0; offset <= 3; offset++) {
        final bar = _barRect(tester);
        restBar ??= bar;
        expect(bar, restBar,
            reason: '$name: bar geometry must not move while scrolling');
        expect(bar.top, 0, reason: '$name: bar covers from the top edge');
        if (expectBelowFade) {
          final fade = find.byType(HiemalBelowBarFade);
          expect(fade, findsOneWidget, reason: name);
          // Widget rect flush; paint overlaps the joint by 2dp.
          expect(tester.getRect(fade).top, bar.bottom, reason: name);
          final painted = _fadePaintedRect(tester, fade);
          expect(painted.top, closeTo(bar.bottom - 2, 0.01), reason: name);
          expect(painted.bottom,
              closeTo(bar.bottom + HiemalFadeStrip.defaultTail, 0.01),
              reason: name);
          final strip = tester.widget<HiemalFadeStrip>(find
              .descendant(
                  of: find.byType(SliverAppBar),
                  matching: find.byType(HiemalFadeStrip))
              .first);
          expect(strip.solidToBottom, isTrue,
              reason: '$name: strip must be solid where the fade joins');
        } else {
          // Explore: single viewport, backdrop ends where the fade
          // begins (36dp above the bar bottom) and the gradient owns
          // the tail over the scrolling content.
          final backdrop = find.descendant(
              of: find.byType(HiemalTitleRowBackdrop),
              matching: find.byType(ColoredBox));
          expect(tester.getRect(backdrop).bottom,
              closeTo(bar.bottom - HiemalFadeStrip.defaultTail, 0.01),
              reason: '$name: backdrop ends where the fade begins');
          expect(find.byType(HiemalBelowBarFade), findsNothing, reason: name);
        }

        // Pixel column across the seam: solid frost through the joint
        // (no slit), at a column clear of the chips/title row. Nested
        // hosts: solid to the bar bottom, fade head just below it.
        // Explore: solid through the picker, fade head one row below
        // the picker's bottom edge (the rest of its tail fades over
        // whatever content scrolls under it).
        final bottom = bar.bottom.round();
        // In-bar-fade hosts: probe at x6 (clear of chips/tab glyphs,
        // which reach the right edge) in the rows just above the strip
        // bottom (clear of the tab indicator's bottom 2px).
        final seam = expectBelowFade
            ? await _column(tester, key, 392, bottom - 30, bottom + 1)
            : await _column(tester, key, 6, bottom - 45, bottom - 39);
        expect(seam.every((v) => v <= 20), isTrue,
            reason: '$name offset $offset: slit in seam band: $seam');
        // Status-inset strip at the very top must be frost too.
        final topStrip = await _column(tester, key, 200, 0, 6);
        expect(topStrip.every((v) => v <= 20), isTrue,
            reason: '$name offset $offset: status inset uncovered: $topStrip');

        if (offset == 3) break;
        final target = dragTarget();
        if (target.evaluate().isEmpty) break;
        await tester.drag(target.first, const Offset(0, -160));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        while (tester.takeException() != null) {}
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () => MockClient((request) async {
          if (request.url.path.contains('forum/boards')) {
            return http.Response('{}', 200,
                headers: {'content-type': 'application/json'});
          }
          if (request.url.path.contains('animelist') ||
              request.url.path.contains('mangalist')) {
            return http.Response('{"data": [], "paging": {}}', 200);
          }
          return http.Response('{}', 404);
        }));
    tester.takeException();
  }

  testWidgets('home: frost continuous top->bar->fade at every offset',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
        fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://x.test');
    await S.load(const Locale('en'));
    user = User.fromJson({});
    addTearDown(tester.view.reset);
    await probeHost(tester,
        name: 'home',
        host: const HomePage(),
        dragTarget: () => find.byType(CustomScrollView),
        expectBelowFade: false);
  });

  testWidgets('forum: frost continuous top->bar->fade at every offset',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
        fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://x.test');
    await S.load(const Locale('en'));
    user = User.fromJson({});
    addTearDown(tester.view.reset);
    await probeHost(tester,
        name: 'forum',
        host: const ForumPage(),
        dragTarget: () => find.text(S.current.Anime_Discussions),
        expectBelowFade: false);
  });

  testWidgets('list: frost continuous top->bar->fade at every offset',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
        fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://x.test');
    await S.load(const Locale('en'));
    user = User.fromJson({});
    user.status = AuthStatus.AUTHENTICATED;
    user.authResponse = AuthResponse(
        accessToken: 'token',
        tokenType: 'Bearer',
        expiresIn: 100000,
        createdTime: DateTime.now());
    StreamUtils.i.init();
    addTearDown(tester.view.reset);
    await probeHost(tester,
        name: 'list',
        host: const UserPage(),
        dragTarget: () => find.byType(TabBarView),
        expectBelowFade: false);
  });

  testWidgets('explore: frost covers status inset + title + picker, fades 36dp',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
        fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://x.test');
    await S.load(const Locale('en'));
    user = User.fromJson({});
    addTearDown(tester.view.reset);
    await probeHost(tester,
        name: 'explore',
        host: const ExplorePage(),
        dragTarget: () => find.byType(CustomScrollView),
        expectBelowFade: false);
  });
}
