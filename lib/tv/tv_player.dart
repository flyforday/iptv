import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart' hide PlayerState;

import '../repositories/user_preferences.dart';
import '../services/player_state.dart';
import '../ui/widgets/app_image.dart';
import '../utils/app_themes.dart';
import '../utils/title_cleaner.dart';
import 'tv_focus.dart';

/// Une entrée du panneau « Chaînes » ou « Épisodes ».
class TvPlayerEntry {
  final String title;
  final String? imageUrl;

  const TvPlayerEntry(this.title, [this.imageUrl]);
}

enum _Overlay { hidden, info, controls }

/// Lecteur plein écran piloté à la télécommande.
///
/// Film, épisode, replay : OK met en pause, gauche et droite avancent.
/// Direct : haut et bas changent de chaîne, OK affiche les commandes.
class TvPlayer extends StatefulWidget {
  final Player player;
  final Widget video;
  final String title;
  final String? subtitle;
  final bool isLive;

  /// Chaînes de la catégorie, ou épisodes de la série.
  final List<TvPlayerEntry> entries;
  final int entryIndex;
  final ValueChanged<int>? onEntry;
  final String entriesLabel;

  final VoidCallback? onGuide;

  /// Replay : revenir au direct.
  final VoidCallback? onBackToLive;

  const TvPlayer({
    super.key,
    required this.player,
    required this.video,
    required this.title,
    required this.isLive,
    this.subtitle,
    this.entries = const [],
    this.entryIndex = -1,
    this.onEntry,
    this.entriesLabel = 'Chaînes',
    this.onGuide,
    this.onBackToLive,
  });

  @override
  State<TvPlayer> createState() => _TvPlayerState();
}

class _TvPlayerState extends State<TvPlayer> {
  final _root = FocusNode(debugLabel: 'lecteur');
  final _bar = FocusNode(debugLabel: 'avancement');
  final _firstButton = FocusNode(debugLabel: 'premier bouton');
  final _subscriptions = <StreamSubscription>[];
  Timer? _hideTimer;
  Timer? _seekTimer;
  var _overlay = _Overlay.info;
  Duration? _seekTarget;
  int _repeats = 0;

  Player get _player => widget.player;

  bool get _canSeek => !widget.isLive && _player.state.duration > Duration.zero;

  bool get _canZap => widget.isLive && widget.entries.length > 1;

  @override
  void initState() {
    super.initState();
    _subscriptions.addAll([
      _player.stream.playing.listen((_) => _refresh()),
      _player.stream.buffering.listen((_) => _refresh()),
      _player.stream.duration.listen((_) => _refresh()),
    ]);
    _armHide();
  }

