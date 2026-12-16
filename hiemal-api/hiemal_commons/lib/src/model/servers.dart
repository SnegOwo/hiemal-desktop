import 'package:hiemal_commons/src/constants/constant.dart';

enum BuildVariant {
  github,
  playstore;

  static BuildVariant fromString(dynamic value) {
    return BuildVariant.values.firstWhere(
      (e) => e.name.equals(value),
      orElse: () => BuildVariant.github,
    );
  }
}

class Servers {
  bool? bmacLink;
  String? discordLink;
  String? strategy;
  int? maxLoad;
  bool? errorLogging;
  bool? includeSilent;
  List<PreferredServers>? preferredServers;
  String? hiemalAPIUrl;
  String? telegramLink;
  String? storeUrl;
  Map<String, bool>? featureFlags;
  List<PlatformMaintenances>? platformMaintenances;

  Servers({
    this.bmacLink,
    this.strategy,
    this.preferredServers,
    this.discordLink,
    this.includeSilent,
    this.hiemalAPIUrl,
    this.telegramLink,
    this.storeUrl,
    this.errorLogging,
    this.maxLoad,
    this.platformMaintenances,
    this.featureFlags,
  });

  Servers.fromJson(Map<String, dynamic>? json) {
    if (json == null) return;
    bmacLink = json['bmacLink'];
    strategy = json['strategy'];
    maxLoad = json['maxLoad'];
    discordLink = json['discordLink'];
    errorLogging = json['errorLogging'];
    includeSilent = json['includeSilent'];
    hiemalAPIUrl = json['hiemalAPIUrl'] ?? json['dalAPIUrl'];
    telegramLink = json['telegramLink'];
    storeUrl = json['storeUrl'];
    if (json['platformMaintenances'] != null) {
      platformMaintenances = [];
      json['platformMaintenances'].forEach((v) {
        platformMaintenances?.add(PlatformMaintenances.fromJson(v));
      });
    }
    if (json['featureFlags'] != null) {
      featureFlags = {};
      json['featureFlags'].forEach((k, v) {
        featureFlags![k] = v;
      });
    }
    if (json['preferredServers'] != null) {
      preferredServers = [];
      json['preferredServers'].forEach((v) {
        preferredServers?.add(PreferredServers.fromJson(v));
      });
    }
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['bmacLink'] = bmacLink;
    data['strategy'] = strategy;
    data['maxLoad'] = maxLoad;
    data['discordLink'] = discordLink;
    data['preferredServers'] =
        preferredServers?.map((v) => v.toJson()).toList();
    data['errorLogging'] = errorLogging;
    data['includeSilent'] = includeSilent;
    data['hiemalAPIUrl'] = hiemalAPIUrl;
    data['telegramLink'] = telegramLink;
    data['storeUrl'] = storeUrl;
    data['featureFlags'] = featureFlags;
    data['platformMaintenances'] =
        platformMaintenances?.map((v) => v.toJson()).toList();
    return data;
  }
}

class PreferredServers {
  String? url;
  int? load;

  PreferredServers({this.url, this.load});

  PreferredServers.fromJson(Map<String, dynamic>? json) {
    if (json == null) return;
    url = json['url'];
    load = json['load'];
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['url'] = url;
    data['load'] = load;
    return data;
  }
}

enum PlatformType {
  myanimelist,
}

class PlatformMaintenances {
  PlatformType? platform;
  bool? maintenance;

  PlatformMaintenances({this.platform, this.maintenance});

  PlatformMaintenances.fromJson(Map<String, dynamic>? json) {
    if (json == null) return;
    platform = PlatformType.values.firstWhere(
        (e) => e.toString().split('.').last == json['platform'],
        orElse: () => PlatformType.myanimelist);
    maintenance = json['maintenance'];
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['platform'] = platform.toString().split('.').last;
    data['maintenance'] = maintenance;
    return data;
  }
}
