"""The composed (procedural) part of the Popple Pets v0.6 soundtrack.

    python3 tools/music/compose.py OUTDIR [track ...]      # writes OUTDIR/<track>.wav

All original. The tunes are pentatonic (degrees 1 2 3 5 6) and share one idea, the HUNTO MOTIF:

    5 6 1' 2' 6 | 3' . 2' 1' 6        ("the spark": two steps up, a dip, then a leap of a fifth that falls back)

It opens the canal town, returns as the B phrase of the mountain town and the dojo floors, closes the kiln town,
is the main theme of the capital, and all three jingles are cut from it.
"""
import sys

import numpy as np

from common import CEILING, SR, level, limit, write_wav
from synth import Song

D4, G4, A4, C4, F4 = 62, 67, 69, 60, 65


# ---------- towns ----------

def town_canal():
    """Canal town. A lilting 3/4 boat song in G: guzheng ripples, dizi tune, erhu in the middle section."""
    s = Song(bpm=126, tonic=G4, meter=3, bars=32)
    a = "5_ 6_ 1' 2' | 6 3' - | 2'_ 1'_ 6 5 | 6 - - | 1'_ 2'_ 3' 5' | 3' 2' 1' | 2' - 6_ 1'_ | 2' - - |"
    a2 = "5_ 6_ 1' 2' | 6 3' - | 2'_ 1'_ 6 5 | 3 - 5_ 6_ | 1' - 6_ 5_ | 6 2' 1'_ 6_ | 1' - - | 1' - 0 |"
    b = "1' - 6_ 1'_ | 6 - 5 | 5 - 6_ 5_ | 3 - - | 2 - 3_ 5_ | 6 - 1' | 2' - 1'_ 6_ | 5 - - |"
    b_answer = "0 0 0 | 0 0 0 | 0 0 0 | 0 5'_ 3'_ 2'_ 1'_ | 0 0 0 | 0 0 0 | 0 0 0 | 0 2'_ 3'_ 5'_ 6'_ |"
    s.play("dizi", a + a2, octave=0, gain=0.55, pan=0.15, send=0.35)
    s.play("erhu", b, octave=-1, gain=0.62, pan=-0.2, send=0.35, at_bar=16)
    s.play("dizi", b_answer, octave=0, gain=0.42, pan=0.3, send=0.4, at_bar=16)
    s.play("dizi", a2, octave=0, gain=0.55, pan=0.15, send=0.35, at_bar=24)
    s.play("erhu", a2, octave=-1, gain=0.32, pan=-0.25, send=0.4, at_bar=24)
    prog_a = "1 1 6 6 4 4 5 5"
    prog_a2 = "1 1 6 6 4 5 1 1"
    prog_b = "4 4 1 1 2 2 5 5"
    prog = " ".join([prog_a, prog_a2, prog_b, prog_a2])
    ripple = [(0, 1.5, 0), (0.5, 1, 2), (1, 1, 3), (1.5, 1, 4), (2, 1, 3), (2.5, 0.5, 2)]
    s.chords("guzheng", prog, ripple, octave=-1, gain=0.34, pan=-0.3, send=0.3)
    s.chords("bass", prog, [(0, 2.6, 0)], octave=-2, gain=0.4)
    s.chords("pad", prog, [(0, 3, [0, 1, 2])], octave=-1, gain=0.2, pan=0.1, send=0.5)
    s.chords("piano", prog_b, [(0, 1, 3), (1, 1, [4, 5]), (2, 1, [4, 5])], octave=-1, gain=0.2, pan=0.3, at_bar=16)
    s.drums("w... .... s...", 16, gain=0.3)
    s.drums("t... s... s.t.", 8, gain=0.32, at_bar=16)
    s.drums("w... s... s...", 8, gain=0.3, at_bar=24)
    s.drums("c... .... ....", 1, gain=0.2, at_bar=0)
    s.drums("c... .... ....", 1, gain=0.2, at_bar=24)
    return s


