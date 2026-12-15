import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/selectbottom.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Brightness brightness, Widget child) => MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(body: child),
    );

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('selected pill is frost on glacier ($brightness)',
        (tester) async {
      final palette = brightness == Brightness.dark
          ? HiemalPalette.dark
          : HiemalPalette.light;
      await tester.pumpWidget(_host(
        brightness,
        SelectBar(
          options: const ['anime', 'manga'],
          selectedOption: 'anime',
          onChanged: (_) {},
        ),
      ));
      await tester.pump();

      final selected = find.text('anime');
      expect(tester.widget<Text>(selected).style?.color, palette.frost);
      final pill = tester.widget<ElevatedButton>(
        find.ancestor(of: selected, matching: find.byType(ElevatedButton)),
      );
      expect(pill.style?.backgroundColor?.resolve({}), palette.glacier);
      expect(tester.widget<Text>(find.text('manga')).style?.color,
          palette.flurry);
    });
  }

  testWidgets('three-state in-list pill is frost on glacier (light)',
      (tester) async {
    await tester.pumpWidget(_host(
      Brightness.light,
      ThreeStateSelectBar(
        options: const ['Completed', 'Status'],
        apiValues: const ['completed', 'STATUS'],
        threeStateOption: 'STATUS',
        selectedOption: 'in_list',
        onChanged: (_) {},
      ),
    ));
    await tester.pump();

    final label = find.text('In List');
    expect(tester.widget<Text>(label).style?.color, HiemalPalette.light.frost);
    final pill = tester.widget<ElevatedButton>(
      find.ancestor(of: label, matching: find.byType(ElevatedButton)),
    );
    expect(pill.style?.backgroundColor?.resolve({}),
        HiemalPalette.light.glacier);
  });
}
