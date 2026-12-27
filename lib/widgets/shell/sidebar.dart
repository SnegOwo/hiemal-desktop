import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/side_bar.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/util/watching_now.dart';
import 'package:hiemal/widgets/hiemal/hiemal_logo.dart';
import 'package:hiemal/widgets/hiemal/ice_surface.dart';
import 'package:hiemal/widgets/hiemal/profile_switch_transition.dart';
import 'package:hiemal/widgets/shell/black_ice.dart';
import 'package:hiemal/widgets/shell/finish_card.dart';
import 'package:hiemal/widgets/shell/snow_friend.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:line_icons/line_icons.dart';
import 'package:window_manager/window_manager.dart';

class SidebarItem {
  const SidebarItem(this.index, this.label, this.icon);
  final int index;
  final String label;
  final IconData icon;
}

List<SidebarItem> browseItems() => [
      SidebarItem(homeIndex, S.current.Home, LineIcons.home),
      SidebarItem(exploreIndex, S.current.Explore, LineIcons.compass),
      SidebarItem(searchIndex, S.current.Search, LineIcons.search),
      SidebarItem(calendarIndex, S.current.Calendar, LineIcons.calendar),
      SidebarItem(socialIndex, S.current.Social, LineIcons.users),
    ];

List<SidebarItem> libraryItems() => [
      SidebarItem(userIndex, S.current.List, LineIcons.list),
      SidebarItem(bookmarksIndex, S.current.Bookmarks, LineIcons.bookmark),
    ];

/// The floating sidebar. Every row has a fixed height, so the selection
/// marker is placed by arithmetic and glides between any two rows.
class Sidebar extends StatelessWidget {
  const Sidebar({
    super.key,
    required this.selected,
    required this.collapsed,
    required this.onSelect,
    required this.onToggle,
  });

  final int selected;
  final bool collapsed;
  final ValueChanged<int> onSelect;

  /// Null when the window is too narrow to expand.
  final VoidCallback? onToggle;

  static const double width = 220;
  static const double collapsedWidth = 64;
  static const double inset = 8;

  static const double _header = 52;
  static const double _row = 36;
  static const double _gap = 2;
  static const double _label = 34;
  static const double _watchRow = 52;
  static const double _pad = 8;
  static const double _footer = _pad + _row + 8 + _gap + _row + _pad;

  @override
  Widget build(BuildContext context) {
    final reduce = HiemalMotion.reduceMotion(context);
    final palette = HiemalPalette.of(context);
    final browse = browseItems();
    final library = libraryItems();
    return AnimatedContainer(
      duration: reduce ? Duration.zero : HiemalMotion.slow,
      curve: HiemalMotion.emphasized,
      width: (collapsed ? collapsedWidth : width) - inset,
      margin: const EdgeInsets.fromLTRB(inset, inset, 0, inset),
      child: IceSurface(
        opacity: .95,
        child: ListenableBuilder(
          listenable: SnowFriend.i,
          builder: (context, _) => LayoutBuilder(builder: (context, box) {
            final libraryTop = _header + browse.length * (_row + _gap) + _label;
            final watchTop = libraryTop + library.length * (_row + _gap);
            final footerTop = box.maxHeight - _footer;
            final watchRoom = footerTop - watchTop - _label - 8;
            // The snow friend moves in only when two shows still fit above it.
            final friend = SnowFriend.i.home &&
                watchRoom - SnowFriendHost.height >= _watchRow * 2;
            final watchCount = math.min(
                4,
                ((watchRoom - (friend ? SnowFriendHost.height : 0)) / _watchRow)
                    .floor());

            double? markerTop;
            var markerHeight = _row;
            final b = browse.indexWhere((e) => e.index == selected);
            final l = library.indexWhere((e) => e.index == selected);
            if (b >= 0) {
              markerTop = _header + b * (_row + _gap);
            } else if (l >= 0) {
              markerTop = libraryTop + l * (_row + _gap);
            } else if (selected == profileIndex) {
              markerTop = footerTop + _pad;
              markerHeight = _row + 8;
            } else if (selected == settingsIndex) {
              markerTop = footerTop + _pad + _row + 8 + _gap;
            }

            return Stack(children: [
              if (markerTop != null)
                AnimatedPositioned(
                  key: const Key('sidebar-marker'),
                  duration: reduce ? Duration.zero : HiemalMotion.slow,
                  curve: HiemalMotion.emphasized,
                  left: _pad,
                  right: _pad,
                  top: markerTop,
                  height: markerHeight,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.ice.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(10),
                      border:
                          Border.all(color: palette.ice.withValues(alpha: .08)),
                    ),
                  ),
                ),
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Header(collapsed: collapsed, onToggle: onToggle),
                      for (final item in browse) _nav(item),
                      _SectionLabel('Library', collapsed: collapsed),
                      for (final item in library) _nav(item),
                      if (watchCount > 0)
                        _WatchingList(
                          collapsed: collapsed,
                          count: watchCount,
                          rowHeight: _watchRow,
                        ),
                      const Spacer(),
                      Divider(height: 1, color: palette.rime),
                      const SizedBox(height: _pad - 1),
                      _ProfileRow(
                        height: _row + 8,
                        collapsed: collapsed,
                        selected: selected == profileIndex,
                        onTap: () => onSelect(profileIndex),
                      ),
                      const SizedBox(height: _gap),
                      _NavRow(
                        item: SidebarItem(
                            settingsIndex, S.current.Settings, LineIcons.cog),
                        height: _row,
                        collapsed: collapsed,
                        selected: selected == settingsIndex,
                        onTap: () => onSelect(settingsIndex),
                      ),
                      const SizedBox(height: _pad),
                    ],
                  ),
                ),
              ),
              if (friend)
                const Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  bottom: _footer,
                  child: SnowFriendHost(),
                ),
            ]);
          }),
        ),
      ),
    );
  }

  Widget _nav(SidebarItem item) => Padding(
        padding: const EdgeInsets.only(bottom: _gap),
        child: _NavRow(
          key: ValueKey('sidebar-item-${item.index}'),
          item: item,
          height: _row,
          collapsed: collapsed,
          selected: item.index == selected,
          onTap: () => onSelect(item.index),
        ),
      );
}

