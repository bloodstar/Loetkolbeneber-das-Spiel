#!/bin/bash
# Usage: run_one.sh <hero> <kind> <outdir>
set -e
hero=$1; kind=$2; out=$3
tmp=$(mktemp -d)
cd "$(dirname "$0")/../.."
timeout 300 xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver vulkan --path . \
  --write-movie "$tmp/f.png" --fixed-fps 30 --resolution 1280x720 \
  res://tools/ability_clips/recorder.tscn -- hero=$hero kind=$kind > "$tmp/log.txt" 2>&1 || true
range=$(grep CLIP_RANGE "$tmp/log.txt" | tail -1)
if [ -z "$range" ]; then echo "FAIL $hero $kind"; tail -20 "$tmp/log.txt"; exit 1; fi
start=$(echo $range | cut -d' ' -f2); end=$(echo $range | cut -d' ' -f3)
mkdir -p "$out/frames_${hero}_${kind}"
for ((i=start; i<end; i++)); do mv "$tmp/$(printf 'f%08d.png' $i)" "$out/frames_${hero}_${kind}/$(printf '%04d.png' $((i-start)))"; done
grep -E "SCRIPT ERROR|ERROR: " "$tmp/log.txt" | grep -v "resources still in use" | head -5 > "$out/err_${hero}_${kind}.txt" || true
rm -rf "$tmp"
echo "OK $hero $kind $((end-start))"
