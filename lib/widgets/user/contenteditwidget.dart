import 'dart:ui';

import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/api/malapi.dart';
import 'package:hiemal/api/maluser.dart';
import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/enums.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/screens/homescreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/error/error_reporting.dart';
import 'package:hiemal/util/local_profile_service.dart';
import 'package:hiemal/util/responsive_helper.dart';
import 'package:hiemal/widgets/custombutton.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/loading/expandedwidget.dart';
import 'package:hiemal/widgets/search/filtermodal.dart';
import 'package:hiemal/widgets/selectbottom.dart';
import 'package:hiemal/widgets/will_pop_widget.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:html_unescape/html_unescape.dart';

import '../../constant.dart';
import '../../main.dart';
import '../togglebutton.dart';

enum EditMode { floating, full }

enum EpisodeSelectMode { text, bar }

class ContentEditWidget extends StatefulWidget {
  final int? id;
  final dynamic contentDetailed;
  final String category;
  final bool isCacheRefreshed;
  final bool showAdditional;
  final bool updateCache;
  final bool applyPopScope;
  final ValueChanged<bool>? onUpdate;
  final ValueChanged<dynamic>? onListStatusChange;
  final VoidCallback? onDelete;
  final VoidCallback? onClose;
  final EditMode editMode;
  final bool applyHero;
  final bool centerWhenWide;

  ContentEditWidget({
    this.id,
    this.contentDetailed,
    required this.category,
    this.onUpdate,
    this.onListStatusChange,
    this.updateCache = false,
    this.showAdditional = false,
    this.isCacheRefreshed = false,
    this.applyPopScope = false,
    this.applyHero = true,
    this.centerWhenWide = false,
    this.onDelete,
    this.onClose,
    this.editMode = EditMode.full,
  });

  @override
  _ContentEditWidgetState createState() => _ContentEditWidgetState();
}

