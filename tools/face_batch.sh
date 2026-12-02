#!/bin/bash
# Makes game faces from face photographs, start to finish (tools/blender/face_project.py,
# tools/face_photo_composite.py, tools/face_pack.py): the photographs listed in a JSON file (an
# array of paths), the group they are for, the base skin they are set into.
#
#   tools/face_batch.sh <photos.json> <group> <base skin.png> [work folder]
set -e
cd "$(dirname "$0")/.."
LIST="$1"; GROUP="$2"; BASE="$3"; WORK="${4:-build/face/batch_$GROUP}"
mkdir -p "$WORK"
PHOTOS=$(python3 -c "import json,sys; print(' '.join(json.load(open(sys.argv[1]))))" "$LIST")
REF=build/face/player_ref.glb
[ -f "$REF" ] || cp game/assets/characters/player_base.glb "$REF"
# (In chunks: one Blender run per eight photographs keeps a failure from losing the rest.)
set -- $PHOTOS
[ -n "$FINISH_ONLY" ] && set --
while [ $# -gt 0 ]; do
  CHUNK=""
  for i in 1 2 3 4 5 6 7 8; do [ $# -gt 0 ] && { CHUNK="$CHUNK $PWD/$1"; shift; }; done
  .tools/blender-5.3.0/blender -b --python tools/blender/face_project.py -- "$PWD/$REF" "$PWD/$WORK" $CHUNK 2>&1 | grep -E "face_project: [A-Za-z]|Error|Traceback" || true
done
# How light the group's photographs are against the base, on the middle one.
RATIOS=""
for weight in "$WORK"/*_weight.png; do
  name=$(basename "$weight" _weight.png)
  r=$(.tools/posevenv/bin/python -I tools/face_photo_composite.py "$BASE" "$WORK/${name}_photo.png" "$weight" x x --measure 2>/dev/null | sed -n 's/.*ratio //p')
  RATIOS="$RATIOS $r"
done
CENTRE=$(python3 -c "import statistics,sys; v=[float(x) for x in sys.argv[1:]]; print(statistics.median(v) if v else 1.0)" $RATIOS)
echo "face_batch: centre $CENTRE"
for weight in "$WORK"/*_weight.png; do
  name=$(basename "$weight" _weight.png)
  [ -f "$WORK/${name}_photo.png" ] || continue
  .tools/posevenv/bin/python -I tools/face_photo_composite.py "$BASE" "$WORK/${name}_photo.png" "$weight" "$WORK/${name}_skin.png" "$WORK/${name}.json" --centre "$CENTRE" || continue
  short=$(echo "$name" | sed 's/SFHQ_//;s/_0*/_/')
  id="${GROUP:0:2}_${short}"
  .tools/posevenv/bin/python -I tools/face_pack.py face "$WORK/${name}_skin.png" "$id" "$GROUP" "$WORK/${name}.json" sfhq
done
echo face_batch: done
