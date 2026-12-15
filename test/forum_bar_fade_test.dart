import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/forumpage.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Rect _barRect(WidgetTester tester) => tester.getRect(find.descendant(
    of: find.byType(SliverAppBar), matching: find.byType(AppBar)));

void main() {
  testWidgets(
      'forum: fade tail lives in the pinned bar bottom at rest and scrolled',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});
    // Short viewport: with empty mock data the page is barely taller
    // than a phone screen, so 900dp could not scroll the pill under the
    // bar at all.
    tester.view.physicalSize = const Size(400, 430);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const Scaffold(body: ForumPage()),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(seconds: 1));

      // Discovery pattern: no computed-top Stack overlay fade.
      expect(find.byType(HiemalBelowBarFade), findsNothing);
      expect(find.byType(HiemalTitleRowBackdrop), findsOneWidget);

      final restBar = _barRect(tester);
      // Pinned extent: inset + 56 toolbar + 48 tabs strip + 36 tail.
      expect(restBar.height,
          24 + kToolbarHeight + 48 + HiemalFadeStrip.defaultTail);

      // Backdrop spans the full width for the solid run and ends where
      // the in-bar gradient tail begins (36dp above the bar bottom).
      final backdrop = find.descendant(
          of: find.byType(HiemalTitleRowBackdrop),
          matching: find.byWidgetPredicate(
              (w) => w is ColoredBox && w.color == HiemalPalette.dark.frost));
      final backdropRect = tester.getRect(backdrop);
      expect(backdropRect.left, 0);
      expect(backdropRect.right, 400);
      expect(backdropRect.bottom,
          restBar.bottom - HiemalFadeStrip.defaultTail);

      // Scroll the Anime/Manga pill up under the bar; geometry must not
      // move (a floating bar used to collapse 56dp and strand the fade
      // edge mid-pill).
      final pill = find.text(S.current.Anime_Discussions);
      expect(pill, findsWidgets);
      final pillTopBefore = tester.getRect(pill.first).top;
      await tester.drag(pill.first, const Offset(0, -300));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      // The drag really scrolled the pill up under the bar…
      expect(tester.getRect(pill.first).top, lessThan(pillTopBefore - 100));
      expect(tester.getRect(pill.first).top, lessThan(restBar.bottom));
      // …and the bar geometry did not move with it.
      expect(_barRect(tester), restBar);
      expect(find.byType(HiemalBelowBarFade), findsNothing);
      expect(tester.takeException(), isNull);
    }, () {
      return MockClient((request) async {
        if (request.url.path.contains('forum/boards')) {
          return http.Response('{}', 200,
              headers: {'content-type': 'application/json'});
        }
        return http.Response('<html><body></body></html>', 200,
            headers: {'content-type': 'text/html'});
      });
    });
  });
}
