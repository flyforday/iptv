import '../widgets/escape_to_leave.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../models/epg_program.dart';
import '../../models/live_stream.dart';
import '../../repositories/user_preferences.dart';
import '../../screens/live_stream/live_stream_screen.dart';
import '../../services/app_state.dart';
import '../../utils/app_themes.dart';
import '../../utils/title_cleaner.dart';
import 'channel_guide_screen.dart';
import '../../tv/tv_mode.dart';
import '../../tv/tv_player.dart';

enum _ReplayState { playing, finished, failed }

/// Lecture d'un programme passé : pause, avance et retour rapides, et un
/// bouton « Direct » toujours présent dans les commandes.
class ReplayScreen extends StatefulWidget {
  final LiveStream channel;

  /// Programmes de la chaîne, pour enchaîner sur le suivant.
  final List<EpgProgram> programs;
  final int initialIndex;

  const ReplayScreen({
    super.key,
    required this.channel,
    required this.programs,
    required this.initialIndex,
  });

  @override
  State<ReplayScreen> createState() => _ReplayScreenState();
}

class _ReplayScreenState extends State<ReplayScreen> {
  final _player = Player();
  late final _controller = VideoController(_player);
  final _subscriptions = <StreamSubscription>[];
  Timer? _retry;
  late int _index = widget.initialIndex;
  _ReplayState _state = _ReplayState.playing;
  bool _retried = false;
  bool _goingLive = false;

  /// Vrai dès que l'image avance : une fin avant cela est un échec.
  bool _started = false;

  EpgProgram get _program => widget.programs[_index];

  EpgProgram? get _next {
    if (_index + 1 >= widget.programs.length) return null;
    final next = widget.programs[_index + 1];
    final status = programStatus(
      next,
      archiveDays: widget.channel.archiveDays ?? 0,
      now: DateTime.now(),
    );
    return status == ProgramStatus.replay ? next : null;
  }

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _subscriptions.addAll([
      _player.stream.position.listen((p) {
        if (p > Duration.zero) _started = true;
      }),
      _player.stream.completed.listen((done) {
        if (!done || _state != _ReplayState.playing) return;
        _started ? _end(_ReplayState.finished) : _openFailed();
      }),
      _player.stream.error.listen((error) {
        if (error.contains('Failed to open')) _openFailed();
      }),
    ]);
    _open();
  }

  @override
  void dispose() {
    _retry?.cancel();
    for (final s in _subscriptions) {
      s.cancel();
    }
    _player.dispose();
    // Le direct, déjà ouvert à la place, reste en plein écran.
    if (!_goingLive) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  Future<void> _open() async {
    final index = _index;
    _started = false;
    try {
      final url = await AppState.xtreamCodeRepository!.getReplayUrl(
        widget.channel.streamId,
        _program,
      );
      final volume = await UserPreferences.getVolume();
      if (!mounted || index != _index) return;
      await _player.setVolume(volume);
      await _player.open(Media(url));
    } catch (_) {
      if (mounted && index == _index) _openFailed();
    }
  }

  void _openFailed() {
    if (!mounted || _state != _ReplayState.playing) return;
    if (_retry?.isActive ?? false) return;
    if (_retried) {
      _end(_ReplayState.failed);
      return;
    }
    // Un compte limité à une connexion peut mettre un instant à libérer la
    // chaîne qu'on vient de quitter : on réessaie une fois.
    _retried = true;
    _retry = Timer(const Duration(seconds: 3), _open);
  }

  Future<void> _end(_ReplayState state) async {
    final video = _videoKey.currentState;
    if (video != null && video.isFullscreen()) await video.exitFullscreen();
    if (!mounted) return;
    setState(() => _state = state);
    await _player.stop();
  }

  void _play(int index) {
    _retry?.cancel();
    setState(() {
      _index = index;
      _state = _ReplayState.playing;
      _retried = false;
    });
    _open();
  }

  final _videoKey = GlobalKey<VideoState>();

  Future<void> _leave({required bool toLive}) async {
    final navigator = Navigator.of(context);
    final video = _videoKey.currentState;
    if (video != null && video.isFullscreen()) await video.exitFullscreen();
    if (!mounted) return;
    if (!toLive) {
      navigator.pop();
      return;
    }
    _goingLive = true;
    // Libère la connexion au fournisseur avant d'ouvrir le direct.
    _retry?.cancel();
    await _player.stop();
    if (!mounted) return;
    navigator.pushReplacement(
      MaterialPageRoute(
        builder: (_) =>
            LiveStreamScreen(content: liveContentItem(widget.channel)),
      ),
    );
  }

  Future<void> _jump(int seconds) async {
    final target = _player.state.position + Duration(seconds: seconds);
    await _player.seek(target < Duration.zero ? Duration.zero : target);
  }

  @override
  Widget build(BuildContext context) {
    return EscapeToLeave(
      onLeave: () => _leave(toLive: false),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: _state == _ReplayState.playing
              ? _video(context)
              : ReplayEndView(
                  failed: _state == _ReplayState.failed,
                  programTitle: _program.title,
                  nextTitle: _next?.title,
                  onBack: () => _leave(toLive: false),
                  onLive: () => _leave(toLive: true),
                  onRestart: () => _play(_index),
                  onNext: () => _play(_index + 1),
                ),
        ),
      ),
    );
  }

  List<Widget> _topBar() => [
    IconButton(
      tooltip: 'Retour au guide',
      onPressed: () => _leave(toLive: false),
      icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
    ),
    Expanded(
      child: ReplayTitle(channel: widget.channel.name, program: _program),
    ),
    const SizedBox(width: 8),
    BackToLiveButton(onPressed: () => _leave(toLive: true)),
  ];

  Widget _video(BuildContext context) {
    if (isTv) {
      final day = formatDay(_program.start, DateTime.now());
      return TvPlayer(
        player: _player,
        video: Video(
          key: _videoKey,
          controller: _controller,
          controls: NoVideoControls,
          // Affichés par TvPlayer.
          subtitleViewConfiguration: const SubtitleViewConfiguration(
            visible: false,
          ),
        ),
        title: _program.title,
        subtitle:
            '${cleanTitle(widget.channel.name)} · $day à '
            '${formatClock(_program.start)}',
        isLive: false,
        onBackToLive: () => _leave(toLive: true),
      );
    }
    final video = Video(key: _videoKey, controller: _controller);
    switch (Theme.of(context).platform) {
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        final theme = MaterialDesktopVideoControlsThemeData(
          modifyVolumeOnScroll: false,
          seekBarPositionColor: AppColors.pink,
          seekBarThumbColor: AppColors.pink,
          topButtonBar: _topBar(),
          bottomButtonBar: [
            MaterialDesktopCustomButton(
              icon: const Icon(Icons.replay_10_rounded),
              onPressed: () => _jump(-10),
            ),
            const MaterialDesktopPlayOrPauseButton(),
            MaterialDesktopCustomButton(
              icon: const Icon(Icons.forward_10_rounded),
              onPressed: () => _jump(10),
            ),
            const MaterialDesktopVolumeButton(),
            const MaterialDesktopPositionIndicator(),
            const Spacer(),
            const MaterialDesktopFullscreenButton(),
          ],
        );
        return MaterialDesktopVideoControlsTheme(
          normal: theme,
          fullscreen: theme,
          child: video,
        );
      default:
        final theme = MaterialVideoControlsThemeData(
          seekBarPositionColor: AppColors.pink,
          seekBarThumbColor: AppColors.pink,
          seekBarThumbSize: 16,
          seekBarMargin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          bottomButtonBarMargin: const EdgeInsets.fromLTRB(16, 0, 16, 28),
          seekOnDoubleTap: true,
          topButtonBar: _topBar(),
          primaryButtonBar: [
            const Spacer(flex: 2),
            MaterialCustomButton(
              icon: const Icon(Icons.replay_10_rounded),
              iconSize: 36,
              onPressed: () => _jump(-10),
            ),
            const Spacer(),
            const MaterialPlayOrPauseButton(iconSize: 56),
            const Spacer(),
            MaterialCustomButton(
              icon: const Icon(Icons.forward_10_rounded),
              iconSize: 36,
              onPressed: () => _jump(10),
            ),
            const Spacer(flex: 2),
          ],
          bottomButtonBar: const [MaterialPositionIndicator()],
        );
        return MaterialVideoControlsTheme(
          normal: theme,
          fullscreen: theme,
          child: video,
        );
    }
  }
}

