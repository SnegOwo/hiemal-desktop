import 'dart:io';

import 'package:hiemal/api/credmal.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/cache/dubinfomanager.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/notifservice.dart';
import 'package:hiemal/screens/homescreen.dart';
import 'package:hiemal/screens/openscreen.dart';
import 'package:hiemal/theme/theme.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/app_scroll_behavior.dart';
import 'package:hiemal/widgets/common/desktop_shortcuts.dart';
import 'package:hiemal/widgets/hiemal/app_frost_overlay.dart';
import 'package:hiemal/update/update_check.dart';
import 'package:hiemal/widgets/hiemal/star_prompt.dart';
import 'package:hiemal/widgets/hiemal/frost_horse_background.dart';
import 'package:hiemal/util/error/error_reporting.dart';
import 'package:hiemal/util/pathutils.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/tray/continue_watching_popup.dart';
import 'package:hiemal/util/linux_desktop_helper.dart';
import 'package:hiemal/util/windows_desktop_helper.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:dal_api/dal_local_api.dart';
import 'package:dal_commons/dal_commons.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_phoenix/flutter_phoenix.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:window_manager/window_manager.dart';

/// Global UserData
late User user;
int androidSDKVersion = 0;
final int homeIndex = 0;
final int forumIndex = 1; // Used for phone navigation
final int socialIndex =
    1; // Used for tablet navigation (combines forums + clubs)
final int userIndex = 2;
final int exploreIndex = 3;
final int phoneProfileIndex = 4; // Used for phone navigation
final int searchIndex = 4; // Used for tablet navigation
final int bookmarksIndex = 5;
final int calendarIndex = 6;
final int profileIndex = 7;
final int settingsIndex = 8;
GlobalKey<ScaffoldMessengerState> messenger = GlobalKey();
final SmoothScrollController _smoothScroll = SmoothScrollController();

/// Restores bundled env entries the override load did not set.
/// dotenv.load clears the whole env first and its parser is
/// first-wins, so a mergeWith map would beat the override file
/// instead of the other way round.
void restoreBundledEnvKeys(Map<String, String> bundled) {
  dotenv.env.addAll(Map<String, String>.fromEntries(
      bundled.entries.where((e) => !dotenv.env.containsKey(e.key))));
}

/// Local API server start, errors logged like the old sequential block.
Future<void> _runLocalApi() async {
  try {
    if (!kIsWeb) await DalLocalApi.i.runApp();
  } catch (e) {
    logDal('Local API could not start: $e');
  }
}

Future<void> _loadAndroidSdk() async {
  final androidInfo = await DeviceInfoPlugin().androidInfo;
  androidSDKVersion = androidInfo.version.sdkInt;
}

void main() async {
  try {
    // Universal Log Config for Hiemal
    dalLogConfig.debugMode = kDebugMode;
    WidgetsFlutterBinding.ensureInitialized();
    await dotenv.load(fileName: 'assets/n8TN5qDG22PAuP50Il');
    // Own MAL app registration wins over the bundled upstream one (whose
    // consent screen says "DailyAL"): put MAL_CLIENT_ID /
    // MAL_CLIENT_SECRET from your own MAL panel app into the gitignored
    // assets/local/env.local. Absent file = bundled fallback, unchanged.
    try {
      final bundled = Map<String, String>.from(dotenv.env);
      await dotenv.load(
        fileName: 'assets/local/env.local',
        isOptional: true,
      );
      restoreBundledEnvKeys(bundled);
    } catch (_) {
      // Empty/unreadable override: load() cleared env before failing,
      // so restore the bundled values.
      await dotenv.load(fileName: 'assets/n8TN5qDG22PAuP50Il');
    }
    Environment.i.malClientId = CredMal.clientId;
    PaintingBinding.instance.imageCache.maximumSizeBytes = 128 * 1024 * 1024;
    ErrorReporting.init();
    // Independent inits run together; the dotenv chain above stays first
    // and awaited. Display mode + notifications defer to post-first-frame.
    await Future.wait([
      StreamUtils.i.init(),
      LocalProfileService.i.load(),
      if (Platform.isLinux) LinuxDesktopHelper.init(),
      if (Platform.isWindows) WindowsDesktopHelper.init(),
      if (Platform.isAndroid) _loadAndroidSdk(),
      // Run the API inside the app: no server hosting is needed.
      _runLocalApi(),
    ]);
  } catch (e) {}

  runApp(Phoenix(child: _buildProvider(null)));
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      await FlutterDisplayMode.setHighRefreshRate();
    } catch (_) {}
    if (kIsWeb || !(Platform.isAndroid || Platform.isLinux)) return;
    try {
      await NotificationService().init();
      final node = await NotificationService().onSelectWhileAsleep();
      final ctx = MyApp.navigatorKey.currentContext;
      if (node != null && ctx != null && ctx.mounted) {
        gotoPage(context: ctx, newPage: OpenScreen(notifNode: node));
      }
    } catch (e) {
      logDal(e);
    }
  });
  Future.delayed(
    const Duration(seconds: 20),
    CacheManager.instance.tidyContentCache,
  );
}

void restartApp(BuildContext context) {
  Phoenix.rebirth(context);
}

MultiProvider _buildProvider(Node? node) {
  return MultiProvider(
    providers: [ChangeNotifierProvider<User?>(create: (_) => null)],
    child: RestartApp(
      child: MyApp(
        notifNode: node,
      ),
    ),
  );
}

class RestartApp extends StatefulWidget {
  RestartApp({required this.child});

  final Widget child;

  static void restartApp(BuildContext context) {
    context.findAncestorStateOfType<_RestartAppState>()!.restartApp();
  }

