import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal_commons/commons.dart';
import 'package:flutter/material.dart';

class AddtionalMediaPlatforms extends StatefulWidget {
  final List<AnimeLink> links;
  final RelatedLinks? relatedLinks;
  const AddtionalMediaPlatforms(
    this.links, {
    Key? key,
    this.relatedLinks,
  }) : super(key: key);

  Iterable<AnimeLink> get _labeledLinks sync* {
    final names = <String>{};
    for (final link in [...links, ..._adaptRelatedLinks(relatedLinks)]) {
      final name = link.name.trim().toLowerCase();
      if (link.url.trim().isEmpty ||
          !RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(name) ||
          const {'link', 'unknown', 'other', 'website', 'streaming', 'more'}
              .contains(name)) continue;
      if (names.add(name)) yield link;
    }
  }

  bool get hasLinks => _labeledLinks.isNotEmpty;

  @override
  State<AddtionalMediaPlatforms> createState() =>
      _AddtionalMediaPlatformsState();
}

class _AddtionalMediaPlatformsState extends State<AddtionalMediaPlatforms> {
  @override
  Widget build(BuildContext context) {
    final categorizedLinks = <LinkType, List<AnimeLink>>{};
    for (final link in widget._labeledLinks) {
      categorizedLinks.putIfAbsent(link.linkType, () => []).add(link);
    }
    if (categorizedLinks.isEmpty) return const SizedBox.shrink();
    final displayedLinks = categorizedLinks[user.pref.preferredLinkType] ??
        categorizedLinks[LinkType.streaming] ??
        categorizedLinks[LinkType.availableAt] ??
        categorizedLinks[LinkType.resources] ??
        categorizedLinks[LinkType.otherLists]!;
    return SizedBox(
      height: 44,
      child: Material(
        color: Colors.transparent,
        elevation: 0,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          children: [
            ...displayedLinks.indexed.map((entry) => HiemalStagger(
                index: entry.$1,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _linkChip(context, entry.$2),
                ))),
            if (categorizedLinks.length > 1)
              _chip(context, Icons.more_horiz, S.of(context).moreLinks,
                  () async {
                await showModalBottomSheet(
                    context: context,
                    builder: (context) => DetailedLinks(
                          categorizedLinks: categorizedLinks,
                        ),
                    shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(20))));
                if (mounted) setState(() {});
              }, iconOnly: true),
          ],
        ),
      ),
    );
  }
}

AnimeLink _adaptLink(
  String url,
  String name, [
  String? imageUrl,
  LinkType type = LinkType.otherLists,
]) {
  return AnimeLink(
    name: name,
    url: url,
    linkType: type,
    imageUrl: imageUrl,
  );
}

List<AnimeLink> _adaptRelatedLinks(RelatedLinks? links) {
  if (links == null) return [];
  return [
    if (links.anilist != null)
      _adaptLink(
        links.anilist!,
        'Anilist',
        getDomainAsset('Anilist', 'other_list'),
      ),
    if (links.animePlanet != null)
      _adaptLink(
        links.animePlanet!,
        'AnimePlanet',
        getDomainAsset('AnimePlanet', 'other_list'),
      ),
    if (links.anisearch != null)
      _adaptLink(
        links.anisearch!,
        'Anisearch',
        getDomainAsset('Anisearch', 'other_list'),
      ),
    if (links.kitsu != null)
      _adaptLink(
        links.kitsu!,
        'Kitsu',
        getDomainAsset('Kitsu', 'other_list'),
      ),
  ];
}

Widget _linkChip(BuildContext context, AnimeLink link) {
  final icon = switch (link.linkType) {
    LinkType.streaming => Icons.play_circle_outline,
    LinkType.availableAt => Icons.menu_book_outlined,
    LinkType.resources => Icons.language,
    LinkType.otherLists => Icons.list_alt,
  };
  return _chip(context, icon, link.name.trim(), () => _onLinkTap(context, link));
}

Widget _chip(BuildContext context, IconData icon, String label, VoidCallback onTap,
    {bool iconOnly = false}) {
  final palette = HiemalPalette.of(context);
  return Tooltip(
    message: label,
    child: HiemalPressable(
      onTap: onTap,
      borderRadius: HiemalShape.pill,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: palette.drift,
          border: Border.all(color: palette.rimeStrong),
          borderRadius: HiemalShape.pill,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: palette.flurry),
          if (!iconOnly) ...[
            const SizedBox(width: 6),
            Text(label.toLowerCase(), style: TextStyle(
              fontFamily: 'Geist', fontSize: 12,
              fontWeight: FontWeight.w500, color: palette.flurry,
            )),
          ],
        ]),
      ),
    ),
  );
}

void _onLinkTap(BuildContext context, AnimeLink link) {
  return launchURLWithConfirmation(link.url, context: context);
}

class DetailedLinks extends StatefulWidget {
  final Map<LinkType, List<AnimeLink>> categorizedLinks;
  const DetailedLinks({
    super.key,
    required this.categorizedLinks,
  });

  @override
  State<DetailedLinks> createState() => _DetailedLinksState();
}

class _DetailedLinksState extends State<DetailedLinks> {
  final _linkTitleMap = {
    LinkType.resources: S.current.Resources,
    LinkType.availableAt: S.current.Available_At,
    LinkType.streaming: S.current.Streaming_Platforms,
    LinkType.otherLists: S.current.Other_Lists,
  };
  late List<MapEntry<LinkType, String>> _sortedEntries;

  @override
  void initState() {
    super.initState();
    _sortedEntries = _linkTitleMap.entries.toList()
      ..sort((a, b) => a.key == user.pref.preferredLinkType
          ? -1
          : b.key == user.pref.preferredLinkType
              ? 1
              : 0);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 700.0,
      child: Material(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SB.h30,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0),
                child: Row(
                  children: [
                    Text(S.of(context).moreLinks,
                        style: Theme.of(context).textTheme.titleLarge),
                    Spacer(),
                    HiemalPressScale(
                        child: IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.close),
                    ))
                  ],
                ),
              ),
              SB.h20,
              for (int i = 0; i < _sortedEntries.length; i++)
                if (!nullOrEmpty(
                    widget.categorizedLinks[_sortedEntries[i].key]))
                  ..._linkContent(_sortedEntries[i].key),
              SB.h60,
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _linkContent(LinkType type) {
    final header = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0),
      child: Row(
        children: [
          Text(_linkTitleMap[type] ?? S.current.UNKNOWN,
              style: Theme.of(context).textTheme.titleMedium),
          Spacer(),
          HiemalPressScale(
              child: Checkbox(
            value: type == user.pref.preferredLinkType,
            onChanged: (value) {
              if (value == true) {
                user.pref.preferredLinkType = type;
                user.setMetadata();
                setState(() {});
              }
            },
          )),
        ],
      ),
    );

    return [
      header,
      SB.h10,
      _buildLinkCards(widget.categorizedLinks[type] ?? []),
    ];
  }

  Widget _buildLinkCards(List<AnimeLink> streaming) {
    return SizedBox(
      height: 44,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 20.0),
        scrollDirection: Axis.horizontal,
        itemCount: streaming.length,
        itemBuilder: (context, index) => HiemalStagger(
          index: index,
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _linkChip(context, streaming[index]),
          ),
        ),
      ),
    );
  }

}
