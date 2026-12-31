import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../utils/app_themes.dart';
import '../../utils/title_cleaner.dart';
import 'app_image.dart';
import 'poster_card.dart';
import '../../tv/tv_focus.dart';
import '../../tv/tv_mode.dart';

/// Affiche « à la une » en haut de l'accueil. Volontairement basse pour que
/// les rangées de contenu soient visibles sans défiler.
class HeroBanner extends StatelessWidget {
  final String title;

  /// Affiche verticale (jaquette).
  final String? posterUrl;

  /// Image large, quand le fournisseur en donne une (séries).
  final String? backdropUrl;
  final String? tagline;

  /// Hauteur occupée en haut par la barre transparente : le texte n'y monte
  /// jamais.
  final double topInset;
  final VoidCallback onPlay;
  final VoidCallback onInfo;
  final VoidCallback? onToggleList;
  final bool inList;

  const HeroBanner({
    super.key,
    required this.title,
    required this.posterUrl,
    required this.onPlay,
    required this.onInfo,
    this.backdropUrl,
    this.topInset = 0,
    this.tagline,
    this.onToggleList,
    this.inList = false,
  });

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    // L'affiche reste toujours sombre (texte blanc sur l'image) ; en mode
    // clair elle se termine par des coins arrondis au lieu d'un fondu gris.
    return Theme(
      data: AppThemes.darkTheme,
      child: Builder(builder: (context) => _build(context, light)),
    );
  }

  Widget _build(BuildContext context, bool light) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 600;
    // Hauteur minimale : la bannière ne grandit que si le texte l'exige
    // (titre long, grands caractères).
    final minHeight = wide
        ? (size.height * 0.36).clamp(240.0, 340.0).roundToDouble()
        : (size.height * 0.40).clamp(300.0, 360.0).roundToDouble();
    final radius = light
        ? const BorderRadius.vertical(bottom: Radius.circular(28))
        : BorderRadius.zero;
    final hasBackdrop = backdropUrl?.isNotEmpty == true;
    // Sur grand écran, une jaquette étirée sur toute la largeur serait
    // illisible : elle est montrée entière à droite, sur un fond flou.
    final showPoster = wide && !hasBackdrop;

    return ClipRRect(
      borderRadius: radius,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Positioned.fill(
              child: _HeroBackground(
                url: hasBackdrop ? backdropUrl : posterUrl,
                wide: wide,
                blurred: showPoster,
                light: light,
              ),
            ),
            if (showPoster)
              Positioned(
                right: 40,
                top: topInset + 4,
                bottom: 20,
                child: AspectRatio(
                  aspectRatio: 2 / 3,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: AppImage(
                      url: posterUrl,
                      fallback: (context) => TitleArt(title: title),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                wide ? 24 : 20,
                topInset + 4,
                showPoster ? 220 : 20,
                wide ? 20 : 12,
              ),
              child: Align(
                alignment: wide ? Alignment.bottomLeft : Alignment.bottomCenter,
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: wide
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Text(
                        cleanTitle(title),
                        textAlign: wide ? TextAlign.start : TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          height: 1.05,
                          shadows: const [
                            Shadow(blurRadius: 18, color: Color(0x66000000)),
                          ],
                        ),
                      ),
                      if (tagline != null && tagline!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          tagline!,
                          textAlign: wide ? TextAlign.start : TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.85,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      // Grands caractères : les boutons rétrécissent au lieu de déborder.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (onToggleList != null) ...[
                              _RoundAction(
                                icon: inList
                                    ? Icons.check_rounded
                                    : Icons.add_rounded,
                                label: 'Ma liste',
                                onTap: onToggleList!,
                              ),
                              const SizedBox(width: 18),
                            ],
                            FilledButton.icon(
                              autofocus: isTv,
                              onPressed: onPlay,
                              icon: const Icon(
                                Icons.play_arrow_rounded,
                                size: 26,
                              ),
                              label: const Text('Lecture'),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  0,
                                  26,
                                  0,
                                ),
                              ),
                            ),
                            const SizedBox(width: 18),
                            _RoundAction(
                              icon: Icons.info_outline_rounded,
                              label: 'Infos',
                              onTap: onInfo,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Image de fond et dégradés qui gardent la barre du haut et le texte lisibles.
class _HeroBackground extends StatelessWidget {
  final String? url;
  final bool wide;
  final bool blurred;
  final bool light;

  const _HeroBackground({
    required this.url,
    required this.wide,
    required this.blurred,
    required this.light,
  });

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    Widget image = AppImage(
      url: url,
      // Cadrage un peu haut : c'est là que sont les visages.
      alignment: const Alignment(0, -0.5),
      // Télé : une image minuscule agrandie donne le flou sans calcul.
      cacheWidth: isTv && blurred ? 24 : null,
      // Sans titre : il est déjà écrit par-dessus.
      fallback: (context) => const TitleArt(title: ''),
    );
    if (blurred && !isTv) {
      image = RepaintBoundary(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(
            sigmaX: 28,
            sigmaY: 28,
            tileMode: TileMode.clamp,
          ),
          child: image,
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: bg),
        if (wide && !blurred)
          // Image large calée à droite, le texte reste sur le fond sombre.
          Align(
            alignment: Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.72,
              heightFactor: 1,
              child: image,
            ),
          )
        else
          image,
        if (wide)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  bg.withValues(alpha: blurred ? 0.8 : 1),
                  bg.withValues(alpha: blurred ? 0.7 : 1),
                  bg.withValues(alpha: blurred ? 0.3 : 0),
                ],
                stops: const [0, 0.28, 0.75],
              ),
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.5),
                Colors.transparent,
                bg.withValues(alpha: wide ? 0.15 : 0.7),
                bg.withValues(alpha: light ? (wide ? 0.4 : 0.92) : 1),
              ],
              stops: const [0, 0.32, 0.68, 1],
            ),
          ),
        ),
      ],
    );
  }
}

class _RoundAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _RoundAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TvFocusRing(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 26, color: theme.colorScheme.onSurface),
              const SizedBox(height: 2),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
