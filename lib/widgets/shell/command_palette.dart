import 'dart:async';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hiemal/widgets/shell/year_in_ice.dart';
import 'package:hiemal/widgets/shell/dig_up.dart';
import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/widgets/hiemal/ice_surface.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/widgets/shell/sidebar.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:line_icons/line_icons.dart';

/// One line of the palette.
class PaletteHit {
  const PaletteHit({
    required this.group,
    required this.title,
    required this.run,
    this.subtitle = '',
    this.icon,
    this.picture,
  });

  final String group;
  final String title;
  final String subtitle;
  final IconData? icon;
  final String? picture;
  final VoidCallback run;
}

/// Sections whose name starts with, or contains a word starting with, [query].
List<SidebarItem> matchSections(String query, List<SidebarItem> all) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return all;
  return all
      .where((item) =>
          item.label.toLowerCase().split(' ').any((w) => w.startsWith(q)))
      .toList();
}

/// Search from anywhere (Ctrl+K). Titles as you type, plus the app's own
/// sections, all reachable without leaving the keyboard.
class CommandPaletteHost extends StatefulWidget {
  const CommandPaletteHost({super.key});

  @override
  State<CommandPaletteHost> createState() => _CommandPaletteHostState();
}

class _CommandPaletteHostState extends State<CommandPaletteHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: HiemalMotion.standard,
    reverseDuration: HiemalMotion.fast,
  );
  final ValueNotifier<bool> _open = ShellController.i.paletteOpen;

  @override
  void initState() {
    super.initState();
    _open.addListener(_sync);
    _anim.addStatusListener((_) => setState(() {}));
  }

  @override
  void dispose() {
    _open.removeListener(_sync);
    _anim.dispose();
    super.dispose();
  }

  void _sync() {
    if (HiemalMotion.reduceMotion(context)) {
      _anim.value = _open.value ? 1 : 0;
    } else if (_open.value) {
      _anim.forward();
    } else {
      _anim.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_anim.isDismissed) return const SizedBox.shrink();
    final curved =
        CurvedAnimation(parent: _anim, curve: HiemalMotion.emphasized);
    return IgnorePointer(
      ignoring: !_open.value,
      child: FadeTransition(
        opacity: curved,
        child: Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _open.value = false,
              child: const ColoredBox(color: Color(0x8A000000)),
            ),
          ),
          Align(
            alignment: const Alignment(0, -.62),
            child: ScaleTransition(
              scale: Tween<double>(begin: .97, end: 1).animate(curved),
              child: const _Palette(),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Palette extends StatefulWidget {
  const _Palette();

  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  static const double _rowHeight = 52;

  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();
  final ScrollController _scroll = ScrollController();
  final FocusNode? _before = FocusManager.instance.primaryFocus;
  Timer? _debounce;
  String _query = '';
  List<PaletteHit> _titles = const [];
  bool _searching = false;
  int _active = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    // A page that was just opened takes focus itself.
    if (!_ran && _before?.context != null) _before!.requestFocus();
    super.dispose();
  }

  void _close() => ShellController.i.paletteOpen.value = false;

  void _go(Widget page) {
    final nav = MyApp.navigatorKey.currentContext;
    if (nav != null) gotoPage(context: nav, newPage: page);
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();
    setState(() {
      _query = query;
      _active = 0;
      _searching = query.length >= 2;
      if (!_searching) _titles = const [];
    });
    if (!_searching) return;
    _debounce = Timer(const Duration(milliseconds: 280), () => _fetch(query));
  }

  Future<void> _fetch(String query) async {
    Future<List<PaletteHit>> of(String category) async {
      try {
        final result = await MalApi.searchForContent(
          query,
          category: category,
          limit: 5,
          fields: ['id,title,main_picture,mean,media_type,start_date'],
        );
        return [
          for (final node in result.data ?? const <BaseNode>[])
            if (node.content?.id != null) _titleHit(node.content!, category),
        ];
      } catch (e) {
        logHiemal(e);
        return const [];
      }
    }

    final found = await Future.wait([of('anime'), of('manga')]);
    if (!mounted || query != _query) return;
    setState(() {
      _titles = [...found[0], ...found[1]];
      _searching = false;
    });
  }

  PaletteHit _titleHit(Node node, String category) {
    final dynamic detail = node;
    String? year;
    double? mean;
    try {
      year = detail.startDate?.year?.toString();
      mean = detail.mean as double?;
    } catch (_) {
      // Plain nodes carry neither; the row just says less.
    }
    return PaletteHit(
      group: category == 'anime' ? 'Anime' : 'Manga',
      title: node.title ?? '?',
      subtitle: [
        if (year != null) year,
        if (mean != null) '★ ${mean.toStringAsFixed(2)}',
      ].join('  ·  '),
      picture: node.mainPicture?.medium ?? node.mainPicture?.large,
      run: () => _go(
          ContentDetailedScreen(category: category, id: node.id, node: node)),
    );
  }

  List<PaletteHit> _hits() {
    final sections = matchSections(_query, [
      ...browseItems(),
      ...libraryItems(),
      SidebarItem(profileIndex, S.current.Profile, LineIcons.user),
      SidebarItem(settingsIndex, S.current.Settings, LineIcons.cog),
    ]);
    return [
      if (_query.isEmpty)
        for (final entry in WatchingNow.i.entries.take(3))
          PaletteHit(
            group: 'Keep watching',
            title: entry.title,
            subtitle: episodeLabel(entry),
            picture: entry.picture,
            run: () => _go(ContentDetailedScreen(
                category: 'anime', id: entry.id, node: entry.detailNode)),
          ),
      if (_query.isEmpty ||
          _query.length >= 3 &&
              const ['what should i watch', 'dig one up', 'random', 'pick']
                  .any((words) => words.startsWith(_query.toLowerCase())))
        PaletteHit(
          group: 'Black Ice',
          title: 'What should I watch?',
          icon: Icons.ac_unit,
          run: () => _go(const DigUpPage()),
        ),
      if (_query.length >= 3 &&
          [
            'my year in ice',
            'year',
            'recap',
            'wrapped',
            '${recapYear(DateTime.now())}'
          ].any((words) => words.startsWith(_query.toLowerCase())))
        PaletteHit(
          group: 'Black Ice',
          title: 'My year in ice',
          icon: Icons.ac_unit,
          run: () => _go(YearInIcePage(year: recapYear(DateTime.now()))),
        ),
      if (_query.length >= 3 &&
          (kReleaseName.toLowerCase().startsWith(_query.toLowerCase()) ||
              'break the ice'.startsWith(_query.toLowerCase())))
        PaletteHit(
          group: 'Black Ice',
          title: 'Break the ice',
          icon: Icons.ac_unit,
          run: IceEffects.i.shatterAll,
        ),
      if (_query.length >= 3 &&
          const ['blizzard', 'snow', 'weather', 'winter']
              .any((word) => word.startsWith(_query.toLowerCase())))
        PaletteHit(
          group: 'Black Ice',
          title: 'Let there be a blizzard',
          icon: Icons.cyclone,
          run: IceEffects.i.blizzard,
        ),
      ..._titles,
      if (_query.length >= 2)
        PaletteHit(
          group: S.current.Search,
          title: 'See everything for “$_query”',
          icon: LineIcons.search,
          run: () => _go(GeneralSearchScreen(
              searchQuery: _query, autoFocus: false, showBackButton: true)),
        ),
      for (final item in sections)
        PaletteHit(
          group: 'Go to',
          title: item.label,
          icon: item.icon,
          run: () => ShellController.i.select(item.index),
        ),
    ];
  }

  bool _ran = false;

  void _run(PaletteHit hit) {
    _ran = true;
    _close();
    hit.run();
  }

  KeyEventResult _onKey(List<PaletteHit> hits, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _close();
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _move(1, hits.length);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1, hits.length);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (hits.isNotEmpty) _run(hits[_active.clamp(0, hits.length - 1)]);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _move(int delta, int length) {
    if (length == 0) return;
    setState(() => _active = (_active + delta) % length);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _activeKey.currentContext;
      if (row == null) return;
      Scrollable.ensureVisible(row,
          alignment: .5, duration: HiemalMotion.instant);
    });
  }

  final GlobalKey _activeKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final hits = _hits();
    final active = hits.isEmpty ? -1 : _active.clamp(0, hits.length - 1);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 600,
        maxHeight: MediaQuery.sizeOf(context).height * .68,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: IceSurface(
            radius: 18,
            opacity: .82,
            child: Focus(
              onKeyEvent: (_, event) => _onKey(hits, event),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  height: 56,
                  child: Row(children: [
                    const SizedBox(width: 18),
                    Icon(Icons.search, size: 20, color: palette.flurry),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: const Key('palette-field'),
                        controller: _text,
                        focusNode: _focus,
                        onChanged: _onChanged,
                        cursorColor: palette.glacier,
                        style: TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 17,
                          color: palette.glacier,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Search anime, manga, or a page',
                          hintStyle: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 17,
                            color: palette.flurry,
                          ),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      ),
                    ),
                    if (_searching)
                      SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 1.6, color: palette.flurry),
                      ),
                    const SizedBox(width: 18),
                  ]),
                ),
                Divider(height: 1, color: palette.ice.withValues(alpha: .08)),
                Flexible(
                  child: SingleChildScrollView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < hits.length; i++) ...[
                          if (i == 0 || hits[i].group != hits[i - 1].group)
                            _groupLabel(palette, hits[i].group),
                          _HitRow(
                            key: i == active ? _activeKey : null,
                            hit: hits[i],
                            height: hits[i].picture == null ? 40 : _rowHeight,
                            active: i == active,
                            onHover: () {
                              if (_active != i) setState(() => _active = i);
                            },
                            onTap: () => _run(hits[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _groupLabel(HiemalPalette palette, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 6),
        child: Text(
          text,
          style: TextStyle(
            fontFamily: 'Geist',
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: palette.flurry,
          ),
        ),
      );
}

class _HitRow extends StatelessWidget {
  const _HitRow({
    super.key,
    required this.hit,
    required this.height,
    required this.active,
    required this.onHover,
    required this.onTap,
  });

  final PaletteHit hit;
  final double height;
  final bool active;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      // onHover, not onEnter: rows sliding under a still pointer while the
      // arrow keys scroll must not steal the selection.
      onHover: (_) => onHover(),
      child: Semantics(
        button: true,
        selected: active,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: active ? palette.ice.withValues(alpha: .1) : null,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(children: [
              SizedBox(
                width: 30,
                child: hit.picture == null
                    ? Icon(hit.icon, size: 18, color: palette.lantern)
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: CachedNetworkImage(
                          imageUrl: hit.picture!,
                          width: 28,
                          height: 40,
                          memCacheWidth: 84,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) =>
                              ColoredBox(color: palette.snowbank),
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  hit.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: palette.glacier,
                  ),
                ),
              ),
              if (hit.subtitle.isNotEmpty) ...[
                const SizedBox(width: 12),
                Text(
                  hit.subtitle,
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 12,
                    color: palette.flurry,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
