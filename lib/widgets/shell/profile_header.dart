import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/api/account_provider.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/main.dart' show user;
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/user_profile.dart' show UserProfileType;
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/list_status.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:intl/intl.dart';

/// The best scored first; what everyone thinks settles a tie.
List<Node> favouritesOf(Iterable<BaseNode> list, {int most = 16}) {
  final scored = [
    for (final item in list)
      if (item.content case final node?
          when node.id != null && node.mainPicture != null)
        if (listStatusOf(item)?.score case final score? when score > 0)
          (
            node: node,
            score: score,
            mean: node is AnimeDetailed ? node.mean : 0
          )
  ]..sort((a, b) => a.score != b.score
      ? b.score.compareTo(a.score)
      : (b.mean ?? 0).compareTo(a.mean ?? 0));
  return [for (final item in scored.take(most)) item.node];
}

Future<List<Node>> loadFavourites(String username) async {
  try {
    final list = await MalUser.getAllUserList(username, 'anime');
    return favouritesOf(list.data ?? const []);
  } catch (e) {
    logHiemal(e);
    return const [];
  }
}

/// Top of the profile on desktop: a shelf of what they love, sharp and edge to
/// edge, and who they are under it.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.profile,
    required this.favourites,
    this.background,
    this.actions = const [],
  });

  final UserProf? profile;
  final List<Node> favourites;

  /// A picture they chose themselves goes before the shelf.
  final String? background;

  final List<Widget> actions;

  static const double expanded = 304;
  static const double bar = 64;
  static const double _shelf = 196;
  static const double _face = 116;

  String get _since {
    final joined = DateTime.tryParse(profile?.joinedAt ?? '');
    final site =
        user.provider == AccountProvider.anilist ? 'AniList' : 'MyAnimeList';
    return [
      if (joined != null) 'On $site since ${DateFormat.yMMMM().format(joined)}',
      if (profile?.location case final place? when place.trim().isNotEmpty)
        place.trim(),
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final name = profile?.name ?? '';
    return SizedBox(
      height: expanded,
      child: ColoredBox(
        color: p.frost,
        child: Stack(children: [
          Positioned(top: 0, left: 0, right: 0, height: _shelf, child: _top(p)),
          Positioned(
            top: _shelf - 40,
            left: 26,
            child:
                _Face(url: profile?.picture, name: name, size: _face, ring: 6),
          ),
          Positioned(
            top: _shelf + 12,
            left: 26 + _face + 20,
            right: 24,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 36,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.4,
                            color: p.glacier)),
                    Text(_since,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 14,
                            color: p.lantern)),
                  ],
                ),
              ),
              for (final action in actions) ...[
                const SizedBox(width: 8),
                action,
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _top(HiemalPalette p) {
    final chosen = background;
    if (chosen != null && chosen.isNotEmpty) {
      return CachedNetworkImage(
          imageUrl: chosen,
          fit: BoxFit.cover,
          memCacheWidth: 1600,
          errorWidget: (_, __, ___) => ColoredBox(color: p.drift));
    }
    // A few books on a long shelf look lost.
    if (favourites.length < 5) return ColoredBox(color: p.drift);
    return LayoutBuilder(builder: (context, box) {
      final count = (box.maxWidth / 134).ceil().clamp(1, favourites.length);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, node) in favourites.take(count).indexed) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              child: HiemalStagger(
                index: i,
                child: Tooltip(
                  message: node.title ?? '',
                  child: Semantics(
                    button: true,
                    label: node.title,
                    child: Material(
                      color: p.drift,
                      child: InkWell(
                        onTap: () => gotoPage(
                            context: context,
                            newPage: ContentDetailedScreen(
                                category: 'anime', id: node.id, node: node)),
                        child: Ink.image(
                          image: ResizeImage(
                              CachedNetworkImageProvider(
                                  node.mainPicture!.large ??
                                      node.mainPicture!.medium ??
                                      ''),
                              width: 320),
                          fit: BoxFit.cover,
                          // Faces are in the upper half.
                          alignment: const Alignment(0, -.5),
                          onImageError: (_, __) {},
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    });
  }
}

/// The profile as one scroll. The page moves exactly as far as the wheel says:
/// the header leaves with it, and a small bar and the tabs stay.
class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.header,
    required this.name,
    required this.picture,
    required this.tabs,
    required this.body,
  });

  /// [ProfileHeader.expanded] tall.
  final Widget header;
  final String name;
  final String? picture;
  final PreferredSizeWidget tabs;

  /// The sections. Whatever scrolls in there has to use the controller.
  final Widget Function(ScrollController controller) body;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  static const double _way = ProfileHeader.expanded - ProfileHeader.bar;
  final ScrollController _outer = ScrollController();
  final ValueNotifier<double> _gone = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _outer.addListener(() => _gone.value = _outer.offset.clamp(0, _way));
  }

  @override
  void dispose() {
    _outer.dispose();
    _gone.dispose();
    super.dispose();
  }

  /// The header lies on top of the list, so it hands the wheel on.
  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_outer.hasClients) return;
    GestureBinding.instance.pointerSignalResolver.register(
        event, (_) => _outer.position.pointerScroll(event.scrollDelta.dy));
  }

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    return ColoredBox(
      color: p.frost,
      child: ClipRect(
        child: Stack(children: [
          Positioned.fill(
            top: ProfileHeader.bar + widget.tabs.preferredSize.height,
            child: NestedScrollView(
              controller: _outer,
              // Room for the header, which is drawn above.
              headerSliverBuilder: (_, __) =>
                  const [SliverToBoxAdapter(child: SizedBox(height: _way))],
              body: Builder(
                  builder: (context) =>
                      widget.body(PrimaryScrollController.of(context))),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Listener(
              onPointerSignal: _wheel,
              child: AnimatedBuilder(
                animation: _gone,
                builder: (context, child) => Transform.translate(
                    offset: Offset(0, -_gone.value), child: child),
                child: RepaintBoundary(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [widget.header, widget.tabs]),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: ProfileHeader.bar,
            child: AnimatedBuilder(
              animation: _gone,
              builder: (context, child) {
                // Comes in once the big name is on its way out.
                final there = ((_gone.value / _way - .74) / .2).clamp(0.0, 1.0);
                return IgnorePointer(
                  child: Opacity(opacity: there, child: child),
                );
              },
              child: ColoredBox(
                color: p.frost,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 26),
                  child: Row(children: [
                    _Face(url: widget.picture, name: widget.name, size: 34),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(widget.name,
                          key: const Key('profile-bar-name'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -.4,
                              color: p.glacier)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Face extends StatelessWidget {
  const _Face(
      {required this.url,
      required this.name,
      required this.size,
      this.ring = 0});
  final String? url;
  final String name;
  final double size;

  /// Cut out of the shelf behind it.
  final double ring;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final letter = Center(
      child: Text(name.isEmpty ? '' : name.characters.first.toUpperCase(),
          style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: size * .4,
              fontWeight: FontWeight.w700,
              color: p.glacier)),
    );
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(ring),
      decoration: BoxDecoration(color: p.frost, shape: BoxShape.circle),
      child: ClipOval(
        child: ColoredBox(
          color: p.snowbank,
          child: url == null || url!.isEmpty
              ? letter
              : CachedNetworkImage(
                  imageUrl: url!,
                  fit: BoxFit.cover,
                  memCacheWidth: 256,
                  placeholder: (_, __) => letter,
                  errorWidget: (_, __, ___) => letter),
        ),
      ),
    );
  }
}

/// The profile's sections as plain words, the way a title's page has them.
class ProfileTabs extends StatelessWidget implements PreferredSizeWidget {
  const ProfileTabs({
    super.key,
    required this.sections,
    required this.current,
    required this.onPick,
  });

  final List<UserProfileType> sections;
  final StreamListener<int> current;
  final ValueChanged<int> onPick;

  @override
  Size get preferredSize => const Size.fromHeight(50);

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    return SizedBox(
      height: 50,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
            color: p.frost, border: Border(bottom: BorderSide(color: p.rime))),
        child: StreamBuilder<int>(
          stream: current.stream,
          builder: (context, snap) {
            final at = (snap.data ?? 0).clamp(0, sections.length - 1);
            return Align(
              alignment: Alignment.centerLeft,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(children: [
                  for (final (i, section) in sections.indexed)
                    Semantics(
                      button: true,
                      selected: i == at,
                      child: InkWell(
                        onTap: () => onPick(i),
                        child: AnimatedContainer(
                          duration: HiemalMotion.standard,
                          height: 50,
                          margin: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border(
                                bottom: BorderSide(
                                    width: 2,
                                    color: i == at
                                        ? p.glacier
                                        : Colors.transparent)),
                          ),
                          child: Text(section.title,
                              style: TextStyle(
                                  fontFamily: 'Geist',
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: i == at ? p.glacier : p.flurry)),
                        ),
                      ),
                    ),
                ]),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The list in numbers, set in type and not in boxes.
class ProfileNumbers extends StatelessWidget {
  const ProfileNumbers({
    super.key,
    required this.count,
    required this.unit,
    required this.facts,
    required this.statuses,
    required this.toggle,
  });

  /// The one that matters: episodes, or chapters.
  final Widget count;
  final String unit;
  final List<(String value, String label)> facts;

  /// How many of each, in the order they are shown.
  final List<(String label, int count)> statuses;
  final Widget toggle;

  static TextStyle bigStyle(BuildContext context) => TextStyle(
      fontFamily: 'Poppins',
      fontSize: 84,
      height: 1,
      fontWeight: FontWeight.w700,
      letterSpacing: -4,
      color: HiemalPalette.of(context).glacier,
      fontFeatures: const [FontFeature.tabularFigures()]);

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final words =
        TextStyle(fontFamily: 'Geist', fontSize: 14, color: p.lantern);
    final shades = [p.glacier, p.flurry, p.rimeStrong, p.rime, p.snowbank];
    final all = statuses.fold(0, (sum, s) => sum + s.$2);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 22, 14, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  count,
                  const SizedBox(width: 14),
                  Text(unit,
                      style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.8,
                          color: p.flurry)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          toggle,
        ]),
        const SizedBox(height: 20),
        Wrap(spacing: 44, runSpacing: 14, children: [
          for (final (value, label) in facts)
            Text.rich(TextSpan(children: [
              TextSpan(
                  text: '$value ',
                  style: TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: p.glacier)),
              TextSpan(text: label, style: words),
            ])),
        ]),
        if (all > 0) ...[
          const SizedBox(height: 26),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: HiemalMotion.reduceMotion(context)
                ? Duration.zero
                : const Duration(milliseconds: 900),
            curve: HiemalMotion.emphasized,
            builder: (context, t, child) => Align(
                alignment: Alignment.centerLeft,
                widthFactor: null,
                child: FractionallySizedBox(widthFactor: t, child: child)),
            child: SizedBox(
              height: 14,
              child: Row(children: [
                for (final (i, status) in statuses.indexed)
                  if (status.$2 > 0)
                    Expanded(
                      flex: status.$2,
                      child: Container(
                          margin: const EdgeInsets.only(right: 2),
                          color: shades[i % shades.length]),
                    ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 24, runSpacing: 8, children: [
            for (final (i, status) in statuses.indexed)
              if (status.$2 > 0)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                          color: shades[i % shades.length],
                          border: Border.all(color: p.rimeStrong, width: .5))),
                  const SizedBox(width: 8),
                  Text('${status.$2} ${status.$1.toLowerCase()}', style: words),
                ]),
          ]),
        ],
      ]),
    );
  }
}
