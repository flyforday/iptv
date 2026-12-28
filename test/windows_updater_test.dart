import 'dart:async';
import 'dart:io';

import 'package:another_iptv_player/services/update_service.dart';
import 'package:another_iptv_player/services/windows_updater.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tmp, source, dest;

  void write(Directory dir, Map<String, String> files) => files.forEach((n, c) {
    File(p.join(dir.path, p.joinAll(n.split('/'))))
      ..createSync(recursive: true)
      ..writeAsStringSync(c);
  });
  String read(String n) =>
      File(p.join(dest.path, p.joinAll(n.split('/')))).readAsStringSync();
  List<String> names() => [
    for (final f in dest.listSync(recursive: true).whereType<File>())
      p.split(p.relative(f.path, from: dest.path)).join('/'),
  ]..sort();
  Map<String, String> app(String v) => {
    'LemaireTV.exe': 'exe $v',
    'flutter_windows.dll': 'moteur',
    'data/app.so': 'code $v',
    'data/icudtl.dat': 'icu',
  };

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('maj é ');
    source = Directory(p.join(tmp.path, 'zip', 'LemaireTV'))
      ..createSync(recursive: true);
    dest = Directory(p.join(tmp.path, 'Télé de papa'))..createSync();
    WindowsUpdater.lockFile = File(p.join(tmp.path, 'verrou'));
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<int> install([List<String>? log]) => WindowsUpdater.install(
    source: source,
    dest: dest,
    note: (l) => log?.add(l),
    retryDelay: Duration.zero,
  );

  test('remplace seulement ce qui a changé, puis nettoie', () async {
    write(dest, app('53'));
    write(source, {...app('55'), 'msvcp140.dll': 'vc'});
    expect(await install(), 3);
    expect(read('LemaireTV.exe'), 'exe 55');
    expect(read('data/app.so'), 'code 55');
    WindowsUpdater.cleanup(dest);
    expect(names(), [
      'LemaireTV.exe',
      'data/app.so',
      'data/icudtl.dat',
      'flutter_windows.dll',
      'msvcp140.dll',
    ]);
  });

  test('un échange qui échoue remet toute l’ancienne version', () async {
    write(dest, app('53'));
    write(source, {...app('55'), 'nouveau.dll': 'x'});
    // Un dossier non vide à la place d'un fichier : l'échange est impossible.
    write(dest, {'nouveau.dll/bloque': ''});
    final log = <String>[];
    await expectLater(install(log), throwsA(isA<UpdateError>()));
    expect(read('LemaireTV.exe'), 'exe 53');
    expect(read('data/app.so'), 'code 53');
    expect(names().where((n) => n.contains(RegExp('nouveau\$|old'))), isEmpty);
    expect(log.last, 'Ancienne version remise en place');
  });

  test('le nettoyage attend la fin d’une installation bloquée', () async {
    write(dest, app('53'));
    write(source, {...app('55'), 'zz.dll': 'x'});
    write(dest, {'zz.dll/bloque': ''});
    final before = {for (final n in names()) n: read(n)};
    Timer(
      const Duration(milliseconds: 100),
      () => WindowsUpdater.cleanup(dest),
    );
    await expectLater(
      WindowsUpdater.exclusive(
        () => WindowsUpdater.install(
          source: source,
          dest: dest,
          note: (_) {},
          retryDelay: const Duration(milliseconds: 60),
        ),
      ),
      throwsA(isA<UpdateError>()),
    );
    expect({for (final n in names()) n: read(n)}, before);
  });

  test('le retour arrière attend un fichier tenu par un antivirus', () async {
    write(dest, app('53'));
    write(source, {...app('55'), 'zz.dll': 'x'});
    write(dest, {'zz.dll/bloque': ''});
    final before = {for (final n in names()) n: read(n)};
    RandomAccessFile? held;
    await expectLater(
      WindowsUpdater.install(
        source: source,
        dest: dest,
        retryDelay: const Duration(milliseconds: 40),
        note: (_) {
          if (held != null) return;
          final f = held = File(p.join(dest.path, 'data', 'app.so')).openSync();
          Timer(const Duration(milliseconds: 300), f.closeSync);
        },
      ),
      throwsA(isA<UpdateError>()),
    );
    expect({for (final n in names()) n: read(n)}, before);
  });

  test('une seule mise à jour à la fois', () async {
    final first = Completer<void>();
    final running = WindowsUpdater.exclusive(() => first.future);
    await expectLater(
      WindowsUpdater.exclusive(() async {}),
      throwsA(isA<UpdateError>()),
    );
    first.complete();
    await running;
    await WindowsUpdater.exclusive(() async {});
  });

  test('le nettoyage garde une sauvegarde devenue le seul exemplaire', () {
    write(dest, {'data/app.so.old': 'code 53'});
    WindowsUpdater.cleanup(dest);
    expect(read('data/app.so.old'), 'code 53');
  });

  test('le nettoyage épargne les fichiers de l’utilisateur', () {
    write(dest, app('53'));
    write(dest, {
      'LemaireTV.exe.old': '',
      'data/app.so.old1': '',
      'budget.xlsx.old': 'à garder',
      'autre.dll.old': 'à garder',
      'Photos/LemaireTV.exe.old': 'à garder',
    });
    WindowsUpdater.cleanup(dest);
    expect(
      names(),
      containsAll([
        'budget.xlsx.old',
        'autre.dll.old',
        'Photos/LemaireTV.exe.old',
      ]),
    );
    expect(names(), isNot(contains('LemaireTV.exe.old')));
    expect(names(), isNot(contains('data/app.so.old1')));
  });

  test('refuse un zip incomplet ou abîmé', () async {
    write(source, {'LemaireTV.exe': 'exe'});
    expect(
      () => WindowsUpdater.findSource(source.parent),
      throwsA(isA<UpdateError>()),
    );
    write(source, app('55'));
    expect(WindowsUpdater.findSource(source.parent).path, source.path);

    final zip = File(p.join(tmp.path, 'a.zip'))..writeAsStringSync('abc');
    const sha =
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
    await WindowsUpdater.checkDownload(zip, expectedSize: 3, sha256Hex: sha);
    await expectLater(
      WindowsUpdater.checkDownload(zip, expectedSize: 4),
      throwsA(isA<UpdateError>()),
    );
    await expectLater(
      WindowsUpdater.checkDownload(zip, expectedSize: 3, sha256Hex: '0$sha'),
      throwsA(isA<UpdateError>()),
    );
  });

  test('arrête de relancer après deux essais de la même version', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await WindowsUpdateAttempts.isStuck(55), isFalse);
    await WindowsUpdateAttempts.record(55);
    expect(await WindowsUpdateAttempts.isStuck(55), isFalse);
    await WindowsUpdateAttempts.record(55);
    expect(await WindowsUpdateAttempts.isStuck(55), isTrue);
    expect(await WindowsUpdateAttempts.isStuck(57), isFalse);
    await WindowsUpdateAttempts.record(57);
    expect(await WindowsUpdateAttempts.isStuck(57), isFalse);
  });
}
