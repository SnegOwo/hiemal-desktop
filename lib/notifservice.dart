import 'package:hiemal/util/episode_alert_planner.dart';
import 'package:hiemal/util/upcoming_releases.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:async';

import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/openscreen.dart';
import 'package:hiemal/widgets/user/contentlistwidget.dart';
import 'package:hiemal/util/linux_desktop_helper.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationChannel {
  final String channelName;
  final String channelId;
  final String channelDescription;
  NotificationChannel._({
    required this.channelName,
    required this.channelId,
    required this.channelDescription,
  });
  static NotificationChannel planToWatch() {
    return NotificationChannel._(
      channelName: 'PlanToWatch List Anime',
      channelId: 'PlanToWatch',
      channelDescription: S.current.PlanToWatchDesc,
    );
  }

  static NotificationChannel watching() {
    return NotificationChannel._(
      channelName: 'Watching List Anime',
      channelId: 'Watching',
      channelDescription: S.current.WatchingDesc,
    );
  }
}

class NotificationService {
  static final NotificationService _notificationService =
      NotificationService._internal();
  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  factory NotificationService() {
    return _notificationService;
  }

  NotificationService._internal();

  final _weekMap = {
    "monday": 1,
    "tuesday": 2,
    "wednesday": 3,
    "thursday": 4,
    "friday": 5,
    "saturday": 6,
    "sunday": 7,
  };

  Future<void> init() async {
    final AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('ic_stat_name');

    tz.initializeTimeZones();

    final InitializationSettings initializationSettings =
        InitializationSettings(
            android: initializationSettingsAndroid,
            iOS: null,
            macOS: null,
            linux: LinuxInitializationSettings(defaultActionName: 'Open'));

    await flutterLocalNotificationsPlugin.initialize(
      settings: initializationSettings,
      onDidReceiveBackgroundNotificationResponse:
          onDidReceiveBackgroundNotificationResponse,
      onDidReceiveNotificationResponse: onDidReceiveNotificationResponse,
    );
  }

  Future<Node?> onSelectWhileAsleep() async {
    try {
      var details = await NotificationService()
          .flutterLocalNotificationsPlugin
          .getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp ?? false) {
        logHiemal('Notif launched hiemal');
        final payload =
            jsonDecode(details?.notificationResponse?.payload ?? '{}');
        // Digest tap: sentinel id -1 opens the watching list (homescreen).
        if (payload is Map && payload['hiemal_digest'] == true) {
          return Node(id: -1);
        }
        Node _node = Node.fromJson(payload);
        logHiemal(_node.toJson());
        if (_node.id != null) {
          return _node;
        }
      } else {
        logHiemal('auto hiemal');
      }
    } catch (e) {
      logHiemal(e);
    }

