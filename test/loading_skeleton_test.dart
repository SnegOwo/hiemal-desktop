import 'dart:async';
import 'dart:convert';

import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/homepage.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/user/hompagepref.dart';
import 'package:hiemal/user/prefvalue.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/loading/skeleton.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shimmer/shimmer.dart';

Widget _host(Widget child, {bool reduceMotion = false}) {
  return MaterialApp(
    theme: ThemeData(brightness: Brightness.dark),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets('a skeleton group shares one shimmer ticker', (tester) async {
    await tester.pumpWidget(_host(SkeletonShimmer(
      Column(
        children: List.generate(
            5, (_) => const SkeletonBox(height: 10, width: 50)),
      ),
    )));

    expect(find.byType(Shimmer), findsOneWidget,
        reason: 'one ticker for the whole group, not one per shape');
    expect(find.byType(SkeletonBox), findsNWidgets(5));

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a skeleton group is static when motion is reduced',
      (tester) async {
    await tester.pumpWidget(_host(
      SkeletonShimmer(const SkeletonBox(height: 10, width: 50)),
      reduceMotion: true,
    ));

    expect(find.byType(Shimmer), findsNothing);
    expect(find.byType(SkeletonBox), findsOneWidget);
  });

  testWidgets('skeleton crossfades to content in 180 ms', (tester) async {
    Widget host(bool loading) => _host(HiemalLoadSwap(
          loading: loading,
          skeleton: const SkeletonBox(height: 20, width: 100),
          child: const Text('content'),
        ));

    await tester.pumpWidget(host(true));
    expect(find.text('content'), findsNothing);

    await tester.pumpWidget(host(false));
    await tester.pump(const Duration(milliseconds: 90));
    expect(find.text('content'), findsOneWidget);
    expect(find.byType(SkeletonBox), findsOneWidget,
        reason: 'the skeleton is still fading out');

    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(SkeletonBox), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a home section keeps its row while refreshing', (tester) async {
    SharedPreferences.setMockInitialValues({});
    CacheManager.pref = await SharedPreferences.getInstance();
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});

    var rankingRequests = 0;
    final pending = Completer<http.Response>();
    final apiPref = HomePageApiPref.fromValues(
      contentType: HomePageType.top_anime,
      value: PrefValue(
        title: 'Top anime',
        rankingType: RankingType.ALL,
      ),
    );

    await http.runWithClient(() async {
      Widget section(String refKey) => MaterialApp(
            localizationsDelegates: const [S.delegate],
            supportedLocales: S.delegate.supportedLocales,
            home: Scaffold(
              body: ListView(children: [
                ContentHomeWidget(refKey: refKey, apiPref: apiPref),
              ]),
            ),
          );

      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)));
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      await tester.pumpWidget(section('a'));
      await settle();
      expect(find.text('Naruto'), findsOneWidget);

      // A refresh (new refKey) must not blank the row to a skeleton.
      await tester.pumpWidget(section('b'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(rankingRequests, greaterThan(1));
      expect(find.text('Naruto'), findsOneWidget,
          reason: 'the previous row stays visible until new data arrives');
      expect(find.byType(SkeletonBox), findsNothing,
          reason: 'skeleton only on a true first load');

      // A failed refresh keeps the row too.
      pending.complete(http.Response('Service Unavailable', 503));
      await settle();
      expect(find.text('Naruto'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }, () {
      return MockClient((request) async {
        if (request.url.path.contains('ranking')) {
          rankingRequests++;
          if (rankingRequests == 1) {
            return http.Response(
              jsonEncode({
                'data': [
                  {
                    'node': {'id': 1, 'title': 'Naruto'}
                  }
                ],
                'paging': <String, dynamic>{},
              }),
              200,
            );
          }
          return pending.future;
        }
        return http.Response('{}', 404);
      });
    });
    tester.takeException();
  });

  testWidgets('a detail header shows a skeleton on first load, never a void',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});

    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: ContentDetailedScreen(
          category: 'anime',
          id: 1,
          node: Node(id: 1, title: 'Naruto'),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SkeletonBox), findsWidgets,
          reason: 'the first load is a skeleton, not a black void');

      // The request never answers: it times out into the retry row.
      await tester.pump(const Duration(seconds: 35));
      expect(find.text(S.current.Error_Loading_Content), findsWidgets);

      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(seconds: 5));
      }
      tester.takeException();
    }, () {
      return MockClient((request) => Completer<http.Response>().future);
    });
  });
}
