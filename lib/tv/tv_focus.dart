import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/app_themes.dart';
import 'tv_mode.dart';

final _okKeys = {
  LogicalKeyboardKey.select,
  LogicalKeyboardKey.enter,
  LogicalKeyboardKey.numpadEnter,
  LogicalKeyboardKey.gameButtonA,
};

/// Touche OK de la télécommande.
bool isOkKey(LogicalKeyboardKey key) => _okKeys.contains(key);

/// Couleur du contour de l'élément sélectionné.
Color tvFocusColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Colors.white
    : AppColors.pinkDark;

/// Zone de navigation : haut et bas restent dans la zone (menu ou contenu).
class TvZone extends StatelessWidget {
  final bool isMenu;
  final Widget child;

  const TvZone({super.key, required this.child, this.isMenu = false});

  static TvZone? of(FocusNode node) =>
      node.context?.findAncestorWidgetOfExactType<TvZone>();

  @override
  Widget build(BuildContext context) => child;
}

/// Déplacements à la télécommande. Haut et bas vont toujours à la ligne la
/// plus proche, même si elle est plus courte ; l'élément choisi est ramené
/// vers le milieu de l'écran.
class TvTraversalPolicy extends ReadingOrderTraversalPolicy {
  TvTraversalPolicy() : super(requestFocusCallback: _focusAndReveal);

  static void _focusAndReveal(
    FocusNode node, {
    ScrollPositionAlignmentPolicy? alignmentPolicy,
    double? alignment,
    Duration? duration,
    Curve? curve,
  }) => focus(node);

  static void focus(FocusNode node) {
    node.requestFocus();
    // Chaque liste ramène ce qu'elle contient directement : la rangée amène la
    // vignette, puis la page amène la rangée.
    BuildContext? context = node.context;
    while (context != null) {
      final box = context.findRenderObject();
      final list = Scrollable.maybeOf(context);
      if (box == null || list == null) return;
      final vertical = axisDirectionToAxis(list.axisDirection) == Axis.vertical;
      list.position.ensureVisible(
        box,
        alignment: vertical ? 0.5 : 0.15,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
      context = list.context;
    }
  }

  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    final scope = currentNode.nearestScope;
    final current = scope?.focusedChild;
    if (scope == null || current == null || current.context == null) {
      return super.inDirection(currentNode, direction);
    }
    final next = _find(current, scope, direction);
    if (next == null) return false;
    focus(next);
    return true;
  }

  FocusNode? _find(
    FocusNode current,
    FocusScopeNode scope,
    TraversalDirection direction,
  ) {
    final from = current.rect;
    final zone = TvZone.of(current);
    final nodes = [
      for (final n in scope.traversalDescendants)
        if (n != current && n.context != null && !n.rect.isEmpty) n,
    ];

    switch (direction) {
      case TraversalDirection.up:
      case TraversalDirection.down:
        final down = direction == TraversalDirection.down;
        final ahead = nodes
            .where((n) => TvZone.of(n) == zone)
            .where(
              (n) => down
                  ? n.rect.top >= from.center.dy &&
                        n.rect.center.dy > from.bottom - 1
                  : n.rect.bottom <= from.center.dy &&
                        n.rect.center.dy < from.top + 1,
            )
            .toList();
        if (ahead.isEmpty) return null;
        double gap(FocusNode n) =>
            down ? n.rect.top - from.bottom : from.top - n.rect.bottom;
        ahead.sort((a, b) => gap(a).compareTo(gap(b)));
        final first = ahead.first.rect;
        final line = ahead.where(
          (n) => n.rect.top < first.bottom - 1 && n.rect.bottom > first.top + 1,
        );
        return _closest(line, (n) => _gapX(from, n.rect));
      case TraversalDirection.left:
      case TraversalDirection.right:
        final right = direction == TraversalDirection.right;
        final ahead = nodes.where(
          (n) => right
              ? n.rect.center.dx > from.center.dx &&
                    n.rect.left >= from.center.dx
              : n.rect.center.dx < from.center.dx &&
                    n.rect.right <= from.center.dx,
        );
        double dx(FocusNode n) => (n.rect.center.dx - from.center.dx).abs();
        // Même rangée d'abord : ses vignettes déjà défilées passent sous le menu.
        final row = Scrollable.maybeOf(current.context!, axis: Axis.horizontal);
        final sameRow = row == null
            ? const <FocusNode>[]
            : ahead.where(
                (n) =>
                    Scrollable.maybeOf(n.context!, axis: Axis.horizontal) ==
                    row,
              );
        final sameLine = ahead.where(
          (n) =>
              TvZone.of(n) == zone &&
              n.rect.top < from.bottom - 1 &&
              n.rect.bottom > from.top + 1,
        );
        final otherZone = ahead.where((n) => TvZone.of(n) != zone);
        return _closest(sameRow, dx) ??
            _closest(sameLine, dx) ??
            _closest(
              otherZone.where(_onScreen),
              (n) => (n.rect.center.dy - from.center.dy).abs() + dx(n) / 10,
            );
    }
  }