/// Titre du programme, puis chaîne et date de diffusion.
class ReplayTitle extends StatelessWidget {
  final String channel;
  final EpgProgram program;

  const ReplayTitle({super.key, required this.channel, required this.program});

  @override
  Widget build(BuildContext context) {
    final day = formatDay(program.start, DateTime.now());
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          program.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          '${cleanTitle(channel)} · $day à ${formatClock(program.start)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white70, fontSize: 12.5),
        ),
      ],
    );
  }
}

class BackToLiveButton extends StatelessWidget {
  final VoidCallback onPressed;

  const BackToLiveButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
      icon: const Icon(Icons.live_tv_rounded, size: 20),
      label: const Text('Direct'),
    );
  }
}

/// Écran affiché à la fin d'un replay, ou si le programme ne se lance pas.
class ReplayEndView extends StatelessWidget {
  final bool failed;
  final String programTitle;
  final String? nextTitle;
  final VoidCallback onBack;
  final VoidCallback onLive;
  final VoidCallback onRestart;
  final VoidCallback onNext;

  const ReplayEndView({
    super.key,
    required this.failed,
    required this.programTitle,
    required this.nextTitle,
    required this.onBack,
    required this.onLive,
    required this.onRestart,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final light = OutlinedButton.styleFrom(
      foregroundColor: Colors.white,
      side: const BorderSide(color: Colors.white54),
    );
    final next = nextTitle;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                failed
                    ? Icons.history_toggle_off_rounded
                    : Icons.check_circle_outline_rounded,
                color: Colors.white70,
                size: 48,
              ),
              const SizedBox(height: 14),
              Text(
                failed
                    ? 'Ce programme n’est pas disponible en replay.'
                    : 'Programme terminé',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                programTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 22),
              if (!failed && next != null) ...[
                FilledButton.icon(
                  onPressed: onNext,
                  icon: const Icon(Icons.skip_next_rounded),
                  label: Text(
                    'Suivant : $next',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  style: light,
                  onPressed: onLive,
                  child: const Text('Regarder le direct'),
                ),
              ] else
                FilledButton(
                  onPressed: onLive,
                  child: const Text('Regarder le direct'),
                ),
              const SizedBox(height: 10),
              OutlinedButton(
                style: light,
                onPressed: onRestart,
                child: Text(failed ? 'Réessayer' : 'Revoir depuis le début'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                style: light,
                onPressed: onBack,
                child: const Text('Retour au guide'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
