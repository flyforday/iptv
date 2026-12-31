import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'windows_updater.dart';
import '../tv/tv_mode.dart';

/// Une version publiée sur GitHub (Releases).
class AppRelease {
  final int build;
  final String name;
  final String pageUrl;
  final String? apkUrl;
  final String? ipaUrl;
  final String? zipUrl;

  /// Installateur Windows en un double-clic, pour réinstaller à la main.
  final String? setupUrl;

  /// Empreinte SHA-256 du zip, publiée par GitHub.
  final String? zipSha256;

  const AppRelease({
    required this.build,
    required this.name,
    required this.pageUrl,
    this.apkUrl,
    this.ipaUrl,
    this.zipUrl,
    this.setupUrl,
    this.zipSha256,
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
    Map<String, dynamic>? find(String ext) {
      for (final a in (data['assets'] as List? ?? const [])) {
        final name = (a['name'] ?? '').toString().toLowerCase();
        if (name.endsWith(ext)) return a as Map<String, dynamic>;
      }
      return null;
    }

    String? asset(String ext) => find(ext)?['browser_download_url']?.toString();
    final digest = find('.zip')?['digest']?.toString() ?? '';

    return AppRelease(
      build: build,
      name: data['name']?.toString() ?? 'v$build',
      pageUrl:
          data['html_url']?.toString() ??
          'https://github.com/$releasesRepo/releases/latest',
      apkUrl: asset('.apk'),
      ipaUrl: asset('.ipa'),
      zipUrl: asset('.zip'),
      setupUrl: asset('.exe'),
      zipSha256: digest.startsWith('sha256:') ? digest.substring(7) : null,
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
    // Release dont le zip n'est pas (encore) en ligne : rien à installer.
    if (Platform.isWindows && release != null && release.zipUrl == null) {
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
    await _offer(context, release, silent: silent);
  }

  static Future<void> _offer(
    BuildContext context,
    AppRelease release, {
    required bool silent,
  }) async {
    final android = Platform.isAndroid;
    // Windows : aucune question, la mise à jour se fait toute seule
    // (téléchargement, remplacement, redémarrage).
    if (Platform.isWindows) {
      // Au démarrage, une version qui n'a pas pris après deux essais n'est
      // plus relancée d'office : sinon l'app redémarrerait sans fin.
      final stuck =
          silent && await WindowsUpdateAttempts.isStuck(release.build);
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _WindowsUpdateDialog(release: release, stuck: stuck),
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
            autofocus: isTv,
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(android ? 'Mettre à jour' : 'Télécharger'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    if (!android || release.apkUrl == null) {
      await launchUrl(
        Uri.parse(release.ipaUrl ?? release.pageUrl),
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
                    () => _error = isTv
                        ? 'Autorise Lemaire TV à installer des applications '
                              '(Paramètres de la télé > Applis > Sécurité et '
                              'restrictions > Sources inconnues), puis réessaie.'
                        : 'Autorise Lemaire TV à installer des applications '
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
          FilledButton(
            autofocus: isTv,
            onPressed: _start,
            child: const Text('Réessayer'),
          ),
        ],
      ],
    );
  }
}

/// Compte les installations lancées pour une même version sur Windows.
class WindowsUpdateAttempts {
  static const _build = 'maj_windows_version';
  static const _count = 'maj_windows_essais';
  static const max = 2;

  static Future<bool> isStuck(int build) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_build) == build && (prefs.getInt(_count) ?? 0) >= max;
  }

  static Future<void> record(int build) async {
    final prefs = await SharedPreferences.getInstance();
    final same = prefs.getInt(_build) == build;
    await prefs.setInt(_count, same ? (prefs.getInt(_count) ?? 0) + 1 : 1);
    await prefs.setInt(_build, build);
  }
}

/// Windows : télécharge le zip de la nouvelle version, remplace les fichiers
/// de l'app puis la relance, le tout sans script externe.
class _WindowsUpdateDialog extends StatefulWidget {
  final AppRelease release;

  /// Les essais précédents n'ont rien changé : proposer l'aide, sans relancer.
  final bool stuck;

  const _WindowsUpdateDialog({required this.release, this.stuck = false});

  @override
  State<_WindowsUpdateDialog> createState() => _WindowsUpdateDialogState();
}

class _WindowsUpdateDialogState extends State<_WindowsUpdateDialog> {
  double? _progress;
  String? _error;
  bool _installing = false;

  @override
  void initState() {
    super.initState();
    if (widget.stuck) {
      _error =
          'La nouvelle version n’arrive pas à s’installer toute seule. '
          'Tu peux continuer à utiliser Lemaire TV, réessayer, '
          'ou la télécharger pour la réinstaller.';
    } else {
      _start();
    }
  }

  static File get _logFile =>
      File('${Directory.systemTemp.path}\\LemaireTV-maj.log');

  /// Écrit au fur et à mesure : le journal survit aux échecs et garde les
  /// essais précédents.
  static void _note(String line) {
    try {
      if (_logFile.existsSync() && _logFile.lengthSync() > 200000) {
        _logFile.deleteSync();
      }
      _logFile.writeAsStringSync(
        '${DateTime.now()} $line\r\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {}
  }

  Future<void> _start() async {
    setState(() {
      _error = null;
      _progress = null;
      _installing = false;
    });
    try {
      await WindowsUpdater.exclusive(_download);
    } catch (e) {
      _note('Erreur : $e');
      if (mounted) {
        setState(
          () => _error = e is UpdateError
              ? e.message
              : 'La mise à jour a échoué. Vérifie ta connexion et réessaie.\n'
                    '($e)',
        );
      }
    }
  }

  Future<void> _download() async {
    final client = http.Client();
    try {
      final exe = Platform.resolvedExecutable;
      final current = await UpdateService.installedBuild();
      _note('--- Version $current vers ${widget.release.build}, $exe');

      final temp = Directory.systemTemp.path;
      final zip = File('$temp\\LemaireTV-maj.zip');
      final res = await client
          .send(http.Request('GET', Uri.parse(widget.release.zipUrl!)))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) {
        throw UpdateError(
          'Le téléchargement a échoué (code ${res.statusCode}).',
        );
      }
      final total = res.contentLength ?? 0;
      var received = 0;
      final sink = zip.openWrite();
      try {
        await for (final chunk in res.stream.timeout(
          const Duration(seconds: 60),
        )) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0 && mounted) {
            setState(() => _progress = received / total);
          }
        }
      } finally {
        await sink.close();
      }
      _note('Zip reçu : $received octets');
      await WindowsUpdater.checkDownload(
        zip,
        expectedSize: total,
        sha256Hex: widget.release.zipSha256,
      );
      if (mounted) setState(() => _installing = true);

      final unpack = Directory('$temp\\LemaireTV-maj');
      if (unpack.existsSync()) unpack.deleteSync(recursive: true);
      unpack.createSync(recursive: true);
      await extractFileToDisk(zip.path, unpack.path);

      await WindowsUpdateAttempts.record(widget.release.build);
      final dest = File(exe).parent;
      final replaced = await WindowsUpdater.install(
        source: WindowsUpdater.findSource(unpack),
        dest: dest,
        note: _note,
      );
      _note('$replaced fichiers remplacés');
      try {
        unpack.deleteSync(recursive: true);
        zip.deleteSync();
      } catch (_) {}

      // Relance de la nouvelle version, puis fermeture de celle-ci.
      try {
        await Process.start(
          exe,
          const [],
          workingDirectory: dest.path,
          mode: ProcessStartMode.detached,
        );
      } catch (e) {
        _note('Relance directe impossible : $e');
        await Process.start('explorer.exe', [
          exe,
        ], mode: ProcessStartMode.detached);
      }
      _note('Relancé');
      exit(0);
    } finally {
      client.close();
    }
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
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse(widget.release.setupUrl ?? widget.release.zipUrl!),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('Télécharger'),
          ),
          FilledButton(
            autofocus: isTv,
            onPressed: _start,
            child: const Text('Réessayer'),
          ),
        ],
      ],
    );
  }
}

/// Au démarrage sur Windows : supprime les anciens fichiers laissés par la
/// dernière mise à jour, une fois l'ancienne fenêtre vraiment fermée.
void cleanupWindowsUpdate() {
  if (!Platform.isWindows) return;
  Future<void>.delayed(const Duration(seconds: 10), () {
    try {
      WindowsUpdater.cleanup(File(Platform.resolvedExecutable).parent);
    } catch (_) {}
  });
}
