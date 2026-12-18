import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';

import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';

class BottomNavBar extends StatefulWidget {
  final int startIndex;
  final ValueChanged<int>? onChanged;
  BottomNavBar({this.onChanged, this.startIndex = 0});
  @override
  _BottomNavBarState createState() => _BottomNavBarState();
}

class _BottomNavBarState extends State<BottomNavBar> {
  int pageIndex = 0;
  double iconSize = 20.0;
  // The profile future is created once, not in build(): a fresh future per
  // build made the FutureBuilder reset to its loading placeholder (person
  // icon) on every tab switch, then remount the image with a 500ms fade.
  Future<UserProf?>? _avatarFuture;
  String? _avatarFutureKey;
  String? _precachedAvatarUrl;

  @override
  void initState() {
    super.initState();
    pageIndex = widget.startIndex;
  }

  @override
  void didUpdateWidget(covariant BottomNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Follow programmatic tab changes from the parent, not only taps.
    if (widget.startIndex != oldWidget.startIndex) {
      pageIndex = widget.startIndex;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    // One filled rounded glyph set at a single 24dp size (see _navItem);
    // the profile tab keeps the user's picture, not a glyph.
    final items = <Widget>[
      const Icon(Icons.home_rounded),
      // Single bubble: its tail sits bottom-left, pulling the glyph's
      // visual weight left/down; nudge so the bubble reads centered.
      Transform.translate(
          offset: const Offset(1.0, -0.5),
          child: const Icon(Icons.chat_bubble_rounded)),
      const Icon(Icons.format_list_bulleted_rounded),
      const Icon(Icons.explore_rounded),
      _userProfileWidget(pageIndex == 4, palette),
    ];
    // Solid pill: blur first, then the drift fill over it (BackdropFilter
    // under the fill, so the fill is what reads — a blur over the fill lets
    // page content ghost back through). Glass off drops the blur and goes
    // fully opaque. Single outline: the 1px rime border (alpha .6) is the
    // foreground decoration on this exact capsule, shadow follows the
    // same bounds; the row keeps its 8dp side inset via padding below.
    final glass = user.pref.glassEnabled;
    final grain = user.pref.grainEnabled
        ? _PillGrainPainter(Theme.of(context).colorScheme.onSurface)
        : null;
    final capsule = Container(
      height: 60,
      decoration: BoxDecoration(
        borderRadius: HiemalShape.pill,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: palette.rime.withValues(alpha: .6), width: 1),
        borderRadius: HiemalShape.pill,
      ),
      child: ClipRRect(
        borderRadius: HiemalShape.pill,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (glass)
              RepaintBoundary(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 11, sigmaY: 11),
                  child: const SizedBox.expand(),
                ),
              ),
            Positioned.fill(
              child: Container(
                color: palette.drift.withValues(alpha: glass ? .94 : 1),
              ),
            ),
            if (grain != null)
              CustomPaint(painter: grain, child: const SizedBox.expand()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Fractions of the row width, not pixels: the row already excludes
                  // the capsule's 8dp horizontal padding, so this holds at any width.
                  final slot = constraints.maxWidth / items.length;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      // Equal-width slots: each item's center is exactly
                      // slot * (i + .5), the same axis the indicator uses below.
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < items.length; i++)
                            Expanded(child: _navItem(i, items[i], palette)),
                        ],
                      ),
                      AnimatedPositioned(
                        // Same 160ms ease-in-out as HomeTabStack, so the
                        // indicator slides between slot centers in sync with
                        // the section switch.
                        duration: HiemalMotion.reduceMotion(context)
                            ? Duration.zero
                            : HiemalMotion.fast,
                        curve: HiemalMotion.inOut,
                        left: slot * (pageIndex + .5) - 10,
                        bottom: 0,
                        child: Container(
                          width: 20,
                          height: 3,
                          decoration: BoxDecoration(
                            color: palette.glacier,
                            borderRadius: HiemalShape.pill,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: capsule,
      ),
    );
  }

  Widget _navItem(int index, Widget icon, HiemalPalette palette) {
    final selected = pageIndex == index;
    final reduce = HiemalMotion.reduceMotion(context);
    final duration = reduce ? Duration.zero : HiemalMotion.standard;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _onPageChange(index),
      // Center keeps the icon on the slot's exact center (h+v) regardless
      // of icon size — selected glyphs and the larger profile circle alike.
      child: Center(
        child: HiemalPressScale(
          scale: 0.94,
          child: AnimatedContainer(
            duration: duration,
            curve: HiemalMotion.air,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              // No filled pill and no per-icon shadow/glow: on the solid pill
              // the glyphs are legible bare. Selected reads by brightness
              // (full ice) plus the sliding indicator line only.
              color: Colors.transparent,
              borderRadius: HiemalShape.pill,
            ),
            child: IconTheme(
              data: IconThemeData(
                color: selected
                    ? palette.ice
                    : palette.glacier.withValues(alpha: .75),
                size: 24,
              ),
              child: AnimatedSlide(
                offset: selected ? const Offset(0, -0.05) : Offset.zero,
                duration: duration,
                curve: HiemalMotion.enter,
                child: AnimatedScale(
                  scale: selected ? 1.12 : 1,
                  duration: duration,
                  curve: HiemalMotion.enter,
                  child: icon,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _userProfileWidget(bool isSelected, HiemalPalette palette) {
    if (user.status != AuthStatus.AUTHENTICATED ||
        LocalProfileService.i.useLocal) {
      return const Icon(Icons.account_circle_rounded);
    }
    // One future per account: tab switches rebuild this widget but must not
    // refetch or reset the FutureBuilder (that reset was the flicker).
    final futureKey =
        '${user.status.index}:${LocalProfileService.i.useLocal}:${user.authResponse?.accessToken}';
    if (_avatarFuture == null || _avatarFutureKey != futureKey) {
      _avatarFutureKey = futureKey;
      _avatarFuture = MalUser.getUserInfo(
              fields: ["anime_statistics", "manga_statistics"],
              fromCache: true)
          .then((prof) {
        // Warm the image cache once per URL so later tab switches paint
        // the picture with no placeholder frame at all.
        final pic = prof.picture;
        if (pic != null &&
            pic.isNotEmpty &&
            pic != _precachedAvatarUrl &&
            mounted) {
          _precachedAvatarUrl = pic;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              precacheImage(
                      CachedNetworkImageProvider(pic,
                          maxWidth: 96, maxHeight: 96),
                      context)
                  .then((_) {}, onError: (_) {});
            }
          });
        }
        return prof;
      });
    }
    return CFutureBuilder<UserProf?>(
      loadingChild: _buildAvatarPlaceholder(isSelected, palette),
      onError: (_) {},
      future: _avatarFuture,
      done: (userProf) {
        final pic = userProf.data?.picture;
        return Container(
          height: 27,
          width: 27,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: isSelected
                ? Border.all(
                    color: Theme.of(context).colorScheme.primary, width: 2.0)
                : null,
          ),
          // Keyed by picture URL only (never selection state): same tree
          // position, size and clip in both states, so switching tabs
          // cannot remount or resize the avatar — only the ring changes.
          child: MalCircleAvatar(
            key: ValueKey('nav-avatar-$pic'),
            url: pic,
            size: 27,
            placeholderColor: palette.drift,
          ),
        );
      },
    );
  }

  Widget _buildAvatarPlaceholder(bool isSelected, HiemalPalette palette) {
    return Container(
      height: 27,
      width: 27,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: isSelected
            ? Border.all(
                color: Theme.of(context).colorScheme.primary, width: 2.0)
            : null,
      ),
      // Plain pill-surface circle, same 27dp bounds as the loaded avatar:
      // invisible against the pill, so the first load cannot flash a glyph.
      child: Container(
        decoration:
            BoxDecoration(shape: BoxShape.circle, color: palette.drift),
      ),
    );
  }

  void _onPageChange(int index) {
    if (pageIndex != index) {
      HiemalHaptics.select();
      widget.onChanged?.call(index);
      setState(() {
        pageIndex = index;
      });
    }
  }
}

