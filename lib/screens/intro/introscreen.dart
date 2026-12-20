import 'dart:math';

import 'dart:io';

import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/anilist/anilist_auth.dart';
import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/api/credanilist.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/theme/theme.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/user/userpref.dart';
import 'package:hiemal/util/homepageutils.dart';
import 'package:hiemal/util/image_decode.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:image_picker/image_picker.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';

import '../../constant.dart';

/// Hiemal onboarding: welcome -> connect MAL -> preferences -> ready.

class IntroScreen extends StatefulWidget {
  final int index;
  final Function(bool)? onRtlChange;
  const IntroScreen({this.onRtlChange, Key? key, this.index = 0})
      : super(key: key);

  @override
  _IntroScreenState createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen>
    with TickerProviderStateMixin {
  static const _pageCount = 5;
  int pageIndex = 0;
  double _drag = 0;

  UserProf? _profile;
  bool _fetchingProfile = false;
  bool _connecting = false;
  AccountProvider _connectProvider = AccountProvider.mal;

  bool _isPrivate = false;
  bool _profileCreated = false;
  bool _darkMode = true;
  String _avatar = 'person';
  String? _pickedPicture;
  final TextEditingController _nameController = TextEditingController();
  late final _snow =
      AnimationController(vsync: this, duration: const Duration(seconds: 90));
  // One-shot celebration on the ready page (no loop).
  late final _celebrate = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (HiemalMotion.reduceMotion(context)) {
      _snow.stop();
    } else if (!_snow.isAnimating) {
      _snow.repeat();
    }
  }

  @override
  void initState() {
    super.initState();
    // index 1 came from the old login deep link, keep it landing on connect.
    pageIndex = widget.index == 0 ? 0 : 2;
    // Replay from settings: keep a returning user's light mode on _finish.
    _darkMode = user.theme.themeMode != UserThemeMode.Light;
    _connectProvider = user.provider;

    user.addListener(_onUserChanged);
    if (user.status == AuthStatus.AUTHENTICATED) _fetchProfile();
    LocalProfileService.i.load().then((_) async {
      final profile = LocalProfileService.i.profile;
      if (profile != null && mounted) {
        final avatar = await LocalProfileService.i.avatarFile();
        if (!mounted) return;
        setState(() {
          _isPrivate = true;
          // An old/corrupt profile may carry an empty name: treat it as
          // not created so the user must enter one before continuing.
          _profileCreated =
              '${profile['name'] ?? ''}'.trim().isNotEmpty;
          _nameController.text = '${profile['name'] ?? ''}';
          _avatar = '${profile['avatar'] ?? 'person'}';
          _pickedPicture = avatar?.path;
        });
      }
    });
  }

  @override
  void dispose() {
    user.removeListener(_onUserChanged);
    _snow.dispose();
    _celebrate.dispose();

    _nameController.dispose();
    super.dispose();
  }

  void _onUserChanged() {
    if (!mounted) return;
    if (user.status == AuthStatus.AUTHENTICATED) {
      _connecting = false;
      _fetchProfile();
    } else if (user.status != AuthStatus.INPROGRESS) {
      _connecting = false;
    }
    setState(() {});
  }

  Future<void> _fetchProfile() async {
    if (_fetchingProfile || _profile != null) return;
    _fetchingProfile = true;
    try {
      _profile = await MalUser.getUserInfo();
    } catch (_) {}
    _fetchingProfile = false;
    if (mounted) setState(() {});
  }

  void _goTo(int index) {
    final target = index.clamp(0, _pageCount - 1);
    setState(() => pageIndex = target);
    if (target == _pageCount - 1) {
      if (HiemalMotion.reduceMotion(context)) {
        _celebrate.value = 1;
      } else {
        _celebrate.forward(from: 0);
      }
    }
  }

  void _connect() {
    if (_connecting) return;
    if (_connectProvider == AccountProvider.anilist &&
        CredAniList.clientId.isEmpty) {
      showToast('AniList sign-in is not configured yet');
      return;
    }
    setState(() {
      _connecting = true;
    });
    if (_connectProvider == AccountProvider.anilist) {
      AniListAuth.handleSignIn();
    } else {
      MalAuth.handleSignIn();
    }
    Future.delayed(const Duration(seconds: 45)).then((_) {
      if (!mounted) return;
      if (user.status != AuthStatus.AUTHENTICATED) {
        setState(() {
          _connecting = false;
        });
        showToast(S.current.Setup_timed_out);
      }
    });
  }

  bool get _isConnected => user.status == AuthStatus.AUTHENTICATED;

