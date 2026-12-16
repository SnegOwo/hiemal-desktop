import 'dart:async';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/main.dart' show user;
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart' show AuthStatus;
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/util/windows_desktop_helper.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/skeleton.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';

/// Total episode count for a local entry, when one was ever stored.
/// Local entries normally carry no total (recordWatched has no such field),
/// in which case this is null and the popup applies no cap.
int? knownTotalEpisodes(Map<String, dynamic> entry) {
  for (final key in const [
    'totalEpisodes',
    'numEpisodes',
    'num_episodes',
    'total',
  ]) {
    final value = (entry[key] as num?)?.toInt();
    if (value != null && value > 0) return value;
  }
  return null;
}

/// The entry after one "+1 episode" tap: episodes + 1, completed when that
/// reaches a known total, still watching otherwise. Null when already at
/// (or past) a known total — the cap from contenteditwidget's
/// updateEpisodeCount, minus its MAL calls and toasts.
({int episodes, String status})? advanceWatchingEntry(
    Map<String, dynamic> entry) {
  final current = (entry['episodes'] as num?)?.toInt() ?? 0;
  final next = current + 1;
  final total = knownTotalEpisodes(entry);
  if (total != null && next > total) return null;
  final status = (total != null && next == total)
      ? 'completed'
      : (entry['status'] as String?) ?? 'watching';
  return (episodes: next, status: status);
}

/// Genre names as recordWatched stores them (List<String>); older entries
/// may hold maps, so read both shapes the way contenteditwidget does.
List<String>? _entryGenres(Map<String, dynamic> entry) {
  final stored = entry['genres'];
  if (stored is! List) return null;
  return [
    for (final g in stored) g is Map ? '${g['name']}' : '$g',
  ];
}

/// One popup row after the local/MAL merge. [localEntry] is the stored map
/// for local rows (recordWatched rebuilds from it); MAL rows carry the
/// MAL id only and persist through [MalUser.updateMyAnimeListStatus].
class _WatchRow {
  _WatchRow({
    required this.id,
    required this.title,
    required this.picture,
    required this.episodes,
    required this.total,
    required this.isMal,
    this.localEntry,
  });

  final int id;
  final String title;
  final String? picture;
  int episodes;
  final int? total;
  final bool isMal;
  final Map<String, dynamic>? localEntry;
  final GlobalKey rowKey = GlobalKey();

  bool get atCap => total != null && episodes >= total!;
}

int? _intOf(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse('$value');
}

String? _pictureOf(dynamic value) {
  if (value is! String || value.isEmpty || value == 'null') return null;
  return value;
}

/// The tray Mini popup: watching anime with a one-tap +1 episode. Local
/// rows come from [LocalProfileService]; MAL rows merge in from the cached
/// watching list (local wins on a shared id). Esc and window blur hide it
/// back to the tray (blur is handled by the Windows helper's listener).
class ContinueWatchingPopup extends StatefulWidget {
  const ContinueWatchingPopup({super.key});

  @override
  State<ContinueWatchingPopup> createState() => _ContinueWatchingPopupState();
}

