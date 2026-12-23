import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/widgets/shell/sidebar.dart';
import 'package:hiemal/widgets/shell/snow_friend.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final friend = SnowFriend.i;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await friend.load();
  });

  Future<void> show(WidgetTester tester, {int hour = 15, double width = 204}) =>
      tester.pumpWidget(MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            height: 500,
            child: SnowFriendHost(clock: () => DateTime(2026, 12, 27, hour)),
          ),
        ),
      ));

  Future<void> run(WidgetTester tester, double seconds) async {
    for (var i = 0; i < seconds * 30; i++) {
      await tester.pump(const Duration(microseconds: 33333));
    }
  }

  SnowPose pose(WidgetTester tester) => (tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((e) => e.painter)
          .whereType<SnowmanPainter>()
          .first)
      .pose;

  test('episodes earn clothes, a misclick takes them back, all of it is kept',
      () async {
    friend
      ..watched(1)
      ..watched(2);
    expect(friend.wears, Outfit.none);
    friend.watched(3);
    expect(friend.wears, Outfit.scarf);
    friend.unwatched();
    expect(friend.wears, Outfit.none);
    friend.watched(3);
    friend.wear(Outfit.crown);
    expect(friend.wears, Outfit.scarf, reason: 'not earned yet');
    await Future<void>.delayed(Duration.zero);
    await friend.load();
    expect((friend.episodes, friend.wears), (3, Outfit.scarf));
  });

  test('it watches along, but only when the episode was really saved', () async {
    final save = WatchingNow.i.save;
    addTearDown(() => WatchingNow.i.save = save);
    final show = WatchEntry(
        id: 1,
        title: 'Show',
        picture: null,
        episodes: 4,
        total: 12,
        isMal: false);
    WatchingNow.i.save = (_, __, ___) async => false;
    await stepWithNotice(show);
    expect((show.episodes, friend.episodes), (4, 0));
    WatchingNow.i.save = (_, __, ___) async => true;
    await stepWithNotice(show);
    expect((show.episodes, friend.episodes), (5, 1));
  });

  testWidgets('says something when poked and stops by itself', (tester) async {
    await show(tester);
    await tester.tap(find.byKey(const Key('snow-friend')));
    await run(tester, .5);
    expect(find.byType(Text), findsOneWidget);
    await run(tester, 4);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('five pokes break it, and it puts itself back', (tester) async {
    await show(tester);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byKey(const Key('snow-friend')));
      await run(tester, .1);
    }
    await run(tester, .8);
    expect(pose(tester).headOff, 1);
    await run(tester, 3);
    expect(pose(tester).headOff, 0);
  });

  testWidgets('can be picked up; it breaks from high up, not from low',
      (tester) async {
    await show(tester);
    final it = find.byKey(const Key('snow-friend'));
    Future<void> lift(double by) async {
      final hand = await tester.startGesture(tester.getCenter(it),
          kind: PointerDeviceKind.mouse);
      await hand.moveBy(const Offset(0, -30));
      await hand.moveBy(Offset(40, -by));
      await run(tester, .2);
      await hand.up();
      await run(tester, 1.2);
    }

    await lift(20);
    expect(pose(tester).headOff, 0);
    await lift(330);
    expect(pose(tester).headOff, 1);
    await run(tester, 4);
    expect(tester.getBottomLeft(it).dy, closeTo(500, .5));
  });

  testWidgets('sleeps at night, up by day', (tester) async {
    await show(tester, hour: 2);
    await run(tester, 45);
    expect(pose(tester).asleep, isTrue);
    await tester.tap(find.byKey(const Key('snow-friend')));
    await run(tester, .3);
    expect(find.text("it's 2:00. bed?"), findsOneWidget);
    expect(pose(tester).asleep, isFalse);
    await run(tester, 4);
    await tester.pumpWidget(const SizedBox());
    await show(tester);
    await run(tester, 45);
    expect(pose(tester).asleep, isFalse);
  });

  testWidgets('stands still, without a single frame, when motion is reduced',
      (tester) async {
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: const Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(width: 204, height: 500, child: SnowFriendHost()),
      ),
    ));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('fits the folded sidebar', (tester) async {
    await show(tester, width: 56);
    friend.watched(1, finished: true);
    await run(tester, 6);
    expect(tester.takeException(), isNull);
  });

  // SNOW_SHOT=<folder> draws every outfit and mood on one sheet.
  final folder = Platform.environment['SNOW_SHOT'];
  testWidgets('pictures', skip: folder == null, (tester) async {
    final moods = [
      SnowPose(),
      SnowPose()..look = const Offset(-1, .4),
      SnowPose()..happy = true,
      SnowPose()
        ..arms = 1
        ..shades = 1,
      SnowPose()
        ..asleep = true
        ..time = 2,
      SnowPose()..headOff = 1,
    ];
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: RepaintBoundary(
          key: const Key('shot'),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final light in [false, true])
              Container(
                width: 760,
                color: light ? Colors.white : Colors.black,
                padding: const EdgeInsets.all(12),
                child: Wrap(spacing: 14, runSpacing: 14, children: [
                  for (final outfit in Outfit.values)
                    CustomPaint(
                        size: const Size(106, 125),
                        painter:
                            SnowmanPainter(pose: SnowPose(), outfit: outfit)),
                  for (final (i, mood) in moods.indexed)
                    CustomPaint(
                        size: const Size(106, 125),
                        painter: SnowmanPainter(
                            pose: mood, outfit: Outfit.values[i])),
                ]),
              ),
          ]),
        ),
      ),
    ));
    final box = tester
        .renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
    await tester.runAsync(() async {
      final image = await box.toImage(pixelRatio: 1.5);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$folder/snow.png').writeAsBytes(bytes!.buffer.asUint8List());
    });
  });
}
