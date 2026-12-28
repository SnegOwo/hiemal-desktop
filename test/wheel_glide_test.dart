import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/util/wheel_glide.dart';

PointerScrollEvent step(double by, {Offset at = const Offset(200, 300)}) =>
    PointerScrollEvent(position: at, scrollDelta: Offset(0, by));

void main() {
  late WheelGlide glide;
  final frames = <double>[];

  /// Runs until nothing moves, noting where the list is after every frame.
  Future<void> watch(
      WidgetTester tester, double Function() where, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 8));
      frames.add(where());
    }
  }

  setUp(frames.clear);

  Future<ScrollController> list(WidgetTester tester) async {
    glide = WheelGlide(tester.binding.handlePointerEvent);
    addTearDown(glide.stop);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      home: ListView.builder(
        controller: controller,
        itemExtent: 100,
        itemCount: 200,
        itemBuilder: (_, i) => Text('$i'),
      ),
    ));
    return controller;
  }

  testWidgets('one step is a glide, and lands exactly where it should',
      (tester) async {
    final controller = await list(tester);
    expect(glide.take(step(100)), isTrue);
    await watch(tester, () => controller.offset, 80);
    expect(frames.first, lessThan(20), reason: 'no jump');
    for (var i = 1; i < frames.length; i++) {
      expect(frames[i], greaterThanOrEqualTo(frames[i - 1] - 1e-6));
    }
    expect(frames.last, closeTo(100, .001));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'at rest');
    // Most of the way within a third of a second.
    expect(frames[40], greaterThan(95));
  });

  testWidgets('steps add up, and the other way turns round at once',
      (tester) async {
    final controller = await list(tester);
    glide.take(step(100));
    await watch(tester, () => controller.offset, 5);
    glide.take(step(100));
    glide.take(step(100));
    await watch(tester, () => controller.offset, 100);
    expect(controller.offset, closeTo(300, .001));

    glide.take(step(100));
    await watch(tester, () => controller.offset, 8);
    final turned = controller.offset;
    glide.take(step(-100));
    await watch(tester, () => controller.offset, 100);
    expect(controller.offset, closeTo(turned - 100, .001));
  });

  testWidgets('a list under tabs glides too', (tester) async {
    glide = WheelGlide(tester.binding.handlePointerEvent);
    addTearDown(glide.stop);
    await tester.pumpWidget(MaterialApp(
      home: NestedScrollView(
        headerSliverBuilder: (_, __) =>
            [const SliverToBoxAdapter(child: SizedBox(height: 200))],
        body: ListView.builder(
            itemExtent: 100,
            itemCount: 100,
            itemBuilder: (_, i) => Text('row $i')),
      ),
    ));
    double top() => tester.getTopLeft(find.text('row 2')).dy;
    final before = top();
    glide.take(step(100));
    await watch(tester, top, 80);
    expect(before - frames.first, lessThan(20));
    expect(before - frames.last, closeTo(100, .01));
  });

  testWidgets('a touchpad is smooth by itself and left alone', (tester) async {
    final controller = await list(tester);
    expect(
        glide.take(const PointerScrollEvent(
            kind: PointerDeviceKind.trackpad, scrollDelta: Offset(0, 30))),
        isFalse);
    await tester.pump();
    expect(controller.offset, 0);
  });
}