  @override
  void didUpdateWidget(TvPlayer old) {
    super.didUpdateWidget(old);
    // Nouvelle chaîne ou nouvel épisode : montre son nom un instant.
    if (old.title != widget.title && _overlay != _Overlay.controls) {
      _overlay = _Overlay.info;
      _armHide();
    }
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    _hideTimer?.cancel();
    _seekTimer?.cancel();
    _root.dispose();
    _bar.dispose();
    _firstButton.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _armHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      // En pause, les commandes restent affichées.
      final paused = !_player.state.playing && !_player.state.buffering;
      final covered = ModalRoute.of(context)?.isCurrent == false;
      if ((paused && !widget.isLive) || covered) {
        _armHide();
      } else {
        _hide();
      }
    });
  }

  void _hide() {
    _hideTimer?.cancel();
    setState(() => _overlay = _Overlay.hidden);
    _root.requestFocus();
  }

  void _showControls({bool onBar = false}) {
    setState(() => _overlay = _Overlay.controls);
    _armHide();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _overlay != _Overlay.controls) return;
      (onBar && _canSeek ? _bar : _firstButton).requestFocus();
    });
  }

  void _zap(int step) {
    if (!_canZap || widget.entryIndex < 0) return;
    final n = widget.entries.length;
    widget.onEntry?.call((widget.entryIndex + step + n) % n);
    setState(() {
      if (_overlay == _Overlay.hidden) _overlay = _Overlay.info;
    });
    _armHide();
  }

  /// Avance ou recule. Touche maintenue : de plus en plus vite. Le saut n'est
  /// envoyé au lecteur qu'une fois la touche relâchée.
  void _seek(int direction, {required bool repeat}) {
    if (!_canSeek) return;
    _repeats = repeat ? _repeats + 1 : 0;
    final step = _repeats > 30
        ? 120
        : _repeats > 10
        ? 60
        : _repeats > 3
        ? 30
        : 10;
    final end = _player.state.duration - const Duration(seconds: 3);
    var target =
        (_seekTarget ?? _player.state.position) +
        Duration(seconds: step * direction);
    if (target > end) target = end;
    if (target < Duration.zero) target = Duration.zero;
    setState(() => _seekTarget = target);
    _armHide();
    _seekTimer?.cancel();
    _seekTimer = Timer(const Duration(milliseconds: 500), () async {
      await _player.seek(target);
      // Laisse la position se mettre à jour avant de la réafficher.
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (mounted && _seekTarget == target) setState(() => _seekTarget = null);
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final repeat = event is KeyRepeatEvent;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.mediaPlayPause && !repeat) {
      _player.playOrPause();
    } else if (key == LogicalKeyboardKey.mediaPlay) {
      _player.play();
    } else if (key == LogicalKeyboardKey.mediaPause) {
      _player.pause();
    } else if (key == LogicalKeyboardKey.mediaStop) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.mediaFastForward) {
      _seek(1, repeat: repeat);
    } else if (key == LogicalKeyboardKey.mediaRewind) {
      _seek(-1, repeat: repeat);
    } else if (key == LogicalKeyboardKey.channelUp) {
      _zap(1);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.channelDown) {
      _zap(-1);
      return KeyEventResult.handled;
    } else {
      return _overlay == _Overlay.controls
          ? _onControlsKey(key, repeat)
          : _onVideoKey(key, repeat);
    }
    if (_overlay != _Overlay.controls) _showControls(onBar: true);
    _armHide();
    return KeyEventResult.handled;
  }

  /// Commandes affichées : les flèches passent d'un bouton à l'autre.
  KeyEventResult _onControlsKey(LogicalKeyboardKey key, bool repeat) {
    _armHide();
    if (!_bar.hasPrimaryFocus) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      _seek(key == LogicalKeyboardKey.arrowRight ? 1 : -1, repeat: repeat);
      return KeyEventResult.handled;
    }
    if (isOkKey(key)) {
      if (!repeat) _player.playOrPause();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Image seule à l'écran.
  KeyEventResult _onVideoKey(LogicalKeyboardKey key, bool repeat) {
    if (isOkKey(key)) {
      if (repeat) return KeyEventResult.handled;
      if (!widget.isLive) _player.playOrPause();
      _showControls();
      return KeyEventResult.handled;
    }
    switch (key) {
      case LogicalKeyboardKey.arrowUp when _canZap:
        _zap(1);
      case LogicalKeyboardKey.arrowDown when _canZap:
        _zap(-1);
      case LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowRight
          when _canSeek:
        _showControls(onBar: true);
        _seek(key == LogicalKeyboardKey.arrowRight ? 1 : -1, repeat: repeat);
      case LogicalKeyboardKey.arrowUp ||
          LogicalKeyboardKey.arrowDown ||
          LogicalKeyboardKey.arrowLeft ||
          LogicalKeyboardKey.arrowRight:
        if (!repeat) _showControls();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Future<void> _openEntries() async {
    final i = await showTvPanel<int>(
      context,
      title: widget.entriesLabel,
      initialIndex: widget.entryIndex,
      itemCount: widget.entries.length,
      itemBuilder: (context, i) => TvPanelItem(
        label: cleanTitle(widget.entries[i].title),
        imageUrl: widget.entries[i].imageUrl,
        selected: i == widget.entryIndex,
        autofocus: i == (widget.entryIndex < 0 ? 0 : widget.entryIndex),
        onTap: () => Navigator.pop(context, i),
      ),
    );
    if (i != null && i != widget.entryIndex) widget.onEntry?.call(i);
    if (mounted) _armHide();
  }

  /// Piste réellement lue : « auto » laisse le lecteur choisir.
  Future<String> _playedId(String id, String property) async {
    final native = _player.platform;
    if (id != 'auto' || native is! NativePlayer) return id;
    try {
      return await native.getProperty(property);
    } catch (_) {
      return id;
    }
  }

  Future<void> _openTracks() async {
    final audios = _player.state.tracks.audio
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList();
    final subtitles = _player.state.tracks.subtitle
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList();
    final track = _player.state.track;
    final playedAudio = await _playedId(track.audio.id, 'aid');
    final subtitleId = await _playedId(track.subtitle.id, 'sid');
    if (!mounted) return;
    final audioId = audios.any((a) => a.id == playedAudio)
        ? playedAudio
        : audios.firstOrNull?.id;
    final subtitleOff = !subtitles.any((s) => s.id == subtitleId);

    final items = <Widget>[
      const TvPanelHeader('Langue audio'),
      if (audios.isEmpty) const TvPanelNote('Une seule langue disponible.'),
      for (final (i, a) in audios.indexed)
        Builder(
          builder: (context) => TvPanelItem(
            label: trackLabel(a.title, a.language, i),
            selected: a.id == audioId,
            autofocus: a.id == audioId,
            onTap: () async {
              Navigator.pop(context);
              await _player.setAudioTrack(a);
              await UserPreferences.setAudioTrack(a.language ?? 'null');
            },
          ),
        ),
      const TvPanelHeader('Sous-titres'),
      Builder(
        builder: (context) => TvPanelItem(
          label: 'Aucun',
          selected: subtitleOff,
          autofocus: audios.isEmpty,
          onTap: () async {
            Navigator.pop(context);
            await _player.setSubtitleTrack(SubtitleTrack.no());
            await UserPreferences.setSubtitleTrack('null');
          },
        ),
      ),
      for (final (i, s) in subtitles.indexed)
        Builder(
          builder: (context) => TvPanelItem(
            label: trackLabel(s.title, s.language, i),
            selected: s.id == subtitleId,
            onTap: () async {
              Navigator.pop(context);
              await _player.setSubtitleTrack(s);
              await UserPreferences.setSubtitleTrack(s.language ?? 'null');
            },
          ),
        ),
    ];
    await showTvPanel<void>(
      context,
      title: 'Audio et sous-titres',
      itemCount: items.length,
      itemBuilder: (_, i) => items[i],
    );
    if (mounted) _armHide();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppThemes.darkTheme,
      child: PopScope(
        canPop: _overlay != _Overlay.controls,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _hide();
        },
        child: Focus(
          focusNode: _root,
          autofocus: true,
          onKeyEvent: _onKey,
          child: ColoredBox(
            color: Colors.black,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ExcludeFocus(child: widget.video),
                Positioned(
                  left: 80,
                  right: 80,
                  bottom: _overlay == _Overlay.controls ? 150 : 34,
                  child: _subtitles(),
                ),
                if (_player.state.buffering)
                  const Center(
                    child: SizedBox(
                      width: 56,
                      height: 56,
                      child: CircularProgressIndicator(strokeWidth: 5),
                    ),
                  ),
                if (_overlay != _Overlay.hidden) ...[
                  const IgnorePointer(child: _Shade()),
                  Positioned(left: 44, right: 44, top: 30, child: _title()),
                ],
                if (_overlay == _Overlay.controls)
                  Positioned(
                    left: 44,
                    right: 44,
                    bottom: 26,
                    child: _controls(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Sous-titres lisibles de loin, au-dessus des commandes.
  Widget _subtitles() {
    return StreamBuilder<List<String>>(
      stream: _player.stream.subtitle,
      initialData: _player.state.subtitle,
      builder: (context, snapshot) {
        final text = (snapshot.data ?? const <String>[])
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty)
            .join('\n');
        if (text.isEmpty) return const SizedBox.shrink();
        final style = PlayerState.subtitleConfiguration.style;
        return Text(
          text,
          textAlign: TextAlign.center,
          textScaler: TextScaler.noScaling,
          style: style.copyWith(
            fontSize: (style.fontSize ?? 32) * 0.85,
            shadows: const [Shadow(blurRadius: 6), Shadow(blurRadius: 2)],
          ),
        );
      },
    );
  }

  Widget _title() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                cleanTitle(widget.title),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (widget.subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    widget.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 15),
                  ),
                ),
            ],
          ),
        ),
        if (widget.isLive)
          Container(
            margin: const EdgeInsets.only(left: 16, top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.pink,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'EN DIRECT',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
      ],
    );
  }

  Widget _controls() {
    final playing = _player.state.playing;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_canSeek) ...[
          StreamBuilder<Duration>(
            stream: _player.stream.position,
            initialData: _player.state.position,
            builder: (context, snapshot) => TvSeekBar(
              focusNode: _bar,
              position: _seekTarget ?? snapshot.data ?? Duration.zero,
              duration: _player.state.duration,
            ),
          ),
          const SizedBox(height: 14),
        ],
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              focusNode: _firstButton,
              onPressed: _player.playOrPause,
              icon: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 26,
              ),
              label: Text(playing ? 'Pause' : 'Lecture'),
            ),
            if (widget.onBackToLive != null)
              _button(Icons.live_tv_rounded, 'Direct', widget.onBackToLive!),
            if (widget.entries.length > 1 && widget.onEntry != null)
              _button(Icons.list_rounded, widget.entriesLabel, _openEntries),
            if (widget.onGuide != null)
              _button(
                Icons.history_rounded,
                'Guide et replay',
                widget.onGuide!,
              ),
            _button(
              Icons.subtitles_outlined,
              'Audio et sous-titres',
              _openTracks,
            ),
          ],
        ),
      ],
    );
  }

  Widget _button(IconData icon, String label, VoidCallback onPressed) =>
      OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 24),
        label: Text(label),
      );
}

