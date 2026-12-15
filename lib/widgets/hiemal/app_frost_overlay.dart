import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/widgets/hiemal/frost_crystallisation.dart';

/// App-wide frost for desktop windows, mounted once in
/// `MaterialApp.builder` (see main.dart).
///
/// Thin gate over [FrostIdleOverlay]: on Windows/Linux/macOS it reuses that
/// widget's corner-led painter, idle timer and pointer/key thaw, with the
/// idle delay stretched to 45s, a 20s eased growth and a faint peak
/// opacity (0.16) so frost is ambient rather than an interruption. The
/// painter layer is ignore-pointer and the listener is translucent, so
/// clicks and shortcuts pass through. When animations are disabled the
/// reused widget paints nothing.
///
/// Everywhere else (phone, web) the child is returned untouched: no timer,
/// no listener. This is the only dendrite-frost mount in the app; pages
/// must not mount their own [FrostIdleOverlay].
class AppFrostOverlay extends StatelessWidget {
  const AppFrostOverlay({super.key, required this.child});

  final Widget child;

  static const Duration _idleDelay = kFrostIdleDelay;
  static const Duration _growDuration = kFrostGrowDuration;
  // Ambient, not an interruption, but visible: 0.16 read as a faint edge
  // wash nobody noticed.
  static const double _peakOpacity = 0.45;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb ||
        !(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      return child;
    }
    return FrostIdleOverlay(
      idleDelay: _idleDelay,
      growDuration: _growDuration,
      opacity: _peakOpacity,
      child: child,
    );
  }
}
