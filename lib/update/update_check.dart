import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Where the desktop updater looks for the latest release.
///
/// The manifest is JSON: `{"version": "0.1.2-alpha", "url": "https://...",
/// "notes": "one line"}`. `version` and `url` are required; `notes` is
/// optional and shown in the update dialog.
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
  });

  final String version;
  final String url;
  final String notes;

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
    return AppUpdate(
      version: version,
      url: url,
      notes: notes is String ? notes : '',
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
    final body = update.notes.isEmpty
        ? 'hiemal ${update.version} is out.'
        : 'hiemal ${update.version} is out.\n${update.notes}';
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Material(
          color: p.frost,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: p.rime),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Update available',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: p.glacier,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 14,
                    color: p.flurry,
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop('open'),
                      child: const Text('Open download'),
                    ),
                    const SizedBox(width: 10),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Later'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