class _ContinueWatchingPopupState extends State<ContinueWatchingPopup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  late final Animation<Offset> _slide;

  List<_WatchRow> _rows = [];
  bool _loading = true;
  final Map<int, FocusNode> _focusNodes = {};
  int? _focusedId;
  int? _hoveredId;
  bool _footerHover = false;
  int? _justAddedId;
  int? _undoId;
  Timer? _checkTimer;
  Timer? _undoTimer;

  /// True when MAL is the active library: authenticated and not in the
  /// local-only gate (mirrors the startup gate in notifservice).
  bool get _malConnected {
    if (LocalProfileService.i.useLocal) return false;
    try {
      return user.status == AuthStatus.AUTHENTICATED;
    } catch (_) {
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: HiemalMotion.reduceMotionGlobal
          ? Duration.zero
          : HiemalMotion.sheetSettle,
    );
    final curved =
        CurvedAnimation(parent: _controller, curve: HiemalMotion.air);
    _fade = curved;
    _scale = Tween<double>(begin: 0.94, end: 1).animate(curved);
    _slide = Tween<Offset>(begin: const Offset(6, 10), end: Offset.zero)
        .animate(curved);
    _controller.forward();

    _rows = _localRows();
    _syncFocusNodes();
    if (_malConnected) {
      unawaited(_loadMalRows());
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _checkTimer?.cancel();
    _undoTimer?.cancel();
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    _controller.dispose();
    super.dispose();
  }

  List<_WatchRow> _localRows() {
    final rows = <_WatchRow>[];
    for (final entry in LocalProfileService.i.entriesByStatus('watching')) {
      if (entry['category'] == 'manga') continue;
      final id = _intOf(entry['id']);
      if (id == null) continue;
      rows.add(_WatchRow(
        id: id,
        title: '${entry['title'] ?? 'entry #$id'}',
        picture: _pictureOf(entry['picture']),
        episodes: _intOf(entry['episodes']) ?? 0,
        total: knownTotalEpisodes(entry),
        isMal: false,
        localEntry: entry,
      ));
    }
    return rows;
  }

  Future<void> _loadMalRows() async {
    try {
      final result = await MalUser.getMyContentList(
        category: 'anime',
        status: 'watching',
        limit: 1000,
        fromCache: true,
      );
      final localIds = _rows.map((row) => row.id).toSet();
      final seen = <int>{};
      final merged = [..._rows];
      for (final nodeEntry in result.data ?? []) {
        final node = nodeEntry.content;
        final id = node?.id;
        if (node == null || id == null || localIds.contains(id)) continue;
        if (!seen.add(id)) continue;
        final status = nodeEntry.myListStatus;
        final watched =
            status is MyAnimeListStatus ? (status.numEpisodesWatched ?? 0) : 0;
        final total = node.numEpisodes;
        merged.add(_WatchRow(
          id: id,
          title: node.title ?? 'entry #$id',
          picture: _pictureOf(node.mainPicture?.large) ??
              _pictureOf(node.mainPicture?.medium),
          episodes: watched,
          total: total != null && total > 0 ? total : null,
          isMal: true,
        ));
      }
      if (mounted) {
        setState(() {
          _rows = merged;
          _syncFocusNodes();
        });
      }
    } catch (e) {
      debugPrint('tray popup MAL load failed: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _syncFocusNodes() {
    final ids = _rows.map((row) => row.id).toSet();
    _focusNodes.removeWhere((id, node) {
      final gone = !ids.contains(id);
      if (gone) node.dispose();
      return gone;
    });
    for (final id in ids) {
      _focusNodes.putIfAbsent(id, FocusNode.new);
    }
  }

  /// Persists [episodes] for [row]. Local rows round-trip the stored entry
  /// through recordWatched; MAL rows go through the list-status endpoint.
  /// Returns false when the MAL call fails so the caller can roll back.
  Future<bool> _persist(_WatchRow row, int episodes, String status) async {
    if (row.isMal) {
      final result = await MalUser.updateMyAnimeListStatus(
        row.id,
        numEpisodesWatched: episodes,
        status: status,
      );
      return result != null;
    }
    final entry = row.localEntry;
    await LocalProfileService.i.recordWatched(
      row.id,
      entry?['title'] as String?,
      episodes: episodes,
      status: status,
      score: (entry?['score'] as num?)?.toInt(),
      genres: entry == null ? null : _entryGenres(entry),
      picture: row.picture,
      category: entry?['category'] as String?,
    );
    return true;
  }

  String _statusFor(_WatchRow row, int episodes) =>
      row.total != null && episodes >= row.total! ? 'completed' : 'watching';

  Future<void> _increment(_WatchRow row) async {
    if (row.atCap) return;
    final previous = row.episodes;
    final next = previous + 1;
    setState(() {
      row.episodes = next;
      _justAddedId = row.id;
      _undoId = row.id;
    });
    _checkTimer?.cancel();
    _checkTimer = Timer(const Duration(seconds: 1), () {
      if (mounted && _justAddedId == row.id) {
        setState(() => _justAddedId = null);
      }
    });
    _undoTimer?.cancel();
    _undoTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _undoId == row.id) setState(() => _undoId = null);
    });
    try {
      final saved = await _persist(row, next, _statusFor(row, next));
      if (!saved) throw StateError('MAL update rejected');
    } catch (e) {
      debugPrint('tray popup +1 failed: $e');
      if (mounted) {
        setState(() {
          row.episodes = previous;
          _justAddedId = null;
          _undoId = null;
        });
      }
    }
  }

  Future<void> _undo(_WatchRow row) async {
    final previous = row.episodes - 1;
    if (previous < 0) return;
    _undoTimer?.cancel();
    _checkTimer?.cancel();
    setState(() {
      row.episodes = previous;
      _undoId = null;
      _justAddedId = null;
    });
    try {
      await _persist(row, previous, _statusFor(row, previous));
    } catch (e) {
      debugPrint('tray popup undo failed: $e');
    }
  }

  void _moveFocus(_WatchRow row, int delta) {
    final index = _rows.indexOf(row);
    if (index < 0) return;
    final next = (index + delta).clamp(0, _rows.length - 1);
    _focusNodes[_rows[next].id]?.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _rows[next].rowKey.currentContext;
      if (context != null) {
        Scrollable.ensureVisible(
          context,
          duration: HiemalMotion.micro,
          curve: HiemalMotion.air,
        );
      }
    });
  }

  KeyEventResult _onRowKey(_WatchRow row, KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      if (event is KeyDownEvent || event is KeyRepeatEvent) {
        _moveFocus(row, 1);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      if (event is KeyDownEvent || event is KeyRepeatEvent) {
        _moveFocus(row, -1);
      }
      return KeyEventResult.handled;
    }
    final activates = key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space;
    // Ctrl+Enter belongs to the root shortcut (open full app).
    if (activates &&
        event is KeyDownEvent &&
        !HardwareKeyboard.instance.isControlPressed) {
      unawaited(_increment(row));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    const radius = HiemalShape.tile;
    final sheet = Container(
      decoration: BoxDecoration(
        color: palette.frost.withValues(alpha: .92),
        borderRadius: radius,
        border: Border.all(color: palette.rime, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(palette),
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            color: palette.rime.withValues(alpha: .6),
          ),
          Expanded(child: _body(palette)),
          _footer(palette),
        ],
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          unawaited(WindowsDesktopHelper.hideToTray());
        },
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () {
          unawaited(WindowsDesktopHelper.showFull());
        },
        const SingleActivator(LogicalKeyboardKey.numpadEnter, control: true):
            () {
          unawaited(WindowsDesktopHelper.showFull());
        },
      },
      child: Focus(
        autofocus: true,
        child: RepaintBoundary(
          child: FadeTransition(
            opacity: _fade,
            child: ScaleTransition(
              scale: _scale,
              alignment: Alignment.bottomRight,
              child: AnimatedBuilder(
                animation: _slide,
                child: sheet,
                builder: (context, child) => Transform.translate(
                  offset: _slide.value,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(HiemalPalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Row(
        children: [
          _text(
            'CONTINUE WATCHING',
            _style(palette,
                size: 11,
                weight: FontWeight.w600,
                color: palette.flurry,
                letterSpacing: 1.2),
          ),
          const SizedBox(width: 8),
          if (!_loading && _rows.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(
                color: palette.snowbank,
                borderRadius: HiemalShape.pill,
                border: Border.all(
                    color: palette.rime.withValues(alpha: .7), width: 1),
              ),
              child: _text(
                '${_rows.length}',
                _style(palette, size: 11, weight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
          ],
          const Spacer(),
          _text(
            'Esc to hide',
            _style(palette,
                size: 10.5,
                color: palette.flurry.withValues(alpha: .75),
                letterSpacing: 0.2),
          ),
        ],
      ),
    );
  }

  Widget _body(HiemalPalette palette) {
    if (_loading && _rows.isEmpty) return _skeletonRows(palette);
    if (_rows.isEmpty) return _emptyState(palette);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      itemCount: _rows.length,
      itemBuilder: (context, index) => HiemalStagger(
        index: index,
        child: _row(_rows[index], index, palette),
      ),
    );
  }

  Widget _skeletonRows(HiemalPalette palette) {
    return HiemalSkeletonShimmer(
      ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: palette.drift,
                borderRadius: HiemalShape.tile,
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  HiemalSkeletonBox(width: 44, height: 66, radius: 12),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        HiemalSkeletonLine(width: 170, height: 12),
                        SizedBox(height: 8),
                        HiemalSkeletonLine(width: 64, height: 10),
                      ],
                    ),
                  ),
                  SizedBox(width: 8),
                  HiemalSkeletonBox(width: 36, height: 36, radius: 18),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _emptyState(HiemalPalette palette) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 260),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: HiemalShape.tile,
                  color: palette.snowbank,
                  border: Border.all(color: palette.rime, width: 1),
                ),
                child: Icon(Icons.play_arrow_rounded,
                    size: 22, color: palette.flurry),
              ),
              const SizedBox(height: 12),
              _text(
                'Nothing in progress',
                _style(palette, size: 15, weight: FontWeight.w600),
                align: TextAlign.center,
              ),
              const SizedBox(height: 4),
              _text(
                'Shows appear here when you start watching an episode.',
                _style(palette, size: 12.5, color: palette.flurry),
                align: TextAlign.center,
              ),
              if (!_malConnected) ...[
                const SizedBox(height: 8),
                _text(
                  'Connect MyAnimeList in the full app to sync this list.',
                  _style(palette,
                      size: 11.5, color: palette.flurry.withValues(alpha: .8)),
                  align: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _footer(HiemalPalette palette) {
    final hovered = _footerHover;
    final foreground = hovered ? palette.frost : palette.glacier;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Semantics(
        button: true,
        label: 'Open full app',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) {
            if (!_footerHover) setState(() => _footerHover = true);
          },
          onExit: (_) {
            if (_footerHover) setState(() => _footerHover = false);
          },
          child: GestureDetector(
            onTap: () => unawaited(WindowsDesktopHelper.showFull()),
            child: AnimatedContainer(
              duration: HiemalMotion.micro,
              curve: HiemalMotion.air,
              height: 44,
              decoration: BoxDecoration(
                color: hovered
                    ? palette.glacier
                    : palette.snowbank.withValues(alpha: .55),
                borderRadius: HiemalShape.pill,
                border: Border.all(
                  color: hovered ? palette.glacier : palette.rime,
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _text(
                    'Open full app',
                    _style(palette,
                        size: 13.5, weight: FontWeight.w600, color: foreground),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.arrow_outward, size: 16, color: foreground),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(_WatchRow row, int index, HiemalPalette palette) {
    final focused = _focusedId == row.id;
    final hovered = _hoveredId == row.id;
    final justAdded = _justAddedId == row.id;
    return Focus(
      key: row.rowKey,
      focusNode: _focusNodes[row.id],
      autofocus: index == 0,
      onFocusChange: (hasFocus) {
        // Autofocus can fire during the first build; defer the rebuild.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (hasFocus && _focusedId != row.id) {
            setState(() => _focusedId = row.id);
          } else if (!hasFocus && _focusedId == row.id) {
            setState(() => _focusedId = null);
          }
        });
      },
      onKeyEvent: (_, event) => _onRowKey(row, event),
      child: MouseRegion(
        onEnter: (_) {
          if (_hoveredId != row.id) setState(() => _hoveredId = row.id);
        },
        onExit: (_) {
          if (_hoveredId == row.id) setState(() => _hoveredId = null);
        },
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: AnimatedContainer(
            duration: HiemalMotion.micro,
            curve: HiemalMotion.air,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: hovered ? palette.snowbank : palette.drift,
              borderRadius: HiemalShape.tile,
              border: Border.all(
                color: focused ? palette.rimeStrong : Colors.transparent,
                width: 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _posterThumb(row, palette),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _text(
                        row.title,
                        _style(palette, size: 13.5, weight: FontWeight.w500),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          _epChip(row, palette),
                          if (_undoId == row.id) ...[
                            const SizedBox(width: 4),
                            TextButton(
                              onPressed: () => unawaited(_undo(row)),
                              style: TextButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                minimumSize: const Size(0, 24),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                foregroundColor: palette.glacier,
                              ),
                              child: _text(
                                'Undo',
                                _style(palette,
                                    size: 11.5,
                                    weight: FontWeight.w600,
                                    color: palette.glacier),
                              ),
                            ),
                          ],
                          const SizedBox(width: 8),
                          Expanded(child: _progressHairline(row, palette)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _addButton(row, palette, justAdded),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _epChip(_WatchRow row, HiemalPalette palette) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: palette.snowbank,
        borderRadius: HiemalShape.pill,
        border: Border.all(color: palette.rime.withValues(alpha: .7), width: 1),
      ),
      child: _text(
        row.total != null
            ? 'Ep ${row.episodes}/${row.total}'
            : 'Ep ${row.episodes}',
        _style(palette, size: 11, weight: FontWeight.w600),
      ),
    );
  }

  Widget _addButton(_WatchRow row, HiemalPalette palette, bool justAdded) {
    final done = justAdded || row.atCap;
    return SizedBox(
      width: 36,
      height: 36,
      child: HiemalHover(
        enabled: !row.atCap,
        child: IconButton(
          tooltip: row.atCap ? 'Completed' : 'Next episode',
          onPressed: row.atCap ? null : () => unawaited(_increment(row)),
          icon: Icon(done ? Icons.check : Icons.add, size: 18),
          style: IconButton.styleFrom(
            backgroundColor: justAdded ? palette.glacier : palette.snowbank,
            foregroundColor: justAdded ? palette.frost : palette.glacier,
            disabledBackgroundColor: palette.snowbank,
            disabledForegroundColor: palette.flurry,
            shape: const CircleBorder(),
            padding: EdgeInsets.zero,
          ),
        ),
      ),
    );
  }

  Widget _progressHairline(_WatchRow row, HiemalPalette palette) {
    final total = row.total;
    final fraction =
        total == null ? 1.0 : (row.episodes / total).clamp(0.0, 1.0).toDouble();
    final reduce = HiemalMotion.reduceMotion(context);
    return Container(
      height: 3,
      decoration: BoxDecoration(
        color: palette.rime,
        borderRadius: HiemalShape.pill,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: fraction),
          duration: reduce ? Duration.zero : HiemalMotion.standard,
          curve: HiemalMotion.air,
          builder: (context, value, _) => FractionallySizedBox(
            widthFactor: value.clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(
                color: total == null
                    ? palette.glacier.withValues(alpha: .45)
                    : palette.glacier,
                borderRadius: HiemalShape.pill,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _posterThumb(_WatchRow row, HiemalPalette palette) {
    final radius = BorderRadius.circular(12);
    final placeholder = Container(
      width: 44,
      height: 66,
      color: palette.snowbank,
      child: Icon(Icons.movie_outlined, size: 20, color: palette.flurry),
    );
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        width: 44,
        height: 66,
        child: row.picture == null
            ? placeholder
            : CachedNetworkImage(
                imageUrl: row.picture!,
                width: 44,
                height: 66,
                fit: BoxFit.cover,
                memCacheWidth: 88,
                placeholder: (context, url) => placeholder,
                errorWidget: (context, url, error) => placeholder,
              ),
      ),
    );
  }

  TextStyle _style(
    HiemalPalette palette, {
    double size = 13,
    FontWeight weight = FontWeight.w500,
    Color? color,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: 'Geist',
      fontSize: size,
      fontWeight: weight,
      color: color ?? palette.glacier,
      letterSpacing: letterSpacing,
      // The popup sets no decoration anywhere, but an ancestor/platform
      // underline merged into these styles in the tray window. Pin it off.
      decoration: TextDecoration.none,
      decorationColor: const Color(0x00000000),
    );
  }

  Widget _text(
    String value,
    TextStyle style, {
    TextAlign? align,
    int? maxLines,
    TextOverflow? overflow,
  }) {
    return Text(
      value,
      style: style,
      textAlign: align,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
