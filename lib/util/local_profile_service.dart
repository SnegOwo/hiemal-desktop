import 'dart:convert';
import 'dart:io';

import 'package:hiemal_commons/commons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stats computed from local entries, mirroring the MAL stats screen:
/// mean score over scored (score > 0) entries, episodes watched so far,
/// a 1-10 score distribution and genre counts (when genres were stored).
class LocalStats {
  final int totalEntries;
  final Map<String, int> statusCounts;
  final double? meanScore;
  final int totalEpisodes;
  final Map<int, int> scoreDistribution;
  final int unranked;
  final Map<String, int> genreCounts;

  const LocalStats({
    required this.totalEntries,
    required this.statusCounts,
    required this.meanScore,
    required this.totalEpisodes,
    required this.scoreDistribution,
    required this.unranked,
    required this.genreCounts,
  });

  Map<String, dynamic> toJson() => {
        'totalEntries': totalEntries,
        'statusCounts': statusCounts,
        'meanScore': meanScore,
        'totalEpisodes': totalEpisodes,
        'scoreDistribution': {
          for (final e in scoreDistribution.entries) '${e.key}': e.value,
        },
        'unranked': unranked,
        'genreCounts': genreCounts,
      };
}

/// A fully local profile for people who don't want to connect MyAnimeList.
///
/// Everything lives in `<app documents>/hiemal/`:
/// - `profile.json` - the local profile card
/// - `library.json` - watched entries, keyed by MAL id
///
/// The folder can be exported at any time from onboarding or settings.
class LocalProfileService {
  LocalProfileService._();
  static final LocalProfileService i = LocalProfileService._();

  static const String folderName = 'hiemal';
  static const String _profileFile = 'profile.json';
  static const String _libraryFile = 'library.json';

  static const String _chosenKey = 'hiemal_local_chosen';

  Map<String, dynamic>? _profile;
  Map<String, dynamic>? _library;
  bool _choseLocal = false;

  Map<String, dynamic>? get profile => _profile;
  bool get hasProfile => _profile != null;

  /// The user picked "local profile" at onboarding. Persisted separately
  /// from profile.json so a corrupt profile file cannot lose the choice,
  /// and independent of MAL auth status (a stale AUTHENTICATED state from
  /// an earlier login attempt must not bypass the local path).
  bool get choseLocal => _choseLocal;

  /// Local gate: explicit choice + a (possibly defaulted) profile.
  bool get useLocal => _choseLocal && hasProfile;

  String? get pictureName => _profile?['picture'] as String?;

  /// Chosen in-app avatar key ('person', 'snow', 'penguin', 'star').
  /// Older profiles without the field read as null.
  String? get avatarKey => _profile?['avatar'] as String?;

  Map<String, dynamic> get watched =>
      (_library?['watched'] as Map<String, dynamic>?) ?? {};

  int get watchedCount => watched.length;

  /// Canonical MAL list order (anime + manga spellings), then any other
  /// status found locally. Manga statuses belong here or manga-only
  /// libraries ordered their chips by map-iteration accident.
  static const List<String> statusOrder = [
    'watching',
    'reading',
    'completed',
    'on_hold',
    'dropped',
    'plan_to_watch',
    'plan_to_read',
  ];

  static String statusOf(dynamic entry) =>
      entry is Map ? (entry['status'] as String?) ?? 'watched' : 'watched';

  static List<Map<String, dynamic>> entriesForStatus(
      Map<String, dynamic> watched, String status) {
    final out = <Map<String, dynamic>>[
      for (final entry in watched.values)
        if (entry is Map && statusOf(entry) == status)
          Map<String, dynamic>.from(entry),
    ];
    out.sort((a, b) =>
        '${a['updatedAt'] ?? ''}'.compareTo('${b['updatedAt'] ?? ''}'));
    return out.reversed.toList();
  }

  List<Map<String, dynamic>> entriesByStatus(String status) =>
      entriesForStatus(watched, status);

  /// Statuses present locally, canonical ones first.
  List<String> presentStatuses() {
    final present = statusCounts().keys.toSet();
    return [
      ...statusOrder.where(present.contains),
      ...present.where((s) => !statusOrder.contains(s)),
    ];
  }

  static LocalStats computeStats(Map<String, dynamic> watched) {
    final counts = <String, int>{};
    final distribution = {for (var i = 1; i <= 10; i++) i: 0};
    final genres = <String, int>{};
    var scoreSum = 0, scored = 0, episodes = 0, unranked = 0;
    for (final entry in watched.values) {
      if (entry is! Map) {
        counts['watched'] = (counts['watched'] ?? 0) + 1;
        continue;
      }
      final status = statusOf(entry);
      counts[status] = (counts[status] ?? 0) + 1;
      episodes += (entry['episodes'] as num?)?.toInt() ?? 0;
      final score = (entry['score'] as num?)?.toInt() ?? 0;
      if (score > 0) {
        scoreSum += score;
        scored++;
        distribution[score] = (distribution[score] ?? 0) + 1;
      } else {
        unranked++;
      }
      final entryGenres = entry['genres'];
      if (entryGenres is List) {
        for (final g in entryGenres) {
          final name = g is Map ? g['name'] as String? : g as String?;
          if (name != null && name.isNotEmpty) {
            genres[name] = (genres[name] ?? 0) + 1;
          }
        }
      }
    }
    final sortedGenres = genres.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return LocalStats(
      totalEntries: watched.length,
      statusCounts: counts,
      meanScore: scored == 0 ? null : scoreSum / scored,
      totalEpisodes: episodes,
      scoreDistribution: distribution,
      unranked: unranked,
      genreCounts: Map.fromEntries(sortedGenres),
    );
  }

  LocalStats stats() => computeStats(watched);

