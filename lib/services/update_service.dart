import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Une version publiée sur GitHub (Releases).
class AppRelease {
  final int build;
  final String name;
  final String pageUrl;
  final String? apkUrl;
  final String? ipaUrl;
  final String? zipUrl;

  const AppRelease({
    required this.build,
    required this.name,
    required this.pageUrl,
    this.apkUrl,
    this.ipaUrl,
    this.zipUrl,
  });
}

/// Mise à jour hors store : l'app lit la dernière Release GitHub, compare
/// son numéro à celui de l'app installée et propose de l'installer.
class UpdateService {
  /// Dépôt public où la fabrication automatique publie l'APK et l'IPA.
  static const releasesRepo = 'flyforday/iptv';

  static bool _checkedThisLaunch = false;

  /// Numéro de la Release : « v42 » → 42.
  static int? buildFromTag(String tag) =>
      int.tryParse(tag.replaceFirst(RegExp(r'^[vV]'), '').split('.').first);

  static Future<AppRelease?> latest() async {
    final res = await http
        .get(
          Uri.parse(
            'https://api.github.com/repos/$releasesRepo/releases/latest',
          ),
          headers: {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final build = buildFromTag(data['tag_name']?.toString() ?? '');
    if (build == null) return null;
    String? asset(String ext) {
      for (final a in (data['assets'] as List? ?? const [])) {
        final name = (a['name'] ?? '').toString().toLowerCase();
        if (name.endsWith(ext)) return a['browser_download_url']?.toString();
      }
      return null;
    }

    return AppRelease(
      build: build,
      name: data['name']?.toString() ?? 'v$build',
      pageUrl:
          data['html_url']?.toString() ??
          'https://github.com/$releasesRepo/releases/latest',
      apkUrl: asset('.apk'),
      ipaUrl: asset('.ipa'),
      zipUrl: asset('.zip'),
    );
  }

  static Future<int> installedBuild() async {
    final info = await PackageInfo.fromPlatform();
    return int.tryParse(info.buildNumber) ?? 0;
  }

  /// Au démarrage : une seule vérification par lancement, sans bruit si
  /// tout est à jour ou s'il n'y a pas de réseau.
  static Future<void> checkOnLaunch(BuildContext context) async {
    if (_checkedThisLaunch) return;
    _checkedThisLaunch = true;
    await check(context, silent: true);
  }

  /// [silent] : ne rien afficher si l'app est à jour ou en cas d'erreur.
  static Future<void> check(BuildContext context, {bool silent = false}) async {
    if (!Platform.isAndroid && !Platform.isIOS && !Platform.isWindows) return;
    AppRelease? release;
    int current = 0;
    try {
      release = await latest();
      current = await installedBuild();
    } catch (_) {
      release = null;
    }
    if (!context.mounted) return;
    if (release == null || release.build <= current) {
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              release == null
                  ? 'Impossible de vérifier les mises à jour.'
                  : 'Lemaire TV est à jour.',
            ),
          ),
        );
      }
      return;
    }
    await _offer(context, release);
  }

  static Future<void> _offer(BuildContext context, AppRelease release) async {
    final android = Platform.isAndroid;
    // Windows : aucune question, la mise à jour se fait toute seule
    // (téléchargement, remplacement, redémarrage).
    if (Platform.isWindows && release.zipUrl != null) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _WindowsUpdateDialog(url: release.zipUrl!),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        icon: const Icon(Icons.system_update_rounded, size: 36),
        title: const Text('Nouvelle version'),
        content: Text(
          android
              ? 'Une nouvelle version de Lemaire TV est disponible. '
                    'Elle se télécharge et s’installe en un instant, '
                    'tes profils et tes listes sont conservés.'
              : Platform.isWindows
              ? 'Une nouvelle version de Lemaire TV est disponible. '
                    'Elle se télécharge et Lemaire TV redémarre tout seul, '
                    'tes profils et tes listes sont conservés.'
              : 'Une nouvelle version de Lemaire TV est disponible. '
                    'Télécharge-la puis réinstalle-la avec AltStore '
                    'ou Sideloadly, comme la première fois.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Plus tard'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(
              android || Platform.isWindows ? 'Mettre à jour' : 'Télécharger',
            ),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    if (!android || release.apkUrl == null) {
      await launchUrl(
        Uri.parse(
          (Platform.isWindows ? release.zipUrl : release.ipaUrl) ??
              release.pageUrl,
        ),
        mode: LaunchMode.externalApplication,
      );
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DownloadDialog(url: release.apkUrl!),
    );
  }
}

