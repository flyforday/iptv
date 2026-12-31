#!/bin/bash
# Parcours à la télécommande dans un émulateur Google TV, profil fictif.
# Chaque capture est aussitôt recopiée dans le journal (base64).
APP=com.flyforday.iptv
adb() { timeout 90 "$(type -P adb)" "$@"; }
mkdir -p captures
k() { for x in "$@"; do adb shell input keyevent "$x"; sleep 0.7; done; }
UP=19 DOWN=20 LEFT=21 RIGHT=22 OK=23 BACK=4 ENTER=66
shot() { sleep "${2:-1.5}"; adb exec-out screencap -p > /tmp/s.png; [ -s /tmp/s.png ] || { echo "Émulateur arrêté avant $1"; exit 1; }; convert /tmp/s.png -resize 1280x720 -quality 72 "captures/$1.jpg"; echo "@@DEBUT $1.jpg $(date +%T)"; base64 -w 3000 "captures/$1.jpg"; echo "@@FIN"; }
type_() { k $OK; sleep 1.5; adb shell input text "$1"; sleep 1; }
# Attend qu'un texte s'affiche dans l'app.
attendre() { for i in $(seq 1 "$2"); do adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml 2>/dev/null | grep -q "$1" && return 0; sleep 2; done; return 1; }
start() { adb shell monkey -p $APP -c android.intent.category.LEANBACK_LAUNCHER 1 >/dev/null 2>&1; }

adb logcat -c
adb install -r "$1"
echo "Écran : $(adb shell wm size) $(adb shell wm density)"
adb shell pm list features | grep -E "leanback|television"
echo "Lanceur TV : $(adb shell cmd package resolve-activity --brief -c android.intent.category.LEANBACK_LAUNCHER $APP | tail -1)"

adb shell cmd locale set-app-locales $APP --locales fr-FR
[ -n "$3" ] && adb shell setprop debug.essai.vo "$3"
start; if attendre "Plus tard" 10; then shot 01-mise-a-jour-proposee; k $BACK; fi
shot 02-bienvenue 2
k $OK; shot 03-nouveau-profil 3
type_ Test; shot 04-clavier
k $ENTER; type_ 10.0.2.2:8080; k $ENTER
type_ demo; k $ENTER; type_ demo; shot 05-codes-saisis; k $ENTER
shot 06-accueil 25
k $DOWN $RIGHT $RIGHT; shot 07-rangee
k $DOWN; shot 08-rangee-suivante
k $BACK; shot 09-menu
k $DOWN $OK; shot 10-films 3
k $RIGHT $OK; shot 11-fiche-film 5
k $OK; shot 12-lecture-film 9
if [ "$2" = video ]; then
  adb logcat -d | grep -iE "flutter |gralloc|EGL|ImageReader|MPV" | tail -200
  exit 0
fi
shot 13-plein-ecran 6
k $RIGHT $RIGHT $RIGHT; shot 14-avance 3
k $DOWN $RIGHT $OK; shot 15-audio-sous-titres 2
k $BACK $BACK $BACK; shot 16-apres-film 3
k $BACK; k $DOWN $OK; shot 17-series 3
k $OK; shot 18-fiche-serie 5
k $BACK $BACK $DOWN $OK; shot 19-chaines 3
k $DOWN $OK; shot 20-direct 9
k $UP; shot 21-chaine-suivante 5
k $OK $RIGHT $OK; shot 22-liste-chaines 2
k $BACK $RIGHT $OK; shot 23-guide-depuis-direct 5
k $UP $UP; shot 24-guide-programme
k $OK; shot 25-replay 9
k $OK; shot 26-replay-pause 2
k $RIGHT $OK; shot 27-retour-au-direct 9
k $BACK $BACK $BACK; shot 28-apres-direct 3
k $RIGHT $UP $UP $UP $UP $OK; shot 29-guide-chaines 4
k $BACK; sleep 1; k $BACK $DOWN $DOWN $OK; shot 30-profil 2
k $DOWN $OK; shot 31-reglages 4
k $BACK; sleep 1; shot 31b-retour-menu
k $UP $UP $UP $UP $UP $UP $UP $OK; sleep 2; adb shell input text Horiz; shot 32-recherche 4
k $ENTER; shot 32b-resultats 3

echo "::group::Mise à jour dans l'app"
adb shell appops set $APP REQUEST_INSTALL_PACKAGES allow
echo "Avant : $(adb shell dumpsys package $APP | grep -m1 versionCode)"
for i in 1 2 3; do adb shell am force-stop $APP; start; attendre "Plus tard" 10 && break; done
shot 33-mise-a-jour; k $OK; shot 34-telechargement 2
for i in $(seq 1 24); do sleep 5; adb shell dumpsys activity activities | grep -m1 topResumedActivity | grep -qi install && break; done
shot 35-installateur 3
k $LEFT $OK; sleep 30; k $OK; shot 36-apres 15
echo "Après : $(adb shell dumpsys package $APP | grep -m1 versionCode)"
echo "::endgroup::"

echo "::group::Journal de l'app"
adb logcat -d | grep -E " flutter |FATAL|ANR in" | grep -v "MPV" | tail -150
echo "::endgroup::"