  String get _primaryLabel {
    switch (pageIndex) {
      case 0:
        return S.current.intro_lets_go;
      case 1:
        return S.current.intro_continue;
      case 2:
        if (_isPrivate)
          return _profileCreated
              ? S.current.intro_continue
              : S.current.intro_create_profile;
        return _isConnected
            ? S.current.intro_continue
            : (_connectProvider == AccountProvider.anilist
                ? 'Connect to AniList'
                : S.current.intro_connect_mal);
      case 3:
        return S.current.intro_next;
      default:
        return S.current.intro_start;
    }
  }

  VoidCallback get _primaryAction {
    switch (pageIndex) {
      case 0:
        return () => _goTo(1);
      case 1:
        return () => _goTo(2);
      case 2:
        if (_isPrivate) return _handlePrivatePrimary;
        return _isConnected ? () => _goTo(3) : _connect;
      case 3:
        return () => _goTo(4);
      default:
        return _finish;
    }
  }

  Future<void> _handlePrivatePrimary() async {
    if (!_profileCreated) {
      final name = _nameController.text.trim();
      if (name.isEmpty) {
        showToast(S.current.intro_name_first);
        return;
      }
      await LocalProfileService.i.createProfile(name: name, avatar: _avatar);
      if (_pickedPicture != null) {
        await LocalProfileService.i.setPicture(_pickedPicture!);
      }
      if (!mounted) return;
      setState(() {
        _profileCreated = true;
      });
      showToast(S.current.intro_profile_saved);
    } else {
      _goTo(3);
    }
  }

