import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/frost_horse_background.dart';

Widget _app({
  bool disableAnimations = false,
  Duration? playDuration,
  bool snowOnly = false,
}) {
  return MaterialApp(
    builder: disableAnimations
        ? (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            )
        : null,
    home: Scaffold(
      body: snowOnly
          ? const FrostSnowStarsOverlay()
          : FrostHorseBackground(playDuration: playDuration),
    ),
  );
}

List<String> _assetNames(WidgetTester tester) => tester
    .widgetList<Image>(find.byType(Image))
    .map((image) => (image.image as AssetImage).assetName)
    .toList();

String _assetName(WidgetTester tester) {
  final names = _assetNames(tester);
  expect(names, hasLength(1));
  return names.single;
}

Future<void> _finishCrossfade(WidgetTester tester) async {
  await tester.pump(FrostHorseBackground.crossfadeDuration);
  await tester.pump(const Duration(milliseconds: 1));
  await tester.pump();
}

Future<void> _pumpAway(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

void _setPhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('plays frost horse webp with no toggle', (tester) async {
    _setPhoneSize(tester);

    await tester.pumpWidget(_app());
    await tester.pump();
    expect(_assetName(tester), FrostHorseBackground.horseWebp);
    expect(find.text('Angel'), findsNothing);
    expect(find.text('Frost Horse'), findsNothing);

    final entrance = tester.widget<TweenAnimationBuilder<double>>(
      find.byKey(const ValueKey('frost-horse-entrance')),
    );
    expect(entrance.duration, FrostHorseBackground.entranceDuration);
    expect(entrance.curve, Curves.easeInOut);
    final switcher = tester.widget<AnimatedSwitcher>(
      find.byKey(const ValueKey('frost-horse-crossfade')),
    );
    expect(switcher.duration, FrostHorseBackground.crossfadeDuration);
    final opacity = tester
        .widget<Opacity>(
          find.descendant(
            of: find.byType(FrostHorseBackground),
            matching: find.byType(Opacity),
          ),
        )
        .opacity;
    expect(opacity, 0);

    await tester.pump(FrostHorseBackground.entranceDuration);
    expect(
      tester
          .widget<Opacity>(
            find.descendant(
              of: find.byType(FrostHorseBackground),
              matching: find.byType(Opacity),
            ),
          )
          .opacity,
      FrostHorseBackground.dimmedOpacity,
    );

    await _pumpAway(tester);
  });

  testWidgets('reduced motion shows still png instead of webp', (tester) async {
    _setPhoneSize(tester);

    await tester.pumpWidget(_app(disableAnimations: true));
    await tester.pump();
    expect(_assetName(tester), FrostHorseBackground.horsePng);
    expect(find.byKey(const ValueKey('frost-horse-entrance')), findsNothing);
    expect(find.byKey(const ValueKey('frost-horse-crossfade')), findsNothing);
    expect(
      tester
          .widget<Opacity>(
            find.descendant(
              of: find.byType(FrostHorseBackground),
              matching: find.byType(Opacity),
            ),
          )
          .opacity,
      FrostHorseBackground.dimmedOpacity,
    );

    await _pumpAway(tester);
  });

  testWidgets('rests on the still png after two plays', (tester) async {
    _setPhoneSize(tester);

    await tester.pumpWidget(_app(playDuration: const Duration(seconds: 1)));
    await tester.pump();
    expect(_assetName(tester), FrostHorseBackground.horseWebp);

    await tester.pump(const Duration(seconds: 1));
    expect(_assetName(tester), FrostHorseBackground.horseWebp);

    await tester.pump(const Duration(seconds: 1));
    expect(
      _assetNames(tester),
      containsAll(<String>[
        FrostHorseBackground.horseWebp,
        FrostHorseBackground.horsePng,
      ]),
      reason: 'both layers stack while crossfading to rest',
    );

    await _finishCrossfade(tester);
    expect(_assetName(tester), FrostHorseBackground.horsePng);

    await _pumpAway(tester);
  });

  testWidgets('tap after rest replays twice then rests again', (tester) async {
    _setPhoneSize(tester);

    await tester.pumpWidget(_app(playDuration: const Duration(seconds: 1)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await _finishCrossfade(tester);
    expect(_assetName(tester), FrostHorseBackground.horsePng);

    await tester.tap(find.byType(Image));
    await tester.pump();
    expect(
      _assetNames(tester),
      containsAll(<String>[
        FrostHorseBackground.horseWebp,
        FrostHorseBackground.horsePng,
      ]),
      reason: 'replay crossfades back to video',
    );

    await _finishCrossfade(tester);
    expect(_assetName(tester), FrostHorseBackground.horseWebp);

    await tester.pump(const Duration(seconds: 2));
    await _finishCrossfade(tester);
    expect(_assetName(tester), FrostHorseBackground.horsePng);

    await _pumpAway(tester);
  });

  testWidgets('snow and stars overlay paints a deterministic frame',
      (tester) async {
    _setPhoneSize(tester);

    expect(FrostSnowStarsOverlay.snowCount, 28);
    expect(FrostSnowStarsOverlay.starCount, 8);

    await tester.pumpWidget(_app(snowOnly: true));
    await tester.pump();

    final paintWidget = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(FrostSnowStarsOverlay),
        matching: find.byType(CustomPaint),
      ),
    );
    final painter = paintWidget.painter! as FrostSnowPainter;
    expect(painter.animate, isTrue);
    expect(painter.t, 0);
    expect(FrostSnowPainter.snowflakes, hasLength(28));
    expect(FrostSnowPainter.stars, hasLength(8));

    final entrance = tester.widget<TweenAnimationBuilder<double>>(
      find.byKey(const ValueKey('frost-snow-entrance')),
    );
    expect(
      entrance.duration,
      FrostSnowStarsOverlay.entranceDelay +
          FrostSnowStarsOverlay.entranceDuration,
    );
    double entranceOpacity() => tester
        .widget<Opacity>(
          find.descendant(
            of: find.byType(FrostSnowStarsOverlay),
            matching: find.byType(Opacity),
          ),
        )
        .opacity;
    expect(entranceOpacity(), 0);
    await tester.pump(FrostSnowStarsOverlay.entranceDelay);
    expect(entranceOpacity(), 0);
    await tester.pump(FrostSnowStarsOverlay.entranceDuration);
    expect(entranceOpacity(), 1);

    final again = FrostSnowPainter(t: 0.25, animate: true);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    again.paint(canvas, const Size(400, 800));
    recorder.endRecording().dispose();

    await tester.pump(const Duration(seconds: 1));
    final later = tester
        .widget<CustomPaint>(find.descendant(
          of: find.byType(FrostSnowStarsOverlay),
          matching: find.byType(CustomPaint),
        ))
        .painter! as FrostSnowPainter;
    expect(later.t, isNot(0));

    await _pumpAway(tester);
  });

  testWidgets('snow and stars are static under reduced motion', (tester) async {
    _setPhoneSize(tester);

    await tester.pumpWidget(_app(snowOnly: true, disableAnimations: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final painter = tester
        .widget<CustomPaint>(find.descendant(
          of: find.byType(FrostSnowStarsOverlay),
          matching: find.byType(CustomPaint),
        ))
        .painter! as FrostSnowPainter;
    expect(painter.animate, isFalse);
    expect(painter.t, 0);
    expect(find.byKey(const ValueKey('frost-snow-entrance')), findsNothing);

    await _pumpAway(tester);
  });

  testWidgets('golden: rest state is dark and clean', (tester) async {
    _setPhoneSize(tester);

    final p = HiemalPalette.dark;
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: Stack(
            key: const ValueKey('frost-horse-rest-golden'),
            children: [
              const Positioned.fill(child: FrostHorseBackground()),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        p.frost.withValues(alpha: 0.72),
                        p.frost.withValues(alpha: 0.88),
                      ],
                    ),
                  ),
                ),
              ),
              const Positioned.fill(child: FrostSnowStarsOverlay()),
            ],
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(
      find.byKey(const ValueKey('frost-horse-rest-golden')),
      matchesGoldenFile('goldens/frost_horse_rest.png'),
    );

    await _pumpAway(tester);
  });
}
