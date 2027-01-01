import 'package:another_iptv_player/ui/widgets/arrow_scroller.dart';
import 'package:flutter/material.dart';

import 'poster_card.dart';
import '../../tv/tv_focus.dart';
import '../../tv/tv_mode.dart';
import '../../utils/app_themes.dart';

/// Tailles de vignettes selon la largeur de l'écran (téléphone / tablette).
class MediaSizes {
  final double screenWidth;

  const MediaSizes(this.screenWidth);

  factory MediaSizes.of(BuildContext context) =>
      MediaSizes(MediaQuery.sizeOf(context).width);

  bool get isTablet => screenWidth >= 600;

  double widthFor(PosterShape shape) {
    if (isTv) {
      return switch (shape) {
        PosterShape.poster => 132,
        PosterShape.landscape => 224,
        PosterShape.channel => 150,
      };
    }
    switch (shape) {
      case PosterShape.poster:
        return screenWidth >= 1000 ? 170 : (isTablet ? 148 : 112);
      case PosterShape.landscape:
        return isTablet ? 280 : 210;
      case PosterShape.channel:
        return isTablet ? 150 : 118;
    }
  }

  double get gutter => isTablet ? 24 : 16;
}

/// Rangée horizontale façon plateforme de streaming : titre + vignettes.
class MediaRow<T> extends StatelessWidget {
  final String title;
  final List<T> items;
  final PosterShape shape;
  final Widget Function(BuildContext context, T item, double width) itemBuilder;
  final VoidCallback? onSeeAll;

  const MediaRow({
    super.key,
    required this.title,
    required this.items,
    required this.itemBuilder,
    this.shape = PosterShape.poster,
    this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final sizes = MediaSizes.of(context);
    final width = sizes.widthFor(shape);
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SectionHeader(
            title: title,
            // Télé : « Tout voir » est au bout de la rangée, pour ne pas
            // s'arrêter sur chaque titre en descendant.
            onTap: isTv ? null : onSeeAll,
            gutter: sizes.gutter,
          ),
          SizedBox(
            height: shape.heightFor(width),
            child: ArrowScroller(
              builder: (context, scrollCtrl) => ListView.separated(
                controller: scrollCtrl,
                scrollDirection: Axis.horizontal,
                // Télé : le contour de la vignette choisie dépasse un peu.
                clipBehavior: isTv ? Clip.none : Clip.hardEdge,
                padding: EdgeInsets.symmetric(horizontal: sizes.gutter),
                itemCount: items.length + (isTv && onSeeAll != null ? 1 : 0),
                separatorBuilder: (_, __) => SizedBox(width: isTv ? 16 : 10),
                itemBuilder: (context, i) => i == items.length
                    ? _SeeAllCard(width: width, shape: shape, onTap: onSeeAll!)
                    : itemBuilder(context, items[i], width),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Télé : dernière vignette d'une rangée, ouvre la catégorie entière.
class _SeeAllCard extends StatelessWidget {
  final double width;
  final PosterShape shape;
  final VoidCallback onTap;

  const _SeeAllCard({
    required this.width,
    required this.shape,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: width,
        height: shape == PosterShape.poster ? width * 1.5 : width * 0.6,
        child: TvFocusRing(
          radius: 10,
          child: Material(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.grid_view_rounded,
                    color: AppColors.pink,
                    size: 28,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tout voir',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onTap;
  final double gutter;

  const SectionHeader({
    super.key,
    required this.title,
    this.onTap,
    this.gutter = 16,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final header = Padding(
      padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 10),
      child: Row(
        children: [
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                letterSpacing: -0.2,
              ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 2),
            Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ],
      ),
    );
    // Télé : un titre sans action ne doit pas arrêter la sélection.
    if (isTv && onTap == null) return header;
    return InkWell(onTap: onTap, child: header);
  }
}
