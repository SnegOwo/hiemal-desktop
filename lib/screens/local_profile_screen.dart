import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal/api/auth/auth.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/screens/contentdetailedscreen.dart';
import 'package:hiemal/screens/generalsearchscreen.dart';
import 'package:hiemal/pages/settings_page.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/widgets/hiemal/fade_strip.dart';
import 'package:hiemal/widgets/hiemal/frost_horse_background.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/widgets/user/stats_screen.dart';

/// Shown instead of the MAL profile when the user picked the private path.
class LocalProfileScreen extends StatefulWidget {
  /// Center nav tab: only the status-grouped entry lists, no profile card.
  final bool listOnly;

  /// Test seam for the connect row; defaults to the real MAL sign-in.
  final VoidCallback? onConnectTap;
  const LocalProfileScreen({super.key, this.listOnly = false, this.onConnectTap});

  @override
  State<LocalProfileScreen> createState() => _LocalProfileScreenState();
}

class _LocalProfileScreenState extends State<LocalProfileScreen> {
  final service = LocalProfileService.i;
  File? _avatar;
  Map<String, int> _counts = {};
  LocalStats? _stats;
  String _selectedStatus = 'watching';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // Sync stats first: the screen must render even if storage is unavailable.
    _counts = service.statusCounts();
    _stats = service.stats();
    final present = service.presentStatuses();
    if (!present.contains(_selectedStatus)) {
      _selectedStatus = present.isEmpty ? 'watching' : present.first;
    }
    if (mounted) setState(() {});
    try {
      _avatar = await service.avatarFile();
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _pickPhoto() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    await service.setPicture(picked.path);
    final avatar = await service.avatarFile();
    // The ticket reuses avatar.<ext>, so drop the old cached bytes.
    if (avatar != null) await FileImage(avatar).evict();
    await _load();
  }

