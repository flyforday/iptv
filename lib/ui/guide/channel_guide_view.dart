import 'package:flutter/material.dart';

import '../../models/epg_program.dart';
import '../../utils/app_themes.dart';
import '../../utils/helpers.dart';
import '../widgets/arrow_scroller.dart';
import '../../tv/tv_mode.dart';

/// Guide d'une chaîne : un jour à la fois, les programmes passés encore
/// disponibles ont un bouton « Revoir ».
class ChannelGuideView extends StatefulWidget {
  /// Programmes triés par heure de début, trous déjà comblés.
  final List<EpgProgram> programs;
  final int archiveDays;
  final DateTime now;

  /// Vrai si le fournisseur n'a pas renvoyé de guide pour cette chaîne.
  final bool guideMissing;
  final void Function(EpgProgram program) onReplay;
  final VoidCallback onWatchLive;

  const ChannelGuideView({
    super.key,
    required this.programs,
    required this.archiveDays,
    required this.now,
    required this.onReplay,
    required this.onWatchLive,
    this.guideMissing = false,
  });

  @override
  State<ChannelGuideView> createState() => _ChannelGuideViewState();
}

class _ChannelGuideViewState extends State<ChannelGuideView> {
  static const _rowHeight = 84.0;

  final _selectedChip = GlobalKey();
  late DateTime _day = _dayOf(widget.now);

