import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/settings/homepagesettings.dart';
import 'package:hiemal/user/hompagepref.dart';
import 'package:hiemal/user/prefvalue.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host() => MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: const HomePageSettings(),
    );

List<String> _titles() =>
    user.pref.hpApiPrefList.map((e) => e.value.title).toList();

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=x');
    await S.load(const Locale('en'));
    user = User.fromJson({});
    user.pref.hpApiPrefList = [
      for (final t in ['Alpha', 'Beta', 'Gamma', 'Delta'])
        HomePageApiPref.fromValues(
          contentType: HomePageType.top_anime,
          value: PrefValue(title: t),
        ),
    ];
  });

  testWidgets('pinned header has solid frost backdrop behind title row',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host());
    await tester.pump();

    final backdrop = tester.widget<HiemalTitleRowBackdrop>(
        find.byType(HiemalTitleRowBackdrop));
    // No custom bottom row: backdrop spans the full pinned bar height
    // (inset + toolbar + fade tail), flush with the first content, so
    // the title anchored above the bar bottom sits on solid frost.
    expect(backdrop.height,
        tester.view.padding.top +
            kToolbarHeight +
            HiemalFadeStrip.defaultTail);
    expect(find.byType(SliverReorderableList), findsOneWidget);
    expect(find.byIcon(Icons.drag_indicator), findsNWidgets(4));
    expect(find.byIcon(Icons.edit), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging a row by its handle reorders and persists order',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host());
    await tester.pump();
    expect(_titles(), ['Alpha', 'Beta', 'Gamma', 'Delta']);

    final handle = tester.getCenter(find.byIcon(Icons.drag_indicator).first);
    final gesture = await tester.startGesture(handle);
    for (var i = 0; i < 17; i++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    // Alpha was dragged down past at least one row.
    expect(_titles().first, 'Beta');
    expect(_titles(), containsAll(['Alpha', 'Beta', 'Gamma', 'Delta']));

    // Order survives the same JSON round-trip setIntance/load uses.
    final reloaded =
        User.fromJson(jsonDecode(jsonEncode(user.toJson())) as Map<String, dynamic>);
    expect(
      reloaded.pref.hpApiPrefList.map((e) => e.value.title).toList(),
      _titles(),
    );
    expect(tester.takeException(), isNull);
  });
}
