import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/search/allrankingwidget.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('ranking tiles use cached posters and fall back to icons',
      (tester) async {
    await S.load(const Locale('en'));
    user = User.fromJson({});
    final key = 'https://api.myanimelist.net/v2/anime/ranking?ranking_type=upcoming'
        '&limit=${user.pref.homePageItemsPerCategory}&offset=0'
        '&fields=mean,num_list_users,genres,alternative_titles,num_episodes'
        '&nsfw=${user.pref.nsfw ? 1 : 0}';
    SharedPreferences.setMockInitialValues({
      key: '{"data":[{}, {"node":{"main_picture":{"medium":"https://example.test/a.jpg"}}}]}',
    });
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: AllRankingWidget(category: 'anime')),
    ));
    await tester.pumpAndSettle();
    final poster = find.byType(Image);
    expect(tester.getSize(poster), const Size(56, 72));
    expect(tester.getCenter(poster).dx,
        lessThan(tester.getCenter(find.text(S.current.Top_Upcoming_Anime)).dx));
    expect(find.byIcon(Icons.trending_up_rounded), findsOneWidget);
    expect(tester.getSize(find.byType(HiemalPressable).first).height,
        greaterThanOrEqualTo(48));
  });
}
