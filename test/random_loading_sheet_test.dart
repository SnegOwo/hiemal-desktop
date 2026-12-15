import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/random_loading_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _originalText = "Loading Random Anime from your 'watching' list";

double _rotationOf(WidgetTester tester) {
  final transform = tester.widget<Transform>(
    find.byKey(const Key('random-snowflake-rotation')),
  );
  final m = transform.transform.storage;
  return math.atan2(m[1], m[0]);
}

Future<void> _pumpAway(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  Future<void> setUpApp(WidgetTester tester, Widget home) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
        fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test');
    await S.load(const Locale('en'));
    user = User.fromJson({});
    await tester.pumpWidget(MaterialApp(
      theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
      home: home,
    ));
    await tester.pump();
  }

  Widget loaderHome(Completer<int?> completer) {
    return Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            onPressed: () => openFutureAndNavigate<int?>(
              text: _originalText,
              future: completer.future,
              onData: (id) => Scaffold(body: Center(child: Text('detail $id'))),
              context: context,
              loadingBuilder: (_) => const RandomLoadingSheet(
                  text: _originalText, listName: 'watching'),
            ),
            child: const Text('random'),
          ),
        ),
      ),
    );
  }

  testWidgets('compact sheet animates, cycles phrases, then navigates',
      (tester) async {
    final completer = Completer<int?>();
    await setUpApp(tester, loaderHome(completer));

    await tester.tap(find.text('random'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(RandomLoadingSheet), findsOneWidget);
    final sheetHeight = tester.getSize(find.byType(BottomSheet)).height;
    expect(sheetHeight, lessThan(400));
    expect(sheetHeight, greaterThan(250));
    // Original sentence kept for assistive tech / finders.
    expect(find.bySemanticsLabel(_originalText), findsOneWidget);
    expect(find.text("shuffling your 'watching' list"), findsOneWidget);

    final firstAngle = _rotationOf(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect((_rotationOf(tester) - firstAngle).abs(), greaterThan(0.05));

    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('rolling the dice'), findsOneWidget);
    expect(find.text("shuffling your 'watching' list"), findsNothing);

    completer.complete(42);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byType(RandomLoadingSheet), findsNothing);
    expect(find.text('detail 42'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _pumpAway(tester);
  });

  testWidgets('error pops the sheet and keeps the flow intact', (tester) async {
    final completer = Completer<int?>();
    await setUpApp(tester, loaderHome(completer));

    await tester.tap(find.text('random'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(RandomLoadingSheet), findsOneWidget);

    completer.completeError(StateError('offline'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byType(RandomLoadingSheet), findsNothing);
    expect(find.text('detail null'), findsNothing);
    await _pumpAway(tester);
  });

  testWidgets('reduce motion is static with the first phrase', (tester) async {
    await setUpApp(
      tester,
      const MediaQuery(
        data: MediaQueryData(size: Size(390, 844), disableAnimations: true),
        child: Scaffold(
          body: Center(
            child:
                RandomLoadingSheet(text: _originalText, listName: 'watching'),
          ),
        ),
      ),
    );
    // MediaQuery above is inside MaterialApp's own; the sheet must still
    // read disableAnimations from some ancestor — verify via the angle.
    await tester.pump(const Duration(milliseconds: 300));
    final angle = _rotationOf(tester);
    expect(find.text("shuffling your 'watching' list"), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1000));
    expect(_rotationOf(tester), angle);
    expect(find.text("shuffling your 'watching' list"), findsOneWidget);
    expect(find.text('rolling the dice'), findsNothing);
    await _pumpAway(tester);
  });
}
