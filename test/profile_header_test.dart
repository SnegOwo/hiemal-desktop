import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart' as app;
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/shell/art_colour.dart';
import 'package:hiemal/widgets/shell/profile_header.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:intl/date_symbol_data_local.dart';

BaseNode show(int id, int score, {double mean = 7, bool picture = true}) =>
    BaseNode(
      content: AnimeDetailed(
        id: id,
        title: 'Show $id',
        mean: mean,
        mainPicture: picture ? Picture(large: 'x', medium: 'x') : null,
        myListStatus: MyAnimeListStatus(status: 'completed', score: score),
      ),
    );

Uint8List pixels(List<(Color, int)> parts) => Uint8List.fromList([
      for (final (color, count) in parts)
        for (var i = 0; i < count; i++) ...[
          (color.r * 255).round(),
          (color.g * 255).round(),
          (color.b * 255).round(),
          255,
        ],
    ]);

void main() {
  setUp(() async {
    app.user = User.fromJson({});
    await initializeDateFormatting('en');
    await initializeDateFormatting('en_US');
    await S.load(const Locale('en'));
  });

  test('the shelf: best scored first, unscored and faceless left out', () {
    final shelf = favouritesOf([
      show(1, 7),
      show(2, 10, mean: 8),
      show(3, 0),
      show(4, 10, mean: 9),
      show(5, 9, picture: false),
    ]);
    expect([for (final node in shelf) node.id], [4, 2, 1]);
  });

  test('a poster is about its loudest colour, not its paper', () {
    final blue = HSLColor.fromColor(colourOf(pixels([
      (Colors.white, 60),
      (const Color(0xFF1565C0), 30),
      (Colors.black, 40),
    ])));
    expect(blue.hue, inInclusiveRange(195, 230));
    // Orange shirts under a blue sky: the sky, or it would be a brown page.
    final sky = HSLColor.fromColor(colourOf(pixels([
      (const Color(0xFFF57C00), 40),
      (const Color(0xFF29B6F6), 20),
    ])));
    expect(sky.hue, inInclusiveRange(185, 215));
    // White words have to stay readable on every one of them.
    for (final loud in [Colors.yellow, Colors.cyan, Colors.red, Colors.pink]) {
      final field = colourOf(pixels([(loud, 10)]));
      final contrast = 1.05 / (field.computeLuminance() + .05);
      expect(contrast, greaterThan(6), reason: '$loud');
    }
    expect(colourOf(pixels([(Colors.white, 9), (Colors.black, 9)])),
        const Color(0xFF242424));
  });

  Future<void> page(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ProfilePage(
          name: 'SnegOwo',
          picture: null,
          header: ProfileHeader(
            profile: UserProf(
                name: 'SnegOwo',
                location: 'Belgium',
                joinedAt: '2023-12-04T00:00:00+00:00'),
            favourites: const [],
          ),
          tabs: const PreferredSize(
              preferredSize: Size.fromHeight(50),
              child: ColoredBox(
                  color: Colors.black,
                  child: SizedBox(
                      height: 50,
                      width: double.infinity,
                      child: Text('tabs')))),
          body: (controller) => ListView.builder(
              controller: controller,
              padding: EdgeInsets.zero,
              itemExtent: 100,
              itemCount: 60,
              itemBuilder: (_, i) => Text('row $i')),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('says who they are, at any width', (tester) async {
    for (final width in [640.0, 1150.0, 1800.0]) {
      await page(tester, Size(width, 700));
      expect(find.text('On MyAnimeList since December 2023, Belgium'),
          findsOneWidget);
    }
  });

  testWidgets('one scroll: the page moves as far as the wheel, never more',
      (tester) async {
    await page(tester, const Size(1150, 900));
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    Future<void> wheel(double by, {Offset at = const Offset(500, 700)}) async {
      final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(at);
      await tester.sendEventToBinding(mouse.scroll(Offset(0, by)));
      await tester.pumpAndSettle();
    }

    final tabs = top('tabs');
    expect(top('row 2') - tabs, closeTo(50 + 200, .01));
    // The first stretch used to go twice as fast.
    await wheel(100);
    expect(tabs - top('tabs'), closeTo(100, .01));
    expect(top('row 2') - top('tabs'), closeTo(250, .01));

    // On to the bar: the tabs stop under it, the list goes on.
    await wheel(140);
    expect(top('tabs'), closeTo(ProfileHeader.bar, .01));
    final row = top('row 4');
    await wheel(100);
    expect(top('tabs'), closeTo(ProfileHeader.bar, .01));
    expect(row - top('row 4'), closeTo(100, .01));

    // The wheel works with the pointer on the header too, and all comes back.
    await wheel(-340, at: const Offset(500, 80));
    expect(top('tabs'), closeTo(tabs, .01));
    expect(top('row 2') - tabs, closeTo(250, .01));
  });

  testWidgets('numbers fit, and empty shelves are not counted', (tester) async {
    for (final width in [860.0, 1500.0]) {
      await tester.binding.setSurfaceSize(Size(width, 500));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ProfileNumbers(
              count: Text('2,334', style: ProfileNumbers.bigStyle(context)),
              unit: 'episodes',
              facts: const [('335', 'on the list'), ('7.76', 'on average')],
              statuses: const [
                ('Completed', 182),
                ('Watching', 7),
                ('On hold', 0),
                ('Planned', 126)
              ],
              toggle: const SizedBox(width: 160, height: 40),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('182 completed'), findsOneWidget);
      expect(find.textContaining('on hold'), findsNothing);
    }
    await tester.binding.setSurfaceSize(null);
  });
}
