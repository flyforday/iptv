import 'package:flutter/material.dart';
import 'package:another_iptv_player/models/playlist_content_model.dart';
import 'package:another_iptv_player/utils/responsive_helper.dart';

import 'package:another_iptv_player/models/content_type.dart';
import 'package:another_iptv_player/ui/widgets/poster_card.dart';

import 'package:another_iptv_player/utils/helpers.dart';

import '../content_card.dart';
import '../../tv/tv_mode.dart';

class ContentGrid extends StatelessWidget {
  final List<ContentItem> items;
  final Function(ContentItem) onItemTap;

  const ContentGrid({
    super.key,
    required this.items,
    required this.onItemTap,
  });

  @override
  Widget build(BuildContext context) {
    // Chaînes : logos larges et bas ; films et séries : affiches 2:3.
    // La hauteur des cases suit la forme réelle des vignettes, pour éviter
    // les grands vides entre les lignes.
    final isChannels =
        items.isNotEmpty &&
        items.every((i) => i.contentType == ContentType.liveStream);
    final shape = isChannels ? PosterShape.channel : PosterShape.poster;
    return LayoutBuilder(
      builder: (context, box) {
        final padding = isTv ? 28.0 : 16.0;
        final spacing = isTv ? 16.0 : 10.0;
        final count = ResponsiveHelper.getCrossAxisCount(context);
        // Place pour la barre de défilement, toujours visible sur ordinateur.
        final right = isDesktop ? padding + 14 : padding;
        final cellWidth =
            (box.maxWidth - padding - right - spacing * (count - 1)) / count;
        final cellHeight = shape.heightFor(cellWidth) + 4;
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(padding, padding, right, padding),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: count,
            childAspectRatio: cellWidth / cellHeight,
            crossAxisSpacing: spacing,
            mainAxisSpacing: isTv ? 18 : 12,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) => ContentCard(
            content: items[index],
            width: cellWidth,
            onTap: () => onItemTap(items[index]),
          ),
        );
      },
    );
  }
}
