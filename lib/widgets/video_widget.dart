import 'dart:async';

import 'package:another_iptv_player/repositories/user_preferences.dart';
import 'package:another_iptv_player/services/player_state.dart';
import 'package:another_iptv_player/widgets/player-buttons/back_button_widget.dart';
import 'package:another_iptv_player/widgets/player-buttons/live_guide_button.dart';
import 'package:another_iptv_player/widgets/player-buttons/video_channel_selector_widget.dart';
import 'package:another_iptv_player/widgets/player-buttons/video_favorite_widget.dart';
import 'package:another_iptv_player/widgets/player-buttons/video_info_widget.dart';
import 'package:another_iptv_player/widgets/player-buttons/video_settings_widget.dart';
import 'package:another_iptv_player/widgets/player-buttons/video_title_widget.dart';
import 'package:flutter/material.dart';
import '../utils/app_themes.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../models/content_type.dart';
import '../models/playlist_content_model.dart';
import '../services/event_bus.dart';
import '../tv/tv_mode.dart';
import '../tv/tv_player.dart';

class VideoWidget extends StatefulWidget {
  final VideoController controller;
  final SubtitleViewConfiguration subtitleViewConfiguration;

  const VideoWidget({
    super.key,
    required this.controller,
    required this.subtitleViewConfiguration,
  });

  @override
  State<VideoWidget> createState() => _VideoWidgetState();
}

class _VideoWidgetState extends State<VideoWidget> {
  bool _brightnessGesture = false;
  bool _volumeGesture = false;
  bool _seekGesture = false;
  bool _speedUpOnLongPress = true;
  bool _seekOnDoubleTap = true;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final brightnessGesture = await UserPreferences.getBrightnessGesture();
    final volumeGesture = await UserPreferences.getVolumeGesture();
    final seekGesture = await UserPreferences.getSeekGesture();
    final speedUpOnLongPress = await UserPreferences.getSpeedUpOnLongPress();
    final seekOnDoubleTap = await UserPreferences.getSeekOnDoubleTap();
    if (mounted) {
      setState(() {
        _brightnessGesture = brightnessGesture;
        _volumeGesture = volumeGesture;
        _seekGesture = seekGesture;
        _speedUpOnLongPress = speedUpOnLongPress;
        _seekOnDoubleTap = seekOnDoubleTap;
        _isLoading = false;
      });
    }
  }

  /// Boutons du centre : -10 s, lecture/pause, +10 s.
  List<Widget> _primaryButtons() {
    Future<void> jump(int seconds) async {
      final player = widget.controller.player;
      final target = player.state.position + Duration(seconds: seconds);
      await player.seek(target < Duration.zero ? Duration.zero : target);
    }

    return [
      const Spacer(flex: 2),
      MaterialCustomButton(
        icon: const Icon(Icons.replay_10_rounded),
        iconSize: 36,
        onPressed: () => jump(-10),
      ),
      const Spacer(),
      const MaterialPlayOrPauseButton(iconSize: 56),
      const Spacer(),
      MaterialCustomButton(
        icon: const Icon(Icons.forward_10_rounded),
        iconSize: 36,
        onPressed: () => jump(10),
      ),
      const Spacer(flex: 2),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (isTv) return _TvVideo(widget: widget);

    switch (Theme.of(context).platform) {
      case TargetPlatform.android:
      case TargetPlatform.iOS:
        return MaterialVideoControlsTheme(
          normal: MaterialVideoControlsThemeData().copyWith(
            brightnessGesture: _brightnessGesture,
            volumeGesture: _volumeGesture,
            seekGesture: _seekGesture,
            speedUpOnLongPress: _speedUpOnLongPress,
            seekOnDoubleTap: _seekOnDoubleTap,
            seekBarPositionColor: AppColors.pink,
            seekBarThumbColor: AppColors.pink,
            seekBarThumbSize: 14,
            buttonBarButtonColor: Colors.white,
            primaryButtonBar: _primaryButtons(),
            topButtonBar: [
            BackButtonWidget(),
            Expanded(child: VideoTitleWidget()),
            const LiveGuideButton(),
            VideoInfoWidget(),
            VideoChannelSelectorWidget(
              queue: PlayerState.queue,
              currentIndex: PlayerState.currentIndex,
            ),
            VideoFavoriteWidget(),
            VideoSettingsWidget(),
          ],
          bottomButtonBar: const [MaterialPositionIndicator()],
        ),
        fullscreen: MaterialVideoControlsThemeData().copyWith(
          brightnessGesture: _brightnessGesture,
          volumeGesture: _volumeGesture,
          seekGesture: _seekGesture,
          speedUpOnLongPress: _speedUpOnLongPress,
          seekOnDoubleTap: _seekOnDoubleTap,
          seekBarPositionColor: AppColors.pink,
          seekBarThumbColor: AppColors.pink,
          seekBarThumbSize: 14,
          buttonBarButtonColor: Colors.white,
          primaryButtonBar: _primaryButtons(),
          topButtonBar: [
            BackButtonWidget(),
            Expanded(child: VideoTitleWidget()),
            const LiveGuideButton(),
            VideoInfoWidget(),
            VideoChannelSelectorWidget(
              queue: PlayerState.queue,
              currentIndex: PlayerState.currentIndex,
            ),
            VideoFavoriteWidget(),
            VideoSettingsWidget(),
          ],
          seekBarMargin: EdgeInsets.fromLTRB(0, 0, 0, 10),
        ),
        child: Scaffold(
          body: Video(
            controller: widget.controller,
            resumeUponEnteringForegroundMode: true,
            pauseUponEnteringBackgroundMode: !PlayerState.backgroundPlay,
            subtitleViewConfiguration: widget.subtitleViewConfiguration,
          ),
        ),
      );
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        return MaterialDesktopVideoControlsTheme(
          normal: MaterialDesktopVideoControlsThemeData().copyWith(
            modifyVolumeOnScroll: false,
            toggleFullscreenOnDoublePress: true,
            topButtonBar: [
              BackButtonWidget(),
              Expanded(child: VideoTitleWidget()),
              const LiveGuideButton(),
              VideoInfoWidget(),
              VideoChannelSelectorWidget(
                queue: PlayerState.queue,
                currentIndex: PlayerState.currentIndex,
              ),
              VideoFavoriteWidget(),
              VideoSettingsWidget(),
            ],
          ),
          fullscreen: MaterialDesktopVideoControlsThemeData().copyWith(
            modifyVolumeOnScroll: false,
            toggleFullscreenOnDoublePress: true,
            topButtonBar: [
              BackButtonWidget(),
              Expanded(child: VideoTitleWidget()),
              const LiveGuideButton(),
              VideoInfoWidget(),
              VideoChannelSelectorWidget(
                queue: PlayerState.queue,
                currentIndex: PlayerState.currentIndex,
              ),
              VideoFavoriteWidget(),
              VideoSettingsWidget(),
            ],
          ),
          child: Scaffold(
            body: Video(
              controller: widget.controller,
              resumeUponEnteringForegroundMode: true,
              pauseUponEnteringBackgroundMode: !PlayerState.backgroundPlay,
              subtitleViewConfiguration: widget.subtitleViewConfiguration,
            ),
          ),
        );
      default:
        return Video(
          controller: widget.controller,
          controls: NoVideoControls,
          resumeUponEnteringForegroundMode: true,
          pauseUponEnteringBackgroundMode: !PlayerState.backgroundPlay,
          subtitleViewConfiguration: widget.subtitleViewConfiguration,
        );
    }
  }
}

