import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';

/// Fade-through page transition used by every route in the app (§5 of
/// DESIGN.md). Wired through `ThemeData.pageTransitionsTheme`, so plain
/// `MaterialPageRoute` pushes pick it up without touching call sites.
///
/// On wide windows (>=600dp, i.e. not phone widths) the incoming page
/// also drifts in 28dp from the reading-start side while fading through,
/// and the covered page drifts 12dp the other way as it fades out under
/// it, so a push reads as "forward" and a pop (same animation reversed)
/// as "back". Below 600dp the offset is zero and this is the plain
/// 0.98->1 fade-through. Reduced motion stays a plain fade.
class HiemalPageTransitionsBuilder extends PageTransitionsBuilder {
  const HiemalPageTransitionsBuilder();

  @override
  Duration get transitionDuration => HiemalMotion.reduceMotionGlobal
      ? const Duration(milliseconds: 150)
      : HiemalMotion.large;

  @override
  Duration get reverseTransitionDuration => transitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (HiemalMotion.reduceMotion(context)) {
      return FadeTransition(opacity: animation, child: child);
    }
    // Fade-through: the old page is gone before the new one is readable.
    final enter = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.214, 1, curve: HiemalMotion.enter),
      reverseCurve: const Interval(0.214, 1, curve: Curves.easeInCubic),
    );
    final leave = secondaryAnimation.drive(
      CurveTween(curve: const Interval(0, 0.214, curve: Curves.linear)),
    );
    // Horizontal drift, wide windows only. SlideTransition offsets are
    // fractions of the child size, so convert the dp drift by width;
    // mirrored in RTL so "forward" still means reading direction.
    final width = MediaQuery.sizeOf(context).width;
    final drift = width >= 600 ? 28.0 / width : 0.0;
    final coveredDrift = width >= 600 ? 12.0 / width : 0.0;
    final sign =
        Directionality.maybeOf(context) == TextDirection.rtl ? -1.0 : 1.0;
    return FadeTransition(
      opacity: enter,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: Offset(sign * drift, 0),
          end: Offset.zero,
        ).animate(enter),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.98, end: 1).animate(enter),
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset.zero,
              end: Offset(sign * -coveredDrift, 0),
            ).animate(CurvedAnimation(
              parent: secondaryAnimation,
              curve: const Interval(0, 0.214, curve: Curves.linear),
            )),
            child: FadeTransition(
              opacity: Tween<double>(begin: 1, end: 0).animate(leave),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