  Future<void> _pickPicture() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked != null && mounted) {
      setState(() {
        _pickedPicture = picked.path;
      });
    }
  }

  void _toggleTheme() => setState(() => _darkMode = !_darkMode);

  Future<void> _finish() async {
    user.theme.themeMode = _darkMode ? UserThemeMode.Dark : UserThemeMode.Light;
    user.pref.firstTime = false;
    user.pref.firstTimePref = FirstTimePref(bg: false, news: false);
    await user.setIntance();
    if (mounted) restartApp(context);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = HiemalMotion.reduceMotion(context);
    return Theme(
      data: hiemalThemeData(
          hiemalColorScheme(_darkMode ? Brightness.dark : Brightness.light)),
      child: Builder(builder: (context) {
        final scheme = HiemalPalette.of(context);
        return Scaffold(
          backgroundColor: scheme.frost,
          body: Stack(children: [
            if (!reduced)
              Positioned.fill(
                  child: RepaintBoundary(
                      child: CustomPaint(
                painter: _SnowFieldPainter(scheme.glacier, _snow),
              ))),
            SafeArea(
                child: Column(children: [
              _topBar(scheme),
              Expanded(
                  child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) => _drag = 0,
                onHorizontalDragUpdate: (details) => _drag += details.delta.dx,
                onHorizontalDragEnd: (details) {
                  final speed = details.primaryVelocity ?? 0;
                  if (speed.abs() < 50 &&
                      _drag.abs() < MediaQuery.sizeOf(context).width / 2)
                    return;
                  final direction =
                      Directionality.of(context) == TextDirection.rtl ? -1 : 1;
                  final next = pageIndex +
                      ((speed.abs() >= 50 ? speed : _drag) < 0
                          ? direction
                          : -direction);
                  // Don't swipe past local creation with no name.
                  if (next > pageIndex &&
                      pageIndex == 2 &&
                      _isPrivate &&
                      !_profileCreated) {
                    return;
                  }
                  _goTo(next);
                },
                child: AnimatedSwitcher(
                  duration: reduced
                      ? const Duration(milliseconds: 150)
                      : HiemalMotion.large,
                  reverseDuration: reduced
                      ? const Duration(milliseconds: 150)
                      : HiemalMotion.micro,
                  switchInCurve: reduced
                      ? Curves.linear
                      : const Interval(0.3, 1, curve: HiemalMotion.enter),
                  transitionBuilder: reduced
                      ? AnimatedSwitcher.defaultTransitionBuilder
                      : _fadeThrough,
                  layoutBuilder: (current, previous) =>
                      Stack(fit: StackFit.expand, children: [
                    for (final page in previous) IgnorePointer(child: page),
                    if (current != null) current,
                  ]),
                  child: KeyedSubtree(
                      key: ValueKey(pageIndex),
                      child: _pageFor(pageIndex, scheme)),
                ),
              )),
              _footer(scheme),
            ])),
          ]),
        );
      }),
    );
  }

  static Widget _fadeThrough(Widget child, Animation<double> animation) {
    return FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.98, end: 1.0).animate(animation),
          child: child,
        ));
  }

  Widget _pageFor(int index, HiemalPalette scheme) {
    switch (index) {
      case 0:
        return _welcomePage(scheme);
      case 1:
        return _choicePage(scheme);
      case 2:
        return _isPrivate ? _privatePage(scheme) : _connectPage(scheme);
      case 3:
        return _preferencesPage(scheme);
      default:
        return _readyPage(scheme);
    }
  }

  Widget _topBar(HiemalPalette scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Row(
          children: [
            _CircleAction(
              scheme: scheme,
              icon: pageIndex == 0 ? null : Icons.arrow_back_rounded,
              image: pageIndex == 0 ? appLogoImage : null,
              onTap: pageIndex == 0 ? null : () => _goTo(pageIndex - 1),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _pageCount; i++)
                    _progressSegment(scheme, i),
                ],
              ),
            ),
            const SizedBox(width: 14),
            SizedBox(
              width: 48,
              child: pageIndex < _pageCount - 1
                  ? _TextAction(
                      label: S.current.intro_skip,
                      scheme: scheme,
                      onTap: () => _goTo(_pageCount - 1),
                    )
                  : const SizedBox(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _progressSegment(HiemalPalette scheme, int index) {
    final active = index <= pageIndex;
    final current = index == pageIndex;
    return AnimatedContainer(
      duration: HiemalMotion.reduceMotion(context)
          ? Duration.zero
          : HiemalMotion.standard,
      curve: HiemalMotion.air,
      margin: const EdgeInsets.symmetric(horizontal: 3),
      height: 6,
      width: current ? 22 : 6,
      decoration: BoxDecoration(
        color: current
            ? scheme.ice
            : active
                ? scheme.flurry
                : scheme.rime,
        borderRadius: HiemalShape.pill,
      ),
    );
  }

  Widget _footer(HiemalPalette scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _HiemalButton(
              scheme: scheme,
              label: _primaryLabel,
              loading: _connecting && !_isConnected,
              enabled: !(pageIndex == 2 &&
                  _isPrivate &&
                  !_profileCreated &&
                  _nameController.text.trim().isEmpty),
              onTap: _primaryAction,
            ),
            if (pageIndex == 2 && !_isConnected && !_isPrivate)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: _TextAction(
                  label: S.current.intro_skip_for_now,
                  scheme: scheme,
                  onTap: () => _goTo(3),
                ),
              ),
            if (pageIndex == 4 && _isPrivate)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: _TextAction(
                  label: S.current.intro_export_data,
                  scheme: scheme,
                  onTap: () => LocalProfileService.i.export(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pageBody(HiemalPalette scheme, List<Widget> children) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: children,
          ),
        ),
      ),
    );
  }

  Widget _bigTitle(String text, HiemalPalette scheme, {double size = 44}) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'Poppins',
        fontSize: size,
        height: 1,
        fontWeight: FontWeight.w700,
        letterSpacing: -size * 0.035,
        color: scheme.glacier,
      ),
    );
  }

  Widget _subtitle(String text, HiemalPalette scheme) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'Geist',
        fontSize: 16,
        height: 1.35,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.2,
        color: scheme.flurry,
      ),
    );
  }

  Widget _welcomePage(HiemalPalette scheme) {
    return _pageBody(scheme, [
      Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(38),
          child: Image(image: appLogoImage, width: 118, height: 118),
        ),
      ),
      const SizedBox(height: 34),
      _bigTitle('hiemal', scheme, size: 56),
      const SizedBox(height: 14),
      _subtitle(S.current.intro_welcome_subtitle, scheme),
      const SizedBox(height: 28),
      _HiemalCard(
        scheme: scheme,
        child: Row(
          children: [
            Icon(Icons.ac_unit_rounded, color: scheme.glacier, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                S.current.intro_welcome_card,
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 14,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                  color: scheme.flurry,
                ),
              ),
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _choicePage(HiemalPalette scheme) {
    return _pageBody(scheme, [
      _bigTitle(S.current.intro_choice_title, scheme),
      const SizedBox(height: 10),
      _subtitle(S.current.intro_choice_subtitle, scheme),
      const SizedBox(height: 26),
      _SyncSweep(
        child: _choiceCard(
          scheme: scheme,
          icon: Icons.sync_rounded,
          title: 'connect an account',
          desc: 'your list, scores and progress, synced from mal or anilist.',
          selected: !_isPrivate,
          onTap: () {
            setState(() {
              _isPrivate = false;
            });
            _goTo(2);
          },
        ),
      ),
      const SizedBox(height: 10),
      _choiceCard(
        scheme: scheme,
        icon: Icons.ac_unit_rounded,
        title: S.current.intro_local_title,
        desc: S.current.intro_local_desc,
        selected: _isPrivate,
        onTap: () {
          setState(() {
            _isPrivate = true;
          });
          _goTo(2);
        },
      ),
    ]);
  }

  Widget _choiceCard({
    required HiemalPalette scheme,
    required IconData icon,
    required String title,
    required String desc,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return HiemalPressable(
      borderRadius: HiemalShape.card,
      onTap: onTap,
      child: AnimatedContainer(
        duration: HiemalMotion.standard,
        curve: HiemalMotion.air,
        width: double.infinity,
        padding: const EdgeInsets.all(HiemalShape.padCard),
        decoration: BoxDecoration(
          color: scheme.drift,
          borderRadius: HiemalShape.card,
          border: Border.all(
            color: selected ? scheme.ice : scheme.rimeStrong,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: selected ? scheme.ice : scheme.snowbank,
                shape: BoxShape.circle,
              ),
              child: Icon(icon,
                  size: 22, color: selected ? scheme.frost : scheme.glacier),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        color: scheme.glacier,
                      )),
                  const SizedBox(height: 2),
                  Text(desc,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 13,
                        height: 1.3,
                        fontWeight: FontWeight.w500,
                        color: scheme.flurry,
                      )),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, color: scheme.ice, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _privatePage(HiemalPalette scheme) {
    final profile = LocalProfileService.i.profile;
    return _pageBody(scheme, [
      _bigTitle(S.current.intro_private_title, scheme),
      const SizedBox(height: 12),
      _subtitle(S.current.intro_private_subtitle, scheme),
      const SizedBox(height: 26),
      _HiemalCard(
        scheme: scheme,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              maxLength: 24,
              enabled: !_profileCreated,
              style: TextStyle(
                fontFamily: 'Geist',
                fontWeight: FontWeight.w500,
                color: scheme.glacier,
              ),
              decoration: InputDecoration(hintText: S.current.intro_your_name),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 18),
            Text(S.current.intro_your_card,
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: scheme.flurry,
                )),
            const SizedBox(height: 12),
            Wrap(
              runSpacing: 8,
              children: _avatarOptions
                  .map((e) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: HiemalPressable(
                          onTap: _profileCreated
                              ? null
                              : () => setState(() => _avatar = e),
                          child: AnimatedContainer(
                            duration: HiemalMotion.standard,
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color:
                                  _avatar == e ? scheme.ice : scheme.snowbank,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              _avatarIcon(e),
                              size: 22,
                              color:
                                  _avatar == e ? scheme.frost : scheme.glacier,
                            ),
                          ),
                        ),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 14),
            HiemalPressable(
              onTap: _profileCreated ? null : _pickPicture,
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: scheme.snowbank,
                      shape: BoxShape.circle,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _pickedPicture != null
                        ? Image.file(File(_pickedPicture!), fit: BoxFit.cover)
                        : Icon(Icons.add_a_photo_rounded,
                            size: 16, color: scheme.glacier),
                  ),
                  const SizedBox(width: 10),
                  Text(
                      _pickedPicture != null
                          ? S.current.intro_photo_added
                          : S.current.intro_add_photo,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: scheme.flurry,
                      )),
                ],
              ),
            ),
            if (_profileCreated) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  Icon(Icons.folder_rounded, size: 16, color: scheme.flurry),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(S.current.intro_saved_exportable,
                        style: TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: scheme.flurry,
                        )),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      if (_profileCreated && profile != null) ...[
        const SizedBox(height: 14),
        _HiemalCard(
          scheme: scheme,
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: scheme.ice,
                backgroundImage: _pickedPicture != null
                    ? FileImage(File(_pickedPicture!))
                    : null,
                child: _pickedPicture == null
                    ? Icon(_avatarIcon('${profile['avatar']}'),
                        color: scheme.frost)
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(S.current.intro_local_profile,
                        style: TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: scheme.flurry,
                        )),
                    Text('${profile['name']}',
                        style: TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.7,
                          color: scheme.glacier,
                        )),
                  ],
                ),
              ),
              Icon(Icons.check_circle_rounded, color: scheme.ice),
            ],
          ),
        ),
      ],
    ]);
  }

  static const _avatarOptions = ['person', 'snow', 'penguin', 'star'];

  IconData _avatarIcon(String key) {
    switch (key) {
      case 'snow':
        return Icons.ac_unit_rounded;
      case 'penguin':
        return Icons.pets_rounded;
      case 'star':
        return Icons.star_rounded;
      default:
        return Icons.person_rounded;
    }
  }

  Widget _connectPage(HiemalPalette scheme) {
    return _pageBody(scheme, [
      _bigTitle(S.current.intro_connect_title, scheme),
      const SizedBox(height: 10),
      _subtitle(
          _connectProvider == AccountProvider.anilist
              ? 'connect your anilist account to see your list, scores and progress here.'
              : S.current.intro_connect_subtitle,
          scheme),
      const SizedBox(height: 18),
      Row(children: [
        Expanded(
          child: _ChoicePill(
            scheme: scheme,
            label: 'MyAnimeList',
            selected: _connectProvider == AccountProvider.mal,
            onTap: () {
              if (!_connecting) {
                setState(() => _connectProvider = AccountProvider.mal);
              }
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ChoicePill(
            scheme: scheme,
            label: 'AniList',
            selected: _connectProvider == AccountProvider.anilist,
            onTap: () {
              if (!_connecting) {
                setState(() => _connectProvider = AccountProvider.anilist);
              }
            },
          ),
        ),
      ]),
      const SizedBox(height: 26),
      _SyncSweep(
        enabled: !_isConnected,
        child: _HiemalCard(
          scheme: scheme,
          padding: const EdgeInsets.all(20),
          child: _isConnected ? _connectedCard(scheme) : _signInCard(scheme),
        ),
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Icon(Icons.lock_outline_rounded, size: 15, color: scheme.flurry),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _connectProvider == AccountProvider.anilist
                  ? 'login happens on anilist.co. we never see your password.'
                  : S.current.intro_login_note,
              style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 12,
                height: 1.3,
                fontWeight: FontWeight.w500,
                color: scheme.flurry,
              ),
            ),
          ),
        ],
      ),
    ]);
  }

  Widget _signInCard(HiemalPalette scheme) {
    final isAniList = _connectProvider == AccountProvider.anilist;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.sync_rounded, size: 44, color: scheme.glacier),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(isAniList ? 'anilist' : 'myanimelist',
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                        color: scheme.glacier,
                      )),
                  Text(
                      isAniList
                          ? 'Your list, your progress, your score'
                          : S.current.intro_mal_subtitle,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: scheme.flurry,
                      )),
                ],
              ),
            ),
            if (_connecting)
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: scheme.ice),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          isAniList
              ? 'Sign in with AniList to sync your anime and manga lists.'
              : S.current.intro_signin_desc,
          style: TextStyle(
            fontFamily: 'Geist',
            fontSize: 14,
            height: 1.4,
            fontWeight: FontWeight.w500,
            color: scheme.flurry,
          ),
        ),
      ],
    );
  }

  Widget _connectedCard(HiemalPalette scheme) {
    return Row(
      children: [
        _profile?.picture != null
            ? ClipOval(
                child: Image.network(_profile!.picture!,
                    width: 54, height: 54, fit: BoxFit.cover))
            : CircleAvatar(
                radius: 27,
                backgroundColor: scheme.snowbank,
                child: Icon(Icons.person_rounded, color: scheme.glacier),
              ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(S.current.intro_youre_in,
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: scheme.flurry,
                  )),
              Text(_profile?.name ?? S.current.Logged_In,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.7,
                    color: scheme.glacier,
                  )),
            ],
          ),
        ),
        Icon(Icons.check_circle_rounded, color: scheme.ice),
      ],
    );
  }

  Widget _preferencesPage(HiemalPalette scheme) {
    return _pageBody(scheme, [
      _bigTitle(S.current.intro_prefs_title, scheme),
      const SizedBox(height: 12),
      _subtitle(S.current.intro_prefs_subtitle, scheme),
      const SizedBox(height: 26),
      _HiemalCard(
        scheme: scheme,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(S.current.Language_settings.toUpperCase(),
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: scheme.flurry,
                )),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _languageOptions
                    .map((e) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _ChoicePill(
                            scheme: scheme,
                            label: e.title,
                            selected: user.pref.userLanguage == e.value,
                            onTap: () => _changeLang(e.value),
                          ),
                        ))
                    .toList(),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(S.current.intro_look,
                          style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: scheme.glacier,
                          )),
                      const SizedBox(height: 2),
                      Text(S.current.intro_look_desc,
                          style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: scheme.flurry,
                          )),
                    ],
                  ),
                ),
                _ThemeToggle(
                  scheme: scheme,
                  dark: _darkMode,
                  onTap: _toggleTheme,
                ),
              ],
            ),
          ],
        ),
      ),
    ]);
  }

  List<_LangOpt> get _languageOptions => [
        _LangOpt(S.current.intro_system, 'sys'),
        _LangOpt('english', 'en_US'),
        _LangOpt('français', 'fr_FR'),
        _LangOpt('deutsch', 'de_DE'),
        _LangOpt('español', 'es_ES'),
        _LangOpt('português', 'pt_BR'),
        _LangOpt('日本語', 'ja'),
        _LangOpt('한국어', 'ko_KR'),
        _LangOpt('русский', 'ru_RU'),
        _LangOpt('türkçe', 'tr-TR'),
        _LangOpt('العربية', 'ar_EG'),
        _LangOpt('indonesia', 'id_ID'),
      ];

  Future<void> _changeLang(String lang) async {
    user.pref.userLanguage = lang;
    await User.setLocale(user);
    user.pref.hpApiPrefList =
        HomePageUtils().translateTitle(user.pref.hpApiPrefList, context);
    user.pref.isRtl = lang.equals("ar_EG");
    user.setIntance();
    if (mounted) setState(() {});
  }

  Widget _celebrateSlide(Widget child, double begin, double end) {
    return AnimatedBuilder(
      animation: _celebrate,
      builder: (context, _) {
        final t = HiemalMotion.reduceMotion(context)
            ? 1.0
            : Interval(begin, end, curve: HiemalMotion.enter)
                .transform(_celebrate.value);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
              offset: Offset(0, 24 * (1 - t)), child: child),
        );
      },
    );
  }

  Widget _readyPage(HiemalPalette scheme) {
    return _pageBody(scheme, [
      Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: -90,
          top: -90,
          right: -90,
          bottom: -90,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _celebrate,
              builder: (context, _) => CustomPaint(
                painter: _SnowBurstPainter(
                    scheme.glacier,
                    HiemalMotion.reduceMotion(context)
                        ? 1.0
                        : _celebrate.value),
                size: Size.infinite,
              ),
            ),
          ),
        ),
        AnimatedBuilder(
          animation: _celebrate,
          builder: (context, _) {
            final raw =
                HiemalMotion.reduceMotion(context) ? 1.0 : _celebrate.value;
            // Pop overshoot: 0.6 -> 1.15 (first 55%) -> 1.0 (settle).
            final scale = raw < 0.55
                ? 0.6 + 0.55 * Curves.easeOut.transform(raw / 0.55)
                : 1.15 - 0.15 * Curves.easeOut.transform((raw - 0.55) / 0.45);
            return Transform.scale(
              scale: scale,
              child: Container(
                width: 86,
                height: 86,
                decoration: BoxDecoration(
                  color: scheme.ice,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.check_rounded, size: 46, color: scheme.frost),
              ),
            );
          },
        ),
      ]),
      const SizedBox(height: 30),
      _celebrateSlide(_bigTitle(S.current.intro_ready_title, scheme), 0, 0.5),
      const SizedBox(height: 12),
      _celebrateSlide(
          _subtitle(
              _isPrivate
                  ? S.current.intro_ready_local
                  : _isConnected
                      ? S.current.intro_ready_connected
                      : S.current.intro_ready_offline,
              scheme),
          0.18,
          0.72),
      const SizedBox(height: 26),
      _celebrateSlide(
          _HiemalCard(
            scheme: scheme,
            child: Row(
              children: [
                Icon(
                    _isPrivate
                        ? Icons.sd_card_rounded
                        : (_isConnected
                            ? Icons.cloud_done_rounded
                            : Icons.cloud_off_rounded),
                    color: scheme.glacier),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                      _isPrivate
                          ? '${S.current.intro_local_profile} - ${LocalProfileService.i.profile?['name'] ?? ''}'
                          : (_isConnected
                              ? (user.provider == AccountProvider.anilist
                                  ? 'Connected to AniList'
                                  : S.current.intro_ready_mal_connected)
                              : (_connectProvider == AccountProvider.anilist
                                  ? 'anilist - not connected'
                                  : S.current.intro_ready_mal_not_connected)),
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: scheme.glacier,
                      )),
                ),
              ],
            ),
          ),
          0.35,
          0.95),
    ]);
  }
}

