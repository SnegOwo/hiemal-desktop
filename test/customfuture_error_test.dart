import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  setUp(() async {
    await S.load(const Locale('en'));
  });

  testWidgets('CFutureBuilder leaves the loader when the future fails',
      (tester) async {
    await tester.pumpWidget(_host(
      CFutureBuilder<int>(
        future: Future<int>.delayed(
          Duration.zero,
          () => throw Exception('boom'),
        ),
        done: (_) => const Text('done'),
        loadingChild: const Text('loading'),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('loading'), findsNothing);
    expect(find.text('done'), findsNothing);
    expect(find.text(S.current.Error_Loading_Content), findsOneWidget);
    expect(find.text(S.current.refresh), findsNothing);
  });

  Future<void> pumpUntilFound(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 20 && finder.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  testWidgets('the error banner sits at the bottom and slides in',
      (tester) async {
    final host = MaterialApp(
      home: Scaffold(
        body: CFutureBuilder<int>(
          future: Future<int>.delayed(
            Duration.zero,
            () => throw Exception('boom'),
          ),
          done: (_) => const Text('done'),
          loadingChild: const Text('loading'),
          onRetry: () {},
        ),
      ),
    );
    await tester.pumpWidget(host);
    final text = find.text(S.current.Error_Loading_Content);
    await pumpUntilFound(tester, text);
    final startDy = tester.getTopLeft(text).dy;
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getTopLeft(text).dy, lessThan(startDy),
        reason: 'slides up from below');
    await tester.pumpAndSettle();
    final bottom = tester.getBottomLeft(find.text(S.current.refresh)).dy;
    expect(bottom, greaterThan(500), reason: 'anchored bottom');
  });

  testWidgets('reduced motion shows the banner without sliding',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Scaffold(
          body: CFutureBuilder<int>(
            future: Future<int>.delayed(
              Duration.zero,
              () => throw Exception('boom'),
            ),
            done: (_) => const Text('done'),
            loadingChild: const Text('loading'),
          ),
        ),
      ),
    ));
    final text = find.text(S.current.Error_Loading_Content);
    await pumpUntilFound(tester, text);
    final firstDy = tester.getTopLeft(text).dy;
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getTopLeft(text).dy, firstDy);
  });

  testWidgets('StateFullFutureWidget retries a failed future', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_host(
      StateFullFutureWidget<int>(
        future: () async {
          calls++;
          if (calls == 1) throw Exception('boom');
          return 42;
        },
        done: (snapshot) => Text('value ${snapshot.data}'),
        loadingChild: const Text('loading'),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('loading'), findsNothing);
    await tester.tap(find.text(S.current.refresh));
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text('value 42'), findsOneWidget);
  });
}
