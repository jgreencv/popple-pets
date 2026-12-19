# Capture rig: film the real game

Clips for the World Bible and marketing come from Godot, not from an image generator, so they show what the game
really looks like.

    GODOT=/path/to/godot tools/capture/film.sh OUT_DIR [classes] [heroes] [reels] [races]

- `anim_capture.gd` boots the real game (real World scene, real Hero, real sprite sheets, real skills), parks a
  fixed camera, hides the HUD, presses the real input actions from a scripted shot list and saves every 2nd frame
  (15 fps of true game time).
- `mkgif.py` turns each reel's frames into a captioned 640x360 GIF (under 4 MB), an MP4 (`--mp4`) and a contact
  strip (`--strip`). The caption names the input being pressed; it is added by the tool and is not game UI.
- Output names: `class-<class>-<move|combo|dodge|skills>-<boy|girl>.gif/.mp4`.
- Races (v0.6.3): the 5th argument films the race art instead of Hunfolk: `hunfolk` (default, the class reels),
  `all` (Sagiri, Rillkin, Iwabe, Yomayu) or a comma list. Only the classes the race may take are filmed (Sagiri
  sword / spear / bow, Rillkin tamer, Iwabe and Yomayu light); reels `move`, `combo`, `ability` (`all` = the three).
  `ability` casts the race's active (Still Watch, Slipstream, Stone Root, Rekindle; equipped on F) twice next to a
  training target, then the class's Q skill. Names: `race-<race>-<class>-<move|combo|ability>-<boy|girl>.gif/.mp4`.
  Every race, class and hero (36 reels): `film.sh OUT all all all all`.

## Environments (v0.7): every race walks through a place
    CAPTURE_PLACE=suiren   tools/capture/film.sh OUT all boy walk all
    CAPTURE_PLACE=road_1_2 tools/capture/film.sh OUT all boy walk all
    CAPTURE_PLACE=dojo_tide tools/capture/film.sh OUT all boy walk all
- Reel `walk`: one class per race (Hunfolk and Sagiri Sword Master, Rillkin Beast Tamer, Iwabe and Yomayu Light
  Bearer). The hero walks the place's path with real move / Shift-run inputs, the game's own camera follows, then a
  4-hit attack burst. Names: `env-<place>-<race>-walk.gif/.mp4`, plus `env-<place>-all-races.mp4` (back to back).
- Places are `PLACES` at the top of `anim_capture.gd`: `suiren` (south dock east, the pier north, the house row
  west), `road_1_2` (Reedmarsh Causeway: the causeway and its bridge), `dojo_tide` (the dojo hall's own scripted
  walk-in, then 4 s of floor 1 = `env-dojo_tide-<race>-floor1`), `suiren_docks` (the old grass spot, the default).
  A new place is one line: an area id and waypoints in world px (`[x, y, 1]` = run that leg).
- `CAPTURE_PATH="x,y;x,y,run;..."` overrides the path, `CAPTURE_CAM=pan` pans a capture camera start -> end instead
  of following, `CAPTURE_ZOOM` sets the game camera's zoom, `CAPTURE_MOOD` any mood in data/lighting.json
  (now also `early_dusk` and `blue_hour` from WORLD-lighting-bible section 10).
- Reel `survey` saves one frame per camera tile over the whole map (`CAPTURE_ZOOM=0.5`), for picking paths.
- Env frames are the full 960x540 game frame scaled to 640x360 (nearest: 1.5 px per art pixel becomes 1 px), not a
  centre crop. The camera moves, so env GIFs drop to 7.5 or 5 fps to stay under 4 MB; the MP4s keep all 15 fps.

## Adding shots
A reel is a short function in `anim_capture.gd` that calls `_rec_start(name, info)`, drives the game with the
input helpers (`tapk`, `hold`, `hold2`, `wait`), and calls `_rec_stop()`. To film something else (a Popple, a town, a
dojo fight) add a reel that goes to that scene, places the camera with `_cam`, and records the same way; the GIF
and MP4 step does not change. Set-up (place, time of day, level, pinned training targets) is at the top of the file.

## Limits today
- Race reels default to move, combo and ability; `dodge` and `skills` can still be named in the reels argument.
- Class and race reels still film the Suiren docks grass; places and moods are arguments for the env reels.

## Look options
`CAPTURE_MOOD=day CAPTURE_ZOOM=1.6 tools/capture/film.sh ...` films in another lighting mood (ids in
data/lighting.json: dawn, day, dusk, night) and with a closer camera. Default is the game's own dusk and zoom.
