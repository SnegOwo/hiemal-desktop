import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:hiemal/api/malforum.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/forumposts.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
      'forum posts: fade tail in pinned bar bottom, backdrop present, '
      'first content below the tail at rest', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await initializeDateFormatting();
    await S.load(const Locale('en'));
    user = User.fromJson({});
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: ForumPostsScreen(
          topic: ForumTopicsData(
            id: 1,
            title: 'Test topic',
            createdAt: DateTime(2026, 1, 1),
            createdBy: ForumUser(name: 'OP'),
            numberOfPosts: 100,
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Collapsing-bar pattern: collapse-driven frost backdrop behind the
      // title row, and the page strip in a pinnedBar bottom slot whose
      // height is the 50dp strip plus the 36dp fade tail.
      expect(find.byType(HiemalTitleRowBackdrop), findsOneWidget);
      final bottom = tester.widget<PreferredSize>(find
          .descendant(
              of: find.byType(SliverAppBar),
              matching: find.byType(PreferredSize))
          .first);
      expect(bottom.preferredSize.height,
          50 + HiemalFadeStrip.defaultTail);

      final barRect = tester.getRect(find.descendant(
          of: find.byType(SliverAppBar), matching: find.byType(AppBar)));
      // Expanded bar height unchanged: 270dp expandedHeight plus the
      // 24dp primary top inset.
      expect(barRect.height, 270 + 24);

      // At rest the first content (loading spinner below its 30dp spacer)
      // starts at or below the bar's bottom edge, i.e. clear of the fade
      // tail that ends exactly at that edge.
      final spinner = find.byType(CircularProgressIndicator);
      if (spinner.evaluate().isNotEmpty) {
        expect(tester.getRect(spinner.first).top,
            greaterThanOrEqualTo(barRect.bottom));
      }
      expect(tester.takeException(), isNull);
    }, () {
      return MockClient((request) async {
        return http.Response('<html><body></body></html>', 200,
            headers: {'content-type': 'text/html'});
      });
    });
  });
}
