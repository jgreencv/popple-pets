# Capture rig: film the real game

Clips for the World Bible and marketing come from Godot, not from an image generator, so they show what the game
really looks like.

    GODOT=/path/to/godot tools/capture/film.sh OUT_DIR [classes] [heroes] [reels]

- `anim_capture.gd` boots the real game (real World scene, real Hero, real sprite sheets, real skills), parks a
  fixed camera, hides the HUD, presses the real input actions from a scripted shot list and saves every 2nd frame
  (15 fps of true game time).
- `mkgif.py` turns each reel's frames into a captioned 640x360 GIF (under 4 MB), an MP4 (`--mp4`) and a contact
  strip (`--strip`). The caption names the input being pressed; it is added by the tool and is not game UI.
- Output names: `class-<class>-<move|combo|dodge|skills>-<boy|girl>.gif/.mp4`.

## Adding shots
A reel is a short function in `anim_capture.gd` that calls `_rec_start(name, info)`, drives the game with the
input helpers (`tapk`, `hold`, `hold2`, `wait`), and calls `_rec_stop()`. To film something else (a Popple, a town, a
dojo fight) add a reel that goes to that scene, places the camera with `_cam`, and records the same way; the GIF
and MP4 step does not change. Set-up (place, time of day, level, pinned training targets) is at the top of the file.

## Limits today
- Hunfolk only; race clips wait for the rebuilt race sheets.
- One place (Suiren docks grass at dusk). The place and time of day are constants, not yet arguments.
