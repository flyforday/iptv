import 'package:flutter/material.dart';

import '../../models/live_stream.dart';
import '../../repositories/user_preferences.dart';
import '../../services/app_state.dart';
import '../../utils/app_themes.dart';
import '../../utils/title_cleaner.dart';
import '../widgets/app_image.dart';
import 'channel_guide_screen.dart';
import 'channel_guide_view.dart';
import '../../tv/tv_focus.dart';
import '../../tv/tv_mode.dart';

class GuideCategory {
  final String name;
  final List<LiveStream> channels;

  const GuideCategory(this.name, this.channels);
}

/// Choix de la chaîne dont on veut voir le guide et le replay.
class GuideChannelsScreen extends StatefulWidget {
  const GuideChannelsScreen({super.key});

  @override
  State<GuideChannelsScreen> createState() => _GuideChannelsScreenState();
}

class _GuideChannelsScreenState extends State<GuideChannelsScreen> {
  List<GuideCategory>? _categories;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = AppState.xtreamCodeRepository!;
    await repo.ensureArchiveInfo();
    final categories = await repo.getLiveCategories() ?? const [];
    final byCategory = <String, List<LiveStream>>{};
    for (final c in await repo.getLiveChannels() ?? const <LiveStream>[]) {
      byCategory.putIfAbsent(c.categoryId, () => []).add(c);
    }
    final result = <GuideCategory>[];
    for (final c in categories) {
      final channels = byCategory[c.categoryId];
      if (channels == null) continue;
      if (await UserPreferences.getHiddenCategory(c.categoryId)) continue;
      result.add(GuideCategory(cleanTitle(c.categoryName), channels));
    }
    if (mounted) setState(() => _categories = result);
  }

  @override
  Widget build(BuildContext context) {
    final categories = _categories;
    return Scaffold(
      appBar: AppBar(title: const Text('Guide et replay')),
      body: SafeArea(
        top: false,
        child: categories == null
            ? const Center(child: CircularProgressIndicator())
            : GuideChannelsView(
                categories: categories,
                onOpen: (channel) => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChannelGuideScreen(channel: channel),
                  ),
                ),
              ),
      ),
    );
  }
}

class GuideChannelsView extends StatefulWidget {
  final List<GuideCategory> categories;
  final void Function(LiveStream channel) onOpen;

  const GuideChannelsView({
    super.key,
    required this.categories,
    required this.onOpen,
  });

  @override
  State<GuideChannelsView> createState() => _GuideChannelsViewState();
}

class _GuideChannelsViewState extends State<GuideChannelsView> {
  late final bool _anyReplay = widget.categories.any(
    (c) => c.channels.any((l) => l.hasReplay),
  );
  late bool _onlyReplay = _anyReplay;
  final _open = <GuideCategory>{};
  String _query = '';

  @override
  void initState() {
    super.initState();
    if (widget.categories.isNotEmpty) {
      _open.add(
        widget.categories.firstWhere(
          (c) => c.channels.any((l) => l.hasReplay),
          orElse: () => widget.categories.first,
        ),
      );
    }
  }

  /// Lignes affichées : une catégorie, ou une de ses chaînes.
  List<Object> _rows() {
    final query = _query.toLowerCase();
    final rows = <Object>[];
    for (final c in widget.categories) {
      final channels = c.channels
          .where(
            (l) =>
                (!_onlyReplay || l.hasReplay) &&
                (query.isEmpty || l.name.toLowerCase().contains(query)),
          )
          .toList();
      if (channels.isEmpty) continue;
      rows.add(c);
      if (query.isNotEmpty || _open.contains(c)) rows.addAll(channels);
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final rows = _rows();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: TvField(
            builder: (context, node, readOnly) => TextField(
              focusNode: node,
              readOnly: readOnly,
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: const InputDecoration(
                hintText: 'Chercher une chaîne',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
        ),
        if (_anyReplay)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: [
                for (final only in [true, false])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(only ? 'Avec replay' : 'Toutes les chaînes'),
                      selected: _onlyReplay == only,
                      labelStyle: _onlyReplay == only
                          ? theme.chipTheme.secondaryLabelStyle
                          : null,
                      onSelected: (_) => setState(() => _onlyReplay = only),
                    ),
                  ),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(
              'Ton fournisseur ne propose pas de replay. Tu peux consulter le '
              'guide des chaînes.',
              style: TextStyle(color: muted),
            ),
          ),
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: Text(
                    'Aucune chaîne trouvée.',
                    style: TextStyle(color: muted),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: rows.length,
                  itemBuilder: (context, i) => switch (rows[i]) {
                    final GuideCategory c => _categoryRow(theme, c),
                    final LiveStream l => _channelRow(
                      theme,
                      l,
                      // Télé : on arrive directement sur la première chaîne.
                      autofocus: isTv && i == 1,
                    ),
                    _ => const SizedBox.shrink(),
                  },
                ),
        ),
      ],
    );
  }

  Widget _categoryRow(ThemeData theme, GuideCategory c) {
    final open = _query.isNotEmpty || _open.contains(c);
    return ListTile(
      title: Text(
        c.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
      trailing: Icon(
        open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
      ),
      onTap: _query.isNotEmpty
          ? null
          : () => setState(
              () => _open.contains(c) ? _open.remove(c) : _open.add(c),
            ),
    );
  }

  Widget _channelRow(ThemeData theme, LiveStream l, {bool autofocus = false}) {
    return ListTile(
      autofocus: autofocus,
      minTileHeight: 64,
      leading: Container(
        width: 64,
        height: 44,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
        ),
        child: AppImage(
          url: l.streamIcon,
          fit: BoxFit.contain,
          cacheWidth: 160,
          fallback: (_) => Icon(
            Icons.live_tv_rounded,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      title: Text(
        cleanTitle(l.name),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        l.hasReplay
            ? 'Replay sur ${daysLabel(l.archiveDays!)}'
            : 'Pas de replay',
        style: TextStyle(
          color: l.hasReplay
              // Télé : reste lisible sur la ligne sélectionnée, rose.
              ? (isTv ? AppColors.pinkLight : AppColors.pink)
              : theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => widget.onOpen(l),
    );
  }
}
