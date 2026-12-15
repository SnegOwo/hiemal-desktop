import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/bottomnavbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  Future<BoxDecoration> pumpNav(WidgetTester tester) async {
    user.pref.glassEnabled = true; // glass on: frosted solid, blur under fill
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.white, // bright poster art underneath
        bottomNavigationBar: _Nav(),
      ),
    ));
    await tester.pump();
    final containers = tester.widgetList<Container>(find.byType(Container));
    return containers
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .firstWhere((d) =>
            d.boxShadow != null &&
            d.boxShadow!.isNotEmpty &&
            d.boxShadow!.first.blurRadius == 18);
  }

  testWidgets(
      'capsule is solid frosted pill: drift fill, grain + blur inside, '
      '1px rime border + soft shadow unchanged', (tester) async {
    final capsule = await pumpNav(tester);

    // Fill is a layer over the blur, inside the clip; the single rime
    // border is the capsule's foreground decoration, its shadow deco
    // carries no second (outer) border.
    expect(
      find.descendant(
        of: find.byType(BottomNavBar),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.color == HiemalPalette.light.drift.withValues(alpha: .94),
        ),
      ),
      findsOneWidget,
    );
    expect(capsule.border, isNull,
        reason: 'shadow decoration must not draw a second outer outline');
    final foreground = tester
        .widgetList<Container>(find.descendant(
          of: find.byType(BottomNavBar),
          matching: find.byType(Container),
        ))
        .map((c) => c.foregroundDecoration)
        .whereType<BoxDecoration>()
        .single;
    final border = foreground.border as Border;
    expect(border.top.width, 1);
    expect(border.bottom.width, 1);
    expect(border.top.color, HiemalPalette.light.rime.withValues(alpha: .6));
    expect(capsule.boxShadow, hasLength(1));
    final shadow = capsule.boxShadow!.single;
    expect(shadow.color, Colors.black.withValues(alpha: .35));
    expect(shadow.blurRadius, 18);
    expect(shadow.offset, const Offset(0, 6));
    // Exactly one bordered capsule edge in the whole nav bar.
    final bordered = tester
        .widgetList<Container>(find.descendant(
          of: find.byType(BottomNavBar),
          matching: find.byType(Container),
        ))
        .where((c) =>
            (c.decoration as BoxDecoration?)?.border != null ||
            (c.foregroundDecoration as BoxDecoration?)?.border != null)
        .toList();
    expect(bordered, hasLength(1));
    // One frosted blur + one grain layer, both clipped inside the pill.
    expect(find.byType(BackdropFilter), findsOneWidget);
    final clips = find.descendant(
      of: find.byType(BottomNavBar),
      matching: find.byType(ClipRRect),
    );
    expect(clips, findsOneWidget);
    expect(
      find.descendant(
        of: clips,
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter != null,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('glass off: fill fully opaque, no blur, grain kept',
      (tester) async {
    user.pref.glassEnabled = false;
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(bottomNavigationBar: _Nav()),
    ));
    await tester.pump();

    final capsule = tester
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .firstWhere((d) =>
            d.boxShadow != null &&
            d.boxShadow!.isNotEmpty &&
            d.boxShadow!.first.blurRadius == 18);
    expect(capsule.border, isNull);
    final foreground = tester
        .widgetList<Container>(find.descendant(
          of: find.byType(BottomNavBar),
          matching: find.byType(Container),
        ))
        .map((c) => c.foregroundDecoration)
        .whereType<BoxDecoration>()
        .single;
    expect(foreground.border, isNotNull);
    expect(
      find.descendant(
        of: find.byType(BottomNavBar),
        matching: find.byWidgetPredicate(
          (w) => w is Container && w.color == HiemalPalette.light.drift,
        ),
      ),
      findsOneWidget,
    );
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('no item has a filled pill or shadow; brightness only',
      (tester) async {
    await pumpNav(tester);

    final items = tester
        .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
        .map((c) => c.decoration as BoxDecoration)
        .toList();
    expect(items, hasLength(5));
    for (final item in items) {
      expect(item.color!.a, 0, reason: 'selected pill must stay unfilled');
      expect(item.boxShadow, isNull,
          reason: 'no per-icon drop shadow/glow behind glyphs');
    }

    // Clean filled rounded set, one single bubble (not double bubbles);
    // unauthenticated profile tab falls back to a rounded circle glyph.
    expect(find.byIcon(Icons.home_rounded), findsOneWidget);
    expect(find.byIcon(Icons.chat_bubble_rounded), findsOneWidget);
    expect(find.byIcon(Icons.format_list_bulleted_rounded), findsOneWidget);
    expect(find.byIcon(Icons.explore_rounded), findsOneWidget);
    expect(find.byIcon(Icons.account_circle_rounded), findsOneWidget);

    final iconThemes = tester
        .widgetList<IconTheme>(find.descendant(
          of: find.byType(BottomNavBar),
          matching: find.byType(IconTheme),
        ))
        .map((w) => w.data)
        .toList();
    expect(iconThemes, hasLength(5));
    // Selected: full ice at the shared size; inactive: glacier at 75%.
    expect(iconThemes[0].color, HiemalPalette.light.ice);
    expect(iconThemes[0].size, 24);
    expect(iconThemes[1].color,
        HiemalPalette.light.glacier.withValues(alpha: .75));
    expect(iconThemes[1].size, 24);
    for (final theme in iconThemes) {
      expect(theme.size, 24, reason: 'all tabs share one optical size');
    }
  });
}

class _Nav extends StatelessWidget {
  const _Nav();

  @override
  Widget build(BuildContext context) => BottomNavBar(startIndex: 0);
}
