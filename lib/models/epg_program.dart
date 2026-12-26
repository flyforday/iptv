import 'dart:convert';

import 'package:another_iptv_player/utils/type_convertions.dart';

/// Un programme du guide TV. Les heures sont à l'heure de l'appareil.
class EpgProgram {
  final String title;
  final String description;
  final DateTime start;
  final DateTime end;

  /// Créneau d'une heure créé par l'app quand le guide n'a rien à cet endroit
  /// mais que la chaîne a un replay.
  final bool isSlot;

  const EpgProgram({
    required this.title,
    required this.start,
    required this.end,
    this.description = '',
    this.isSlot = false,
  });

  Duration get duration => end.difference(start);

  /// Lit la réponse de `get_simple_data_table`. Les programmes illisibles sont
  /// ignorés, les doublons (même heure de début) aussi.
  static List<EpgProgram> listFromJson(dynamic json) {
    final listings = json is Map ? json['epg_listings'] : null;
    if (listings is! List) return const [];
    final byStart = <int, EpgProgram>{};
    for (final e in listings) {
      if (e is! Map) continue;
      final start = safeInt(e['start_timestamp']);
      final end = safeInt(e['stop_timestamp']);
      if (start <= 0 || end <= start) continue;
      final title = _decode(e['title']);
      byStart.putIfAbsent(
        start,
        () => EpgProgram(
          title: title.isEmpty ? 'Programme sans titre' : title,
          description: _decode(e['description']),
          start: DateTime.fromMillisecondsSinceEpoch(start * 1000),
          end: DateTime.fromMillisecondsSinceEpoch(end * 1000),
        ),
      );
    }
    return byStart.values.toList()..sort((a, b) => a.start.compareTo(b.start));
  }

  /// Les textes du guide Xtream sont en base64 (rarement en clair).
  static String _decode(dynamic value) {
    final text = safeString(value);
    if (text.isEmpty) return '';
    try {
      return utf8.decode(base64.decode(base64.normalize(text))).trim();
    } catch (_) {
      return text;
    }
  }
}

enum ProgramStatus {
  /// Passé et encore dans les archives : peut être lancé.
  replay,

  /// En cours de diffusion.
  live,

  /// Pas encore diffusé.
  upcoming,

  /// Passé, sur une chaîne sans replay ou au-delà de sa profondeur.
  unavailable,
}

ProgramStatus programStatus(
  EpgProgram program, {
  required int archiveDays,
  required DateTime now,
}) {
  if (program.start.isAfter(now)) return ProgramStatus.upcoming;
  if (program.end.isAfter(now)) return ProgramStatus.live;
  final oldest = now.subtract(Duration(days: archiveDays));
  if (archiveDays <= 0 || program.start.isBefore(oldest)) {
    return ProgramStatus.unavailable;
  }
  return ProgramStatus.replay;
}

/// Comble les trous du guide par des créneaux d'une heure sur toute la période
/// de replay : on peut revenir en arrière même si le guide est vide.
List<EpgProgram> fillReplayGaps(
  List<EpgProgram> programs, {
  required int archiveDays,
  required DateTime now,
}) {
  if (archiveDays <= 0) return programs;
  final oldest = now.subtract(Duration(days: archiveDays));
  // Première heure ronde encore disponible.
  var cursor = DateTime(oldest.year, oldest.month, oldest.day, oldest.hour + 1);
  final result = <EpgProgram>[];

  void fillUntil(DateTime limit) {
    while (cursor.isBefore(limit)) {
      final nextHour = DateTime(
        cursor.year,
        cursor.month,
        cursor.day,
        cursor.hour + 1,
      );
      final end = nextHour.isBefore(limit) ? nextHour : limit;
      // Un petit trou entre deux programmes n'a pas besoin de créneau.
      if (end.difference(cursor) >= const Duration(minutes: 15)) {
        result.add(
          EpgProgram(
            title:
                'De ${formatClock(cursor)} à ${formatClock(end)}',
            start: cursor,
            end: end,
            isSlot: true,
          ),
        );
      }
      cursor = end;
    }
  }

  for (final p in programs) {
    fillUntil(p.start.isBefore(now) ? p.start : now);
    result.add(p);
    if (p.end.isAfter(cursor)) cursor = p.end;
  }
  fillUntil(now);
  return result..sort((a, b) => a.start.compareTo(b.start));
}

/// « 20 h », « 20 h 55 ».
String formatClock(DateTime t) => t.minute == 0
    ? '${t.hour} h'
    : '${t.hour} h ${t.minute.toString().padLeft(2, '0')}';

/// « Aujourd'hui », « Hier », « Mercredi 23 ».
String formatDay(DateTime day, DateTime now) {
  final diff = DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  if (diff == 0) return "Aujourd'hui";
  if (diff == -1) return 'Hier';
  if (diff == 1) return 'Demain';
  const names = [
    'Lundi',
    'Mardi',
    'Mercredi',
    'Jeudi',
    'Vendredi',
    'Samedi',
    'Dimanche',
  ];
  return '${names[day.weekday - 1]} ${day.day}';
}

/// Décalage du serveur avec UTC, d'après `time_now` (heure locale du serveur)
/// et `timestamp_now`. Null si le serveur ne donne pas ces informations.
Duration? serverUtcOffset(String timeNow, int timestampNow) {
  if (timestampNow <= 0) return null;
  final local = DateTime.tryParse('${timeNow.replaceFirst(' ', 'T')}Z');
  if (local == null) return null;
  final seconds = local.millisecondsSinceEpoch ~/ 1000 - timestampNow;
  // Les fuseaux sont des multiples de 15 minutes.
  final quarters = (seconds / 900).round();
  if (quarters.abs() > 14 * 4) return null;
  return Duration(minutes: quarters * 15);
}

/// Quelques minutes ajoutées à la fin : les programmes débordent souvent.
const _endMargin = Duration(minutes: 5);

/// `/timeshift/identifiant/code/minutes/AAAA-MM-JJ:HH-MM/chaîne.ts`, avec le
/// début à l'heure du serveur.
String buildTimeshiftUrl({
  required String baseUrl,
  required String username,
  required String password,
  required String streamId,
  required EpgProgram program,
  required Duration serverOffset,
  required DateTime now,
}) {
  var end = program.end.add(_endMargin);
  if (end.isAfter(now)) end = program.end;
  final minutes = (end.difference(program.start).inSeconds / 60).ceil();

  // Même fuseau que l'appareil : on prend l'heure de l'appareil à la date du
  // programme, juste même si l'heure d'été a changé entre-temps.
  final offset = serverOffset == now.timeZoneOffset
      ? program.start.toLocal().timeZoneOffset
      : serverOffset;
  final t = program.start.toUtc().add(offset);
  String two(int n) => n.toString().padLeft(2, '0');
  final start =
      '${t.year}-${two(t.month)}-${two(t.day)}:${two(t.hour)}-${two(t.minute)}';
  return '$baseUrl/timeshift/${Uri.encodeComponent(username)}/'
      '${Uri.encodeComponent(password)}/$minutes/$start/$streamId.ts';
}
