# Popple Pets music tools (v0.6)

Everything in `assets/audio/music/` is built by these scripts. Needs Python 3 with numpy, scipy and matplotlib,
and ffmpeg.

```
python3 tools/music/build.py --ai DIR      # all 18 files: loops the generated clips in DIR, renders the composed ones
python3 tools/music/build.py               # only the composed tracks and jingles (no source clips needed)
python3 tools/music/build.py --only town_kiln jingle_levelup
```

`build.py` writes the OGG files (Vorbis, about 85 kbit/s, 7.9 MB in total), then checks each one and saves
`report.json` plus a spectrogram PNG per track in `--report DIR` (default `build/music_report/`, which is
not committed; the Dec 5 set is in the project files under `farm/audio/v06/`).

## Two ways a track is made

**Generated (10 tracks).** `title, home_town, pale_keep, town_suiren, town_tea_mist, town_market, road,
battle_field, dojo_master, hollows` come from a text-to-music model (ElevenLabs Music v2.5 through the Higgsfield
connector, instrumental only). The prompts are in `prompts.json`: instruments, tempo and mood, never an artist,
game or song. The source MP3s are not in the repo (they are in the project files, `farm/audio/v06/source/`).
`make_loop.py` turns each clip into a loop: it finds a start point and an end point where the music that follows
sounds alike (band-energy similarity over 3 s, aligned to the sample by cross-correlation), cuts there, and blends
what the recording played after the end into the first half second. The title theme has a real beginning and
end, so it is kept whole (`--whole`) and restarts after a fade.

**Composed (5 loops, 3 jingles).** `town_canal, town_mountain, town_kiln, town_capital, dojo_floor` and the three
jingles are written in `compose.py` in numbered notation (jianpu) and rendered by `synth.py`: additive voices for
guzheng, pipa, dizi, xiao, erhu, horn, strings, piano, celesta, bass and light percussion, with a little reverb.
Loops render into a circular buffer, so note tails and reverb wrap around and the seam is exact. These carry the
**Hunto motif** (`5 6 1' 2' 6 | 3' . 2' 1' 6`, "the spark"): it opens the canal town, is the B phrase of the
mountain town and the dojo floors, ends the kiln town, is the capital's main theme, and all three jingles are cut
from it. To change a tune, edit the note strings; every bar is checked against the meter.

## Levels and checks

Every loop is levelled to -18 dBFS RMS with a look-ahead limiter (ceiling -1 dBFS), so tracks crossfade at even
loudness. `analyze.py` reports duration, peak, RMS, clipped samples and the loop seam (the sample step and the
spectral change across the wrap, against the track's own values). `build.py` prints `all ok: True` when nothing
clips and no seam is rougher than the music's own onsets.

## Adding a track

1. Put `<id>.mp3` in the source folder and add it to `GENERATED` in `build.py`, or write a function in
   `compose.py` and add it to `TRACKS`.
2. Run `build.py`, then `godot --headless --path . --import`. For a loop set `loop=true` in the new
   `.ogg.import` (the Music autoload also sets it at run time).
3. Add the id to `data/audio/music.json` (`tracks`, then an area, theme, battle or event that uses it).
   `tests/core/test_core.gd` fails if an id points at a missing file.