class _LangOpt {
  final String title;
  final String value;
  _LangOpt(this.title, this.value);
}

class _SnowFieldPainter extends CustomPainter {
  final Color color;
  final Animation<double> drift;
  _SnowFieldPainter(this.color, this.drift) : super(repaint: drift);

  static final _flakes = List.generate(64, (i) {
    final random = Random(i);
    return (
      x: random.nextDouble(),
      y: random.nextDouble(),
      radius: 0.5 + random.nextDouble(),
      alpha: 0.15 + 0.3 * random.nextDouble(),
      speed: 1 + i % 2
    );
  });

  // A few twinkling 4-point stars drifting with the snow on every page.
  static final _stars = List.generate(10, (i) {
    final random = Random(i * 13 + 5);
    return (
      x: random.nextDouble(),
      y: random.nextDouble(),
      radius: 3.5 + random.nextDouble() * 3.5,
      phase: random.nextDouble(),
      speed: 0.6 + random.nextDouble() * 0.6,
    );
  });

  static Path _star(Offset c, double r) {
    final p = Path();
    for (var i = 0; i < 8; i++) {
      final a = -pi / 2 + i * pi / 4;
      final rad = i.isEven ? r : r * 0.18;
      final pt = c + Offset(cos(a) * rad, sin(a) * rad);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final flake in _flakes) {
      final x = (flake.x - drift.value) % 1;
      final y = (flake.y + drift.value * flake.speed) % 1;
      paint.color = color.withValues(alpha: flake.alpha);
      canvas.drawCircle(
          Offset(x * size.width, y * size.height), flake.radius, paint);
    }
    for (final star in _stars) {
      final x = (star.x - drift.value * 0.5) % 1;
      final y = (star.y + drift.value * star.speed) % 1;
      // ~2.25s twinkle cycle off the slow drift clock.
      final tw = 0.5 + 0.5 * sin((drift.value * 40 + star.phase) * 2 * pi);
      final alpha = 0.3 + 0.55 * tw;
      paint.color = color.withValues(alpha: alpha.clamp(0.0, 1.0));
      canvas.drawPath(
          _star(Offset(x * size.width, y * size.height),
              star.radius * (0.75 + 0.4 * tw)),
          paint);
    }
  }

