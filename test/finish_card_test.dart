import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/main.dart' as app;
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/widgets/shell/dig_up.dart';
import 'package:hiemal/widgets/shell/finish_card.dart';

void main() {
  final watching = WatchingNow.i;
  setUp(() => app.user = User.fromJson({}));
  WatchEntry show() => WatchEntry(
      id: 1,
      title: 'Haikyuu!!',
      picture: null,
      episodes: 25,
      total: 25,
      isMal: false);

  Future<void> open(WidgetTester tester, {VoidCallback? onUndo}) async {
    await tester.binding.setSurfaceSize(const Size(900, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(RepaintBoundary(
      key: const Key('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(),
        home: Builder(
          builder: (context) => TextButton(
              onPressed: () =>
                  showFinishCard(context, show(), onUndo: onUndo ?? () {}),
              child: const Text('open')),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  test('counts the hours', () {
    expect(timeTogether(1), 'All of it.');
    expect(timeTogether(3), contains('about an hour'));
    expect(timeTogether(25), contains('about 10 hours'));
    expect(timeTogether(500), contains('8.3 days'));
  });

  testWidgets('one click scores it, and says so only once it is saved',
      (tester) async {
    final before = watching.saveRating;
    addTearDown(() => watching.saveRating = before);
    final saved = <int>[];
    var works = false;
    watching.saveRating = (_, score) async {
      if (works) saved.add(score);
      return works;
    };
    await open(tester);
    expect(find.text('How was it?'), findsOneWidget);

    await tester.tap(find.text('9'));
    // The save queue runs on real time.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    expect(find.textContaining("didn't save"), findsOneWidget);
    expect(find.text("I didn't, that was a misclick"), findsOneWidget);

    works = true;
    await tester.tap(find.text('9'));
    // The save queue runs on real time.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    expect(saved, [9]);
    expect(find.text('9. Great. Saved.'), findsOneWidget);
    expect(find.text("I didn't, that was a misclick"), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(FinishCard), findsNothing);
  });

  testWidgets('leads on to the next one', (tester) async {
    await open(tester);
    await tester.tap(find.text('Dig up the next one'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(FinishCard), findsNothing);
    expect(find.byType(DigUpPage), findsOneWidget);
  });

  testWidgets('a misclick can be taken back', (tester) async {
    var undone = 0;
    await open(tester, onUndo: () => undone++);
    await tester.tap(find.text("I didn't, that was a misclick"));
    await tester.pumpAndSettle();
    expect(undone, 1);
    expect(find.byType(FinishCard), findsNothing);
  });

  final folder = Platform.environment['FINISH_SHOT'];
  testWidgets('pictures', skip: folder == null, (tester) async {
    await open(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.text('8')));
    await tester.pumpAndSettle();
    final box = tester
        .renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
    await tester.runAsync(() async {
      final image = await box.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$folder/finish.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
    });
    await mouse.removePointer();
  });
}
