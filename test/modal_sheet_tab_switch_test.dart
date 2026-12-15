import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/homescreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/bottomnavbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void _drain(WidgetTester tester) {
  while (tester.takeException() != null) {}
}

Future<void> _pumpHome(WidgetTester tester) async {
  modalRouteTracker.reset();
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: const [S.delegate],
    supportedLocales: S.delegate.supportedLocales,
    theme: hiemalThemeData(hiemalColorScheme(Brightness.light)),
    navigatorObservers: [modalRouteTracker],
    home: const HomeScreen(),
  ));
  for (var i = 0;
      i < 50 && find.byType(BottomNavBar).evaluate().isEmpty;
      i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  _drain(tester);
  expect(find.byType(BottomNavBar), findsOneWidget);
}

Future<void> _openSheet(WidgetTester tester) async {
  // BottomNavBar is always in the tree (the startup tab may not be HomePage);
  // any context under the root navigator pushes the sheet identically.
  final ctx = tester.element(find.byType(BottomNavBar));
  showModalBottomSheet<void>(
    context: ctx,
    builder: (_) => const SizedBox(
      height: 200,
      child: Column(children: [Text('genre sheet test'), CloseButton()]),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
  _drain(tester);
  expect(find.text('genre sheet test'), findsOneWidget);
}

/// Barriers with a visible color. The home page route also builds a
/// transparent (null-color) ModalBarrier, so "no barrier" means no
/// *colored* barrier left behind.
List<ModalBarrier> _coloredBarriers(WidgetTester tester) => tester
    .widgetList<ModalBarrier>(find.byType(ModalBarrier))
    .where((b) => b.color != null)
    .toList();

Future<void> _settleSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
  _drain(tester);
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});
    // Keep the first-run feature dialog (and its barrier) out of the way.
    user.pref.firstTimePref.bg = false;
    user.pref.firstTimePref.news = false;
    user.pref.firstTimePref.homePageSize = false;
    user.pref.firstTimePref.prefferedTitle = false;
    user.pref.firstTimePref.startUpPage = false;
    user.pref.firstTimePref.themeV3 = false;
  });

  test('scrim is black54 in both modes (never the light-mode white frost)',
      () {
    expect(hiemalColorScheme(Brightness.light).scrim, Colors.black54);
    expect(hiemalColorScheme(Brightness.dark).scrim, Colors.black54);
  });

  testWidgets('tab switch dismisses an open sheet and its barrier',
      (tester) async {
    await _pumpHome(tester);
    await _openSheet(tester);

    // Barrier renders black54 even in light mode.
    expect(_coloredBarriers(tester).map((b) => b.color),
        contains(Colors.black54));

    // A modal barrier blocks real nav taps, so invoke the exact
    // onChanged the bottom nav (and rail/tray/shortcuts) call.
    tester.widget<BottomNavBar>(find.byType(BottomNavBar)).onChanged!(1);
    await _settleSheet(tester);

    expect(find.text('genre sheet test'), findsNothing);
    expect(_coloredBarriers(tester), isEmpty);
    expect(tester.widget<BottomNavBar>(find.byType(BottomNavBar)).startIndex,
        1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing a sheet normally leaves no barrier behind',
      (tester) async {
    await _pumpHome(tester);
    final initialTab =
        tester.widget<BottomNavBar>(find.byType(BottomNavBar)).startIndex;
    await _openSheet(tester);

    await tester.tap(find.byType(CloseButton));
    await _settleSheet(tester);

    expect(find.text('genre sheet test'), findsNothing);
    expect(_coloredBarriers(tester), isEmpty);
    expect(tester.widget<BottomNavBar>(find.byType(BottomNavBar)).startIndex,
        initialTab);
    expect(tester.takeException(), isNull);
  });
}
