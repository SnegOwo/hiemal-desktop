import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/ice_surface.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Where the desktop updater looks for the latest release.
///
/// The manifest is JSON: `{"version": "0.1.2-alpha", "url": "https://...",
/// "name": "BLACK ICE", "notes": "one line"}`. `version` and `url` are
/// required; `name` and `notes` are optional and shown in the dialog.
const String updateManifestUrl =
    'https://hiemal.vercel.app/desktop/latest.json';

const String _notifiedVersionKey = 'update_notified_version';
const Duration _manifestTimeout = Duration(seconds: 8);

/// One release from the update manifest.
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.url,
    this.notes = '',
    this.name = '',
  });

  final String version;
  final String url;
  final String notes;
  final String name;

  /// Returns null unless [json] carries non-empty `version` and `url`.
  static AppUpdate? fromJson(Map<String, dynamic> json) {
    final version = json['version'];
    final url = json['url'];
    if (version is! String ||
        version.isEmpty ||
        url is! String ||
        url.isEmpty) {
      return null;
    }
    final notes = json['notes'];
    final name = json['name'];
    return AppUpdate(
      version: version,
      url: url,
      notes: notes is String ? notes : '',
      name: name is String ? name : '',
    );
  }
}

/// Fetches the update manifest, or null when it is unreachable or malformed.
Future<AppUpdate?> fetchAppUpdate({http.Client? client}) async {
  final httpClient = client ?? http.Client();
  try {
    final response = await httpClient
        .get(Uri.parse(updateManifestUrl))
        .timeout(_manifestTimeout);
    if (response.statusCode != 200) return null;
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return null;
    return AppUpdate.fromJson(decoded);
  } catch (_) {
    return null;
  } finally {
    if (client == null) httpClient.close();
  }
}

/// Compares dotted numeric versions; a `-suffix` is ignored and missing
/// segments count as 0.
bool isNewerVersion(String latest, String current) {
  List<int> parts(String version) => version
      .split('-')
      .first
      .split('.')
      .map((part) => int.tryParse(part.trim()) ?? 0)
      .toList();

  final a = parts(latest);
  final b = parts(current);
  for (var i = 0; i < a.length || i < b.length; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

/// Checks the manifest and, when something newer is out, offers the download.
///
/// [manual] (from the settings button) always reports the outcome and always
/// shows the dialog; the background check stays quiet and shows the dialog
/// once per version.
Future<void> checkForUpdates(
  BuildContext context, {
  bool manual = false,
  http.Client? client,
}) async {
  final current = (await PackageInfo.fromPlatform()).version;
  final update = await fetchAppUpdate(client: client);
  if (!context.mounted) return;

  if (update == null) {
    if (manual) {
      _showSnack(context, "Couldn't check for updates.");
    }
    return;
  }

  if (!isNewerVersion(update.version, current)) {
    if (manual) {
      _showSnack(context, "You're up to date (v$current).");
    }
    return;
  }

  final prefs = await SharedPreferences.getInstance();
  if (!context.mounted) return;
  if (!manual && prefs.getString(_notifiedVersionKey) == update.version) {
    return;
  }

  final result = await _showUpdateDialog(context, update);
  await prefs.setString(_notifiedVersionKey, update.version);
  if (result == 'open') {
    await launchUrl(Uri.parse(update.url),
        mode: LaunchMode.externalApplication);
  }
}

void _showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));
}

Future<String?> _showUpdateDialog(BuildContext context, AppUpdate update) {
  return showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'update',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 340),
    pageBuilder: (context, _, __) => _UpdateDialog(update: update),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.9, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Fires a quiet update check shortly after the app starts.
class UpdatePrompt extends StatefulWidget {
  const UpdatePrompt({super.key, required this.child, this.navigatorKey});

  final Widget child;
  final GlobalKey<NavigatorState>? navigatorKey;

  static const Duration delay = Duration(seconds: 15);

  @override
  State<UpdatePrompt> createState() => _UpdatePromptState();
}

class _UpdatePromptState extends State<UpdatePrompt> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(UpdatePrompt.delay, _check);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    if (!mounted) return;
    final ctx = widget.navigatorKey?.currentContext ?? context;
    await checkForUpdates(ctx);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog({required this.update});

  final AppUpdate update;

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final named = update.name.isNotEmpty;
    final body = TextStyle(
        fontFamily: 'Geist', fontSize: 14, height: 1.5, color: p.lantern);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: IceSurface(
          radius: 22,
          opacity: 1,
          child: Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('A new Hiemal is out', style: body),
                  const SizedBox(height: 6),
                  Text(
                    named ? update.name : update.version,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 34,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1,
                      color: p.glacier,
                    ),
                  ),
                  if (named)
                    Text(update.version,
                        style: body.copyWith(color: p.flurry)),
                  if (update.notes.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 240),
                      child: SingleChildScrollView(
                          child: Text(update.notes, style: body)),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Row(children: [
                    FilledButton(
                      autofocus: true,
                      onPressed: () => Navigator.of(context).pop('open'),
                      child: const Text('Open download'),
                    ),
                    const SizedBox(width: 10),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Later'),
                    ),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}