  Map<String, int> statusCounts() => stats().statusCounts;

  Future<File?> avatarFile() async {
    final name = pictureName;
    if (name == null) return null;
    final file = await _file(name);
    return await file.exists() ? file : null;
  }

  /// Copies a picked image into the local folder and remembers it.
  Future<void> setPicture(String sourcePath) async {
    final folder = await dataFolder();
    final extension =
        sourcePath.contains('.') ? sourcePath.split('.').last : 'png';
    final destination = File('${folder.path}/avatar.$extension');
    await File(sourcePath).copy(destination.path);
    _profile = {...?_profile, 'picture': 'avatar.$extension'};
    await _save();
  }

  Future<void> rename(String name) async {
    if (_profile == null) return;
    _profile = {...?_profile, 'name': name};
    await _save();
  }

  Future<Directory> dataFolder() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/$folderName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _file(String name) async {
    final folder = await dataFolder();
    return File('${folder.path}/$name');
  }

  Future<void> _persistChosen(bool value) async {
    _choseLocal = value;
    try {
      await (await SharedPreferences.getInstance()).setBool(_chosenKey, value);
    } catch (e) {
      logHiemal(e);
    }
  }

  /// MAL connect succeeded: switch to MAL mode. The profile/library files
  /// stay on disk untouched, so disconnecting can switch straight back.
  Future<void> clearLocalChoice() => _persistChosen(false);

  /// MAL disconnected: if a local profile still exists on disk, switch
  /// back to local mode with its data intact.
  Future<void> restoreLocalChoiceIfProfileExists() async {
    try {
      if (hasProfile || await (await _file(_profileFile)).exists()) {
        await _persistChosen(true);
      }
    } catch (e) {
      logHiemal(e);
    }
  }

  Future<void> load() async {
    bool? stored;
    try {
      stored = (await SharedPreferences.getInstance()).getBool(_chosenKey);
    } catch (e) {
      logHiemal(e);
    }
    _choseLocal = stored ?? false;
    try {
      final profileFile = await _file(_profileFile);
      if (await profileFile.exists()) {
        try {
          _profile = jsonDecode(await profileFile.readAsString());
        } catch (e) {
          // Corrupt profile: keep the local gate (flag set / file exists)
          // and show the local screen with a default profile instead of
          // silently falling through to the MAL path.
          logHiemal(e);
          _profile = {'name': ''};
        }
        // Migration: profiles created before the flag existed were only
        // ever made by choosing local at onboarding.
        if (stored == null) await _persistChosen(true);
      }
    } catch (e) {
      logHiemal(e);
    }
    try {
      final libraryFile = await _file(_libraryFile);
      if (await libraryFile.exists()) {
        try {
          _library = jsonDecode(await libraryFile.readAsString());
        } catch (e) {
          logHiemal(e);
        }
      }
    } catch (e) {
      logHiemal(e);
    }
  }

  Future<void> createProfile({
    required String name,
    String avatar = 'person',
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _profile = {
      'name': trimmed,
      'avatar': avatar,
      'createdAt': DateTime.now().toIso8601String(),
    };
    _library ??= {'schema': 1, 'watched': <String, dynamic>{}};
    await _persistChosen(true);
    await _save();
  }

  Future<void> _save() async {
    const encoder = JsonEncoder.withIndent('  ');
    if (_profile != null) {
      await (await _file(_profileFile))
          .writeAsString(encoder.convert(_profile));
    }
    if (_library != null) {
      await (await _file(_libraryFile))
          .writeAsString(encoder.convert(_library));
    }
  }

  /// Stores episode progress for a show in the local library.
  Future<void> recordWatched(
    int id,
    String? title, {
    required int episodes,
    String? status,
    int? score,
    List<String>? genres,
    String? picture,
    String? category,
  }) async {
    if (_profile == null) return;
    _library ??= {'schema': 1, 'watched': <String, dynamic>{}};
    final watched = _library!['watched'] as Map<String, dynamic>;
    final existing = watched['$id'];
    final existingMap = existing is Map ? existing : null;
    watched['$id'] = {
      'id': id,
      'title': title,
      'episodes': episodes,
      if (status != null) 'status': status,
      if (score != null) 'score': score,
      if (genres != null) 'genres': genres,
      // Keep the poster/category across saves that don't carry them.
      if (picture != null || existingMap?['picture'] != null)
        'picture': picture ?? existingMap?['picture'],
      if (category != null || existingMap?['category'] != null)
        'category': category ?? existingMap?['category'],
      'updatedAt': DateTime.now().toIso8601String(),
    };
    await _save();
  }

  Future<void> removeWatched(int id) async {
    if (_library == null) return;
    (_library!['watched'] as Map<String, dynamic>).remove('$id');
    await _save();
  }

  /// One JSON payload holding the profile card, the whole local library
  /// and the stats computed from it.
  static Map<String, dynamic> buildExport({
    required Map<String, dynamic>? profile,
    required Map<String, dynamic> watched,
  }) {
    return {
      'schema': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'profile': profile ?? {},
      'watched': watched,
      'stats': computeStats(watched).toJson(),
    };
  }

  Map<String, dynamic> exportPayload() =>
      buildExport(profile: _profile, watched: watched);

  /// Writes the single export JSON into the local folder, no share sheet.
  Future<File> writeExport() async {
    const encoder = JsonEncoder.withIndent('  ');
    final folder = await dataFolder();
    final file = File('${folder.path}/hiemal_local_profile.json');
    await file.writeAsString(encoder.convert(exportPayload()));
    return file;
  }

  /// Writes the single export JSON into the local folder and shares it.
  Future<void> export() async {
    final file = await writeExport();
    await Share.shareXFiles([XFile(file.path)], text: 'my hiemal data');
  }
}