def town_mountain():
    """Mountain town. Slow and wide in E minor pentatonic: a lone erhu over sparse guzheng and a low xiao."""
    s = Song(bpm=72, tonic=G4, meter=4, bars=16)
    a = "6, - 1_ 2_ 3 | 2. 1_ 6, - | 1. 2_ 3 5 | 3 - - 0 |"
    a2 = "6, - 1_ 2_ 3 | 5. 3_ 2 - | 3_ 2_ 1 2. 1_ | 6, - - 0 |"
    b = "5_ 6_ 1'. 2'_ 6 | 3' - 2'_ 1'_ 6 | 2'. 1'_ 6 5 | 6 - - 0 |"  # the Hunto motif, in the minor light
    b2 = "3'. 2'_ 1' 6 | 5. 6_ 1' - | 6_ 5_ 3 5. 3_ | 6, - - - |"
    s.play("erhu", a + a2 + b + b2, gain=0.7, pan=-0.1, send=0.5)
    low = "0 0 0 0 | 0 0 0 0 | 0 0 0 0 | 0 0 5_ 6_ 1' | 0 0 0 0 | 0 0 0 0 | 0 0 0 0 | 0 0 3_ 5_ 6 |"
    hold = "1' - - - | 5 - - - | 6 - - - | 3 - - - | 1' - - - | 2' - - - | 1' - - - | 6 - - - |"
    s.play("xiao", low + hold, octave=0, gain=0.42, pan=0.35, send=0.55)
    prog = "6 6 4 1 6 6 2 6 4 1 2 6 4 5 6 6"
    s.chords("guzheng", prog, [(0, 2, 0), (1.5, 1, 2), (2, 2, 3), (3, 1, 4)], octave=-1, gain=0.42, pan=-0.35,
             send=0.4)
    s.chords("pad", prog, [(0, 4, [0, 2, 3])], octave=-1, gain=0.26, pan=0.1, send=0.6)
    s.chords("bass", prog, [(0, 3.5, 0)], octave=-2, gain=0.42)
    for bar in (0, 4, 8, 12):
        s.drums("D... .... .... ....", 1, gain=0.5, at_bar=bar, send=0.4)
    s.drums("c... .... .... ....", 1, gain=0.16, at_bar=8, send=0.5)
    s.drums(".... .... w... ....", 8, gain=0.2, at_bar=8, send=0.5)
    return s


def town_kiln():
    """Kiln town. Bright working bounce in A: pipa ostinato, woodblock and hand drum, dizi tune, erhu bridge."""
    s = Song(bpm=116, tonic=A4, meter=4, bars=24)
    a = ("3_ 5_ 6 5_ 3_ 5 | 6_ 1'_ 6_ 5_ 3 - | 6_ 1'_ 2' 1'_ 6_ 1' | 6. 5_ 6 - |"
         "3_ 5_ 6 5_ 3_ 5 | 6_ 1'_ 2'_ 3'_ 2' 1' | 6_ 6_ 1' 2'. 3'_ | 2' - - 0 |")
    b = ("6 - 1'_ 6_ 5 | 6. 3_ 5 - | 1' - 2'_ 1'_ 6 | 1'. 6_ 5 - |"
         "2. 3_ 5 6 | 2' - 1'_ 6_ 5 | 5. 6_ 1' 2' | 3' - 2' 0 |")
    a3 = ("3_ 5_ 6 5_ 3_ 5 | 6_ 1'_ 6_ 5_ 3 - | 6_ 1'_ 2' 1'_ 6_ 1' | 6. 5_ 6 - |"
          "5_ 6_ 1'. 2'_ 6 | 3' - 2'_ 1'_ 6 | 5_ 6_ 1' 2' 3' | 1' - - 0 |")  # ends on the Hunto motif
    s.play("dizi", a, octave=0, gain=0.6, pan=0.15, send=0.3)
    s.play("erhu", b, octave=0, gain=0.6, pan=-0.2, send=0.35, at_bar=8)
    s.play("dizi", a3, octave=0, gain=0.6, pan=0.15, send=0.3, at_bar=16)
    s.play("guzheng", a3, octave=-1, gain=0.3, pan=-0.3, send=0.3, at_bar=16)
    prog = "1 1 4 4 1 6 2 5  6 6 4 4 2 2 5 5  1 1 4 4 1 6 5 1"
    ost = [(i * 0.5, 0.45, t) for i, t in enumerate((0, 2, 3, 2, 0, 2, 3, 2))]
    s.chords("pipa", prog, ost, octave=-1, gain=0.44, pan=0.3, send=0.2)
    s.chords("bass", prog, [(0, 1, 0), (1.5, 0.5, 2), (2, 1, 0), (3, 0.5, 3), (3.5, 0.5, 2)], octave=-2, gain=0.32)
    s.chords("pad", prog, [(0, 4, [0, 1, 2])], octave=-1, gain=0.16, pan=-0.1, send=0.5)
    s.drums("k.s. w.s. k.k. w.sw", 8, gain=0.3)
    s.drums("k.s. t.s. k.s. t.tt", 8, gain=0.3, at_bar=8)
    s.drums("k.s. w.s. k.k. w.sw", 8, gain=0.3, at_bar=16)
    for bar in (0, 8, 16):
        s.drums("D... .... .... ....", 1, gain=0.24, at_bar=bar, send=0.3)
    return s


