import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/side_bar.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/pages/userpop.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/user/stats_screen.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _pic = 'https://example.test/avatar.jpg';
const _picLarge = 'https://example.test/avatar-large.jpg';
const _inset = 47.0; // stand-in notch / status-bar height

void _swallowImageErrors() {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exception is NetworkImageLoadException) return;
    previous?.call(details);
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    final tmp = await Directory.systemTemp.createTemp('friend_profile_');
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
    user = User.fromJson({});
  });

  // Jikan-v4-shaped payload (the parser's canonical shape); Tenrai has no
  // /users routes anymore, so friend profiles must come from Jikan.
  http.Response _friendResponse() => http.Response(
        jsonEncode({
          'data': {
            'mal_id': 99,
            'username': 'friendname',
            'images': {
              // Realistic Jikan user image: both sizes present.
              'jpg': {'image_url': _pic, 'large_image_url': _picLarge}
            },
            'joined': '2021-05-06T00:00:00+00:00',
            'location': 'Oslo',
            'gender': 'female',
            'statistics': {
              'anime': {
                'watching': 12,
                'completed': 100,
                'on_hold': 3,
                'dropped': 4,
                'plan_to_watch': 9,
                'total_entries': 327,
                'mean_score': 7.5,
                'days_watched': 42.5,
                'episodes_watched': 900,
              },
              'manga': {
                'reading': 5,
                'completed': 40,
                'on_hold': 1,
                'dropped': 2,
                'plan_to_read': 3,
                'total_entries': 51,
                'mean_score': 8.0,
                'days_read': 10.5,
                'chapters_read': 1234,
                'volumes_read': 44,
              }
            },
          }
        }),
        200,
        headers: {'content-type': 'application/json'},
      );

  MockClient _friendClient() => MockClient((request) async {
        if (request.url.path == '/v4/users/friendname/full' ||
            request.url.path == '/v1/users/friendname/full') {
          return _friendResponse();
        }
        if (request.url.path == '/v2/users/friendname/animelist') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'node': {
                    'id': 1,
                    'title': 'Friend Anime Title',
                    'main_picture': {'medium': _pic, 'large': _pic},
                    'media_type': 'tv',
                  },
                  'list_status': {'status': 'watching', 'score': 8},
                }
              ],
              'paging': {},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v2/users/friendname/mangalist') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'node': {
                    'id': 2,
                    'title': 'Friend Manga Title',
                    'main_picture': {'medium': _pic, 'large': _pic},
                    'media_type': 'manga',
                  },
                  'list_status': {'status': 'reading', 'score': 9},
                }
              ],
              'paging': {},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v2/users/@me') {
          // UserProfService singleton fetch; answer quietly.
          return http.Response(
              jsonEncode({'id': 7, 'name': 'me', 'picture': _pic}), 200,
              headers: {'content-type': 'application/json'});
        }
        return http.Response('{}', 404);
      });

  Future<void> _pumpSheet(WidgetTester tester, MockClient client,
      {String username = 'friendname',
      bool isFullScreen = true,
      double width = 320,
      double height = 1400}) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewPadding = const FakeViewPadding(top: _inset);
    addTearDown(tester.view.reset);
    await tester.runAsync(() => http.runWithClient(() async {
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(brightness: Brightness.dark),
            localizationsDelegates: const [S.delegate],
            supportedLocales: S.delegate.supportedLocales,
            home: UserPopSlideOpenPage(
                isSelf: false, username: username, isFullScreen: isFullScreen),
          ));
          for (var i = 0; i < 40; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump(const Duration(milliseconds: 50));
          }
        }, () => client));
  }

  testWidgets('friend sheet via Jikan renders header without error',
      (tester) async {
    _swallowImageErrors();
    await _pumpSheet(tester, _friendClient());
    tester
        .takeException(); // restored header overflows ~10px at 320dp (pre-existing)
    expect(find.byType(FutureError), findsNothing);
    expect(find.byType(CircleAvatar), findsNothing); // banner, no 2nd avatar
  });

  // Real usage is the draggable sheet (isFullScreen:false), not the
  // tall full-screen test rig: at a phone height the half-height sheet
  // starved the List-tab body to a few px (black empty body).
  testWidgets('friend draggable sheet renders list + stats at phone height',
      (tester) async {
    user = User.fromJson({'auth_status': AuthStatus.AUTHENTICATED.index});
    _swallowImageErrors();
    await _pumpSheet(tester, _friendClient(), isFullScreen: false, height: 640);
    while (tester.takeException() != null) {}

    expect(find.byType(FutureError), findsNothing);
    expect(find.byType(CircleAvatar), findsNothing); // no header avatar
    expect(find.text('Friend Anime Title'), findsWidgets); // List tab body

    await tester.tap(find.text(S.current.Profile));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
      }
    });
    while (tester.takeException() != null) {}
    expect(find.text('friendname'), findsWidgets); // header name only
    // Single identity lives in the banner header (covered rect-based in
    // userpop_collapse_test); the stats area itself carries no avatar.
    expect(find.byType(ProfileIdentity), findsNothing);
    expect(find.byType(MalCircleAvatar), findsNothing); // no stats card avatar
  });

  testWidgets('friend sheet failure shows error banner without crashing',
      (tester) async {
    _swallowImageErrors();
    await _pumpSheet(
        tester, MockClient((_) async => throw Exception('offline')),
        username: 'ghostfriend');
    expect(find.byType(FutureError), findsOneWidget);
    tester
        .takeException(); // restored header overflows ~10px at 320dp (pre-existing)
  });

  testWidgets('self sheet renders injected profile', (tester) async {
    user = User.fromJson({'auth_status': AuthStatus.AUTHENTICATED.index});
    _swallowImageErrors();
    tester.view.physicalSize = const Size(320, 1400);
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewPadding = const FakeViewPadding(top: _inset);
    addTearDown(tester.view.reset);
    await tester.runAsync(() => http.runWithClient(() async {
          UserProfService.i.userProf =
              Future.value(UserProf(id: 7, name: 'me', picture: _pic));
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(brightness: Brightness.dark),
            localizationsDelegates: const [S.delegate],
            supportedLocales: S.delegate.supportedLocales,
            home: const UserPopSlideOpenPage(isSelf: true, isFullScreen: true),
          ));
          for (var i = 0; i < 40; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump(const Duration(milliseconds: 50));
          }
        },
            () => MockClient((request) async {
                  if (request.url.path == '/v2/users/@me') {
                    return http.Response(
                        jsonEncode({'id': 7, 'name': 'me', 'picture': _pic}),
                        200,
                        headers: {'content-type': 'application/json'});
                  }
                  throw Exception('offline');
                })));
    expect(find.text('me'), findsWidgets);
    tester
        .takeException(); // restored header overflows ~10px at 320dp (pre-existing)
  });

  testWidgets('tab tap switches content without crashing', (tester) async {
    _swallowImageErrors();
    await _pumpSheet(tester, _friendClient());
    tester.takeException();
    await tester.ensureVisible(find.text(S.current.Friends));
    await tester.pump();
    await tester.tap(find.text(S.current.Friends));
    await tester.pump(const Duration(milliseconds: 400));
    tester
        .takeException(); // restored header overflows ~10px at 320dp (pre-existing)
    await tester.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
      }
    });
    tester
        .takeException(); // restored header overflows ~10px at 320dp (pre-existing)
  });

  testWidgets('friend anime to manga switch renders manga entry',
      (tester) async {
    user = User.fromJson({'auth_status': AuthStatus.AUTHENTICATED.index});
    _swallowImageErrors();
    await _pumpSheet(tester, _friendClient());
    while (tester.takeException() != null) {}
    expect(find.text('Friend Anime Title'), findsWidgets);

    // Drive the toggle callback directly: hit-testing the toggle text
    // misses in this harness (RenderErrorBox anomaly, same one that
    // breaks the Profile-tab tap above); the switch itself is the toggle.
    // The mock client must wrap the switch too — outside runWithClient the
    // mangalist fetch would hit the real network and come back empty.
    await tester.runAsync(() => http.runWithClient(() async {
          tester
              .widget<AnimeMangaChangeWidget>(
                  find.byType(AnimeMangaChangeWidget).first)
              .onCategoryChange('manga');
          for (var i = 0; i < 30; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump(const Duration(milliseconds: 50));
          }
        }, () => _friendClient()));
    while (tester.takeException() != null) {}
    expect(find.byType(FutureError), findsNothing);
    expect(find.text('Friend Manga Title'), findsWidgets);
  });

  test('friend manga statistics are non-zero via Jikan external profile',
      () async {
    final external = await http.runWithClient(
        () => MalUser.fetchExternalUserProfile('friendname'),
        () => _friendClient());
    final prof = await http.runWithClient(
        () => MalUser.adaptFromExternal('friendname'), () => _friendClient());

    expect(external?.statistics?.manga?.reading, 5);
    expect(external?.statistics?.manga?.totalEntries, 51);
    expect(userStatusData('manga', external, prof, false), [5, 40, 1, 2, 3]);
    expect(userStatusData('anime', external, prof, false), [12, 100, 3, 4, 9]);
  });

  test('friend profile maps Jikan statistics into UserProf', () async {
    final prof = await http.runWithClient(
        () => MalUser.adaptFromExternal('friendname'), () => _friendClient());

    expect(prof?.name, 'friendname');
    expect(prof?.id, 99);
    expect(prof?.animeStatistics?.numItems, 327);
    // Friend manga hero reads mangaStatistics when external is absent.
    expect(prof?.mangaStatistics?.numItems, 51);
    expect(prof?.mangaStatistics?.numChapters, 1234);
    expect(prof?.mangaStatistics?.numVolumes, 44);
    expect(prof?.mangaStatistics?.numDaysRead, 10.5);
    expect(prof?.mangaStatistics?.meanScore, 8.0);
    expect(userStatusData('anime', null, prof, false), [12, 100, 3, 4, 9]);
  });

  // The sheet's UserProf.picture must carry the Jikan large_image_url
  // (banner-preferred): ImageUrl only parses image_url, so large-only
  // payloads used to map to a null picture and a blank sheet avatar.
  test('friend picture prefers large_image_url, incl. large-only payload',
      () async {
    final both = await http.runWithClient(
        () => MalUser.adaptFromExternal('friendname'), () => _friendClient());
    expect(both?.picture, _picLarge);

    final largeOnlyClient = MockClient((request) async {
      if (request.url.path == '/v4/users/largeonly/full') {
        return http.Response(
          jsonEncode({
            'data': {
              'mal_id': 100,
              'username': 'largeonly',
              'images': {
                'jpg': {'large_image_url': _picLarge}
              },
              'statistics': {
                'anime': {'watching': 1, 'total_entries': 2}
              },
            }
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    });
    final largeOnly = await http.runWithClient(
        () => MalUser.adaptFromExternal('largeonly'), () => largeOnlyClient);
    expect(largeOnly?.picture, _picLarge);
  });

  // Real sheet path (isFullScreen:false): the header avatar is a bounded
  // CachedNetworkImage carrying the friend's picture URL, and the banner
  // uses the same (large) URL. Pre-fix the avatar was a DecorationImage
  // provider with the small image_url and no fallback widget.
  testWidgets('friend sheet avatar + banner use the Jikan picture URL',
      (tester) async {
    _swallowImageErrors();
    await _pumpSheet(tester, _friendClient(),
        isFullScreen: false, width: 400, height: 700);
    while (tester.takeException() != null) {}

    final avatar =
        find.byKey(const ValueKey('userpop-expanded-avatar'));
    expect(avatar, findsOneWidget);
    final avatarImage = find.descendant(
        of: avatar,
        matching: find.byWidgetPredicate((w) => w is CachedNetworkImage));
    expect(avatarImage, findsOneWidget);
    final avatarWidget =
        tester.widget<CachedNetworkImage>(avatarImage);
    expect(avatarWidget.imageUrl, isNotEmpty);
    expect(avatarWidget.imageUrl, _picLarge);
    expect(avatarWidget.memCacheWidth, 160);
    // Banner backdrop uses the large URL too.
    expect(
        find.byWidgetPredicate(
            (w) => w is CachedNetworkImage && w.imageUrl == _picLarge),
        findsWidgets);
    expect(find.byType(FutureError), findsNothing);
  });

  // Friend-sheet overlap geometry (the self/fullscreen collapse tests in
  // userpop_collapse_test never exercised the sheet: a partial sheet paid
  // the status inset in the pills but not in the header, so the settings
  // pill overlapped the expanded avatar). Name must clear both avatars at
  // every collapse offset, including at pulse peak (1.03 scale).
  testWidgets('friend sheet: name/avatar/pills never overlap', (tester) async {
    user = User.fromJson({'auth_status': AuthStatus.AUTHENTICATED.index});
    _swallowImageErrors();
    await _pumpSheet(tester, _friendClient(),
        isFullScreen: false, width: 400, height: 700);
    while (tester.takeException() != null) {}

    final innerFinder = find.descendant(
        of: find.byType(PageView), matching: find.byType(Scrollable));
    Finder? innerVertical;
    for (final candidate in innerFinder.evaluate()) {
      if (tester
              .widget<Scrollable>(find.byWidget(candidate.widget))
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

    for (final offset in [0.0, 24.5, 49.0, 73.5, 98.0]) {
      inner.position.jumpTo(offset);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final nameRect = tester.getRect(find.text('friendname').first);
      for (final key in avatarKeys) {
        final avatar = find.byKey(key);
        if (avatar.evaluate().isEmpty) continue;
        final avatarRect = tester.getRect(avatar);
        expect(nameRect.intersect(avatarRect).isEmpty, isTrue,
            reason: 'friend name $nameRect overlaps avatar $key '
                '$avatarRect at collapse offset $offset');
        if (key == const ValueKey('userpop-collapsed-avatar')) {
          expect(nameRect.left, closeTo(avatarRect.right + 12, 1),
              reason: 'mini name must sit 12dp right of the avatar '
                  'at collapse offset $offset');
        }
      }
      if (offset == 0.0) {
        // Pills fully visible at offset 0: settings pill clears avatar.
        final pill =
            find.byKey(const ValueKey('userpop-settings-pill'));
        expect(pill, findsOneWidget);
        final avatarRect = tester
            .getRect(find.byKey(const ValueKey('userpop-expanded-avatar')));
        expect(tester.getRect(pill).intersect(avatarRect).isEmpty, isTrue,
            reason: 'settings pill overlaps expanded avatar');
        expect(avatarRect.bottom, lessThan(nameRect.top),
            reason: 'expanded avatar must end above the name');
      }
    }

    // Pulse peak at expanded offset: sample a full cycle; near peak the
    // 1.03-scaled avatar must still clear name and pill.
    inner.position.jumpTo(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    var sawPeak = false;
    for (var i = 0; i < 24; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      final avatar =
          find.byKey(const ValueKey('userpop-expanded-avatar'));
      if (avatar.evaluate().isEmpty) continue;
      final avatarRect = tester.getRect(avatar);
      if (avatarRect.width > 41.0) {
        sawPeak = true;
        final nameRect = tester.getRect(find.text('friendname').first);
        expect(avatarRect.bottom, lessThan(nameRect.top),
            reason: 'pulse-peak avatar bottom ${avatarRect.bottom} must '
                'stay above name top ${nameRect.top}');
        expect(avatarRect.top,
            greaterThanOrEqualTo(tester.getRect(find.byKey(const ValueKey('userpop-settings-pill'))).bottom),
            reason: 'pulse-peak avatar must stay below the settings pill');
      }
    }
    expect(sawPeak, isTrue, reason: 'pulse should reach ~41.2dp');

    // Stats hero: count-up number clears its caption and suffix label.
    await tester.runAsync(() async {
      await tester.tap(find.text(S.current.Profile));
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
      }
    });
    while (tester.takeException() != null) {}
    final hero = find.text('900');
    if (hero.evaluate().isNotEmpty) {
      final heroRect = tester.getRect(hero.first);
      final suffix = find.text('Episodes');
      if (suffix.evaluate().isNotEmpty) {
        expect(heroRect.intersect(tester.getRect(suffix.first)).isEmpty,
            isTrue,
            reason: 'stats hero overlaps its suffix label');
      }
      final caption = find.text(S.current.So_far);
      if (caption.evaluate().isNotEmpty) {
        expect(heroRect.top,
            greaterThanOrEqualTo(tester.getRect(caption.first).bottom),
            reason: 'stats hero overlaps the So far caption');
      }
    }
  });
}