class _Header extends StatelessWidget {
  const _Header({required this.collapsed, required this.onToggle});
  final bool collapsed;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final toggle = ChromeButton(
      key: const Key('sidebar-toggle'),
      icon: Icons.view_sidebar_outlined,
      label: collapsed ? 'Show sidebar (Ctrl+B)' : 'Hide sidebar (Ctrl+B)',
      onTap: onToggle,
    );
    return SizedBox(
      height: Sidebar._header,
      child: DragToMoveArea(
        child: collapsed
            ? Center(child: onToggle == null ? const HiemalLogo() : toggle)
            : Row(children: [
                const SizedBox(width: 8),
                const HiemalLogo(size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'hiemal',
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    softWrap: false,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.5,
                      color: palette.glacier,
                    ),
                  ),
                ),
                toggle,
              ]),
      ),
    );
  }
}

/// Small square icon button for window chrome.
class ChromeButton extends StatelessWidget {
  const ChromeButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        hoverColor: palette.ice.withValues(alpha: .08),
        child: SizedBox.square(
          dimension: 32,
          child: Icon(icon, size: 16, color: palette.flurry),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {required this.collapsed});
  final String text;
  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return SizedBox(
      height: Sidebar._label,
      child: collapsed
          ? Center(child: Container(width: 20, height: 1, color: palette.rime))
          : Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 0, 7),
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: palette.flurry,
                  ),
                ),
              ),
            ),
    );
  }
}

/// Icon slot + label. The slot keeps its place as the sidebar narrows, so
/// collapsing only takes the words away.
class _NavRow extends StatefulWidget {
  const _NavRow({
    super.key,
    required this.item,
    required this.height,
    required this.collapsed,
    required this.selected,
    required this.onTap,
  });

  final SidebarItem item;
  final double height;
  final bool collapsed;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavRow> createState() => _NavRowState();
}

