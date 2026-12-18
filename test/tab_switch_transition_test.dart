import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/widgets/tab_switch_transition.dart';

/// Minimal stand-in for HomeScreen's tab bar: same `_selectTab` direction
/// logic, driving the real [TabSwitchTransition] around an [IndexedStack].
class _Harness extends StatefulWidget {
  const _Harness({this.reduceMotion = false});
  final bool reduceMotion;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  int index = 0;
  int direction = 0;

  void _select(int value) {
    direction = value > index ? 1 : (value < index ? -1 : 0);
    setState(() => index = value);
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        Expanded(
          child: TabSwitchTransition(
            tabIndex: index,
            direction: direction,
            child: IndexedStack(
              index: index,
              children: [
                for (var i = 0; i < 5; i++) Center(child: Text('Tab $i')),
              ],
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (var i = 0; i < 5; i++)
              TextButton(
                key: ValueKey('nav$i'),
                onPressed: () => _select(i),
                child: Text('nav$i'),
              ),
          ],
        ),
      ],
    );
    return MaterialApp(
      home: Scaffold(
        body: widget.reduceMotion
            ? MediaQuery(
                data: const MediaQueryData(disableAnimations: true),
                child: body,
              )
            : body,
      ),
    );
  }
}

const _incomingKey = ValueKey('tabSwitchIncoming');
const _outgoingKey = ValueKey('tabSwitchOutgoing');

/// Layer wrappers are keyed [Opacity]s; the first descendant Transform is
/// the translate and the last is the scale.
double _dxOf(WidgetTester tester, Key key) => tester
    .widgetList<Transform>(
        find.descendant(of: find.byKey(key), matching: find.byType(Transform)))
    .first
    .transform
    .getTranslation()
    .x;

double _scaleOf(WidgetTester tester, Key key) => tester
    .widgetList<Transform>(
        find.descendant(of: find.byKey(key), matching: find.byType(Transform)))
    .last
    .transform
    .storage[0];

double _opacityOf(WidgetTester tester, Key key) =>
    tester.widget<Opacity>(find.byKey(key)).opacity;

List<int> _stackIndices(WidgetTester tester) => tester
    .widgetList<IndexedStack>(find.byType(IndexedStack))
    .map((s) => s.index!)
    .toList();

final _blurSigma = RegExp(r'ImageFilter\.blur\(\s*([-0-9.eE]+)');

/// Blur sigma applied to a layer, or 0 when it has no [ImageFiltered].
double _blurOf(WidgetTester tester, Key key) {
  final filtered = find.descendant(
      of: find.byKey(key), matching: find.byType(ImageFiltered));
  if (filtered.evaluate().isEmpty) return 0;
  final filter = tester.widget<ImageFiltered>(filtered.first).imageFilter;
  final match = _blurSigma.firstMatch(filter.toString());
  return match == null ? 0 : double.parse(match.group(1)!);
}

