import 'package:flutter/material.dart';
import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/account_sync.dart';
import 'package:hiemal/pages/settings/made_up_dates_card.dart';
import 'package:hiemal/api/anilist/anilist_auth.dart';
import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/account_merge_prompt.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/profile_switch_transition.dart';

import '../../constant.dart';

/// Connect, disconnect and switch MAL / AniList accounts, and reconcile both
/// lists. The visible profile is [User.provider]; list edits go to both when
/// [User.syncBothAccounts] is on.
class AccountsSyncPage extends StatefulWidget {
  const AccountsSyncPage({super.key});

  @override
  State<AccountsSyncPage> createState() => _AccountsSyncPageState();
}

class _AccountsSyncPageState extends State<AccountsSyncPage> {
  @override
  void initState() {
    super.initState();
    user.addListener(_changed);
    AccountSync.instance.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    user.removeListener(_changed);
    AccountSync.instance.removeListener(_changed);
    super.dispose();
  }

  String _name(AccountProvider p) =>
      p == AccountProvider.mal ? 'MyAnimeList' : 'AniList';

  Future<void> _connect(AccountProvider p) async {
    if (p == AccountProvider.mal) {
      MalAuth.handleSignIn();
    } else {
      AniListAuth.handleSignIn();
    }
  }

  Future<void> _activate(AccountProvider p) async {
    if (user.provider == p || !user.isConnected(p)) return;
    await switchProfile(context, p);
  }

  Future<void> _disconnect(AccountProvider p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Disconnect ${_name(p)}?'),
        content: Text(p == user.provider && user.isConnected(p)
            ? 'This profile signs out. Any other connected profile becomes active.'
            : 'This profile is removed from the app.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Disconnect')),
        ],
      ),
    );
    if (ok != true) return;
    await user.disconnectAccount(p);
    if (!mounted) return;
    restartApp(context);
  }

  Future<void> _toggleSync(bool value) async {
    user.syncBothAccounts = value;
    await user.setIntance(updateAuth: false);
    if (mounted) setState(() {});
    if (value && user.hasBothAccounts) {
      await confirmAndStartMerge(context: context);
    }
  }

  Future<void> _toggleSwitchVisibility(bool value) async {
    user.showAccountSwitch = value;
    await user.setIntance(updateAuth: false);
    if (mounted) setState(() {});
  }

  Widget _card(BuildContext context, {required Widget child}) {
    final p = HiemalPalette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(HiemalShape.padCard),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: p.drift,
        borderRadius: HiemalShape.card,
        border: Border.all(color: p.rime),
      ),
      child: child,
    );
  }

  Widget _actionButton(
      BuildContext context, String label, VoidCallback? onTap,
      {bool primary = false}) {
    final p = HiemalPalette.of(context);
    final enabled = onTap != null;
    return HiemalPressable(
      borderRadius: HiemalShape.pill,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: enabled
              ? (primary ? p.glacier : p.snowbank)
              : p.snowbank,
          borderRadius: HiemalShape.pill,
          border: primary ? null : Border.all(color: p.rime),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Geist',
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: enabled
                ? (primary ? p.frost : p.glacier)
                : p.flurry,
          ),
        ),
      ),
    );
  }

  Widget _accountCard(BuildContext context, AccountProvider p) {
    final palette = HiemalPalette.of(context);
    final connected = user.isConnected(p);
    final active = connected && user.provider == p;
    final isAniList = p == AccountProvider.anilist;
    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: connected ? palette.ice : palette.snowbank,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isAniList
                      ? Icons.playlist_add_check_rounded
                      : Icons.sync_rounded,
                  size: 20,
                  color: connected ? palette.frost : palette.glacier,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _name(p),
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        color: palette.glacier,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      connected
                          ? (active ? 'Connected - active profile' : 'Connected')
                          : 'Not connected',
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: palette.flurry,
                      ),
                    ),
                  ],
                ),
              ),
              if (active)
                Icon(Icons.check_circle_rounded, color: palette.ice, size: 20),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!connected)
                _actionButton(context, 'Connect', () => _connect(p),
                    primary: true)
              else ...[
                if (user.hasBothAccounts && !active)
                  _actionButton(context, 'Set active', () => _activate(p),
                      primary: true),
                _actionButton(context, 'Disconnect', () => _disconnect(p)),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _syncCard(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final sync = AccountSync.instance;
    final canSync =
        user.hasBothAccounts && user.syncBothAccounts && !sync.running;
    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Keep both lists in sync',
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: palette.glacier,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Every edit is written to both accounts. Entries that '
                      'differ are merged by most recent update.',
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 12,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                        color: palette.flurry,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: user.syncBothAccounts,
                onChanged: _toggleSync,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Show quick switch buttons',
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: palette.glacier,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Top bar and profile header. Settings always keeps the '
                      'account controls.',
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 12,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                        color: palette.flurry,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: user.showAccountSwitch,
                onChanged: _toggleSwitchVisibility,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _actionButton(context, 'Sync now',
                  canSync
                      ? () => confirmAndStartMerge(context: context)
                      : null),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  !user.hasBothAccounts
                      ? 'Connect both accounts to sync.'
                      : !user.syncBothAccounts
                          ? 'Each profile keeps its own list (off).'
                          : (sync.message ?? 'Ready.'),
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: palette.flurry,
                  ),
                ),
              ),
            ],
          ),
          if (sync.running) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: HiemalShape.pill,
              child: LinearProgressIndicator(
                value: sync.total == 0 ? null : sync.progress,
                minHeight: 4,
                backgroundColor: palette.snowbank,
                color: palette.ice,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'AniList: ${user.hasAniListAccount ? 'connected' : 'not connected'}'
            '  -  MyAnimeList: ${user.hasMalAccount ? 'connected' : 'not connected'}',
            style: TextStyle(
              fontFamily: 'Geist',
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: palette.flurry,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return Scaffold(
      backgroundColor: palette.frost,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
          children: [
            Row(
              children: [
                if (MediaQuery.sizeOf(context).width < 700 &&
                    Navigator.of(context).canPop())
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 40, minHeight: 40),
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(Icons.arrow_back_rounded,
                        color: palette.glacier),
                  ),
                Expanded(
                  child: Text(
                    'Accounts & sync',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.8,
                      color: palette.glacier,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Connect one or both trackers. Switching changes which profile '
              'is shown; keeping sync on writes every edit to both.',
              style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 13,
                height: 1.4,
                fontWeight: FontWeight.w500,
                color: palette.flurry,
              ),
            ),
            const SizedBox(height: 18),
            _accountCard(context, AccountProvider.mal),
            _accountCard(context, AccountProvider.anilist),
            _syncCard(context),
            if (user.hasBothAccounts) const MadeUpDatesCard(),
          ],
        ),
      ),
    );
  }
}
