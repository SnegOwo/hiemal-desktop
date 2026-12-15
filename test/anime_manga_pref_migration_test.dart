import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/user/anime_manga_pref.dart';
import 'package:hiemal/user/anime_manga_tab_pref.dart';

void main() {
  test('decode ignores removed/unknown tab entries and restores defaults',
      () {
    final prefs = AnimeMangaPagePreferences.fromJson({
      'animeTabs': [
        {'tabType': 'User_Updates', 'visibility': true},
        {'tabType': 'Synopsis', 'visibility': false},
      ],
      'mangaTabs': [
        {'tabType': 'Bogus_Tab', 'visibility': true},
      ],
      'defaultAnimeTab': 'User_Updates',
      'defaultTab': 'Synopsis',
    });

    final animeNames = prefs.animeTabs.map((e) => e.tabType.name).toList();
    expect(animeNames, isNot(contains('User_Updates')));
    expect(animeNames, containsAll(defaultAnimeTabs.map((e) => e.tabType.name)));
    expect(prefs.animeTabs.length, defaultAnimeTabs.length);
    // Kept entries preserve their stored visibility.
    expect(
      prefs.animeTabs.firstWhere((e) => e.tabType == TabType.Synopsis).visibility,
      isFalse,
    );
    expect(prefs.mangaTabs.length, defaultMangaTabs.length);
    expect(prefs.defaultAnimeTabSelected, 'none');
    expect(prefs.defaultTabSelected, 'Synopsis');
  });
}
