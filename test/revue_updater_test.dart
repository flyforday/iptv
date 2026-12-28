// Revue de la PR 19 : comportements attendus, avec de vrais fichiers bloqués.
import 'dart:async';
import 'dart:io';

import 'package:another_iptv_player/services/windows_updater.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tmp, source, dest;
  void write(Directory dir, Map<String, String> files) => files.forEach((n, c) {
    File(p.join(dir.path, p.joinAll(n.split('/'))))
      ..createSync(recursive: true)
      ..writeAsStringSync(c);
  });
  Map<String, String> state() => {
    for (final f in dest.listSync(recursive: true).whereType<File>())
      p.split(p.relative(f.path, from: dest.path)).join('/'): f
          .readAsStringSync(),
  };
  Map<String, String> app(String v) => {
    'LemaireTV.exe': 'exe $v',
    'flutter_windows.dll': 'moteur $v',
    'data/app.so': 'code $v',
    'data/icudtl.dat': 'icu',
    'data/flutter_assets/fonts/icones.otf': 'icones $v',
  };

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('revue é ');
    source = Directory(p.join(tmp.path, 'zip'))..createSync();
    dest = Directory(p.join(tmp.path, 'app'))..createSync();
    write(dest, app('53'));
    write(source, {...app('60'), 'zz.dll': 'x'});
  });
  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('A. nettoyage des 10 s pendant un échange bloqué', () async {
    // zz.dll est un dossier : l'échange échoue après 4 attentes de 400 ms.
    write(dest, {'zz.dll/bloque': ''});
    final before = state();
    Timer(const Duration(milliseconds: 600), () => WindowsUpdater.cleanup(dest));
    await expectLater(
      WindowsUpdater.install(source: source, dest: dest, note: print),
      throwsA(isA<UpdateError>()),
    );
    expect(state(), before, reason: 'la version en place doit rester intacte');
  });

  test('B. retour arrière alors qu’un fichier neuf est tenu ouvert', () async {
    write(dest, {'zz.dll/bloque': ''});
    final before = state();
    RandomAccessFile? held;
    final log = <String>[];
    await expectLater(
      WindowsUpdater.install(
        source: source,
        dest: dest,
        retryDelay: Duration.zero,
        note: (l) {
          log.add(l);
          print(l);
          // Un antivirus lit le fichier tout juste installé pendant un instant.
          if (held == null) {
            held = File(p.join(dest.path, 'data', 'app.so')).openSync();
            Timer(const Duration(milliseconds: 300), () => held!.closeSync());
          }
        },
      ),
      throwsA(isA<UpdateError>()),
    );
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(state(), before, reason: 'la version en place doit rester intacte');
  });
}
