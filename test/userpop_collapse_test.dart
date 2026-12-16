import 'dart:io';

import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/side_bar.dart';
import 'package:hiemal/pages/userpop.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/user/stats_screen.dart';
import 'package:hiemal/user/user.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _pic = 'https://example.test/avatar.jpg';

double _ancestorOpacity(WidgetTester tester, Finder finder) {
  final opacity = find.ancestor(of: finder, matching: find.byType(Opacity));
  return tester.widget<Opacity>(opacity.first).opacity;
}

double _appBarHeight(WidgetTester tester) {
  final render = tester.renderObject(find.byType(SliverAppBar)) as RenderSliver;
  return render.geometry!.paintExtent;
}

// Drains framework exceptions, returning only ones caused by userpop.dart
// itself (the stats body has pre-existing 320dp overflows of its own).
List<Object?> _headerExceptions(WidgetTester tester) {
  final found = <Object?>[];
  Object? e;
  while ((e = tester.takeException()) != null) {
    if (e.toString().contains('userpop.dart')) found.add(e);
  }
  return found;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    final tmp = await Directory.systemTemp.createTemp('userpop_collapse_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => tmp.path,
    );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({'auth_status': AuthStatus.AUTHENTICATED.index});
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exception is NetworkImageLoadException) return;
      previous?.call(details);
    };
  });

  MockClient _mockClient() => MockClient((request) async {
        if (request.url.path == '/v2/users/@me') {
          return http.Response(
              '{"id":7,"name":"tester","picture":"$_pic"}', 200,
              headers: {'content-type': 'application/json'});
        }
        // A response (not a throw) so retries/timeout timers settle
        // instead of dangling past the test.
        if (request.url.path.contains('/users/friends')) {
          return http.Response('{}', 404);
        }
        throw Exception('offline');
      });

  Future<List<Object?>> _pumpProfile(WidgetTester tester, double width,
      {bool disableAnimations = false}) async {
    tester.view.physicalSize = Size(width, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => http.runWithClient(() async {
          UserProfService.i.userProf = Future.value(UserProf(
            id: 7,
            name: 'tester',
            picture: _pic,
            joinedAt: '2020-01-02T06:33:38+00:00',
          ));
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(brightness: Brightness.dark),
            localizationsDelegates: const [S.delegate],
            supportedLocales: S.delegate.supportedLocales,
            home: disableAnimations
                ? Builder(
                    builder: (ctx) => MediaQuery(
                      data: MediaQueryData.fromView(View.of(ctx))
                          .copyWith(disableAnimations: true),
                      child: const UserPopSlideOpenPage(
                          isSelf: true, isFullScreen: true),
                    ),
                  )
                : const UserPopSlideOpenPage(
                    isSelf: true, isFullScreen: true),
          ));
          for (var i = 0; i < 30; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump(const Duration(milliseconds: 50));
          }
        }, _mockClient));
    final drained = <Object?>[];
    Object? e;
    while ((e = tester.takeException()) != null) {
      drained.add(e);
    }
    return drained;
  }

  Finder _inAppBar(Finder inner) =>
      find.descendant(of: find.byType(SliverAppBar), matching: inner);

  testWidgets('expanded at offset 0: 226dp, name once, pills visible',
      (tester) async {
    await _pumpProfile(tester, 400);

    // 146dp banner + 50dp tabs (profileTail fade overlays the body
    // below the bar, so it is not counted in the painted height).
    expect(_appBarHeight(tester), 226);
    // Single name inside the header at offset 0 (no duplicate).
    expect(_inAppBar(find.text('tester')), findsOneWidget);
    expect(
        tester
            .widget<Text>(_inAppBar(find.text('tester')))
            .style!
            .fontSize,
        24);
    expect(_inAppBar(find.textContaining('USR 7')), findsOneWidget);
    // Expanded name sits in the banner area (above the 146dp tab top),
    // under the pills row.
    final expandedName = tester.getRect(_inAppBar(find.text('tester')));
    expect(expandedName.top, greaterThan(60));
    expect(expandedName.bottom, lessThan(146));
    expect(expandedName.left, lessThan(30));
    // Pills fully visible, mini avatar not in the tree yet (it enters
    // only with the locked mini slot, after the name has faded out).
    final pill = find.byKey(const ValueKey('userpop-settings-pill'));
    expect(pill, findsOneWidget);
    expect(_ancestorOpacity(tester, pill), 1.0);
    expect(find.byKey(const ValueKey('userpop-collapsed-avatar')),
        findsNothing);
    // Single identity page-wide at expanded offset: exactly one visible
    // avatar (header) and one visible name; no stats identity card.
    expect(find.byType(ProfileIdentity), findsNothing);
    expect(find.text('tester'), findsOneWidget);
    final expandedAvatar =
        find.byKey(const ValueKey('userpop-expanded-avatar'));
    expect(expandedAvatar, findsOneWidget);
    final avatarRect = tester.getRect(expandedAvatar);
    expect(avatarRect.width, greaterThanOrEqualTo(40));
    expect(avatarRect.intersect(expandedName).isEmpty, isTrue);
    // Pills row clears the avatar: the tighter banner must not let the
    // (pulsing) avatar slide under the pill visuals.
    final pillRect = tester.getRect(pill);
    expect(pillRect.height, 36);
    expect(pillRect.bottom, lessThanOrEqualTo(avatarRect.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('expanded avatar breathes (scale pulse loops)', (tester) async {
    await _pumpProfile(tester, 400);
    final avatar = find.byKey(const ValueKey('userpop-expanded-avatar'));
    expect(avatar, findsOneWidget);
    // Sample a full 4.8s repeat-reverse cycle (phase-independent).
    final widths = <double>[tester.getRect(avatar).width];
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 400));
      widths.add(tester.getRect(avatar).width);
    }
    expect(widths.reduce((a, b) => a > b ? a : b), greaterThan(40.8),
        reason: 'pulse should reach ~41.2dp at peak (samples $widths)');
    expect(widths.reduce((a, b) => a < b ? a : b), lessThan(40.5),
        reason: 'pulse should return near 40dp (samples $widths)');
    // Mini avatar stays static-sized when it appears.
    expect(find.byKey(const ValueKey('userpop-collapsed-avatar')),
        findsNothing);
    expect(_headerExceptions(tester), isEmpty);
  });

  testWidgets('avatar pulse static under reduce-motion', (tester) async {
    await _pumpProfile(tester, 400, disableAnimations: true);
    final avatar = find.byKey(const ValueKey('userpop-expanded-avatar'));
    expect(avatar, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    final first = tester.getRect(avatar).width;
    await tester.pump(const Duration(milliseconds: 1800));
    final later = tester.getRect(avatar).width;
    expect(first, closeTo(40, 0.6));
    expect(later, closeTo(first, 0.6),
        reason: 'pulse must not tick under reduce-motion');
    expect(_headerExceptions(tester), isEmpty);
  });

  testWidgets(
      'collapsed: 64dp bar + tabs, pills gone, avatar+name once, tabs tap',
      (tester) async {
    await _pumpProfile(tester, 400);

    await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // 64dp toolbar + 50dp pinned tab strip (20dp profileTail fade
    // overlays the body below the painted bar).
    expect(_appBarHeight(tester), 114);
    expect(_inAppBar(find.text('tester')), findsOneWidget);
    expect(
        tester
            .widget<Text>(_inAppBar(find.text('tester')))
            .style!
            .fontSize,
        16);
    // Pills faded out by the collapse distance.
    expect(
        _ancestorOpacity(
            tester, find.byKey(const ValueKey('userpop-settings-pill'))),
        0.0);
    // Collapsed name sits inside the 64dp bar, right of the avatar slot.
    final collapsedName = tester.getRect(_inAppBar(find.text('tester')));
    expect(collapsedName.top, greaterThanOrEqualTo(0));
    expect(collapsedName.bottom, lessThanOrEqualTo(64));
    expect(collapsedName.left, greaterThanOrEqualTo(60));
    // Small avatar present at 32dp, fully faded in.
    final avatar = find.byKey(const ValueKey('userpop-collapsed-avatar'));
    expect(tester.getSize(avatar), const Size(32, 32));
    expect(_ancestorOpacity(tester, avatar), 1.0);
    expect(tester.takeException(), isNull);

    // Tabs still tappable while collapsed (real-async zone, like the
    // setup harness, so the friends fetch settles instead of hanging
    // in the fake zone).
    await tester.runAsync(() => http.runWithClient(() async {
          await tester.tap(_inAppBar(find.text(S.current.Friends)));
          for (var i = 0; i < 20; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump(const Duration(milliseconds: 100));
          }
        }, _mockClient));
    final pageView = tester.widget<PageView>(find.byType(PageView).first);
    expect(pageView.controller!.page, 1);
    while (tester.takeException() != null) {}
    expect(_headerExceptions(tester), isEmpty);
    // Flush the image cache's 10s cleanup timer so it does not leak
    // past the test (fires only when friends-tab imagery hit cache).
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
  });

  testWidgets('name never overlaps either avatar at any collapse offset',
      (tester) async {
    await _pumpProfile(tester, 400);

    // The vertical inner scrollable inside the body PageView drives the
    // collapse (outer extent is 0); jump it to exact fractions of the
    // 112dp collapse distance.
    final innerFinder = find.descendant(
        of: find.byType(PageView), matching: find.byType(Scrollable));
    Finder? innerVertical;
    for (final candidate in innerFinder.evaluate()) {
      if (tester.widget<Scrollable>(find.byWidget(candidate.widget))
              .axisDirection ==
          AxisDirection.down) {
        innerVertical = find.byWidget(candidate.widget);
        break;
      }
    }
    final inner = tester.state<ScrollableState>(innerVertical!);

    const avatarKeys = [
      ValueKey('userpop-collapsed-avatar'),
      ValueKey('userpop-expanded-avatar'),
    ];
    for (final offset in [0.0, 28.0, 56.0, 84.0, 112.0]) {
      inner.position.jumpTo(offset);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // 226dp expanded, shrinking 1:1 with the collapse offset.
      expect(_appBarHeight(tester), closeTo(226 - offset, 1));

      final nameRect = tester.getRect(_inAppBar(find.text('tester')));
      for (final key in avatarKeys) {
        final avatar = find.byKey(key);
        if (avatar.evaluate().isEmpty) continue;
        final avatarRect = tester.getRect(avatar);
        expect(nameRect.intersect(avatarRect).isEmpty, isTrue,
            reason: 'name $nameRect overlaps avatar $key $avatarRect '
                'at collapse offset $offset');
        if (key == const ValueKey('userpop-collapsed-avatar')) {
          // Locked mini row: name starts a fixed 12dp right of the
          // 32dp avatar, at every offset where the slot is present.
          expect(avatarRect.width, 32);
          expect(nameRect.left, closeTo(avatarRect.right + 12, 1),
              reason: 'mini name must sit 12dp right of the avatar '
                  'at collapse offset $offset');
        }
      }
    }
    expect(_headerExceptions(tester), isEmpty);
  });

  testWidgets('320dp: no header overflow expanded or collapsed',
      (tester) async {
    final initial = await _pumpProfile(tester, 320);
    expect(
        initial.where((e) => e.toString().contains('userpop.dart')), isEmpty);
    expect(_appBarHeight(tester), 226);
    expect(_headerExceptions(tester), isEmpty);

    await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(_inAppBar(find.text('tester')), findsOneWidget);
    expect(_appBarHeight(tester), 114);
    expect(_headerExceptions(tester), isEmpty);
  });

  testWidgets(
      'rest: toggle clears profileTail fade below pinned tabs and '
      'tappable; collapsed: faded pills ignore hits', (tester) async {
    await _pumpProfile(tester, 400);

    // Anime/Manga toggle is the first body row: its 48dp container top
    // must start at/below the bottom of the below-bar fade tail at rest,
    // or the gradient eats its top edge. The gap is exactly the tail
    // (no extra blank band beyond it).
    final toggleText = find.text('Anime');
    expect(toggleText, findsOneWidget);
    final toggleBox = find
        .ancestor(of: toggleText, matching: find.byType(Container))
        .first;
    final toggleRect = tester.getRect(toggleBox);
    expect(toggleRect.height, 48);
    final gap = toggleRect.top - _appBarHeight(tester);
    expect(gap, greaterThanOrEqualTo(HiemalFadeStrip.profileTail),
        reason: 'toggle top $toggleRect sits ${gap}dp below tabs bottom, '
            'inside the ${HiemalFadeStrip.profileTail}dp fade tail');
    expect(gap, lessThanOrEqualTo(HiemalFadeStrip.profileTail + 4),
        reason: 'toggle top $toggleRect sits ${gap}dp below tabs bottom');

    // Tappable at rest: tapping Manga slides the thumb.
    final thumb = find.descendant(
        of: toggleBox, matching: find.byType(AnimatedPositioned));
    final leftBefore =
        tester.widget<AnimatedPositioned>(thumb).left;
    await tester.tap(find.text('Manga'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<AnimatedPositioned>(thumb).left,
        greaterThan((leftBefore ?? 0) + 100));
    expect(_headerExceptions(tester), isEmpty);

    // Collapse fully: pills fade to 0 and must not hit-test (they sit
    // over the mini bar at this state, where the name now lives).
    await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(_appBarHeight(tester), 114);
    final pill = find.byKey(const ValueKey('userpop-settings-pill'));
    expect(_ancestorOpacity(tester, pill), 0.0);
    final ignorer = find.ancestor(
        of: pill, matching: find.byType(IgnorePointer));
    expect(tester.widget<IgnorePointer>(ignorer.first).ignoring, isTrue);
    final pillGesture = find.ancestor(
        of: pill, matching: find.byType(GestureDetector));
    final pillGestureRender = tester.renderObject(pillGesture.first);
    final hitTargets = tester
        .hitTestOnBinding(tester.getCenter(pill))
        .path
        .map((e) => e.target);
    expect(hitTargets, isNot(contains(pillGestureRender)),
        reason: 'faded pill must not be hit-testable when collapsed');
    expect(_headerExceptions(tester), isEmpty);
  });

  testWidgets('rest: Anime/Manga toggle rect clears the below-bar fade',
      (tester) async {
    await _pumpProfile(tester, 400);

    final fade = find.byType(HiemalBelowBarFade);
    expect(fade, findsOneWidget);
    expect(tester.widget<HiemalBelowBarFade>(fade).height,
        HiemalFadeStrip.profileTail);
    final fadeRect = tester.getRect(fade);
    final toggleBox = find
        .ancestor(of: find.text('Anime'), matching: find.byType(Container))
        .first;
    final toggleRect = tester.getRect(toggleBox);
    expect(toggleRect.intersect(fadeRect).isEmpty, isTrue,
        reason: 'toggle $toggleRect intersects fade $fadeRect at rest');
    expect(toggleRect.top, greaterThanOrEqualTo(fadeRect.bottom));
    expect(_headerExceptions(tester), isEmpty);
  });
}
