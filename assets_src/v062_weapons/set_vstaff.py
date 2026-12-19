"""Girl + staff: re-export of the v5 girl (lantern staff held in locomotion, v5 roll / hurt / cast / throw) plus
stand-in draw / ready rows assembled from v5 action frames (she never puts the staff away: draw = from the
throw end pose into the planted cast stance, ready = that stance with a breathing bob).
"""
WEAPON = "staff"
RAW = True  # v5 pixels as they are: the staff is not erased
BAKED = {"girl": True}
NOTES = {"girl": "v5 girl re-export (staff held, not on the back); draw / ready are stand-ins built from v5 "
                 "throw + cast frames; cast / throw are the v5 rows"}
ANIMS = [
    ("draw", 4, 10, False, {"armed_frame": 3, "note": "stand-in: v5 throw end pose -> planted cast stance"},
     "pick", [("action", "throw", 5, 0), ("action", "cast", 0, 0), ("action", "cast", 1, 0), ("action", "cast", 0, 0)]),
    ("ready", 2, 4, True, {"note": "stand-in: v5 cast frame 0 with a 1 px bob"},
     "pick", [("action", "cast", 0, 0), ("action", "cast", 0, -1)]),
    ("cast", 6, 10, False, {}, "v5"),
    ("throw", 6, 14, False, {}, "v5"),
]


def body_move(hero, f):
    return f.src.copy()


def body_action(hero, f):
    return f.src.copy()


def back_layers(hero, d, cell, anchor, dx=0, dy=0):
    return []
