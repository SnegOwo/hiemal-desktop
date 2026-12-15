import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/streamutils.dart';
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
    60,
    (i) => '''
  {"node": {"id": ${i + 1}, "title": "Show ${i + 1}",
            "main_picture": {"medium": "https://x.test/$i.jpg", "large": "https://x.test/$i.jpg"}},
   "list_status": {"status": "${statuses[i % statuses.length]}", "score": ${i % 11}, "num_episodes_watched": $i}}''',
  );
  return '{"data": [${items.join(',')}], "paging": {}}';
}();

void main() {
  testWidgets('anime/manga switch is never clipped while scrolling',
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
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const UserPage(),
      ));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      tester.takeException();

      final switchFinder = find.byType(AnimeMangaChangeWidget);
      expect(switchFinder, findsOneWidget);

      Rect switchRect() => tester.getRect(switchFinder);
      void expectFullyVisible(String label, double fullHeight) {
        final rect = switchRect();
        final bar = tester.getRect(
            find.descendant(of: find.byType(SliverAppBar), matching: find.byType(AppBar)).first);
        // Tolerance: the switch's press spring can overshoot scale briefly.
        expect(rect.height, closeTo(fullHeight, 4), reason: label);
        expect(rect.top, greaterThanOrEqualTo(bar.top), reason: label);
        expect(rect.bottom, lessThanOrEqualTo(bar.bottom), reason: label);
        expect(rect.top, greaterThanOrEqualTo(0), reason: label);
        expect(rect.bottom, lessThanOrEqualTo(900), reason: label);
      }

      final fullHeight = switchRect().height;
      expectFullyVisible('offset 0', fullHeight);

      // A little scroll: the reported clip happens here.
      await tester.dragFrom(const Offset(600, 700), const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 300));
      expectFullyVisible('small scroll', fullHeight);

      // Fully collapsed / scrolled deep into the list.
      await tester.dragFrom(const Offset(600, 700), const Offset(0, -1500));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.dragFrom(const Offset(600, 700), const Offset(0, -1500));
      await tester.pump(const Duration(milliseconds: 300));
      expectFullyVisible('collapsed', fullHeight);

      // Still tappable collapsed: tapping manga flips the status tabs.
      await tester.tap(find.text('manga'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('reading ('), findsWidgets);
      expectFullyVisible('after tap', fullHeight);

      // Back to the top.
      await tester.dragFrom(const Offset(600, 400), const Offset(0, 3000));
      await tester.pump(const Duration(milliseconds: 300));
      expectFullyVisible('back at top', fullHeight);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () => MockClient((request) async {
          final url = request.url.toString();
          if (url.contains('animelist') || url.contains('mangalist')) {
            return http.Response(_list, 200);
          }
          if (url.contains('/users/@me')) {
            return http.Response('{"id": 1, "name": "me"}', 200);
          }
          return http.Response('{}', 404);
        }));
    tester.takeException();
  });
}
