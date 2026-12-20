import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/pages/settings/settingheader.dart';
import 'package:hiemal/pages/settings/optiontile.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/hiemal/frost_horse_background.dart';
import 'package:hiemal/widgets/shell/about_view.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:dio/dio.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

String _malAgreement = 'https://myanimelist.net/static/apiagreement.html';

/// Real build version from the pubspec (PackageInfo), loaded once per run:
/// every place that shows a version reads it from here, so it can never go
/// stale when the version is bumped.
final Future<String> appVersionFuture =
    PackageInfo.fromPlatform().then((info) => info.version);

/// Shows [appVersionFuture] with a caller-supplied style.
class AppVersionText extends StatelessWidget {
  const AppVersionText({super.key, this.style, this.maxLines});

  final TextStyle? style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: appVersionFuture,
        builder: (context, snapshot) =>
            Text(snapshot.data ?? '', maxLines: maxLines, style: style),
      );
}

class AppBadge extends StatelessWidget {
  const AppBadge({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: HiemalShape.tile,
        child: Image.asset('assets/images/hiemal_logo.png',
            width: size, height: size),
      );
}

/// Static About hero logo (was a breathing scale; idle motion is not
/// worth a perpetual frame scheduler).
class _BreathingBadge extends StatelessWidget {
  const _BreathingBadge();

  @override
  Widget build(BuildContext context) => const AppBadge(size: 84);
}

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

/// Sparse Y2K sparkles for the about hero: 5 four-point stars + 2 snow dots
/// + 1 tiny snowflake (8 total), flat silver/grey only, static mid-twinkle
/// frame (twinkle opacity 0.25->0.75 with a slight scale pulse, transform/
/// opacity only).
class _SparkleField extends StatelessWidget {
  const _SparkleField({required this.color, required this.dotColor});

  final Color color;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SparklePainter(0.5, color, dotColor),
      size: Size.infinite,
    );
  }
}

/// (x, y fractions) -> (star half-size so diameter stays <=18dp, phase).
/// Last two stars flank the version line at the foot of the hero.
const _sparkles = [
  (Offset(0.05, 0.05), 8.0, 0.0),
  (Offset(0.95, 0.09), 7.0, 0.35),
  (Offset(0.86, 0.38), 8.0, 0.15),
  (Offset(0.30, 0.92), 5.0, 0.2),
  (Offset(0.70, 0.95), 5.0, 0.8),
];
const _dots = [
  (Offset(0.30, 0.04), 2.2, 0.2),
  (Offset(0.97, 0.50), 2.0, 0.1),
];
const _flakes = [
  (Offset(0.75, 0.22), 4.5, 0.9),
];

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.t, this.color, this.dotColor);

  final double t;
  final Color color;
  final Color dotColor;

  double _tw(double phase) {
    final v = (t + phase) % 1;
    return 0.25 + 0.5 * (0.5 - 0.5 * math.cos(v * 2 * math.pi));
  }

  void _flake(Canvas canvas, Offset c, double r, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final a = i * math.pi / 3;
      final d = Offset(math.cos(a), math.sin(a)) * r;
      canvas.drawLine(c - d, c + d, paint);
    }
  }

  Path _star(Offset c, double r) {
    const waist = 0.18; // 4-point sparkle: pinched waist between points
    final p = Path();
    for (var i = 0; i < 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4;
      final rad = i.isEven ? r : r * waist;
      final pt = c + Offset(math.cos(a) * rad, math.sin(a) * rad);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final (pos, r, phase) in _sparkles) {
      final o = _tw(phase);
      final s = 0.7 + 0.55 * o;
      paint.color = color.withValues(alpha: o);
      canvas.drawPath(
          _star(Offset(pos.dx * size.width, pos.dy * size.height), r * s),
          paint);
    }
    for (final (pos, r, phase) in _dots) {
      paint.color = dotColor.withValues(alpha: _tw(phase) * 0.9);
      canvas.drawCircle(
          Offset(pos.dx * size.width, pos.dy * size.height), r, paint);
    }
    for (final (pos, r, phase) in _flakes) {
      final o = _tw(phase);
      _flake(canvas, Offset(pos.dx * size.width, pos.dy * size.height),
          r * (0.7 + 0.55 * o), color.withValues(alpha: o * 0.9));
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) =>
      old.t != t || old.color != color || old.dotColor != dotColor;
}

