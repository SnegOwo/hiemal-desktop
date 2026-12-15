import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/homeappbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the app logo is not decoded at its full 512 px size',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await S.load(const Locale('en'));
    user = User.fromJson({});

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.delegate.supportedLocales,
      home: const Scaffold(body: AppBarHome()),
    ));
    await tester.pump();

    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar).first);
    final provider = avatar.backgroundImage;
    expect(provider, isA<ResizeImage>());
    expect((provider as ResizeImage).width, lessThanOrEqualTo(192));
  });
}
