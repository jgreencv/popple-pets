"""Shared pixel helpers for the v06 overlay generators (class kits, race traits).

Everything is drawn in hard pixels (no anti-aliasing) in feet-anchor coordinates: (0, 0) is the hero's feet,
y is negative going up, x as the row is drawn (facing right for se / e / ne). Each piece gets a 1 px outline in a
darkened, plum-shifted version of the colour it touches (the v5 "hue-matched ink" rule), then pieces are stacked
into layers, trimmed and packed into one atlas.
"""
import json, os
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
W, H, OX, OY = 220, 220, 110, 170  # work canvas and where the feet anchor sits on it
INK = (0x22, 0x16, 0x24)  # v5 plum ink

# Colour ramps, dark -> light. The first rows are taken from the v5 hero palettes (boy.json / girl.json);
# the rest are the small v06 extension for class colours those sheets do not have.
RAMPS = {
    "wood": ["#46352c", "#683d31", "#8e5443", "#bd8c58"],
    "leather": ["#331b1f", "#4e2c2a", "#683d31", "#8e5443"],
    "gold": ["#a46239", "#df9340", "#f3c258", "#f4e0b6"],
    "red": ["#64272e", "#953c39", "#bd513f", "#e36862"],
    "cream": ["#a69391", "#c6a49b", "#e7c6ac", "#ebe4d9"],
    "straw": ["#a9835b", "#c97f50", "#e9a35e", "#f6dd9f"],
    "plum": ["#2b1929", "#4e2e48", "#7c3f59", "#a8495f"],
    "pink": ["#a8495f", "#e36862", "#e67a8d", "#eea7b0"],
    "tealm": ["#3d484d", "#5b7673", "#93aca0", "#c9dcd2"],
    # v06 extension
    "steel": ["#4a5568", "#8792a8", "#c3ccdc", "#f2f5fa"],
    "lacq": ["#5a1220", "#a01c2c", "#d83a3a", "#f07a5a"],
    "blue": ["#1f2f6a", "#2f55b0", "#4f86e0", "#9cc4f4"],
    "white": ["#8a8fa6", "#c4c9d8", "#e9ecf4", "#ffffff"],
    "green": ["#24452c", "#3a7040", "#5c9c4e", "#98c870"],
    "olive": ["#39401f", "#5a6a2c", "#84963e", "#b6c060"],
    "light": ["#c08a2c", "#f0c850", "#fbe89a", "#fffbe6"],
    "cord": ["#6a1420", "#b82832", "#e8503c", "#f8a070"],
    "moss": ["#2c4a24", "#4a7a34", "#74a848", "#a6d06a"],
    "stone": ["#4c5048", "#787e70", "#a4aa98", "#cfd4c2"],
    "teal": ["#1f4f4a", "#2f8478", "#56b8a6", "#a4e4d4"],
    "slate": ["#2b3a55", "#5a6f9c", "#8fa8e0", "#e6ecfa"],
    "lav": ["#4a3c78", "#7c68b4", "#b09ce4", "#e0d0ff"],
}


def rgb(h):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)


def ramp(name):
    return [rgb(c) for c in RAMPS[name]]


def ink_for(c):
    """Outline ink for a colour: darkened and pulled toward the v5 plum ink."""
    return tuple(int(c[i] * 0.34 * 0.7 + INK[i] * 0.3) for i in range(3)) + (255,)


