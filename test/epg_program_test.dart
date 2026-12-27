import 'dart:convert';

import 'package:another_iptv_player/models/epg_program.dart';
import 'package:another_iptv_player/models/live_stream.dart';
import 'package:flutter_test/flutter_test.dart';

String b64(String s) => base64.encode(utf8.encode(s));

void main() {
  final now = DateTime(2026, 12, 27, 14, 30);
  EpgProgram program(DateTime start, int minutes) => EpgProgram(
    title: 'x',
    start: start,
    end: start.add(Duration(minutes: minutes)),
  );

  test('lit le guide : base64, tri, doublons et lignes illisibles', () {
    final list = EpgProgram.listFromJson({
      'epg_listings': [
        {
          'title': b64('Journal télévisé'),
          'description': b64('L’actualité'),
          'start_timestamp': '2000',
          'stop_timestamp': '3000',
        },
        {'title': b64('Film'), 'start_timestamp': 1000, 'stop_timestamp': 2000},
        {'title': b64('Bis'), 'start_timestamp': 1000, 'stop_timestamp': 2000},
        {'title': b64('Cassé'), 'start_timestamp': '', 'stop_timestamp': null},
        {'title': '', 'start_timestamp': 5000, 'stop_timestamp': 6000},
      ],
    });
    expect(list.map((p) => p.title), [
      'Film',
      'Journal télévisé',
      'Programme sans titre',
    ]);
    expect(list[1].description, 'L’actualité');
    expect(EpgProgram.listFromJson([]), isEmpty);
    expect(EpgProgram.listFromJson({'epg_listings': null}), isEmpty);
  });

  test('profondeur de replay annoncée par le fournisseur', () {
    int days(Object? archive, Object? duration) =>
        LiveStream.archiveDaysFromJson({
          'tv_archive': archive,
          'tv_archive_duration': duration,
        });
    expect(days(1, '7'), 7);
    expect(days('1', 1), 1);
    expect(days(0, '7'), 0);
    expect(days(null, null), 0);
  });

  test('un programme passé est lançable seulement dans la profondeur', () {
    ProgramStatus status(DateTime start, int archiveDays) => programStatus(
      program(start, 60),
      archiveDays: archiveDays,
      now: now,
    );
    expect(status(DateTime(2026, 12, 26, 20), 7), ProgramStatus.replay);
    expect(status(DateTime(2026, 12, 24, 20), 1), ProgramStatus.unavailable);
    expect(status(DateTime(2026, 12, 26, 20), 0), ProgramStatus.unavailable);
    expect(status(DateTime(2026, 12, 27, 14), 7), ProgramStatus.live);
    expect(status(DateTime(2026, 12, 27, 20), 7), ProgramStatus.upcoming);
  });

  test('les trous du guide deviennent des créneaux d’une heure', () {
    final filled = fillReplayGaps(
      [
        program(DateTime(2026, 12, 27, 10), 90),
        program(DateTime(2026, 12, 27, 14), 60),
      ],
      archiveDays: 1,
      now: now,
    );
    final slots = filled.where((p) => p.isSlot).toList();
    expect(slots.first.start, DateTime(2026, 12, 26, 15));
    expect(slots.map((p) => p.title), contains('De 11 h 30 à 12 h'));
    // Aucun créneau ne recouvre un programme connu ni ne dépasse maintenant.
    for (var i = 1; i < filled.length; i++) {
      expect(filled[i].start.isBefore(filled[i - 1].end), isFalse);
    }
    expect(slots.every((p) => !p.end.isAfter(now)), isTrue);
    expect(fillReplayGaps(const [], archiveDays: 0, now: now), isEmpty);
  });

  test('décalage horaire du serveur', () {
    // 2026-12-27 13:30:00 UTC.
    const t = 1798378200;
    expect(
      serverUtcOffset('2026-12-27 14:30:02', t),
      const Duration(hours: 1),
    );
    expect(
      serverUtcOffset('2026-12-27 08:29:59', t),
      const Duration(hours: -5),
    );
    expect(serverUtcOffset('', t), isNull);
    expect(serverUtcOffset('2026-12-27 14:30:00', 0), isNull);
  });

  test('adresse de replay à l’heure du serveur, avec 5 minutes de marge', () {
    final start = DateTime.utc(2026, 12, 26, 23, 30);
    String url(DateTime now) => buildTimeshiftUrl(
      baseUrl: 'http://exemple.net:8080',
      username: 'moi',
      password: 'a/b',
      streamId: '42',
      program: EpgProgram(
        title: 'x',
        start: start,
        end: start.add(const Duration(minutes: 90)),
      ),
      serverOffset: const Duration(hours: 9),
      now: now,
    );
    expect(
      url(DateTime.utc(2026, 12, 27, 12)),
      'http://exemple.net:8080/timeshift/moi/a%2Fb/95/2026-12-27:08-30/42.ts',
    );
    // Programme à peine terminé : la marge n'est pas encore enregistrée.
    expect(url(DateTime.utc(2026, 12, 27, 1, 2)), contains('/90/'));
  });

  test('noms des jours', () {
    expect(formatDay(DateTime(2026, 12, 27), now), "Aujourd'hui");
    expect(formatDay(DateTime(2026, 12, 26), now), 'Hier');
    expect(formatDay(DateTime(2026, 12, 28), now), 'Demain');
    expect(formatDay(DateTime(2026, 12, 23), now), 'Mercredi 23');
  });
}
