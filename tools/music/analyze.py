"""Checks a finished track and draws its spectrogram.

    python3 tools/music/analyze.py FILE.ogg [--loop] [--png out.png]

Reports duration, peak and RMS (dBFS), clipped samples, and for loops the seam: the sample step across the wrap
(against the track's own 99.9th percentile step) and the spectral change across the wrap (against the track's
median, 95th and 99th percentile and maximum frame-to-frame change). Most loops start on a downbeat, so the seam is
as strong as a note onset; a seam no rougher than the strongest onset already in the music (+5%) is "ok".
"""
import json
import sys

import numpy as np

from common import SR, db, read_audio, rms_db

NFFT = 2048
HOP = 512


def _frames(mono):
    n = 1 + (len(mono) - NFFT) // HOP
    idx = np.arange(NFFT)[None, :] + HOP * np.arange(n)[:, None]
    return np.abs(np.fft.rfft(mono[idx] * np.hanning(NFFT), axis=1))


def analyze(path, loop):
    x = read_audio(path)
    mono = x.mean(axis=1)
    info = {
        "file": str(path).split("/")[-1],
        "seconds": round(len(x) / SR, 2),
        "peak_db": round(db(np.max(np.abs(x))), 2),
        "rms_db": round(rms_db(x), 2),
        "clipped": int(np.sum(np.abs(x) >= 0.999)),
    }
    if loop:
        step = np.abs(np.diff(mono))
        seam_step = abs(float(mono[0] - mono[-1]))
        info["seam_step"] = round(seam_step, 4)
        info["step_p999"] = round(float(np.percentile(step, 99.9)), 4)
        # spectral change across the wrap, measured on the looped signal
        k = SR  # one second each side
        wrapped = np.concatenate([mono[-k:], mono[:k]])
        mag = np.log1p(_frames(wrapped) * 30.0)
        flux_seam = np.sqrt(np.mean(np.diff(mag, axis=0) ** 2, axis=1))
        centre = (k - NFFT // 2) // HOP
        seam_flux = float(np.max(flux_seam[max(0, centre - 3): centre + 4]))
        body = np.log1p(_frames(mono) * 30.0)
        flux = np.sqrt(np.mean(np.diff(body, axis=0) ** 2, axis=1))
        info["seam_flux"] = round(seam_flux, 3)
        info["flux_median"] = round(float(np.median(flux)), 3)
        info["flux_p95"] = round(float(np.percentile(flux, 95)), 3)
        info["flux_p99"] = round(float(np.percentile(flux, 99)), 3)
        info["flux_max"] = round(float(np.max(flux)), 3)
        # loudness either side of the wrap
        a, b = rms_db(x[-SR // 4:]), rms_db(x[: SR // 4])
        info["seam_level_jump_db"] = round(abs(a - b), 1)
        info["seam_ok"] = bool(seam_step <= max(info["step_p999"], 0.02) and seam_flux <= info["flux_max"] * 1.05)
    info["ok"] = bool(info["clipped"] == 0 and info["peak_db"] <= -0.3 and info.get("seam_ok", True))
    return info, mono


def spectrogram(mono, title, png, loop):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    if loop:  # show the wrap: the last 3 s again before the start
        mono = np.concatenate([mono[-3 * SR:], mono])
    mag = _frames(mono)
    fig, ax = plt.subplots(figsize=(12, 4), dpi=90)
    t0 = -3.0 if loop else 0.0
    ax.imshow(20 * np.log10(mag.T + 1e-4), origin="lower", aspect="auto", cmap="magma", vmin=-50, vmax=45,
              extent=[t0, t0 + len(mono) / SR, 0, SR / 2000.0])
    ax.set_ylim(0, 8)
    ax.set_xlabel("seconds" + ("  (the 3 s before 0 are the loop's own ending: the seam is at 0)" if loop else ""))
    ax.set_ylabel("kHz")
    ax.set_title(title)
    if loop:
        ax.axvline(0.0, color="white", lw=0.8, ls=":")
    fig.tight_layout()
    fig.savefig(png)
    plt.close(fig)


if __name__ == "__main__":
    path = sys.argv[1]
    loop = "--loop" in sys.argv
    info, mono = analyze(path, loop)
    if "--png" in sys.argv:
        spectrogram(mono, info["file"], sys.argv[sys.argv.index("--png") + 1], loop)
    print(json.dumps(info))