void main() {
  testWidgets('higher tab slides in from the right, lower from the left',
      (tester) async {
    await tester.pumpWidget(const _Harness());
    expect(find.byType(TabSwitchTransition), findsOneWidget);
    expect(find.byType(IndexedStack), findsOneWidget);
    expect(_dxOf(tester, _incomingKey), 0);
    expect(_opacityOf(tester, _incomingKey), 1);
    expect(_scaleOf(tester, _incomingKey), 1);

    // 0 -> 4: overlapping crossfade from the first tick — incoming is
    // already moving/fading (no dead phase, no phase swap), outgoing
    // beneath fades faster than it slides away, toward -x for dir +1.
    await tester.tap(find.byKey(const ValueKey('nav4')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final transition =
        tester.widget<TabSwitchTransition>(find.byType(TabSwitchTransition));
    expect(transition.direction, 1);
    expect(_stackIndices(tester), [0, 4]);
    final inDx40 = _dxOf(tester, _incomingKey);
    expect(inDx40, greaterThan(0));
    // Entry offset is _slide (32dp); at 40ms it is partway in.
    expect(inDx40, lessThanOrEqualTo(32));
    expect(_opacityOf(tester, _incomingKey), greaterThan(0));
    expect(_opacityOf(tester, _incomingKey), lessThan(1));
    expect(_scaleOf(tester, _incomingKey), lessThan(1));
    expect(_scaleOf(tester, _incomingKey), greaterThanOrEqualTo(0.985));
    expect(_dxOf(tester, _outgoingKey), lessThan(0));
    expect(_dxOf(tester, _outgoingKey), greaterThanOrEqualTo(-16));
    expect(_opacityOf(tester, _outgoingKey), lessThan(1));
    expect(_opacityOf(tester, _outgoingKey), greaterThan(0));
    expect(_scaleOf(tester, _outgoingKey), lessThanOrEqualTo(1));
    // Outgoing layer must not eat taps or leak into semantics.
    expect(
        tester
            .widgetList<IgnorePointer>(find.ancestor(
                of: find.byKey(_outgoingKey),
                matching: find.byType(IgnorePointer)))
            .first
            .ignoring,
        isTrue);
    expect(
        tester
            .widgetList<ExcludeSemantics>(find.ancestor(
                of: find.byKey(_outgoingKey),
                matching: find.byType(ExcludeSemantics)))
            .first
            .excluding,
        isTrue);

    // Still overlapping at 100ms (the old code had swapped phases at 90ms):
    // incoming has travelled further in and faded further.
    await tester.pump(const Duration(milliseconds: 60));
    expect(_stackIndices(tester), [0, 4]);
    expect(_dxOf(tester, _incomingKey), lessThan(inDx40));
    expect(_opacityOf(tester, _incomingKey), greaterThan(0));

    // Settles exactly on the new tab by ~300ms.
    await tester.pump(const Duration(milliseconds: 210));
    expect(_stackIndices(tester), [4]);
    expect(_dxOf(tester, _incomingKey), 0);
    expect(_opacityOf(tester, _incomingKey), 1);
    expect(_scaleOf(tester, _incomingKey), 1);
    // IndexedStack was never unmounted, so tab state survives the switch.
    expect(find.byType(IndexedStack), findsOneWidget);

    // 4 -> 0: reverse. Incoming from the left (-x), outgoing toward +x.
    await tester.tap(find.byKey(const ValueKey('nav0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final t2 =
        tester.widget<TabSwitchTransition>(find.byType(TabSwitchTransition));
    expect(t2.direction, -1);
    expect(_stackIndices(tester), [4, 0]);
    expect(_dxOf(tester, _incomingKey), lessThan(0));
    expect(_dxOf(tester, _incomingKey), greaterThanOrEqualTo(-32));
    expect(_opacityOf(tester, _incomingKey), greaterThan(0));
    expect(_dxOf(tester, _outgoingKey), greaterThan(0));
    expect(_dxOf(tester, _outgoingKey), lessThanOrEqualTo(16));
    expect(_opacityOf(tester, _outgoingKey), lessThan(1));

    await tester.pump(const Duration(milliseconds: 270));
    expect(_stackIndices(tester), [0]);
    expect(_dxOf(tester, _incomingKey), 0);
    expect(_opacityOf(tester, _incomingKey), 1);
    expect(_scaleOf(tester, _incomingKey), 1);
  });

  testWidgets('mid-transition tap redirects from the visible state',
      (tester) async {
    await tester.pumpWidget(const _Harness());
    await tester.tap(find.byKey(const ValueKey('nav2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    // Redirect to a third tab: the visible composite (tab 0 ghost under
    // the half-entered tab 2) must survive intact at the tap instant —
    // neither layer resets to opacity 1 / offset 0, and the new incoming
    // tab starts fresh from its +32dp entry offset on top.
    await tester.tap(find.byKey(const ValueKey('nav4')));
    await tester.pump();
    expect(_stackIndices(tester), [0, 2, 4]);
    final primaryOpacity = _opacityOf(tester, _outgoingKey);
    expect(primaryOpacity, greaterThan(0.3));
    expect(primaryOpacity, lessThanOrEqualTo(1));
    expect(_dxOf(tester, _outgoingKey), greaterThan(0));
    expect(_dxOf(tester, _outgoingKey), lessThan(20));
    final ghostOpacity = _opacityOf(tester, const ValueKey('tabSwitchGhost0'));
    expect(ghostOpacity, greaterThan(0));
    expect(ghostOpacity, lessThan(primaryOpacity));
    expect(_dxOf(tester, _incomingKey), closeTo(32, 0.01));
    expect(_scaleOf(tester, _incomingKey), lessThan(1));

    // Settles exactly on the last tapped tab.
    await tester.pump(const Duration(milliseconds: 320));
    expect(_stackIndices(tester), [4]);
    expect(find.text('Tab 4'), findsOneWidget);
    expect(_dxOf(tester, _incomingKey), 0);
    expect(_opacityOf(tester, _incomingKey), 1);
    expect(_scaleOf(tester, _incomingKey), 1);
  });

  testWidgets('tap-back mid-transition settles on the original tab',
      (tester) async {
    await tester.pumpWidget(const _Harness());
    await tester.tap(find.byKey(const ValueKey('nav3')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.byKey(const ValueKey('nav0')));
    await tester.pump();
    expect(_stackIndices(tester), containsAllInOrder([0, 3, 0]));

    await tester.pump(const Duration(milliseconds: 320));
    expect(_stackIndices(tester), [0]);
    expect(_dxOf(tester, _incomingKey), 0);
    expect(_opacityOf(tester, _incomingKey), 1);
    expect(_scaleOf(tester, _incomingKey), 1);
  });

  testWidgets('reduce motion is a plain 120ms fade with no slide/scale',
      (tester) async {
    await tester.pumpWidget(const _Harness(reduceMotion: true));
    await tester.tap(find.byKey(const ValueKey('nav4')));
    await tester.pump();
    // Instant swap, plain fade: no outgoing hold, no translation ever.
    expect(_stackIndices(tester), [4]);
    expect(_dxOf(tester, _incomingKey), 0);
    expect(_scaleOf(tester, _incomingKey), 1);
    expect(_opacityOf(tester, _incomingKey), lessThan(1));

    // Mid-fade redirect resumes from the current opacity, not 0.
    await tester.pump(const Duration(milliseconds: 60));
    final midOpacity = _opacityOf(tester, _incomingKey);
    await tester.tap(find.byKey(const ValueKey('nav1')));
    await tester.pump();
    expect(_stackIndices(tester), [1]);
    expect(_opacityOf(tester, _incomingKey), closeTo(midOpacity, 0.05));

    await tester.pump(const Duration(milliseconds: 120));
    expect(_dxOf(tester, _incomingKey), 0);
    expect(_scaleOf(tester, _incomingKey), 1);
    expect(_opacityOf(tester, _incomingKey), 1);
  });

  testWidgets('blur follows the fade: incoming sharpens, outgoing softens',
      (tester) async {
    await tester.pumpWidget(const _Harness());
    expect(find.byType(ImageFiltered), findsNothing);

    await tester.tap(find.byKey(const ValueKey('nav4')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    final out30 = _blurOf(tester, _outgoingKey);
    final in30 = _blurOf(tester, _incomingKey);
    expect(out30, greaterThan(0));
    expect(out30, lessThanOrEqualTo(6.0));
    expect(in30, greaterThan(0));
    expect(in30, lessThan(2.0));

    await tester.pump(const Duration(milliseconds: 60));
    expect(_blurOf(tester, _outgoingKey), greaterThan(out30));
    expect(_blurOf(tester, _incomingKey), lessThan(in30));

    // Settled: nothing blurred, no ImageFiltered left in the tree.
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(ImageFiltered), findsNothing);
  });

  testWidgets('reduced motion never builds an ImageFiltered', (tester) async {
    await tester.pumpWidget(const _Harness(reduceMotion: true));
    await tester.tap(find.byKey(const ValueKey('nav4')));
    await tester.pump();
    expect(find.byType(ImageFiltered), findsNothing);
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(ImageFiltered), findsNothing);
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(ImageFiltered), findsNothing);
  });
}
