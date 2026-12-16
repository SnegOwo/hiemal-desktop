import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/settings/settingheader.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/home/animecard.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shimmer/shimmer.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'MAL_CLIENT_ID=test\nAPP_CONFIG_URL=https://config.test',
    );
    await S.load(const Locale('en'));
    user = User.fromJson({});
  });

  testWidgets('settings blur stays out of the scrolling content',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SettingsViewport(
          child: ListView.builder(
            itemCount: 40,
            itemBuilder: (_, i) => SizedBox(height: 60, child: Text('row $i')),
          ),
        ),
      ),
    ));

    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BackdropFilter),
        matching: find.byType(Scrollable),
      ),
      findsNothing,
    );

    final before = tester.getTopLeft(find.text('row 0')).dy;
    await tester.drag(find.text('row 5'), const Offset(0, -50));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getTopLeft(find.text('row 0')).dy, lessThan(before));
  });

  testWidgets('poster skeletons stop shimmering while the list scrolls',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        body: ListView.builder(
          itemCount: 20,
          itemBuilder: (context, _) => SizedBox(
            height: 100,
            width: 80,
            child: posterSkeleton(context, height: 100, width: 80),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(find.byType(Shimmer), findsWidgets);

    await tester.fling(find.byType(ListView), const Offset(0, -200), 1000);
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position
          .isScrollingNotifier
          .value,
      isTrue,
    );
    expect(find.byType(Shimmer), findsNothing);

    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(Shimmer), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a row cover fades in the image paint, not an Opacity layer',
      (tester) async {
    final previous = FlutterError.onError;
    FlutterError.onError = (_) {};
    try {
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          localizationsDelegates: const [S.delegate],
          supportedLocales: S.delegate.supportedLocales,
          home: Scaffold(
            body: ContentAllWidget(
              dynContent: BaseNode(
                content: AnimeDetailed(
                  id: 1,
                  title: 'Naruto',
                  mainPicture: Picture(large: 'https://x.test/large.jpg'),
                ),
              ),
              myListStatus: null,
              index: 0,
            ),
          ),
        ));
        await tester.pump(const Duration(milliseconds: 100));

        expect(
          find.descendant(
            of: find.byType(ContentAllWidget),
            matching: find.byType(Opacity),
          ),
          findsNothing,
        );
        final covers = tester
            .widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage))
            .where((image) => image.color != null)
            .toList();
        expect(covers, hasLength(1));
        expect(covers.single.color, const Color(0x1AFFFFFF));
        expect(covers.single.colorBlendMode, BlendMode.modulate);
        expect(covers.single.memCacheWidth, isNotNull);
      }, () => MockClient((_) async => http.Response('{}', 404)));
    } finally {
      FlutterError.onError = previous;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      tester.takeException();
    }
  });
}
