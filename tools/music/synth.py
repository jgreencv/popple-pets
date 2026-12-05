"""A small procedural composer for Popple Pets: numbered notation in, a seamless stereo loop out.

Notation (jianpu, the numbered notation used for Chinese music): 1-7 are scale degrees of the song's major key
(the pentatonic tunes use 1 2 3 5 6), 0 is a rest, ' raises an octave and , lowers one, # / b alter a degree.
A plain token lasts one beat; each - adds a beat (attached or on its own), _ halves, = quarters, . adds half
again. ~ ties (extends the previous note). + stacks notes ("1+3+5-"). | ends a bar, and every bar is checked against the meter.

Voices are additive models tuned by analysis rather than samples: guzheng and pipa plucks, a dizi flute with a
breathy edge, a bowed erhu with a scooped attack and late vibrato, a string pad, a soft horn, felt piano, celesta,
bass and light percussion. Loops are rendered into a circular buffer (note tails and the reverb wrap around the
end), so the last sample flows into the first with no seam.
"""
import re

import numpy as np
from scipy.signal import butter, fftconvolve, lfilter

from common import SR

MAJOR = [0, 2, 4, 5, 7, 9, 11]
TOKEN = re.compile(r"^((?:[#b]?[0-7][',]*)(?:\+[#b]?[0-7][',]*)*|~)([-_=.]*)$")
NOTE = re.compile(r"([#b]?)([0-7])([',]*)")
TAU = 2.0 * np.pi


# ---------- notation ----------

def degree_semis(tok):
    acc, d, marks = NOTE.fullmatch(tok).groups()
    if d == "0":
        return None
    return MAJOR[int(d) - 1] + 12 * (marks.count("'") - marks.count(",")) + {"#": 1, "b": -1, "": 0}[acc]


def parse(seq, meter):
    """-> [(beat, beats, [semitones from the tonic])]. Raises on a bar that does not add up."""
    out = []
    beat = 0.0
    for bi, bar in enumerate(seq.split("|")):
        toks = bar.split()
        if not toks:
            continue
        start = beat
        for tk in toks:
            if set(tk) == {"-"}:  # a dash on its own holds the previous note one more beat
                b0, d0, s0 = out[-1]
                out[-1] = (b0, d0 + len(tk), s0)
                beat += len(tk)
                continue
            m = TOKEN.match(tk)
            if not m:
                raise ValueError("bad token %r in bar %d" % (tk, bi + 1))
            d = 1.0
            for ch in m.group(2):
                d = d + 1.0 if ch == "-" else d * {"_": 0.5, "=": 0.25, ".": 1.5}[ch]
            if m.group(1) == "~":
                b0, d0, s0 = out[-1]
                out[-1] = (b0, d0 + d, s0)
            else:
                semis = [degree_semis(p) for p in m.group(1).split("+")]
                if semis[0] is not None:
                    out.append((beat, d, semis))
            beat += d
        if abs(beat - start - meter) > 1e-6:
            raise ValueError("bar %d has %.2f beats, wants %d: %r" % (bi + 1, beat - start, meter, bar.strip()))
    return out


