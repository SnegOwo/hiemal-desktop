import 'package:hiemal/theme/design_system.dart';
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

/// One shimmer ticker for a whole skeleton group — never one per shape.
/// Static when motion is reduced.
class SkeletonShimmer extends StatelessWidget {
  final Widget child;
  const SkeletonShimmer(this.child, {super.key});

  @override
  Widget build(BuildContext context) {
    if (HiemalMotion.reduceMotion(context)) return child;
    final palette = HiemalPalette.of(context);
    return Shimmer.fromColors(
      child: child,
      baseColor: palette.drift,
      highlightColor: palette.snowbank,
    );
  }
}

/// A placeholder shape in `drift`, shaped like the content it stands in for.
/// The sweep comes from [SkeletonShimmer], so boxes stay plain and cheap.
class SkeletonBox extends StatelessWidget {
  final double? height;
  final double? width;
  final double radius;
  const SkeletonBox({super.key, this.height, this.width, this.radius = 8});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: HiemalPalette.of(context).drift,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Crossfades skeleton → content in [HiemalMotion.reveal]. Only a true first
/// load passes `loading: true`; while refreshing, keep the previous content in
/// [child] so nothing blanks.
class HiemalLoadSwap extends StatelessWidget {
  final bool loading;
  final Widget skeleton;
  final Widget child;
  const HiemalLoadSwap({
    super.key,
    required this.loading,
    required this.skeleton,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final reduce = HiemalMotion.reduceMotion(context);
    return AnimatedSwitcher(
      duration: reduce ? HiemalMotion.micro : HiemalMotion.reveal,
      switchInCurve: HiemalMotion.enter,
      switchOutCurve: HiemalMotion.air,
      child: loading
          ? KeyedSubtree(key: const ValueKey('skeleton'), child: skeleton)
          : KeyedSubtree(key: const ValueKey('content'), child: child),
    );
  }
}
