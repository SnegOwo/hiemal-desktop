import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/widgets/shell/poster_card.dart';
import 'package:hiemal/widgets/shell/poster_veil.dart';

void main() {
  test('only shows you left are covered', () {
    expect(posterVeil('on_hold', 1), isNotNull);
    expect(posterVeil('dropped', 1), isNotNull);
    for (final status in ['watching', 'completed', 'plan_to_watch', null]) {
      expect(posterVeil(status, 1), isNull);
    }
  });

  testWidgets('clears under the pointer and comes back', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: RepaintBoundary(
          key: const Key('shot'),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final status in ['on_hold', 'dropped'])
              Padding(
                padding: const EdgeInsets.all(8),
                child: SizedBox(
                  width: 170,
                  height: 290,
                  child: PosterCard(
                    title: status,
                    art: const DecoratedBox(
                        decoration: BoxDecoration(
                            gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                          Colors.indigo,
                          Colors.pink,
                          Colors.orange
                        ]))),
                    veil: posterVeil(status, 42),
                  ),
                ),
              ),
          ]),
        ),
      ),
    ));
    final folder = Platform.environment['VEIL_SHOT'];
    if (folder != null) {
      final box = tester
          .renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
      await tester.runAsync(() async {
        final image = await box.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$folder/veil.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
      });
    }
    double shown() => tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .first
        .opacity;
    expect(shown(), 1);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.text('on_hold')));
    await tester.pumpAndSettle();
    expect(shown(), 0);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(shown(), 1);
    await mouse.removePointer();
  });
}
