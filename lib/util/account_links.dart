import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/main.dart';

/// Public profile page URL for a username on the currently active service.
String accountProfileUrl(String username, {AccountProvider? provider}) {
  final active = provider ?? user.provider;
  if (active == AccountProvider.anilist) {
    return 'https://anilist.co/user/${Uri.encodeComponent(username)}';
  }
  return '${CredMal.htmlEnd}profile/$username';
}