class _NavRowState extends State<_NavRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final ink = widget.selected || _hovered ? palette.glacier : palette.lantern;
    return _RowTooltip(
      message: widget.collapsed ? widget.item.label : null,
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: widget.item.label,
        excludeSemantics: true,
        child: InkWell(
          onTap: widget.onTap,
          onHover: (value) => setState(() => _hovered = value),
          borderRadius: BorderRadius.circular(10),
          hoverColor: widget.selected
              ? Colors.transparent
              : palette.ice.withValues(alpha: .05),
          child: SizedBox(
            height: widget.height,
            child: Row(children: [
              SizedBox(
                width: 40,
                child: _Jump(
                  picked: widget.selected,
                  near: _hovered,
                  child: Icon(widget.item.icon, size: 18, color: ink),
                ),
              ),
              Expanded(
                child: AnimatedOpacity(
                  opacity: widget.collapsed ? 0 : 1,
                  duration: HiemalMotion.fast,
                  child: Text(
                    widget.item.label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    style: TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 13.5,
                      fontWeight:
                          widget.selected ? FontWeight.w600 : FontWeight.w500,
                      color: ink,
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Grows a little under the pointer and does a small jump when picked.
class _Jump extends StatelessWidget {
  const _Jump({required this.picked, required this.near, required this.child});
  final bool picked;
  final bool near;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (HiemalMotion.reduceMotion(context)) return child;
    return AnimatedScale(
      scale: near ? 1.14 : 1,
      duration: HiemalMotion.standard,
      curve: Curves.easeOutBack,
      child: TweenAnimationBuilder<double>(
        key: ValueKey(picked),
        tween: Tween(begin: picked ? 0 : 1, end: 1),
        duration: const Duration(milliseconds: 620),
        builder: (context, t, child) {
          final up = math.sin(math.min(1, t * 1.8) * math.pi);
          final wobble = math.sin(t * math.pi * 5) * (1 - t);
          return Transform.translate(
            offset: Offset(0, -6 * up),
            child: Transform.rotate(angle: .3 * wobble, child: child),
          );
        },
        child: child,
      ),
    );
  }
}

class _RowTooltip extends StatelessWidget {
  const _RowTooltip({required this.message, required this.child});
  final String? message;
  final Widget child;

  @override
  Widget build(BuildContext context) => TooltipVisibility(
        visible: message != null,
        child: Tooltip(message: message ?? '', child: child),
      );
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({
    required this.height,
    required this.collapsed,
    required this.selected,
    required this.onTap,
  });

  final double height;
  final bool collapsed;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // user notifies on sign-in/out; the service refetches on the same signal.
    return ListenableBuilder(
      listenable: user,
      builder: (context, _) {
        if (user.status == AuthStatus.AUTHENTICATED) {
          return FutureBuilder<UserProf?>(
            future: UserProfService.i.userProf,
            builder: (context, snap) {
              final picture = snap.data?.picture;
              return _row(
                context,
                snap.data?.name ?? S.current.Profile,
                (picture == null || picture.isEmpty)
                    ? null
                    : ClipOval(
                        child: CachedNetworkImage(
                          imageUrl: picture,
                          width: 26,
                          height: 26,
                          memCacheWidth: 78,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) =>
                              ColoredBox(color: HiemalPalette.of(context).rime),
                        ),
                      ),
              );
            },
          );
        }
        final name =
            (LocalProfileService.i.profile?['name'] as String?)?.trim() ?? '';
        return FutureBuilder<File?>(
          future: LocalProfileService.i.avatarFile(),
          builder: (context, snap) => _row(
            context,
            name.isEmpty ? S.current.Profile : name,
            snap.data == null
                ? null
                : ClipOval(
                    child: Image.file(snap.data!,
                        width: 26, height: 26, fit: BoxFit.cover)),
          ),
        );
      },
    );
  }

  Widget _row(BuildContext context, String name, Widget? avatar) {
    final palette = HiemalPalette.of(context);
    return _RowTooltip(
      message: collapsed ? name : null,
      child: Semantics(
        button: true,
        selected: selected,
        label: name,
        excludeSemantics: true,
        child: InkWell(
          key: const Key('sidebar-profile'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          hoverColor: palette.ice.withValues(alpha: .05),
          child: SizedBox(
            height: height,
            child: Row(children: [
              SizedBox(
                width: 40,
                child: Center(
                  child: avatar ??
                      Icon(Icons.person_outline,
                          size: 20, color: palette.lantern),
                ),
              ),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: palette.glacier,
                  ),
                ),
              ),
              if (!collapsed && user.hasBothAccounts && user.showAccountSwitch)
                ChromeButton(
                  key: const Key('sidebar-switch-account'),
                  icon: Icons.swap_horiz_rounded,
                  label: 'Switch to ${accountName(otherAccount())}',
                  onTap: () => switchProfile(context, otherAccount()),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _WatchingList extends StatelessWidget {
  const _WatchingList({
    required this.collapsed,
    required this.count,
    required this.rowHeight,
  });

  final bool collapsed;
  final int count;
  final double rowHeight;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: WatchingNow.i,
      builder: (context, _) {
        final rows = WatchingNow.i.entries.take(count).toList();
        if (rows.isEmpty) return const SizedBox.shrink();
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionLabel('Watching', collapsed: collapsed),
            for (final entry in rows)
              _WatchingRow(
                key: ValueKey('sidebar-watching-${entry.id}'),
                entry: entry,
                height: rowHeight,
                collapsed: collapsed,
              ),
          ],
        );
      },
    );
  }
}

void openWatchEntry(BuildContext context, WatchEntry entry) => gotoPage(
      context: context,
      newPage: ContentDetailedScreen(
        category: 'anime',
        id: entry.id,
        node: entry.detailNode,
      ),
    );

class _WatchingRow extends StatefulWidget {
  const _WatchingRow({
    super.key,
    required this.entry,
    required this.height,
    required this.collapsed,
  });

  final WatchEntry entry;
  final double height;
  final bool collapsed;

  @override
  State<_WatchingRow> createState() => _WatchingRowState();
}

class _WatchingRowState extends State<_WatchingRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    final entry = widget.entry;
    final picture = entry.picture;
    return _RowTooltip(
      message: widget.collapsed ? entry.title : null,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          onTap: () {
            final nav = MyApp.navigatorKey.currentContext;
            if (nav != null) openWatchEntry(nav, entry);
          },
          borderRadius: BorderRadius.circular(10),
          hoverColor: palette.ice.withValues(alpha: .05),
          child: SizedBox(
            height: widget.height,
            child: Row(children: [
              SizedBox(
                width: 40,
                child: Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: SizedBox(
                      width: 28,
                      height: 40,
                      child: picture == null
                          ? ColoredBox(color: palette.snowbank)
                          : CachedNetworkImage(
                              imageUrl: picture,
                              memCacheWidth: 84,
                              fit: BoxFit.cover,
                              placeholder: (_, __) =>
                                  ColoredBox(color: palette.snowbank),
                              errorWidget: (_, __, ___) =>
                                  ColoredBox(color: palette.snowbank),
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: palette.glacier,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      episodeLabel(entry),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 11,
                        color: palette.flurry,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (!widget.collapsed && _hovered && !entry.atCap)
                ChromeButton(
                  icon: Icons.add,
                  label: 'Watched episode ${entry.episodes + 1}',
                  onTap: () => stepWithNotice(entry),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

String episodeLabel(WatchEntry entry) => entry.total == null
    ? 'Episode ${entry.episodes}'
    : 'Episode ${entry.episodes} of ${entry.total}';

/// +1 with a way back: the notice carries an Undo.
Future<void> stepWithNotice(WatchEntry entry) async {
  final saved = await WatchingNow.i.step(entry);
  final finished = saved && entry.atCap;
  if (finished) IceEffects.i.celebrate();
  if (saved) SnowFriend.i.watched(entry.episodes, finished: finished);
  final nav = MyApp.navigatorKey.currentContext;
  if (finished && nav != null && nav.mounted) {
    messenger.currentState?.hideCurrentSnackBar();
    return showFinishCard(nav, entry, onUndo: () {
      WatchingNow.i.step(entry, -1);
      SnowFriend.i.unwatched();
    });
  }
  final bar = messenger.currentState;
  if (bar == null) return;
  bar
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 5),
      content: Text(finished
          ? 'You finished ${entry.title}.'
          : saved
              ? '${entry.title}: episode ${entry.episodes}'
              : "Couldn't save that episode. Nothing changed."),
      action: finished
          ? SnackBarAction(
              label: 'Rate it',
              onPressed: () {
                final nav = MyApp.navigatorKey.currentContext;
                if (nav != null) openWatchEntry(nav, entry);
              })
          : saved
              ? SnackBarAction(
                  label: 'Undo',
                  onPressed: () {
                    WatchingNow.i.step(entry, -1);
                    SnowFriend.i.unwatched();
                  })
              : null,
    ));
}