/// « Français », ou « Piste 2 » si le fournisseur ne précise rien.
String trackLabel(String? title, String? language, int index) {
  const names = {
    'fr': 'Français',
    'fre': 'Français',
    'fra': 'Français',
    'en': 'Anglais',
    'eng': 'Anglais',
    'es': 'Espagnol',
    'spa': 'Espagnol',
    'de': 'Allemand',
    'ger': 'Allemand',
    'deu': 'Allemand',
    'it': 'Italien',
    'ita': 'Italien',
    'pt': 'Portugais',
    'por': 'Portugais',
    'ar': 'Arabe',
    'ara': 'Arabe',
  };
  final parts = {
    if (language != null && language.isNotEmpty && language != 'und')
      names[language.toLowerCase()] ?? language,
    if (title != null && title.trim().isNotEmpty) title.trim(),
  };
  return parts.isEmpty ? 'Piste ${index + 1}' : parts.join(' · ');
}

class _Shade extends StatelessWidget {
  const _Shade();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xCC000000),
          Color(0x00000000),
          Color(0x00000000),
          Color(0xE6000000),
        ],
        stops: [0, 0.3, 0.55, 1],
      ),
    ),
  );
}

/// Barre d'avancement : sélectionnée, gauche et droite avancent.
class TvSeekBar extends StatelessWidget {
  final FocusNode focusNode;
  final Duration position;
  final Duration duration;

