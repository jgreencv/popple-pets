"""Splits the Dec 19 Popple pixel sheets (made in the Higgsfield sandbox from the Seedream 3-view sources:
key out the grey ground, split front/side/back, shrink to 13-18 px, 14-colour snap, dark outline, then idle,
move and attack rows) into per-species sheets with the froggle.json layout, plus bevel normal maps.
Run: python3 tools/hd2d/import_popples_r2.py /path/to/pp_all.png
"""
import json, os, sys
from PIL import Image
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import gen_normal_maps as G

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
D = os.path.join(ROOT, "assets", "sprites", "hd2d")
N = os.path.join(ROOT, "assets", "lighting", "normals", "sprites", "hd2d")
SP = [("mudlet", "hop", 14), ("rumblin", "trot", 16), ("pandle", "trot", 17), ("glimby", "hop", 13),
      ("uribun", "trot", 15), ("hoshika", "trot", 17), ("boltanu", "trot", 16), ("frostsage", "hop", 15),
      ("saildrake", "hop", 16), ("lanternfin", "swim", 15)]


def main(src):
    A = Image.open(src).convert("RGBA")
    base = json.load(open(os.path.join(D, "froggle.json")))
    os.makedirs(N, exist_ok=True)
    for i, (k, mv, th) in enumerate(SP):
        s = A.crop(((i % 5) * 192, (i // 5) * 288, (i % 5) * 192 + 192, (i // 5) * 288 + 288))
        s.save(os.path.join(D, k + ".png"), optimize=True)
        m = json.loads(json.dumps(base))
        m["image"] = k + ".png"
        m["target_height"] = th
        m["source_visible_height"] = float(th)
        m["made_by"] = "tools/hd2d/import_popples_r2.py (Dec 19 Seedream pixel sources)"
        anims = {}
        for name, a in base["anims"].items():
            nm = name.replace("hop", mv) if name.startswith("hop") else name
            anims[nm] = a
        m["anims"] = anims
        frames = []
        for f in base.get("frames", []):
            f = dict(f)
            if f["anim"].startswith("hop"):
                f["anim"] = f["anim"].replace("hop", mv)
            frames.append(f)
        if frames:
            m["frames"] = frames
        json.dump(m, open(os.path.join(D, k + ".json"), "w"), indent=1)
        G.make(os.path.join(D, k + ".png"), dict(G.DEFAULT)).save(os.path.join(N, k + ".png"), optimize=True)
        print("popple", k, mv, th)
    # Zeke uses the hero's shapes, so the hero's normal map serves
    hn = os.path.join(N, "hero-boy.png")
    if os.path.exists(hn):
        Image.open(hn).save(os.path.join(N, "zeke-young.png"))
        print("zeke normal map")


if __name__ == "__main__":
    main(sys.argv[1])