  @override
  _RestartAppState createState() => _RestartAppState();
}

class _RestartAppState extends State<RestartApp> {
  Key key = UniqueKey();

  void restartApp() {
    setState(() {
      key = UniqueKey();
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: key,
      child: widget.child,
    );
  }
}

/// Root selection: on Windows the tray Mini mode swaps the normal home
/// for the Continue Watching popup. All other platforms are untouched.
class _RootHome extends StatelessWidget {
  final Node? notifNode;

  const _RootHome({this.notifNode});

  @override
  Widget build(BuildContext context) {
    if (!Platform.isWindows) return OpenScreen(notifNode: notifNode);
    return ValueListenableBuilder<WindowsWindowMode>(
      valueListenable: WindowsDesktopHelper.modeNotifier,
      builder: (context, mode, _) => mode == WindowsWindowMode.mini
          ? const ContinueWatchingPopup()
          : OpenScreen(notifNode: notifNode),
    );
  }
}

class MyApp extends StatelessWidget {
  final Node? notifNode;

  const MyApp({Key? key, this.notifNode}) : super(key: key);
  static GlobalKey<NavigatorState> navigatorKey =
      GlobalKey(debugLabel: "Main Navigator");

  @override
  Widget build(BuildContext context) {
    return StateFullFutureWidget<User>(
        future: () async {
          final user = await User.getInstance();
          if (user.pref.showDubStatus) {
            await DubInfoManager().ensureLoaded();
          }
          return user;
        },
        loadingChild: loadingStartup,
        done: (snap) {
          user = snap.data!;
          return DynamicColorBuilder(
              builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
            final colorScheme = currentColorScheme(
                context, lightDynamic, darkDynamic, user.theme.themeMode);
            return MaterialApp(
              debugShowCheckedModeBanner: false,
              navigatorKey: navigatorKey,
              navigatorObservers: [modalRouteTracker],
              scaffoldMessengerKey: messenger,
              home: _RootHome(notifNode: notifNode),
              themeMode: user.theme.themeMode == UserThemeMode.Auto
                  ? ThemeMode.system
                  : (user.theme.themeMode == UserThemeMode.Light
                      ? ThemeMode.light
                      : ThemeMode.dark),
              darkTheme:
                  hiemalThemeData(colorScheme, glass: user.pref.glassEnabled),
              theme:
                  hiemalThemeData(colorScheme, glass: user.pref.glassEnabled),
              scrollBehavior: const AppScrollBehavior(),
              builder: (context, child) {
                // AppFrostOverlay wraps only the content area, so on
                // Windows the frost edges sit below the WindowCaption
                // and never creep over the caption buttons.
                final content = UpdatePrompt(
                  navigatorKey: MyApp.navigatorKey,
                  child: StarPrompt(
                    navigatorKey: MyApp.navigatorKey,
                    child: AppFrostOverlay(
                      child: DesktopShortcuts(
                        child: PrimaryScrollController(
                          controller: _smoothScroll,
                          automaticallyInheritForPlatforms:
                              TargetPlatform.values.toSet(),
                          child: child ?? const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                );
                final isDesktop =
                    Platform.isWindows || Platform.isLinux || Platform.isMacOS;
                if (!isDesktop) return content;
                final palette = colorScheme.brightness == Brightness.dark
                    ? HiemalPalette.dark
                    : HiemalPalette.light;
                if (!Platform.isWindows) {
                  return ColoredBox(
                    color: palette.frost,
                    child: Stack(
                      children: [
                        if (user.pref.snowEnabled)
                          const Positioned.fill(
                            child: IgnorePointer(
                              child: RepaintBoundary(
                                  child: FrostSnowStarsOverlay()),
                            ),
                          ),
                        content,
                      ],
                    ),
                  );
                }
                return ColoredBox(
                  color: palette.frost,
                  child: Stack(
                    children: [
                      if (user.pref.snowEnabled)
                        const Positioned.fill(
                          child: IgnorePointer(
                            child:
                                RepaintBoundary(child: FrostSnowStarsOverlay()),
                          ),
                        ),
                      Column(
                        children: [
                          SizedBox(
                            height: kWindowCaptionHeight,
                            child: WindowCaption(
                              backgroundColor: palette.frost,
                              brightness: colorScheme.brightness,
                              title: Text(
                                'Hiemal',
                                style: TextStyle(
                                    color: palette.glacier, fontSize: 14),
                              ),
                            ),
                          ),
                          Expanded(child: content),
                        ],
                      ),
                    ],
                  ),
                );
              },
              title: 'Hiemal',
              localizationsDelegates: [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
                S.delegate,
              ],
              locale: Locale.fromSubtags(languageCode: "en_US"),
              supportedLocales: S.delegate.supportedLocales,
              onGenerateRoute: (route) {
                // Handle '/'
                if (route.name == '/') {
                  return MaterialPageRoute(
                      builder: (context) => OpenScreen(
                          loadWidget: HomeScreen(pageIndex: 0),
                          notifNode: notifNode));
                }
                var fromExistingScreen = false;
                try {
                  fromExistingScreen =
                      ((route.arguments as List?)?.firstOrNull) ?? false;
                } catch (e) {}
                return MaterialPageRoute(
                  builder: (context) => CFutureBuilder<Widget>(
                    future: DalPathUtils.resolveRoute(
                      route.name,
                      fromExistingScreen: fromExistingScreen,
                    ),
                    done: (snapshot) => snapshot.data!,
                    loadingChild: loadingStartup,
                  ),
                );
              },
            );
          });
        });
  }
}