  static bool _onScreen(FocusNode n) =>
      n.rect.right > 0 && n.rect.bottom > 0 && n.rect.top < 2000;

  static double _gapX(Rect from, Rect to) {
    final overlap = to.left <= from.center.dx && to.right >= from.center.dx;
    return overlap ? 0 : (to.center.dx - from.center.dx).abs();
  }

  static FocusNode? _closest(
    Iterable<FocusNode> nodes,
    double Function(FocusNode) distance,
  ) {
    FocusNode? best;
    var min = double.infinity;
    for (final n in nodes) {
      final d = distance(n);
      if (d < min) {
        min = d;
        best = n;
      }
    }
    return best;
  }
}

/// Enveloppe toute l'app sur une télé : taille de référence identique sur
/// toutes les télés, grands textes, flèches de la télécommande, et toujours
/// un élément sélectionné à l'écran.
class TvFrame extends StatefulWidget {
  static const width = 960.0;
  static const textScale = 1.18;

  final Widget child;

  const TvFrame({super.key, required this.child});

  @override
  State<TvFrame> createState() => _TvFrameState();
}

class _TvFrameState extends State<TvFrame> {
  final _policy = TvTraversalPolicy();
  Timer? _keeper;
  int _waited = 0;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    _keeper = Timer.periodic(
      const Duration(milliseconds: 200),
      (_) => _keepFocus(),
    );
  }

  @override
  void dispose() {
    _keeper?.cancel();
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;
    super.dispose();
  }

  /// Écran qui vient de s'ouvrir, ou élément sélectionné disparu : choisit le
  /// premier élément du contenu, sinon on ne saurait pas où l'on est.
  void _keepFocus() {
    final scope = FocusManager.instance.primaryFocus;
    if (scope is! FocusScopeNode || scope.focusedChild != null) {
      _waited = 0;
      return;
    }
    final nodes = [
      for (final n in scope.traversalDescendants)
        if (n.context != null && !n.rect.isEmpty && n.rect.bottom > 0) n,
    ];
    if (nodes.isEmpty) return;
    bool secondary(FocusNode n) =>
        TvZone.of(n)?.isMenu == true ||
        n.context!.findAncestorWidgetOfExactType<AppBar>() != null;
    final main = nodes.where((n) => !secondary(n)).toList();
    // Le contenu charge peut-être encore : on lui laisse deux secondes.
    if (main.isEmpty && _waited++ < 10) return;
    _waited = 0;
    final from = main.isEmpty ? nodes : main;
    from.sort((a, b) {
      final dy = a.rect.top.compareTo(b.rect.top);
      return dy != 0 ? dy : a.rect.left.compareTo(b.rect.left);
    });
    TvTraversalPolicy.focus(from.first);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.size.isEmpty) return widget.child;
    final k = media.size.width / TvFrame.width;
    final size = Size(TvFrame.width, media.size.height / k);
    final app = MediaQuery(
      data: media.copyWith(
        size: size,
        devicePixelRatio: media.devicePixelRatio * k,
        padding: media.padding / k,
        viewPadding: media.viewPadding / k,
        viewInsets: media.viewInsets / k,
        textScaler: const TextScaler.linear(TvFrame.textScale),
        navigationMode: NavigationMode.directional,
      ),
      child: Shortcuts(
        // Haut et bas sortent aussi des champs de saisie.
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowUp): DirectionalFocusIntent(
            TraversalDirection.up,
            ignoreTextFields: false,
          ),
          SingleActivator(LogicalKeyboardKey.arrowDown): DirectionalFocusIntent(
            TraversalDirection.down,
            ignoreTextFields: false,
          ),
        },
        child: FocusTraversalGroup(policy: _policy, child: widget.child),
      ),
    );
    return FittedBox(
      fit: BoxFit.fill,
      child: SizedBox.fromSize(size: size, child: app),
    );
  }
}

