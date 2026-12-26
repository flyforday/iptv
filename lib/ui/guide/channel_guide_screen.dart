import 'package:flutter/material.dart';

import '../../models/content_type.dart';
import '../../models/epg_program.dart';
import '../../models/live_stream.dart';
import '../../models/playlist_content_model.dart';
import '../../screens/live_stream/live_stream_screen.dart';
import '../../services/app_state.dart';
import '../../utils/title_cleaner.dart';
import 'channel_guide_view.dart';
import 'replay_screen.dart';

ContentItem liveContentItem(LiveStream channel) => ContentItem(
  channel.streamId,
  channel.name,
  channel.streamIcon,
  ContentType.liveStream,
  liveStream: channel,
);

/// Charge et affiche le guide d'une chaîne (compte Xtream).
class ChannelGuideScreen extends StatefulWidget {
  final LiveStream channel;

  const ChannelGuideScreen({super.key, required this.channel});

  @override
  State<ChannelGuideScreen> createState() => _ChannelGuideScreenState();
}

class _ChannelGuideScreenState extends State<ChannelGuideScreen> {
  late LiveStream _channel = widget.channel;
  List<EpgProgram>? _programs;
  bool _guideMissing = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = AppState.xtreamCodeRepository!;
    setState(() {
      _failed = false;
      _programs = null;
    });

    await repo.ensureArchiveInfo();
    // La chaîne reçue peut venir d'un favori, sans information de replay.
    final channel =
        await repo.findLiveStreamById(_channel.streamId) ?? _channel;

    List<EpgProgram>? programs;
    try {
      programs = await repo.getChannelGuide(channel.streamId);
    } catch (_) {
      programs = null;
    }
    if (!mounted) return;

    final days = channel.archiveDays ?? 0;
    setState(() {
      _channel = channel;
      // Sans guide, une chaîne avec replay reste utilisable heure par heure.
      _failed = programs == null && days == 0;
      _guideMissing = programs == null || programs.isEmpty;
      _programs = fillReplayGaps(
        programs ?? const [],
        archiveDays: days,
        now: DateTime.now(),
      );
    });
  }

  void _watchLive() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LiveStreamScreen(content: liveContentItem(_channel)),
      ),
    );
  }

  void _replay(EpgProgram program) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReplayScreen(
          channel: _channel,
          programs: _programs!,
          initialIndex: _programs!.indexOf(program),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final programs = _programs;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          cleanTitle(_channel.name),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton.icon(
            onPressed: _watchLive,
            icon: const Icon(Icons.live_tv_rounded),
            label: const Text('Direct'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _failed
            ? GuideMessage(
                icon: Icons.cloud_off_rounded,
                text: 'Impossible de charger le guide. Vérifie ta connexion.',
                actionLabel: 'Réessayer',
                onAction: _load,
              )
            : programs == null
            ? const Center(child: CircularProgressIndicator())
            : ChannelGuideView(
                programs: programs,
                archiveDays: _channel.archiveDays ?? 0,
                now: DateTime.now(),
                guideMissing: _guideMissing,
                onReplay: _replay,
                onWatchLive: _watchLive,
              ),
      ),
    );
  }
}
