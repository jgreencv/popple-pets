"""Shared audio helpers for the Popple Pets music tools (numpy + scipy + ffmpeg)."""
import subprocess
import wave

import numpy as np
from scipy.ndimage import maximum_filter1d, uniform_filter1d

SR = 44100
TARGET_RMS_DB = -18.0  # every track is levelled to this (whole-file RMS, dBFS)
CEILING = 0.89  # about -1 dBFS


def read_audio(path):
    """Decode any file ffmpeg reads to float32 stereo at SR. Returns (n, 2)."""
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", str(path), "-f", "s16le", "-ac", "2", "-ar", str(SR), "-"],
        check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype="<i2").reshape(-1, 2).astype(np.float32) / 32768.0


def write_wav(path, x):
    x = np.clip(x, -1.0, 1.0)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767.0).astype("<i2").tobytes())


def encode_ogg(wav, ogg, quality=1.5):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(wav), "-c:a", "libvorbis", "-q:a", str(quality),
                    "-map_metadata", "-1", "-bitexact", str(ogg)], check=True)


def db(v):
    return 20.0 * np.log10(max(float(v), 1e-9))


def rms_db(x):
    return db(np.sqrt(np.mean(np.square(x, dtype=np.float64))))


def limit(x, ceiling=CEILING, wrap=False):
    """Look-ahead peak limiter (5 ms hold, 40 ms smoothing). wrap=True treats x as a loop so the seam stays exact."""
    pad = int(0.1 * SR)
    y = np.pad(x, ((pad, pad), (0, 0)), mode="wrap" if wrap else "constant")
    peak = np.max(np.abs(y), axis=1)
    hold = maximum_filter1d(peak, size=int(0.005 * SR) | 1)
    gain = np.minimum(1.0, ceiling / np.maximum(hold, 1e-9))
    gain = -maximum_filter1d(-gain, size=int(0.02 * SR) | 1)  # widen dips so smoothing never overshoots
    gain = uniform_filter1d(gain, size=int(0.02 * SR) | 1)
    y = y * gain[:, None]
    return np.clip(y[pad:-pad], -ceiling, ceiling)


def level(x, target_db=TARGET_RMS_DB, wrap=False):
    """Gain to the target RMS, then limit. Two passes so the limiter does not pull the level down."""
    for _ in range(2):
        x = x * 10 ** ((target_db - rms_db(x)) / 20.0)
        x = limit(x, wrap=wrap)
    return x