/// Contour bien visible autour d'un élément sélectionné à la télécommande.
/// Hors télé, renvoie [child] tel quel.
class TvFocusRing extends StatefulWidget {
  final Widget child;
  final double radius;
  final double scale;

  /// Appui long sur OK (à donner avec [onTap], l'appui court).
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const TvFocusRing({
    super.key,
    required this.child,
    this.radius = 12,
    this.scale = 1,
    this.onTap,
    this.onLongPress,
  });

  @override
  State<TvFocusRing> createState() => _TvFocusRingState();
}

class _TvFocusRingState extends State<TvFocusRing> {
  bool _focused = false;
  bool _pressed = false;
  bool _long = false;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (widget.onLongPress == null || !isOkKey(event.logicalKey)) {
      return KeyEventResult.ignored;
    }
    switch (event) {
      case KeyDownEvent():
        _pressed = true;
        _long = false;
      case KeyRepeatEvent():
        if (_pressed && !_long) {
          _long = true;
          widget.onLongPress!();
        }
      case KeyUpEvent():
        if (_pressed && !_long) widget.onTap?.call();
        _pressed = false;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    if (!isTv) return widget.child;
    final color = tvFocusColor(context);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (f) => setState(() {
        _focused = f;
        if (!f) _pressed = false;
      }),
      onKeyEvent: _onKey,
      child: AnimatedScale(
        scale: _focused ? widget.scale : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            border: _focused
                ? Border.all(
                    color: color,
                    width: 3.5,
                    strokeAlign: BorderSide.strokeAlignOutside,
                  )
                : null,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Champ de saisie sur télé : on passe dessus sans ouvrir le clavier, OK
/// l'ouvre. Hors télé, [builder] reçoit les réglages habituels.
class TvField extends StatefulWidget {
  /// Ouvre le clavier dès l'affichage (écran de recherche).
  final bool startEditing;
  final Widget Function(BuildContext context, FocusNode? node, bool readOnly)
  builder;

  const TvField({super.key, required this.builder, this.startEditing = false});

  @override
  State<TvField> createState() => _TvFieldState();
}

class _TvFieldState extends State<TvField> {
  late final FocusNode? _node = isTv
      ? (FocusNode()..addListener(_onFocus))
      : null;
  late bool _editing = widget.startEditing;

  void _onFocus() {
    if (mounted && !_node!.hasFocus && _editing) {
      setState(() => _editing = false);
    }
  }

  @override
  void dispose() {
    _node?.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (!isOkKey(key) || !_node!.hasFocus) return KeyEventResult.ignored;
    // Pendant la saisie, Entrée d'un vrai clavier valide le champ.
    if (_editing && key != LogicalKeyboardKey.select) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) {
      if (_editing) {
        // Clavier fermé avec Retour : OK le rouvre.
        SystemChannels.textInput.invokeMethod<void>('TextInput.show');
      } else {
        setState(() => _editing = true);
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    if (_node == null) return widget.builder(context, null, false);
    final field = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: widget.builder(context, _node, !_editing),
    );
    return Shortcuts(
      shortcuts: _editing
          ? const {}
          : const {
              SingleActivator(
                LogicalKeyboardKey.arrowLeft,
              ): DirectionalFocusIntent(
                TraversalDirection.left,
                ignoreTextFields: false,
              ),
              SingleActivator(
                LogicalKeyboardKey.arrowRight,
              ): DirectionalFocusIntent(
                TraversalDirection.right,
                ignoreTextFields: false,
              ),
            },
      child: field,
    );
  }
}
