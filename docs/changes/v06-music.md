# v0.6 music lane (Dec 5, 2026)

Jerome: "We're probably going to need music as well ... all the tracks be inspired by Chinese influence, because
this first region is based on China ... make it feel like Nintendo Pokemon mixed with Kingdom Hearts music, so
that we have at least some music to listen to while we play."

The game now has a soundtrack: 15 looping tracks and 3 jingles (7.9 MB of OGG Vorbis), a `Music` autoload that
plays them, and a data file that says what plays where. All of it is original: no existing melody is quoted,
sampled or imitated, and the prompts for the generated tracks name no artist, game or song.

## Tracks

| id | name | where it plays | made |
|---|---|---|---|
| `title` | The Spark | title screen and the intro cutscene | generated |
| `home_town` | After School | the real-world home town (scene `home_town` / `hometown` / `real_world`, or `Music.play("home_town")`) | generated |
| `pale_keep` | The Pale Keep | the Pale Keep dream scene | generated |
| `town_suiren` | Suiren, Town of Water Lanterns | Suiren (`suiren`), theme `water` | generated |
| `town_canal` | Canal Boat Song | `town_2`, `town_6`, theme `canal` | composed |
| `town_tea_mist` | Tea in the Mist | `kirimori`, `town_9`, themes `tea` / `mist` / `tea_mist` | generated |
| `town_mountain` | Stone Stair Mist | `town_4`, `town_8`, theme `mountain` | composed |
| `town_market` | Market Day | `town_5`, theme `market` | generated |
| `town_kiln` | Kiln Fire Bounce | `hanyao`, theme `kiln` | composed |
| `town_capital` | Banner Avenue | `town_10`, theme `capital` | composed |
| `road` | The Road Through Hunto | roads (`road_*`, `route_*`, `roads`) and any unknown area | generated |
| `battle_field` | Wild Popple! | field fights (starts on the first hit, ends about 6 s after the last) | generated |
| `dojo_floor` | A Hundred Steps | the dojo entrance and floors | composed |
| `dojo_master` | The Master Bows | the dojo master battle (`tactics_battle`) | generated |
| `hollows` | The Hollow Accord | Hollows / Ren moments: `Music.play_event("hollows")`, battle type `hollows` | generated |
| `jingle_contract` | Light Contract | a Light Contract succeeds (the held note lands as the card shows) | composed |
| `jingle_evolution` | Evolution | the evolution scene (the arrival lands on the reveal, 3.3 s) | composed |
| `jingle_levelup` | Level Up | a level-up card appears | composed |

The town themes for `town_2` to `town_10` are first guesses. Change a town's `theme` in `data/audio/music.json`
when the world lane settles what each town is.

## How the audio was made

- **Generated (10):** ElevenLabs Music v2.5 through the Higgsfield connector, instrumental, 56 to 72 s each.
  11 generations (Suiren was done twice: the first take had a 19 s quiet intro), 99.5 credits in total. Prompts:
  `tools/music/prompts.json`. Each clip was cut to a seamless loop by `tools/music/make_loop.py`.
- **Composed (5 loops + 3 jingles):** written in numbered notation in `tools/music/compose.py` and rendered by a
  small synth (`tools/music/synth.py`). These share the **Hunto motif** (`5 6 1' 2' 6 | 3' . 2' 1' 6`), which
  returns in every composed town, the dojo floors and all three jingles. The generated tracks cannot carry it.
- Levels: every loop is -18 dBFS RMS, peaks under -1 dBFS, no clipped samples. Checks and spectrograms:
  `tools/music/analyze.py`. Details and how to rebuild: `tools/music/README.md`.
- Nobody has listened to these yet: they were checked by measurement (levels, seams, spectrograms), not by ear.

## In the game

- **`scripts/autoload/music.gd`** (autoload `Music`, registered in `project.godot`):
  - `Music.play(track_id, fade)`, `Music.stop(fade)`: crossfade between two players.
  - `Music.play_for_area(id, theme := "", fade)`: area id first, then the area's theme, then the theme passed in,
    then a prefix rule (`road_3` > road), then the default. Unknown ids always get music.
  - `Music.play_for_battle(type)`: `field`, `dojo_floor`, `dojo_master`, `hollows`.
  - `Music.play_event(id)`: a track (until `Music.resume()`) or a jingle. `Music.jingle(id)` ducks the music.
  - `Music.combat_ping()`: field battle music while a fight lasts.
  - `Music.set_volume(v)`, `cycle_volume()`, `set_muted(on)`, `toggle_muted()`.
