#!/usr/bin/env python3
"""Clean the Meshy auto-rig skin weights on Zeke (A-pose, width along Z, feet at y=0).

Meshy bleeds weights between the hanging hands and the thighs: trouser verts get arm
weights (dark flaps fly off when he swings) and the hands get leg weights. Rule:
  arm zone  (|z| beyond the torso, 0.55 < y < 1.35): drop leg + hip weights
  body zone (|z| inside the torso, y < 1.15):          drop arm weights
then renormalise; a vertex left with nothing goes to the nearest allowed joint.
Usage: python3 fix_weights.py in.glb out.glb
"""
import json, struct, sys
import numpy as np

ARM = set(range(8, 16))        # shoulders..hands
LEG = set(range(16, 24)) | {0}  # legs + Hips


def main(src, dst):
    b = open(src, "rb").read()
    off, js, binc = 12, None, None
    while off < len(b):
        ln, t = struct.unpack("<I4s", b[off:off + 8])
        c = b[off + 8:off + 8 + ln]
        if t == b"JSON":
            js = json.loads(c)
        else:
            binc = bytearray(c)
        off += 8 + ln

    def view(i):
        a = js["accessors"][i]
        bv = js["bufferViews"][a["bufferView"]]
        ct = {5126: np.float32, 5123: np.uint16, 5121: np.uint8}[a["componentType"]]
        n = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[a["type"]]
        o = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        stride = bv.get("byteStride", 0)
        assert stride in (0, n * np.dtype(ct).itemsize), "interleaved buffers not handled"
        return np.frombuffer(binc, dtype=ct, count=a["count"] * n, offset=o).reshape(a["count"], n), a

    at = js["meshes"][0]["primitives"][0]["attributes"]
    P, _ = view(at["POSITION"])
    J, _ = view(at["JOINTS_0"])
    W, wa = view(at["WEIGHTS_0"])
    scale = 1.0
    if W.dtype != np.float32:
        scale = 255.0 if W.dtype == np.uint8 else 65535.0
    w = W.astype(np.float64) / scale
    y, az = P[:, 1], np.abs(P[:, 2])
    # torso half-width along z by height (from the mesh: hips/waist ~0.17-0.19)
    arm_zone = (az > 0.215) & (y > 0.55) & (y < 1.35)
    body_zone = (az < 0.195) & (y < 1.15)
    isarm = np.isin(J, list(ARM))
    isleg = np.isin(J, list(LEG))
    w[arm_zone[:, None] & isleg] = 0.0
    w[body_zone[:, None] & isarm] = 0.0
    s = w.sum(1)
    empty = s < 1e-6
    print("arm-zone", arm_zone.sum(), "body-zone", body_zone.sum(), "emptied", empty.sum())
    # emptied verts: copy weights from the nearest vertex in the same zone that kept some
    if empty.any():
        ok = ~empty
        for i in np.where(empty)[0]:
            same = ok & (arm_zone if arm_zone[i] else body_zone)
            idx = np.where(same)[0]
            j = idx[np.argmin(((P[idx] - P[i]) ** 2).sum(1))]
            J[i] = J[j]
            w[i] = w[j]
        s = w.sum(1)
    w /= s[:, None]
    W[:] = (w * scale).round().astype(W.dtype) if scale != 1.0 else w.astype(np.float32)
    jb = json.dumps(js, separators=(",", ":")).encode()
    jb += b" " * ((4 - len(jb) % 4) % 4)
    binc += b"\x00" * ((4 - len(binc) % 4) % 4)
    with open(dst, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(jb) + 8 + len(binc)))
        f.write(struct.pack("<I4s", len(jb), b"JSON")); f.write(jb)
        f.write(struct.pack("<I4s", len(binc), b"BIN\x00")); f.write(bytes(binc))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
