import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/forumpage.dart';
import 'package:hiemal/pages/homepage.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Brightness of one pixel column of [key]'s boundary, rows [y0]..[y1].
Future<List<int>> _column(
    WidgetTester tester, GlobalKey key, int x, int y0, int y1) async {
  late List<int> out;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    final data = (await image.toByteData(format: ImageByteFormat.rawRgba))!;
    final w = image.width;
    out = [
      for (var y = y0; y <= y1; y++)
        (0.299 * data.getUint8((y * w + x) * 4) +
                0.587 * data.getUint8((y * w + x) * 4 + 1) +
                0.114 * data.getUint8((y * w + x) * 4 + 2))
            .round()
    ];
  });
  return out;
}

Rect _barRect(WidgetTester tester) => tester.getRect(
    find.descendant(of: find.byType(SliverAppBar), matching: find.byType(AppBar)));

/// The vertical scrollable with the most scrollable extent (the page body,
/// not a horizontal chip/poster row).
ScrollableState _bodyScrollable(WidgetTester tester) {
  ScrollableState? best;
  for (final s in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
    if (s.position.axis != Axis.vertical) continue;
    if (best == null ||
        s.position.maxScrollExtent > best.position.maxScrollExtent) {
      best = s;
    }
  }
  expect(best, isNotNull, reason: 'no vertical scrollable found');
  return best!;
}

Future<void> _probeFastScroll(
  WidgetTester tester, {
  required String name,
  required Widget host,
}) async {
  tester.view.physicalSize = const Size(400, 430);
  tester.view.devicePixelRatio = 1.0;
  tester.view.padding = const FakeViewPadding(top: 24);
  tester.view.viewPadding = const FakeViewPadding(top: 24);
  final key = GlobalKey();
  await http.runWithClient(() async {
    await tester.pumpWidget(MaterialApp(
      theme: hiemalThemeData(hiemalColorScheme(Brightness.dark)),
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: Scaffold(
        body: RepaintBoundary(
          key: key,
          child: Stack(children: [
            // Bright page behind the host: any gap/slit at the joint
            // opened by a one-frame-late overlay shows up bright.
            const Positioned.fill(child: ColoredBox(color: Colors.white)),
            host,
          ]),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(seconds: 1));
    while (tester.takeException() != null) {}

    final restBar = _barRect(tester);
    expect(find.byType(HiemalBelowBarFade), findsNothing,
        reason: '$name: fade must live in the pinned bar, not an overlay');

    // Fast fling stand-in: jump straight to max extent, ONE pump. An
    // overlay positioned from scroll state/computed tops lags a frame
    // here and slits open; the in-bar gradient cannot.
    final scrollable = _bodyScrollable(tester);
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pump();

    expect(_barRect(tester), restBar,
        reason: '$name: bar geometry moved after one-pump jump to max');
    expect(find.byType(HiemalBelowBarFade), findsNothing, reason: name);

    final bottom = restBar.bottom.round();
    // Solid band just above the strip bottom at x6 (clear of chip/tab
    // glyphs at the right edge and of the tab indicator's bottom 2px):
    // backdrop + strip gradient are opaque frost there.
    final seam = await _column(tester, key, 6, bottom - 45, bottom - 39);
    expect(seam.every((v) => v <= 20), isTrue,
        reason: '$name: gap/slit in seam band after fast jump: $seam');
    final topStrip = await _column(tester, key, 200, 0, 6);
    expect(topStrip.every((v) => v <= 20), isTrue,
        reason: '$name: status inset uncovered after fast jump: $topStrip');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }, () => MockClient((request) async {
        if (request.url.path.contains('forum/boards')) {
          return http.Response('{}', 200,
              headers: {'content-type': 'application/json'});
        }
        if (request.url.path.contains('animelist') ||
            request.url.path.contains('mangalist')) {
          return http.Response('{"data": [], "paging": {}}', 200);
        }
        if (request.url.path.contains('forum')) {
          return http.Response('<html><body></body></html>', 200,
              headers: {'content-type': 'text/html'});
        }
        return http.Response('{}', 404);
      }));
  tester.takeException();
}

Future<void> _setup() async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://x.test');
  await S.load(const Locale('en'));
  user = User.fromJson({});
}

void main() {
  testWidgets('home: one-pump jump to max extent leaves no gap at joint',
      (tester) async {
    await _setup();
    addTearDown(tester.view.reset);
    await _probeFastScroll(tester, name: 'home', host: const HomePage());
  });

  testWidgets('forum: one-pump jump to max extent leaves no gap at joint',
      (tester) async {
    await _setup();
    addTearDown(tester.view.reset);
    await _probeFastScroll(tester, name: 'forum', host: const ForumPage());
  });

  testWidgets('list: one-pump jump to max extent leaves no gap at joint',
      (tester) async {
    await _setup();
    user.status = AuthStatus.AUTHENTICATED;
    user.authResponse = AuthResponse(
        accessToken: 'token',
        tokenType: 'Bearer',
        expiresIn: 100000,
        createdTime: DateTime.now());
    StreamUtils.i.init();
    addTearDown(tester.view.reset);
    await _probeFastScroll(tester, name: 'list', host: const UserPage());
  });
}