def town_capital():
    """The capital. Stately C major: the Hunto motif as the full theme, horn and erhu over strings."""
    s = Song(bpm=96, tonic=C4, meter=4, bars=24)
    a = ("5_ 6_ 1'. 2'_ 6 | 3' - 2'_ 1'_ 6 | 1'. 2'_ 3' 5' | 3' - - 2'_ 1'_ |"
         "6. 1'_ 2' 1' | 5. 6_ 1' - | 2'. 3'_ 2' 1' | 2' - - 0 |")
    b = ("6_ 1'_ 6_ 5_ 6 1' | 2'_ 3'_ 2'_ 1'_ 2' 5 | 3_ 5_ 6_ 1'_ 6 5 | 6 - - 0 |"
         "1'_ 2'_ 1'_ 6_ 1' 2' | 3'_ 5'_ 3'_ 2'_ 3' 2' | 1' - 6_ 5_ 6_ 1'_ | 1' - - 0 |")
    a3 = ("5_ 6_ 1'. 2'_ 6 | 3' - 2'_ 1'_ 6 | 1'. 2'_ 3' 5' | 3' - - 2'_ 1'_ |"
          "6. 1'_ 2' 3' | 5'. 3'_ 2' - | 1' - - - | 1' - 0 0 |")
    descant = "3' - - - | 2' - - - | 1' - - - | 5 - - - | 6 - - - | 2' - - - | 3' - - - | 3' - 0 0 |"
    s.play("horn", a, octave=0, gain=0.6, pan=-0.15, send=0.4)
    s.play("erhu", a, octave=0, gain=0.34, pan=0.2, send=0.4)
    s.play("dizi", b, octave=1, gain=0.5, pan=0.2, send=0.35, at_bar=8)
    s.play("horn", a3, octave=0, gain=0.6, pan=-0.15, send=0.4, at_bar=16)
    s.play("erhu", a3, octave=0, gain=0.4, pan=0.2, send=0.4, at_bar=16)
    s.play("dizi", descant, octave=1, gain=0.26, pan=0.3, send=0.45, at_bar=16)
    prog = "1 5 6 3 4 1 2 5  4 5 3 6 4 5 1 1  1 5 6 3 4 5 1 1"
    s.chords("pad", prog, [(0, 4, [0, 1, 2, 3])], octave=-1, gain=0.22, send=0.5)
    s.chords("pipa", prog, [(0, 0.5, 0), (1, 0.5, 2), (2, 0.5, 1), (3, 0.5, 2)], octave=-1, gain=0.42, pan=0.35)
    s.chords("guzheng", "4 5 3 6 4 5 1 1", [(i * 0.5, 1, t) for i, t in enumerate((0, 2, 3, 4, 5, 4, 3, 2))],
             octave=-1, gain=0.26, pan=-0.35, at_bar=8)
    s.chords("bass", prog, [(0, 1.8, 0), (2, 1.8, 2)], octave=-2, gain=0.36)
    s.drums("D... .... k... w.w.", 8, gain=0.2, send=0.3)
    s.drums("k... w... k.k. w...", 8, gain=0.16, at_bar=8)
    s.drums("D... ..t. k... w.tt", 8, gain=0.22, at_bar=16, send=0.3)
    for bar in (0, 16):
        s.drums("c... .... .... ....", 1, gain=0.24, at_bar=bar)
    return s