  @override
  bool shouldRepaint(_SnowFieldPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.drift != drift;
}

/// One-shot snow burst radiating from the check mark: 36 particles (some
/// tiny stars) fly out ease-out, droop with gravity, and fade, inside an
/// expanding ring pulse. Invisible at t>=1 / under reduce-motion (t forced 1).
class _SnowBurstPainter extends CustomPainter {
  _SnowBurstPainter(this.color, this.t);

  final Color color;
  final double t;

  static final _particles = List.generate(36, (i) {
    final random = Random(i * 7 + 3);
    return (
      angle: i * (2 * pi / 36) + random.nextDouble() * 0.35,
      dist: 45 + random.nextDouble() * 85,
      radius: 1.6 + random.nextDouble() * 2.6,
      drop: 25 + random.nextDouble() * 55,
      star: i % 5 == 0,
    );
  });

  static Path _star(Offset c, double r) {
    final p = Path();
    for (var i = 0; i < 8; i++) {
      final a = -pi / 2 + i * pi / 4;
      final rad = i.isEven ? r : r * 0.18;
      final pt = c + Offset(cos(a) * rad, sin(a) * rad);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (t >= 1) return;
    final tc = t.clamp(0.0, 1.0);
    final eased = Curves.easeOut.transform(tc);
    final center = Offset(size.width / 2, size.height / 2);
    final fade = 1 - tc;
    // Ring pulse expanding from the check edge.
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5 + 2.5 * fade
      ..color = color.withValues(alpha: fade * 0.7);
    canvas.drawCircle(center, 44 + 60 * eased, ring);
    final paint = Paint()..color = color.withValues(alpha: fade * 0.95);
    for (final p in _particles) {
      final pos = center +
          Offset(cos(p.angle), sin(p.angle)) * (p.dist * eased) +
          Offset(0, p.drop * tc * tc);
      if (p.star) {
        canvas.drawPath(_star(pos, p.radius * 2.4), paint);
      } else {
        canvas.drawCircle(pos, p.radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_SnowBurstPainter old) => old.color != color || old.t != t;
}

/// White light band sweeping a MAL connect card: 700ms sweep then a pause,
/// 3.8s cycle, clipped to the card radius, pointer-transparent over the card.
/// Static (no layer, controller stopped) under reduce-motion / when disabled;
/// only mounted while the card's page is shown, controller disposed with it.
class _SyncSweep extends StatefulWidget {
  final Widget child;
  final bool enabled;
  const _SyncSweep({required this.child, this.enabled = true});

  @override
  State<_SyncSweep> createState() => _SyncSweepState();
}

class _SyncSweepState extends State<_SyncSweep>
    with SingleTickerProviderStateMixin {
  static const _cycle = Duration(milliseconds: 3800);
  // 700ms of sweep at the start of each cycle; the Interval clamps the pause.
  static const _sweepFraction = 700 / 3800;

  late final _ctrl = AnimationController(vsync: this, duration: _cycle);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.enabled || HiemalMotion.reduceMotion(context)) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void didUpdateWidget(_SyncSweep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating &&
        !HiemalMotion.reduceMotion(context)) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || HiemalMotion.reduceMotion(context)) {
      return widget.child;
    }
    return ClipRRect(
      borderRadius: HiemalShape.card,
      child: Stack(children: [
        widget.child,
        Positioned.fill(
          child: RepaintBoundary(
            child: IgnorePointer(
              child: LayoutBuilder(builder: (context, constraints) {
                final w = constraints.maxWidth;
                final h = constraints.maxHeight;
                final bandW = w * 0.35;
                final spill = bandW + h * 0.4;
                return AnimatedBuilder(
                  animation: _ctrl,
                  builder: (context, _) {
                    final t = const Interval(0, _sweepFraction,
                            curve: Curves.easeInOut)
                        .transform(_ctrl.value);
                    final x = -spill + t * (w + spill * 2);
                    return Stack(children: [
                      Positioned(
                        left: x,
                        top: -h * 0.5,
                        bottom: -h * 0.5,
                        child: Transform.rotate(
                          angle: -0.314, // -18 degrees
                          child: Container(
                            key: const ValueKey('sync-sweep-band'),
                            width: bandW,
                            height: h * 2,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [
                                Colors.white.withValues(alpha: 0),
                                Colors.white.withValues(alpha: 0.12),
                                Colors.white.withValues(alpha: 0),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    ]);
                  },
                );
              }),
            ),
          ),
        ),
      ]),
    );
  }
}

class _HiemalCard extends StatelessWidget {
  final Widget child;
  final HiemalPalette scheme;
  final EdgeInsetsGeometry padding;
  const _HiemalCard({
    required this.child,
    required this.scheme,
    this.padding = const EdgeInsets.all(HiemalShape.padCard),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: scheme.drift,
        borderRadius: HiemalShape.card,
        border: Border.all(color: scheme.rime, width: 1),
      ),
      child: child,
    );
  }
}

class _HiemalButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final HiemalPalette scheme;
  final bool loading;
  final bool enabled;
  const _HiemalButton({
    required this.label,
    required this.onTap,
    required this.scheme,
    this.loading = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return HiemalPressable(
      onTap: (loading || !enabled) ? null : onTap,
      child: Container(
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? scheme.glacier : scheme.snowbank,
          borderRadius: HiemalShape.pill,
        ),
        child: loading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: scheme.frost),
              )
            : Text(
                label,
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: enabled ? scheme.frost : scheme.flurry,
                ),
              ),
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final HiemalPalette scheme;
  const _ChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return HiemalPressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: HiemalMotion.standard,
        curve: HiemalMotion.air,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? scheme.ice : scheme.snowbank,
          borderRadius: HiemalShape.pill,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Geist',
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: selected ? scheme.frost : scheme.glacier,
          ),
        ),
      ),
    );
  }
}

