#!/usr/bin/env python3
"""v0.6.2 animation capture, step 2: frames -> captioned GIFs (bible/anim/MANIFEST.md method).

    python3 tools/capture/mkgif.py FRAMES_DIR OUT_DIR [--strip] [--mp4] [--only NAME_SUBSTR]

FRAMES_DIR holds one folder per reel from tools/capture/anim_capture.gd (f00000.png ..., captions.json, info.json).
Each reel: the 960x540 frames cropped to the centre 640x360 (the fixed capture camera sits on the hero's start), a
dark caption bottom-left naming the input just pressed (added here, not game UI), then ffmpeg palettegen /
paletteuse at 15 fps. A GIF over 4 MB is redone with fewer colours, then with every 2nd frame dropped from the tail.
--strip also writes OUT_DIR/strips/<reel>.png: every Nth frame in a grid (for checking a reel by eye).
Prints one line per GIF: name, frames, seconds, bytes, and the weapon set the reel used (info.json).
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFont

W, H = 640, 360
MAX_BYTES = 4_000_000  # "under 4 MB" in decimal
FPS = 15


def font(size):
    for p in ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/dejavu/DejaVuSans-Bold.ttf"):
        if os.path.isfile(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


FONT = font(15)


def caption_at(caps, i):
    text = ""
    for n, t in caps:
        if n <= i:
            text = t
        else:
            break
    return text


def frame(path, text, fit=False):
    im = Image.open(path).convert("RGB")
    if fit:  # v0.7 env reels: the whole game frame, scaled (the place matters, not a close-up of the hero)
        im = im.resize((W, H), Image.NEAREST)  # zoom 0.75 x stretch 2 = 1.5 px per art pixel -> 1 px
    else:
        x0 = (im.width - W) // 2
        y0 = (im.height - H) // 2
        im = im.crop((x0, y0, x0 + W, y0 + H))
    if text:
        d = ImageDraw.Draw(im, "RGBA")
        tw = d.textlength(text, font=FONT)
        d.rectangle((8, H - 32, 8 + tw + 14, H - 8), fill=(16, 12, 24, 200))
        d.text((15, H - 29), text, font=FONT, fill=(255, 244, 214, 255))
    return im


def encode(src_pattern, out, colors, fps=FPS, dither="bayer:bayer_scale=4"):
    pal = out + ".palette.png"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-framerate", str(fps), "-i", src_pattern,
                    "-vf", f"palettegen=max_colors={colors}:stats_mode=diff", pal], check=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-framerate", str(fps), "-i", src_pattern, "-i", pal,
                    "-lavfi", f"paletteuse=dither={dither}:diff_mode=rectangle", "-loop", "0", out], check=True)
    os.remove(pal)
    return os.path.getsize(out)


def strip(frames, out, cols=6, every=None):
    every = every or max(1, len(frames) // 24)
    pick = frames[::every]
    tw, th = W // 2, H // 2
    rows = (len(pick) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * tw, rows * th), (0, 0, 0))
    d = ImageDraw.Draw(sheet)
    for k, (i, im) in enumerate(pick):
        sheet.paste(im.resize((tw, th), Image.NEAREST), ((k % cols) * tw, (k // cols) * th))
        d.text(((k % cols) * tw + 4, (k // cols) * th + 2), f"#{i}", fill=(255, 255, 0))
    sheet.save(out)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    only = ""
    if "--only" in sys.argv:
        only = sys.argv[sys.argv.index("--only") + 1]
        args = [a for a in args if a != only]
    src, dst = args[0], args[1]
    os.makedirs(dst, exist_ok=True)
    if "--strip" in sys.argv:
        os.makedirs(os.path.join(dst, "strips"), exist_ok=True)
    for name in sorted(os.listdir(src)):
        rd = os.path.join(src, name)
        if not os.path.isdir(rd) or (only and only not in name):
            continue
        files = sorted(f for f in os.listdir(rd) if f.startswith("f") and f.endswith(".png"))
        if not files:
            continue
        caps = json.load(open(os.path.join(rd, "captions.json"))) if os.path.isfile(os.path.join(rd, "captions.json")) else []
        info = json.load(open(os.path.join(rd, "info.json"))) if os.path.isfile(os.path.join(rd, "info.json")) else {}
        tmp = tempfile.mkdtemp(prefix="mkgif-")
        ims = []
        for i, f in enumerate(files):
            im = frame(os.path.join(rd, f), caption_at(caps, i), info.get("fit", False))
            im.save(os.path.join(tmp, f"g{i:05d}.png"))
            if "--strip" in sys.argv:
                ims.append((i, im))
        out = os.path.join(dst, name + ".gif")
        n = len(files)
        size = MAX_BYTES + 1 if info.get("fit") else 0  # env reels go straight to the lower frame rates below
        for colors in () if info.get("fit") else (256, 128, 64):
            size = encode(os.path.join(tmp, "g%05d.png"), out, colors)
            if size <= MAX_BYTES:
                break
        if size > MAX_BYTES and info.get("fit"):
            # v0.7 env reels: the camera moves, so every frame changes; keep the whole walk at a lower frame rate
            # (7.5 then 5 fps, no dither) instead of cutting the tail. The MP4 keeps the full 15 fps.
            for step, colors in ((1, 128), (2, 128), (3, 128), (3, 64), (3, 40), (4, 64)):
                sub = tempfile.mkdtemp(prefix="mkgif-sub-")
                for k, i in enumerate(range(0, n, step)):
                    shutil.copy(os.path.join(tmp, f"g{i:05d}.png"), os.path.join(sub, f"g{k:05d}.png"))
                size = encode(os.path.join(sub, "g%05d.png"), out, colors, FPS / step, "none")
                shutil.rmtree(sub)
                if size <= MAX_BYTES:
                    print(f"  {name}: GIF at {FPS / step:.1f} fps, {colors} colours (MP4 has every frame)")
                    break
        while size > MAX_BYTES and n > 30:
            n -= 15
            for f in os.listdir(tmp):
                if int(f[1:6]) >= n:
                    os.remove(os.path.join(tmp, f))
            size = encode(os.path.join(tmp, "g%05d.png"), out, 64)
        if "--mp4" in sys.argv:  # full length, full colour clip next to the GIF (h264, plays everywhere)
            full = tempfile.mkdtemp(prefix="mkmp4-")
            for i, f in enumerate(files):
                frame(os.path.join(rd, f), caption_at(caps, i), info.get("fit", False)).save(os.path.join(full, f"g{i:05d}.png"))
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-framerate", str(FPS), "-i", os.path.join(full, "g%05d.png"),
                            "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", "-movflags", "+faststart",
                            os.path.join(dst, name + ".mp4")], check=True)
            shutil.rmtree(full)
        if "--strip" in sys.argv:
            strip(ims, os.path.join(dst, "strips", name + ".png"))
        shutil.rmtree(tmp)
        print(f"{name}.gif  {n} fr  {n / FPS:.1f} s  {size / 1048576:.2f} MB  set={info.get('set', '?')} "
              f"weapon={info.get('weapon', '') or '-'} status={info.get('status', '') or '-'}"
              + (f" place={info['place']} mood={info.get('mood', '')}" if "place" in info else ""))


if __name__ == "__main__":
    main()
