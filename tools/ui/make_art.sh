#!/usr/bin/env bash
# Makes the pictures on the menus' mode cards from the game's own captures (docs/04 section 5):
# run the capture tools first (they write under build/), then this crops them to cards.
# (Shot again 2026-12-02 from the current figures, in new framings: the pitcher from low in
# front at the release, the batter at contact from the pitcher's side, the follow-through from
# behind over the catcher.)
#   ./dev tool-win closeup_shot build/art2/behind.png --behind
#   ./dev tool-win closeup_shot build/look2/catcher2.png --subject catcher
#   ./dev tool-win stadium_shots build/crowd2/park --park grand_park
#   ./dev tool-win motion_shots build/art2/plow --who pitch --eye -2.6,0.5,-3.0 --centre 0,1.4,-1.0 --fov 32 --events max_layback,release
#   ./dev tool-win motion_shots build/art2/sfront --who swing --eye -3.2,1.1,-1.6 --centre 0,1.1,-0.3 --fov 30 --events contact,finish,launch
#   tools/ui/make_art.sh
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FFMPEG="$ROOT/.tools/ffmpeg/node_modules/ffmpeg-static/ffmpeg"
OUT="$ROOT/game/ui/art"
mkdir -p "$OUT"
card() { # name, source, crop filter
  if [ -f "$ROOT/$2" ]; then
    "$FFMPEG" -loglevel error -y -i "$ROOT/$2" -vf "$3,scale=960:540:force_original_aspect_ratio=increase,crop=960:540,eq=contrast=1.08:saturation=1.12" -q:v 3 "$OUT/$1.jpg"
    echo "make_art: $1.jpg"
  else
    echo "make_art: missing $2" >&2
  fi
}
card exhibition build/art2/behind.png "crop=iw:ih:0:0"
card league build/crowd2/park_grand_park_day_high.png "crop=iw:ih*0.8:0:ih*0.1"
card career build/art2/plow_side_01.png "crop=iw*0.75:ih*0.75:iw*0.04:ih*0.1"
card practice build/art2/sfront_side_00.png "crop=iw*0.82:ih*0.82:iw*0.14:ih*0.12"
card shop build/look2/catcher2.png "crop=1000:562:180:60"
card park build/crowd2/park_grand_park_day_outfield.png "crop=iw:ih*0.8:0:ih*0.1"