- **`data/audio/music.json`** maps tracks, jingles, scenes, areas, themes, battles and events.
  **`scripts/core/music_map.gd`** (`MusicMap`) is the pure lookup, used by the autoload and the tests.
- **Scenes need no music code.** The autoload watches scene changes and plays the `scenes` entry for the scene's
  file name: title, intro, Pale Keep, the world (area music), dojo entrance, tactics battle. A scene that calls
  `Music` in its own `_ready` wins over its table entry. The world scene plays the last area asked for; it also
  reads an area id from `Game` if one of `area_id`, `current_area`, `area`, `town_id`, `current_town` exists.
- **Buses** `Music` (with `MusicA` / `MusicB` under it for crossfades) and `Jingle` are added at start if missing.
- **Options:** two rows in the pause menu, "Music: 80%" (100 > 80 > 60 > 40 > 20) and "Mute music: On / Off".
  Saved in `user://options.cfg` under `[audio]`, not in the save file. Default 80%.
- **Web:** nothing plays before the first tap or key; the wanted track is remembered and starts on that input.
  The players use stream playback: with the web default (sample playback) the music was silent in the no-threads
  export. `tests/web/music.js` measures this in a browser.

## For the other lanes

- World: call `Music.play_for_area(area_id)` (or `Music.play_for_area(area_id, theme)` with a `theme` from your
  own data) when the player enters an area. Roads work with any id starting `road_` or `route_`.
- Story: the home town plays by itself if the scene file is `home_town.tscn`, `hometown.tscn` or
  `real_world.tscn`; otherwise call `Music.play("home_town")`. For the Hollows run-in call
  `Music.play_event("hollows")`, then `Music.resume()`.
- Dojo: floors can call `Music.play_for_battle("dojo_floor")` in `_ready`; the master battle is the default for
  `tactics_battle`.

## Shared-file edits (all small and additive)

- `project.godot`: one autoload line (`Music`).
- `scripts/ui/menus.gd`: two rows in the pause menu, in a marked block.
- `scripts/ui/contract_ceremony.gd`, `scripts/ui/evolution_scene.gd`, `scripts/ui/levelup_card.gd`,
  `scripts/actors/wild_popple.gd`: one line each (`Music.play_event(...)` / `Music.combat_ping()`).
- `tests/core/test_core.gd`: `_v06_music_tests()` and its call line.
- `tests/shots/shots.gd`: scenarios `music` (960x540) and `mobile_music` (540x960).

## Tests

- Core: `_v06_music_tests` (34 checks): every track, jingle, theme, area, battle, event and scene in
  `music.json` resolves to a file that exists; the 10 Hunto towns and roads resolve; fallbacks; the volume steps;
  the whole set is under 12 MB.
- Shots: `music` and `mobile_music` walk title, intro, Pale Keep, world, field combat, seven areas, the Hollows
  event, the jingles, the pause menu rows, dojo entrance and battle, and print the track at each step.
- Web: `node tests/web/music.js build/web`: no music and no errors before input; after the first key the title
  track starts and sound reaches the page's audio output.

## Open

- The web music uses stream playback, which mixes on the main thread in the no-threads export. A long frame
  hitch on a slow phone could make it stutter. Not measured on a real phone.
- When the game quits while music plays, Godot prints "resources still in use at exit" for the playing stream
  (seen with `--quit-after`). It is an exit-time notice only.
- `tests/web/smoke.js` fails three flow checks (creation, Resonance, continue). It fails the same way on `test`
  without this lane; no console errors in either run.
- Generated loops are 36 to 62 s. Market Day is the shortest (36 s) and Pale Keep has the weakest loop match
  (0.86); those are the first to redo if a seam is heard.
- Regions 2 and 3 (Japan, America) have no music yet.
