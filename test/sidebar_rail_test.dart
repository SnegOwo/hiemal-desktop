import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/widgets/hiemal/sidebar_rail.dart';

void main() {
  const items = [
    HiemalRailItem(index: 0, label: 'Home', icon: Icons.home_outlined),
    HiemalRailItem(index: 1, label: 'Search', icon: Icons.search),
  ];
  const bottomItems = [
    HiemalRailItem(index: 2, label: 'Profile', icon: Icons.person_outline),
    HiemalRailItem(index: 3, label: 'Settings', icon: Icons.settings_outlined),
  ];

  Widget host({
    required int selectedIndex,
    bool collapsed = false,
    ValueChanged<int>? onTap,
  }) {
    return MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 96,
            height: 700,
            child: HiemalPillRail(
              items: items,
              bottomItems: bottomItems,
              selectedIndex: selectedIndex,
              onDestinationSelected: onTap ?? (_) {},
              collapsed: collapsed,
              logo: const SizedBox(width: 24, height: 24),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('active pill glides across main and pinned footer rows',
      (tester) async {
    await tester.pumpWidget(host(selectedIndex: 0));
    await tester.pump();

    final indicator = find.byKey(const Key('rail-active-indicator'));
    expect(indicator, findsOneWidget);
    final firstTop =
        tester.getTopLeft(find.byKey(const ValueKey('rail-item-0'))).dy;
    final secondTop =
        tester.getTopLeft(find.byKey(const ValueKey('rail-item-1'))).dy;
    expect(tester.getTopLeft(indicator).dy, firstTop);

    await tester.pumpWidget(host(selectedIndex: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final midTop = tester.getTopLeft(indicator).dy;
    expect(midTop, greaterThan(firstTop));
    expect(midTop, lessThan(secondTop));

    await tester.pumpAndSettle();
    expect(tester.getTopLeft(indicator).dy, secondTop);

    final footerTop =
        tester.getTopLeft(find.byKey(const ValueKey('rail-item-2'))).dy;
    await tester.pumpWidget(host(selectedIndex: 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final crossMid = tester.getTopLeft(indicator).dy;
    expect(crossMid, greaterThan(secondTop));
    expect(crossMid, lessThan(footerTop));

    await tester.pumpAndSettle();
    expect(tester.getTopLeft(indicator).dy, footerTop);
  });

  testWidgets('collapsed rail keeps its icons usable and the marker visible',
      (tester) async {
    var tapped = -1;
    await tester.pumpWidget(
      host(selectedIndex: 0, collapsed: true, onTap: (i) => tapped = i),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('rail-item-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('rail-item-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('rail-item-2')), findsOneWidget);
    expect(find.byKey(const Key('rail-active-indicator')), findsOneWidget);
    expect(find.byIcon(Icons.search), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rail-item-1')));
    expect(tapped, 1);
  });
}
