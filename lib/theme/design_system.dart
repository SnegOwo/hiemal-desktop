import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Hiemal design tokens. Screens read these, never raw hex values.

/// §1 Palette. Dark is home, light is the mirror.
class HiemalPalette {
  const HiemalPalette({
    required this.frost,
    required this.drift,
    required this.snowbank,
    required this.rime,
    required this.rimeStrong,
    required this.flurry,
    required this.glacier,
    required this.ice,
    required this.lantern,
    required this.rose,
  });

  /// Canvas / screen background.
  final Color frost;

  /// Cards, sheets, nav capsule.
  final Color drift;

  /// Rows, nested tiles, inputs.
  final Color snowbank;

  /// 1px hairlines and progress tracks.
  final Color rime;

  /// Outlines on interactive surfaces (chips, inputs). `rime` is a hairline and
  /// disappears against the canvas; a control's edge has to reach 3:1.
  final Color rimeStrong;

  /// Metadata, captions, inactive icons.
  final Color flurry;

  /// Body text, big numbers, the tappable colour.
  final Color glacier;

  /// Ink: active outline, dot, progress line. Never a decorative fill.
  final Color ice;

  /// "airing now / new episode" copy. Monochrome, so it is a quieter ink.
  final Color lantern;

  /// Destructive copy. Monochrome, so it is the brightest text, not a colour.
  final Color rose;

  static const dark = HiemalPalette(
    frost: Color(0xFF000000),
    drift: Color(0xFF111111),
    snowbank: Color(0xFF1C1C1C),
    rime: Color(0xFF2A2A2A),
    rimeStrong: Color(0xFF5C5C5C),
    flurry: Color(0xFF8C8C8C),
    glacier: Color(0xFFF5F5F5),
    ice: Color(0xFFFFFFFF),
    lantern: Color(0xFFA8A8A8),
    rose: Color(0xFFCFCFCF),
  );

  static const light = HiemalPalette(
    frost: Color(0xFFFFFFFF),
    drift: Color(0xFFF6F6F6),
    snowbank: Color(0xFFECECEC),
    rime: Color(0xFFE0E0E0),
    rimeStrong: Color(0xFF8C8C8C),
    flurry: Color(0xFF737373),
    glacier: Color(0xFF161616),
    ice: Color(0xFF000000),
    lantern: Color(0xFF4D4D4D),
    rose: Color(0xFF161616),
  );

  static HiemalPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// §4 Depth. One grey step lighter, plus a 1px `rime` line. No shadows.
class HiemalDepth {
  const HiemalDepth._();

  /// Kept so call sites read the same; monochrome design has no drop shadows.
  static const List<BoxShadow> base = <BoxShadow>[];
  static const List<BoxShadow> lift = <BoxShadow>[];
  static const List<BoxShadow> float = <BoxShadow>[];
  static const List<BoxShadow> overlay = <BoxShadow>[];

  /// 1px `rime` outline for raised chrome (nav capsule, sheet edge).
  static Color edge(BuildContext context) => HiemalPalette.of(context).rime;

  /// Same value the dark/light palettes use for a top-edge highlight.
  static Color edgeHighlight(BuildContext context) =>
      HiemalPalette.of(context).rime;
}

/// §3 Shape and spacing.
class HiemalShape {
  const HiemalShape._();

  static const double radiusPoster = 24;
  static const double radiusTile = 22;
  static const double radiusCard = 28;
  static const double radiusSheet = 34;
  static const double radiusPill = 999;

  static const double padScreen = 20;
  static const double padCard = 20;
  static const double gapSection = 28;

  static const BorderRadius poster =
      BorderRadius.all(Radius.circular(radiusPoster));
  static const BorderRadius tile =
      BorderRadius.all(Radius.circular(radiusTile));
  static const BorderRadius card =
      BorderRadius.all(Radius.circular(radiusCard));
  static const BorderRadius sheet =
      BorderRadius.vertical(top: Radius.circular(radiusSheet));
  static const BorderRadius pill =
      BorderRadius.all(Radius.circular(radiusPill));
}

/// §5 Motion. Air, not bounce.
class HiemalMotion {
  const HiemalMotion._();

  static const Duration instant = Duration(milliseconds: 100);
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration standard = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 360);
  static const Duration large = Duration(milliseconds: 450);

  // Aliases kept so existing call sites read the same.
  static const Duration micro = instant;
  static const Duration reveal = fast;
  static const Duration sheetSettle = slow;

  /// Default ease-out: things appearing or responding.
  static const Curve out = Cubic(0.22, 0.61, 0.36, 1);

  /// Ease-in-out: things moving.
  static const Curve inOut = Cubic(0.65, 0, 0.35, 1);

  /// Gentle emphasized curve for larger transitions.
  static const Curve emphasized = Cubic(0.2, 0, 0, 1);

  /// Decelerating — hovers, hovers out, everything floated.
  static const Curve air = out;

  /// Fast out — entrances.
  static const Curve enter = Cubic(0.16, 1.0, 0.3, 1);

  /// Press release, critically damped: settles without bounce.
  static const SpringDescription pressSpring =
      SpringDescription(mass: 1, stiffness: 700, damping: 52);

  /// Sheets settle without bounce.
  static const SpringDescription sheetSpring =
      SpringDescription(mass: 1, stiffness: 260, damping: 34);

  static const Duration staggerItem = Duration(milliseconds: 18);
  static const int staggerMaxItems = 8;
  static const Offset staggerDrift = Offset(0.04, -0.02);

  /// Entrance delay for an item in a list, capped so long lists stay quick.
  static Duration staggerDelay(int index) =>
      staggerItem * (index.clamp(0, staggerMaxItems));

  static bool reduceMotion(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? reduceMotionGlobal;

  /// For route builders, where there is no widget context to ask.
  static bool get reduceMotionGlobal => WidgetsBinding
      .instance.platformDispatcher.accessibilityFeatures.disableAnimations;
}

/// §6 Haptics. Skipped where there is no motor to tick.
class HiemalHaptics {
  const HiemalHaptics._();

  static bool get _supported => Platform.isAndroid || Platform.isIOS;

  /// Nav tab, filter chip, scrubber tick, sort change.
  static void select() {
    if (_supported) HapticFeedback.selectionClick();
  }

  /// Poster / card / row tap, section chevron.
  static void tap() {
    if (_supported) HapticFeedback.lightImpact();
  }

  /// +1 episode, status change, add or remove from list.
  static void change() {
    if (_supported) HapticFeedback.mediumImpact();
  }

  /// Series completed, destructive confirm.
  static void big() {
    if (_supported) HapticFeedback.heavyImpact();
  }
}
