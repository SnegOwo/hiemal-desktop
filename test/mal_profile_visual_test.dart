import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/insight_service.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/pages/side_bar.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/pages/userpop.dart';
import 'package:hiemal/screens/user_profile.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/bottomnavbar.dart';
import 'package:hiemal/widgets/user/stats_screen.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _pic = 'https://example.test/avatar.jpg';

Finder _picFinder(String url) =>
    find.byWidgetPredicate((w) => w is CachedNetworkImage && w.imageUrl == url);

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
    // CachedNetworkImage's cache manager needs a documents/cache dir.
    final tmp = await Directory.systemTemp.createTemp('mal_profile_visual_');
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

  testWidgets('authed bottom nav renders the MAL picture URL', (tester) async {
    user = User.fromJson({'auth_status': AuthStatus.AUTHENTICATED.index});
    _swallowImageErrors();
    await tester.runAsync(() => http.runWithClient(() async {
          await tester.pumpWidget(MaterialApp(
            home: Scaffold(bottomNavigationBar: BottomNavBar()),
          ));
          for (var i = 0; i < 10; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 30));
            await tester.pump(const Duration(milliseconds: 30));
          }
        },
            () => MockClient((request) async {
                  if (request.url.path == '/v2/users/@me') {
                    return http.Response(
                      jsonEncode({'id': 7, 'name': 'tester', 'picture': _pic}),
                      200,
                      headers: {'content-type': 'application/json'},
                    );
                  }
                  return http.Response('{}', 404);
                })));
    tester.takeException();

    expect(_picFinder(_pic), findsOneWidget);
  });

  testWidgets('stats identity card is the single profile avatar',
      (tester) async {
    _swallowImageErrors();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ProfileIdentity(UserProf(name: 'tester', picture: _pic)),
      ),
    ));
    await tester.pump();
    tester.takeException();

    expect(_picFinder(_pic), findsOneWidget);
    expect(find.byType(CachedNetworkImage), findsOneWidget);
  });

  test('userpop header: picture banner, no second avatar', () {
    final src = File('lib/pages/userpop.dart').readAsStringSync();
    expect(src, isNot(contains('_userDisplayPicture')));
    expect(src, isNot(contains('CircleAvatar')));
    expect(src, contains('bannerUrl'));
    expect(src, isNot(contains('MalProfileHeader')));
  });

  testWidgets('self profile: banner header + single avatar + stats hero',
      (tester) async {
    // Authenticated so the Set Background pill renders (auth-gated).
    user = User.fromJson({'auth_status': AuthStatus.AUTHENTICATED.index});
    _swallowImageErrors();
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => http.runWithClient(() async {
          // Fake UserProf seam: the singleton may still hold an earlier
          // test's @me future, so inject this one explicitly.
          UserProfService.i.userProf = Future.value(UserProf(
            id: 7,
            name: 'tester',
            picture: _pic,
            joinedAt: '2020-01-02T06:33:38+00:00',
            location: 'Oslo',
            gender: 'male',
            birthday: DateTime(2000, 3, 4),
            animeStatistics: UserAnimeStatistics(
                numItems: 12,
                numEpisodes: 345,
                numDaysWatched: 1.5,
                meanScore: 8.0),
          ));
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(brightness: Brightness.dark),
            localizationsDelegates: const [S.delegate],
            supportedLocales: S.delegate.supportedLocales,
            home: const UserPopSlideOpenPage(isSelf: true, isFullScreen: true),
          ));
          for (var i = 0; i < 30; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump(const Duration(milliseconds: 50));
          }
        },
            () => MockClient((request) async {
                  if (request.url.path == '/v2/users/@me') {
                    return http.Response(
                      jsonEncode({
                        'id': 7,
                        'name': 'tester',
                        'picture': _pic,
                        'joined_at': '2020-01-02T06:33:38+00:00',
                        'location': 'Oslo',
                        'gender': 'male',
                        'birthday': '2000-03-04',
                        'anime_statistics': {
                          'num_items': 12,
                          'num_episodes': 345,
                          'num_days_watched': 1.5,
                          'mean_score': 8.0,
                        },
                      }),
                      200,
                      headers: {'content-type': 'application/json'},
                    );
                  }
                  // Everything else (external stats, bg download) fails offline-style;
                  // image loads fail via the test HttpClient and are swallowed above.
                  throw Exception('offline');
                })));
    tester.takeException();

    // Header: MAL picture banner + the single expanded header avatar
    // (Container decoration, not Circle/MalCircleAvatar) + name/meta.
    // The stats tab contributes no identity (see dispatch test below);
    // that page isn't built in this harness.
    expect(find.byKey(const ValueKey('userpop-expanded-avatar')),
        findsOneWidget);
    expect(find.byType(CircleAvatar), findsNothing);
    expect(find.byType(MalCircleAvatar), findsNothing);
    // Banner backdrop + expanded header avatar (both CachedNetworkImage).
    expect(_picFinder(_pic), findsWidgets);
    expect(find.text('tester'), findsWidgets); // animated header text
    expect(find.textContaining('USR 7'), findsWidgets);
    // Top pills: 36dp visual height, 16px icon, 13sp text.
    for (final key in ['userpop-settings-pill', 'userpop-setbg-pill']) {
      final pill = find.byKey(ValueKey(key));
      expect(pill, findsOneWidget, reason: key);
      expect(tester.getSize(pill).height, 36, reason: key);
      expect(
          tester
              .widget<Icon>(
                  find.descendant(of: pill, matching: find.byType(Icon)))
              .size,
          16,
          reason: key);
      expect(
          tester
              .widget<Text>(
                  find.descendant(of: pill, matching: find.byType(Text)))
              .style!
              .fontSize,
          13,
          reason: key);
    }
    expect(find.text(S.current.Profile), findsOneWidget); // stats tab
    expect(find.text(S.current.Friends), findsOneWidget);
    expect(find.text(S.current.Clubs), findsOneWidget);
    expect(find.text(S.current.About, skipOffstage: false), findsWidgets);
  });

  // The stats tab keeps its hero/chips (345 episodes) but drops the identity
  // card when the header already shows it — pumped directly because the
  // nested scroll/PageView stack in userpop does not build sliver content
  // in tests (its initState fetches still fire there, see above).
  testWidgets('stats hero renders without identity card when header shown',
      (tester) async {
    user = User.fromJson({});
    _swallowImageErrors();
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => http.runWithClient(() async {
          UserProfService.i.userProf = Future.value(UserProf(
            id: 7,
            name: 'tester',
            picture: _pic,
            joinedAt: '2020-01-02T06:33:38+00:00',
            location: 'Oslo',
            animeStatistics: UserAnimeStatistics(
                numItems: 12,
                numEpisodes: 345,
                numDaysWatched: 1.5,
                meanScore: 8.0),
            // Offline mock below: no Jikan external profile can arrive, so
            // the manga hero must come from mangaStatistics (regression:
            // it used to read only the external profile and show 0/?).
            mangaStatistics: UserMangaStatistics(
                numItems: 51,
                numChapters: 1234,
                numVolumes: 56,
                numDaysRead: 42.5,
                meanScore: 8.5),
          ));
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(brightness: Brightness.dark),
            localizationsDelegates: const [S.delegate],
            supportedLocales: S.delegate.supportedLocales,
            home: const Scaffold(
              body: UserStatsScreen(
                  username: 'tester', isSelf: true, showIdentity: false),
            ),
          ));
          for (var i = 0; i < 20; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump(const Duration(milliseconds: 50));
          }
        }, () => MockClient((_) async => throw Exception('offline'))));
    tester.takeException();

    expect(find.byType(ProfileIdentity), findsNothing);
    expect(find.byType(MalCircleAvatar), findsNothing);
    expect(find.text('tester', skipOffstage: false), findsNothing);
    expect(find.textContaining('USR 7', skipOffstage: false), findsNothing);
    expect(find.text('345', skipOffstage: false), findsWidgets);
    expect(find.textContaining('Episodes', skipOffstage: false), findsWidgets);
    expect(find.textContaining('Oslo', skipOffstage: false), findsWidgets);

    // Toggle to Manga: hero refreshes from mangaStatistics, no 0/? stale.
    await tester.tap(find.text('Manga'));
    await tester.pump();
    // Count-up starts from a post-frame visible check, so in fake time
    // its ticker needs a second advancing pump to reach the end.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400)); // count-up done
    tester.takeException();
    expect(find.text('1,234', skipOffstage: false), findsOneWidget);
    expect(find.text('Chps - 56 Vols', skipOffstage: false), findsOneWidget);
    expect(find.textContaining('51 entries', skipOffstage: false),
        findsWidgets);
    expect(find.textContaining('8.50 Mean Score', skipOffstage: false),
        findsWidgets);
    expect(find.textContaining('42.50 Days', skipOffstage: false),
        findsWidgets);
    expect(find.textContaining('? entries', skipOffstage: false), findsNothing);
    expect(find.textContaining('? Chps', skipOffstage: false), findsNothing);
  });

  // The exact dispatch userpop uses (identityInHeader: true): stats tab
  // shows no avatar/name/USR — the banner header is the single identity.
  testWidgets('userpop dispatch (identityInHeader) drops stats identity',
      (tester) async {
    user = User.fromJson({});
    _swallowImageErrors();
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => http.runWithClient(() async {
          UserProfService.i.userProf = Future.value(UserProf(
            id: 7,
            name: 'tester',
            picture: _pic,
            joinedAt: '2020-01-02T06:33:38+00:00',
            animeStatistics: UserAnimeStatistics(numItems: 12),
          ));
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(brightness: Brightness.dark),
            localizationsDelegates: const [S.delegate],
            supportedLocales: S.delegate.supportedLocales,
            home: Scaffold(
              body: profileHeaders.first.widget('tester', true, null, true),
            ),
          ));
          for (var i = 0; i < 20; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump(const Duration(milliseconds: 50));
          }
        }, () => MockClient((_) async => throw Exception('offline'))));
    tester.takeException();

    expect(find.byType(ProfileIdentity), findsNothing);
    expect(find.byType(MalCircleAvatar), findsNothing);
    expect(find.text('tester', skipOffstage: false), findsNothing);
    expect(find.textContaining('USR 7', skipOffstage: false), findsNothing);
  });

  test('UserProf parses MAL manga_statistics (num_days aliases)', () {
    final prof = UserProf.fromJson({
      'manga_statistics': {
        'num_items': 51,
        'num_chapters': 1234,
        'num_volumes': 56,
        'num_days_read': 42.5,
        'mean_score': 8.5,
      },
    });
    expect(prof.mangaStatistics?.numChapters, 1234);
    expect(prof.mangaStatistics?.numVolumes, 56);
    expect(prof.mangaStatistics?.numDaysRead, 42.5);
    expect(prof.mangaStatistics?.meanScore, 8.5);
    final alias = UserProf.fromJson({
      'manga_statistics': {'num_days': 3.0},
    });
    expect(alias.mangaStatistics?.numDaysRead, 3.0);
  });

  testWidgets('anime/manga toggle thumb slides on tap', (tester) async {
    user = User.fromJson({});
    _swallowImageErrors();
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => http.runWithClient(() async {
          UserProfService.i.userProf = Future.value(UserProf(
            id: 7,
            name: 'tester',
            picture: _pic,
            animeStatistics: UserAnimeStatistics(numItems: 12),
          ));
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(brightness: Brightness.dark),
            localizationsDelegates: const [S.delegate],
            supportedLocales: S.delegate.supportedLocales,
            home: const Scaffold(
              body: UserStatsScreen(
                  username: 'tester', isSelf: true, showIdentity: false),
            ),
          ));
          for (var i = 0; i < 20; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump(const Duration(milliseconds: 50));
          }
        }, () => MockClient((_) async => throw Exception('offline'))));
    tester.takeException();

    final thumb = () =>
        tester.widget<AnimatedPositioned>(find.byType(AnimatedPositioned));
    expect(thumb().left, 4);
    await tester.tap(find.text('Manga'));
    await tester.pump();
    expect(thumb().left, greaterThan(100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('mal profile header fits 320dp with a long name', (tester) async {
    _swallowImageErrors();
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        body: SizedBox(
          width: 320,
          child: MalProfileHeader(
            profile: UserProf(
              id: 7,
              name: 'a_very_long_username_indeed',
              picture: _pic,
              joinedAt: '2020-01-02T06:33:38+00:00',
            ),
          ),
        ),
      ),
    ));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(MalCircleAvatar), findsOneWidget);
    expect(find.textContaining('Jan 2, 2020'), findsOneWidget);
  });

  testWidgets('banner ticket: stub + ghost, single name expanded/collapsed',
      (tester) async {
    _swallowImageErrors();
    Widget header(double scroll) => MaterialApp(
          theme: ThemeData(brightness: Brightness.dark),
          home: Scaffold(
            body: SizedBox(
              width: 400,
              child: MalProfileHeader(
                profile: UserProf(name: 'tester', picture: _pic),
                scrollOffset: scroll,
              ),
            ),
          ),
        );
    await tester.pumpWidget(header(0));
    await tester.pump();
    expect(find.text('tester'), findsOneWidget);
    expect(find.text('HIEMAL · MAL'), findsOneWidget);
    expect(find.text('myanimelist profile'), findsOneWidget);
    expect(find.text('t'), findsOneWidget); // ghost initial behind the stub
    expect(
        tester.widget<MalCircleAvatar>(find.byType(MalCircleAvatar)).size, 84);

    await tester.pumpWidget(header(168));
    await tester.pump();
    expect(find.text('tester'), findsOneWidget);
    expect(
        tester.widget<MalCircleAvatar>(find.byType(MalCircleAvatar)).size, 32);
    expect(tester.takeException(), isNull);
  });

  testWidgets('donut legend rows fit 320dp, dominant stepped down',
      (tester) async {
    final distribution = <String, Map<String, ScoreItem>>{
      'watching': {
        'TV': ScoreItem(50, 0, 0),
        'OVA': ScoreItem(40, 0, 0),
      },
      'completed': {
        'MOVIE': ScoreItem(30, 0, 0),
        'ONA': ScoreItem(20, 0, 0),
      },
      'dropped': {
        'LIGHT_NOVEL_WITH_A_VERY_LONG_NAME': ScoreItem(10, 0, 0),
        'SPECIAL_EPISODES': ScoreItem(5, 0, 0),
      },
    };
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        body: SizedBox(
          width: 320,
          child: FormatSummary(distribution),
        ),
      ),
    ));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('OVA'), findsOneWidget);
    expect(find.text('50 · 32%'), findsOneWidget);
    // Dominant segment steps down from glacier on dark.
    final chart = tester.widget<PieChart>(find.byType(PieChart));
    expect(chart.data.sections.first.color, HiemalPalette.dark.flurry);
    expect(chart.data.sections.first.color, isNot(HiemalPalette.dark.glacier));
  });

  BaseNode _node(int id, String type, int score) => BaseNode(
        content: AnimeDetailed(id: id, mediaType: type),
        myListStatus: MyAnimeListStatus(status: 'watching', score: score),
      );

  test('format counts include unscored entries and sum to the full list', () {
    final insights = UserInsights([
      for (var i = 1; i <= 8; i++) _node(i, 'tv', 8),
      _node(9, 'tv', 0), // unscored: previously dropped from every count
      _node(10, 'tv', 0),
      _node(11, 'movie', 7),
      _node(12, 'ona', 0),
      _node(1, 'tv', 9), // duplicate id: skipped, must not truncate the rest
    ], 'anime');

    expect(insights.entryCount, 12);
    final totals = <String, int>{};
    for (final status
        in insights.distributionMap[Distribution.mediaType]!.values) {
      for (final e in status.entries) {
        totals[e.key] = (totals[e.key] ?? 0) + e.value.count;
      }
    }
    expect(totals, {'tv': 10, 'movie': 1, 'ona': 1});
    expect(totals.values.fold<int>(0, (a, b) => a + b), insights.entryCount);
  });

  testWidgets('donut percent is a share of all entries (83% TV)',
      (tester) async {
    final insights = UserInsights([
      for (var i = 1; i <= 8; i++) _node(i, 'tv', 8),
      _node(9, 'tv', 0),
      _node(10, 'tv', 0),
      _node(11, 'movie', 7),
      _node(12, 'ona', 0),
    ], 'anime');
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: Scaffold(
        body: FormatSummary(
          insights.distributionMap[Distribution.mediaType]!,
          totalEntries: insights.entryCount,
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800)); // sweep/count-up done

    expect(tester.takeException(), isNull);
    expect(find.text('83%'), findsOneWidget); // 10 of 12 entries, in the hole
    expect(find.text('TV'), findsWidgets); // center label + legend row
    expect(find.text('10 · 83%'), findsOneWidget); // legend count + %
  });

  // Tenrai/Jikan-shaped friend payload served for /users/friendname/full.
  http.Response _friendResponse() => http.Response(
        jsonEncode({
          'data': {
            'mal_id': 99,
            'username': 'friendname',
            'images': {
              'jpg': {'image_url': _pic}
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
              }
            },
          }
        }),
        200,
        headers: {'content-type': 'application/json'},
      );

  MockClient _friendClient() => MockClient((request) async {
        if (request.url.path.contains('/users/friendname/full')) {
          return _friendResponse();
        }
        return http.Response('{}', 404);
      });

  test('friend profile maps external statistics into UserProf', () async {
    final prof = await http.runWithClient(
        () => MalUser.adaptFromExternal('friendname'), _friendClient);

    expect(prof?.name, 'friendname');
    expect(prof?.id, 99);
    expect(prof?.picture, _pic);
    expect(prof?.animeStatistics?.numItemsWatching, 12);
    expect(prof?.animeStatistics?.numItemsCompleted, 100);
    expect(prof?.animeStatistics?.numItems, 327);
    expect(prof?.animeStatistics?.meanScore, 7.5);
    // Friend chips read these when the separate external fetch is absent.
    expect(userStatusData('anime', null, prof, false), [12, 100, 3, 4, 9]);
  });

  testWidgets('friend profile header renders avatar without error',
      (tester) async {
    user = User.fromJson({});
    _swallowImageErrors();
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => http.runWithClient(() async {
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(brightness: Brightness.dark),
            localizationsDelegates: const [S.delegate],
            supportedLocales: S.delegate.supportedLocales,
            home: const UserPopSlideOpenPage(
                isSelf: false, username: 'friendname', isFullScreen: true),
          ));
          for (var i = 0; i < 30; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump(const Duration(milliseconds: 50));
          }
        }, _friendClient));
    tester.takeException();

    // Friend header: same picture banner, no header avatar (stats card
    // keeps the single avatar, covered by the stats tests above).
    expect(find.byType(CircleAvatar), findsNothing);
    expect(_picFinder(_pic), findsWidgets);
    expect(find.byType(FutureError), findsNothing);
  });
}
