"""Essai télé seulement : journal détaillé de mpv, et sortie vidéo choisie par
`adb shell setprop debug.essai.vo`. Modifie la copie de travail de l'essai,
jamais l'app publiée."""
import re

p = "lib/widgets/player_widget.dart"
s = open(p).read()


def r(a, b):
    global s
    assert s.count(a) == 1, a
    s = s.replace(a, b)


r("PlayerConfiguration()", "const PlayerConfiguration(logLevel: MPVLogLevel.v)")
r("_videoController = VideoController(_player);", """
    _player.stream.log.listen((l) {
      if (RegExp('^(vo|vd|cplayer|libplacebo)').hasMatch(l.prefix)) {
        debugPrint('MPV ${l.prefix} ${l.level} ${l.text.trim()}');
      }
    });
    final vo = essai.Process.runSync('getprop', ['debug.essai.vo'])
        .stdout.toString().trim();
    _videoController = VideoController(
      _player,
      configuration: vo.isEmpty
          ? const VideoControllerConfiguration()
          : VideoControllerConfiguration(vo: vo, hwdec: 'mediacodec'),
    );""")
s = "import 'dart:io' as essai;\n" + s
open(p, "w").write(s)