/// Mirror of `_GrainPainter` (background.dart, private there): faint dot
/// grid plus ordered-dither flecks at the edges, clipped to the pill.
class _PillGrainPainter extends CustomPainter {
  final Color color;
  _PillGrainPainter(this.color);

  static const _bayer = [
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();

    const spacing = 26.0;
    final dotPaint = Paint()..color = color.withValues(alpha: 0.02);
    for (double y = spacing / 2; y < size.height; y += spacing) {
      for (double x = spacing / 2; x < size.width; x += spacing) {
        canvas.drawCircle(Offset(x, y), 0.9, dotPaint);
      }
    }

    const cell = 4.0;
    final cols = (size.width / cell).ceil();
    final rows = (size.height / cell).ceil();
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < cols; col++) {
        final dx = (col * cell - size.width / 2).abs() / (size.width / 2);
        final dy = (row * cell - size.height / 2).abs() / (size.height / 2);
        final edge = max(dx, dy);
        final intensity = (edge - 0.6).clamp(0.0, 1.0) * 0.2;
        final threshold = (_bayer[row % 4][col % 4] + 0.5) / 16;
        if (intensity > threshold) {
          paint.color = color.withValues(alpha: 0.015);
          canvas.drawRect(
              Rect.fromLTWH(col * cell, row * cell, cell, cell), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PillGrainPainter oldDelegate) =>
      oldDelegate.color != color;
}
