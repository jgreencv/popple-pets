#!/usr/bin/env bash
# One command: film the real game in Godot and write GIF + MP4 clips.
#   tools/capture/film.sh OUT_DIR [classes] [heroes] [reels]
#   classes: all | sword,spear,bow,light,tamer    heroes: all | boy,girl    reels: all | move,combo,dodge,skills
# Example (Hunfolk Sword Master, boy, every reel):  tools/capture/film.sh /tmp/clips sword boy all
# Needs: a Godot 4.7 binary (GODOT=/path/to/godot, default "godot"), xvfb-run, ffmpeg, python3 + Pillow.
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="${1:?usage: tools/capture/film.sh OUT_DIR [classes] [heroes] [reels]}"
GODOT="${GODOT:-godot}"
FRAMES="$(mktemp -d)"
trap 'rm -rf "$FRAMES"' EXIT
xvfb-run -a "$GODOT" --path . --resolution 960x540 --fixed-fps 30 --audio-driver Dummy \
  --script res://tools/capture/anim_capture.gd -- "$FRAMES" "${2:-all}" "${3:-all}" "${4:-all}" 2>&1 | grep -v "^ALSA" || true
python3 tools/capture/mkgif.py "$FRAMES" "$OUT" --mp4 --strip