class _ContentEditWidgetState extends State<ContentEditWidget>
    with SingleTickerProviderStateMixin {
  static const _maxPanelWidth = 760.0;
  late final AnimationController _entrance = AnimationController.unbounded(
    vsync: this,
    value: HiemalMotion.reduceMotionGlobal ? 1 : 0,
  );
  bool showAddOptions = false;
  bool modifyStatus = false;
  bool modifyStars = false;
  bool modifyEpisodes = false;
  bool modifyChapters = false;
  bool modifyVolumes = false;
  bool initComplete = false;
  bool cacheUpdated = false;
  bool showAdvancedEdit = false;
  var modifyReStatus = false;
  String? statusValue;
  int? starValue;
  dynamic contentDetailed;
  late TextEditingController episodeController,
      chapterController,
      volumesController,
      privateNoteController;

  bool modifyStartDate = false;

  bool modifyFinishDate = false;

  bool modifyPriority = false;
  bool modifyComments = false;
  bool modifyTags = false;

  bool isReStatusOpen = true;
  bool isDatesOpen = false;
  bool isOthersOpen = false;
  bool isListStatusOpen = true;
  bool animationPending = false;
  DateTime? startDate, finishDate;
  ScheduleData? _scheduleData;
  EpisodeSelectMode _episodeSelectMode = EpisodeSelectMode.bar;

  Map<String, bool> accordions = {
    S.current.Your_List_Status: true,
    S.current.Dates_Priority: false,
    S.current.Others: false,
  };

  bool _loading = false;
  final ItemScrollController _episodeScrollController = ItemScrollController();
  final FocusNode _sheetFocusNode =
      FocusNode(debugLabel: 'contentEditSheet');
  int _episodeSeq = 0, _chapterSeq = 0, _volumeSeq = 0, _ratingSeq = 0,
      _statusSeq = 0;
  bool _episodePending = false,
      _chapterPending = false,
      _volumePending = false,
      _ratingPending = false,
      _statusPending = false;

  bool get _isWide => ResponsiveHelper.isExpandedOrLarger(context);

  @override
  void initState() {
    super.initState();
    if (_entrance.value == 0) {
      _entrance.animateWith(SpringSimulation(
        HiemalMotion.sheetSpring,
        0,
        1,
        0,
      ));
    }
    reset();
    contentDetailed = widget.contentDetailed;
    _loadPrivateNote();
    showAddOptions = isFloating &&
        (user.status == AuthStatus.AUTHENTICATED || _useLocal);
    if (widget.updateCache &&
        user.status == AuthStatus.AUTHENTICATED &&
        !_useLocal) {
      cacheUpdated = false;
      updateCache();
    } else {
      cacheUpdated = true;
    }

    accordions[(widget.category.equals('anime') ? 'Rewatch' : 'Reread') +
        ' Status'] = true;

    _setScheduleData();
  }

  void _setScheduleData() async {
    final preferred = await CacheManager.instance
        .getValueForService('edit', 'episodeSelectPref');
    if (preferred != null) {
      _episodeSelectMode =
          preferred == 'text' ? EpisodeSelectMode.text : EpisodeSelectMode.bar;
    }
    if (widget.category.equals('anime') && _id != null) {
      _scheduleData = HiemalApi.i.scheduleForMalIdsSync[_id];
      if (_totalEpisodeCount == null) {
        _episodeSelectMode = EpisodeSelectMode.text;
      }
    }
    if (mounted) {
      setState(() {});
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _episodeSelectMode == EpisodeSelectMode.bar) {
        try {
          _scrollToEpisodeCount();
        } catch (e) {
          logHiemal(e);
          if (e is Error) {
            ErrorReporting.reportError(e);
          }
        }
      }
    });
  }

  void _loadPrivateNote() async {
    // Try loading with category-specific key first
    String? note = await CacheManager.instance
        .getValueForService('private_note', "${widget.category} - $_id");

    // Fallback: try loading legacy key (without category) if specific one doesn't exist
    if (note == null) {
      note = await CacheManager.instance
          .getValueForService('private_note', "$_id");
      // If legacy note exists, save it with new key format for future
      if (note != null) {
        CacheManager.instance.setValueForService(
            'private_note', "${widget.category} - $_id", note);
      }
    }

    if (note != null && mounted) {
      privateNoteController.text = note;
    }
  }

  void _savePrivateNote() {
    if (_id != null) {
      // Save with category to avoid ID collisions between Anime and Manga
      CacheManager.instance.setValueForService('private_note',
          "${widget.category} - $_id", privateNoteController.text);
    }
  }

  @override
  void dispose() {
    _sheetFocusNode.dispose();
    _entrance.dispose();
    _savePrivateNote();
    privateNoteController.dispose();
    episodeController.dispose();
    chapterController.dispose();
    volumesController.dispose();
    super.dispose();
  }

  int? get _id {
    if (widget.id != null) {
      return widget.id;
    }
    if (contentDetailed is BaseNode) {
      return contentDetailed?.content?.id;
    } else {
      return contentDetailed?.id;
    }
  }

  bool get _useLocal => LocalProfileService.i.useLocal;

  Map<String, dynamic>? _localEntry(dynamic content) {
    final id = content?.id ?? _id;
    final entry = id == null ? null : LocalProfileService.i.watched['$id'];
    return entry is Map ? Map<String, dynamic>.from(entry) : null;
  }

  String? _localPicture(dynamic content, Map<String, dynamic>? existing) {
    dynamic pic;
    if (content is BaseNode) {
      pic = content.content?.mainPicture;
    } else {
      pic = content?.mainPicture;
    }
    final url = pic?.medium ?? pic?.large;
    if (url is String && url.isNotEmpty && url != 'null') return url;
    final stored = existing?['picture'];
    return stored is String && stored.isNotEmpty ? stored : null;
  }

  List<String>? _localGenres(dynamic content, Map<String, dynamic>? existing) {
    final genres = content?.genres;
    if (genres is List && genres.isNotEmpty) {
      final names = [
        for (final g in genres)
          g is MalGenre
              ? g.name
              : g is Map
                  ? g['name'] as String?
                  : g.toString(),
      ].whereType<String>().toList();
      if (names.isNotEmpty) return names;
    }
    final stored = existing?['genres'];
    return stored is List ? stored.map((e) => e.toString()).toList() : null;
  }

  dynamic _localStatusObject(
      String? status, int? score, int episodes, dynamic content) {
    if (widget.category.equals("anime")) {
      return MyAnimeListStatus(
          status: status, score: score, numEpisodesWatched: episodes);
    }
    return MyMangaListStatus(
        status: status, score: score, numChaptersRead: episodes);
  }

  /// Persists to the local library (merging with any existing entry so a
  /// score-only or episode-only save keeps the other fields) and returns a
  /// status object shaped like the MAL one, for the existing callbacks.
  Future<dynamic> _recordLocal(dynamic content,
      {String? status, int? score, int? episodes}) async {
    final existing = _localEntry(content);
    final id = content?.id ?? _id;
    final mergedStatus = status ??
        existing?['status'] as String? ??
        statusValue ??
        'watching';
    final mergedScore =
        score ?? (existing?['score'] as num?)?.toInt() ?? starValue;
    final mergedEpisodes = episodes ??
        (existing?['episodes'] as num?)?.toInt() ??
        int.tryParse(episodeController.text) ??
        0;
    await LocalProfileService.i.recordWatched(
      id,
      (content?.title as String?) ?? existing?['title'] as String?,
      episodes: mergedEpisodes,
      status: mergedStatus,
      score: mergedScore,
      genres: _localGenres(content, existing),
      picture: _localPicture(content, existing),
      category: widget.category,
    );
    return _localStatusObject(mergedStatus, mergedScore, mergedEpisodes, content);
  }

  void _hydrateLocalStatus() {
    if (!_useLocal) return;
    final raw = contentDetailed is BaseNode
        ? contentDetailed?.content
        : contentDetailed;
    final entry = _localEntry(raw);
    if (entry == null || raw?.myListStatus?.status != null) return;
    raw.myListStatus = _localStatusObject(
      entry['status'] as String?,
      (entry['score'] as num?)?.toInt(),
      (entry['episodes'] as num?)?.toInt() ?? 0,
      raw,
    );
  }

  bool _controllersCreated = false;

  reset() {
    if (_controllersCreated) {
      final stale = [
        episodeController,
        chapterController,
        volumesController,
        privateNoteController,
      ];
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final controller in stale) {
          controller.dispose();
        }
      });
    }
    _controllersCreated = true;
    episodeController = new TextEditingController(text: "0");
    chapterController = new TextEditingController(text: "0");
    volumesController = new TextEditingController(text: "0");
    privateNoteController = new TextEditingController();
    statusValue = null;
    starValue = null;
  }

  onAdvancedEdit() {}

  updateCache() async {
    try {
      var field =
          "num_episodes,my_list_status{is_rewatching,is_rereading,num_times_rewatched,num_times_reread,priority,rewatch_value,reread_value,start_date,finish_date,tags,comments}";
      var content = contentDetailed;
      if (contentDetailed is BaseNode) {
        content = contentDetailed?.content;
      }
      contentDetailed = widget.category.equals("anime")
          ? await MalApi.getAnimeDetails(content.id, fields: [field])
          : await MalApi.getMangaDetails(content.id, fields: [field]);
      checkForUpdatesDuringBuild();
      if (mounted) {
        setState(() {
          cacheUpdated = true;
        });
      }
    } catch (e) {
      showToast(S.current.Couldnt_Update);
    }
  }

  void updateParent(bool result) {
    if (widget.onUpdate != null) {
      widget.onUpdate!(result);
    }
  }

  void updateListStatus(status) {
    if (widget.onListStatusChange != null) {
      widget.onListStatusChange!(status);
    }
  }

  bool get _primaryFocusBlocksStepping {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null || identical(focus, _sheetFocusNode)) return false;
    final ctx = focus.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    var blocked = false;
    ctx.visitAncestorElements((e) {
      final w = e.widget;
      if (w is Focus && identical(w.focusNode, _sheetFocusNode)) {
        return false;
      }
      final name = w.runtimeType.toString();
      if (w is EditableText ||
          w is TextField ||
          w is TextFormField ||
          w is SelectButton ||
          w is InkWell ||
          name.endsWith('Button') ||
          name.contains('Select')) {
        blocked = true;
        return false;
      }
      return true;
    });
    return blocked;
  }

  KeyEventResult _onSheetKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    int? delta;
    if (key == LogicalKeyboardKey.space) {
      if (!_sheetFocusNode.hasFocus) return KeyEventResult.ignored;
      delta = 1;
    } else if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd ||
        event.character == '+') {
      delta = 1;
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract ||
        event.character == '-') {
      delta = -1;
    }
    if (delta == null) return KeyEventResult.ignored;
    if (_primaryFocusBlocksStepping) return KeyEventResult.ignored;
    final isAnime = widget.category.equals('anime');
    final pending = isAnime
        ? (_episodePending || modifyEpisodes)
        : (_chapterPending || modifyChapters);
    if (pending) return KeyEventResult.handled;
    if (isAnime) {
      updateEpisodeCount(add: delta);
      _scrollToEpisodeCount();
    } else {
      updateChapterCount(add: delta);
    }
    return KeyEventResult.handled;
  }

  void _showUndoSnackBar(VoidCallback onUndo) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: const Text('Updated'),
      action: SnackBarAction(label: 'Undo', onPressed: onUndo),
    ));
  }

  updateEpisodeCount({int? episodes, int? add}) async {
    bool result = false;
    int _episodes = episodes ?? (int.tryParse(episodeController.text) ?? 0);
    _episodes += add ?? 0;
    String? watchStatus;
    String? endDate;
    if (_episodes < 0) {
      showToast(S.current.Negative_episode_not_allowed);
      return;
    }
    var content = contentDetailed;
    if (contentDetailed is BaseNode) {
      content = contentDetailed?.content;
    }

    try {
      if ((content is AnimeDetailed) &&
          content?.numEpisodes != null &&
          (content.numEpisodes != 0)) {
        if (_episodes > content.numEpisodes!) {
          showToast(S.current.Maximum_reached);
          return;
        }
        if (_episodes == content.numEpisodes) {
          watchStatus = "completed";
          if (user.pref.autoAddStartEndDate &&
              content.myListStatus?.finishDate == null) {
            endDate = DateFormat("yyyy-MM-dd").format(DateTime.now());
          }
        }
      }
    } catch (e) {}

    final prevEpisodeText = episodeController.text;
    final prevEpisodes = int.tryParse(prevEpisodeText) ?? 0;
    final prevStatus = statusValue;
    final wide = _isWide;
    final seq = wide ? ++_episodeSeq : 0;
    if (wide) {
      if (mounted)
        setState(() {
          _episodePending = true;
          episodeController.text = _episodes.toString();
          if (watchStatus != null) statusValue = watchStatus;
        });
    } else if (mounted)
      setState(() {
        modifyEpisodes = true;
      });
    if (_useLocal) {
      final localStatus = await _recordLocal(content,
          episodes: _episodes, status: watchStatus);
      if (wide && seq != _episodeSeq) return;
      result = true;
      updateListStatus(localStatus);
      if (mounted)
        setState(() {
          modifyEpisodes = false;
          _episodePending = false;
          episodeController.text = _episodes.toString();
          statusValue = localStatus.status;
        });
      if (wide) {
        _showUndoSnackBar(
            () => updateEpisodeCount(episodes: prevEpisodes));
      }
      updateParent(result);
      return;
    }
    var status = await MalUser.updateMyAnimeListStatus(content.id,
        numEpisodesWatched: _episodes, status: watchStatus, endDate: endDate);
    if (wide && seq != _episodeSeq) return;
    if (status != null) {
      result = true;
      updateListStatus(status);
      if (mounted)
        setState(() {
          modifyEpisodes = false;
          _episodePending = false;
          episodeController.text = status.numEpisodesWatched.toString();
          statusValue = status.status;
        });
      if (wide) {
        _showUndoSnackBar(
            () => updateEpisodeCount(episodes: prevEpisodes));
      }
    } else {
      showToast(S.current.Couldnt_Update);
      if (mounted)
        setState(() {
          modifyEpisodes = false;
          _episodePending = false;
          if (wide) {
            episodeController.text = prevEpisodeText;
            statusValue = prevStatus;
          }
        });
    }
    updateParent(result);
  }

  updateVolumeCount({int? volumes, int? add}) async {
    bool result = false;
    int _volumes = volumes ?? (int.tryParse(volumesController.text) ?? 0);
    _volumes += add ?? 0;
    if (_volumes < 0) {
      showToast(S.current.Negative_volumes_not_allowed);
      return;
    }

    if ((contentDetailed is MangaDetailed) &&
        contentDetailed?.numVolumes != null &&
        contentDetailed.numVolumes != 0 &&
        _volumes > contentDetailed.numVolumes) {
      showToast(S.current.Maximum_reached);
      return;
    }

    final prevVolumesText = volumesController.text;
    final prevVolumes = int.tryParse(prevVolumesText) ?? 0;
    final wide = _isWide;
    final seq = wide ? ++_volumeSeq : 0;
    if (wide) {
      if (mounted)
        setState(() {
          _volumePending = true;
          volumesController.text = _volumes.toString();
        });
    } else if (mounted)
      setState(() {
        modifyVolumes = true;
      });
    var content = contentDetailed;
    if (contentDetailed is BaseNode) {
      content = contentDetailed?.content;
    }
    if (_useLocal) {
      final localStatus = await _recordLocal(content, episodes: _volumes);
      if (wide && seq != _volumeSeq) return;
      updateListStatus(localStatus);
      if (mounted)
        setState(() {
          modifyVolumes = false;
          _volumePending = false;
          volumesController.text = _volumes.toString();
          statusValue = localStatus.status;
        });
      if (wide) {
        _showUndoSnackBar(() => updateVolumeCount(volumes: prevVolumes));
      }
      updateParent(true);
      return;
    }
    var status = await MalUser.updateMyMangaListStatus(content.id,
        numVolumesRead: _volumes);
    if (wide && seq != _volumeSeq) return;
    if (status != null) {
      result = true;
      updateListStatus(status);
      if (mounted)
        setState(() {
          modifyVolumes = false;
          _volumePending = false;
          volumesController.text = status.numVolumesRead.toString();
        });
      if (wide) {
        _showUndoSnackBar(() => updateVolumeCount(volumes: prevVolumes));
      }
    } else {
      showToast(S.current.Couldnt_Update);
      if (mounted)
        setState(() {
          modifyVolumes = false;
          _volumePending = false;
          if (wide) volumesController.text = prevVolumesText;
        });
    }
    updateParent(result);
  }

  updateChapterCount({int? chapters, int? add}) async {
    bool result = false;
    int _chapters = chapters ?? (int.tryParse(chapterController.text) ?? 0);
    _chapters += add ?? 0;
    if (_chapters < 0) {
      showToast(S.current.Negative_chapters_not_allowed);
      return;
    }

    if ((contentDetailed is MangaDetailed) &&
        contentDetailed?.numChapters != null &&
        contentDetailed.numChapters != 0 &&
        _chapters > contentDetailed.numChapters) {
      showToast(S.current.Maximum_reached);
      return;
    }

    final prevChaptersText = chapterController.text;
    final prevChapters = int.tryParse(prevChaptersText) ?? 0;
    final wide = _isWide;
    final seq = wide ? ++_chapterSeq : 0;
    if (wide) {
      if (mounted)
        setState(() {
          _chapterPending = true;
          chapterController.text = _chapters.toString();
        });
    } else if (mounted)
      setState(() {
        modifyChapters = true;
      });
    var content = contentDetailed;
    if (contentDetailed is BaseNode) {
      content = contentDetailed?.content;
    }
    if (_useLocal) {
      final localStatus = await _recordLocal(content, episodes: _chapters);
      if (wide && seq != _chapterSeq) return;
      updateListStatus(localStatus);
      if (mounted)
        setState(() {
          modifyChapters = false;
          _chapterPending = false;
          chapterController.text = _chapters.toString();
          statusValue = localStatus.status;
        });
      if (wide) {
        _showUndoSnackBar(
            () => updateChapterCount(chapters: prevChapters));
      }
      updateParent(true);
      return;
    }
    var status = await MalUser.updateMyMangaListStatus(content.id,
        numChaptersRead: _chapters);
    if (wide && seq != _chapterSeq) return;
    if (status != null) {
      result = true;
      updateListStatus(status);
      if (mounted)
        setState(() {
          modifyChapters = false;
          _chapterPending = false;
          chapterController.text = status.numChaptersRead.toString();
        });
      if (wide) {
        _showUndoSnackBar(
            () => updateChapterCount(chapters: prevChapters));
      }
    } else {
      showToast(S.current.Couldnt_Update);
      if (mounted)
        setState(() {
          modifyChapters = false;
          _chapterPending = false;
          if (wide) chapterController.text = prevChaptersText;
        });
    }
    updateParent(result);
  }

  Future<void> updateWatchingStatus(String value) async {
    bool result = false;
    int? _episodes;
    String? _startDate, _endDate;
    if (value.equals(statusValue)) {
      return;
    }
    if (!_useLocal && !await hasConnection()) {
      showToast(S.current.No_Connection);
      return;
    }
    final prevStatus = statusValue;
    final prevEpisodeText = episodeController.text;
    final wide = _isWide;
    final seq = wide ? ++_statusSeq : 0;
    if (!wide && mounted)
      setState(() {
        modifyStatus = true;
      });

    var content = contentDetailed;
    if (contentDetailed is BaseNode) {
      content = contentDetailed?.content;
    }

    if ((content is AnimeDetailedMixin)) {
      if (content?.numEpisodes != null &&
          (content.numEpisodes != 0) &&
          value.equals("completed")) {
        _episodes = content.numEpisodes;
      }
    }
    if (!_useLocal &&
        content is AnimeDetailed &&
        user.pref.autoAddStartEndDate) {
      if (value.equals("watching") && content.myListStatus?.startDate == null) {
        _startDate = DateFormat("yyyy-MM-dd").format(DateTime.now());
      }
      if (value.equals("completed") &&
          content.myListStatus?.finishDate == null) {
        _endDate = DateFormat("yyyy-MM-dd").format(DateTime.now());
      }
    }

    if (wide && mounted)
      setState(() {
        _statusPending = true;
        statusValue = value;
        if (_episodes != null) {
          episodeController.text = _episodes.toString();
        }
      });
    if (_useLocal) {
      final localStatus =
          await _recordLocal(content, status: value, episodes: _episodes);
      if (wide && seq != _statusSeq) return;
      updateListStatus(localStatus);
      if (mounted)
        setState(() {
          modifyStatus = false;
          _statusPending = false;
          statusValue = localStatus.status;
          episodeController.text = (_episodes ??
                  int.tryParse(episodeController.text) ??
                  0)
              .toString();
        });
      if (wide && prevStatus != null) {
        _showUndoSnackBar(() => updateWatchingStatus(prevStatus));
      }
      updateParent(true);
      return;
    }

    var status;

    if (widget.category.equals("anime")) {
      status = await MalUser.updateMyAnimeListStatus(
        content.id,
        status: value,
        numEpisodesWatched: _episodes,
        endDate: _endDate,
        startDate: _startDate,
      );
    } else {
      status = await MalUser.updateMyMangaListStatus(content.id, status: value);
    }
    if (wide && seq != _statusSeq) return;
    if (status != null) {
      result = true;
      updateListStatus(status);
      if (mounted)
        setState(() {
          modifyStatus = false;
          _statusPending = false;
          statusValue = status.status;
          if (status is MyAnimeListStatus) {
            episodeController.text = status.numEpisodesWatched.toString();
            startDate = status.startDate;
            finishDate = status.finishDate;
          }
        });
      if (wide && prevStatus != null) {
        _showUndoSnackBar(() => updateWatchingStatus(prevStatus));
      }
    } else {
      showToast(S.current.Couldnt_Update);
      if (mounted)
        setState(() {
          modifyStatus = false;
          _statusPending = false;
          if (wide) {
            statusValue = prevStatus;
            episodeController.text = prevEpisodeText;
          }
        });
    }
    updateParent(result);
  }

  void updateRatingStatus(int value) async {
    bool result = false;
    if (value == starValue) {
      return;
    }
    if (!_useLocal && !await hasConnection()) {
      showToast(S.current.No_Connection);
      return;
    }
    final prevStar = starValue;
    final wide = _isWide;
    final seq = wide ? ++_ratingSeq : 0;
    if (wide) {
      if (mounted)
        setState(() {
          _ratingPending = true;
          starValue = value;
        });
    } else if (mounted)
      setState(() {
        modifyStars = true;
      });
    var content = contentDetailed;
    if (contentDetailed is BaseNode) {
      content = contentDetailed?.content;
    }
    if (_useLocal) {
      final localStatus = await _recordLocal(content, score: value);
      if (wide && seq != _ratingSeq) return;
      updateListStatus(localStatus);
      if (mounted)
        setState(() {
          modifyStars = false;
          _ratingPending = false;
          starValue = localStatus.score;
        });
      if (wide && prevStar != null) {
        _showUndoSnackBar(() => updateRatingStatus(prevStar));
      }
      updateParent(true);
      return;
    }
    var status;
    if (widget.category.equals("anime")) {
      status = await MalUser.updateMyAnimeListStatus(content.id, score: value);
    } else {
      status = await MalUser.updateMyMangaListStatus(content.id, score: value);
    }
    if (wide && seq != _ratingSeq) return;
    if (status != null) {
      result = true;
      updateListStatus(status);
      if (mounted)
        setState(() {
          modifyStars = false;
          _ratingPending = false;
          starValue = status.score;
        });
      if (wide && prevStar != null) {
        _showUndoSnackBar(() => updateRatingStatus(prevStar));
      }
    } else {
      showToast(S.current.Couldnt_Update);
      if (mounted)
        setState(() {
          modifyStars = false;
          _ratingPending = false;
          if (wide) starValue = prevStar;
        });
    }
    updateParent(result);
  }

  checkForUpdatesDuringBuild() {
    _hydrateLocalStatus();
    starValue = contentDetailed?.myListStatus?.score?.round();
    statusValue = contentDetailed?.myListStatus?.status;
    initComplete = true;
    try {
      if (widget.category.equals("anime")) {
        episodeController.text =
            (contentDetailed?.myListStatus?.numEpisodesWatched == null
                    ? "0"
                    : contentDetailed?.myListStatus?.numEpisodesWatched
                        ?.toString()) ??
                '';
      } else {
        chapterController
            .text = (contentDetailed?.myListStatus?.numChaptersRead == null
                ? "0"
                : contentDetailed?.myListStatus?.numChaptersRead?.toString()) ??
            '';
        volumesController
            .text = (contentDetailed?.myListStatus?.numVolumesRead == null
                ? "0"
                : contentDetailed?.myListStatus?.numVolumesRead?.toString()) ??
            '';
      }
    } catch (e) {
      logHiemal(e);
      if (e is Error) {
        ErrorReporting.reportError(e);
      }
    }
  }

  updateAdvancedStatus(
      {bool? isRewatching,
      bool? isRereading,
      int? timesRewatched,
      int? timesReread,
      int? rewatchValue,
      int? rereadValue,
      String? startDate,
      int? priority,
      String? comments,
      String? tags,
      required Function onDone,
      String? finishDate}) async {
    if (mounted) setState(() {});
    FocusScope.of(context).unfocus();
    var status;
    bool result = false;
    var content = contentDetailed;
    if (contentDetailed is BaseNode) {
      content = contentDetailed?.content;
    }
    if (_useLocal) {
      final localStatus = await _recordLocal(content);
      onDone();
      if (content != null) content.myListStatus = localStatus;
      updateListStatus(localStatus);
      if (mounted) setState(() {});
      updateParent(true);
      return;
    }
    if (widget.category.equals("anime")) {
      status = await MalUser.updateMyAnimeListStatus(content.id,
          endDate: finishDate,
          isRewatching: isRewatching,
          numTimesRewatched: timesRewatched,
          priority: priority,
          comments: comments,
          tags: tags,
          rewatchValue: rewatchValue,
          startDate: startDate);
    } else {
      status = await MalUser.updateMyMangaListStatus(content.id,
          isRereading: isRereading,
          numTimesReread: timesReread,
          priority: priority,
          comments: comments,
          tags: tags,
          endDate: finishDate,
          startDate: startDate,
          rereadValue: rereadValue);
    }
    onDone();
    if (status != null) {
      result = true;
      contentDetailed?.myListStatus = status;
      updateListStatus(status);
    } else {
      showToast(S.current.Couldnt_Update);
    }
    if (mounted) setState(() {});
    updateParent(result);
  }

  Future<void> deleteFromList() async {
    var result = await showConfirmationDialog(
      context: context,
      alertTitle: S.current.Item_delete_confi,
      desc: S.current.Item_delete_desc,
    );
    if (!result) {
      return;
    }
    _loading = true;
    if (mounted) setState(() {});
    var content = contentDetailed;
    if (contentDetailed is BaseNode) {
      content = contentDetailed?.content;
    }
    if (_useLocal) {
      await LocalProfileService.i.removeWatched(content.id);
      showAdvancedEdit = false;
      isListStatusOpen = true;
      contentDetailed.myListStatus = null;
      reset();
      if (widget.onDelete != null) widget.onDelete!();
      updateParent(true);
      onAdvancedEdit();
      _loading = false;
      if (mounted) setState(() {});
      return;
    }
    if (await MalUser.deleteFromList(content.id, category: widget.category)) {
      showAdvancedEdit = false;
      isListStatusOpen = true;
      contentDetailed.myListStatus = null;
      reset();
      if (widget.onDelete != null) widget.onDelete!();
      updateParent(true);
    } else {
      updateParent(false);
      showToast(S.current.Couldnt_Delete);
    }
    onAdvancedEdit();
    _loading = false;
    if (mounted) setState(() {});
  }

  bool get isFloating => widget.editMode == EditMode.floating;

  @override
  Widget build(BuildContext context) {
    if (starValue == null && !initComplete && widget.isCacheRefreshed) {
      contentDetailed = widget.contentDetailed;
      checkForUpdatesDuringBuild();
    }
    final centered =
        widget.centerWhenWide && ResponsiveHelper.isExpandedOrLarger(context);
    var _build = Container(
      alignment: centered ? Alignment.center : Alignment.bottomCenter,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // additionalWidget,
            ConstrainedBox(
              key: const Key('content_edit_panel'),
              constraints: const BoxConstraints(maxWidth: _maxPanelWidth),
              child: _heroWithTag("bottomnavbar"),
            ),
          ],
        ),
      ),
    );

    if (widget.applyPopScope && showAdvancedEdit)
      return WillPopWidget(
          child: _build,
          onWillPop: () async {
            if (showAdvancedEdit) {
              if (mounted)
                setState(() {
                  showAdvancedEdit = false;
                });
              return false;
            }
            return true;
          });
    else
      return _build;
  }

  Widget _heroWithTag(String tag) {
    if (widget.applyHero) {
      return Hero(tag: tag, child: animatedContainer);
    } else {
      return animatedContainer;
    }
  }

  Widget get animatedContainer {
    final palette = HiemalPalette.of(context);
    final panel = AnimatedContainer(
      duration: HiemalMotion.standard,
      curve: HiemalMotion.air,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      constraints: const BoxConstraints(minHeight: 100),
      child: Card(
        elevation: 0,
        shadowColor: Colors.transparent,
        color: palette.drift,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: HiemalShape.card,
          side: BorderSide(color: palette.rime, width: 1),
        ),
        child: Material(color: Colors.transparent, child: editChild),
      ),
    );
    return AnimatedBuilder(
      animation: _entrance,
      builder: (context, child) {
        final t = _entrance.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 12 * (1 - t)),
            child: child,
          ),
        );
      },
      child: panel,
    );
  }

  Widget get editChild =>
      ((contentDetailed == null || !widget.isCacheRefreshed) ||
              !cacheUpdated ||
              _loading)
          ? Center(child: loadingCenter())
          : (!showAddOptions && contentDetailed.myListStatus?.status == null)
              ? Container(
                  width: double.infinity,
                  height: 60,
                  child: Center(
                      child: PlainButton(
                    onPressed: () {
                      if (_useLocal) {
                        if (mounted) _addToList();
                      } else if (user.status != AuthStatus.AUTHENTICATED) {
                        gotoPage(
                            context: context,
                            newPage: HomeScreen(
                              pageIndex: 2,
                            ));
                      } else if (mounted) {
                        _addToList();
                      }
                    },
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13)),
                    child: Text(
                      (_useLocal || user.status == AuthStatus.AUTHENTICATED)
                          ? S.current.Add_to_List
                          : S.current.Login_Add_to_List,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16),
                    ),
                  )),
                )
              : contentStatusWidget();

  void _addToList() async {
    if (mounted) {
      setState(() {
        _loading = true;
      });
    }
    bool isAnime = widget.category.equals('anime');
    var pref = user.pref.animeMangaPagePreferences;
    String status = isAnime
        ? pref.defaultAnimeAddToListSelected
        : pref.defaultMangaAddToListSelected;
    await updateWatchingStatus(status);
    showAddOptions = true;
    _loading = false;
    setState(() {});
  }

  Widget get additionalWidget => widget.showAdditional
      ? Container(
          width: 60,
          height: 20,
          child: PlainButton(
            onPressed: () {
              Navigator.pop(context);
            },
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.only(
                    topRight: Radius.circular(14),
                    topLeft: Radius.circular(14))),
            child: Icon(
              Icons.keyboard_arrow_down,
              size: 24,
            ),
          ),
        )
      : const SizedBox();

  Widget get _closeButton {
    final palette = HiemalPalette.of(context);
    return HiemalPressScale(
      child: IconButton(
        key: const Key('content_edit_close'),
        tooltip: S.current.Close,
        onPressed: widget.onClose,
        style: IconButton.styleFrom(
          fixedSize: const Size(44, 44),
          padding: EdgeInsets.zero,
          backgroundColor: palette.snowbank,
          side: BorderSide(color: palette.rime),
          shape: const CircleBorder(),
        ),
        icon: Icon(Icons.close, size: 20, color: palette.flurry),
      ),
    );
  }

  Widget _fieldLabel(String text, {Widget? trailing}) {
    final palette = HiemalPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 14,
                fontWeight: FontWeight.w600,
                letterSpacing: .2,
                color: palette.flurry,
              ),
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget contentStatusWidget() {
    final palette = HiemalPalette.of(context);
    final wide = ResponsiveHelper.isExpandedOrLarger(context);
    final sheet = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(HiemalShape.padScreen, 6, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onVerticalDragUpdate: (details) {
                    if (animationPending) {
                      return;
                    }
                    animationPending = true;
                    Future.delayed(const Duration(milliseconds: 300))
                        .then((value) => animationPending = false);
                    if (mounted)
                      setState(() {
                        if (details.delta.dy < 0) {
                          showAdvancedEdit = true;
                        } else {
                          showAdvancedEdit = false;
                        }
                        onAdvancedEdit();
                        isListStatusOpen = true;
                      });
                  },
                  child: InkWell(
                    borderRadius: HiemalShape.pill,
                    onTap: () {
                      if (mounted)
                        setState(() {
                          showAdvancedEdit = !showAdvancedEdit;
                          isListStatusOpen = true;
                        });
                      onAdvancedEdit();
                    },
                    child: SizedBox(
                      height: 44,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: palette.rimeStrong,
                              borderRadius: HiemalShape.pill,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            (!showAdvancedEdit
                                ? Icons.keyboard_arrow_up
                                : Icons.keyboard_arrow_down),
                            size: 18,
                            color: palette.flurry,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.onClose != null) _closeButton,
            ],
          ),
        ),
        !widget.showAdditional
            ? const SizedBox()
            : Padding(
                padding: const EdgeInsets.fromLTRB(
                    HiemalShape.padScreen, 4, HiemalShape.padScreen, 7),
                child: Text(
                  ((contentDetailed is Node)
                      ? (contentDetailed?.title ?? "Title ?")
                      : (widget.contentDetailed?.content?.title ??
                          "Title ?")),
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: palette.glacier,
                  ),
                ),
              ),
        ExpandedSection(
            expand: showAdvancedEdit,
            child: sectionHeading(S.current.Your_List_Status,
                isOpen: showAdvancedEdit, onChange: () {
              if (mounted)
                setState(() {
                  showAdvancedEdit = !showAdvancedEdit;
                });
              onAdvancedEdit();
            })),
        widget.category.equals("anime")
            ? animeStatusWidget()
            : mangaStatusWidget(),
        ExpandedSection(
          expand: showAdvancedEdit,
          child: advancedWidget,
        ),
        _deleteButton,
        SB.h20,
      ],
    );
    if (!wide) return sheet;
    return Focus(
      focusNode: _sheetFocusNode,
      autofocus: true,
      onKeyEvent: _onSheetKey,
      child: sheet,
    );
  }

  Widget sectionHeading(String heading,
      {bool isOpen = true, VoidCallback? onChange}) {
    final palette = HiemalPalette.of(context);
    return InkWell(
      onTap: onChange,
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: HiemalShape.padScreen, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                heading,
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .2,
                  color: palette.glacier,
                ),
              ),
            ),
            if (onChange != null)
              Icon(
                isOpen ? Icons.expand_more : Icons.chevron_right,
                size: 20,
                color: palette.flurry,
              ),
          ],
        ),
      ),
    );
  }

  Widget get advancedWidget => Form(
        child: Container(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              sectionHeading(
                  (widget.category.equals('anime') ? 'Rewatch' : 'Reread') +
                      ' Status',
                  isOpen: isReStatusOpen, onChange: () {
                if (mounted)
                  setState(() {
                    isReStatusOpen = !isReStatusOpen;
                  });
              }),
              ExpandedSection(
                expand: isReStatusOpen,
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: rewatchWidget,
                ),
              ),
              if (user.pref.animeMangaPagePreferences.showPrivateNotes)
                Padding(
                  padding:
                      EdgeInsets.only(top: 10, bottom: 20, right: 15, left: 15),
                  child: field(
                      S.current.Private_Note,
                      TextFormField(
                        controller: privateNoteController,
                        minLines: 5,
                        maxLines: null,
                        scrollPhysics: const AlwaysScrollableScrollPhysics(),
                        decoration: InputDecoration(
                          hintText: S.current.Private_Note_Hint,
                          helperText: S.current.Private_Note_Local_Only,
                          prefixIcon: Icon(Icons.lock_outline),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      S.current.Private_Note_Desc,
                      null,
                      CrossAxisAlignment.start,
                      EdgeInsets.only(left: 20, bottom: 8)),
                ),
              sectionHeading(S.current.Dates_Priority, isOpen: isDatesOpen,
                  onChange: () {
                if (mounted)
                  setState(() {
                    isDatesOpen = !isDatesOpen;
                  });
              }),
              ExpandedSection(
                expand: isDatesOpen,
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: dateStatusWidget,
                ),
              ),
              sectionHeading(S.current.Others, isOpen: isOthersOpen,
                  onChange: () {
                if (mounted)
                  setState(() {
                    isOthersOpen = !isOthersOpen;
                  });
              }),
              ExpandedSection(
                expand: isOthersOpen,
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: othersWidget,
                ),
              ),
              SB.h20
            ],
          ),
        ),
      );

  Widget get othersWidget {
    final unescape = HtmlUnescape();
    return Column(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        field(
            S.current.Comments,
            _modifyWidget(
              modifyComments,
              TextFormFilter(
                onFieldSubmitted: (value) {
                  modifyComments = true;
                  updateAdvancedStatus(
                      comments: value,
                      onDone: () {
                        modifyComments = false;
                      });
                },
                option: FilterOption(
                    value: unescape
                        .convert(contentDetailed?.myListStatus?.comments ?? '')
                        .replaceAll("<br />", ""),
                    fieldName: "Comments",
                    openTextFormAsModal: true),
              ),
            ),
            null,
            100.0,
            CrossAxisAlignment.start,
            EdgeInsets.only(left: 20, bottom: 8)),
        Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: field(
                S.current.Tags,
                _modifyWidget(
                  modifyTags,
                  TextFormFilter(
                      onFieldSubmitted: (value) {
                        modifyTags = true;
                        updateAdvancedStatus(
                            tags: value,
                            onDone: () {
                              modifyTags = false;
                            });
                      },
                      option: FilterOption(
                          value: unescape.convert(
                            (contentDetailed?.myListStatus?.tags != null &&
                                    contentDetailed
                                        .myListStatus.tags.isNotEmpty)
                                ? contentDetailed?.myListStatus?.tags[0]
                                : '',
                          ),
                          fieldName: "Tags")),
                ),
                null,
                null,
                CrossAxisAlignment.start,
                EdgeInsets.only(left: 20, bottom: 8))),
      ],
    );
  }

  Widget get _deleteButton {
    final palette = HiemalPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          HiemalShape.padScreen, 4, HiemalShape.padScreen, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Divider(height: 1, thickness: 1, color: palette.rime),
          const SizedBox(height: 16),
          ShadowButton(
            padding: const EdgeInsets.symmetric(vertical: 14),
            backgroundColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: HiemalShape.pill,
              side: BorderSide(color: palette.rimeStrong),
            ),
            onPressed: () => deleteFromList(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.delete_outline, size: 18, color: palette.rose),
                const SizedBox(width: 8),
                Text(
                  S.current.Delete_from_List,
                  style: TextStyle(
                    color: palette.rose,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget get dateStatusWidget => Wrap(
        alignment: WrapAlignment.spaceAround,
        spacing: 16,
        runSpacing: 16,
        children: [
          field(
            S.current.Start_Date,
            _modifyWidget(
              modifyStartDate,
              SelectDate(
                onChangedFormatted: (value) {
                  modifyStartDate = true;
                  updateAdvancedStatus(
                      startDate: value,
                      onDone: () {
                        modifyStartDate = false;
                      });
                },
                selectDate:
                    startDate ?? contentDetailed?.myListStatus?.startDate,
              ),
            ),
          ),
          field(
            S.current.Finish_Date,
            _modifyWidget(
              modifyFinishDate,
              SelectDate(
                onChangedFormatted: (value) {
                  modifyFinishDate = true;
                  updateAdvancedStatus(
                      finishDate: value,
                      onDone: () {
                        modifyFinishDate = false;
                      });
                },
                selectDate:
                    finishDate ?? contentDetailed?.myListStatus?.finishDate,
              ),
            ),
          ),
          field(
              S.current.Priority,
              _modifyWidget(
                  modifyPriority,
                  SelectButton(
                    iconToUse: Icons.arrow_drop_down,
                    onChanged: (value) {
                      modifyPriority = true;
                      updateAdvancedStatus(
                          priority: int.tryParse(value),
                          onDone: () {
                            modifyPriority = false;
                          });
                    },
                    showSelectWhenNull: true,
                    displayValues: [
                      S.current.Low,
                      S.current.Medium,
                      S.current.High
                    ],
                    selectedOption:
                        contentDetailed?.myListStatus?.priority?.toString(),
                    options: List.generate(3, (i) => (i).toString()),
                  )),
              S.current.Priority_level_qn)
        ],
      );

  Widget get rewatchWidget => Wrap(
        alignment: WrapAlignment.spaceAround,
        spacing: 16,
        runSpacing: 16,
        children: [
          field(
              (widget.category.equals('anime')
                  ? S.current.Rewatching
                  : S.current.Rereading),
              _modifyWidget(
                  modifyReStatus,
                  ToggleButton(
                    padding: EdgeInsets.zero,
                    toggleValue: widget.category.equals('anime')
                        ? (contentDetailed?.myListStatus?.isRewatching ?? false)
                        : (contentDetailed?.myListStatus?.isRereading ?? false),
                    onToggled: (value) {
                      modifyReStatus = true;
                      if (widget.category.equals('anime')) {
                        updateAdvancedStatus(
                            isRewatching: value,
                            onDone: () {
                              modifyReStatus = false;
                            });
                      } else {
                        updateAdvancedStatus(
                            isRereading: value,
                            onDone: () {
                              modifyReStatus = false;
                            });
                      }
                    },
                  ))),
          field(
            (widget.category.equals('anime')
                ? S.current.Times_Rewatched
                : S.current.Times_Reread),
            plusMinusWidget(
              (value) {
                modifyReStatus = true;
                if (widget.category.equals('anime')) {
                  updateAdvancedStatus(
                      timesRewatched: (value),
                      onDone: () {
                        modifyReStatus = false;
                      });
                } else {
                  updateAdvancedStatus(
                      timesReread: (value),
                      onDone: () {
                        modifyReStatus = false;
                      });
                }
              },
              initialValue: widget.category.equals('anime')
                  ? ((contentDetailed?.myListStatus?.numTimesRewatched ?? 0)
                      ?.toString())
                  : ((contentDetailed?.myListStatus?.numTimesReread ?? 0)
                      ?.toString()),
              modify: modifyReStatus,
              onSubmit: (value) {
                modifyReStatus = true;
                if (widget.category.equals('anime')) {
                  updateAdvancedStatus(
                      timesRewatched: int.tryParse(value),
                      onDone: () {
                        modifyReStatus = false;
                      });
                } else {
                  updateAdvancedStatus(
                      timesReread: int.tryParse(value),
                      onDone: () {
                        modifyReStatus = false;
                      });
                }
              },
            ),
          ),
          field(
            (widget.category.equals('anime')
                    ? S.current.Rewatch
                    : S.current.Reread) +
                S.current.Value,
            _modifyWidget(
                modifyReStatus,
                SelectButton(
                  iconToUse: Icons.arrow_drop_down,
                  onChanged: (value) {
                    modifyReStatus = true;
                    if (widget.category.equals('anime')) {
                      updateAdvancedStatus(
                          rewatchValue: int.tryParse(value),
                          onDone: () {
                            modifyReStatus = false;
                          });
                    } else {
                      updateAdvancedStatus(
                          rereadValue: int.tryParse(value),
                          onDone: () {
                            modifyReStatus = false;
                          });
                    }
                  },
                  showSelectWhenNull: true,
                  displayValues: [
                    S.current.Very_Low,
                    S.current.Low,
                    S.current.Medium,
                    S.current.High,
                    S.current.Very_High
                  ],
                  selectedOption: widget.category.equals('anime')
                      ? contentDetailed?.myListStatus?.rewatchValue?.toString()
                      : contentDetailed?.myListStatus?.rereadValue?.toString(),
                  options: List.generate(5, (i) => (i).toString()),
                )),
          )
        ],
      );

  Widget field(String text, Widget child,
      [String? toolTip,
      double? height = 40,
      CrossAxisAlignment crossAxisAlignment = CrossAxisAlignment.center,
      EdgeInsetsGeometry padding = EdgeInsets.zero]) {
    return Column(
      crossAxisAlignment: crossAxisAlignment,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Wrap(
          children: [
            Padding(
              padding: padding,
              child: title(text),
            ),
            if (toolTip != null)
              ToolTipButton(
                message: toolTip,
                child: Icon(Icons.info, size: 12),
                padding: EdgeInsets.only(left: 5, top: 2),
              )
          ],
        ),
        const SizedBox(height: 10),
        Container(height: height, child: child)
      ],
    );
  }

  Widget _modifyWidget(bool modify, Widget child) {
    return modify
        ? Container(
            height: 40,
            // padding: EdgeInsets.only(top: 7),
            child: Center(
              child: loadingCenter(),
            ),
          )
        : child;
  }

  Widget animeStatusWidget() {
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: HiemalShape.padScreen),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            expandedChild(S.current.Status, statusWidget()),
            SB.h20,
            _episodeTextHeader(),
            if (_episodeSelectMode == EpisodeSelectMode.bar)
              _episodeBarWidget()
            else
              _episodesWidget(),
            SB.h20,
            _scoreBarWidget(),
            SB.h20,
          ],
        ));
  }

  Widget expandedChild(String text, Widget child) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _fieldLabel(text),
        SizedBox(width: double.infinity, child: child),
      ],
    );
  }

  Widget _scoreBarWidget() {
    final value = myStarMap[starValue];
    final keys = myStarMap.keys.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _fieldLabel(
            '${S.current.Score}${value == null ? '' : ': ${value}'}'),
        modifyStars
            ? SizedBox(height: 54, child: Center(child: loadingCenter()))
            : Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final v in keys)
                    _selectorPill(
                      context: context,
                      selected: v == starValue,
                      label: v == 0 ? S.current.Select : v.toString(),
                      minWidth: v == 0 ? null : 44,
                      onPressed: () => updateRatingStatus(v),
                    ),
                ],
              ),
      ],
    );
  }

  /// Selected pill reads at a glance: glacier fill, frost ink, ice ring.
  Widget _selectorPill({
    required BuildContext context,
    required bool selected,
    required String label,
    required VoidCallback onPressed,
    double? minWidth,
  }) {
    final palette = HiemalPalette.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: 44, minWidth: minWidth ?? 0),
      child: ShadowButton(
        onPressed: onPressed,
        backgroundColor: selected ? palette.glacier : palette.drift,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: HiemalShape.pill,
          side: BorderSide(
            color: selected ? palette.ice : palette.rime,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? palette.frost : palette.flurry,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget mangaStatusWidget() {
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: HiemalShape.padScreen),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            Column(
              children: [
                expandedChild(
                  S.current.Reading_Status,
                  statusWidget(),
                ),
                SB.h20,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: expandedChild(
                          "${S.current.Chapters} " +
                              ((!(contentDetailed is MangaDetailed) ||
                                      contentDetailed?.numChapters == null ||
                                      contentDetailed.numChapters == 0)
                                  ? S.current.Read
                                  : "(${contentDetailed.numChapters})"),
                          chaptersWidget()),
                    ),
                    SB.w20,
                    Expanded(
                      child: expandedChild(
                          "${S.current.Volumes} " +
                              ((!(contentDetailed is MangaDetailed) ||
                                      contentDetailed?.numVolumes == null ||
                                      contentDetailed.numVolumes == 0)
                                  ? S.current.Read
                                  : "(${contentDetailed.numVolumes})"),
                          volumesWidget()),
                    ),
                  ],
                ),
                SB.h20,
                _scoreBarWidget(),
                SB.h20,
              ],
            ),
          ],
        ));
  }

  Widget _episodeBarWidget() {
    final count = _totalEpisodeCount ?? 1;
    return SizedBox(
          height: 54.0,
          child: modifyEpisodes
              ? loadingCenter()
              : ScrollablePositionedList.builder(
                  itemScrollController: _episodeScrollController,
                  scrollDirection: Axis.horizontal,
                  physics: ClampingScrollPhysics(),
                  initialAlignment: 0.5,
                  // Item e shows episode e+1, so current sits at count-1.
                  initialScrollIndex:
                      (_episodeCount() - 1).clamp(0, count - 1),
                  padding:
                      EdgeInsets.symmetric(horizontal: 160.0, vertical: 2.0),
                  itemCount: count,
                  itemBuilder: (context, e) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: _selectorPill(
                          context: context,
                          selected: (e + 1) == _episodeCount(),
                          label: (e + 1).toString(),
                          minWidth: 44,
                          onPressed: () async {
                            _episodeScrollController.scrollTo(
                              index: e,
                              alignment: 0.5,
                              duration: const Duration(milliseconds: 200),
                            );
                            updateEpisodeCount(episodes: e + 1);
                          },
                        ),
                      )),
        );
  }

  Widget _episodeTextHeader() {
    final palette = HiemalPalette.of(context);
    return _fieldLabel(
      S.current.Episodes_seen,
      trailing: IconButton(
        tooltip: S.current.Update,
        onPressed: () {
          if (mounted)
            setState(() {
              if (_episodeSelectMode == EpisodeSelectMode.text) {
                _episodeSelectMode = EpisodeSelectMode.bar;
                _scrollToEpisodeCount();
              } else {
                _episodeSelectMode = EpisodeSelectMode.text;
              }
              CacheManager.instance.setValueForService(
                  'edit', 'episodeSelectPref', _episodeSelectMode.name);
            });
        },
        icon: Icon(Icons.change_circle, size: 20, color: palette.flurry),
      ),
    );
  }

  void _scrollToEpisodeCount() {
    const duration = const Duration(milliseconds: 200);
    Future.delayed(duration).then(
      (value) {
        if (mounted && _episodeScrollController.isAttached) {
          try {
            final total = _totalEpisodeCount ?? 1;
            _episodeScrollController.scrollTo(
              index: (_episodeCount() - 1).clamp(0, total - 1),
              alignment: 0.6,
              duration: duration,
            );
          } catch (e) {
            // Ignore scroll errors if list is not ready
          }
        }
      },
    );
  }

  int? get _totalEpisodeCount {
    int totalEpisodes = 0;
    if (contentDetailed is AnimeDetailed) {
      totalEpisodes = contentDetailed?.numEpisodes ?? 0;
    }
    if (contentDetailed is BaseNode) {
      totalEpisodes = contentDetailed?.content?.numEpisodes ?? 0;
    }
    if (_scheduleData != null) {
      totalEpisodes = _scheduleData?.episode ?? 0;
    }
    if (totalEpisodes == 0) {
      totalEpisodes = _calculateEpisodes();
    }
    if (totalEpisodes == 0) {
      return null;
    }
    return totalEpisodes;
  }

  int _calculateEpisodes() {
    int totalEpisodes = 0;
    if (contentDetailed is AnimeDetailed) {
      var animeDetailed = contentDetailed as AnimeDetailed;
      totalEpisodes = animeDetailed.calculateTotalEpisodes();
    }
    return totalEpisodes;
  }

  int _episodeCount() {
    return episodeController.text.isNotEmpty
        ? int.tryParse(episodeController.text) ?? 0
        : 0;
  }

  Widget _stepButton({
    required IconData icon,
    required bool enabled,
    required VoidCallback onPressed,
  }) {
    final palette = HiemalPalette.of(context);
    return HiemalPressScale(
      child: IconButton(
        style: IconButton.styleFrom(
          fixedSize: const Size(48, 48),
          padding: EdgeInsets.zero,
        ),
        onPressed: enabled ? onPressed : null,
        icon: Icon(
          icon,
          size: 22,
          color: enabled ? palette.glacier : palette.flurry,
        ),
      ),
    );
  }

  Widget _stepper({
    required TextEditingController controller,
    required bool modify,
    required bool minusDisabled,
    required bool plusDisabled,
    required VoidCallback onMinus,
    required VoidCallback onPlus,
    required ValueChanged<String?> onSubmit,
  }) {
    final palette = HiemalPalette.of(context);
    return Container(
      height: 54,
      decoration: BoxDecoration(
        color: palette.snowbank,
        border: Border.all(color: palette.rimeStrong),
        borderRadius: HiemalShape.pill,
      ),
      child: Row(
        children: [
          _stepButton(
            icon: Icons.remove,
            enabled: !minusDisabled,
            onPressed: onMinus,
          ),
          Expanded(
            child: modify
                ? Center(child: loadingCenter())
                : TextFormField(
                    keyboardType: TextInputType.number,
                    onFieldSubmitted: onSubmit,
                    controller: controller,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: palette.glacier,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(style: BorderStyle.none)),
                      focusedBorder: OutlineInputBorder(
                          borderSide: BorderSide(style: BorderStyle.none)),
                      border: OutlineInputBorder(
                          borderSide: BorderSide(style: BorderStyle.none)),
                    ),
                  ),
          ),
          _stepButton(
            icon: Icons.add,
            enabled: !plusDisabled,
            onPressed: onPlus,
          ),
        ],
      ),
    );
  }

  Widget _episodesWidget() {
    final count = _episodeCount();
    final total = _totalEpisodeCount;
    return _stepper(
      controller: episodeController,
      modify: modifyEpisodes,
      minusDisabled: modifyEpisodes || count <= 0,
      plusDisabled: modifyEpisodes || (total != null && count >= total),
      onMinus: () => updateEpisodeCount(add: -1),
      onPlus: () => updateEpisodeCount(add: 1),
      onSubmit: (value) =>
          updateEpisodeCount(episodes: int.tryParse(value ?? '')),
    );
  }

  Widget volumesWidget() {
    final count = int.tryParse(volumesController.text) ?? 0;
    final total = (contentDetailed is MangaDetailed &&
            contentDetailed?.numVolumes != null &&
            contentDetailed.numVolumes != 0)
        ? contentDetailed.numVolumes as int
        : null;
    return _stepper(
      controller: volumesController,
      modify: modifyVolumes,
      minusDisabled: modifyVolumes || count <= 0,
      plusDisabled: modifyVolumes || (total != null && count >= total),
      onMinus: () => updateVolumeCount(add: -1),
      onPlus: () => updateVolumeCount(add: 1),
      onSubmit: (value) =>
          updateVolumeCount(volumes: int.tryParse(value ?? '')),
    );
  }

  Widget chaptersWidget() {
    final count = int.tryParse(chapterController.text) ?? 0;
    final total = (contentDetailed is MangaDetailed &&
            contentDetailed?.numChapters != null &&
            contentDetailed.numChapters != 0)
        ? contentDetailed.numChapters as int
        : null;
    return _stepper(
      controller: chapterController,
      modify: modifyChapters,
      minusDisabled: modifyChapters || count <= 0,
      plusDisabled: modifyChapters || (total != null && count >= total),
      onMinus: () => updateChapterCount(add: -1),
      onPlus: () => updateChapterCount(add: 1),
      onSubmit: (value) =>
          updateChapterCount(chapters: int.tryParse(value ?? '')),
    );
  }

  Widget statusWidget() {
    if (modifyStatus) {
      return SizedBox(
        height: 54,
        child: Center(child: loadingCenter()),
      );
    }
    final myStatusMap =
        widget.category.equals("anime") ? myAnimeStatusMap : myMangaStatusMap;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in myStatusMap.entries)
          _selectorPill(
            context: context,
            selected: entry.key == statusValue,
            label: entry.value,
            onPressed: () => updateWatchingStatus(entry.key),
          ),
      ],
    );
  }

  Widget plusMinusWidget(
    ValueChanged<int?> onChange, {
    required bool modify,
    Function(String)? onSubmit,
    String? initialValue,
    TextInputType keyboardType = TextInputType.number,
  }) {
    return Container(
      height: 50,
      width: 120.0,
      child: ShadowButton(
        onPressed: () {},
        padding: EdgeInsets.symmetric(horizontal: 3.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              padding: EdgeInsets.zero,
              onPressed: () {
                onChange((int.tryParse(initialValue ?? "1") ?? 1) - 1);
              },
              icon: Icon(Icons.remove),
            ),
            Flexible(
              child: SizedBox(
                child: modify
                    ? Center(
                        child: loadingCenter(),
                      )
                    : TextFormField(
                        initialValue: initialValue,
                        keyboardType: keyboardType,
                        onFieldSubmitted: (value) {
                          onChange((int.tryParse(value) ?? 1) - 1);
                        },
                        textAlign: TextAlign.center,
                        decoration: InputDecoration(
                            contentPadding: EdgeInsets.zero,
                            enabledBorder: OutlineInputBorder(
                                borderSide: BorderSide(
                              style: BorderStyle.none,
                            )),
                            focusedBorder: OutlineInputBorder(
                                borderSide: BorderSide(
                              style: BorderStyle.none,
                            )),
                            border: OutlineInputBorder(
                                borderSide: BorderSide(
                              style: BorderStyle.none,
                            ))),
                      ),
              ),
            ),
            IconButton(
              padding: EdgeInsets.zero,
              onPressed: () {
                onChange((int.tryParse(initialValue ?? "0") ?? 0) + 1);
              },
              icon: Icon(Icons.add),
            ),
          ],
        ),
      ),
    );
  }
}
