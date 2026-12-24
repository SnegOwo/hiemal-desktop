import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/screens/homescreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/util/windows_desktop_helper.dart';
import 'package:hiemal/widgets/hiemal/frost_horse_background.dart';
import 'package:hiemal/widgets/listsortfilter.dart';
import 'package:hiemal/util/app_scroll_behavior.dart';
import 'package:hiemal/widgets/shell/about_view.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';
import 'package:hiemal/widgets/shell/command_palette.dart';
import 'package:hiemal/widgets/shell/home_hero.dart';
import 'package:hiemal/widgets/shell/poster_card.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/widgets/shell/sidebar.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child) => MaterialApp(
      localizationsDelegates: const [S.delegate],
      home: Scaffold(body: child),
    );

Future<void> _sidebar(
  WidgetTester tester, {
  required int selected,
  bool collapsed = false,
  ValueChanged<int>? onSelect,
}) async {
  await tester.pumpWidget(_app(Align(
    alignment: Alignment.topLeft,
    child: SizedBox(
      height: 760,
      child: Sidebar(
        selected: selected,
        collapsed: collapsed,
        onSelect: onSelect ?? (_) {},
        onToggle: () {},
      ),
    ),
  )));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await S.load(const Locale('en', 'US'));
    user = User.fromJson({});
    WatchingNow.i.entries = [];
    modalRouteTracker.reset();
  });

  testWidgets('the marker sits on the selected row, footer included',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _sidebar(tester, selected: calendarIndex);
    final marker = find.byKey(const Key('sidebar-marker'));
    expect(
        tester.getTopLeft(marker).dy,
        moreOrLessEquals(
            tester
                .getTopLeft(find.byKey(ValueKey('sidebar-item-$calendarIndex')))
                .dy,
            epsilon: 1));

    await _sidebar(tester, selected: bookmarksIndex);
    expect(
        tester.getTopLeft(marker).dy,
        moreOrLessEquals(
            tester
                .getTopLeft(
                    find.byKey(ValueKey('sidebar-item-$bookmarksIndex')))
                .dy,
            epsilon: 1));

    await _sidebar(tester, selected: profileIndex);
    expect(
        tester.getTopLeft(marker).dy,
        moreOrLessEquals(
            tester.getTopLeft(find.byKey(const Key('sidebar-profile'))).dy,
            epsilon: 1));
  });

  testWidgets('collapsed rows still select', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    int? picked;
    await _sidebar(tester,
        selected: homeIndex, collapsed: true, onSelect: (v) => picked = v);
    expect(tester.getSize(find.byType(Sidebar)).width, Sidebar.collapsedWidth);
    await tester.tap(find.byKey(ValueKey('sidebar-item-$exploreIndex')));
    expect(picked, exploreIndex);
    expect(tester.takeException(), isNull);
  });

  test('the newest home screen owns the selection', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final shell = ShellController.i;
    final first = Object(), second = Object();
    final log = <String>[];
    shell.attach(first, 0, (v) => log.add('first $v'));
    shell.attach(second, 0, (v) => log.add('second $v'));
    shell.select(3);
    shell.detach(second);
    shell.select(5);
    shell.detach(first);
    shell.select(6);
    expect(log, ['second 3', 'first 5']);
    expect(shell.attached, isFalse);
  });

  testWidgets('palette: arrows and Enter run a page, Esc closes',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shell = ShellController.i;
    final owner = Object();
    final picked = <int>[];
    shell.attach(owner, homeIndex, picked.add);
    addTearDown(() => shell.detach(owner));
    await tester.pumpWidget(_app(const CommandPaletteHost()));

    shell.openPalette();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('palette-field')), findsOneWidget);
    // Past "What should I watch?" and Home.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(picked, [exploreIndex]);
    expect(find.byKey(const Key('palette-field')), findsNothing);

    shell.openPalette();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(shell.paletteOpen.value, isFalse);
  });

  test('section matching is by word start', () {
    const items = [
      SidebarItem(0, 'Home', Icons.home),
      SidebarItem(1, 'Anime Calendar', Icons.event),
    ];
    expect(matchSections('cal', items).single.index, 1);
    expect(matchSections('om', items), isEmpty);
    expect(matchSections(' ', items), hasLength(2));
  });

  test('untilLabel', () {
    final now = DateTime(2026, 12, 27, 12);
    String after(Duration d) => untilLabel(now.add(d), now);
    expect(after(const Duration(seconds: 20)), 'any moment now');
    expect(after(const Duration(minutes: 35)), 'in 35 min');
    expect(after(const Duration(hours: 4, minutes: 5)), 'in 4h 5m');
    expect(after(const Duration(days: 2, hours: 3)), 'in 2d 3h');
  });

  testWidgets('poster grid fits the shell but keeps hand-set sizes',
      (tester) async {
    late BuildContext inside, outside;
    await tester.pumpWidget(_app(Column(children: [
      Builder(builder: (c) {
        outside = c;
        return const SizedBox();
      }),
      ShellScope(child: Builder(builder: (c) {
        inside = c;
        return const SizedBox();
      })),
    ])));
    DisplayOption option(int columns, double height) => DisplayOption(
          displayType: DisplayType.grid,
          displaySubType: DisplaySubType.compact,
          gridCrossAxisCount: columns,
          gridHeight: height,
        );
    expect(posterGrid(outside, 1600, option(6, 280)).columns, 6);
    final wide = posterGrid(inside, 1600, option(6, 280));
    expect(wide.columns, greaterThan(6));
    expect(posterGrid(inside, 1600, option(6, 340)),
        (columns: 6, rowHeight: 340.0));
    expect(posterGrid(inside, 1600, option(3, 280)),
        (columns: 3, rowHeight: 280.0));
  });

  test('shards cover the whole pane', () {
    const size = Size(1000, 700);
    for (final origin in const [
      Offset(500, 350),
      Offset(3, 4),
      Offset(990, 690),
    ]) {
      final paths = [
        for (final shard in iceShards(size, origin, 7))
          Path()..addPolygon(shard, true),
      ];
      for (var x = 7.0; x < size.width; x += 41) {
        for (var y = 5.0; y < size.height; y += 37) {
          expect(paths.any((p) => p.contains(Offset(x, y))), isTrue,
              reason: 'hole at $x,$y for a hit at $origin');
        }
      }
    }
  });

  WatchEntry show() => WatchEntry(
      id: 1, title: 'a', picture: null, episodes: 3, total: 12, isMal: true);

  test('quick clicks save once each in order, newest count last', () async {
    final watching = WatchingNow.i;
    addTearDown(() => watching.save = saveWatchProgress);
    final sent = <int>[];
    final gate = Completer<void>();
    watching.save = (entry, episodes, status) async {
      sent.add(episodes);
      if (sent.length == 1) await gate.future;
      return true;
    };
    final entry = show();
    final first = watching.step(entry);
    await Future<void>.delayed(Duration.zero);
    final rest = [watching.step(entry), watching.step(entry, -1)];
    expect(entry.episodes, 4);
    gate.complete();
    expect(await Future.wait([first, ...rest]), everyElement(isTrue));
    expect(sent, [4, 4]);
    expect(entry.episodes, 4);
  });

  test('a refused save goes back to the last saved count', () async {
    final watching = WatchingNow.i;
    addTearDown(() => watching.save = saveWatchProgress);
    var accept = true;
    watching.save = (_, __, ___) async => accept;
    final entry = show();
    expect(await watching.step(entry), isTrue);
    accept = false;
    final a = watching.step(entry), b = watching.step(entry);
    await Future.wait([a, b]);
    expect(await b, isFalse);
    expect(entry.episodes, 4);
  });

  testWidgets('breaking the ice twice still reveals what is under it',
      (tester) async {
    await tester.pumpWidget(
        _app(const IceEffectsHost(child: Center(child: Text('underneath')))));
    var revealed = 0;
    await tester.runAsync(() async {
      final a = IceEffects.i
          .shatter(const Offset(50, 50), onBroken: () => revealed++);
      final b = IceEffects.i
          .shatter(const Offset(90, 90), onBroken: () => revealed++);
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await Future.wait([a, b]);
    });
    await tester.pump(const Duration(seconds: 4));
    expect(revealed, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('About scrolls with the wheel and lays out when narrow',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(520, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      scrollBehavior: const AppScrollBehavior(),
      home: Scaffold(body: AboutView(onThanks: () {}, onLicence: () {})),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    final heading = find.text('Freeze it again');
    final before = tester.getTopLeft(heading).dy;
    await tester.sendEventToBinding(PointerScrollEvent(
        position: tester.getCenter(heading), scrollDelta: const Offset(0, 200)));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.getTopLeft(heading).dy, lessThan(before - 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('finishing a show throws crystals once and cleans up',
      (tester) async {
    await tester.pumpWidget(
        _app(const IceEffectsHost(child: Center(child: Text('underneath')))));
    IceEffects.i.celebrate();
    await tester.pump(const Duration(milliseconds: 400));
    IceEffects.i.celebrate();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('underneath'), findsOneWidget);
  });

  testWidgets('a hidden edit button leaves the tap to the poster',
      (tester) async {
    var opened = 0, edited = 0;
    await tester.pumpWidget(_app(Center(
      child: SizedBox(
        width: 150,
        height: 260,
        child: PosterCard(
          title: 't',
          onEdit: () => edited++,
          art: GestureDetector(
              behavior: HitTestBehavior.opaque, onTap: () => opened++),
        ),
      ),
    )));
    await tester.tapAt(tester.getCenter(find.byIcon(Icons.edit_outlined)));
    expect((opened, edited), (1, 0));
  });

  testWidgets('snow holds still while another app is in front',
      (tester) async {
    await tester.pumpWidget(_app(const FrostSnowStarsOverlay()));
    double frame() => (tester
            .widgetList<CustomPaint>(find.descendant(
                of: find.byType(FrostSnowStarsOverlay),
                matching: find.byType(CustomPaint)))
            .map((e) => e.painter)
            .whereType<FrostSnowPainter>()
            .single)
        .t;
    await tester.pump(const Duration(milliseconds: 400));
    final falling = frame();
    expect(falling, greaterThan(0));
    WindowsDesktopHelper.focused.value = false;
    await tester.pump(const Duration(seconds: 1));
    final held = frame();
    await tester.pump(const Duration(seconds: 1));
    expect(frame(), held);
    WindowsDesktopHelper.focused.value = true;
    await tester.pump(const Duration(milliseconds: 400));
    expect(frame(), isNot(held));
  });

  testWidgets('a few hits crack the ice, then it heals',
      (tester) async {
    await tester.pumpWidget(_app(
        const IceEffectsHost(child: Center(child: Text('underneath')))));
    for (var i = 0; i < 4; i++) {
      IceEffects.i.hit(const Offset(200, 200));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('underneath'), findsOneWidget);
  });
}