/// Téléchargement de l'APK avec sa progression, puis installation.
class _DownloadDialog extends StatefulWidget {
  final String url;

  const _DownloadDialog({required this.url});

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
  double? _progress;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    setState(() {
      _error = null;
      _progress = null;
    });
    try {
      OtaUpdate()
          .execute(widget.url, destinationFilename: 'LemaireTV.apk')
          .listen(
            (event) {
              if (!mounted) return;
              switch (event.status) {
                case OtaStatus.DOWNLOADING:
                  final p = double.tryParse(event.value ?? '');
                  setState(() => _progress = p == null ? null : p / 100);
                  break;
                case OtaStatus.INSTALLING:
                case OtaStatus.INSTALLATION_DONE:
                  Navigator.of(context).pop();
                  break;
                case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
                  setState(
                    () => _error =
                        'Autorise Lemaire TV à installer des applications '
                        '(Réglages > Applis > Lemaire TV > Installer des '
                        'applis inconnues), puis réessaie.',
                  );
                  break;
                case OtaStatus.ALREADY_RUNNING_ERROR:
                  break;
                default:
                  setState(
                    () => _error =
                        'Le téléchargement a échoué. Vérifie ta connexion '
                        'et réessaie.',
                  );
              }
            },
            onError: (_) {
              if (mounted) {
                setState(() => _error = 'Le téléchargement a échoué.');
              }
            },
          );
    } catch (_) {
      setState(() => _error = 'Le téléchargement a échoué.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _progress;
    return AlertDialog(
      title: Text(_error == null ? 'Téléchargement…' : 'Mise à jour'),
      content: _error != null
          ? Text(_error!)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: p, minHeight: 6),
                ),
                const SizedBox(height: 10),
                Text(p == null ? 'Préparation…' : '${(p * 100).round()} %'),
              ],
            ),
      actions: [
        if (_error != null) ...[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
          FilledButton(onPressed: _start, child: const Text('Réessayer')),
        ],
      ],
    );
  }
}

/// Windows : télécharge le zip de la nouvelle version, puis un petit script
/// PowerShell attend la fermeture de l'app, remplace les fichiers du dossier
/// et relance Lemaire TV.
class _WindowsUpdateDialog extends StatefulWidget {
  final String url;

  const _WindowsUpdateDialog({required this.url});

  @override
  State<_WindowsUpdateDialog> createState() => _WindowsUpdateDialogState();
}

class _WindowsUpdateDialogState extends State<_WindowsUpdateDialog> {
  double? _progress;
  String? _error;
  bool _installing = false;

  final _log = StringBuffer();

  void _note(String line) => _log.writeln('${DateTime.now()} $line');

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _saveLog() async {
    try {
      await File(
        '${Directory.systemTemp.path}\\LemaireTV-maj.log',
      ).writeAsString(_log.toString());
    } catch (_) {}
  }

