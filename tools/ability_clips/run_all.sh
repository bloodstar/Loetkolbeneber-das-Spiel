#!/bin/bash
# Nimmt alle Fähigkeiten-Clips auf (parallel). Usage: run_all.sh <outdir> [hero ...]
out=$1; shift
heroes=${@:-ignis volt spore nova klinge bastion phantom druid vampire vampire_melee zeitschlaeger flocke}
jobs=""
for h in $heroes; do for k in ability dash ult; do jobs="$jobs $h:$k"; done; done
echo $jobs | tr ' ' '\n' | xargs -P 3 -I{} bash -c 'j={}; "$0" ${j%%:*} ${j##*:} "$1"' "$(dirname "$0")/run_one.sh" "$out"
