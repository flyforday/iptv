import 'package:flutter/material.dart';

import '../../utils/app_themes.dart';
import '../widgets/media_row.dart';
import '../../tv/tv_focus.dart';

/// Entrée du guide, en haut de l'onglet TV.
class GuideBanner extends StatelessWidget {
  final VoidCallback onTap;

  const GuideBanner({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gutter = MediaSizes.of(context).gutter;
    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 18),
      child: TvFocusRing(
        radius: 14,
        child: Material(
          color: theme.colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            onTap: onTap,
            minTileHeight: 68,
            leading: const Icon(
              Icons.history_rounded,
              color: AppColors.pink,
              size: 30,
            ),
            title: const Text(
              'Guide et replay',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: const Text('Revois les programmes des derniers jours'),
            trailing: const Icon(Icons.chevron_right_rounded),
          ),
        ),
      ),
    );
  }
}
