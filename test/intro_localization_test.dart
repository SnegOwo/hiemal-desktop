import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/intro/introscreen.dart';
import 'package:hiemal/user/user.dart';

void main() {
  setUp(() {
    user = User.fromJson({});
  });

  testWidgets('onboarding welcome follows the french locale', (tester) async {
    await S.load(const Locale('fr', 'FR'));
    await tester.pumpWidget(const MaterialApp(home: IntroScreen()));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('suis ce que tu regardes'), findsOneWidget);
    expect(find.textContaining('track what u watch'), findsNothing);
    expect(find.text('passer'), findsOneWidget);
    expect(find.text("c'est parti"), findsOneWidget);
  });

  testWidgets('onboarding welcome stays english for en', (tester) async {
    await S.load(const Locale('en'));
    await tester.pumpWidget(const MaterialApp(home: IntroScreen()));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('track what u watch'), findsOneWidget);
    expect(find.text('skip'), findsOneWidget);
  });
}
