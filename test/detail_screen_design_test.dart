import 'dart:io';

import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/autosize_copy_text.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The detail screen must pick its colours from the palette, so dark and light
/// both resolve — no raw white/black leaks into the header or the primary pill.
void main() {
  testWidgets('detail header and primary pill follow the palette',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});

    for (final brightness in [Brightness.dark, Brightness.light]) {
      final palette = brightness == Brightness.dark
          ? HiemalPalette.dark
          : HiemalPalette.light;

      await http.runWithClient(() async {
        tester.view.physicalSize = const Size(800, 600);
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(MaterialApp(
          theme: hiemalThemeData(hiemalColorScheme(brightness)),
          localizationsDelegates: const [S.delegate],
          supportedLocales: S.delegate.supportedLocales,
          home: ContentDetailedScreen(
            category: 'anime',
            id: 1,
            node: Node(id: 1, title: 'Naruto'),
          ),
        ));
        await tester.pump();
        // Let MaterialApp's theme crossfade finish before reading colours.
        await tester.pump(const Duration(milliseconds: 400));

        // Title: Poppins 700, tracked, glacier.
        final title = tester
            .widget<AutoSizeCopyText>(find.byType(AutoSizeCopyText).first);
        expect(title.style?.fontFamily, 'Poppins');
        expect(title.style?.fontWeight, FontWeight.w700);
        expect(title.style?.fontSize, 27);
        expect(title.style?.letterSpacing, -0.8);
        expect(title.style?.color, palette.glacier);

        // Primary action: 54dp glacier pill, float depth, pill radius.
        // Phone width: tablet hides the pill for an app-bar edit button.
        tester.view.physicalSize = const Size(400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final pill = find.byType(HiemalPressable);
        expect(pill, findsOneWidget);
        expect(tester.getSize(pill).height, 54.0);
        final decorations = tester
            .widgetList<Container>(
                find.descendant(of: pill, matching: find.byType(Container)))
            .map((c) => c.decoration)
            .whereType<BoxDecoration>();
        expect(
          decorations.any((d) =>
              d.color == palette.glacier &&
              d.borderRadius == HiemalShape.pill),
          isTrue,
          reason: 'primary action is a glacier pill in both brightnesses',
        );
        expect(
          decorations.any((d) => (d.boxShadow ?? const []).isNotEmpty),
          isFalse,
          reason: 'the monochrome pill has no drop shadow',
        );

        // Let pending retries settle so no timer outlives the test.
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(seconds: 5));
        }
        expect(tester.takeException(), isNull);
      }, () {
        return MockClient((request) async {
          throw const SocketException('offline');
        });
      });
    }
  });
}
