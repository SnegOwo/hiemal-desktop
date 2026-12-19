import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
// import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import 'dart:async';

import 'package:hiemal/api/hiemalapi.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/widgets/translator.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:translator_plus/translator_plus.dart';

// HapticFeedback

class PromoNode extends Node {
  String? title;
  String videoUrl;
  String imageUrl;

  PromoNode(
      {required this.title, required this.imageUrl, required this.videoUrl})
      : super(
          title: title,
          mainPicture: Picture(large: imageUrl, medium: imageUrl),
        );
}

class SysonpsisWidget extends StatefulWidget {
  final int? id;
  final String? synopsis;
  final List<MalGenre>? genres;
  final String? background;
  final String category;
  final double horizPadding;
  final int characterLimit;
  final bool expanded;
  final int? totalEpisodes;

  const SysonpsisWidget({
    this.id,
    this.background,
    this.synopsis,
    this.category = "anime",
    this.genres,
    this.expanded = false,
    this.characterLimit = 300,
    this.horizPadding = 15.0,
    this.totalEpisodes,
  });

  @override
  _SysonpsisWidgetState createState() => _SysonpsisWidgetState();
}

class _SysonpsisWidgetState extends State<SysonpsisWidget>
    with AutomaticKeepAliveClientMixin {
  String? synopsis;
  final translator = GoogleTranslator();
  ScheduleData? scheduleData;
  Future<Translation>? transFuture;
  bool expanded = false;
  bool showExpand = false;
  bool showSchedule = true;
  bool scheduleLoaded = false;

  @override
  void initState() {
    super.initState();
    if (widget.synopsis != null) {
      showSchedule = user.pref.showCountDownInDetailed;
      synopsis = widget.synopsis;
      showExpand = (synopsis != null &&
              synopsis!.isNotBlank &&
              synopsis!.length > widget.characterLimit) ||
          (widget.background != null && widget.background!.isNotBlank);
      expanded = widget.expanded || !showExpand;
      if (widget.synopsis!.isNotBlank)
        transFuture = translator.translate(synopsis ?? '',
            from: "en", to: Intl.shortLocale(Intl.defaultLocale ?? 'en'));
      setScheduleData();
    }
  }

  void setScheduleData() async {
    final schedules = await HiemalApi.i.scheduleForMalIds;
    if (widget.id != null && schedules.containsKey(widget.id)) {
      scheduleData = schedules[widget.id];
    }
    if (mounted)
      setState(() {
        scheduleLoaded = true;
      });
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = HiemalMotion.reduceMotion(context);
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.horizPadding),
          child: synopsisContent(),
        ),
        if (showExpand)
          Center(
            child: Container(
              height: 40,
              child: HiemalPressScale(
                  child: IconButton(
                onPressed: () {
                  if (mounted)
                    setState(() {
                      expanded = !expanded;
                    });
                },
                padding: EdgeInsets.zero,
                icon: AnimatedRotation(
                  turns: expanded ? 0.5 : 0,
                  duration:
                      reduceMotion ? Duration.zero : HiemalMotion.standard,
                  curve: HiemalMotion.air,
                  child: const Icon(
                    Icons.keyboard_arrow_down,
                    size: 24,
                  ),
                ),
              )),
            ),
          )
      ],
    );
  }

  Container synopsisContent() {
    final expandable = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.synopsis?.isNotBlank ?? false) translatedSynposis(),
        SB.h10,
        if (expanded && widget.background != null && widget.background != "")
          Column(
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(
                height: 10,
              ),
              Text(
                S.current.Background,
                textAlign: TextAlign.left,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 5),
              Text(
                widget.background ?? S.current.None,
                textAlign: TextAlign.left,
                style: _synopsisStyle,
              )
            ],
          ),
      ],
    );
    return Container(
      width: double.infinity,
      child: (widget.synopsis == null || !scheduleLoaded)
          ? loadingText(context)
          : ListView(
              shrinkWrap: true,
              padding: EdgeInsets.fromLTRB(5, 5, 5, 10),
              physics: const NeverScrollableScrollPhysics(),
              children: [
                if (showSchedule &&
                    scheduleData?.timestamp != null &&
                    _checkShouldShow(
                      scheduleData!,
                      widget.totalEpisodes,
                    ))
                  _schedulesWidget(),
                genresWidget(widget.genres ?? [], widget.category, context,
                    textAlign: ShellScope.of(context)
                        ? TextAlign.start
                        : TextAlign.center),
                SB.h5,
                // shortcut: zero-duration AnimatedSize mutates itself during
                // this shrinkWrap ListView layout, so swap instantly.
                HiemalMotion.reduceMotion(context)
                    ? expandable
                    : AnimatedSize(
                        duration: HiemalMotion.standard,
                        curve: HiemalMotion.air,
                        alignment: Alignment.topCenter,
                        child: expandable,
                      ),
              ],
            ),
    );
  }

  Widget _schedulesWidget() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: CountDownWidget(
        onClose: () {
          Future.delayed(const Duration(milliseconds: 300), () {
            if (mounted)
              setState(() {
                showSchedule = false;
              });
          });
        },
        timestamp: scheduleData!.timestamp!,
        extraWidget: Row(
          children: [
            _prefixCountdown(false),
            SB.w5,
            title(
              'Currently Airing',
              colorVal: HiemalPalette.of(context).glacier.toARGB32(),
            )
          ],
        ),
        prefix: _prefixCountdown(),
      ),
    );
  }

  RichText _prefixCountdown([bool addIn = true]) {
    return RichText(
      text: TextSpan(
          text: 'Ep ',
          style: TextStyle(
              color: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.color
                  ?.withOpacity(.7),
              fontSize: 13),
          children: [
            TextSpan(
                text: scheduleData!.episode.toString(),
                style: Theme.of(context).textTheme.bodyMedium),
            if (addIn) TextSpan(text: ' in'),
          ]),
    );
  }

  Widget translatedSynposis() {
    return TranslaterWidget(
      future: transFuture!,
      autoTranslate: user.pref.autoTranslateSynopsis,
      content: widget.synopsis!,
      done: (s) => _buildRichTextWithAnchors(s ?? ''),
      loading: loadingText(context),
      preButtonText: S.current.Translate_Synopsis2,
      postButtonText: S.current.Show_Original,
      buttonPadding: EdgeInsets.zero,
      reversed: true,
      onError: (error) {
        logHiemal(error);
        showToast("couldn't translate that 🪶");
      },
    );
  }

  TextStyle get _synopsisStyle => TextStyle(
        fontFamily: 'Geist',
        fontSize: 14,
        height: 1.5,
        fontWeight: FontWeight.w500,
        color: HiemalPalette.of(context).glacier,
      );

  Widget _buildRichTextWithAnchors(String inputString) {
    List<TextSpan> textSpans = [];

    RegExp urlRegex = RegExp(
        r'(?:(?:http|https):\/\/)?(?:www\.)?[-a-zA-Z0-9@:%._\+~#=]{2,256}\.[a-z]{2,6}\b([-a-zA-Z0-9@:%_\+.~#?&//=]*)');

    Iterable<Match> matches = urlRegex.allMatches(inputString);
    int start = 0;

    for (Match match in matches) {
      if (match.start > start) {
        textSpans
            .add(TextSpan(text: inputString.substring(start, match.start)));
      }

      String url = match.group(0)!;
      textSpans.add(
        TextSpan(
          text: url,
          style: TextStyle(
            color: HiemalPalette.of(context).glacier,
            decoration: TextDecoration.underline,
          ),
          recognizer: TapGestureRecognizer()
            ..onTap = () => launchURLWithConfirmation(url, context: context),
        ),
      );

      start = match.end;
    }

    if (start < inputString.length) {
      textSpans.add(TextSpan(text: inputString.substring(start)));
    }

    return RichText(
      textAlign: TextAlign.left,
      maxLines: expanded ? null : 5,
      overflow: expanded ? TextOverflow.clip : TextOverflow.ellipsis,
      text: TextSpan(
        style: _synopsisStyle,
        children: textSpans,
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}

bool _checkShouldShow(ScheduleData scheduleData, [int? totalEpisodes]) {
  final timestamp = scheduleData.timestamp!;
  final episode = scheduleData.episode;

  final localDate = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
  final nowDate = DateTime.now();
  final diff = localDate.difference(nowDate);
  if (diff.isNegative) {
    if (diff.inMinutes.abs() < 30) {
      return true;
    } else {
      return false;
    }
  }
  if (episode != null && totalEpisodes != null) {
    if (episode > totalEpisodes && totalEpisodes != 0) {
      return false;
    }
  }
  return true;
}

class CWTime {
  final int days;
  final int hours;
  final int minutes;
  final int seconds;
  final bool timerOver;

  CWTime({
    required this.days,
    required this.hours,
    required this.minutes,
    required this.seconds,
    required this.timerOver,
  });

  String highestOnly() {
    if (days > 0) return '$days days';
    if (hours > 0) return '$hours hours';
    if (minutes > 0) return '$minutes minutes';
    return '$seconds seconds';
  }

  String expanded() {
    return '$days days, $hours hours, $minutes minutes, $seconds seconds';
  }
}

class CountDownWidget extends StatefulWidget {
  final int timestamp;
  final Widget? prefix;
  final VoidCallback? onClose;
  final Widget? extraWidget;
  final double? elevation;
  final Widget Function(CWTime)? customTimer;
  final TextStyle? style;

  const CountDownWidget({
    Key? key,
    required this.timestamp,
    this.prefix,
    this.onClose,
    this.extraWidget,
    this.elevation,
    this.customTimer,
    this.style,
  }) : super(key: key);

  @override
  State<CountDownWidget> createState() => _CountDownWidgetState();

  static CountDownWidget expandedCountdownWidget(
    ScheduleData scheduleData, {
    EdgeInsetsGeometry? padding,
    required BuildContext context,
  }) {
    return CountDownWidget(
      timestamp: scheduleData.timestamp!,
      customTimer: (t) {
        var hasDays = t.days > 0;
        var hasHours = t.hours > 0;
        var hasMins = t.minutes > 0;
        return t.timerOver
            ? SB.z
            : Padding(
                padding: padding ?? const EdgeInsets.only(top: 2, bottom: 6.0),
                child: RichText(
                  text: TextSpan(
                    // Omit the segment entirely when episode is unknown
                    // (e.g. MAL broadcast fallback) instead of 'Ep ?'.
                    text: scheduleData.episode == null ? '' : 'Ep ',
                    style: Theme.of(context).textTheme.labelSmall,
                    children: [
                      if (scheduleData.episode != null) ...[
                        TextSpan(
                          text: scheduleData.episode.toString(),
                        ),
                        TextSpan(
                          text: ' · ',
                        ),
                      ],
                      if (hasDays) ...[
                        TextSpan(
                          text: t.days.toString(),
                        ),
                        TextSpan(
                          text: 'd ',
                        ),
                      ],
                      if (hasHours) ...[
                        TextSpan(
                          text: t.hours.toString(),
                        ),
                        TextSpan(
                          text: 'h ',
                        ),
                      ],
                      if (hasMins) ...[
                        TextSpan(
                          text: t.minutes.toString(),
                        ),
                        TextSpan(
                          text: 'm ',
                        ),
                      ],
                      TextSpan(
                        text: t.seconds.toString(),
                      ),
                      TextSpan(
                        text: 's',
                      ),
                    ],
                  ),
                ),
              );
      },
    );
  }
}

class _CountDownWidgetState extends State<CountDownWidget> {
  int days = 0;
  int hours = 0;
  int minutes = 0;
  int seconds = 0;
  Timer? timer;
  bool showExtra = false;
  bool timerOver = false;
  // Bumped each tick so only the countdown subtree rebuilds.
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    timerOver = false;
    final localDate =
        DateTime.fromMillisecondsSinceEpoch(widget.timestamp * 1000);
    _setTimeUnits(localDate);
    if (timerOver) return;
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final wasOver = timerOver;
      _setTimeUnits(localDate);
      if (!mounted) return;
      // Outer rebuild only for the one-way switch to the extra widget /
      // onClose state; ordinary ticks rebuild just the countdown text.
      if (timerOver && !wasOver) {
        setState(() {});
      } else {
        _tick.value++;
      }
    });
  }

  void _setTimeUnits(DateTime localDate) {
    final nowDate = DateTime.now();
    final diff = localDate.difference(nowDate);
    if (diff.isNegative) {
      timerOver = true;
      timer?.cancel();
      timer = null;
      if (diff.inMinutes.abs() < 30) {
        showExtra = true;
      } else {
        if (widget.onClose != null) widget.onClose!();
      }
    } else {
      final timeleft = diff.inMilliseconds;
      days = (timeleft / (1000 * 60 * 60 * 24)).floor();
      hours = ((timeleft % (1000 * 60 * 60 * 24)) / (1000 * 60 * 60)).floor();
      minutes = ((timeleft % (1000 * 60 * 60)) / (1000 * 60)).floor();
      seconds = ((timeleft % (1000 * 60)) / 1000).floor();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.customTimer != null) {
      return ValueListenableBuilder<int>(
        valueListenable: _tick,
        builder: (_, __, ___) => widget.customTimer!(
          CWTime(
            days: days,
            hours: hours,
            minutes: minutes,
            seconds: seconds,
            timerOver: timerOver,
          ),
        ),
      );
    }
    return Stack(
      children: [
        Card(
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            // On narrow tiles prefix+countdown exceed the Card width;
            // scaleDown keeps all text inside the pill (never over siblings).
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (showExtra && widget.extraWidget != null)
                    widget.extraWidget!
                  else ...[
                    if (widget.prefix != null) ...[
                      widget.prefix!,
                      SB.w5,
                    ],
                    ValueListenableBuilder<int>(
                      valueListenable: _tick,
                      builder: (_, __, ___) => _countDownWidget(),
                    ),
                  ]
                ],
              ),
            ),
          ),
        ),
        if (widget.onClose != null)
          Positioned(
            top: 8.0,
            right: 0.0,
            child: SizedBox(
              height: 35,
              width: 35,
              child: HiemalPressScale(
                  child: IconButton(
                onPressed: widget.onClose,
                icon: Icon(Icons.close),
                iconSize: 18.0,
              )),
            ),
          ),
      ],
    );
  }

  String padLef(int number) {
    return number.toString().padLeft(2, '0');
  }

  Widget _countDownWidget() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (days > 0) _timeUnit('d', padLef(days)),
        if (hours > 0) _timeUnit('h', padLef(hours)),
        if (minutes > 0) _timeUnit('m', padLef(minutes)),
        _timeUnit('s', padLef(seconds), true),
      ],
    );
  }

  Widget _timeUnit(String text, String time, [bool isLast = false]) {
    return Text(
      '${time}${text} ${isLast ? '' : '·'} ',
      style: widget.style,
    );
  }
}