# ---------- dojo ----------

def dojo_floor():
    """Dojo floors. Driving D minor pentatonic: drum pattern, pipa pedal, a determined erhu line."""
    s = Song(bpm=132, tonic=F4, meter=4, bars=24)
    a = ("6 - 3'_ 2'_ 1' | 2'. 1'_ 6 - | 1'_ 6_ 1'_ 2'_ 3' 5' | 3'. 2'_ 3' - |"
         "6' - 5'_ 3'_ 2' | 3'. 2'_ 1' 6 | 1'_ 2'_ 3'_ 1'_ 2' 1' | 3' - - 0 |")
    b = ("5_ 6_ 1'. 2'_ 6 | 3' - 2'_ 1'_ 6 | 5_ 6_ 1' 6 3 | 6 - - 0 |"  # the Hunto motif, as a challenge
         "1'_ 1'_ 6 1'_ 1'_ 6 | 2'_ 2'_ 1' 2'_ 3'_ 5' | 3' - 2' 1' | 3' - - 0 |")
    a3 = ("6 - 3'_ 2'_ 1' | 2'. 1'_ 6 - | 1'_ 6_ 1'_ 2'_ 3' 5' | 3'. 2'_ 3' - |"
          "6' - 5'_ 3'_ 2' | 1'. 2'_ 3' 5' | 3'_ 2'_ 1'_ 2'_ 3' 2' | 6 - - 0 |")
    s.play("erhu", a, octave=-1, gain=0.66, pan=-0.15, send=0.3)
    s.play("dizi", b, octave=0, gain=0.55, pan=0.2, send=0.3, at_bar=8, legato=0.8)
    s.play("erhu", a3, octave=-1, gain=0.66, pan=-0.15, send=0.3, at_bar=16)
    s.play("dizi", a3, octave=0, gain=0.26, pan=0.25, send=0.35, at_bar=16)
    prog = "6 6 4 5 6 6 4 3  4 5 6 6 4 5 3 3  6 6 4 5 6 4 5 6"
    ost = [(i * 0.5, 0.4, t) for i, t in enumerate((0, 0, 2, 0, 3, 0, 2, 0))]
    s.chords("pipa", prog, ost, octave=-1, gain=0.46, pan=0.3, send=0.15)
    s.chords("bass", prog, [(0, 1, 0), (1.5, 0.5, 0), (2, 1, 0), (3, 0.5, 2), (3.5, 0.5, 0)], octave=-2, gain=0.34)
    s.chords("pad", prog, [(0, 4, [0, 2, 3])], octave=-1, gain=0.2, send=0.4)
    s.drums("D.s. k.s. D.k. w.sk", 8, gain=0.24, send=0.2)
    s.drums("k.s. t.s. k.k. t.tt", 8, gain=0.22, at_bar=8)
    s.drums("D.s. k.s. D.k. w.sk", 7, gain=0.24, at_bar=16, send=0.2)
    s.drums("D.t. D.t. D.tt DDtt", 1, gain=0.24, at_bar=23, send=0.2)
    return s


# ---------- jingles (not loops) ----------

def jingle_contract():
    """Light Contract success: the motif's rise, landing on a held high 5 over IV > I."""
    s = Song(bpm=120, tonic=D4, meter=4, bars=2, loop=False, tail=2.6)
    tune = "5_ 6_ 1'_ 2'_ 6_ 3'_ 5' | ~ - - 0 |"
    s.play("celesta", tune, octave=1, gain=0.5, pan=0.1, send=0.5)
    s.play("dizi", tune, octave=0, gain=0.4, pan=-0.1, send=0.45)
    s.play("pad", "4+6+1' - - - | 1+3+5+1' - - - |", octave=-1, gain=0.32, send=0.5)
    s.play("guzheng", "0 0 0 0 | 1_ 3_ 5_ 1'_ 3' - |", octave=0, gain=0.4, pan=-0.3, send=0.4)
    s.play("bass", "4 - - - | 1 - - - |", octave=-2, gain=0.4)
    s.drums(".... .... .... ....", 1, gain=0.0)
    s.drums("c... .... .... ....", 1, gain=0.3, at_bar=1, send=0.4)
    return s


