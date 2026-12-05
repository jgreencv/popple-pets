"""Turn a generated music clip into a seamless loop.

    python3 tools/music/make_loop.py IN.mp3 OUT.wav [--t0-min S] [--t0-max S] [--whole] [--report out.json]

Generated clips have an intro and an ending, so they do not loop as delivered. This finds a start point t0 (near
the beginning) and an end point t1 (near the end) where the music that FOLLOWS each point sounds alike (band-energy
cosine similarity over a 3 s window, refined to the sample by cross-correlation), cuts the clip to [t0, t1) and
blends the audio that followed t1 into the first half second. Playing past the end of the loop therefore continues
into what the recording really did next, then settles into the loop start: no click and no jump in the beat.
"""
import json
import sys

import numpy as np

from common import SR, level, read_audio, write_wav

HOP = 1024
NFFT = 2048
WIN_S = 3.0  # similarity window
T0_MAX_S = 12.0  # the loop may start this far in
T1_BACK_S = 20.0  # the loop may end this far before the end
XF_S = 0.5  # blend length


def features(mono):
    n = 1 + (len(mono) - NFFT) // HOP
    idx = np.arange(NFFT)[None, :] + HOP * np.arange(n)[:, None]
    mag = np.abs(np.fft.rfft(mono[idx] * np.hanning(NFFT), axis=1))
    freqs = np.fft.rfftfreq(NFFT, 1.0 / SR)
    edges = np.geomspace(60.0, 12000.0, 49)
    bands = np.stack([mag[:, (freqs >= a) & (freqs < b)].sum(axis=1) for a, b in zip(edges[:-1], edges[1:])], axis=1)
    loud = 20 * np.log10(np.sqrt((mag ** 2).sum(axis=1)) + 1e-6)
    f = np.log1p(bands * 20.0)
    f -= f.mean(axis=1, keepdims=True)
    f /= np.linalg.norm(f, axis=1, keepdims=True) + 1e-9
    return f, loud


def find_loop(x, t0_min_s=0.0, t0_max_s=T0_MAX_S):
    mono = x.mean(axis=1)
    f, loud = features(mono)
    fps = SR / HOP
    w = int(WIN_S * fps)
    n = len(f)
    a0 = int(t0_min_s * fps)
    f, loud = f[a0:], loud[a0:]
    n = len(f)
    a_n = int((t0_max_s - t0_min_s) * fps)
    b0 = max(a_n + w, n - int(T1_BACK_S * fps))
    b_n = n - w - b0 - int(XF_S * fps) - 1
    sim = f[: a_n + w] @ f[b0: b0 + b_n + w].T
    score = np.zeros((a_n, b_n))
    for k in range(w):
        score += sim[k: k + a_n, k: k + b_n]
    score /= w
    cl = np.convolve(loud, np.ones(w) / w, mode="valid")  # mean loudness of the window starting at each frame
    score -= 0.01 * np.abs(cl[:a_n, None] - cl[None, b0: b0 + b_n])  # same loudness on both sides
    score -= 0.03 * (np.arange(a_n)[:, None] / a_n)  # keep the intro when it costs little
    score += 0.03 * (np.arange(b_n)[None, :] / b_n)  # and prefer a longer loop
    a, b = np.unravel_index(np.argmax(score), score.shape)
    t0 = (a0 + a) * HOP
    t1 = (a0 + b0 + b) * HOP
    # sample-accurate alignment
    seg = int(0.4 * SR)
    ref = mono[t0: t0 + seg]
    span = mono[t1 - HOP: t1 + HOP + seg]
    cc = np.correlate(span, ref, mode="valid")
    t1 = t1 - HOP + int(np.argmax(cc))
    return t0, t1, float(score[a, b])


def make_whole(x, fade_s=3.0, gap_s=0.4):
    """A piece with a real beginning and end (the title theme): trim silence, fade the end, restart from the top."""
    env = np.abs(x).max(axis=1)
    on = np.nonzero(env > 0.004)[0]
    out = x[on[0]: on[-1] + 1].copy()
    k = int(fade_s * SR)
    out[-k:] *= (np.cos(np.linspace(0.0, np.pi / 2, k)) ** 2)[:, None]
    out[: 256] *= np.linspace(0.0, 1.0, 256)[:, None]
    out = np.concatenate([out, np.zeros((int(gap_s * SR), 2), dtype=out.dtype)])
    return out, {"mode": "whole"}


def make_loop(x, **kw):
    t0, t1, score = find_loop(x, **kw)
    xf = int(XF_S * SR)
    out = x[t0:t1].copy()
    head = x[t0: t0 + xf]
    tail = x[t1: t1 + xf]  # what the recording played after the loop end
    r = float(np.sum(head * tail) / (np.sqrt(np.sum(head ** 2) * np.sum(tail ** 2)) + 1e-9))
    u = np.linspace(0.0, 1.0, xf)[:, None]
    g_in, g_out = np.sin(u * np.pi / 2), np.cos(u * np.pi / 2)
    norm = np.sqrt(1.0 + 2.0 * max(r, 0.0) * g_in * g_out)  # constant power for partly correlated material
    out[:xf] = (head * g_in + tail * g_out) / norm
    return out, {"t0_s": round(t0 / SR, 3), "t1_s": round(t1 / SR, 3), "match": round(score, 3), "xf_corr": round(r, 3)}


if __name__ == "__main__":
    src, dst = sys.argv[1], sys.argv[2]
    def opt(name, default):
        return float(sys.argv[sys.argv.index(name) + 1]) if name in sys.argv else default
    if "--whole" in sys.argv:
        loop, info = make_whole(read_audio(src))
    else:
        loop, info = make_loop(read_audio(src), t0_min_s=opt("--t0-min", 0.0), t0_max_s=opt("--t0-max", T0_MAX_S))
    loop = level(loop, wrap=True)
    write_wav(dst, loop)
    info["length_s"] = round(len(loop) / SR, 3)
    print(json.dumps(info))
    if "--report" in sys.argv:
        with open(sys.argv[sys.argv.index("--report") + 1], "w") as fh:
            json.dump(info, fh)
