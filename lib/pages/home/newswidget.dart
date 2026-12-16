import 'package:hiemal/constant.dart';
import 'package:hiemal/screens/featurescreen.dart';
import 'package:hiemal/theme/design_system.dart';
import 'package:hiemal/widgets/avatarwidget.dart';
import 'package:hiemal/widgets/hiemal/pressable.dart';
import 'package:hiemal/widgets/common/image_preview.dart';
import 'package:hiemal/widgets/hiemal/skeleton.dart';
import 'package:hiemal/widgets/shimmecolor.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';
import 'package:hiemal/widgets/featured/tagswidget.dart';

class HomePageNewsWidget extends StatelessWidget {
  final List<FeaturedBaseNode?> featuredList;
  const HomePageNewsWidget(this.featuredList, {Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return SizedBox(
      height: 196,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: HiemalShape.padScreen),
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemCount: featuredList.length,
        scrollDirection: Axis.horizontal,
        itemBuilder: (context, index) {
          final node = featuredList[index]?.featured;
          return SizedBox(
            width: 320,
            child: ShimmerConditionally(
              showShimmer: node == null,
              child: Material(
                color: palette.drift,
                shape: RoundedRectangleBorder(
                  borderRadius: HiemalShape.card,
                  side: BorderSide(color: palette.rime),
                ),
                clipBehavior: Clip.antiAlias,
                child: HiemalHover(
                  enabled: node != null,
                  child: InkWell(
                    onTap: () {
                      var id = node?.id;
                      if (id != null)
                        gotoPage(
                            context: context,
                            newPage: FeaturedScreen(
                              category: 'news',
                              featureTitle: node?.title,
                              id: id,
                              imgUrl: node?.mainPicture?.large,
                            ));
                    },
                    child: node == null
                        ? const _NewsSkeletonCard()
                        : NewsTile(
                            node: node, radius: HiemalShape.radiusPoster),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class NewsTile extends StatelessWidget {
  final Featured node;
  final double radius;
  final bool compact;
  final bool enableTagClicks;

  const NewsTile({
    Key? key,
    required this.node,
    this.radius = 12.0,
    this.compact = false,
    this.enableTagClicks = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final palette = HiemalPalette.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          child: AvatarWidget(
            height: compact ? 120 : 172,
            width: compact ? 80 : 116,
            url: node.mainPicture?.large,
            onTap: () => zoomInImage(context, node.mainPicture?.large ?? ''),
            radius: BorderRadius.circular(radius),
            useUserImageOnError: false,
            userRoundBorderforLoading: false,
          ),
        ),
        Expanded(
          child: Padding(
            padding: compact
                ? const EdgeInsets.symmetric(vertical: 14, horizontal: 2)
                : const EdgeInsetsDirectional.fromSTEB(0, 12, 12, 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (compact)
                  title(node.title, fontSize: 16, opacity: 1)
                else
                  Flexible(
                    child: Text(
                      node.title ?? '',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Geist',
                        fontSize: 15,
                        height: 20 / 15,
                        fontWeight: FontWeight.w700,
                        color: palette.glacier,
                      ),
                    ),
                  ),
                SB.h10,
                Expanded(
                  child: compact
                      ? title(node.summary,
                          textOverflow: TextOverflow.fade, fontSize: 12)
                      : Text(
                          node.summary ?? '',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 13,
                            height: 18 / 13,
                            fontWeight: FontWeight.w500,
                            color: palette.flurry,
                          ),
                        ),
                ),
                SB.h10,
                if (enableTagClicks && node.tags != null)
                  Container(
                    height: 40,
                    margin: EdgeInsets.only(bottom: 5),
                    child: TagsWidget(
                      tags: node.tags!,
                      category: 'news',
                    ),
                  )
                else if (!compact)
                  Text(
                    node.tags?.join(', ') ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 11,
                      height: 16 / 11,
                      fontWeight: FontWeight.w500,
                      color: palette.flurry,
                    ),
                  )
                else
                  Container(
                    height: 15,
                    alignment: Alignment.topLeft,
                    child: title(
                      node.tags?.join(', '),
                      fontSize: 11,
                      textOverflow: TextOverflow.ellipsis,
                    ),
                  )
              ],
            ),
          ),
        )
      ],
    );
  }
}

/// Skeleton shown while a news tile has no node yet: same 320x196 card
/// layout as the loaded tile, so the row never flashes empty.
class _NewsSkeletonCard extends StatelessWidget {
  const _NewsSkeletonCard();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Padding(
          padding: EdgeInsets.all(12),
          child: HiemalSkeletonPoster(width: 116, height: 172),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(0, 12, 12, 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HiemalSkeletonLine(height: 14),
                SizedBox(height: 10),
                HiemalSkeletonLine(height: 10),
                SizedBox(height: 6),
                HiemalSkeletonLine(width: 110, height: 10),
                SizedBox(height: 10),
                HiemalSkeletonLine(width: 70, height: 10),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
