import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/widgets/hiemal/frost_crystallisation.dart';

const _idle = Duration(milliseconds: 400);
const _grow = Duration(milliseconds: 1000);
const _thaw = Duration(milliseconds: 200);

Finder _frostPainter() => find.descendant(
      of: find.byType(FrostIdleOverlay),
      matching: find.byType(CustomPaint),
    );

double _progress(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(_frostPainter().first);
  return (paint.painter as FrostCrystallisationPainter).progress;
}

Future<void> _pumpAway(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 40 && !done(); i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Widget _app({required VoidCallback onTap, bool disableAnimations = false}) {
  return MaterialApp(
    builder: disableAnimations
        ? (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            )
        : null,
    home: Scaffold(
      body: FrostIdleOverlay(
        idleDelay: _idle,
        growDuration: _grow,
        thawDuration: _thaw,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: const SizedBox.expand(child: Text('settings')),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    // Frost painter caches by size; each test uses the same view size.
  });

  testWidgets('no frost before idle delay, grows after it', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(onTap: () {}));
    await tester.pump();
    expect(_frostPainter(), findsNothing);

    await tester.pump(_idle - const Duration(milliseconds: 100));
    await tester.pump();
    expect(_frostPainter(), findsNothing);

    await tester.pump(const Duration(milliseconds: 150));
    await _pumpUntil(tester, () => _frostPainter().evaluate().isNotEmpty);
    expect(_frostPainter(), findsWidgets);
    expect(_progress(tester), greaterThan(0));

    // Growth completes and holds (no looping repaint needed).
    await _pumpUntil(tester, () => _progress(tester) >= 1);
    expect(_progress(tester), 1);
    expect(tester.takeException(), isNull);

    await _pumpAway(tester);
  });

  testWidgets('tap thaws frost, still reaches child, resets idle',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var taps = 0;
    await tester.pumpWidget(_app(onTap: () => taps++));
    await tester.pump(_idle + const Duration(milliseconds: 100));
    await _pumpUntil(tester, () => _frostPainter().evaluate().isNotEmpty);
    expect(_progress(tester), greaterThan(0));

    await tester.tap(find.text('settings'));
    expect(taps, 1); // tap passed through the ignore-pointer overlay

    await _pumpUntil(tester, () => _frostPainter().evaluate().isEmpty);
    expect(_frostPainter(), findsNothing);

    // The tap restarted the idle timer: no frost just before the new
    // deadline (accounting for time already spent thawing).
    await tester.pump(_idle - const Duration(milliseconds: 100));
    await tester.pump();
    expect(_frostPainter(), findsNothing);

    await tester.pump(const Duration(milliseconds: 200));
    await _pumpUntil(tester, () => _frostPainter().evaluate().isNotEmpty);
    expect(_progress(tester), greaterThan(0));

    await _pumpAway(tester);
  });

  testWidgets('disableAnimations: frost never appears', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(onTap: () {}, disableAnimations: true));
    await tester.pump();
    await tester.pump(_idle + _grow + const Duration(seconds: 2));
    await tester.pump();
    expect(_frostPainter(), findsNothing);
    expect(tester.takeException(), isNull);

    await _pumpAway(tester);
  });

  test('tuned constants: sooner, composed budget, slower thaw', () {
    expect(kFrostIdleDelay, const Duration(seconds: 8));
    expect(kFrostGrowDuration, const Duration(seconds: 9));
    expect(kFrostThawDuration, const Duration(milliseconds: 1400));
    expect(kFrostClearInset, 0.18);
    expect(kFrostMaxSegments, 2400);
    expect(kFrostBluePale, const Color(0xFFCFE9F7));
    expect(kFrostBlueDeep, const Color(0xFF9FD0E8));
  });

  test('painter smoke: deterministic, bounded, centre clear', () {
    const size = Size(400, 800);
    final a = generateFrostPattern(size);
    final b = generateFrostPattern(size);
    expect(a.segments, isNotEmpty);
    expect(a.segments.length, b.segments.length);
    expect(a.segments.length, lessThanOrEqualTo(kFrostMaxSegments));
    expect(a.segments.length, inInclusiveRange(1900, 2400));
    expect(b.totalLength, a.totalLength);

    for (final s in a.segments) {
      for (final p in [s.start, s.end]) {
        final inCentre = p.dx > size.width * kFrostClearInset &&
            p.dx < size.width * (1 - kFrostClearInset) &&
            p.dy > size.height * kFrostClearInset &&
            p.dy < size.height * (1 - kFrostClearInset);
        expect(inCentre, isFalse, reason: 'segment point $p in centre');
      }
    }

    // Corners grow asymmetrically: quadrant frost mass varies, with
    // every corner populated.
    final quadrants = <double>[0, 0, 0, 0];
    for (final s in a.segments) {
      final mid = (s.start + s.end) / 2;
      final q = (mid.dy >= size.height / 2 ? 2 : 0) +
          (mid.dx >= size.width / 2 ? 1 : 0);
      quadrants[q] += s.length;
    }
    for (final q in quadrants) {
      expect(q, greaterThan(0));
    }
    expect(quadrants.reduce(math.max) - quadrants.reduce(math.min),
        greaterThan(0.04 * quadrants.reduce(math.max)),
        reason: 'quadrants=$quadrants');

    // Sparkles sit in mature zones only: bounded, outside the centre.
    expect(a.sparkles, isNotEmpty);
    expect(a.sparkles.length, lessThanOrEqualTo(30));
    for (final sp in a.sparkles) {
      expect(sp.position.dx, inInclusiveRange(0, size.width));
      expect(sp.position.dy, inInclusiveRange(0, size.height));
      final inCentre = sp.position.dx > size.width * kFrostClearInset &&
          sp.position.dx < size.width * (1 - kFrostClearInset) &&
          sp.position.dy > size.height * kFrostClearInset &&
          sp.position.dy < size.height * (1 - kFrostClearInset);
      expect(inCentre, isFalse, reason: 'sparkle ${sp.position} in centre');
    }

    final painter =
        FrostCrystallisationPainter(progress: 1, color: Colors.white);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    painter.paint(canvas, size);
    final picture = recorder.endRecording();
    expect(picture, isNotNull);
    picture.dispose();

    // Partial progress paints a growing subset without throwing.
    final recorder2 = ui.PictureRecorder();
    FrostCrystallisationPainter(progress: 0.25, color: Colors.white)
        .paint(Canvas(recorder2), size);
    recorder2.endRecording().dispose();
  });

  test('painter uses white stems and pale blue tips', () async {
    const size = Size(400, 800);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.black);
    FrostCrystallisationPainter(progress: 1, color: Colors.white)
        .paint(canvas, size);
    final image = await recorder.endRecording().toImage(400, 800);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final bytes = data!.buffer.asUint8List();
    var whitePx = 0;
    var bluePx = 0;
    for (var i = 0; i < bytes.length; i += 4) {
      final r = bytes[i], g = bytes[i + 1], b = bytes[i + 2];
      if (r > 80 && (b - r).abs() <= 12 && (g - r).abs() <= 12) whitePx++;
      if (b > r + 15 && b > g + 3 && b > 60) bluePx++;
    }
    expect(whitePx, greaterThan(500),
        reason: 'whitePx=$whitePx bluePx=$bluePx');
    expect(bluePx, greaterThan(500), reason: 'whitePx=$whitePx bluePx=$bluePx');
    image.dispose();
  });

  testWidgets('golden: full growth on dark at phone size', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: ColoredBox(
          color: Color(0xFF050505),
          child: CustomPaint(
            painter: FrostCrystallisationPainter(
              progress: 1,
              color: Colors.white,
            ),
            size: Size(400, 800),
          ),
        ),
      ),
    );
    await tester.pump();
    await expectLater(
      find.byType(CustomPaint).first,
      matchesGoldenFile('goldens/frost_full_growth.png'),
    );

    // Light theme: pale ground, dark glacier ink (as in light palette).
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: ColoredBox(
          color: const Color(0xFFF5F5F5),
          child: CustomPaint(
            painter: FrostCrystallisationPainter(
              progress: 1,
              color: const Color(0xFF161616),
            ),
            size: const Size(400, 800),
          ),
        ),
      ),
    );
    await tester.pump();
    await expectLater(
      find.byType(CustomPaint).first,
      matchesGoldenFile('goldens/frost_full_growth_light.png'),
    );
  });
}
