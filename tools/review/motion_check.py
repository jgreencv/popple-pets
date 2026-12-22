"""Studio reviewer, footage pass (Dec 22, ALIGNMENT PP-S34, PP-S37).

Finds stutter in a render: frames that hold still and then jump, as the cutscene zoom did before the fix.
Usage: python3 tools/review/motion_check.py <video> [start_s] [end_s]   (needs ffmpeg)
PASS when under 10% of frames in a moving stretch stand still.
"""
import subprocess, sys
import numpy as np

path = sys.argv[1]
t0 = float(sys.argv[2]) if len(sys.argv) > 2 else 2.0
t1 = float(sys.argv[3]) if len(sys.argv) > 3 else 16.0
raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-ss", str(t0), "-t", str(t1 - t0), "-i", path,
                      "-vf", "scale=480:270,format=gray", "-f", "rawvideo", "-"], capture_output=True).stdout
f = np.frombuffer(raw, np.uint8).reshape(-1, 270, 480).astype(np.float32)
d = np.abs(np.diff(f, axis=0)).mean(axis=(1, 2))
still = float((d < 0.05).mean())
print(f"{'PASS' if still < 0.10 else 'FAIL'}  stutter  {still:.0%} of frames stand still between moves ({len(f)} frames)")
sys.exit(0 if still < 0.10 else 1)
