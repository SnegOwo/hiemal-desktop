import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/pages/search/seasonalwidget.dart';
import 'package:hiemal/screens/seasonal_screen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Locale locale) => MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: S.delegate.supportedLocales,
      theme: ThemeData(brightness: Brightness.dark),
      home: const Scaffold(body: SeasonalWidget()),
    );

void main() {
  test('season labels only change on French', () {
    const fr = Locale('fr', 'FR');
    expect(SeasonType.values.map((e) => seasonLabel(e, const Locale('en'))),
        ['Winter', 'Spring', 'Summer', 'Fall']);
    expect(SeasonType.values.map((e) => seasonLabel(e, fr)),
        ['Hiver', 'Printemps', 'Été', 'Automne']);
  });

  testWidgets('the selected pill is frost on glacier, the rest flurry',
      (tester) async {
    await S.load(const Locale('en'));
    await tester.pumpWidget(_host(const Locale('en')));
    await tester.pump();

    const p = HiemalPalette.dark;
    final selected =
        find.text(seasonLabel(MalApi.getSeasonType(), const Locale('en')));
    expect(selected, findsOneWidget);
    expect(tester.widget<Text>(selected).style?.color, p.frost);
    final pill = tester.widget<ElevatedButton>(
      find.ancestor(of: selected, matching: find.byType(ElevatedButton)),
    );
    expect(pill.style?.backgroundColor?.resolve({}), p.glacier);

    final other = find.text('${DateTime.now().year - 1}');
    expect(other, findsOneWidget);
    expect(tester.widget<Text>(other).style?.color, p.flurry);
    expect(find.ancestor(of: other, matching: find.byType(ElevatedButton)),
        findsNothing);
  });

  testWidgets('search fills the card, weekly sits below-right outside it',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    await S.load(const Locale('en'));
    await tester.pumpWidget(_host(const Locale('en')));
    await tester.pump();

    final buttons = [
      S.current.Search_By_Season,
      S.current.WeeklyAnime,
    ].map((label) {
      final text = tester.widget<Text>(find.text(label).last);
      expect(text.style?.fontFamily, 'Geist');
      expect(text.style?.fontSize, 13);
      expect(text.style?.fontWeight, FontWeight.w600);
      return tester.widget<ElevatedButton>(
        find.ancestor(
            of: find.text(label).last, matching: find.byType(ElevatedButton)),
      );
    }).toList();
    for (final b in buttons) {
      expect(b.style?.padding?.resolve({}),
          const EdgeInsets.symmetric(horizontal: 14, vertical: 10));
      expect(b.style?.backgroundColor?.resolve({}),
          HiemalPalette.dark.snowbank);
    }
    final rects = buttons.map((b) => tester.getRect(find.byWidget(b))).toList();
    // Search spans the card interior; Weekly is a right-aligned action
    // below it, ending at the page margin.
    expect(rects[0].width, greaterThan(rects[1].width));
    expect(rects[1].top, greaterThan(rects[0].bottom));
    expect(rects[1].right, rects[0].right + 17);
    expect(find.text('pick a year and season, then tap search'), findsNothing);
  });

  testWidgets('picking a year is pending until search applies it',
      (tester) async {
    await S.load(const Locale('en'));
    user = User.fromJson({});
    await tester.pumpWidget(_host(const Locale('en')));
    await tester.pump();

    final season = MalApi.getSeasonType();
    final seasonName = seasonLabel(season, const Locale('en'));
    // The app's own idea of the year: it moves on in the last days of December.
    final prevYear = '${MalApi.getCurrentSeasonYear() - 1}';
    expect(find.text(S.current.Search_By_Season), findsOneWidget);

    await tester.tap(find.text(prevYear));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Search $seasonName $prevYear'), findsOneWidget);
    expect(find.text('pick a year and season, then tap search'),
        findsOneWidget);
    final pendingText =
        tester.widget<Text>(find.text('Search $seasonName $prevYear'));
    expect(pendingText.style?.color, HiemalPalette.dark.frost);
    final pendingButton = tester.widget<ElevatedButton>(
      find.ancestor(
          of: find.text('Search $seasonName $prevYear'),
          matching: find.byType(ElevatedButton)),
    );
    expect(pendingButton.style?.backgroundColor?.resolve({}),
        HiemalPalette.dark.ice);

    await tester.tap(find.text('Search $seasonName $prevYear'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final pushed = tester.widget<SeasonalScreen>(find.byType(SeasonalScreen));
    expect(pushed.seasonType, season);
    expect(pushed.year, int.parse(prevYear));

    Navigator.of(tester.element(find.byType(SeasonalScreen))).pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text(S.current.Search_By_Season), findsOneWidget);
    expect(find.text('pick a year and season, then tap search'), findsNothing);
    final appliedText =
        tester.widget<Text>(find.text(S.current.Search_By_Season));
    expect(appliedText.style?.color, HiemalPalette.dark.glacier);
    final appliedButton = tester.widget<ElevatedButton>(
      find.ancestor(
          of: find.text(S.current.Search_By_Season),
          matching: find.byType(ElevatedButton)),
    );
    expect(appliedButton.style?.backgroundColor?.resolve({}),
        HiemalPalette.dark.snowbank);

    // Changing the selection again re-enters pending.
    final otherSeason = SeasonType.values
        .firstWhere((type) => type != season);
    await tester.tap(find.text(seasonLabel(otherSeason, const Locale('en'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(
        find.text(
            'Search ${seasonLabel(otherSeason, const Locale('en'))} $prevYear'),
        findsOneWidget);
    expect(find.text('pick a year and season, then tap search'),
        findsOneWidget);
  });

  testWidgets('the selected season pill is French on a French locale',
      (tester) async {
    await S.load(const Locale('fr'));
    await tester.pumpWidget(_host(const Locale('fr', 'FR')));
    await tester.pump();

    final type = MalApi.getSeasonType();
    expect(
        find.text(seasonLabel(type, const Locale('fr', 'FR'))), findsOneWidget);
    expect(find.text(seasonLabel(type, const Locale('en'))), findsNothing);
  });
}
