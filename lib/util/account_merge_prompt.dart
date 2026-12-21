import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hiemal/api/account_sync.dart';
import 'package:hiemal/main.dart';

bool _mergePromptOpen = false;

/// Ask before merging the two libraries, then start the reconcile.
///
/// Used when a second account is connected, when sync is switched on, and by
/// the manual Sync now button. Cancelling never starts any writes; an already
/// running sync is left alone.
Future<bool> confirmAndStartMerge({BuildContext? context}) async {
  if (!user.hasBothAccounts || !user.syncBothAccounts) return false;
  if (_mergePromptOpen || AccountSync.instance.running) return false;
  final ctx = context ?? MyApp.navigatorKey.currentContext;
  if (ctx == null) return false;
  _mergePromptOpen = true;
  try {
    final confirmed = await showDialog<bool>(
      context: ctx,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Merge both lists?'),
        content: const Text(
          'Entries that are on only one account will be added to the other: '
          'MyAnimeList → AniList and AniList → MyAnimeList. Entries on both '
          'keep the most recently updated copy.\n\n'
          'AniList limits writes, so a large merge can pause and resume '
          'automatically. Nothing is changed until you confirm.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Merge lists'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      await AccountSync.forget();
      return false;
    }
    await AccountSync.agree();
    unawaited(AccountSync.instance.syncNow());
    return true;
  } finally {
    _mergePromptOpen = false;
  }
}
