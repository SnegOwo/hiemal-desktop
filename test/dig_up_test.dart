import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/widgets/shell/dig_up.dart';
import 'package:hiemal_commons/hiemal_commons.dart';

Buried show(int id, {int episodes = 12, String kind = 'tv'}) => Buried(
    node: Node(id: id, title: 'Show $id'),
    episodes: episodes,
    kind: kind,
    score: 8.1,
    year: 2020 + id,
    genres: const ['Drama', 'Romance']);

void main() {
  Future<void> run(WidgetTester tester, double seconds) async {
    for (var i = 0; i < seconds * 30; i++) {
      await tester.pump(const Duration(microseconds: 33333));
    }
  }

  Future<void> open(WidgetTester tester, List<Buried> shows,
      {bool still = false, Size size = const Size(900, 760)}) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!),
      home: RepaintBoundary(
        key: const Key('shot'),
        child: ColoredBox(
          color: Colors.black,
          child: DigUpPage(load: () async => shows, random: math.Random(3)),
        ),
      ),
    ));
    await run(tester, 1);
  }

  Future<void> hit(WidgetTester tester, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await tester.tap(find.byKey(const Key('dig-block')));
      await run(tester, .2);
    }
  }

  test('an evening decides what is on offer', () {
    final short = show(1), long = show(2, episodes: 64);
    final film = show(3, episodes: 1, kind: 'movie');
    final unknown = show(4, episodes: 0);
    List<int> ids(Appetite appetite) => [
          for (final e in [short, long, film, unknown])
            if (appetite.takes(e)) e.node.id!
        ];
    expect(ids(Appetite.anything), [1, 2, 3, 4]);
    expect(ids(Appetite.short), [1]);
    expect(ids(Appetite.long), [2]);
    expect(ids(Appetite.film), [3]);
    expect(film.facts, 'Film  \u00b7  2023  \u00b7  \u2605 8.10');
  });

  testWidgets('three hits, and not a word about it before that',
      (tester) async {
    await open(tester, [show(1)]);
    expect(find.text('Hit it.'), findsOneWidget);
    await hit(tester, 2);
    expect(find.text('One more.'), findsOneWidget);
    expect(find.text('Show 1'), findsNothing);
    await hit(tester);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)));
    await run(tester, 2);
    expect(find.text('Show 1'), findsOneWidget);
    expect(find.text("That's the one"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('everything comes once before anything comes twice',
      (tester) async {
    await open(tester, [show(1), show(2), show(3)], still: true);
    final seen = <String>[];
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      seen.add([1, 2, 3]
          .map((id) => 'Show $id')
          .firstWhere((name) => find.text(name).evaluate().isNotEmpty));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
    }
    expect(seen.take(3).toSet(), hasLength(3));
    expect(seen.skip(3).toSet(), hasLength(3));
    expect(seen[2], isNot(seen[3]));
  });

  testWidgets('says so when there is nothing like that', (tester) async {
    await open(tester, [show(1)], size: const Size(640, 560));
    await tester.tap(find.text('Film'));
    await run(tester, .5);
    expect(find.text('all dug up.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // DIG_SHOT=<folder> writes the block before and during.
  final folder = Platform.environment['DIG_SHOT'];
  testWidgets('pictures', skip: folder == null, (tester) async {
    Future<void> shot(String name) async {
      final box = tester
          .renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
      await tester.runAsync(() async {
        final image = await box.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$folder/$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
      });
    }

    await open(tester, [show(1)]);
    await hit(tester, 2);
    await shot('dig1');
    await hit(tester);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)));
    await run(tester, .45);
    await shot('dig2');
  });
}
