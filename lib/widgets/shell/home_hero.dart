import 'dart:math' as math;
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/widgets/hiemal/ice_surface.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';
import 'package:hiemal/widgets/shell/sidebar.dart';
import 'package:hiemal_commons/commons.dart';

/// "in 2d 4h", "in 35 min": how long until [at], for something ahead of [now].
String untilLabel(DateTime at, DateTime now) {
  final left = at.difference(now);
  if (left.inMinutes < 1) return 'any moment now';
  if (left.inHours < 1) return 'in ${left.inMinutes} min';
  if (left.inDays < 1) return 'in ${left.inHours}h ${left.inMinutes % 60}m';
  return 'in ${left.inDays}d ${left.inHours % 24}h';
}

/// The top of Home: the show you are in the middle of, on its own artwork,
/// with the next episode one click away. Nothing in progress, nothing shown.
class HomeHero extends StatefulWidget {
  const HomeHero({super.key});

  @override
  State<HomeHero> createState() => _HomeHeroState();
}

class _HomeHeroState extends State<HomeHero> {
  static const int _maxShows = 7;
  int? _selectedId;
  DateTime? _scheduleDay;
  late Future<Map<int, ScheduleData>> _kept;

  /// Asked for once a day, not once per launch.
  Future<Map<int, ScheduleData>> get _schedule {
    final today = DateUtils.dateOnly(DateTime.now());
    if (_scheduleDay != today) {
      _scheduleDay = today;
      _kept = HiemalApi.i.scheduleForMalIds;
    }
    return _kept;
  }

  @override
  void initState() {
    super.initState();
    WatchingNow.i.load();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: WatchingNow.i,
      builder: (context, _) {
        final shows = WatchingNow.i.entries.take(_maxShows).toList();
        if (shows.isEmpty) return const SizedBox.shrink();
        final current = shows.firstWhere((e) => e.id == _selectedId,
            orElse: () => shows.first);
        final size = MediaQuery.sizeOf(context);
        final height = (size.height * .5).clamp(300.0, 440.0);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: SizedBox(
            height: height,
            child: IceSurface(
              child: Stack(fit: StackFit.expand, children: [
                AnimatedSwitcher(
                  duration: HiemalMotion.reduceMotion(context)
                      ? Duration.zero
                      : HiemalMotion.large,
                  child: _Backdrop(
                      key: ValueKey(current.id), picture: current.picture),
                ),
                Padding(
                  padding: const EdgeInsets.all(28),
                  child: Row(children: [
                    Expanded(child: _details(context, current, shows)),
                    const SizedBox(width: 28),
                    AnimatedSwitcher(
                      duration: HiemalMotion.reduceMotion(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 620),
                      // Two halves of one turn: the old side leaves edge on
                      // before the new one comes round.
                      transitionBuilder: (child, animation) => AnimatedBuilder(
                        animation: animation,
                        child: child,
                        builder: (context, child) {
                          final coming = child!.key == ValueKey(current.id);
                          final t =
                              const Interval(.5, 1).transform(animation.value);
                          final left = 1 -
                              (coming ? Curves.easeOutBack : Curves.easeIn)
                                  .transform(t);
                          return Visibility(
                            visible: t > 0,
                            maintainSize: true,
                            maintainAnimation: true,
                            maintainState: true,
                            child: Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()
                                ..setEntry(3, 2, .0011)
                                ..rotateY(
                                    math.pi / 2 * left * (coming ? -1 : 1)),
                              child: child,
                            ),
                          );
                        },
                      ),
                      child: _Poster(key: ValueKey(current.id), show: current),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }

  Widget _details(
      BuildContext context, WatchEntry show, List<WatchEntry> shows) {
    // On artwork the ink is always light: the backdrop is darkened in both
    // themes.
    const ink = Colors.white;
    const quiet = Color(0xB3FFFFFF);
    const body = TextStyle(fontFamily: 'Geist', fontSize: 14, color: quiet);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Keep watching', style: body),
        const Spacer(),
        Text(
          show.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'Poppins',
            fontSize: 36,
            height: 1.12,
            fontWeight: FontWeight.w700,
            letterSpacing: -1.2,
            color: ink,
          ),
        ),
        const SizedBox(height: 10),
        FutureBuilder<Map<int, ScheduleData>>(
          future: _schedule,
          builder: (context, snap) {
            final next = snap.data?[show.id];
            final stamp = next?.timestamp;
            final at = stamp == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(stamp * 1000);
            final now = DateTime.now();
            final airing = at != null && at.isAfter(now)
                ? '  ·  Episode ${next!.episode ?? '?'} airs ${untilLabel(at, now)}'
                : '';
            return Text('${episodeLabel(show)}$airing',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: body);
          },
        ),
        const SizedBox(height: 14),
        if (show.progress != null)
          SizedBox(
            width: 280,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: show.progress!),
              duration: HiemalMotion.slow,
              curve: HiemalMotion.emphasized,
              builder: (_, value, __) => ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: value,
                  minHeight: 4,
                  color: ink,
                  backgroundColor: const Color(0x33FFFFFF),
                ),
              ),
            ),
          ),
        const SizedBox(height: 20),
        Wrap(spacing: 10, runSpacing: 10, children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: ink,
              foregroundColor: Colors.black,
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11)),
              textStyle: const TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 14,
                  fontWeight: FontWeight.w600),
            ),
            onPressed: show.atCap ? null : () => stepWithNotice(show),
            icon: const Icon(Icons.check, size: 17),
            label: Text(show.atCap
                ? 'All caught up'
                : 'Watched episode ${show.episodes + 1}'),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: ink,
              backgroundColor: const Color(0x1FFFFFFF),
              side: const BorderSide(color: Color(0x33FFFFFF)),
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11)),
              textStyle: const TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 14,
                  fontWeight: FontWeight.w600),
            ),
            onPressed: () => openWatchEntry(context, show),
            child: const Text('Open'),
          ),
        ]),
        const Spacer(),
        if (shows.length > 1)
          SizedBox(
            height: 58,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: shows.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) => _Thumb(
                show: shows[i],
                selected: shows[i].id == show.id,
                onTap: () => setState(() => _selectedId = shows[i].id),
              ),
            ),
          ),
      ],
    );
  }
}

