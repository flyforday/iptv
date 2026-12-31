import 'package:flutter/material.dart';

import '../../models/category_view_model.dart';
import '../../models/playlist_content_model.dart';
import '../../utils/title_cleaner.dart';
import '../widgets/media_row.dart';
import '../widgets/poster_card.dart';
import '../../tv/tv_mode.dart';

/// Onglet Films / Séries / TV : une rangée par catégorie.
class CatalogView extends StatelessWidget {
  final List<CategoryViewModel> categories;
  final PosterShape shape;
  final void Function(ContentItem item) onOpen;
  final void Function(CategoryViewModel category) onSeeAll;
  final String emptyMessage;

  /// Affiché au-dessus des rangées et défile avec elles.
  final Widget? header;

  const CatalogView({
    super.key,
    required this.categories,
    required this.onOpen,
    required this.onSeeAll,
    this.shape = PosterShape.poster,
    this.emptyMessage = 'Rien à afficher pour le moment.',
    this.header,
  });

  @override
  Widget build(BuildContext context) {
    if (categories.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            emptyMessage,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.only(top: isTv ? 28 : 8, bottom: 24),
      itemCount: categories.length + (header == null ? 0 : 1),
      itemBuilder: (context, i) {
        if (header != null && i == 0) return header!;
        final category = categories[header == null ? i : i - 1];
        return MediaRow<ContentItem>(
          title: cleanTitle(category.category.categoryName),
          items: shape == PosterShape.channel
              ? category.contentItems
              : groupVersions(
                  category.contentItems,
                  (i) => i.name,
                  identityOf: (i) => yearOf(i.seriesStream?.releaseDate),
                ),
          shape: shape,
          onSeeAll: () => onSeeAll(category),
          itemBuilder: (context, item, width) => PosterCard(
            title: item.name,
            imageUrl: item.imagePath,
            width: width,
            shape: shape,
            hasReplay: item.liveStream?.hasReplay ?? false,
            onTap: () => onOpen(item),
          ),
        );
      },
    );
  }
}
