import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/openscreen.dart';
import 'package:hiemal/screens/unhandled_link_screen.dart';
import 'package:hiemal/util/pathutils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const unresolvable = ['anime/abc', 'character/abc', 'profile/someone'];

  test('a numeric anime ID resolves without a title slug', () async {
    for (final existing in [true, false]) {
      final route = await HiemalPathUtils.resolveRoute('anime/1',
          fromExistingScreen: existing);
      final page = existing ? route : (route as OpenScreen).loadWidget;
      expect(page, isA<ContentDetailedScreen>());
      expect((page as ContentDetailedScreen).id, 1);
    }
  });

  group('opened from inside the app', () {
    for (final route in unresolvable) {
      test('"$route" shows the unhandled link page', () async {
        final widget = await HiemalPathUtils.resolveRoute(
          route,
          fromExistingScreen: true,
        );
        expect(widget, isA<UnhandledLinkScreen>());
      });
    }

    test('a valid route resolves to its page', () async {
      final widget = await HiemalPathUtils.resolveRoute(
        'anime/1/Naruto',
        fromExistingScreen: true,
      );
      expect(widget, isA<ContentDetailedScreen>());
    });
  });

  group('opened at app start', () {
    for (final route in unresolvable) {
      test('"$route" falls back to the normal start screen', () async {
        final widget = await HiemalPathUtils.resolveRoute(
          route,
          fromExistingScreen: false,
        );
        expect(widget, isA<OpenScreen>());
        expect((widget as OpenScreen).loadWidget, isNull);
      });
    }

    test('a valid route is passed to the start screen', () async {
      final widget = await HiemalPathUtils.resolveRoute(
        'anime/1/Naruto',
        fromExistingScreen: false,
      );
      expect(widget, isA<OpenScreen>());
      expect((widget as OpenScreen).loadWidget, isA<ContentDetailedScreen>());
    });
  });
}
