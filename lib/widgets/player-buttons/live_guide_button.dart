import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../models/content_type.dart';
import '../../services/player_state.dart';
import '../../ui/guide/channel_guide_screen.dart';
import '../../utils/get_playlist_type.dart';
import '../../tv/tv_mode.dart';

/// Pendant le direct : ouvre le guide de la chaîne pour revenir en arrière.
class LiveGuideButton extends StatelessWidget {
  const LiveGuideButton({super.key});

  /// Vrai si la chaîne en cours a un guide (compte Xtream, en direct).
  static bool get available =>
      PlayerState.currentContent?.contentType == ContentType.liveStream &&
      isXtreamCode;

  static Future<void> open(BuildContext context) async {
    final channel = PlayerState.currentContent?.liveStream;
    if (channel == null) return;
    final navigator = Navigator.of(context);
    if (!isTv && isFullscreen(context)) await exitFullscreen(context);
    // Le guide remplace le lecteur : le direct se ferme, ce qui libère la
    // connexion pour le replay (souvent une seule par compte).
    navigator.pushReplacement(
      MaterialPageRoute(builder: (_) => ChannelGuideScreen(channel: channel)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!available) {
      return const SizedBox.shrink();
    }
    if (MediaQuery.sizeOf(context).width < 600) {
      return IconButton(
        tooltip: 'Guide et replay',
        onPressed: () => open(context),
        icon: const Icon(Icons.history_rounded, color: Colors.white),
      );
    }
    return TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: Colors.white),
      onPressed: () => open(context),
      icon: const Icon(Icons.history_rounded),
      label: const Text('Guide et replay'),
    );
  }
}
