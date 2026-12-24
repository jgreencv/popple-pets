# Kitsuyuki's ice crystals (Dec 24, free)

Jerome, call 7:55 AM ET: "for Kitsuyuki's final form, can we have like ice particles kind of forming around?" Only Kitsuyuki gets it, not Icelet or Wintertail.

What it looks like: a spark appears beside the fox, grows into a small ice crystal, glints once, drifts slowly round the body, shrinks and breaks into four sparks. Five or six show at any time.

Use it as two sheets
- kitsuyuki-ice-back.png is drawn behind the fox, kitsuyuki-ice-front.png in front of it. That gives the depth. Order: back, sprite, front.
- 72 x 56 cells, 8 columns, 6 rows, 48 frames, 80 ms a frame (12.5 a second), loops with no jump. The feet anchor is (36, 52). Details in kitsuyuki-ice.json.
- 1 effect pixel = 1 sprite pixel. Nearest-neighbour filter, no blur, no half-transparent pixels. The fade is done by shape, not by alpha.
- It is made for the 28 px tall Kitsuyuki sprite. When the fox faces left, mirror both sheets with it.

Or make it as particles
- 10 crystals, one born every 4.8 frames, each living 27 frames: spark 2, plus 3, small 3, full 5, glint 2, full 5, small 2, plus 2, break 3.
- Start angle = number x 137.5 degrees. Turn 2.4 degrees a frame. Radius across 23, 27 or 31 px. Up and down 12 to 16 px behind the fox, 15 px in front of it. Centre 17 px above the feet.
- They rise a little: 0.28 px a frame behind the fox, 0.12 in front, so they stay off its face.
- Colours: #F7FDFF, #C4F0FA, #76D4EC, edge #265C96. The dark edge keeps them readable on snow.

Ideas, not decided: twice as many crystals during an attack; none while it sleeps.

Files: ice_fx.py draws everything (python3 ice_fx.py SHEET OUTDIR). kitsuyuki-simple-motion.png is a stand-in sprite made by code from the painted picture: it hops and lunges, but its legs don't move. Kitsuyuki has no painted fight sheet yet. Kitsuyuki-ice-crystals.gif shows it on grass and on snow.
