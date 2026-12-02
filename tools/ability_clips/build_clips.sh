#!/bin/bash
# Schneidet die aufgenommenen Frames zu kleinen Theora-Clips für die Lobby.
# Usage: build_clips.sh <framesdir-root>   (Ausgabe von run_all.sh)
root=$1
out="$(dirname "$0")/../../assets/clips/abilities"
mkdir -p "$out"
for d in "$root"/frames_*; do
  name=${d##*/frames_}
  ffmpeg -loglevel error -y -framerate 30 -i "$d/%04d.png" \
    -vf "scale=480:270:flags=lanczos,format=yuv420p" -c:v libtheora -q:v 7 -an "$out/$name.ogv"
  echo "$name $(du -k "$out/$name.ogv" | cut -f1) KB"
done
