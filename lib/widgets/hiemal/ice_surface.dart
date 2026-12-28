import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';

/// A panel: one flat colour and a hairline. No sheen, no glow, no fade.
class IceSurface extends StatelessWidget {
  const IceSurface({
    super.key,
    required this.child,
    this.radius = HiemalShape.radiusCard,
  });

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final corners = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.drift,
        borderRadius: corners,
        border: Border.all(color: p.rime),
      ),
      child: ClipRRect(borderRadius: corners, child: child),
    );
  }
}
