import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/user/contentbuilder.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _list = () {
  const statuses = ['watching', 'completed', 'on_hold', 'dropped'];
  final items = List.generate(
    20,
    (i) => '''
  {"node": {"id": ${i + 1}, "title": "Show ${i + 1}",
            "num_episodes": 12, "media_type": "tv", "mean": 8.0,
            "main_picture": {"medium": "https://x.test/$i.jpg", "large": "https://x.test/$i.jpg"}},
   "list_status": {"status": "${statuses[i % statuses.length]}", "score": ${i % 11}, "num_episodes_watched": $i,
     "updated_at": "2026-01-0${(i % 9) + 1}T00:00:00+00:00"}}''',
  );
  return '{"data": [${items.join(',')}], "paging": {}}';
}();

/// Rect of the first row of the visible list page (the neighbour tab page can
/// be built off-screen).
Rect? _activeEntry(WidgetTester tester) {
  for (final element in find.byType(ContentAllWidget).evaluate()) {
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize) continue;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (rect.left >= -0.5 && rect.left < 1) return rect;
  }
  return null;
}

void main() {
  testWidgets('list top: band sits under the bar, first entry one row below it',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});
    user.status = AuthStatus.AUTHENTICATED;
    user.authResponse = AuthResponse(
      accessToken: 'token',
      tokenType: 'Bearer',
      expiresIn: 100000,
      createdTime: DateTime.now(),
    );
    StreamUtils.i.init();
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
        home: const Scaffold(body: UserPage()),
      ));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      while (tester.takeException() != null) {}

      final tabsStrip = tester.getRect(find
          .descendant(
              of: find.byType(SliverAppBar), matching: find.byType(TabBar))
          .first);
      final bar = tester.getRect(find
          .descendant(
              of: find.byType(SliverAppBar), matching: find.byType(AppBar))
          .first);
      final bodyTop = tester.getRect(find.byType(TabBarView)).top;
      final band =
          tester.getRect(find.byKey(const ValueKey('user-list-subheader')));
      final entry = _activeEntry(tester);
      expect(entry, isNotNull, reason: 'the loaded list draws a row');

      // Body starts exactly at the pinned bar's bottom edge.
      expect(bodyTop, closeTo(bar.bottom, 0.01));

      // Bar bottom -> search/filter band: nothing added. The band starts at
      // the body's first pixel; the only space above it is the pinned bar's
      // own fade tail (inside the bar, so content cannot paint over it).
      expect(band.top, closeTo(bodyTop, 0.01),
          reason: 'no dead padding between the bar and the row');
      expect(band.top - tabsStrip.bottom,
          lessThanOrEqualTo(HiemalFadeStrip.defaultTail + 0.01),
          reason: 'tabs -> row gap is the bar tail only '
              '(${band.top - tabsStrip.bottom}dp)');

      // The row band is opaque frost drawn over the list: the first entry
      // must start below it, one standard row gap away, never underneath.
      expect(entry!.top, greaterThanOrEqualTo(band.bottom),
          reason: 'first row is not hidden behind the band');
      final gap = entry.top - band.bottom;
      expect(gap, lessThanOrEqualTo(16.0),
          reason: 'search band -> first entry gap is ${gap}dp');
      expect(gap, greaterThanOrEqualTo(8.0),
          reason: 'search band -> first entry gap is ${gap}dp');

      // Kept fully visible and inside the band: the search and sort/filter
      // controls still work where they are drawn.
      final search = tester.getRect(find.descendant(
          of: find.byType(UserContentBuilder), matching: find.byIcon(Icons.search)));
      expect(search.top, greaterThanOrEqualTo(band.top));
      expect(search.bottom, lessThanOrEqualTo(band.bottom));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () => MockClient((request) async {
          final url = request.url.toString();
          if (url.contains('animelist') || url.contains('mangalist')) {
            return http.Response(_list, 200,
                headers: {'content-type': 'application/json'});
          }
          if (url.contains('/users/@me')) {
            return http.Response('{"id": 1, "name": "me"}', 200,
                headers: {'content-type': 'application/json'});
          }
          return http.Response('{}', 404);
        }));
    tester.takeException();
  });
}
