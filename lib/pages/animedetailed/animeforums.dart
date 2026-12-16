import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:auto_size_text/auto_size_text.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/screens/forumposts.dart';
import 'package:hiemal/widgets/slivers.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';

import '../../main.dart';

class AnimeSubForum extends StatelessWidget {
  final animeId;
  final ForumTopicsHtml topicsHtml;
  final double horizPadding;
  AnimeSubForum(
      {required this.topicsHtml, this.animeId, required this.horizPadding});
  @override
  Widget build(BuildContext context) {
    final onTap = (ForumHtml? topic) => gotoPage(
          context: context,
          newPage: ForumPostsScreen(
            topic: ForumTopicsData(
              id: topic?.topicId,
              title: topic?.title,
              numberOfPosts: int.tryParse(
                  topic?.replies?.replaceAll(" replies", "") ?? ''),
              createdAt: DateTime.tryParse(topic?.createdTime ?? ''),
              createdBy: ForumUser(
                  forumAvatar: null, id: null, name: topic?.createdByName),
              lastPostCreatedBy: ForumUser(
                  forumAvatar: null, id: null, name: topic?.lastPostBy),
              lastPostCreatedAt: DateTime.tryParse(topic?.lastPostTime ?? '?'),
            ),
          ),
        );
    Widget _buildForumWidget(ForumHtml topic) {
      return Container(
        height: 100,
        padding: const EdgeInsets.only(bottom: 12),
        child: Card(
          elevation: 0,
          color: HiemalPalette.of(context).drift,
          shape: RoundedRectangleBorder(borderRadius: HiemalShape.card,
            side: BorderSide(color: HiemalPalette.of(context).rime)),
          child: HiemalPressable(
            onTap: () => onTap(topic),
            borderRadius: HiemalShape.card,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                AvatarWidget(height: 40, width: 40, username: topic.createdByName),
                const SizedBox(width: 12),
                Expanded(child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: AutoSizeText(
                      topic.title ?? "Title",
                        style: forumTitleStyle(context),
                      textAlign: TextAlign.start,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (topic.lastPostBy != null && topic.lastPostTime != null)
                    Text(
                      (topic.lastPostBy ?? "?") +
                          " · " +
                          (topic.lastPostTime ?? "?"),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: forumMetaStyle(context),
                    ),
                ],
              ))]),
            ),
          ),
        ),
      );
    }

    final length = topicsHtml.data!.length;
    final pageController =
        PageController(initialPage: 0, viewportFraction: .89);
    final noOfPages = (length / 3).ceilToDouble().toInt();
    final lastPage = noOfPages - 1;

    return Container(
      height: (noOfPages == 1 && length != 3) ? (length == 1 ? 100 : 200) : 300,
      child: PageView.builder(
        itemCount: noOfPages,
        controller: pageController,
        itemBuilder: ((context, pageIndex) {
          return Padding(
            padding: EdgeInsets.only(
              left: pageIndex == 0 ? horizPadding : 7,
              right: pageIndex == lastPage ? horizPadding : 7,
            ),
            child: CustomScrollWrapper(
            [
              SliverList(
                  delegate: SliverChildBuilderDelegate(
                (context, i) => HiemalStagger(
                    index: i,
                    child:
                        _buildForumWidget(topicsHtml.data![pageIndex * 3 + i])),
                childCount: pageIndex == lastPage
                    ? (length % 3 == 0 ? 3 : length % 3)
                    : 3,
              ))
            ],
            shrink: true,
            ),
          );
        }),
      ),
    );
  }
}
