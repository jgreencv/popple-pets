#!/usr/bin/env python3
"""Drop small disconnected mesh islands from a single-mesh GLB (e.g. stray bits Tripo lifts from
concept-art effects). Keeps islands with at least --keep fraction of the triangles.
Usage: python3 drop_islands.py in.glb out.glb [--keep 0.05]"""
import argparse, json, struct
import numpy as np


def main():
    ap = argparse.ArgumentParser(); ap.add_argument("src"); ap.add_argument("dst")
    ap.add_argument("--keep", type=float, default=0.05); a = ap.parse_args()
    b = open(a.src, "rb").read(); off = 12
    while off < len(b):
        ln, t = struct.unpack("<I4s", b[off:off + 8]); c = b[off + 8:off + 8 + ln]
        if t == b"JSON": js = json.loads(c)
        else: binc = bytearray(c)
        off += 8 + ln
    prim = js["meshes"][0]["primitives"][0]
    ia = js["accessors"][prim["indices"]]; bv = js["bufferViews"][ia["bufferView"]]
    dt = {5125: np.uint32, 5123: np.uint16}[ia["componentType"]]
    o = bv.get("byteOffset", 0) + ia.get("byteOffset", 0)
    idx = np.frombuffer(binc, dt, ia["count"], o).copy()
    P = js["accessors"][prim["attributes"]["POSITION"]]
    pbv = js["bufferViews"][P["bufferView"]]
    pos = np.frombuffer(binc, np.float32, P["count"] * 3, pbv.get("byteOffset", 0) + P.get("byteOffset", 0)).reshape(-1, 3)
    # weld by position so UV seams don't split islands
    _, weld = np.unique(np.round(pos, 5), axis=0, return_inverse=True)
    weld = weld.ravel()
    parent = np.arange(weld.max() + 1)
    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]; x = parent[x]
        return x
    tri = weld[idx].reshape(-1, 3)
    for t in tri:
        r0 = find(t[0])
        for v in t[1:]:
            r = find(v)
            if r != r0: parent[r] = r0
    roots = np.array([find(t[0]) for t in tri])
    labels, counts = np.unique(roots, return_counts=True)
    big = set(labels[counts >= counts.max() * a.keep])
    keep = np.array([r in big for r in roots])
    print("islands", len(labels), "kept", len(big), "tris", len(tri), "->", keep.sum())
    new = idx.reshape(-1, 3)[keep].ravel().astype(dt)
    binc[o:o + new.nbytes] = new.tobytes()
    ia["count"] = int(new.size)
    jb = json.dumps(js, separators=(",", ":")).encode(); jb += b" " * ((4 - len(jb) % 4) % 4)
    with open(a.dst, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(jb) + 8 + len(binc)))
        f.write(struct.pack("<I4s", len(jb), b"JSON")); f.write(jb)
        f.write(struct.pack("<I4s", len(binc), b"BIN\x00")); f.write(bytes(binc))


main()
