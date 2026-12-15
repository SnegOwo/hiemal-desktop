import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/user/userpref.dart';

// userIndex (the list tab, local or MAL profile) is 2 in main.dart.
const _listTab = 2;

void main() {
  group('startup tab', () {
    test('fresh install opens on the list tab', () {
      final fresh = UserPreferences.fromJson(null);
      expect(fresh.startUpPageMobile, _listTab);
      expect(fresh.startUpPageTablet, _listTab);
      expect(UserPreferences.fromJson({}).startUpPageMobile, _listTab);
      expect(UserPreferences.fromJson({}).startUpPageTablet, _listTab);
    });

    test('an explicitly stored choice is kept', () {
      expect(
          UserPreferences.fromJson({'startUpPageMobile': 0}).startUpPageMobile,
          0);
      expect(
          UserPreferences.fromJson({'startUpPageTablet': 3}).startUpPageTablet,
          3);
    });

    test('the old startUpPage field still migrates', () {
      expect(
          UserPreferences.fromJson({'startUpPage': 1}).startUpPageMobile, 1);
      expect(
          UserPreferences.fromJson({'startUpPage': 1}).startUpPageTablet, 1);
    });
  });
}