/// Lecture sur télé : tout se fait à la télécommande.
class _TvVideo extends StatefulWidget {
  final VideoWidget widget;

  const _TvVideo({required this.widget});

  @override
  State<_TvVideo> createState() => _TvVideoState();
}

class _TvVideoState extends State<_TvVideo> {
  late final StreamSubscription<ContentItem> _subscription;

  @override
  void initState() {
    super.initState();
    // Autre chaîne ou épisode suivant : nouveau titre.
    _subscription = EventBus()
        .on<ContentItem>('player_content_item')
        .listen((_) => mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = PlayerState.currentContent;
    final type = content?.contentType;
    // Un film a pour « file » toute sa catégorie : pas utile à l'écran.
    final queue = type == ContentType.vod
        ? const <ContentItem>[]
        : PlayerState.queue ?? const <ContentItem>[];
    return TvPlayer(
      player: widget.widget.controller.player,
      video: Video(
        controller: widget.widget.controller,
        controls: NoVideoControls,
        resumeUponEnteringForegroundMode: true,
        // Touche Accueil de la télé : le son s'arrête aussi.
        pauseUponEnteringBackgroundMode: true,
        // Affichés par TvPlayer.
        subtitleViewConfiguration: const SubtitleViewConfiguration(
          visible: false,
        ),
      ),
      title: PlayerState.title,
      isLive: type == ContentType.liveStream,
      entries: [for (final c in queue) TvPlayerEntry(c.name, c.imagePath)],
      entryIndex: queue.indexWhere((c) => c.id == content?.id),
      entriesLabel: type == ContentType.series ? 'Épisodes' : 'Chaînes',
      onEntry: (i) => EventBus().emit('player_content_item_index_changed', i),
      onGuide: LiveGuideButton.available
          ? () => LiveGuideButton.open(context)
          : null,
    );
  }
}

// Backward compatibility wrapper
Widget getVideo(
  BuildContext context,
  VideoController controller,
  SubtitleViewConfiguration subtitleViewConfiguration,
) {
  return VideoWidget(
    controller: controller,
    subtitleViewConfiguration: subtitleViewConfiguration,
  );
}
