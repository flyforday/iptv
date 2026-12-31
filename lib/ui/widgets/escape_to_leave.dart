import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Sur ordinateur, Échap quitte la vidéo.
///
/// En plein écran ou avec une fenêtre par-dessus, la page n'est plus la page
/// courante : Échap ferme alors seulement ce qui est au-dessus.
class EscapeToLeave extends StatefulWidget {
  final Widget child;

  /// Par défaut : revenir à la page précédente.
  final VoidCallback? onLeave;

  const EscapeToLeave({super.key, required this.child, this.onLeave});

  @override
  State<EscapeToLeave> createState() => _EscapeToLeaveState();
}

class _EscapeToLeaveState extends State<EscapeToLeave> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return false;
    }
    final desktop = switch (Theme.of(context).platform) {
      TargetPlatform.windows ||
      TargetPlatform.macOS ||
      TargetPlatform.linux => true,
      _ => false,
    };
    if (!desktop || ModalRoute.of(context)?.isCurrent != true) return false;
    final leave = widget.onLeave;
    leave != null ? leave() : Navigator.of(context).maybePop();
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
