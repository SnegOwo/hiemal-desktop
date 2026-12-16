import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/constant.dart';import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/background.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

Rect _barRect(WidgetTester tester) => tester.getRect(
    find.descendant(of: find.byType(SliverAppBar), matching: find.byType(AppBar)));

Finder get _stripFinder => find.descendant(
    of: find.byType(SliverPersistentHeader),
    matching: find.byType(HiemalFadeStrip));

/// Discovery-pattern chrome: the toolbar and the tab strip are two static
/// pinned slivers on one frost run. Nothing collapse-driven sits between
/// them, so no row can go transparent at any offset or speed.
void main() {
  testWidgets('detail phone chrome: no seam between toolbar and tabs',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
        fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test');
    await S.load(const Locale('en'));
    user = User.fromJson({});
    // runAsync (the pixel probe) lets the cache manager's path_provider
    // calls complete; give them a directory instead of failing the test.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => '.');

    // Short viewport: the page must overflow so the strip actually pins.
    tester.view.physicalSize = const Size(400, 320);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);

    final key = GlobalKey();
    final palette = HiemalPalette.dark;
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        // White page behind everything: a transparent seam row in the
        // chrome paints white instead of frost and fails the probe below.
        theme: hiemalThemeData(hiemalColorScheme(Brightness.dark))
            .copyWith(scaffoldBackgroundColor: Colors.white),
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: RepaintBoundary(
          key: key,
          child: ContentDetailedScreen(
            category: 'anime',
            id: 1,
            node: Node(id: 1, title: 'Steel Ball Run'),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      while (tester.takeException() != null) {}

      // Static toolbar: it paints its own frost and has no flexible space,
      // so no artwork or collapse-driven rect can sit behind it.
      final bar = _barRect(tester);
      expect(bar.top, 0);
      expect(bar.height, 24 + kToolbarHeight,
          reason: 'status inset + one static toolbar');
      final appBar = tester.widget<SliverAppBar>(find.byType(SliverAppBar));
      expect(appBar.backgroundColor, palette.frost);
      expect(appBar.flexibleSpace, isNull);
      expect(find.byType(HiemalTitleRowBackdrop), findsNothing,
          reason: 'no offset-driven backdrop in the phone chrome');
      expect(find.byType(HiemalBelowBarFade), findsNothing,
          reason: 'no overlay with a computed top');
      // Expanded: the artwork starts where the toolbar ends.
      expect(tester.getRect(find.byType(Background).first).top,
          closeTo(bar.bottom, 0.01),
          reason: 'artwork must not run behind the toolbar');

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -200));
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      while (tester.takeException() != null) {}

      // Max offset: the strip is pinned flush against the toolbar.
      final maxBar = _barRect(tester);
      final strip = tester.getRect(_stripFinder.first);
      expect(strip.top, closeTo(maxBar.bottom, 0.01),
          reason: 'a gap between toolbar and tabs reopens the slit');
      expect(strip.height, 40 + HiemalFadeStrip.defaultTail,
          reason: '40 skeleton strip + the in-strip 36dp fade tail');
      final fade = tester.widget<HiemalFadeStrip>(_stripFinder.first);
      expect(fade.solidToBottom, isFalse,
          reason: 'the tail lives inside the pinned tab header');

      // Pixel probe across the joint and the strip's first rows (glyph-free
      // at this height): frost everywhere, never the white page.
      final joint = maxBar.bottom.round();
      for (var x = 20; x < 380; x += 40) {
        final column = await _column(tester, key, x, joint - 3, joint + 4);
        expect(column.every((v) => v <= 20), isTrue,
            reason: 'x$x: transparent row at the toolbar|tabs joint: $column');
      }

      await tester.pumpWidget(const SizedBox());
      // runAsync let the image cache manager schedule its 10s cleanup timer;
      // advance past it so no timer outlives the test.
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 11));
      }
    }, () => MockClient((request) async {
          if (request.url.path.contains('animelist') ||
              request.url.path.contains('mangalist')) {
            return http.Response('{"data": [], "paging": {}}', 200);
          }
          return http.Response('{}', 404);
        }));
    tester.takeException();
  });
}
