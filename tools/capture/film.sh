#!/usr/bin/env bash
# One command: film the real game in Godot and write GIF + MP4 clips.
#   tools/capture/film.sh OUT_DIR [classes] [heroes] [reels] [races]
#   classes: all | sword,spear,bow,light,tamer    heroes: all | boy,girl    reels: all | move,combo,dodge,skills
#   races (v0.6.3): hunfolk (default: the class reels above) | all | sagiri,rillkin,iwabe,yomayu
#          -> race-<race>-<class>-<move|combo|ability>-<hero>, only the classes the race may take; reels all = move,combo,ability
# Example (Hunfolk Sword Master, boy, every reel):  tools/capture/film.sh /tmp/clips sword boy all
# Example (every race, every allowed class, both heroes): tools/capture/film.sh /tmp/races all all all all
# v0.7 environments (every race walks through a place; places in anim_capture.gd PLACES):
#   CAPTURE_PLACE=suiren tools/capture/film.sh OUT all boy walk all     -> env-suiren-<race>-walk + env-suiren-all-races.mp4
#   CAPTURE_PLACE=road_1_2 CAPTURE_MOOD=early_dusk ...   CAPTURE_PLACE=dojo_tide ...   reel survey = map tiles
# Needs: a Godot 4.7 binary (GODOT=/path/to/godot, default "godot"), xvfb-run, ffmpeg, python3 + Pillow.
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="${1:?usage: tools/capture/film.sh OUT_DIR [classes] [heroes] [reels] [races]}"
GODOT="${GODOT:-godot}"
FRAMES="$(mktemp -d)"
trap 'rm -rf "$FRAMES"' EXIT
xvfb-run -a "$GODOT" --path . --resolution 960x540 --fixed-fps 30 --audio-driver Dummy \
  --script res://tools/capture/anim_capture.gd -- "$FRAMES" "${2:-all}" "${3:-all}" "${4:-all}" "${5:-hunfolk}" 2>&1 | grep -v "^ALSA" || true
python3 tools/capture/mkgif.py "$FRAMES" "$OUT" --mp4 --strip
# v0.7 env reels: one MP4 per place with every race back to back (Hunfolk, Sagiri, Rillkin, Iwabe, Yomayu)
PLACE="${CAPTURE_PLACE:-}"
if [ -n "$PLACE" ] && ls "$OUT"/env-"$PLACE"-*-walk*.mp4 >/dev/null 2>&1; then
  LIST="$FRAMES/concat.txt"; : > "$LIST"
  for r in hunfolk sagiri rillkin iwabe yomayu; do
    for f in "$OUT"/env-"$PLACE"-"$r"-walk*.mp4; do [ -f "$f" ] && echo "file '$(realpath "$f")'" >> "$LIST"; done
  done
  if [ "$(wc -l < "$LIST")" -gt 1 ]; then
    ffmpeg -v error -y -f concat -safe 0 -i "$LIST" -c copy "$OUT/env-$PLACE-all-races.mp4"
    echo "env-$PLACE-all-races.mp4  $(wc -l < "$LIST") clips"
  fi
fi
