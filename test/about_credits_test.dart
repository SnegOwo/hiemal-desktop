import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/settings/about.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  setUp(() {
    user = User.fromJson({});
  });

  testWidgets('credits show real GitHub avatars for Sneg and Jica98',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    PackageInfo.setMockInitialValues(
      appName: 'test',
      packageName: 'test',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    await S.load(const Locale('en'));
    await tester.pumpWidget(const MaterialApp(home: AboutPage()));
    await tester.pump();

    expect(find.byType(MalCircleAvatar), findsNWidgets(2));
    final urls = tester
        .widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage))
        .map((w) => w.imageUrl)
        .toSet();
    expect(urls, contains('https://github.com/SnegOwo.png?size=128'));
    expect(urls, contains('https://github.com/JICA98.png?size=128'));
    expect(find.text('Sneg'), findsOneWidget);
    expect(find.text('Jica98'), findsOneWidget);
  });
}