  Future<void> _rename() async {
    final controller =
        TextEditingController(text: '${service.profile?['name'] ?? ''}');
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('your name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('save'),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      await service.rename(name);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = HiemalPalette.of(context);
    final rawName = '${service.profile?['name'] ?? ''}'.trim();
    final name = rawName.isEmpty ? 'you' : rawName;
    final joined = '${service.profile?['createdAt'] ?? ''}'.split('T').first;
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;

    if (widget.listOnly) {
      return Scaffold(
        backgroundColor: isDesktop ? Colors.transparent : scheme.frost,
        appBar: AppBar(automaticallyImplyLeading: !ShellScope.of(context), title: Text('your lists')),
        body: service.watched.isEmpty
            ? LayoutBuilder(
                builder: (context, constraints) {
                  final pad = constraints.maxWidth < 720 ? 20.0 : 32.0;
                  return Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.all(pad),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: Container(
                          constraints:
                              const BoxConstraints(minHeight: 340),
                          padding: EdgeInsets.all(pad),
                          decoration: BoxDecoration(
                            color: scheme.snowbank.withValues(alpha: 0.78),
                            borderRadius: HiemalShape.card,
                            border: Border.all(color: scheme.rime),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.list_alt_rounded,
                                  size: 40, color: scheme.flurry),
                              const SizedBox(height: 16),
                              Text(
                                'Start your winter watchlist',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.glacier,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Track the anime and manga you watch on this device.\nSearch to add your first title.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'Geist',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                  color: scheme.flurry,
                                ),
                              ),
                              const SizedBox(height: 24),
                              HiemalPressable(
                                borderRadius: HiemalShape.pill,
                                onTap: () => gotoPage(
                                  context: context,
                                  newPage: const GeneralSearchScreen(
                                      autoFocus: false),
                                ),
                                child: Container(
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 24),
                                  decoration: BoxDecoration(
                                    color: scheme.glacier,
                                    borderRadius: HiemalShape.pill,
                                  ),
                                  child: Center(
                                    widthFactor: 1,
                                    child: Text(
                                      'Search anime',
                                      style: TextStyle(
                                        fontFamily: 'Geist',
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.frost,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              )
            : Stack(
                children: [
                  ListView(
                    padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
                    children: [
                      _statusTabs(scheme),
                      const SizedBox(height: 10),
                      ..._entryRows(scheme),
                    ],
                  ),
                  const HiemalBelowBarFade(
                      top: 0, height: HiemalFadeStrip.profileTail),
                ],
              ),
      );
    }

    return Scaffold(
      backgroundColor: isDesktop ? Colors.transparent : scheme.frost,
      appBar: AppBar(
        automaticallyImplyLeading: !ShellScope.of(context),
        title: Text('hiemal'),
        actions: [
          IconButton(
            tooltip: 'settings',
            icon: const Icon(Icons.settings_rounded),
            onPressed: () =>
                gotoPage(context: context, newPage: SettingsPage()),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Wide (desktop) only: center content at 760dp and drift snow
          // behind it. Phone widths keep the exact 18dp padding/no overlay.
          final wide = constraints.maxWidth >= 720;
          final sidePad = wide && constraints.maxWidth > 796
              ? (constraints.maxWidth - 760) / 2
              : 18.0;
          return Stack(
            children: [
              if (wide)
                const Positioned.fill(
                  child: RepaintBoundary(child: FrostSnowStarsOverlay()),
                ),
              ListView(
                padding: EdgeInsets.fromLTRB(sidePad, 6, sidePad, 28),
        children: [
          HiemalStagger(
            index: 0,
            child: _TicketCard(
              name: name,
              avatar: _avatar,
              avatarIcon: _avatarIcon(service.avatarKey),
              joined: joined,
              onPhoto: _pickPhoto,
            ),
          ),
          const SizedBox(height: 14),
          HiemalStagger(
            index: 1,
            child: _ConnectMalRow(
              label: S.current.intro_connect_mal,
              subtext: Localizations.localeOf(context).languageCode == 'fr'
                  ? 'synchronise ta liste locale avec myanimelist'
                  : 'syncs your local list to MyAnimeList',
              onTap: widget.onConnectTap ?? MalAuth.handleSignIn,
            ),
          ),
          const SizedBox(height: 8),
          HiemalStagger(
              index: 1,
              child: _ActionRow(
                icon: Icons.settings_rounded,
                label: 'settings',
                onTap: () =>
                    gotoPage(context: context, newPage: SettingsPage()),
              )),
          const SizedBox(height: 22),
          Text('your stuff',
              style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: scheme.flurry,
              )),
          const SizedBox(height: 10),
          HiemalStagger(
              index: 1,
              child: ProfileStatsCard(rows: [
                (
                  ProfileStat('watched', '${service.watchedCount}',
                      hint: 'all time'),
                  ProfileStat('completed', '${_counts['completed'] ?? 0}',
                      hint: 'nice')
                ),
                (
                  ProfileStat('watching', '${_counts['watching'] ?? 0}',
                      hint: 'right now'),
                  ProfileStat('planned', '${_counts['plan_to_watch'] ?? 0}',
                      hint: 'later')
                ),
                (
                  ProfileStat(
                      'mean score',
                      _stats?.meanScore?.toStringAsFixed(1) ?? '?',
                      hint: 'your scores'),
                  ProfileStat('episodes', '${_stats?.totalEpisodes ?? 0}',
                      hint: 'so far')
                ),
              ])),
          if ((_stats?.genreCounts.length ?? 0) > 0) ...[
            const SizedBox(height: 10),
            Text(
              'top genres: ${_stats!.genreCounts.keys.take(5).join(', ')}',
              style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: scheme.flurry,
              ),
            ),
          ],
          const SizedBox(height: 22),
          HiemalStagger(
              index: 2,
              child: _ActionRow(
                icon: Icons.photo_camera_rounded,
                label: 'change photo',
                onTap: _pickPhoto,
              )),
          HiemalStagger(
              index: 3,
              child: _ActionRow(
                icon: Icons.edit_rounded,
                label: 'change name',
                onTap: _rename,
              )),
          HiemalStagger(
              index: 4,
              child: _ActionRow(
                icon: Icons.ios_share_rounded,
                label: 'export my data',
                onTap: () => service.export(),
              )),
          const SizedBox(height: 22),
          Text('your lists',
              style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: scheme.flurry,
              )),
          const SizedBox(height: 10),
          _statusTabs(scheme),
          const SizedBox(height: 10),
          ..._entryRows(scheme),
          const SizedBox(height: 14),
          Text(
            'local profile — friends, clubs and MAL sync need a MyAnimeList account, so they stay off here. everything below lives only on this device',
            style: TextStyle(
              fontFamily: 'Geist',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: scheme.flurry,
            ),
          ),
        ],
          ),
          const HiemalBelowBarFade(
              top: 0, height: HiemalFadeStrip.profileTail),
            ],
          );
        },
      ),
    );
  }

  IconData _avatarIcon(String? key) {
    switch (key) {
      case 'snow':
        return Icons.ac_unit_rounded;
      case 'penguin':
        return Icons.pets_rounded;
      case 'star':
        return Icons.star_rounded;
      default:
        return Icons.person_rounded;
    }
  }

  Widget _statusTabs(HiemalPalette scheme) {
    final statuses = service.presentStatuses();
    if (statuses.isEmpty) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final status in statuses)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: HiemalPressable(
                borderRadius: HiemalShape.pill,
                onTap: () => setState(() => _selectedStatus = status),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: status == _selectedStatus
                        ? scheme.snowbank
                        : scheme.drift,
                    borderRadius: HiemalShape.pill,
                    border: Border.all(color: scheme.rime),
                  ),
                  child: Text(
                    '$status · ${_counts[status] ?? 0}',
                    style: TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 13,
                      fontWeight: status == _selectedStatus
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: scheme.glacier,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _entryRows(HiemalPalette scheme) {
    final entries = service.entriesByStatus(_selectedStatus);
    final style = TextStyle(
      fontFamily: 'Geist',
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: scheme.glacier,
    );
    if (entries.isEmpty) {
      return [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          decoration: BoxDecoration(
            color: scheme.drift,
            borderRadius: HiemalShape.tile,
            border: Border.all(color: scheme.rime),
          ),
          child: Row(
            children: [
              Icon(Icons.movie_outlined, size: 20, color: scheme.flurry),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'nothing here yet — entries you track on this device will show up here',
                  style: style.copyWith(color: scheme.flurry, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ];
    }
    return [
      for (final entry in entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: HiemalPressable(
            borderRadius: HiemalShape.tile,
            onTap: () => _openEntry(entry),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.drift,
                borderRadius: HiemalShape.tile,
              ),
              child: Row(
                children: [
                  _posterThumb(entry, scheme),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${entry['title'] ?? 'entry #${entry['id'] ?? ''}'}',
                          style: style,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            if ((entry['episodes'] as num?) != null)
                              '${entry['episodes']} eps',
                            if (((entry['score'] as num?)?.toInt() ?? 0) > 0)
                              'score ${entry['score']}',
                            if (entry['status'] != null)
                              '${entry['status']}'.replaceAll('_', ' '),
                          ].join(' · '),
                          style:
                              style.copyWith(color: scheme.flurry, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  Widget _posterThumb(Map<String, dynamic> entry, HiemalPalette scheme) {
    final picture = entry['picture'] as String?;
    final radius = BorderRadius.circular(12);
    final placeholder = Container(
      width: 56,
      height: 72,
      color: scheme.drift,
      child: Icon(Icons.movie_outlined, size: 22, color: scheme.flurry),
    );
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        width: 56,
        height: 72,
        child: (picture == null || picture.isEmpty || picture == 'null')
            ? placeholder
            : CachedNetworkImage(
                imageUrl: picture,
                width: 56,
                height: 72,
                fit: BoxFit.cover,
                memCacheWidth: 112,
                placeholder: (context, url) => placeholder,
                errorWidget: (context, url, error) => placeholder,
              ),
      ),
    );
  }

  void _openEntry(Map<String, dynamic> entry) {
    final id = (entry['id'] as num?)?.toInt();
    if (id == null) return;
    final picture = entry['picture'] as String?;
    gotoPage(
      context: context,
      newPage: ContentDetailedScreen(
        category: '${entry['category'] ?? 'anime'}',
        id: id,
        node: Node(
          id: id,
          title: entry['title'] as String?,
          mainPicture: (picture != null && picture.isNotEmpty)
              ? Picture(medium: picture, large: picture)
              : null,
        ),
      ),
    );
  }
}

/// Connect-MAL entry under the ticket card: same sync icon as onboarding.
class _ConnectMalRow extends StatelessWidget {
  final String label;
  final String subtext;
  final VoidCallback onTap;
  const _ConnectMalRow(
      {required this.label, required this.subtext, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = HiemalPalette.of(context);
    return HiemalPressable(
      borderRadius: HiemalShape.pill,
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.drift,
          borderRadius: HiemalShape.pill,
          border: Border.all(color: scheme.rimeStrong),
        ),
        child: Row(
          children: [
            Icon(Icons.sync_rounded, size: 20, color: scheme.glacier),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: scheme.glacier,
                      )),
                  Text(subtext,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: scheme.flurry,
                      )),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: scheme.flurry),
          ],
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionRow(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = HiemalPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: scheme.drift,
        borderRadius: HiemalShape.tile,
        clipBehavior: Clip.antiAlias,
        child: HiemalPressable(
          borderRadius: HiemalShape.tile,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: scheme.snowbank,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 16, color: scheme.glacier),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(label,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: scheme.glacier,
                      )),
                ),
                Icon(Icons.chevron_right_rounded, color: scheme.flurry),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The local profile as a ticket stub: serrated edge, vertical label,
/// oversized watermark and a big name.
class _TicketCard extends StatelessWidget {
  final String name;
  final File? avatar;
  final IconData avatarIcon;
  final String joined;
  final VoidCallback onPhoto;

  const _TicketCard({
    required this.name,
    required this.avatar,
    required this.avatarIcon,
    required this.joined,
    required this.onPhoto,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = HiemalPalette.of(context);
    // Wide screens: cap ticket height. A pure 1.55 aspect ratio at desktop
    // width grew a viewport-tall card, and the Spacer below pushed the
    // avatar/name under the fold. Phone widths keep width/1.55.
    return LayoutBuilder(
      builder: (context, constraints) {
        final height =
            (constraints.maxWidth / 1.55).clamp(200.0, 260.0).toDouble();
        return SizedBox(
          height: height,
          child: CustomPaint(
        painter: _TicketPainter(
          surface: scheme.drift,
          line: scheme.rime,
          background: scheme.frost,
        ),
        child: ClipRRect(
          borderRadius: HiemalShape.card,
          child: Stack(
            children: [
              Positioned(
                left: -10,
                bottom: -40,
                child: Text(
                  'h',
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 180,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    color: scheme.glacier.withValues(alpha: 0.04),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 66, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('local profile',
                        style: TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.4,
                          color: scheme.flurry,
                        )),
                    const Spacer(),
                    HiemalPressable(
                      onTap: onPhoto,
                      child: Container(
                        width: 74,
                        height: 74,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: scheme.snowbank,
                          border: Border.all(color: scheme.rime, width: 1.5),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: avatar != null
                            ? Image.file(avatar!, fit: BoxFit.cover)
                            : Icon(avatarIcon,
                                size: 34, color: scheme.glacier),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: scheme.glacier,
                        )),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text('USR #LOCAL',
                            style: TextStyle(
                              fontFamily: 'Geist',
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: scheme.flurry,
                            )),
                        if (joined.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Text(joined,
                              style: TextStyle(
                                fontFamily: 'Geist',
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: scheme.flurry,
                              )),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Positioned(
                right: 6,
                top: 0,
                bottom: 0,
                child: Center(
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: Text('HIEMAL',
                        style: TextStyle(
                          fontFamily: 'Geist',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 5,
                          color: scheme.flurry,
                        )),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
        );
      },
    );
  }
}

class _TicketPainter extends CustomPainter {
  final Color surface;
  final Color line;
  final Color background;
  _TicketPainter(
      {required this.surface, required this.line, required this.background});

  @override
  void paint(Canvas canvas, Size size) {
    final card = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(HiemalShape.radiusCard),
    );
    canvas.drawRRect(card, Paint()..color = surface);

    final x = size.width - 52;
    final dash = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (double y = 18; y < size.height - 18; y += 9) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 4), dash);
    }

    final notch = Paint()..color = background;
    canvas.drawCircle(Offset(x, 0), 10, notch);
    canvas.drawCircle(Offset(x, size.height), 10, notch);
  }

  @override
  bool shouldRepaint(_TicketPainter oldDelegate) =>
      oldDelegate.surface != surface ||
      oldDelegate.line != line ||
      oldDelegate.background != background;
}
