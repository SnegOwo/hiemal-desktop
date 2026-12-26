import 'package:flutter/material.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/pages/settings/about.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/update/update_check.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/hiemal/ice_surface.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';
import 'package:hiemal/widgets/shell/ice_slab.dart';
import 'package:hiemal/widgets/shell/snow_friend.dart';

/// About, on desktop: the slab, then what you may want to do or know.
class AboutView extends StatelessWidget {
  const AboutView({
    super.key,
    required this.onThanks,
    required this.onLicence,
  });

  final VoidCallback onThanks;
  final VoidCallback onLicence;

  static const List<(List<String>, String)> _keys = [
    (['Ctrl', 'K'], 'Search anything'),
    (['Ctrl', 'B'], 'Fold the sidebar'),
    (['Ctrl', '1–7'], 'Jump to a section'),
    (['Ctrl', ','], 'Settings'),
    (['Esc'], 'Go back'),
    (['F5'], 'Refresh'),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final body = TextStyle(
        fontFamily: 'Geist',
        fontSize: 13.5,
        height: 1.5,
        color: palette.lantern);
    return LayoutBuilder(builder: (context, box) {
      final slab =
          (MediaQuery.sizeOf(context).height * .56).clamp(320.0, 560.0);
      final width = box.maxWidth - 56;
      return ListView(padding: EdgeInsets.zero, children: [
        SizedBox(
          height: slab,
          child: Stack(fit: StackFit.expand, children: [
            const IceSlab(),
            Positioned(
              left: 28,
              right: 28,
              bottom: 14,
              // Black ice in either theme: what stands on it stays light.
              child: Theme(
                data: Theme.of(context).copyWith(brightness: Brightness.dark),
                child:
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  const BlackIceWordmark(size: 40),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: AppVersionText(
                        style: body.copyWith(
                            color: HiemalPalette.dark.lantern)),
                  ),
                ]),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 14, 28, 48),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Text(
                  'An unofficial home for your MyAnimeList and AniList. '
                  'Posters carry the colour, Hiemal carries the rest.',
                  style: body.copyWith(fontSize: 15),
                ),
              ),
              const SizedBox(height: 24),
              _grid(width, 190, [
                _Tile(
                  icon: Icons.ac_unit,
                  title: 'Freeze it again',
                  body: "What's new in Black Ice",
                  onTap: BlackIceIntro.show,
                ),
                _Tile(
                  icon: Icons.system_update_alt,
                  title: 'Check for updates',
                  body: 'See if a newer one is out',
                  onTap: () => checkForUpdates(context, manual: true),
                ),
                _Tile(
                  icon: Icons.favorite_border,
                  title: 'Special thanks',
                  body: 'Who this stands on',
                  onTap: onThanks,
                ),
              ]),
              _heading(palette, 'Your snow friend'),
              const SnowWardrobe(),
              _heading(palette, 'Keyboard'),
              _grid(width, 230, [
                for (final (keys, what) in _keys)
                  SizedBox(
                    height: 34,
                    child: Row(children: [
                      for (final key in keys) ...[
                        _KeyCap(key),
                        const SizedBox(width: 4),
                      ],
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(what,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: body)),
                    ]),
                  ),
              ]),
              _heading(palette, 'Made by'),
              _grid(width, 280, [
                _person(context, 'Sneg', 'Makes Hiemal',
                    'https://github.com/SnegOwo'),
                _person(context, 'Jica98', 'Made DailyAL, where it began',
                    'https://github.com/JICA98'),
              ]),
              const SizedBox(height: 20),
              Wrap(spacing: 4, children: [
                TextButton(
                    onPressed: onLicence,
                    child: const Text('MyAnimeList API terms')),
                TextButton(
                    onPressed: () => showLicensePage(
                        context: context, applicationName: 'Hiemal'),
                    child: const Text('Open source licences')),
              ]),
            ],
          ),
        ),
      ]);
    });
  }

  Widget _grid(double width, double min, List<Widget> children) {
    const gap = 12.0;
    final most = children.length < 3 ? children.length : 3;
    final columns = ((width + gap) / (min + gap)).floor().clamp(1, most);
    final each = (width - gap * (columns - 1)) / columns;
    return Wrap(spacing: gap, runSpacing: gap, children: [
      for (final child in children) SizedBox(width: each, child: child),
    ]);
  }

  Widget _heading(HiemalPalette palette, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 34, 0, 14),
        child: Text(text,
            style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 19,
                fontWeight: FontWeight.w700,
                letterSpacing: -.5,
                color: palette.glacier)),
      );

  Widget _person(BuildContext context, String name, String what, String url) {
    final palette = HiemalPalette.of(context);
    return HiemalPressScale(
      child: IceSurface(
        radius: 16,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => launchURLWithConfirmation(url, context: context),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                MalCircleAvatar(url: '$url.png?size=128', size: 42),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          style: TextStyle(
                              fontFamily: 'Geist',
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: palette.glacier)),
                      Text(what,
                          style: TextStyle(
                              fontFamily: 'Geist',
                              fontSize: 12.5,
                              color: palette.lantern)),
                    ],
                  ),
                ),
                Icon(Icons.arrow_outward, size: 15, color: palette.flurry),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return IceTilt(
      radius: 16,
      child: IceSurface(
        radius: 16,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: 128,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 22, color: palette.glacier),
                  const Spacer(),
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: palette.glacier)),
                  const SizedBox(height: 2),
                  Text(body,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 12.5,
                          color: palette.lantern)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyCap extends StatelessWidget {
  const _KeyCap(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 28),
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(7),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [palette.rime, palette.drift],
        ),
        border: Border.all(color: palette.ice.withValues(alpha: .14)),
      ),
      child: Center(
        widthFactor: 1,
        child: Text(label,
            style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: palette.glacier)),
      ),
    );
  }
}
