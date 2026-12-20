import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/anilist/anilist_user.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/homescreen.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';

bool _switching = false;

String accountName(AccountProvider provider) =>
    provider == AccountProvider.anilist ? 'AniList' : 'MyAnimeList';

AccountProvider otherAccount() => user.provider == AccountProvider.mal
    ? AccountProvider.anilist
    : AccountProvider.mal;

/// Goes to the other account: this one breaks away, and the same section of
/// the other is behind it.
Future<void> switchProfile(BuildContext context, AccountProvider target) async {
  if (_switching || target == user.provider || !user.isConnected(target)) {
    return;
  }
  final navigator = MyApp.navigatorKey.currentState;
  if (navigator == null) return;
  _switching = true;
  try {
    final tab = ShellController.i.index.value ?? homeIndex;
    final rtl = user.pref.isRtl;
    final broken = Completer<void>();
    unawaited(IceEffects.i.shatterAll(onBroken: broken.complete));
    await broken.future;
    AniListUser.clearSelfProfileCache();
    await user.switchProvider(target);
    unawaited(navigator.pushAndRemoveUntil(
      PageRouteBuilder<void>(
        pageBuilder: (_, __, ___) => Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: HomeScreen(pageIndex: tab),
        ),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
      (_) => false,
    ));
    messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        duration: const Duration(seconds: 2),
        content: Text('This is your ${accountName(target)}'),
      ));
  } finally {
    _switching = false;
  }
}