#!/usr/bin/env python3
"""Shrink a Tripo GLB for the game: resize textures, keep only base colour.

The toon look ignores PBR maps, so normal / ORM textures are dropped and the
base colour is re-encoded as JPEG at --size px. Usage:
  python3 shrink_glb.py in.glb out.glb [--size 1024] [--keep-normal]
"""
import argparse, io, json, struct
from PIL import Image


def read_glb(path):
    b = open(path, "rb").read()
    assert b[:4] == b"glTF"
    off, js, binc = 12, None, b""
    while off < len(b):
        ln, typ = struct.unpack("<I4s", b[off:off + 8])
        chunk = b[off + 8:off + 8 + ln]
        if typ == b"JSON":
            js = json.loads(chunk)
        elif typ == b"BIN\x00":
            binc = chunk
        off += 8 + ln
    return js, binc


def write_glb(path, js, binc):
    jb = json.dumps(js, separators=(",", ":")).encode()
    jb += b" " * ((4 - len(jb) % 4) % 4)
    binc += b"\x00" * ((4 - len(binc) % 4) % 4)
    total = 12 + 8 + len(jb) + 8 + len(binc)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total))
        f.write(struct.pack("<I4s", len(jb), b"JSON")); f.write(jb)
        f.write(struct.pack("<I4s", len(binc), b"BIN\x00")); f.write(binc)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src"); ap.add_argument("dst")
    ap.add_argument("--size", type=int, default=1024)
    ap.add_argument("--keep-normal", action="store_true")
    a = ap.parse_args()
    js, binc = read_glb(a.src)
    keep_tex = set()
    for m in js.get("materials", []):
        pbr = m.get("pbrMetallicRoughness", {})
        if "baseColorTexture" in pbr:
            keep_tex.add(pbr["baseColorTexture"]["index"])
        pbr.pop("metallicRoughnessTexture", None)
        pbr["metallicFactor"] = 0.0
        pbr["roughnessFactor"] = 1.0
        m.pop("occlusionTexture", None)
        if a.keep_normal and "normalTexture" in m:
            keep_tex.add(m["normalTexture"]["index"])
        else:
            m.pop("normalTexture", None)
    keep_img = {js["textures"][t]["source"] for t in keep_tex}
    views = js["bufferViews"]
    img_views = {im["bufferView"]: i for i, im in enumerate(js.get("images", [])) if "bufferView" in im}
    new_bin = bytearray()
    for vi, v in enumerate(views):
        data = binc[v.get("byteOffset", 0): v.get("byteOffset", 0) + v["byteLength"]]
        if vi in img_views:
            ii = img_views[vi]
            if ii in keep_img:
                im = Image.open(io.BytesIO(data)).convert("RGB")
                if max(im.size) > a.size:
                    im = im.resize((a.size, a.size), Image.LANCZOS)
                buf = io.BytesIO(); im.save(buf, "JPEG", quality=88)
                data = buf.getvalue(); js["images"][ii]["mimeType"] = "image/jpeg"
            else:
                buf = io.BytesIO(); Image.new("RGB", (4, 4), (128, 128, 255)).save(buf, "JPEG")
                data = buf.getvalue(); js["images"][ii]["mimeType"] = "image/jpeg"
        while len(new_bin) % 4:
            new_bin.append(0)
        v["byteOffset"] = len(new_bin); v["byteLength"] = len(data)
        new_bin += data
    js["buffers"][0]["byteLength"] = len(new_bin)
    write_glb(a.dst, js, bytes(new_bin))


if __name__ == "__main__":
    main()
