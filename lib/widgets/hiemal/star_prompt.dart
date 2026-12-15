import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Once-per-install prompt asking the user to star the repo, shown after a
/// delay once the app has been used for a while.
class StarPrompt extends StatefulWidget {
  const StarPrompt({super.key, required this.child, this.navigatorKey});

  final Widget child;
  final GlobalKey<NavigatorState>? navigatorKey;

  static const String _key = 'star_prompt_shown';
  static const Duration delay = Duration(seconds: 300);
  static const String repoUrl = 'https://github.com/SnegOwo/hiemal-desktop';
  static const String issuesUrl = 'https://tally.so/r/9Ndz0K';

  static Future<String?> showNow(BuildContext context) {
    return showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'star',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 340),
      pageBuilder: (context, _, __) => const _StarDialog(),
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

  @override
  State<StarPrompt> createState() => _StarPromptState();
}

class _StarPromptState extends State<StarPrompt> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(StarPrompt.delay, _maybeShow);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _maybeShow() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(StarPrompt._key) ?? false) return;
    if (!mounted) return;
    final ctx = widget.navigatorKey?.currentContext ?? context;
    final result = await StarPrompt.showNow(ctx);
    await prefs.setBool(StarPrompt._key, true);
    if (result == 'issue') {
      await launchUrl(Uri.parse(StarPrompt.issuesUrl),
          mode: LaunchMode.externalApplication);
    } else if (result == 'star') {
      await launchUrl(Uri.parse(StarPrompt.repoUrl),
          mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Future<void> showStarPromptNow(BuildContext context) async {
  final result = await StarPrompt.showNow(context);
  if (result == 'issue') {
    await launchUrl(Uri.parse(StarPrompt.issuesUrl),
        mode: LaunchMode.externalApplication);
  } else if (result == 'star') {
    await launchUrl(Uri.parse(StarPrompt.repoUrl),
        mode: LaunchMode.externalApplication);
  }
}

class _StarDialog extends StatelessWidget {
  const _StarDialog();

  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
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
                Image.asset(
                  'assets/images/frieren_star.png',
                  height: 180,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 16),
                Text(
                  'Enjoying Hiemal?',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: p.glacier,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Star the repo if you like it, or tell us what is broken.',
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
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).pop('star'),
                      icon: const Icon(Icons.star_rounded,
                          color: Color(0xFFFFD54F)),
                      label: const Text('Star the repo'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop('issue'),
                      child: const Text('Report an issue'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(context).pop('close'),
                  child: Text('get away evil pop-up!!',
                      style: TextStyle(fontFamily: 'Geist', color: p.flurry)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