def jingle_evolution():
    """Evolution: a pentatonic climb over I > vi > IV > V, a bright arrival, the motif answering underneath."""
    s = Song(bpm=145, tonic=D4, meter=4, bars=4, loop=False, tail=3.0)  # bar 3 lands at 3.3 s: the reveal (Ceremony.EVO)
    climb = "5,_ 6,_ 1_ 2_ 3_ 5_ 6_ 1'_ | 6_ 1'_ 2'_ 1'_ 2'_ 3'_ 5'_ 6'_ | 1'' - - - | ~ - 0 0 |"
    s.play("celesta", climb, octave=0, gain=0.42, pan=0.15, send=0.5)
    s.play("dizi", climb, octave=0, gain=0.42, pan=-0.1, send=0.4)
    s.play("pad", "1+3+5 - 6,+1+3 - | 4+6+1' - 5+2'+5' - | 1+5+1'+3' - - - | ~ - - 0 |", octave=-1, gain=0.34,
           send=0.5)
    s.play("horn", "0 0 0 0 | 0 0 0 0 | 5+1' - - - | ~ - 0 0 |", octave=0, gain=0.4, pan=-0.2, send=0.5)
    s.play("guzheng", "0 0 0 0 | 0 0 0 0 | 0 5_ 6_ 1'_ 2'_ 6 | 3' - 0 0 |", octave=0, gain=0.5, pan=-0.3, send=0.4)
    s.play("bass", "1 - 6, - | 4, - 5, - | 1 - - - | ~ - 0 0 |", octave=-1, gain=0.42)
    s.drums("t.t. t.t. t.tt tttt", 1, gain=0.12, at_bar=0)
    s.drums("t.tt t.tt tttt tttt", 1, gain=0.18, at_bar=1)
    s.drums("D... .... .... ....", 1, gain=0.34, at_bar=2, send=0.4)
    s.drums("c... .... .... ....", 1, gain=0.3, at_bar=2, send=0.4)
    return s


def jingle_levelup():
    """Level up: a five-note flourish from the motif's first steps."""
    s = Song(bpm=150, tonic=D4, meter=4, bars=1, loop=False, tail=1.6)
    tune = "5_ 1'_ 2'_ 3'_ 5' - |"
    s.play("celesta", tune, octave=1, gain=0.5, pan=0.1, send=0.4)
    s.play("pipa", tune, octave=0, gain=0.4, pan=-0.2, send=0.3)
    s.play("pad", "1+5+1' - - - |", octave=-1, gain=0.3, send=0.4)
    s.drums("w... .... c... ....", 1, gain=0.2)
    return s


TRACKS = {
    "town_canal": town_canal, "town_mountain": town_mountain, "town_kiln": town_kiln, "town_capital": town_capital,
    "dojo_floor": dojo_floor, "jingle_contract": jingle_contract, "jingle_evolution": jingle_evolution,
    "jingle_levelup": jingle_levelup,
}


def build(name):
    song = TRACKS[name]()
    x = song.render()
    if song.loop:
        x = level(x, wrap=True)
    else:
        x = limit(x * (CEILING * 0.9 / np.max(np.abs(x))))
        fade = int(0.4 * SR)
        x[-fade:] *= np.linspace(1.0, 0.0, fade)[:, None] ** 2
    return x, song


if __name__ == "__main__":
    out = sys.argv[1]
    for name in sys.argv[2:] or TRACKS:
        x, song = build(name)
        write_wav("%s/%s.wav" % (out, name), x)
        print("%-18s %6.2f s  stems (dB rel. loudest): %s" % (name, len(x) / SR, song.stem_report()))
