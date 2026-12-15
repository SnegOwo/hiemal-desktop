import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/seasonal_screen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// A 503 (not a SocketException) so MalConnect's retry never schedules timers.
MockClient offlineClient() =>
    MockClient((_) async => http.Response('offline', 503));

Rect barRect(WidgetTester tester) => tester.getRect(find.descendant(
    of: find.byType(SliverAppBar), matching: find.byType(AppBar)));

Future<void> pumpWidgetAway(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(seconds: 2));
  }
}

void main() {
  testWidgets('seasonal: title row and tab strip fully visible, bar static',
      (tester) async {
    final year = DateTime.now().year + 1;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
        fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test');
    await S.load(const Locale('en'));
    user = User.fromJson({});
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: SeasonalScreen(seasonType: SeasonType.WINTER, year: year),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(seconds: 1));

      const topInset = 24.0;
      const stripHeight = 48.0; // text-only TabBar preferred height
      final restBar = barRect(tester);
      // Static pinned extent: inset + 56 toolbar + 48 tab strip + 36 tail.
      expect(restBar.top, 0);
      expect(restBar.height,
          topInset + kToolbarHeight + stripHeight + HiemalFadeStrip.defaultTail);

      // Title row fully below the status inset, inside the toolbar.
      final title = tester.getRect(find.text(S.current.Seasonal));
      expect(title.top, greaterThanOrEqualTo(topInset));
      expect(title.bottom, lessThanOrEqualTo(topInset + kToolbarHeight));

      // Selected season tab intact in the strip below the title row,
      // above the fade tail (not clipped by the screen edge or tail).
      final tab = tester.getRect(find.text('Winter $year'));
      expect(tab.top, greaterThanOrEqualTo(topInset + kToolbarHeight));
      expect(tab.bottom,
          lessThanOrEqualTo(topInset + kToolbarHeight + stripHeight));

      // Season artwork backs only the title row: it ends where the tab
      // strip begins instead of peeking above/below the tabs.
      final art = find.descendant(
          of: find.byType(SliverAppBar), matching: find.byType(Image));
      final artRect = tester.getRect(art);
      expect(artRect.top, 0);
      expect(artRect.bottom, topInset + kToolbarHeight);

      // Search affordance still present in the title row.
      expect(
          find.descendant(
              of: find.byType(SliverAppBar),
              matching: find.byIcon(Icons.search)),
          findsOneWidget);

      // Scrolling the body must not move/collapse the pinned bar.
      await tester.drag(find.byType(TabBarView), const Offset(0, -300));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(barRect(tester), restBar);
      expect(tester.takeException(), isNull);

      await pumpWidgetAway(tester);
    }, offlineClient);
  });
}