  static DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  @override
  void initState() {
    super.initState();
    // Aujourd'hui est vers la droite : les jours passés sont à sa gauche.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _selectedChip.currentContext;
      if (chip != null) Scrollable.ensureVisible(chip, alignment: 0.75);
    });
  }

  List<DateTime> _days() {
    final today = _dayOf(widget.now);
    final days = {today, for (final p in widget.programs) _dayOf(p.start)};
    return days
        // Sans replay, les jours passés n'offrent rien à regarder.
        .where((d) => widget.archiveDays > 0 || !d.isBefore(today))
        .toList()
      ..sort();
  }

  ProgramStatus _status(EpgProgram p) =>
      programStatus(p, archiveDays: widget.archiveDays, now: widget.now);

  void _explainUpcoming() {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: Text('Ce programme n’a pas encore commencé.'),
        ),
      );
  }

  void _explainUnavailable() {
    final days = widget.archiveDays;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            days > 0
                ? 'Ce programme n’est plus disponible : le replay de cette '
                      'chaîne remonte à ${daysLabel(days)}.'
                : 'Cette chaîne ne propose pas le replay.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final days = _days();
    final programs = widget.programs
        .where((p) => _dayOf(p.start) == _day)
        .toList();
    final rowHeight =
        _rowHeight * MediaQuery.textScalerOf(context).scale(16) / 16;

    // On ouvre sur le programme en cours, le précédent visible au-dessus.
    final current = programs.indexWhere(
      (p) => _status(p) == ProgramStatus.live,
    );
    final offset = current > 1 ? (current - 1) * rowHeight : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _notice(context),
        if (days.length > 1) _dayBar(days),
        Expanded(
          child: programs.isEmpty
              ? _empty(context)
              : ListView.builder(
                  key: ValueKey(_day),
                  controller: ScrollController(initialScrollOffset: offset),
                  padding: const EdgeInsets.only(bottom: 24),
                  itemExtent: rowHeight,
                  itemCount: programs.length,
                  itemBuilder: (context, i) => _ProgramRow(
                    program: programs[i],
                    status: _status(programs[i]),
                    now: widget.now,
                    onReplay: () => widget.onReplay(programs[i]),
                    onWatchLive: widget.onWatchLive,
                    onUnavailable: _explainUnavailable,
                    // Télé : la ligne « à venir » se sélectionne aussi, pour
                    // pouvoir lire la suite du programme.
                    onUpcoming: isTv ? _explainUpcoming : null,
                    autofocus:
                        isTv && i == (current < 0 ? 0 : current),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _notice(BuildContext context) {
    final theme = Theme.of(context);
    final hasReplay = widget.archiveDays > 0;
    final text = !hasReplay
        ? 'Cette chaîne ne propose pas le replay. Tu peux la regarder en direct.'
        : widget.guideMissing
        ? 'Pas de guide pour cette chaîne, mais tu peux revoir les '
              'derniers jours heure par heure.'
        : 'Replay disponible sur ${daysLabel(widget.archiveDays)} : appuie sur '
              '« Revoir ».';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(
        children: [
          Icon(
            hasReplay ? Icons.history_rounded : Icons.info_outline_rounded,
            size: 20,
            color: hasReplay
                ? AppColors.pink
                : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dayBar(List<DateTime> days) {
    return ArrowScroller(
      compact: true,
      builder: (context, controller) => SingleChildScrollView(
        controller: controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Row(
          children: [
            for (final d in days)
              Padding(
                key: d == _day ? _selectedChip : null,
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(formatDay(d, widget.now)),
                  selected: d == _day,
                  labelStyle: d == _day
                      ? Theme.of(context).chipTheme.secondaryLabelStyle
                      : null,
                  onSelected: (_) => setState(() => _day = d),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _empty(BuildContext context) => GuideMessage(
    icon: Icons.event_busy_rounded,
    text: 'Pas de programme connu pour ce jour.',
    actionLabel: 'Regarder le direct',
    onAction: widget.onWatchLive,
  );
}

/// « 1 jour », « 7 jours ».
String daysLabel(int days) => days == 1 ? '1 jour' : '$days jours';

class _ProgramRow extends StatelessWidget {
  final EpgProgram program;
  final ProgramStatus status;
  final DateTime now;
  final VoidCallback onReplay;
  final VoidCallback onWatchLive;
  final VoidCallback onUnavailable;
  final VoidCallback? onUpcoming;
  final bool autofocus;

  const _ProgramRow({
    required this.program,
    required this.status,
    required this.now,
    required this.onReplay,
    required this.onWatchLive,
    required this.onUnavailable,
    this.onUpcoming,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final faded = status == ProgramStatus.unavailable;
    final live = status == ProgramStatus.live;
    final minutes = program.duration.inMinutes;

    return Material(
      color: live
          ? AppColors.pink.withValues(alpha: 0.10)
          : Colors.transparent,
      child: InkWell(
        onTap: switch (status) {
          ProgramStatus.replay => onReplay,
          ProgramStatus.live => onWatchLive,
          ProgramStatus.unavailable => onUnavailable,
          ProgramStatus.upcoming => onUpcoming,
        },
        autofocus: autofocus,
        child: Padding(
          // Sur ordinateur, la barre de défilement reste visible à droite.
          padding: EdgeInsets.only(left: 16, right: isDesktop ? 30 : 16),
          child: Row(
            children: [
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(62),
                child: Text(
                  formatClock(program.start),
                  maxLines: 1,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: faded ? muted : null,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      program.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: faded ? muted : null,
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (live)
                      Padding(
                        padding: const EdgeInsets.only(top: 5, right: 12),
                        child: LinearProgressIndicator(
                          value:
                              now.difference(program.start).inSeconds /
                              program.duration.inSeconds,
                          minHeight: 4,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      )
                    else
                      Text(
                        [
                          '$minutes min',
                          if (program.description.isNotEmpty)
                            program.description.replaceAll('\n', ' '),
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Télé : OK sur la ligne suffit, un seul arrêt par programme.
              if (isTv)
                ExcludeFocus(child: _action(theme, muted))
              else
                _action(theme, muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _action(ThemeData theme, Color muted) {
    switch (status) {
      case ProgramStatus.replay:
        return FilledButton.icon(
          onPressed: onReplay,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 42),
            padding: const EdgeInsets.only(left: 10, right: 14),
          ),
          icon: const Icon(Icons.play_arrow_rounded, size: 22),
          label: const Text('Revoir'),
        );
      case ProgramStatus.live:
        return OutlinedButton(
          onPressed: onWatchLive,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 42),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            foregroundColor: AppColors.pink,
            side: const BorderSide(color: AppColors.pink, width: 1.4),
          ),
          child: const Text('En direct'),
        );
      case ProgramStatus.upcoming:
      case ProgramStatus.unavailable:
        return Text(
          status == ProgramStatus.upcoming ? 'À venir' : 'Indisponible',
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        );
    }
  }
}

/// Message plein écran avec une action (guide vide, erreur…).
class GuideMessage extends StatelessWidget {
  final IconData icon;
  final String text;
  final String actionLabel;
  final VoidCallback onAction;

  const GuideMessage({
    super.key,
    required this.icon,
    required this.text,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: muted),
            const SizedBox(height: 14),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 16),
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}