/// The show's own art, blurred once and kept as a cached layer.
class _Backdrop extends StatelessWidget {
  const _Backdrop({super.key, required this.picture});
  final String? picture;

  @override
  Widget build(BuildContext context) {
    if (picture == null) return const ColoredBox(color: Color(0xFF101010));
    return RepaintBoundary(
      child: Stack(fit: StackFit.expand, children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(
              sigmaX: 44, sigmaY: 44, tileMode: TileMode.mirror),
          child: CachedNetworkImage(
            imageUrl: picture!,
            memCacheWidth: 200,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) =>
                const ColoredBox(color: Color(0xFF101010)),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xD9000000), Color(0x8C000000), Color(0x40000000)],
              stops: [0, .55, 1],
            ),
          ),
        ),
      ]),
    );
  }
}

class _Poster extends StatelessWidget {
  const _Poster({super.key, required this.show});
  final WatchEntry show;

  @override
  Widget build(BuildContext context) {
    final picture = show.picture;
    if (picture == null) return const SizedBox.shrink();
    return AspectRatio(
      aspectRatio: 1 / 1.42,
      child: Semantics(
        button: true,
        label: 'Open ${show.title}',
        child: IceTilt(
          child: GestureDetector(
            onTap: () => openWatchEntry(context, show),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                borderRadius: HiemalShape.poster,
                // The one place depth is worth a shadow: art lifted off its
                // own reflection.
                boxShadow: [
                  BoxShadow(
                      color: Color(0x99000000),
                      blurRadius: 40,
                      offset: Offset(0, 18)),
                ],
              ),
              child: ClipRRect(
                borderRadius: HiemalShape.poster,
                child: CachedNetworkImage(
                  imageUrl: picture,
                  memCacheWidth: 700,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) =>
                      const ColoredBox(color: Color(0xFF1C1C1C)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb(
      {required this.show, required this.selected, required this.onTap});
  final WatchEntry show;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: show.title,
      child: Semantics(
        button: true,
        selected: selected,
        label: show.title,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: HiemalMotion.fast,
            width: 43,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                width: 1.5,
                color: selected ? Colors.white : Colors.transparent,
              ),
            ),
            child: AnimatedOpacity(
              duration: HiemalMotion.fast,
              opacity: selected ? 1 : .6,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: show.picture == null
                    ? const ColoredBox(color: Color(0xFF1C1C1C))
                    : CachedNetworkImage(
                        imageUrl: show.picture!,
                        memCacheWidth: 120,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) =>
                            const ColoredBox(color: Color(0xFF1C1C1C)),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
