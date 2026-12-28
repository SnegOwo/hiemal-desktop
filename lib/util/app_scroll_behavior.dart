import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// How lists behave. The wheel itself is smoothed in wheel_glide.dart.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        ...super.dragDevices,
        PointerDeviceKind.mouse,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildScrollbar(
      BuildContext context, Widget child, ScrollableDetails details) {
    // No visible scrollbar anywhere; scrolling still works.
    return child;
  }
}
