import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/settings_page.dart';
import 'package:hiemal/pages/settings/customsettings.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Luminance grid of the [key] boundary (1px per dp), rows [y0]..[y1],
/// columns [x0]..[x1]. Dark frost is black (0), so any tile showing
/// through the title row reads as a non-zero pixel.
Future<List<List<int>>> _lumGrid(
  WidgetTester tester,
  GlobalKey key, {
  required int x0,
  required int x1,
  required int y0,
  required int y1,
}) async {
  late List<List<int>> out;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    final data = (await image.toByteData(format: ImageByteFormat.rawRgba))!;
    final w = image.width;
    int lum(int x, int y) => (0.299 * data.getUint8((y * w + x) * 4) +
            0.587 * data.getUint8((y * w + x) * 4 + 1) +
            0.114 * data.getUint8((y * w + x) * 4 + 2))
        .round();
    out = [
      for (var y = y0; y <= y1; y++) [for (var x = x0; x <= x1; x++) lum(x, y)],
    ];
  });
  return out;
}

Rect _barRectOf(WidgetTester tester, Finder scope) => tester.getRect(
    find.descendant(of: scope, matching: find.byType(AppBar)));

/// Rows inside [title] that actually painted bright glyph pixels.
/// On device the title sat inside the bottom fade slot and only the
/// rows above the toolbar bottom survived the frost painted over it
/// (6 of 28 rows in this harness), while the widget rect looked fine.
Future<int> _paintedTitleRows(
    WidgetTester tester, GlobalKey key, Rect title) async {
  final grid = await _lumGrid(tester, key,
      x0: title.left.floor(),
      x1: title.right.ceil() - 1,
      y0: title.top.floor(),
      y1: title.bottom.ceil() - 1);
  return grid
      .where((row) => row.where((v) => v > 100).length > 10)
      .length;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=x');
    await S.load(const Locale('en'));
    user = User.fromJson({});
  });

  Future<GlobalKey> pumpSettings(WidgetTester tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: RepaintBoundary(key: key, child: const SettingsPage()),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    return key;
  }

  // This golden test runs first in the file on purpose: the version
  // card's logo asset decodes async during the first pump, so later
  // pumps in the process show it while the first does not.
  testWidgets('compact goldens: full Settings glyphs, rest and scrolled, '
      'inset 24 and 48', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final inset in [24.0, 48.0]) {
      tester.view.padding = FakeViewPadding(top: inset);
      tester.view.viewPadding = FakeViewPadding(top: inset);
      final key = await pumpSettings(tester);
      final bar = _barRectOf(tester, find.byType(SliverAppBar).first);
      final title = tester.getRect(find.text(S.current.Settings).first);
      // Title must live in the toolbar slot: at/above the toolbar
      // bottom, never inside the bottom fade strip that paints over
      // the flexible space (the old FlexibleSpaceBar.title bug).
      expect(title.top, greaterThanOrEqualTo(inset));
      expect(title.bottom, lessThanOrEqualTo(inset + kToolbarHeight),
          reason: 'title must end above the fade strip: $title');
      expect(bar.bottom, inset + kToolbarHeight + HiemalFadeStrip.defaultTail);
      expect(await _paintedTitleRows(tester, key, title),
          greaterThanOrEqualTo(title.height * 0.75),
          reason: 'full glyph rows must paint at rest (inset $inset)');
      await expectLater(find.byType(SettingsPage),
          matchesGoldenFile('goldens/settings_compact_rest${inset.toInt()}.png'));

      if (inset == 24.0) {
        await tester.drag(
            find.byType(CustomScrollView).first, const Offset(0, -300));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
            tester.getRect(find.text(S.current.Theme_Settings).first).top,
            lessThan(bar.bottom),
            reason: 'tile must actually pass under the bar');
        expect(await _paintedTitleRows(tester, key, title),
            greaterThanOrEqualTo(title.height * 0.75),
            reason: 'full glyph rows must paint while scrolled');
        await expectLater(find.byType(SettingsPage),
            matchesGoldenFile('goldens/settings_compact_scrolled24.png'));
      }
      await tester.pumpWidget(const SizedBox());
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact: tiles never show through the Settings title row',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);
    final key = await pumpSettings(tester);

    // Static pinned bar: inset + toolbar + fade tail, no collapse range.
    final bar = _barRectOf(tester, find.byType(SliverAppBar).first);
    expect(bar.height,
        24 + kToolbarHeight + HiemalFadeStrip.defaultTail);

    // Solid frost backdrop spans the FULL pinned bar height (inset +
    // toolbar + fade tail), ending flush with the bar bottom. A
    // toolbar-only backdrop left the title's lower glyphs (anchored
    // 16dp above the bar bottom) over the fading tail.
    final backdrop = tester.widget<HiemalTitleRowBackdrop>(
        find.byType(HiemalTitleRowBackdrop));
    expect(backdrop.height, 24 + kToolbarHeight + HiemalFadeStrip.defaultTail);
    final backdropRect = tester.getRect(find.descendant(
        of: find.byType(HiemalTitleRowBackdrop),
        matching: find.byType(ColoredBox)));
    expect(backdropRect.left, 0);
    expect(backdropRect.right, 400);
    expect(backdropRect.bottom, bar.bottom);

    // Every title glyph sits on the solid backdrop, in the toolbar
    // slot above the bottom fade (toolbar bottom = inset + 56).
    final title = tester.getRect(find.text(S.current.Settings).first);
    expect(title.top, greaterThanOrEqualTo(24));
    expect(title.bottom, lessThanOrEqualTo(24 + kToolbarHeight));
    expect(title.bottom, lessThanOrEqualTo(backdropRect.bottom));

    // Scroll a tile up under the title row.
    await tester.drag(
        find.byType(CustomScrollView).first, const Offset(0, -300));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final tile = tester.getRect(find.text(S.current.Theme_Settings).first);
    expect(tile.top, lessThan(bar.bottom),
        reason: 'tile must actually pass under the bar: $tile in $bar');
    expect(
        tester.getRect(find
            .descendant(
                of: find.byType(SliverAppBar, skipOffstage: false).first,
                matching: find.byType(AppBar, skipOffstage: false))
            .first),
        bar,
        reason: 'static bar geometry must not move while scrolling');

    // Every pixel above the title (status inset + backdrop zone) is
    // pure frost: no tile card/text bleeds through behind the title.
    final band = await _lumGrid(tester, key,
        x0: 0, x1: 399, y0: 0, y1: title.top.toInt() - 1);
    final leaked = [for (final row in band) for (final v in row) if (v > 3) v];
    expect(leaked, isEmpty,
        reason: 'tile pixel(s) in title row band: ${leaked.take(8)}');

    // Pixels beside the title glyphs, at title mid-height (backdrop /
    // fade-opaque zone), are frost too.
    final beside = await _lumGrid(tester, key,
        x0: (title.left - 12).toInt(),
        x1: (title.left - 12).toInt(),
        y0: title.center.dy.toInt(),
        y1: title.center.dy.toInt());
    expect(beside.single.single, lessThanOrEqualTo(3));
    final besideR = await _lumGrid(tester, key,
        x0: (title.right + 11).toInt(),
        x1: (title.right + 11).toInt(),
        y0: title.center.dy.toInt(),
        y1: title.center.dy.toInt());
    expect(besideR.single.single, lessThanOrEqualTo(3));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('tablet: left-panel title row has frost backdrop, no bleed-through',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);
    final key = await pumpSettings(tester);

    final leftBar = find.byType(SliverAppBar).first;
    final bar = _barRectOf(tester, leftBar);
    // Static pinned extent: inset + 72 toolbar + fade tail.
    expect(bar.height, 24 + 72 + HiemalFadeStrip.defaultTail);
    expect(bar.width, 280);

    final backdrop = tester.widget<HiemalTitleRowBackdrop>(
        find.descendant(
            of: leftBar, matching: find.byType(HiemalTitleRowBackdrop)));
    // Full pinned bar height, flush with the bar bottom (compact parity).
    expect(backdrop.height, 24 + 72 + HiemalFadeStrip.defaultTail);
    final backdropRect = tester.getRect(find.descendant(
        of: find.descendant(
            of: leftBar, matching: find.byType(HiemalTitleRowBackdrop)),
        matching: find.byType(ColoredBox)));
    expect(backdropRect.bottom, bar.bottom);

    final title = tester.getRect(find
        .descendant(of: leftBar, matching: find.text(S.current.Settings)));
    expect(title.top, greaterThanOrEqualTo(24));
    expect(title.bottom, lessThanOrEqualTo(24 + 72),
        reason: 'tablet title must end above its fade strip: $title');
    expect(title.bottom, lessThanOrEqualTo(backdropRect.bottom));

    // Scroll the left menu so a tile passes under the title row.
    await tester.drag(
        find.byType(CustomScrollView).first, const Offset(0, -300));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final tile = tester.getRect(find.descendant(
        of: find.byType(CustomScrollView).first,
        matching: find.text(S.current.Theme_Settings)));
    expect(tile.top, lessThan(bar.bottom),
        reason: 'tile must actually pass under the bar: $tile in $bar');
    expect(_barRectOf(tester, leftBar), bar,
        reason: 'static bar geometry must not move while scrolling');

    final band = await _lumGrid(tester, key,
        x0: 0, x1: bar.width.toInt() - 1, y0: 0, y1: title.top.toInt() - 1);
    final leaked = [for (final row in band) for (final v in row) if (v > 3) v];
    expect(leaked, isEmpty,
        reason: 'tile pixel(s) in title row band: ${leaked.take(8)}');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'sliver screen: first content flush with bar bottom, title on solid backdrop',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: RepaintBoundary(
        key: key,
        child: SettingSliverScreen(
          titleString: S.current.Settings,
          child: const SliverToBoxAdapter(
            child: SizedBox(
              height: 2000,
              child: ColoredBox(color: Color(0xFFFFFFFF), child: Text('FIRST')),
            ),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 600));

    final bar = _barRectOf(tester, find.byType(SliverAppBar).first);
    expect(bar.height, 24 + kToolbarHeight + HiemalFadeStrip.defaultTail);
    final backdropRect = tester.getRect(find.descendant(
        of: find.byType(HiemalTitleRowBackdrop),
        matching: find.byType(ColoredBox)));
    expect(backdropRect.bottom, bar.bottom,
        reason: 'backdrop must span the full pinned bar height');
    final first = tester.getRect(find.text('FIRST'));
    expect(first.top, bar.bottom,
        reason: 'no dead spacer gap below the pinned bar');
    final title = tester.getRect(find.text(S.current.Settings));
    expect(title.bottom, lessThanOrEqualTo(24 + kToolbarHeight),
        reason: 'title must end above the fade strip: $title');
    expect(title.bottom, lessThanOrEqualTo(backdropRect.bottom),
        reason: 'title glyphs must sit on the solid backdrop: $title');
    expect(await _paintedTitleRows(tester, key, title),
        greaterThanOrEqualTo(title.height * 0.75),
        reason: 'full glyph rows must paint at rest');
    await expectLater(find.byType(SettingSliverScreen),
        matchesGoldenFile('goldens/settings_sliver_rest24.png'));

    // Scroll light content under the bar: backdrop zone stays pure frost
    // beside the title glyphs (dark frost is black).
    await tester.drag(
        find.byType(CustomScrollView).first, const Offset(0, -300));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.getRect(find.text('FIRST')).top, lessThan(bar.top),
        reason: 'content must actually pass under the bar');
    final beside = await _lumGrid(tester, key,
        x0: 399,
        x1: 399,
        y0: title.top.toInt(),
        y1: title.bottom.toInt());
    final leaked = [for (final row in beside) for (final v in row) if (v > 3) v];
    expect(leaked, isEmpty,
        reason: 'light tile bled through beside title: ${leaked.take(8)}');
    expect(await _paintedTitleRows(tester, key, title),
        greaterThanOrEqualTo(title.height * 0.75),
        reason: 'full glyph rows must paint while scrolled');
    await expectLater(find.byType(SettingSliverScreen),
        matchesGoldenFile('goldens/settings_sliver_scrolled24.png'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
