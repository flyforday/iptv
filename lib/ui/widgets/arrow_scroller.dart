import 'package:flutter/material.dart';

import '../../utils/helpers.dart';

/// Rangée qui défile de côté, avec des flèches cliquables sur ordinateur
/// (pas besoin de savoir faire défiler horizontalement avec le pavé tactile).
/// Sur téléphone et tablette, on garde le simple glissement du doigt.
class ArrowScroller extends StatefulWidget {
  /// Construit la liste horizontale avec le contrôleur fourni.
  final Widget Function(BuildContext context, ScrollController controller)
  builder;

  /// Petites flèches (pour une rangée de boutons ou de puces).
  final bool compact;

  const ArrowScroller({super.key, required this.builder, this.compact = false});

  @override
  State<ArrowScroller> createState() => _ArrowScrollerState();
}

class _ArrowScrollerState extends State<ArrowScroller> {
  final _controller = ScrollController();
  bool _canLeft = false;
  bool _canRight = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_update);
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
  }

  @override
  void dispose() {
    _controller.removeListener(_update);
    _controller.dispose();
    super.dispose();
  }

  void _update() {
    if (!mounted || !_controller.hasClients) return;
    final p = _controller.position;
    if (!p.hasContentDimensions) return;
    final left = p.pixels > p.minScrollExtent + 1;
    final right = p.pixels < p.maxScrollExtent - 1;
    if (left != _canLeft || right != _canRight) {
      setState(() {
        _canLeft = left;
        _canRight = right;
      });
    }
  }

  void _scroll(int direction) {
    if (!_controller.hasClients) return;
    final p = _controller.position;
    final target = (p.pixels + direction * p.viewportDimension * 0.8).clamp(
      p.minScrollExtent,
      p.maxScrollExtent,
    );
    _controller.animateTo(
      target,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _update());
        return false;
      },
      child: widget.builder(context, _controller),
    );
    if (!isDesktop) return list;
    return Stack(
      children: [
        list,
        if (_canLeft)
          Positioned(
            left: 4,
            top: 0,
            bottom: 0,
            child: Center(
              child: _ArrowButton(
                icon: Icons.chevron_left_rounded,
                compact: widget.compact,
                tooltip: 'Précédent',
                onTap: () => _scroll(-1),
              ),
            ),
          ),
        if (_canRight)
          Positioned(
            // Laisse la place à la barre de défilement verticale.
            right: 20,
            top: 0,
            bottom: 0,
            child: Center(
              child: _ArrowButton(
                icon: Icons.chevron_right_rounded,
                compact: widget.compact,
                tooltip: 'Suivant',
                onTap: () => _scroll(1),
              ),
            ),
          ),
      ],
    );
  }
}

class _ArrowButton extends StatelessWidget {
  final IconData icon;
  final bool compact;
  final String tooltip;
  final VoidCallback onTap;

  const _ArrowButton({
    required this.icon,
    required this.compact,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final size = compact ? 34.0 : 52.0;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.72),
        shape: CircleBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.5)),
        ),
        elevation: 4,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, color: Colors.white, size: size * 0.75),
          ),
        ),
      ),
    );
  }
}