  const TvSeekBar({
    super.key,
    required this.focusNode,
    required this.position,
    required this.duration,
  });

  static String clock(Duration d) {
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final value = duration.inMilliseconds <= 0
        ? 0.0
        : (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
    const time = TextStyle(
      color: Colors.white,
      fontSize: 16,
      fontWeight: FontWeight.w700,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return Focus(
      focusNode: focusNode,
      child: Builder(
        builder: (context) {
          final focused = Focus.of(context).hasPrimaryFocus;
          final height = focused ? 10.0 : 5.0;
          return SizedBox(
            height: 30,
            child: Row(
              children: [
                Text(clock(position), style: time),
                const SizedBox(width: 16),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.centerLeft,
                      children: [
                        Container(
                          height: height,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                        Container(
                          height: height,
                          width: box.maxWidth * value,
                          decoration: BoxDecoration(
                            color: AppColors.pink,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                        if (focused)
                          Positioned(
                            left: box.maxWidth * value - 12,
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Text(clock(duration), style: time),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Panneau à droite de l'écran, par-dessus la vidéo.
Future<T?> showTvPanel<T>(
  BuildContext context, {
  required String title,
  required int itemCount,
  required IndexedWidgetBuilder itemBuilder,
  int initialIndex = 0,
}) {
  const itemHeight = 60.0;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: const Color(0x66000000),
    transitionDuration: const Duration(milliseconds: 160),
    transitionBuilder: (_, a, __, child) => SlideTransition(
      position: a.drive(Tween(begin: const Offset(0.3, 0), end: Offset.zero)),
      child: FadeTransition(opacity: a, child: child),
    ),
    pageBuilder: (context, _, __) => Theme(
      data: AppThemes.darkTheme,
      child: Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: const Color(0xF2101016),
          child: SizedBox(
            width: 380,
            height: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 26, 24, 12),
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: ScrollController(
                      initialScrollOffset: initialIndex > 3
                          ? (initialIndex - 3) * itemHeight
                          : 0,
                    ),
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                    itemExtent: itemHeight,
                    itemCount: itemCount,
                    itemBuilder: itemBuilder,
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

class TvPanelHeader extends StatelessWidget {
  final String text;

  const TvPanelHeader(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomLeft,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class TvPanelNote extends StatelessWidget {
  final String text;

  const TvPanelNote(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Text(text, style: const TextStyle(color: Colors.white70)),
  );
}

class TvPanelItem extends StatelessWidget {
  final String label;
  final String? imageUrl;
  final bool selected;
  final bool autofocus;
  final VoidCallback onTap;

  const TvPanelItem({
    super.key,
    required this.label,
    required this.onTap,
    this.imageUrl,
    this.selected = false,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) => Center(
    child: ListTile(
      autofocus: autofocus,
      onTap: onTap,
      leading: imageUrl == null
          ? null
          : SizedBox(
              width: 52,
              height: 34,
              child: AppImage(
                url: imageUrl,
                fit: BoxFit.contain,
                cacheWidth: 120,
                fallback: (_) => const Icon(Icons.live_tv_rounded),
              ),
            ),
      title: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: Colors.white,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
        ),
      ),
      trailing: selected
          ? const Icon(Icons.check_rounded, color: Colors.white)
          : null,
    ),
  );
}