    return null;
  }

  static void selectNotification(String? payload) async {
    try {
      final decoded = jsonDecode(payload ?? '{}');
      if (decoded is Map && decoded['hiemal_digest'] == true) {
        gotoPage(
            context: MyApp.navigatorKey.currentContext!,
            newPage: OpenScreen(notifNode: Node(id: -1)));
        return;
      }
      Node _node = Node.fromJson(decoded);

      if (_node != null) {
        logHiemal("--> payload works");
        if (Platform.isLinux) {
          await windowManager.show();
          await windowManager.focus();
        }
        gotoPage(
            context: MyApp.navigatorKey.currentContext!,
            newPage: OpenScreen(notifNode: _node));
      } else {
        logHiemal("--> null payload $_node");
      }
    } catch (e) {
      logHiemal("--> payload error $e");
    }
  }

  static const _plannedIdsKey = 'hiemalPlannedNotifIds';
  static const _episodeGroupKey = 'hiemal_new_episodes';

  Future<void> cancelAllEpisodeNotifications() async {
    if (Platform.isLinux) return;
    try {
      await flutterLocalNotificationsPlugin.cancelAll();
      await CacheManager.instance.setValue(_plannedIdsKey, '');
      await CacheManager.instance
          .setValue('episodeAlertScheduledIds', '');
    } catch (e) {
      logHiemal(e);
    }
  }

  /// Watching-anime new-episode alerts only. Structured LiveChart
  /// next-airing (timestamp+episode) wins; MAL broadcast (Asia/Tokyo)
  /// is the fallback. Horizon 7 days; anti-spam shaping lives in
  /// planNewEpisodeNotifications. Safe to call on every app start.
  void scheduledNotifcation() async {
    const scheduledIdsKey = 'episodeAlertScheduledIds';
    var nowDate = DateTime.now();
    await _clearLegacyRepeatingAlerts();
    if (!user.pref.notifPref.onWatchingListUpdated) {
      await cancelAllEpisodeNotifications();
      return;
    }
    // Disk first (no network): a cold-start disk-only local profile must
    // register as local before any MAL fetch is considered.
    await LocalProfileService.i.load();
    // Local-only mode with nothing watched: zero network on startup
    // (cold-start guarantee), and never hit MAL in local mode.
    final localOnly = LocalProfileService.i.useLocal;
    if (localOnly &&
        LocalProfileService.i
            .entriesByStatus('watching')
            .where((e) => e['category'] != 'manga')
            .isEmpty) {
      return;
    }
    Map<int, ScheduleData> scheduleData = {};
    try {
      scheduleData = await HiemalApi.i.scheduleForMalIds;
    } catch (e) {
      logHiemal(e);
    }
    final nodeById = <int, Node>{};
    final localIds = <int>{};
    var loadedAny = false;
    if (!localOnly) {
      try {
        final result = await MalUser.getMyContentList(
            category: 'anime',
            status: 'watching',
            limit: 1000,
            fromCache: true);
        loadedAny = true;
        for (final e in (result.data ?? [])) {
          final node = e.content;
          if (node is Node && node.id != null) {
            node.title = getNodeTitle(node);
            nodeById[node.id!] = node;
          }
        }
      } catch (e) {
        logHiemal(e);
      }
    }
    if (LocalProfileService.i.hasProfile) loadedAny = true;
    for (final entry in LocalProfileService.i.entriesByStatus('watching')) {
      if (entry['category'] == 'manga') continue;
      final id = int.tryParse('${entry['id']}');
      if (id == null || nodeById.containsKey(id)) continue;
      localIds.add(id);
      nodeById[id] = Node(
        id: id,
        title: entry['title'] as String?,
        nodeCategory: 'anime',
        mainPicture: entry['picture'] != null
            ? Picture(large: '${entry['picture']}')
            : null,
      );
    }
    // Transient failure of every source: keep OS-scheduled alerts.
    if (!loadedAny) return;

    final upcoming = await buildUpcomingReleases(
      nodes: nodeById.values,
      scheduleById: scheduleData,
      now: nowDate,
      // shortcut: local mode skips the per-title broadcast fetch at startup
      // (LiveChart schedule still applies); upgrade if local broadcast-only
      // alerts are ever requested.
      broadcastForMissing: localOnly
          ? null
          : (id) async {
              if (!localIds.contains(id)) return null;
              try {
                final detailed = await MalApi.getAnimeDetails(id,
                    fields: ['broadcast', 'title'], fromCache: true);
                return detailed.broadcast;
              } catch (e) {
                logHiemal(e);
                return null;
              }
            },
    );
    final releases = upcoming
        .map((r) => EpisodeRelease(
              animeId: r.node.id!,
              title: r.node.title!,
              airTime: r.airTime,
              episode: r.episode,
            ))
        .toList();
    final planned = planNewEpisodeNotifications(releases, now: nowDate);
    final newIds = <int>{};
    for (final p in planned) {
      newIds.add(p.id);
      await _schedulePlanned(p, nodeById);
    }

    // Cancel stale planned ids (titles left watching / rescheduled), and
    // one-time legacy ids from the pre-planner scheme.
    final previousPlanned =
        ((await CacheManager.instance.getValue(_plannedIdsKey)) ?? '')
            .split(',')
            .map(int.tryParse)
            .whereType<int>()
            .toSet();
    if (!Platform.isLinux) {
      for (final id in previousPlanned.difference(newIds)) {
        try {
          await flutterLocalNotificationsPlugin.cancel(id: id);
        } catch (e) {
          logHiemal(e);
        }
      }
      const v3Key = 'episodeAlertsV3';
      if (await CacheManager.instance.getValue(v3Key) == null) {
        final previousTitles =
            ((await CacheManager.instance.getValue(scheduledIdsKey)) ?? '')
                .split(',')
                .map(int.tryParse)
                .whereType<int>()
                .toSet();
        for (final id in previousTitles) {
          await _cancelAlertsFor(id);
        }
        await CacheManager.instance.setValue(v3Key, '1');
      }
    }
    await CacheManager.instance.setValue(_plannedIdsKey, newIds.join(','));
    await CacheManager.instance.setValue(
        scheduledIdsKey, nodeById.keys.join(','));

    user.pref.notifPref.daySubscribed = nowDate;
    user.setIntance();
  }

  Future<void> _schedulePlanned(
      PlannedNotification planned, Map<int, Node> nodeById) async {
    final payload = planned.isDigest
        ? jsonEncode({'hiemal_digest': true})
        : jsonEncode({
            ...?nodeById[planned.releases.first.animeId]?.toJson(),
            'nodeCategory': 'anime',
          });
    try {
      if (Platform.isLinux) {
        final delay = planned.date.difference(DateTime.now());
        if (delay.isNegative) return;
        Timer(delay, () async {
          if (LinuxDesktopHelper.hasLibNotify) {
            await flutterLocalNotificationsPlugin.show(
              id: planned.id,
              title: planned.title,
              body: planned.body,
              notificationDetails: NotificationDetails(
                linux: LinuxNotificationDetails(
                  urgency: LinuxNotificationUrgency.normal,
                  icon: LinuxDesktopHelper.appIconPath != null
                      ? FilePathLinuxIcon(LinuxDesktopHelper.appIconPath!)
                      : null,
                ),
              ),
              payload: payload,
            );
          } else {
            showToast('${planned.title}\n${planned.body}');
          }
        });
        return;
      }
      await flutterLocalNotificationsPlugin.zonedSchedule(
        id: planned.id,
        title: planned.title,
        body: planned.body,
        scheduledDate: tz.TZDateTime.from(planned.date, tz.local),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            NotificationChannel.watching().channelId,
            NotificationChannel.watching().channelName,
            channelDescription:
                NotificationChannel.watching().channelDescription,
            priority: Priority.high,
            icon: 'ic_stat_name',
            groupKey: _episodeGroupKey,
            category: AndroidNotificationCategory.reminder,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
    } catch (e) {
      logHiemal(e);
    }
  }

  static const _alertHorizon = 4;

  static int _notificationId(int serviceId, int nodeId, int index) =>
      serviceId * 1000000 + nodeId * 10 + index;

  Future<void> _cancelAlertsFor(int nodeId) async {
    if (Platform.isLinux) return;
    for (var i = 0; i < _alertHorizon; i++) {
      try {
        await flutterLocalNotificationsPlugin.cancel(
          id: _notificationId(21, nodeId, i),
        );
      } catch (e) {
        logHiemal(e);
      }
    }
  }

  Future<void> _clearLegacyRepeatingAlerts() async {
    if (Platform.isLinux) return;
    const key = 'episodeAlertsV2';
    try {
      if (await CacheManager.instance.getValue(key) != null) return;
      await flutterLocalNotificationsPlugin.cancelAll();
      await CacheManager.instance.setValue(key, '1');
      user.pref.notifPref.daySubscribed = null;
    } catch (e) {
      logHiemal(e);
    }
  }

  void showNotification({
    int episode = 1,
    int serviceId = 21,
    int index = 0,
    Node? node,
    String? title,
    String? body,
    DateTime? exactDate,
    Duration addTime = const Duration(milliseconds: 300),
    required NotificationChannel channel,
  }) async {
    if (node?.id == null) {
      return;
    }

    if (exactDate != null && exactDate.difference(DateTime.now()).isNegative) {
      return;
    }

    logHiemal(
        "${_notificationId(serviceId, node!.id!, index)} -> $title - $body - scheduled for ${exactDate ?? DateTime.now().add(addTime)}");

    String? imagePath;
    FilePathAndroidBitmap? largeIconBitmap;
    if (node.mainPicture?.large != null && node.title != null) {
      imagePath = await _downloadAndSaveFile(node.mainPicture!.large!,
          node.title!.getFormattedTitleForHtml(true)!);
    }

    StyleInformation? styleInfo;
    if (imagePath != null) {
      largeIconBitmap = FilePathAndroidBitmap(imagePath);
      if (user.pref.notifPref.preferLargeImage) {
        styleInfo = BigPictureStyleInformation(
          FilePathAndroidBitmap(imagePath),
          largeIcon: largeIconBitmap,
          contentTitle: title,
          htmlFormatContentTitle: true,
          summaryText: body,
          htmlFormatSummaryText: true,
          hideExpandedLargeIcon: true,
        );
      }
    }

    try {
      if (Platform.isLinux) {
        final delay = exactDate?.difference(DateTime.now()) ?? addTime;
        if (delay.isNegative) {
          await _showLinuxNotification(
              serviceId, node, title, body, episode, imagePath);
        } else {
          Timer(delay, () async {
            await _showLinuxNotification(
                serviceId, node, title, body, episode, imagePath);
          });
        }
      } else {
        await flutterLocalNotificationsPlugin.zonedSchedule(
          id: _notificationId(serviceId, node.id!, index),
          title: _replaceTags(title) ?? _episodeOutTitle(node, episode),
          body: _replaceTags(body) ?? 'now available to watch',
          scheduledDate: exactDate != null
              ? tz.TZDateTime.from(exactDate, tz.local)
              : tz.TZDateTime.now(tz.local).add(addTime),
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              channel.channelId,
              channel.channelName,
              channelDescription: channel.channelDescription,
              priority: Priority.high,
              styleInformation: styleInfo,
              icon: 'ic_stat_name',
              largeIcon: largeIconBitmap,
              groupKey: _episodeGroupKey,
              category: AndroidNotificationCategory.reminder,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: jsonEncode(node.toJson()),
        );
      }
    } catch (e) {
      logHiemal(e);
    }
  }

  Future<void> _showLinuxNotification(int serviceId, Node node, String? title,
      String? body, int episode, String? imagePath) async {
    final cleanTitle = _replaceTags(title) ?? _episodeOutTitle(node, episode);
    final cleanBody = _replaceTags(body) ?? 'now available to watch';

    if (LinuxDesktopHelper.hasLibNotify) {
      try {
        final iconPath = LinuxDesktopHelper.appIconPath;
        final LinuxNotificationIcon? linuxIcon =
            iconPath != null ? FilePathLinuxIcon(iconPath) : null;

        await flutterLocalNotificationsPlugin.show(
          id: serviceId * 100 + node.id!,
          title: cleanTitle,
          body: cleanBody,
          notificationDetails: NotificationDetails(
            linux: LinuxNotificationDetails(
              urgency: LinuxNotificationUrgency.normal,
              icon: linuxIcon,
            ),
          ),
          payload: jsonEncode(node.toJson()),
        );
      } catch (e) {
        logHiemal('Native Linux notification failed, falling back to overlay: $e');
        showToast('$cleanTitle\n$cleanBody');
      }
    } else {
      showToast('$cleanTitle\n$cleanBody');
    }
  }

  String _episodeOutTitle(Node node, int episode) => node.title != null
      ? 'Episode $episode of ${node.title} is out'
      : 'A new episode is out';

  String? _replaceTags(String? body) {
    if (body == null) return null;
    return body
        .replaceAll('<b>', '')
        .replaceAll('</b>', '')
        .replaceAll('<i>', '')
        .replaceAll('</i>', '');
  }

  Future<String?> _downloadAndSaveFile(String url, String fileName) async {
    try {
      final Directory directory = await getApplicationDocumentsDirectory();
      final String filePath = '${directory.path}/$fileName';
      final http.Response response = await http.get(Uri.parse(url));
      final File file = File(filePath);
      await file.writeAsBytes(response.bodyBytes);
      return filePath;
    } catch (e) {
      logHiemal(e);
      return null;
    }
  }

  /// Contextual only (settings toggle / request-permission tile):
  /// POST_NOTIFICATIONS Android 13+, no exact-alarm ask. Never call
  /// on cold start.
  Future<bool> requestNotificationPermission() async {
    if (Platform.isLinux) return true;
    try {
      final granted = await flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      return granted ?? false;
    } catch (e) {
      logHiemal(e);
      return false;
    }
  }

  Future<void> askForPermission() async {
    if (Platform.isLinux) return;
    if (user.pref.notifPref.onWatchingListUpdated) {
      await requestNotificationPermission();
    }
  }

  static void onDidReceiveBackgroundNotificationResponse(
      NotificationResponse details) {
    logHiemal(details);
  }

  static void onDidReceiveNotificationResponse(NotificationResponse details) {
    selectNotification(details.payload);
  }
}
