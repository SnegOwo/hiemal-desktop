import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/widgets/shell/season_picker.dart';

void main() {
  testWidgets('turn the year, open a season, weather only under the pointer',
      (tester) async {
    (SeasonType, int)? opened;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SeasonPicker(onOpen: (season, year) => opened = (season, year)),
      ),
    ));
    final year = MalApi.getCurrentSeasonYear();
    final now = find.textContaining(RegExp(r'^(Now|Starting)$'));
    expect(now, findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('${year - 1}'), findsOneWidget);
    expect(now, findsNothing);
    await tester.tap(find.text('Winter'));
    expect(opened, (SeasonType.WINTER, year - 1));
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.text('Fall')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isTrue);
    await mouse.moveTo(const Offset(1, 599));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await mouse.removePointer();
  });
}
