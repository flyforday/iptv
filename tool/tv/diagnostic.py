"""Essai télé seulement : l'émulateur refuse le contexte OpenGL de mpv (« Could
not create EGL context »), l'image y reste noire. L'essai passe donc par la
sortie vidéo d'Android. Modifie la copie de travail, jamais l'app publiée."""

OLD = "VideoController(_player);"
NEW = """VideoController(
      _player,
      configuration: const VideoControllerConfiguration(
        vo: 'mediacodec_embed',
        hwdec: 'mediacodec',
      ),
    );"""

for path in ["lib/widgets/player_widget.dart", "lib/ui/guide/replay_screen.dart"]:
    source = open(path).read()
    assert source.count(OLD) == 1, path
    open(path, "w").write(source.replace(OLD, NEW))
