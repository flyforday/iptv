import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Erreur de mise à jour dont le message peut être montré à l'utilisateur.
class UpdateError implements Exception {
  final String message;

  const UpdateError(this.message);

  @override
  String toString() => message;
}

/// Remplacement des fichiers de Lemaire TV sur Windows.
///
/// Windows interdit d'écraser un .exe ou une .dll en cours d'utilisation, mais
/// autorise à les renommer. Les nouveaux fichiers sont donc d'abord tous copiés
/// à côté des anciens (« .nouveau »), puis échangés par renommage. Si un seul
/// échange échoue, tout est remis en place : l'app n'est jamais à moitié à jour.
class WindowsUpdater {
  static const exeName = 'LemaireTV.exe';
  static const _new = '.nouveau';
  static const _old = '.old';

  /// Tenu par la fenêtre qui met à jour ; Windows le libère si elle se ferme.
  static File lockFile = File(
    p.join(Directory.systemTemp.path, 'LemaireTV-maj.lock'),
  );
  static bool _busy = false;

  /// Fichiers sans lesquels l'app ne démarre pas.
  static final _required = [
    exeName,
    'flutter_windows.dll',
    p.join('data', 'app.so'),
    p.join('data', 'icudtl.dat'),
  ];

  /// Exécute [body] seul : ni une autre fenêtre de l'app ni le nettoyage ne
  /// touchent aux fichiers pendant ce temps.
  static Future<T> exclusive<T>(Future<T> Function() body) async {
    final lock = _tryLock();
    if (lock == null) {
      throw const UpdateError(
        'Une autre fenêtre de Lemaire TV fait déjà la mise à jour. '
        'Ferme celle-ci et utilise l’autre.',
      );
    }
    try {
      return await body();
    } finally {
      _unlock(lock);
    }
  }

  static RandomAccessFile? _tryLock() {
    if (_busy) return null;
    RandomAccessFile? file;
    try {
      file = lockFile.openSync(mode: FileMode.append);
      file.lockSync(FileLock.exclusive, 0, 1);
      _busy = true;
      return file;
    } catch (_) {
      try {
        file?.closeSync();
      } catch (_) {}
      return null;
    }
  }

  static void _unlock(RandomAccessFile lock) {
    _busy = false;
    try {
      lock.closeSync();
    } catch (_) {}
  }

  /// Le zip reçu est-il exactement celui qui a été publié ?
  static Future<void> checkDownload(
    File zip, {
    required int expectedSize,
    String? sha256Hex,
  }) async {
    final size = zip.lengthSync();
    final sizeOk = expectedSize <= 0 || size == expectedSize;
    final hashOk =
        sha256Hex == null ||
        (await sha256.bind(zip.openRead()).first).toString() ==
            sha256Hex.toLowerCase();
    if (!sizeOk || !hashOk) {
      throw const UpdateError(
        'Le téléchargement a été coupé ou abîmé. Réessaie.',
      );
    }
  }

  /// Dossier de l'app dans le zip décompressé.
  static Directory findSource(Directory unpacked) {
    for (final dir in [
      Directory(p.join(unpacked.path, 'LemaireTV')),
      unpacked,
    ]) {
      if (_required.every((f) => File(p.join(dir.path, f)).existsSync())) {
        return dir;
      }
    }
    throw const UpdateError('Le fichier téléchargé est incomplet.');
  }

