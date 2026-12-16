import 'dart:ui' show ImageByteFormat;

import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _barHeight = 84.0; // status strip 48 + fade tail 36

/// Brightness of one pixel column between [y0] and [y1] inclusive.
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

/// Biggest drop from one row to the next (a dark line drawn over content).
int _maxDrop(List<int> c) {
  var worst = 0;
  for (var i = 1; i < c.length; i++) {
    final d = c[i - 1] - c[i];
    if (d > worst) worst = d;
  }
  return worst;
}

Widget _frame(GlobalKey key, Widget child) => MaterialApp(
      theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
      home: RepaintBoundary(
        key: key,
        child: SizedBox(width: 200, height: 200, child: child),
      ),
    );

void main() {
  testWidgets('pinned strip + below-bar fade is one gradient, no seam line',
      (tester) async {
    final key = GlobalKey();
    // Bright "content" stands in for a poster scrolling under the bar.
    Widget harness(bool solidToBottom) => _frame(
          key,
          Stack(children: [
            const Positioned.fill(child: ColoredBox(color: Colors.white)),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: _barHeight,
              child: HiemalFadeStrip.pinnedBar(
                solidToBottom: solidToBottom,
                child: const SizedBox(height: 48),
              ),
            ),
            const HiemalBelowBarFade(top: _barHeight),
          ]),
        );

    // The shipped wiring (solid strip + overlay): brightness only ever rises
    // downwards, so nothing cuts a dark band across the content.
    await tester.pumpWidget(harness(true));
    await tester.pump();
    final fixed = await _column(tester, key, 100, 60, 120);
    expect(_maxDrop(fixed), lessThanOrEqualTo(2),
        reason: 'solid strip + overlay still draws a line: $fixed');

    // The old wiring: the strip fades out inside the bar and the overlay
    // starts opaque, so alpha jumps 0 -> 1 at the shared edge.
    await tester.pumpWidget(harness(false));
    await tester.pump();
    final broken = await _column(tester, key, 100, 60, 120);
    expect(_maxDrop(broken), greaterThan(20),
        reason: 'regression: this test no longer reproduces the seam');

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('title backdrop bottom edge is soft while translucent',
      (tester) async {
    final key = GlobalKey();
    for (final opacity in [0.25, 0.5, 0.75, 1.0]) {
      await tester.pumpWidget(_frame(
        key,
        Stack(children: [
          const Positioned.fill(child: ColoredBox(color: Colors.white)),
          HiemalTitleRowBackdrop(height: 80, opacity: opacity),
        ]),
      ));
      await tester.pump();
      final column = await _column(tester, key, 100, 0, 100);
      if (opacity == 1.0) {
        // Fully collapsed: the band is a solid bar, flush at its bottom.
        expect(column.first, lessThanOrEqualTo(1));
        expect(column[79], lessThanOrEqualTo(1));
      } else {
        // Translucent band: no straight line where it ends over the artwork.
        expect(_maxDrop(column), lessThanOrEqualTo(8),
            reason: 'hard bottom edge at opacity $opacity: $column');
      }
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a list row draws its poster once, and the bar is flush',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});

    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exception is NetworkImageLoadException) return;
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: Scaffold(
          body: ContentAllWidget(
            dynContent: BaseNode(
              content: AnimeDetailed(
                  id: 1,
                  title: 'Steel Ball Run: JoJo no Kimyou na Bouken Season 2',
                  mainPicture: Picture(large: 'https://x.test/a.jpg')),
              myListStatus: MyAnimeListStatus(
                  status: 'watching', numEpisodesWatched: 3),
            ),
            myListStatus:
                MyAnimeListStatus(status: 'watching', numEpisodesWatched: 3),
            index: 0,
          ),
        ),
      ));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final row = find.byType(ContentAllWidget);
      expect(row, findsOneWidget);
      expect(
          find.descendant(of: row, matching: find.byType(AvatarAspect)),
          findsOneWidget,
          reason: 'the poster is drawn as one image, not two fragments');
      final rowRect = tester.getRect(row);
      final posterRect = tester.getRect(
          find.descendant(of: row, matching: find.byType(AvatarAspect)));
      expect(rowRect.contains(posterRect.topLeft), isTrue);
      expect(rowRect.contains(posterRect.bottomRight - const Offset(1, 1)),
          isTrue,
          reason: 'the poster overflows its row');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () => MockClient((_) async => http.Response('{}', 404)));
    FlutterError.onError = previous;
    tester.takeException();
  });

  testWidgets('user list fade tail lives in the pinned bar bottom',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});
    user.status = AuthStatus.AUTHENTICATED;
    user.authResponse = AuthResponse(
      accessToken: 'token',
      tokenType: 'Bearer',
      expiresIn: 100000,
      createdTime: DateTime.now(),
    );
    StreamUtils.i.init();
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const UserPage(),
      ));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      while (tester.takeException() != null) {}
      final bar = tester.getRect(find.byType(AppBar).first);
      // Discovery pattern: no computed-top overlay; 56 toolbar + 48 strip
      // + 36 tail in the pinned bar itself (padding top is 0 here).
      expect(find.byType(HiemalBelowBarFade), findsNothing);
      expect(bar.height,
          kToolbarHeight + 48 + HiemalFadeStrip.defaultTail);
      final backdrop = find.descendant(
          of: find.byType(HiemalTitleRowBackdrop),
          matching: find.byWidgetPredicate(
              (w) => w is ColoredBox && w.color == HiemalPalette.dark.frost));
      expect(tester.getRect(backdrop).bottom,
          bar.bottom - HiemalFadeStrip.defaultTail,
          reason: 'solid run must end where the in-bar fade begins');
      final strip = tester.widget<HiemalFadeStrip>(find
          .descendant(
              of: find.byType(SliverAppBar), matching: find.byType(HiemalFadeStrip))
          .first);
      expect(strip.solidToBottom, isFalse,
          reason: 'no overlay follows, so the strip gradient must fade');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () => MockClient((request) async {
          if (request.url.toString().contains('animelist')) {
            return http.Response('{"data": [], "paging": {}}', 200);
          }
          return http.Response('{}', 404);
        }));
    tester.takeException();
  });
}
