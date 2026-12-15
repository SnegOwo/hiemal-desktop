import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/homepage.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _headerOpacity(WidgetTester tester) => tester
    .widget<Opacity>(
        find.descendant(of: find.byType(SectionHeaderReveal), matching: find.byType(Opacity)))
    .opacity;

void main() {
  testWidgets('section header reveals once when scrolled into view', (tester) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(children: [
            SizedBox(height: 500),
            SectionHeaderReveal(child: Text('header below fold')),
            SizedBox(height: 500),
          ]),
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('header below fold'), findsOneWidget);
    expect(_headerOpacity(tester), 0);

    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    final mid = _headerOpacity(tester);
    expect(mid, inInclusiveRange(0.0, 1.0));
    final midTransform = tester.widget<Transform>(
      find.descendant(of: find.byType(SectionHeaderReveal), matching: find.byType(Transform)).first,
    );
    expect((midTransform.transform.getTranslation().y), lessThan(12));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_headerOpacity(tester), 1);

    // Scroll away and back: no replay, stays revealed.
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 500));
    await tester.pump(const Duration(milliseconds: 400));
    expect(_headerOpacity(tester), 1);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 400));
    expect(_headerOpacity(tester), 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('snowflake refresh indicator is present with custom child', (tester) async {
    var refreshes = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SnowflakeRefreshIndicator(
          onRefresh: () async => refreshes++,
          child: ListView(children: const [SizedBox(height: 1200, child: Text('row'))]),
        ),
      ),
    ));
    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.byType(SnowflakeRefreshIndicator), findsOneWidget);
    expect(find.byIcon(Icons.ac_unit), findsOneWidget);
    final snowflake = tester.widget<SnowflakeRefreshIndicator>(find.byType(SnowflakeRefreshIndicator));
    expect(snowflake.edgeOffset, kToolbarHeight + 53);
    final positioned = tester.widgetList<Positioned>(find.byType(Positioned)).toList();
    expect(positioned.any((p) => p.top == kToolbarHeight + 53), isTrue);

    // A pull at the top engages the custom indicator and refreshes.
    await tester.drag(find.byType(ListView), const Offset(0, 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.ac_unit), findsOneWidget);
    await tester.pumpAndSettle();
    expect(refreshes, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
      'home: frost backdrop covers the solid top block, fade tail lives '
      'in the bar bottom, and nothing moves when scrolled', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});
    tester.view.physicalSize = const Size(400, 430);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);

    Rect barRect() => tester.getRect(find.descendant(
        of: find.byType(SliverAppBar), matching: find.byType(AppBar)));

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const Scaffold(body: HomePage()),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(seconds: 1));

      // Discovery pattern: no computed-top Stack overlay; the fade tail
      // lives in the pinned bar's bottom gradient (same viewport).
      expect(find.byType(HiemalBelowBarFade), findsNothing);
      expect(find.byType(HiemalTitleRowBackdrop), findsOneWidget);

      final restBar = barRect();
      // Pinned extent: status inset + toolbar + chips strip (53) + tail (36).
      expect(restBar.height,
          24 + kToolbarHeight + 53 + HiemalFadeStrip.defaultTail);

      final backdrop = find.descendant(
          of: find.byType(HiemalTitleRowBackdrop),
          matching: find.byWidgetPredicate(
              (w) => w is ColoredBox && w.color == HiemalPalette.dark.frost));
      final backdropRect = tester.getRect(backdrop);
      expect(backdropRect.left, 0);
      expect(backdropRect.right, 400);
      // Solid run ends where the gradient tail begins (36dp above the
      // bar bottom): backdrop bottom == bar bottom - tail.
      expect(backdropRect.height, 24 + kToolbarHeight + 53);
      expect(backdropRect.bottom,
          restBar.bottom - HiemalFadeStrip.defaultTail);

      // Scroll slightly: the block stays put (a floating bar used to
      // collapse the toolbar 56dp and move the seam).
      await tester.drag(
          find.byType(CustomScrollView), const Offset(0, -120));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(barRect(), restBar);
      tester.takeException();
    }, () => MockClient((_) async => http.Response('{}', 404)));
  });
}
