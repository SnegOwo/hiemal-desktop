import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/skeleton.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';

/// Top of a title's page on desktop: the artwork fills the width, blurred,
/// and melts into the page; the sharp poster and the facts stand on it.
class DetailHeader extends StatelessWidget {
  const DetailHeader({
    super.key,
    required this.artUrl,
    required this.poster,
    required this.title,
    required this.byline,
    required this.facts,
    required this.actions,
    required this.loading,
    this.trailing,
  });

  final String artUrl;
  final Widget poster;
  final String title;

  /// "TV · 25 episodes · Spring 2014 · Production I.G"
  final String byline;
  final List<({String value, String label})> facts;
  final List<Widget> actions;
  final bool loading;
  final Widget? trailing;

  static const double height = 388;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return SizedBox(
      height: height,
      child: Stack(fit: StackFit.expand, children: [
        if (artUrl.isNotEmpty) _Art(url: artUrl, page: palette.frost),
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 40, 32, 24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IceTilt(child: DecoratedBox(
                decoration: const BoxDecoration(
                  borderRadius: HiemalShape.poster,
                  boxShadow: [
                    BoxShadow(
                        color: Color(0x80000000),
                        blurRadius: 44,
                        offset: Offset(0, 20)),
                  ],
                ),
                child: SizedBox(width: 216, height: 324, child: poster),
              )),
              const SizedBox(width: 32),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (trailing != null) trailing!,
                    const Spacer(),
                    Tooltip(
                      message: title,
                      waitDuration: const Duration(milliseconds: 700),
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: title.length > 44 ? 28 : 38,
                          height: 1.14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1.2,
                          color: palette.glacier,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    HiemalLoadSwap(
                      loading: loading,
                      skeleton: const HiemalSkeletonShimmer(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            HiemalSkeletonLine(width: 280, height: 14),
                            SizedBox(height: 22),
                            HiemalSkeletonLine(width: 360, height: 34),
                          ],
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            byline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Geist',
                              fontSize: 14,
                              color: palette.lantern,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Wrap(spacing: 32, runSpacing: 10, children: [
                            for (final fact in facts)
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    fact.value,
                                    style: TextStyle(
                                      fontFamily: 'Geist',
                                      fontSize: 22,
                                      height: 1.15,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -.5,
                                      color: palette.glacier,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                  Text(
                                    fact.label,
                                    style: TextStyle(
                                      fontFamily: 'Geist',
                                      fontSize: 12,
                                      color: palette.lantern,
                                    ),
                                  ),
                                ],
                              ),
                          ]),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(children: [
                      for (final action in actions) ...[
                        action,
                        const SizedBox(width: 10),
                      ],
                    ]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ]),
    );
  }
}

class _Art extends StatelessWidget {
  const _Art({required this.url, required this.page});
  final String url;
  final Color page;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(fit: StackFit.expand, children: [
        ClipRect(
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(
                sigmaX: 36, sigmaY: 36, tileMode: TileMode.mirror),
            child: CachedNetworkImage(
              imageUrl: url,
              memCacheWidth: 240,
              fit: BoxFit.cover,
              alignment: const Alignment(0, -.4),
              fadeInDuration: HiemalMotion.large,
              errorWidget: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, .45, .8, 1],
              colors: [
                page.withValues(alpha: .38),
                page.withValues(alpha: .56),
                page.withValues(alpha: .9),
                page,
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

/// The filled primary button and its quiet siblings on artwork.
class DetailAction extends StatelessWidget {
  const DetailAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(11));
    if (!primary) {
      return DetailActionBox(
        child: IconButton(
          tooltip: label,
          onPressed: onTap,
          icon: Icon(icon, size: 18, color: palette.glacier),
        ),
      );
    }
    return HiemalPressScale(
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: palette.glacier,
          foregroundColor: palette.frost,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: shape,
          textStyle: const TextStyle(
              fontFamily: 'Geist', fontSize: 14, fontWeight: FontWeight.w600),
        ),
        onPressed: onTap,
        icon: Icon(icon, size: 17),
        label: Text(label),
      ),
    );
  }
}

class DetailActionBox extends StatelessWidget {
  const DetailActionBox({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return Material(
      color: palette.ice.withValues(alpha: .1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: BorderSide(color: palette.ice.withValues(alpha: .14)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox.square(dimension: 40, child: Center(child: child)),
    );
  }
}