def chord_tones(tok):
    """'6' -> the diatonic triad on 6; '1o' open fifth; '5s' sus2. Returns ascending semitones, root first."""
    d = int(tok[0]) - 1
    kind = tok[1:]
    steps = {"": [0, 2, 4], "o": [0, 4, 7], "s": [0, 1, 4]}[kind]
    out = []
    for s in steps:
        i = d + s
        out.append(MAJOR[i % 7] + 12 * (i // 7))
    return out


def tone(chord, i):
    return chord[i % len(chord)] + 12 * (i // len(chord))


# ---------- voices: f (Hz), dur (s), vel -> mono float array ----------

def _t(n):
    return np.arange(n) / SR


def _phase(f, n, bend=None):
    if bend is None:
        return TAU * f * _t(n)
    return TAU * f * np.cumsum(bend) / SR


def _edges(n, attack, release):
    e = np.ones(n)
    a = max(2, int(attack * SR))
    r = max(2, int(release * SR))
    e[:a] = np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    e[-r:] *= np.cos(np.linspace(0, np.pi / 2, r)) ** 2
    return e


def _noise(n, seed, lo=None, hi=None):
    x = np.random.default_rng(seed).standard_normal(n)
    if lo and hi:
        b, a = butter(2, [lo / (SR / 2), min(hi, SR * 0.45) / (SR / 2)], "band")
    elif lo:
        b, a = butter(2, lo / (SR / 2), "high")
    elif hi:
        b, a = butter(2, hi / (SR / 2), "low")
    else:
        return x
    return lfilter(b, a, x)


def _plucked(f, dur, ring, hmax, weight, decay, inharm=0.0003, bend=0.0, click=0.05, damp=4.0):
    n = int((dur + ring) * SR)
    t = _t(n)
    ph = _phase(f, n, 1.0 + bend * np.exp(-t * 28.0) if bend else None)
    y = np.zeros(n)
    for h in range(1, hmax + 1):
        if f * h > 9500:
            break
        y += weight(h) * np.sin(ph * h * (1.0 + inharm * h * h)) * np.exp(-t * decay(h))
    y *= 1.0 - np.exp(-t * 1400.0)
    k = int(0.012 * SR)
    y[:k] += click * _noise(k, int(f) + 3, lo=1800) * np.linspace(1, 0, k) ** 2
    y *= np.where(t > dur, np.exp(-(t - dur) * damp), 1.0)  # the string is damped after the note's length
    return y * _edges(n, 0.0005, 0.05)


def guzheng(f, dur, vel=1.0):
    w = lambda h: np.abs(np.sin(np.pi * h * 0.21)) / h ** 0.9
    return _plucked(f, dur, 1.6, 14, w, lambda h: 1.3 + 0.5 * h, bend=0.010, click=0.06, damp=2.5)


def pipa(f, dur, vel=1.0):
    w = lambda h: np.abs(np.sin(np.pi * h * 0.13)) / h ** 0.6
    return 0.8 * _plucked(f, dur, 0.5, 16, w, lambda h: 3.6 + 0.9 * h, click=0.12, damp=9.0)


def piano(f, dur, vel=1.0):
    w = lambda h: 1.0 / h ** 1.5
    return _plucked(f, dur, 0.5, 10, w, lambda h: 0.9 + 0.3 * h, inharm=0.0005, click=0.015, damp=7.0)


def celesta(f, dur, vel=1.0):
    n = int((dur + 1.4) * SR)
    t = _t(n)
    y = np.zeros(n)
    for ratio, a, d in ((1.0, 1.0, 3.0), (2.0, 0.25, 4.5), (2.76, 0.32, 6.0), (5.4, 0.14, 9.0), (8.9, 0.06, 14.0)):
        if f * ratio < 12000:
            y += a * np.sin(TAU * f * ratio * t) * np.exp(-t * d)
    return y * _edges(n, 0.002, 0.08)


def bass(f, dur, vel=1.0):
    n = int((dur + 0.08) * SR)
    t = _t(n)
    ph = _phase(f, n)
    y = (np.sin(ph) + 0.42 * np.sin(2 * ph) + 0.16 * np.sin(3 * ph)) * np.exp(-t * 1.8)
    return y * _edges(n, 0.006, 0.07)


def _blown(f, dur, harm, attack, release, vib_hz, vib_depth, vib_delay, scoop, scoop_t, breath, seed):
    n = int((dur + release * 0.6) * SR)
    t = _t(n)
    vib = vib_depth * np.sin(TAU * vib_hz * t) * np.clip((t - vib_delay) / 0.3, 0.0, 1.0)
    bend = 1.0 + vib - scoop * np.exp(-t / scoop_t)
    ph = _phase(f, n, bend)
    y = np.zeros(n)
    for h, a in enumerate(harm, start=1):
        if f * h < 11000:
            y += a * np.sin(ph * h)
    env = _edges(n, attack, release) * (0.86 + 0.14 * np.clip(t / max(dur, 0.2), 0, 1))
    if breath:
        y += breath * _noise(n, seed, lo=f * 1.6, hi=f * 5.0) * (0.6 + 0.4 * np.exp(-t * 18.0))
    return y * env


def dizi(f, dur, vel=1.0):
    # bright bamboo flute: strong fundamental, a buzzy membrane band a few harmonics up, breath on the attack
    harm = [1.0, 0.42, 0.20, 0.13, 0.11, 0.07, 0.04, 0.02]
    return 0.8 * _blown(f, dur, harm, 0.035, 0.09, 5.3, 0.0055, 0.16, 0.012, 0.03, 0.035, int(f))


def xiao(f, dur, vel=1.0):
    # the low, breathy end-blown flute
    return 0.9 * _blown(f, dur, [1.0, 0.22, 0.09, 0.03], 0.07, 0.16, 4.6, 0.005, 0.25, 0.008, 0.05, 0.09, int(f) + 1)


def erhu(f, dur, vel=1.0):
    # bowed two-string fiddle: rich saw-like spectrum with a nasal formant, scooped attack, wide late vibrato
    harm = []
    for h in range(1, 19):
        fr = f * h
        formant = 1.0 + 1.6 * np.exp(-((fr - 1150.0) / 420.0) ** 2) + 0.9 * np.exp(-((fr - 2700.0) / 600.0) ** 2)
        harm.append(formant / h ** 1.05)
    return 0.42 * _blown(f, dur, harm, 0.07, 0.12, 5.7, 0.0085, 0.14, 0.03, 0.045, 0.012, int(f) + 2)


def horn(f, dur, vel=1.0):
    harm = [1.0, 0.62, 0.40, 0.22, 0.12, 0.06, 0.03]
    return 0.55 * _blown(f, dur, harm, 0.06, 0.14, 4.8, 0.003, 0.3, 0.006, 0.03, 0.0, 0)


def pad(f, dur, vel=1.0):
    n = int((dur + 0.5) * SR)
    t = _t(n)
    y = np.zeros(n)
    for cents, a in ((-7, 0.8), (0, 1.0), (8, 0.8)):
        ph = TAU * f * 2 ** (cents / 1200.0) * t + cents
        for h in range(1, 9):
            if f * h < 6000:
                y += a * np.sin(ph * h) / h ** 1.6
    y *= 1.0 + 0.05 * np.sin(TAU * 0.7 * t + f)
    return 0.3 * y * _edges(n, min(0.35, dur * 0.4), 0.5)


def perc(kind):
    """One-shot percussion sounds, cached."""
    if kind in _PERC:
        return _PERC[kind]
    if kind == "k":  # soft kick
        n = int(0.28 * SR)
        t = _t(n)
        y = np.sin(TAU * np.cumsum(48.0 + 85.0 * np.exp(-t * 34.0)) / SR) * np.exp(-t * 13.0)
    elif kind == "D":  # big hide drum
        n = int(0.9 * SR)
        t = _t(n)
        y = np.sin(TAU * np.cumsum(72.0 + 58.0 * np.exp(-t * 18.0)) / SR) * np.exp(-t * 5.5)
        y += 0.5 * np.sin(TAU * np.cumsum(151.0 + 40.0 * np.exp(-t * 18.0)) / SR) * np.exp(-t * 9.0)
        y += 0.35 * _noise(n, 5, hi=900) * np.exp(-t * 26.0)
    elif kind == "t":  # small hand drum
        n = int(0.3 * SR)
        t = _t(n)
        y = np.sin(TAU * np.cumsum(190.0 + 70.0 * np.exp(-t * 30.0)) / SR) * np.exp(-t * 16.0)
        y += 0.25 * _noise(n, 6, lo=400, hi=3000) * np.exp(-t * 45.0)
    elif kind == "w":  # woodblock
        n = int(0.12 * SR)
        t = _t(n)
        y = np.sin(TAU * 1040.0 * t) * np.exp(-t * 60.0) + 0.5 * np.sin(TAU * 1690.0 * t) * np.exp(-t * 85.0)
    elif kind == "s":  # shaker
        n = int(0.11 * SR)
        t = _t(n)
        y = 0.5 * _noise(n, 8, lo=5200) * np.exp(-t * 42.0) * (1.0 - np.exp(-t * 500.0))
    elif kind == "c":  # small cymbal / bell tree
        n = int(1.4 * SR)
        t = _t(n)
        y = np.zeros(n)
        for i, fr in enumerate((2093.0, 3136.0, 4186.0, 5274.0, 6272.0, 7459.0)):
            y += np.sin(TAU * fr * 1.003 ** i * t) * np.exp(-t * (3.0 + i)) / (1 + i * 0.5)
        y = 0.4 * y + 0.12 * _noise(n, 9, lo=6000) * np.exp(-t * 9.0)
    else:
        raise ValueError(kind)
    y = y * _edges(len(y), 0.001, 0.02)
    _PERC[kind] = y
    return y


_PERC = {}
VOICES = {"guzheng": guzheng, "pipa": pipa, "piano": piano, "celesta": celesta, "bass": bass, "dizi": dizi,
          "xiao": xiao, "erhu": erhu, "horn": horn, "pad": pad}


def make_ir(rt=1.9, seed=7):
    n = int(rt * 1.2 * SR)
    t = _t(n)
    rng = np.random.default_rng(seed)
    ir = rng.standard_normal((n, 2)) * np.exp(-6.9 * t / rt)[:, None]
    b, a = butter(1, 4200.0 / (SR / 2), "low")
    ir = lfilter(b, a, ir, axis=0)
    b, a = butter(1, 180.0 / (SR / 2), "high")
    ir = lfilter(b, a, ir, axis=0)
    ir = np.concatenate([np.zeros((int(0.018 * SR), 2)), ir])
    return ir / np.sqrt(np.sum(ir ** 2) / 2.0)


# ---------- the song ----------

class Song:
    def __init__(self, bpm, tonic, meter=4, bars=16, loop=True, tail=3.0, seed=1):
        self.spb = 60.0 / bpm
        self.tonic = tonic  # MIDI note of degree 1
        self.meter = meter
        self.bars = bars
        self.loop = loop
        self.body = int(round(bars * meter * self.spb * SR))
        self.n = self.body if loop else self.body + int(tail * SR)
        self.dry = np.zeros((self.n, 2))
        self.wet = np.zeros((self.n, 2))
        self.rng = np.random.default_rng(seed)
        self.stems = {}

    def _place(self, sig, t, pan, send, label):
        s = int(round(t * SR))
        gl, gr = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        self.stems[label] = self.stems.get(label, 0.0) + float(np.sum(sig ** 2))
        if self.loop:
            idx = (s + np.arange(len(sig))) % self.n
            if len(sig) > self.n:
                for buf, g in ((self.dry, 1.0), (self.wet, send)):
                    np.add.at(buf[:, 0], idx, sig * gl * g)
                    np.add.at(buf[:, 1], idx, sig * gr * g)
                return
        else:
            s = max(0, s)
            sig = sig[: max(0, self.n - s)]
            idx = s + np.arange(len(sig))
        self.dry[idx, 0] += sig * gl
        self.dry[idx, 1] += sig * gr
        self.wet[idx, 0] += sig * gl * send
        self.wet[idx, 1] += sig * gr * send

    def note(self, voice, beat, beats, semis, gain=1.0, pan=0.0, send=0.25, human=0.004, label=None):
        f = 440.0 * 2 ** ((self.tonic + semis - 69) / 12.0)
        vel = 1.0 + self.rng.uniform(-0.08, 0.08)
        sig = VOICES[voice](f, beats * self.spb, vel) * gain * vel
        self._place(sig, beat * self.spb + self.rng.normal(0.0, human), pan, send, label or voice)

    def play(self, voice, seq, octave=0, gain=1.0, pan=0.0, send=0.25, at_bar=0, legato=0.97, label=None):
        for beat, beats, semis in parse(seq, self.meter):
            for s in semis:
                self.note(voice, at_bar * self.meter + beat, beats * legato, s + 12 * octave, gain, pan, send,
                          label=label)

    def chords(self, voice, prog, pattern, octave=0, gain=1.0, pan=0.0, send=0.25, at_bar=0, label=None):
        """prog: 'I vi IV V' as degrees ('1 6 4 5'), one per bar. pattern: [(beat, beats, tone index or list)]."""
        for bi, tok in enumerate(prog.split()):
            ch = chord_tones(tok)
            for beat, beats, which in pattern:
                for i in which if isinstance(which, (list, tuple)) else [which]:
                    self.note(voice, (at_bar + bi) * self.meter + beat, beats, tone(ch, i) + 12 * octave, gain, pan,
                              send, label=label)

    def drums(self, pattern, bars, gain=1.0, at_bar=0, send=0.12, pans=None):
        """pattern: one bar on a 16-step grid (meter 4) or 12-step (meter 3), letters from perc(); upper = accent."""
        pans = pans or {"k": 0.0, "D": -0.1, "t": 0.25, "w": 0.35, "s": -0.35, "c": 0.2}
        steps = pattern.replace(" ", "")
        step_beats = self.meter / len(steps)
        for b in range(bars):
            for i, ch in enumerate(steps):
                if ch == ".":
                    continue
                kind = ch if ch == "D" else ch.lower()
                acc = 1.0 if ch == "D" or ch.islower() else 1.5
                sig = perc(kind) * gain * acc * (1.0 + self.rng.uniform(-0.1, 0.1))
                t = ((at_bar + b) * self.meter + i * step_beats) * self.spb + self.rng.normal(0.0, 0.003)
                self._place(sig, t, pans[kind], send, "perc")

    def render(self, reverb=0.9, rt=1.9):
        ir = make_ir(rt)
        if self.loop:
            k = np.zeros((self.n, 2))
            for i in range(0, len(ir), self.n):  # fold an IR longer than the loop back onto itself
                part = ir[i: i + self.n]
                k[: len(part)] += part
            wet = np.fft.irfft(np.fft.rfft(self.wet, axis=0) * np.fft.rfft(k, axis=0), n=self.n, axis=0)
        else:
            wet = np.stack([fftconvolve(self.wet[:, c], ir[:, c])[: self.n] for c in (0, 1)], axis=1)
        return self.dry + reverb * wet

    def stem_report(self):
        top = max(self.stems.values())
        return {k: round(10 * np.log10(v / top), 1) for k, v in sorted(self.stems.items(), key=lambda kv: -kv[1])}