class Piece:
    """One outlined object. Draw with feet-anchor coordinates, then Layer.add(piece)."""

    def __init__(self):
        self.img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)
        self.d.fontmode = "1"

    def _p(self, p):
        return (int(round(p[0])) + OX, int(round(p[1])) + OY)

    def line(self, a, b, col, w=1):
        a, b = self._p(a), self._p(b)
        if w <= 1:
            self.d.line([a, b], fill=col)
        else:
            # thick hard line: stamp a w x w block along the path (PIL's wide lines leave gaps on diagonals)
            n = max(abs(b[0] - a[0]), abs(b[1] - a[1]), 1)
            for i in range(n + 1):
                x = round(a[0] + (b[0] - a[0]) * i / n)
                y = round(a[1] + (b[1] - a[1]) * i / n)
                self.d.rectangle([x - (w - 1) // 2, y - (w - 1) // 2, x + w // 2, y + w // 2], fill=col)
        return self

    def path(self, pts, col, w=1):
        for i in range(len(pts) - 1):
            self.line(pts[i], pts[i + 1], col, w)
        return self

    def poly(self, pts, col):
        self.d.polygon([self._p(p) for p in pts], fill=col)
        return self

    def ell(self, c, rx, ry, col):
        x, y = self._p(c)
        self.d.ellipse([x - rx, y - ry, x + rx, y + ry], fill=col)
        return self

    def rect(self, x0, y0, x1, y1, col):
        a, b = self._p((min(x0, x1), min(y0, y1))), self._p((max(x0, x1), max(y0, y1)))
        self.d.rectangle([a[0], a[1], b[0], b[1]], fill=col)
        return self

    def px(self, x, y, col):
        self.img.putpixel(self._p((x, y)), col)
        return self

    def outlined(self, col=None):
        src = self.img
        out = src.copy()
        sp, op = src.load(), out.load()
        for y in range(1, H - 1):
            for x in range(1, W - 1):
                if sp[x, y][3]:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    n = sp[x + dx, y + dy]
                    if n[3]:
                        op[x, y] = col if col else ink_for(n)
                        break
        return out


class Layer:
    def __init__(self, **meta):
        self.img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        self.meta = meta
        self.used = False

    def add(self, piece, outline=True, col=None):
        self.img.alpha_composite(piece.outlined(col) if outline else piece.img)
        self.used = True
        return self


class Atlas:
    """Trims layers and shelf-packs them. entries get rect [x, y, w, h] and off [ox, oy] (from the feet)."""

    def __init__(self, width=1024):
        self.width = width
        self.items = []

    def put(self, layer):
        box = layer.img.getbbox()
        if box is None:
            return None
        cut = layer.img.crop(box)
        e = dict(layer.meta)
        e["off"] = [box[0] - OX, box[1] - OY]
        self.items.append((cut, e))
        return e

    def save(self, png_path):
        x = y = shelf = 0
        placed = []
        for cut, e in self.items:
            if x + cut.width + 1 > self.width:
                x, y, shelf = 0, y + shelf + 1, 0
            e["rect"] = [x, y, cut.width, cut.height]
            placed.append((cut, x, y))
            x += cut.width + 1
            shelf = max(shelf, cut.height)
        out = Image.new("RGBA", (self.width, y + shelf + 1), (0, 0, 0, 0))
        for cut, px, py in placed:
            out.paste(cut, (px, py))
        os.makedirs(os.path.dirname(png_path), exist_ok=True)
        out.save(png_path)
        return out.size


def load_sockets(hero_cfg):
    """base sockets per direction, as {dir: {name: (x, y) | None}} (feet-anchor px)."""
    d = json.load(open(os.path.join(ROOT, hero_cfg["out"])))
    return {k: {n: (None if v is None else tuple(v)) for n, v in s.items()} for k, s in d["base"].items()}


def heroes_cfg():
    return json.load(open(os.path.join(HERE, "sockets_base.json")))["heroes"]


def view(d):
    return {"s": "front", "se": "front", "e": "side", "ne": "back", "n": "back"}[d]


def idle_frame(hero_cfg, d, frame=0):
    """(image, anchor) of an idle frame, for previews."""
    meta = json.load(open(os.path.join(ROOT, hero_cfg["sheets"][0])))
    sheet = Image.open(os.path.join(ROOT, os.path.dirname(hero_cfg["sheets"][0]), meta["image"])).convert("RGBA")
    f = meta["frames"][meta["anims"]["idle_" + d]["frames"][frame]]
    return sheet.crop((f["x"], f["y"], f["x"] + f["w"], f["y"] + f["h"])), tuple(meta["anchor"])
