import 'package:another_iptv_player/models/epg_program.dart';
import 'package:another_iptv_player/models/live_stream.dart';
import 'package:another_iptv_player/ui/guide/channel_guide_view.dart';
import 'package:another_iptv_player/ui/guide/guide_channels_screen.dart';
import 'package:another_iptv_player/ui/guide/replay_screen.dart';
import 'package:another_iptv_player/utils/app_themes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 12, 27, 14, 30);

EpgProgram _program(String title, DateTime start) => EpgProgram(
  title: title,
  start: start,
  end: start.add(const Duration(hours: 1)),
);

final _programs = [
  _program('Vieux film', DateTime(2026, 12, 24, 20)),
  _program('Match', DateTime(2026, 12, 26, 20)),
  _program('Journal', DateTime(2026, 12, 27, 14)),
  _program('Série', DateTime(2026, 12, 27, 15)),
];

void main() {
  Future<List<String>> pumpGuide(
    WidgetTester tester, {
    required int archiveDays,
    List<EpgProgram>? programs,
  }) async {
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.darkTheme,
        home: Scaffold(
          body: ChannelGuideView(
            programs: programs ?? _programs,
            archiveDays: archiveDays,
            now: _now,
            onReplay: (p) => calls.add(p.title),
            onWatchLive: () => calls.add('direct'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return calls;
  }

  testWidgets('hier : le programme se lance avec « Revoir »', (tester) async {
    final calls = await pumpGuide(tester, archiveDays: 2);
    expect(find.text('Revoir'), findsNothing);
    await tester.tap(find.text('En direct'));
    await tester.tap(find.text('Hier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revoir'));
    expect(calls, ['direct', 'Match']);
  });

  testWidgets('au-delà de la profondeur : message clair, rien ne se lance', (
    tester,
  ) async {
    final calls = await pumpGuide(tester, archiveDays: 1);
    await tester.tap(find.text('Jeudi 24'));
    await tester.pumpAndSettle();
    expect(find.text('Revoir'), findsNothing);
    await tester.tap(find.text('Vieux film'));
    await tester.pump();
    expect(find.textContaining('remonte à 1 jour.'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('chaîne sans replay : expliqué, pas de jours passés', (
    tester,
  ) async {
    await pumpGuide(tester, archiveDays: 0);
    expect(find.textContaining('ne propose pas le replay'), findsOneWidget);
    expect(find.text('Hier'), findsNothing);
    expect(find.text('Journal'), findsOneWidget);
  });

  testWidgets('chaîne sans replay ni guide : reste le direct', (tester) async {
    final calls = await pumpGuide(tester, archiveDays: 0, programs: const []);
    await tester.tap(find.text('Regarder le direct'));
    expect(calls, ['direct']);
  });

  testWidgets('la liste montre d’abord les chaînes avec replay', (
    tester,
  ) async {
    LiveStream channel(String name, int days) => LiveStream(
      streamId: name,
      name: name,
      streamIcon: '',
      categoryId: '1',
      epgChannelId: '',
      archiveDays: days,
    );
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GuideChannelsView(
            categories: [
              GuideCategory('TNT', [channel('Une', 7), channel('Deux', 0)]),
            ],
            onOpen: (c) => opened.add(c.name),
          ),
        ),
      ),
    );
    expect(find.text('Replay sur 7 jours'), findsOneWidget);
    expect(find.text('Deux'), findsNothing);
    await tester.tap(find.text('Toutes les chaînes'));
    await tester.pumpAndSettle();
    expect(find.text('Pas de replay'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'deu');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deux'));
    expect(opened, ['Deux']);
  });

  testWidgets('programme indisponible : message et retour au direct', (
    tester,
  ) async {
    var live = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          color: Colors.black,
          child: ReplayEndView(
            failed: true,
            programTitle: 'Match',
            nextTitle: 'Suite',
            onBack: () {},
            onLive: () => live++,
            onRestart: () {},
            onNext: () {},
          ),
        ),
      ),
    );
    expect(find.textContaining('pas disponible en replay'), findsOneWidget);
    expect(find.textContaining('Suivant'), findsNothing);
    await tester.tap(find.text('Regarder le direct'));
    expect(live, 1);
  });
}