class _TextAction extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final HiemalPalette scheme;
  const _TextAction(
      {required this.label, required this.onTap, required this.scheme});

  @override
  Widget build(BuildContext context) {
    return HiemalPressable(
      onTap: onTap,
      child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: scheme.flurry,
                ),
              ))),
    );
  }
}

class _CircleAction extends StatelessWidget {
  final HiemalPalette scheme;
  final IconData? icon;
  final ImageProvider? image;
  final VoidCallback? onTap;
  const _CircleAction({
    required this.scheme,
    this.icon,
    this.image,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return HiemalPressable(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: scheme.drift,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: icon != null
            ? Icon(icon, size: 18, color: scheme.glacier)
            : ClipOval(child: Image(image: image!, width: 36, height: 36)),
      ),
    );
  }
}

class _ThemeToggle extends StatelessWidget {
  final HiemalPalette scheme;
  final bool dark;
  final VoidCallback onTap;
  const _ThemeToggle({
    required this.scheme,
    required this.dark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return HiemalPressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: HiemalMotion.standard,
        curve: HiemalMotion.air,
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          color: scheme.snowbank,
          shape: BoxShape.circle,
          border: Border.all(color: scheme.rime),
        ),
        child: AnimatedSwitcher(
          duration: HiemalMotion.standard,
          child: Icon(
            dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
            key: ValueKey(dark),
            color: scheme.glacier,
            size: 24,
          ),
        ),
      ),
    );
  }
}
