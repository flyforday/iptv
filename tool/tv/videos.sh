#!/bin/bash
# Petites vidéos de test (mire animée, 10 min) pour le faux fournisseur.
set -e
mkdir -p "$1"; cd "$1"
enc="-c:v libx264 -preset ultrafast -g 48 -pix_fmt yuv420p -b:v 350k -maxrate 350k -bufsize 700k -c:a aac -b:a 64k -ac 2"
src() { echo "-f lavfi -i $1=size=640x360:rate=24:duration=600 -f lavfi -i sine=frequency=$2:duration=600"; }
printf '1\n00:00:01,000 --> 00:09:59,000\nSous-titre de test\n' > st.srt
ffmpeg -v error -y $(src testsrc2 440) $enc direct0.ts &
ffmpeg -v error -y $(src smptebars 330) $enc direct1.ts &
wait
ffmpeg -v error -y -i direct0.ts -c copy replay.ts
ffmpeg -v error -y -i direct0.ts -i st.srt -map 0:v -map 0:a -map 0:a -map 1 -c copy -c:s srt \
  -metadata:s:a:0 language=fre -metadata:s:a:1 language=eng -metadata:s:s:0 language=fre film.mkv
ls -l
