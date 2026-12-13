import 'package:flutter/material.dart';

import '../../utils/app_themes.dart';
import '../../utils/helpers.dart';

/// Sur ordinateur : barres de défilement verticales larges et toujours
/// visibles (pas seulement au survol), qu'on peut attraper à la souris.
/// Les rangées horizontales ont des flèches à la place (ArrowScroller).
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (!isDesktop) return super.buildScrollbar(context, child, details);
    if (axisDirectionToAxis(details.direction) == Axis.horizontal) {
      return child;
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ScrollbarTheme(
      data: desktopScrollbarTheme(dark: dark),
      child: Scrollbar(
        controller: details.controller,
        thumbVisibility: true,
        trackVisibility: true,
        interactive: true,
        thickness: 12,
        radius: const Radius.circular(6),
        child: child,
      ),
    );
  }
}

/// Couleurs des barres de défilement sur ordinateur.
ScrollbarThemeData desktopScrollbarTheme({required bool dark}) {
  return ScrollbarThemeData(
    thumbVisibility: const WidgetStatePropertyAll(true),
    trackVisibility: const WidgetStatePropertyAll(true),
    thickness: const WidgetStatePropertyAll(12),
    radius: const Radius.circular(6),
    thumbColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.dragged) ||
              states.contains(WidgetState.hovered)
          ? AppColors.pink
          : AppColors.pink.withValues(alpha: 0.75),
    ),
    trackColor: WidgetStatePropertyAll(
      (dark ? Colors.white : Colors.black).withValues(alpha: 0.10),
    ),
    trackBorderColor: const WidgetStatePropertyAll(Colors.transparent),
  );
}
