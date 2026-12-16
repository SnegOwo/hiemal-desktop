import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/homepage.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/hompagepref.dart';
import 'package:hiemal/user/prefvalue.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/hiemal/section_header.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/widgets/home/animecard.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stand-in for a home section payload; the header only looks at `data`.
class _Section {
  _Section(this.data);
  final List<int> data;
}

void _init() {
  SharedPreferences.setMockInitialValues({});
  user = User.fromJson({});
}

HomePageApiPref _apiPref() => HomePageApiPref.fromValues(
      contentType: HomePageType.top_anime,
      value: PrefValue(title: 'Top anime', rankingType: RankingType.ALL),
    );

Future<void> _pumpHeader(WidgetTester tester, dynamic content) async {
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: const [S.delegate],
    supportedLocales: S.delegate.supportedLocales,
    home: Scaffold(body: HomePageTitleWidget(content, _apiPref())),
  ));
}

void main() {
  setUp(() => _init());

  testWidgets('home section titles use the design-system header',
      (tester) async {
    await S.load(const Locale('en'));
    await _pumpHeader(tester, _Section([1, 2]));

    expect(find.byType(HiemalSectionHeader), findsOneWidget);
    final title = tester.widget<Text>(find.descendant(
        of: find.byType(HiemalSectionHeader), matching: find.byType(Text)));
    expect(title.data, isNotEmpty);
    expect(title.style?.fontFamily, 'Poppins');
    expect(title.style?.fontSize, 21);
  });

  testWidgets('the view-all chevron only shows for a section with data',
      (tester) async {
    await S.load(const Locale('en'));
    await _pumpHeader(tester, _Section(const []));
    expect(find.byIcon(Icons.chevron_right), findsNothing);

    await _pumpHeader(tester, _Section(const [1]));
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
  });

  testWidgets('horizontal rows use screen padding and stagger their items',
      (tester) async {
    await S.load(const Locale('en'));
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: Scaffold(
        body: horizontalList(category: 'anime', items: const [], height: 200),
      ),
    ));

    final list = tester.widget<ListView>(find.byType(ListView));
    expect(list.padding, const EdgeInsets.symmetric(horizontal: 20));
    expect(find.byType(HiemalStagger), findsOneWidget);

    // Let the entrance animation and its delayed start finish.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a home poster is rounded to radius 24 with a palette badge',
      (tester) async {
    await S.load(const Locale('en'));
    tester.view.physicalSize = const Size(600, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exception is NetworkImageLoadException) return;
      previous?.call(details);
    };
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: AnimeGridCard(
            node: AnimeDetailed(
              id: 1,
              title: 'Naruto',
              mean: 8.5,
              numListUsers: 1234,
              mainPicture: Picture(
                large: 'https://x.test/large.jpg',
                medium: 'https://x.test/medium.jpg',
              ),
            ),
            width: 140,
            displaySubType: DisplaySubType.compact,
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));

    final material = tester.widget<Material>(find
        .descendant(
            of: find.byType(AnimeGridCard), matching: find.byType(Material))
        .first);
    expect(
        material.borderRadius, BorderRadius.circular(HiemalShape.radiusPoster));

    final badge = tester.widget<Text>(find.textContaining('|'));
    expect(badge.style?.color, HiemalPalette.light.glacier);
    expect(badge.style?.fontSize, 12);
    expect(badge.style?.fontWeight, FontWeight.w700);

    FlutterError.onError = previous;
    tester.takeException();
  });

  testWidgets('compact poster title sits on an 85%+ drift scrim in both themes',
      (tester) async {
    await S.load(const Locale('en'));
    tester.view.physicalSize = const Size(600, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exception is NetworkImageLoadException) return;
      previous?.call(details);
    };
    const titleText = 'Steel Ball Run: JoJo no Kimyou na Bouken';
    for (final brightness in [Brightness.dark, Brightness.light]) {
      final palette = brightness == Brightness.dark
          ? HiemalPalette.dark
          : HiemalPalette.light;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: brightness),
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: AnimeGridCard(
              node: AnimeDetailed(
                id: 1,
                title: titleText,
                mainPicture: Picture(
                  large: 'https://x.test/large.jpg',
                  medium: 'https://x.test/medium.jpg',
                ),
              ),
              width: 140,
              displaySubType: DisplaySubType.compact,
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 100));

      final title = tester.widget<Text>(find.text(titleText));
      expect(title.maxLines, 2);
      expect(title.overflow, TextOverflow.ellipsis);
      expect(title.style?.color, palette.glacier);
      expect(title.style?.shadows ?? const <Shadow>[], isEmpty);

      final paddings = tester
          .widgetList<Padding>(find.descendant(
              of: find.byType(AnimeGridCard), matching: find.byType(Padding)))
          .map((p) => p.padding)
          .toList();
      expect(paddings, contains(const EdgeInsets.fromLTRB(10, 0, 10, 12)));

      LinearGradient? gradient;
      for (final c in tester.widgetList<Container>(find.descendant(
          of: find.byType(AnimeGridCard), matching: find.byType(Container)))) {
        final d = c.decoration;
        if (d is BoxDecoration && d.gradient is LinearGradient) {
          gradient = d.gradient as LinearGradient;
        }
      }
      expect(gradient, isNotNull);
      expect(gradient!.stops, [0, 0.42, 0.5, 0.58, 0.66, 0.74, 0.82, 1]);
      expect(gradient.colors.first.a, 0);
      expect(gradient.colors.last.a, greaterThanOrEqualTo(0.95));
      for (var i = 1; i < gradient.colors.length; i++) {
        expect(gradient.colors[i].a,
            greaterThanOrEqualTo(gradient.colors[i - 1].a));
      }
      expect(gradient.colors.last.r, palette.drift.r);
      expect(gradient.colors.last.g, palette.drift.g);
      expect(gradient.colors.last.b, palette.drift.b);
    }
    FlutterError.onError = previous;
    tester.takeException();
  });
}