  /// Tout se fait dans l'app, sans script externe : téléchargement,
  /// décompression, remplacement des fichiers puis relance.
  /// Windows interdit d'écraser un .exe ou une .dll en cours d'utilisation,
  /// mais autorise à les renommer : l'ancien fichier devient « .old »
  /// (supprimé au lancement suivant) et le nouveau prend sa place.
  Future<void> _start() async {
    setState(() {
      _error = null;
      _progress = null;
      _installing = false;
    });
    _log.clear();
    final client = http.Client();
    try {
      final temp = Directory.systemTemp.path;
      final zip = File('$temp\\LemaireTV-maj.zip');
      _note('Téléchargement ${widget.url}');
      final res = await client.send(http.Request('GET', Uri.parse(widget.url)));
      if (res.statusCode != 200) {
        throw _UpdateError(
          'Le téléchargement a échoué (code ${res.statusCode}).',
        );
      }
      final total = res.contentLength ?? 0;
      var received = 0;
      final sink = zip.openWrite();
      await for (final chunk in res.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0 && mounted) {
          setState(() => _progress = received / total);
        }
      }
      await sink.close();
      _note('Zip reçu : $received octets');
      if (mounted) setState(() => _installing = true);

      // Décompression.
      final unpack = Directory('$temp\\LemaireTV-maj');
      if (unpack.existsSync()) unpack.deleteSync(recursive: true);
      unpack.createSync(recursive: true);
      await extractFileToDisk(zip.path, unpack.path);
      var src = Directory('${unpack.path}\\LemaireTV');
      if (!File('${src.path}\\LemaireTV.exe').existsSync()) src = unpack;
      if (!File('${src.path}\\LemaireTV.exe').existsSync()) {
        throw _UpdateError('Le fichier téléchargé est incomplet.');
      }
      _note('Décompressé dans ${src.path}');

      // Remplacement des fichiers qui ont changé.
      final exe = Platform.resolvedExecutable;
      final dest = File(exe).parent.path;
      var replaced = 0;
      for (final entity in src.listSync(recursive: true)) {
        if (entity is! File) continue;
        final rel = entity.path.substring(src.path.length + 1);
        final target = File('$dest\\$rel');
        if (target.existsSync() && await _sameContent(entity, target)) {
          continue;
        }
        target.parent.createSync(recursive: true);
        if (target.existsSync()) {
          final old = File('${target.path}.old');
          try {
            if (old.existsSync()) old.deleteSync();
          } catch (_) {}
          try {
            target.renameSync(old.path);
          } catch (e) {
            _note('Renommage impossible $rel : $e');
          }
        }
        try {
          entity.copySync(target.path);
          replaced++;
        } catch (e) {
          _note('Copie impossible $rel : $e');
          throw _UpdateError(
            'Impossible de remplacer les fichiers de Lemaire TV. '
            'Déplace le dossier LemaireTV dans « Documents », '
            'puis relance l’app depuis là.',
          );
        }
      }
      _note('$replaced fichiers remplacés dans $dest');
      try {
        unpack.deleteSync(recursive: true);
        zip.deleteSync();
      } catch (_) {}

      // Relance de la nouvelle version, puis fermeture de celle-ci.
      try {
        await Process.start(
          exe,
          const [],
          workingDirectory: dest,
          mode: ProcessStartMode.detached,
        );
      } catch (e) {
        _note('Relance directe impossible : $e');
        await Process.start('explorer.exe', [
          exe,
        ], mode: ProcessStartMode.detached);
      }
      _note('Relancé');
      await _saveLog();
      exit(0);
    } catch (e) {
      _note('Erreur : $e');
      await _saveLog();
      if (mounted) {
        setState(
          () => _error = e is _UpdateError
              ? e.message
              : 'La mise à jour a échoué. Vérifie ta connexion et réessaie.\n'
                    '($e)',
        );
      }
    } finally {
      client.close();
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

  @override
  Widget build(BuildContext context) {
    final p = _progress;
    return AlertDialog(
      title: Text(
        _error != null
            ? 'Mise à jour'
            : _installing
            ? 'Installation…'
            : 'Mise à jour de Lemaire TV…',
      ),
      content: _error != null
          ? Text(_error!)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: _installing ? null : p,
                    minHeight: 6,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _installing
                      ? 'Lemaire TV va redémarrer.'
                      : p == null
                      ? 'Préparation…'
                      : '${(p * 100).round()} %',
                ),
              ],
            ),
      actions: [
        if (_error != null) ...[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
          FilledButton(onPressed: _start, child: const Text('Réessayer')),
        ],
      ],
    );
  }
}

class _UpdateError implements Exception {
  final String message;

  const _UpdateError(this.message);

  @override
  String toString() => message;
}

/// Au démarrage sur Windows : supprime les anciens fichiers « .old »
/// laissés par la dernière mise à jour.
void cleanupWindowsUpdate() {
  if (!Platform.isWindows) return;
  try {
    final dir = File(Platform.resolvedExecutable).parent;
    for (final f in dir.listSync(recursive: true)) {
      if (f is File && f.path.endsWith('.old')) {
        try {
          f.deleteSync();
        } catch (_) {}
      }
    }
  } catch (_) {}
}