  /// Installe [source] dans [dest] et renvoie le nombre de fichiers remplacés.
  static Future<int> install({
    required Directory source,
    required Directory dest,
    required void Function(String line) note,
    Duration retryDelay = const Duration(milliseconds: 400),
  }) async {
    final changed = <String>[];
    for (final entity in source.listSync(recursive: true)) {
      if (entity is! File) continue;
      final rel = p.relative(entity.path, from: source.path);
      final target = File(p.join(dest.path, rel));
      if (!target.existsSync() || !await _sameContent(entity, target)) {
        changed.add(rel);
      }
    }
    // L'exe porte le numéro de version : échangé en dernier, il n'annonce la
    // nouvelle version qu'une fois tout le reste en place.
    changed.sort((a, b) {
      if (a == exeName) return 1;
      if (b == exeName) return -1;
      return a.compareTo(b);
    });

    // 1. Copie à côté : l'installation en place n'est pas encore touchée.
    try {
      for (final rel in changed) {
        final staged = File(p.join(dest.path, '$rel$_new'));
        staged.parent.createSync(recursive: true);
        File(p.join(source.path, rel)).copySync(staged.path);
      }
    } catch (e) {
      note('Copie impossible : $e');
      _deleteStaged(dest, changed);
      throw const UpdateError(
        'Lemaire TV n’a pas pu écrire dans son dossier. '
        'Vérifie qu’il reste de la place sur le disque, puis réessaie.',
      );
    }

    // 2. Échange, avec retour arrière complet au premier échec.
    final swapped = <({File target, File? backup})>[];
    try {
      for (final rel in changed) {
        final target = File(p.join(dest.path, rel));
        File? backup;
        if (target.existsSync()) {
          backup = _freeBackup(target);
          await _rename(target, backup.path, retryDelay);
        }
        swapped.add((target: target, backup: backup));
        await _rename(File('${target.path}$_new'), target.path, retryDelay);
      }
    } catch (e) {
      note('Remplacement impossible : $e');
      var restored = true;
      for (final s in swapped.reversed) {
        try {
          await _restore(s.target, s.backup, retryDelay);
        } catch (e) {
          restored = false;
          note('Retour arrière impossible ${s.target.path} : $e');
        }
      }
      _deleteStaged(dest, changed);
      if (!restored) {
        throw const UpdateError(
          'Windows a interrompu la mise à jour en cours de route. '
          'Ne ferme pas Lemaire TV : appuie sur « Réessayer ». '
          'Si ça ne suffit pas, appuie sur « Télécharger » pour la réinstaller.',
        );
      }
      note('Ancienne version remise en place');
      throw const UpdateError(
        'Windows a bloqué le remplacement des fichiers. '
        'La version actuelle est intacte : redémarre l’ordinateur, '
        'puis relance Lemaire TV.',
      );
    }
    return changed.length;
  }

  /// Supprime les anciens fichiers laissés par la dernière mise à jour.
  /// Seuls ceux de l'app sont visés : si elle a été extraite au milieu
  /// d'autres documents, ceux-ci ne sont pas touchés.
  /// Sans effet pendant une mise à jour : les « .old » servent alors au retour
  /// arrière.
  static void cleanup(Directory dest) {
    final lock = _tryLock();
    if (lock == null) return;
    try {
      _cleanup(dest);
    } finally {
      _unlock(lock);
    }
  }

  static void _cleanup(Directory dest) {
    final data = Directory(p.join(dest.path, 'data'));
    final files = [
      ...dest.listSync().whereType<File>().where(
        (f) => _isLeftover(f.path, binariesOnly: true),
      ),
      if (data.existsSync())
        ...data
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => _isLeftover(f.path)),
    ];
    for (final f in files) {
      try {
        f.deleteSync();
      } catch (_) {
        // Encore utilisé : il partira au prochain lancement.
      }
    }
  }

  static bool _isLeftover(String path, {bool binariesOnly = false}) {
    final m = RegExp(r'^(.+?)(\.old\d*|\.nouveau)$').firstMatch(path);
    if (m == null) return false;
    final original = m.group(1)!;
    // Sans l'original, la sauvegarde est le seul exemplaire : on la garde.
    if (!File(original).existsSync()) return false;
    return !binariesOnly ||
        const ['.exe', '.dll'].contains(p.extension(original).toLowerCase());
  }

  /// Nom de sauvegarde libre : un « .old » encore verrouillé par une autre
  /// fenêtre de l'app ne doit pas bloquer la mise à jour.
  static File _freeBackup(File target) {
    for (var i = 0; ; i++) {
      final f = File('${target.path}$_old${i == 0 ? '' : i}');
      if (!f.existsSync()) return f;
      try {
        f.deleteSync();
        return f;
      } catch (_) {}
    }
  }

  /// Un antivirus peut tenir un fichier tout juste écrit pendant un instant.
  static Future<void> _rename(File from, String to, Duration delay) async {
    for (var attempt = 1; ; attempt++) {
      try {
        from.renameSync(to);
        return;
      } catch (_) {
        if (attempt == 5) rethrow;
        await Future<void>.delayed(delay);
      }
    }
  }

  /// Remet l'ancien fichier. Plus patient que l'échange (10 s) : renoncer ici
  /// laisserait l'app à moitié à jour.
  static Future<void> _restore(
    File target,
    File? backup,
    Duration delay,
  ) async {
    for (var attempt = 1; ; attempt++) {
      try {
        if (target.existsSync()) target.deleteSync();
        backup?.renameSync(target.path);
        return;
      } catch (_) {
        if (attempt == 25) rethrow;
        await Future<void>.delayed(delay);
      }
    }
  }

  static void _deleteStaged(Directory dest, List<String> rels) {
    for (final rel in rels) {
      try {
        final f = File(p.join(dest.path, '$rel$_new'));
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
  }

  static Future<bool> _sameContent(File a, File b) async {
    if (a.lengthSync() != b.lengthSync()) return false;
    final x = await a.readAsBytes();
    final y = await b.readAsBytes();
    for (var i = 0; i < x.length; i++) {
      if (x[i] != y[i]) return false;
    }
    return true;
  }
}
