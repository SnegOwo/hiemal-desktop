import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiemal/api/account_sync.dart';
import 'package:hiemal/api/auth/authresp.dart';
import 'package:hiemal/main.dart' as app;
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/account_merge_prompt.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('merge starts only after the user confirms', (tester) async {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'MAL_CLIENT_ID=test');
    final user = User.fromJson({});
    user.malAuthResponse = AuthResponse(
        accessToken: 'mal-token',
        tokenType: 'Bearer',
        expiresIn: 3600,
        createdTime: DateTime.now());
    user.malAuthValid = true;
    user.anilistAuthResponse = AuthResponse(
        accessToken: 'anilist-token',
        tokenType: 'Bearer',
        expiresIn: 31536000,
        createdTime: DateTime.now());
    user.anilistAuthValid = true;
    app.user = user;

    await tester.pumpWidget(MaterialApp(
      navigatorKey: app.MyApp.navigatorKey,
      home: const Scaffold(body: Text('home')),
    ));

    final pending = confirmAndStartMerge();
    await tester.pumpAndSettle();
    expect(find.text('Merge both lists?'), findsOneWidget);
    expect(AccountSync.instance.running, isFalse);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(await pending, isFalse);
    expect(AccountSync.instance.running, isFalse);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('accountSyncDirty'), isNot(true));
  });
}
