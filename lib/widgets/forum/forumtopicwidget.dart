import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/hiemal/stagger.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/pages/userpage.dart';
import 'package:hiemal/screens/forumposts.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/screens/plainscreen.dart';
import 'package:hiemal/widgets/loading/shimmerwidget.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constant.dart';

class ForumTopicsList extends StatelessWidget {
  final List<ForumTopicsData>? topics;
  final bool showViewAllButton;
  final Function? onPressed;
  final bool shrinkWrap;
  final EdgeInsets? padding;
  final VoidCallback? onUiChange;
  final int shimmerItemCount;
  final int? showMax;
  const ForumTopicsList({
    Key? key,
    this.topics,
    this.onPressed,
    this.padding,
    this.shrinkWrap = true,
    this.onUiChange,
    this.shimmerItemCount = 6,
    this.showViewAllButton = false,
    this.showMax,
  }) : super(key: key);
  @override
  Widget build(BuildContext context) {
    return topics == null
        ? ShimmerWidget(
            itemCount: shimmerItemCount,
          )
        : topics!.isEmpty
            ? showNoContent()
            : ListView(
                shrinkWrap: shrinkWrap,
                padding: EdgeInsets.zero,
                physics:
                    shrinkWrap ? const NeverScrollableScrollPhysics() : null,
                children: [
                  _forumList(),
                  if (showViewAllButton) SB.h20,
                  if (showViewAllButton)
                    longButton(
                        text: S.current.View_All,
                        onPressed: () {
                          if (onPressed != null) onPressed!();
                        })
                ],
              );
  }

  static const complexForums = [1885985, 1886113, 1983768];

  Widget _forumList() {
    var _list = topics?.where((data) => !complexForums.contains(data.id)) ?? [];
    if (showMax != null && showMax! < _list.length) {
      _list = _list.toList().getRange(0, showMax!);
    }
    return ListView(
      shrinkWrap: true,
      padding: padding,
      physics: const NeverScrollableScrollPhysics(),
      children: _list.indexed
          .map((entry) => ForumTopicWidget(
                index: entry.$1,
                topic: entry.$2,
                onUiChange: onUiChange,
              ))
          .toList(),
    );
  }
}

class ForumTopicWidget extends StatelessWidget {
  final ForumTopicsData topic;
  final DateFormat dateFormat = new DateFormat('EEE, MMM d, yyyy');
  final VoidCallback? onUiChange;
  final Function(ForumTopicsData)? onTopicSelect;
  final bool isSelected;
  final int index;
  ForumTopicWidget(
      {required this.topic,
      this.index = 0,
      this.onUiChange,
      this.onTopicSelect,
      this.isSelected = false});
  @override
  Widget build(BuildContext context) {
    final p = HiemalPalette.of(context);
    final author = topic.createdBy;
    return HiemalStagger(index: index, child: HiemalPressScale(child: Card(
      margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
      elevation: 0,
      color: p.drift,
      shape: RoundedRectangleBorder(borderRadius: HiemalShape.card,
          side: BorderSide(color: isSelected ? p.glacier : p.rime)),
      child: InkWell(
        borderRadius: HiemalShape.card,
        onTap: () {
          if (onTopicSelect != null) {
            onTopicSelect!(topic);
          } else {
            gotoPage(
                context: context,
                newPage: ForumPostsScreen(
                  topic: topic,
                  onUiChange: onUiChange,
                ));
          }
        },
        onLongPress: () {
          if (topic?.lastPostCreatedAt != null) {
            showToast(
                "${S.current.Last_Post_by} ${topic?.lastPostCreatedBy?.name ?? 'User'} - ${dateFormat.format(topic.lastPostCreatedAt!)}");
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AvatarWidget(width: 40, height: 40, username: author?.name,
                url: author?.id == null ? null : getUserImage(author!.id!)),
              const SizedBox(width: 12),
              Expanded(
                child: ForumPostHeader(
                  forumTopic: topic,
                  dateFormat: dateFormat,
                ),
              ),
            ],
          ),
        ),
      ),
    )));
  }

  Expanded _bottom(String formattedDate, BuildContext context) {
    return Expanded(
      child: Container(
        height: 90,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(
              height: 10,
            ),
            const SizedBox(
              height: 10,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    iconAndText(Icons.date_range, formattedDate),
                    const SizedBox(
                      width: 12,
                    ),
                    iconAndText(
                        Icons.book_rounded, topic.numberOfPosts.toString(),
                        width: 6),
                  ],
                ),
                const SizedBox(
                  width: 12,
                ),
                GestureDetector(
                  onTap: () {
                    if (topic?.lastPostCreatedBy?.name != null)
                      gotoPage(
                          context: context,
                          newPage: PlainScreen(
                            title: topic?.lastPostCreatedBy?.name ?? '',
                            child: UserPage(
                              initalPageIndex: 1,
                              username: topic?.lastPostCreatedBy?.name ?? '',
                            ),
                          ));
                  },
                  child: iconAndText(
                    Icons.person_outline,
                    topic?.lastPostCreatedBy?.name,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // const SizedBox(
                //   width: 12,
                // )
              ],
            ),
            Divider(thickness: 1.0),
          ],
        ),
      ),
    );
  }
}