class _AboutPageState extends State<AboutPage> {
  PackageInfo? _info;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() {
          _info = info;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (ShellScope.of(context)) {
      return AboutView(
        onLicence: () => _openMalAgreement(context),
        onThanks: () => showDialog<void>(
          context: context,
          builder: (context) => Dialog(
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640),
              child: _specialThanks(context),
            ),
          ),
        ),
      );
    }
    final p = HiemalPalette.of(context);
    final body = TextStyle(
        fontFamily: 'Geist',
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: p.glacier);
    return Scaffold(
        body: SettingsViewport(
            child: SafeArea(
                child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 20),
      children: [
        Stack(children: [
          Column(children: [
            const Center(child: _BreathingBadge()),
            const SizedBox(height: 16),
            FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('About app',
                    style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 46,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1.5,
                        color: p.glacier))),
            Text('hiemal | ${_info?.version ?? ''}',
                textAlign: TextAlign.center,
                style: body.copyWith(color: p.flurry)),
          ]),
          Positioned.fill(
            child: IgnorePointer(
              child: _SparkleField(
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFFE8EEF6)
                    : p.flurry,
                dotColor: p.glacier,
              ),
            ),
          ),
        ]),
        const SizedBox(height: 24),
        SettingsCard(
            child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                    'hiemal is an unofficial MyAnimeList client for tracking anime and manga.',
                    style: body))),
        const SettingHeader('Actions', inset: 4),
        OptionTile(
            text: S.current.MAL_API_Licence,
            onPressed: () => _openMalAgreement(context)),
        OptionTile(
            text: 'special thanks',
            trailing: Icon(Icons.arrow_forward_rounded, color: p.flurry),
            onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: _specialThanks,
                )),
        const SettingHeader('Credits', inset: 4),
        SettingsCard(
            child: Column(children: [
          for (final credit in const {
            'Sneg': ('Developer', 'https://github.com/SnegOwo.png?size=128'),
            'Jica98': (
              'Original DailyAL developer',
              'https://github.com/JICA98.png?size=128'
            )
          }.entries)
            ListTile(
              leading: MalCircleAvatar(url: credit.value.$2, size: 40),
              title: Text(credit.key, style: body),
              subtitle: Text(credit.value.$1,
                  style: body.copyWith(color: p.flurry, fontSize: 13)),
              trailing: credit.key == 'Sneg'
                  ? Icon(Icons.open_in_new_rounded, size: 18, color: p.flurry)
                  : null,
              onTap: credit.key == 'Sneg'
                  ? () => launchURLWithConfirmation(
                      'https://github.com/SnegOwo',
                      context: context)
                  : null,
            ),
        ])),
        const SizedBox(height: 24),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: p.glacier,
              foregroundColor: p.frost,
              minimumSize: const Size(0, 60),
              shape: const StadiumBorder()),
          onPressed: () => Navigator.maybePop(context),
          child: const Text('Done'),
        )
      ],
    ))));
  }

  Widget _specialThanks(BuildContext context) {
    final p = HiemalPalette.of(context);
    final body = TextStyle(
        fontFamily: 'Geist',
        fontSize: 14,
        height: 1.4,
        fontWeight: FontWeight.w500,
        color: p.flurry);
    const credits = {
      'DailyAL':
          'the original app this fork grew from. thank u for building the road.',
      'MyAnimeList':
          'for the amazing API and website that keep this whole thing running.',
      'Mochy':
          'design inspiration. the skeleton this app wears was learned from mochy.',
      'the anime community': 'for being so amazing ❤️',
    };
    // Placeholder pfp per credit (snowbank disc + initial/heart); swap in real
    // artwork later without touching the row layout.
    Widget avatarFor(String name) {
      final isCommunity = name == 'the anime community';
      return Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: p.snowbank,
          shape: BoxShape.circle,
          border: Border.all(color: p.rimeStrong),
        ),
        alignment: Alignment.center,
        child: isCommunity
            ? Icon(Icons.favorite, size: 18, color: p.glacier)
            : Text(
                name.characters.first,
                style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: p.glacier),
              ),
      );
    }

    // p.frost is black in dark and white in light, so the same gradient
    // scrim keeps the theme's credit text readable in both themes while
    // the horse stays visible behind it. Stronger at the bottom, where
    // the densest text sits.
    return ClipRRect(
      borderRadius:
          BorderRadius.vertical(top: Radius.circular(HiemalShape.radiusSheet)),
      child: Stack(
        children: [
          const Positioned.fill(child: FrostHorseBackground()),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    p.frost.withValues(alpha: 0.72),
                    p.frost.withValues(alpha: 0.88),
                  ],
                ),
              ),
            ),
          ),
          const Positioned.fill(child: FrostSnowStarsOverlay()),
          SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('special thanks',
                      style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: p.glacier)),
                  for (final credit in credits.entries) ...[
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        avatarFor(credit.key),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(credit.key,
                                  style: body.copyWith(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: p.glacier)),
                              Text(credit.value, style: body),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                  Container(
                    margin: const EdgeInsets.only(top: 24),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: p.snowbank,
                      borderRadius: HiemalShape.poster,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('a note from me',
                            style: body.copyWith(fontSize: 12)),
                        const SizedBox(height: 8),
                        Text(
                          "thanks to the one reading this. I hope you're enjoying the app. "
                          "Anime is a heavy part in my life, and I'll try to do everything possible for this community. "
                          "Wherever you're in your life, know that this moment is perfect as it is. "
                          "Sometimes we feel low but we're always low type shit. "
                          "I don't know how to write motivation but briefly, keep up, you'll succeed and when you feel low go watch some anime 💫",
                          style: body.copyWith(color: p.glacier),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openMalAgreement(BuildContext context) {
    openFutureAndNavigate(
      text: S.current.Loading,
      future: Dio().get<String>(_malAgreement),
      isPopup: true,
      onData: (data) {
        return AlertDialog(
          content: SizedBox(
            height: 600,
            width: 400,
            child: SingleChildScrollView(child: HtmlW(data: data.data ?? '?')),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(S.current.Close),
            ),
            TextButton(
              onPressed: () =>
                  launchURLWithConfirmation(_malAgreement, context: context),
              child: Text(S.current.Open),
            ),
          ],
        );
      },
      context: context,
    );
  }
}
