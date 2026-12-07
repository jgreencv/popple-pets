"""Builds the whole v0.6 soundtrack into assets/audio/music/ and checks it.

    python3 tools/music/build.py --ai DIR [--out assets/audio/music] [--report DIR] [--only name ...]

  --ai DIR      the generated source clips (<track>.mp3, see GENERATED below). They are not in the repo: the
                originals are kept in the project files under farm/audio/v06/source/. Without --ai only the
                composed tracks are rebuilt.
  --report DIR  where report.json and the spectrogram PNGs go (default: build/music_report, not committed).
"""
import json
import os
import sys
import tempfile

import compose
from analyze import analyze, spectrogram
from common import SR, encode_ogg, level, read_audio, write_wav
from make_loop import make_loop, make_whole

# Generated clips -> loop options. "whole" keeps a piece with a real beginning and end and restarts it.
GENERATED = {
    "title": {"whole": True},
    "home_town": {},
    "pale_keep": {},
    "town_suiren": {},
    "town_tea_mist": {},
    "town_market": {"t0_max_s": 20.0},
    "road": {},
    "battle_field": {},
    "dojo_master": {},
    "hollows": {},
}
QUALITY = 1.5  # libvorbis -q:a, about 85-90 kbit/s stereo


def main():
    args = sys.argv[1:]

    def opt(name, default=None):
        return args[args.index(name) + 1] if name in args else default

    out = opt("--out", "assets/audio/music")
    ai = opt("--ai")
    rep = opt("--report", "build/music_report")
    only = args[args.index("--only") + 1:] if "--only" in args else None
    os.makedirs(out, exist_ok=True)
    os.makedirs(rep, exist_ok=True)
    report = {}
    with tempfile.TemporaryDirectory() as tmp:
        jobs = []
        if ai:
            for name, o in GENERATED.items():
                jobs.append((name, "generated", o))
        for name in compose.TRACKS:
            jobs.append((name, "composed", {}))
        for name, kind, o in jobs:
            if only and name not in only:
                continue
            loop = True
            extra = {}
            if kind == "generated":
                src = read_audio(os.path.join(ai, name + ".mp3"))
                if o.get("whole"):
                    x, extra = make_whole(src)
                else:
                    x, extra = make_loop(src, **o)
                x = level(x, wrap=True)
            else:
                x, song = compose.build(name)
                loop = song.loop
            wav = os.path.join(tmp, name + ".wav")
            ogg = os.path.join(out, name + ".ogg")
            write_wav(wav, x)
            encode_ogg(wav, ogg, QUALITY)
            info, mono = analyze(ogg, loop)
            info.update({"kind": kind, "loop": loop, "bytes": os.path.getsize(ogg), **extra})
            spectrogram(mono, "%s  (%s, %.1f s)" % (name, kind, len(mono) / SR), os.path.join(rep, name + ".png"), loop)
            report[name] = info
            print("%-18s %s" % (name, json.dumps(info)))
    path = os.path.join(rep, "report.json")
    old = {}
    if only and os.path.exists(path):
        old = json.load(open(path))
    old.update(report)
    json.dump(old, open(path, "w"), indent=1)
    total = sum(os.path.getsize(os.path.join(out, f)) for f in os.listdir(out) if f.endswith(".ogg"))
    print("total %.2f MB in %s, all ok: %s" % (total / 1e6, out, all(v["ok"] for v in old.values())))


if __name__ == "__main__":
    main()
