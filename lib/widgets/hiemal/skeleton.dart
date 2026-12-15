import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:shimmer/shimmer.dart';

/// One shimmer ticker for a whole skeleton group — never one per shape.
/// Static grey blocks when motion is reduced.
class HiemalSkeletonShimmer extends StatelessWidget {
  const HiemalSkeletonShimmer(this.child, {super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Static blocks, deliberately NOT the shimmer package: its repeating
    // ShaderMask sweep repaints every vsync (measured >100% CPU when a
    // section legitimately stayed in loading state). Skeleton shapes
    // still read as loading; they just do not move.
    return child;
  }
}

/// A placeholder shape in `drift`, shaped like the content it stands in for.
/// The sweep comes from [HiemalSkeletonShimmer], so boxes stay plain and cheap.
class HiemalSkeletonBox extends StatelessWidget {
  const HiemalSkeletonBox({
    super.key,
    this.height,
    this.width,
    this.radius = 8,
  });

  final double? height;
  final double? width;
  final double radius;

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

/// Poster block at [HiemalShape.radiusPoster]. Null dims fill the parent slot.
class HiemalSkeletonPoster extends StatelessWidget {
  const HiemalSkeletonPoster({super.key, this.width, this.height});

  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    return HiemalSkeletonBox(
      width: width,
      height: height,
      radius: HiemalShape.radiusPoster,
    );
  }
}

/// One text line; the radius derives from the height. A null width fills
/// the column.
class HiemalSkeletonLine extends StatelessWidget {
  const HiemalSkeletonLine({super.key, this.width, this.height = 12});

  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return HiemalSkeletonBox(
      width: width ?? double.infinity,
      height: height,
      radius: height / 2,
    );
  }
}

/// Poster + title + meta lines sized like a real home rail tile:
/// [posterWidth] x [posterHeight] art inside a [width]-wide item.
class HiemalSkeletonPosterTile extends StatelessWidget {
  const HiemalSkeletonPosterTile({
    super.key,
    required this.posterWidth,
    required this.posterHeight,
    required this.width,
  });

  final double posterWidth;
  final double posterHeight;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HiemalSkeletonPoster(width: posterWidth, height: posterHeight),
          const SizedBox(height: 10),
          HiemalSkeletonLine(width: posterWidth, height: 12),
          const SizedBox(height: 6),
          HiemalSkeletonLine(width: posterWidth * 0.6, height: 10),
        ],
      ),
    );
  }
}

/// Horizontal rail of poster tiles with the real rail's edges and gaps:
/// [HiemalShape.padScreen] sides, 12dp between tiles.
class HiemalSkeletonRail extends StatelessWidget {
  const HiemalSkeletonRail({
    super.key,
    required this.height,
    required this.posterWidth,
    required this.posterHeight,
    required this.itemWidth,
    this.itemCount = 6,
  });

  final double height;
  final double posterWidth;
  final double posterHeight;
  final double itemWidth;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return HiemalSkeletonShimmer(
      SizedBox(
        height: height,
        child: ListView.separated(
          padding:
              const EdgeInsets.symmetric(horizontal: HiemalShape.padScreen),
          scrollDirection: Axis.horizontal,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemCount: itemCount,
          itemBuilder: (context, index) => HiemalSkeletonPosterTile(
            posterWidth: posterWidth,
            posterHeight: posterHeight,
            width: itemWidth,
          ),
        ),
      ),
    );
  }
}

/// Leading shape plus stacked text lines, the shape of a list row.
/// With [card], the row sits in forum-card chrome instead: 8dp side
/// margin, [HiemalShape.card] radius with a rime hairline, 16dp padding.
class HiemalSkeletonCardRow extends StatelessWidget {
  const HiemalSkeletonCardRow({
    super.key,
    required this.leading,
    this.lineWidths = const [220, 140, 90],
    this.lineHeights = const [14, 10, 10],
    this.spacing = 8,
    this.card = false,
  });

  final Widget leading;
  final List<double> lineWidths;
  final List<double> lineHeights;
  final double spacing;
  final bool card;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        leading,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < lineWidths.length; i++) ...[
                if (i > 0) SizedBox(height: spacing),
                HiemalSkeletonLine(
                  width: lineWidths[i],
                  height: i < lineHeights.length ? lineHeights[i] : 10,
                ),
              ],
            ],
          ),
        ),
      ],
    );
    if (!card) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: row,
      );
    }
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: HiemalShape.card,
        border: Border.all(color: HiemalPalette.of(context).rime),
      ),
      child: row,
    );
  }
}

/// Crossfades skeleton → content in [HiemalMotion.reveal]. Only a true first
/// load passes `loading: true`; while refreshing, keep the previous content in
/// [child] so nothing blanks.
class HiemalLoadSwap extends StatelessWidget {
  const HiemalLoadSwap({
    super.key,
    required this.loading,
    required this.skeleton,
    required this.child,
  });

  final bool loading;
  final Widget skeleton;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // No cross-fade: the content's own stagger is the entrance, and a
    // switcher fade on top of it read as the animation playing twice.
    return loading ? skeleton : child;
  }
}
