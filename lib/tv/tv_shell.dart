import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/home/main_shell.dart';
import '../utils/app_themes.dart';
import 'tv_focus.dart';

/// Squelette de l'app sur une télé : menu à gauche, réduit aux icônes, qui
/// s'ouvre quand on va dessus. Retour ramène au menu, puis propose de quitter.
class TvShell extends StatefulWidget {
  final List<ShellTab> tabs;
  final int index;
  final ValueChanged<int> onIndex;
  final VoidCallback onSearch;
  final VoidCallback onProfile;
  final String profileInitial;
  final Color profileColor;

  /// Contenu de l'onglet choisi.
  final Widget child;

  static const railWidth = 72.0;

  const TvShell({
    super.key,
    required this.tabs,
    required this.index,
    required this.onIndex,
    required this.onSearch,
    required this.onProfile,
    required this.profileInitial,
    required this.profileColor,
    required this.child,
  });

  @override
  State<TvShell> createState() => _TvShellState();
}

class _TvShellState extends State<TvShell> {
  final _content = FocusNode(canRequestFocus: false, skipTraversal: true);
  late final _tabNodes = [for (final _ in widget.tabs) FocusNode()];
  bool _menuOpen = false;

  @override
  void dispose() {
    _content.dispose();
    for (final n in _tabNodes) {
      n.dispose();
    }
    super.dispose();
  }

  void _onMenuFocus(bool focused) {
    if (focused == _menuOpen) return;
    setState(() => _menuOpen = focused);
    // On arrive toujours sur l'onglet affiché, pas sur l'icône d'en face.
    if (focused) _tabNodes[widget.index].requestFocus();
  }

  void _select(int i) {
    widget.onIndex(i);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _enterContent();
    });
  }

  /// Passe du menu au premier élément visible de l'onglet.
  void _enterContent() {
    final area = _content.rect;
    FocusNode? first;
    for (final n in _content.traversalDescendants) {
      if (n.context == null || n.rect.isEmpty) continue;
      if (n.rect.top < 0 || n.rect.left < area.left) continue;
      final f = first?.rect;
      if (f == null ||
          n.rect.top < f.top ||
          (n.rect.top == f.top && n.rect.left < f.left)) {
        first = n;
      }
    }
    if (first != null) TvTraversalPolicy.focus(first);
  }

  Future<void> _onBack() async {
    if (!_menuOpen) {
      _tabNodes[widget.index].requestFocus();
      return;
    }
    if (widget.index != 0) {
      widget.onIndex(0);
      _tabNodes[0].requestFocus();
      return;
    }
    final quit = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Quitter Lemaire TV ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Rester'),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Quitter'),
          ),
        ],
      ),
    );
    if (quit == true) await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              left: TvShell.railWidth,
              child: TvZone(
                child: Focus(
                  focusNode: _content,
                  canRequestFocus: false,
                  skipTraversal: true,
                  child: widget.child,
                ),
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: TvZone(
                isMenu: true,
                child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onFocusChange: _onMenuFocus,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOut,
                    width: _menuOpen ? 224 : TvShell.railWidth,
                    clipBehavior: Clip.hardEdge,
                    decoration: BoxDecoration(
                      color: _menuOpen
                          ? theme.colorScheme.surfaceContainer
                          : theme.scaffoldBackgroundColor,
                      boxShadow: _menuOpen
                          ? const [
                              BoxShadow(
                                color: Color(0x99000000),
                                blurRadius: 30,
                              ),
                            ]
                          : null,
                    ),
                    padding: const EdgeInsets.fromLTRB(10, 22, 10, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 6, bottom: 18),
                          child: SizedBox(
                            height: 40,
                            child: OverflowBox(
                              alignment: Alignment.centerLeft,
                              minWidth: 0,
                              maxWidth: 320,
                              child: BrandMark(compact: !_menuOpen),
                            ),
                          ),
                        ),
                        _MenuItem(
                          icon: Icons.search_rounded,
                          label: 'Rechercher',
                          onTap: widget.onSearch,
                        ),
                        for (final (i, t) in widget.tabs.indexed)
                          _MenuItem(
                            node: _tabNodes[i],
                            icon: i == widget.index ? t.selectedIcon : t.icon,
                            label: t.label,
                            selected: i == widget.index,
                            onTap: () => _select(i),
                          ),
                        const Spacer(),
                        _MenuItem(
                          leading: Container(
                            width: 30,
                            height: 30,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: widget.profileColor,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              widget.profileInitial,
                              textScaler: TextScaler.noScaling,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                              ),
                            ),
                          ),
                          label: 'Profil',
                          onTap: widget.onProfile,
                        ),
                      ],
                    ),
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

class _MenuItem extends StatelessWidget {
  final FocusNode? node;
  final IconData? icon;
  final Widget? leading;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _MenuItem({
    this.node,
    this.icon,
    this.leading,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? AppColors.pink
        : theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          focusNode: node,
          onTap: onTap,
          focusColor: AppColors.pink.withValues(alpha: 0.9),
          child: SizedBox(
            height: 46,
            child: Builder(
              builder: (context) {
                final focused = Focus.of(context).hasPrimaryFocus;
                return OverflowBox(
                  alignment: Alignment.centerLeft,
                  minWidth: 0,
                  maxWidth: 204,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 52,
                        child: Center(
                          child:
                              leading ??
                              Icon(
                                icon,
                                size: 28,
                                color: focused ? Colors.white : color,
                              ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.fade,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: focused
                                ? Colors.white
                                : selected
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
