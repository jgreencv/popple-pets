#!/usr/bin/env python3
"""v0.6 lane (races, action sets, class paths): writes and edits SkillData .tres files.

1. Five race active skills, data/skills/race_<race>.tres (hero_class = "race"). All names are working names.
2. Seven path / branch skills that reused a v0.2 effect get a kind of their own (scripts/actors/skill_kinds_v06.gd).
   Their battle presentation is unchanged: battle_fx is set to what the battle showed before.

Same clone-and-edit pattern as tools/gen_paths_v04b.py (every file starts as a .tres Godot wrote). The rule
data for races and branches is hand-written JSON (data/race_actions.json, data/class_paths.json), not generated.
Never re-run tools/import_races_classes.gd for this: it would drop the v0.4b path fields.
Re-run from the repo root:  python3 tools/gen_v06_lane.py
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_paths_v04b import SK, clone, set_fields  # noqa: E402


def color(r, g, b):
    return ("raw", "Color(%s, %s, %s, 1)" % (r, g, b))


# Elements: Neutral 0 Water 1 Fire 2 Plant 3 Earth 4 Wind 5 Lightning 6 Frost 7 Light 8 Shadow 9
# battle_fx values are ones scripts/battle/tactics_battle.gd already handles.
RACE_BASE = dict(hero_class="race", slot="", effect="", reuses="", move_kind=1, power=0, amount=0.0, duration=0.0,
                 range_px=0.0, battle_power=0, range_min=0, range_max=0, sp_cost=3, battle_cd=3)

RACE_SKILLS = [
    ("race_hunfolk", dict(display_name="Hearth Call", kind="race_rally", element=8, icon_color=color(1, 0.82, 0.48),
        description="[working name] Call your Popples to you. For 6 s they never refuse and hit 10% harder; each gains 1 bond.",
        cooldown=18.0, duration=6.0, amount=1.1, range_px=70.0,
        battle_target="allies", battle_effect="buff", battle_fx="spin_slash")),
    ("race_sagiri", dict(display_name="Still Watch", kind="race_watch", element=5, icon_color=color(0.89, 0.71, 0.29),
        description="[working name] Hold still and mark the nearest foe for 6 s: Popples hit it 20% harder and your next hit is a critical.",
        cooldown=14.0, duration=6.0, amount=1.2, range_px=150.0,
        battle_target="self", battle_effect="", battle_fx="focus")),
    ("race_rillkin", dict(display_name="Slipstream", kind="race_slip", element=1, move_kind=0, icon_color=color(0.25, 0.6, 0.56),
        description="[working name] Slip through foes in a short dash, untouchable. With a Water Popple in the lead, your next Popple command has no cooldown.",
        cooldown=8.0, power=24, duration=0.16, range_px=72.0,
        battle_power=30, range_min=1, range_max=2, battle_cd=2,
        battle_target="enemy", battle_effect="", battle_fx="dash_slash")),
    ("race_iwabe", dict(display_name="Stone Root", kind="race_brace", element=4, icon_color=color(0.5, 0.68, 0.42),
        description="[working name] Brace for 1.5 s: you take half damage and cannot be pushed. Popples near you take 20% less.",
        cooldown=12.0, duration=1.5, amount=0.5, range_px=40.0,
        battle_target="self", battle_effect="", battle_fx="guard")),
    ("race_yomayu", dict(display_name="Rekindle", kind="race_rekindle", element=8, icon_color=color(1, 0.78, 0.35),
        description="[working name] Heal your Popples 12% of max HP (more at night). Popples with low bond gain 3 bond.",
        cooldown=20.0, amount=0.12, range_px=60.0, battle_power=12,
        battle_target="allies", battle_effect="heal", battle_fx="spin_slash")),
]

# (skill id, fields to set). `reuses` is cleared: these no longer reuse a v0.2 effect in the field.
RETARGET = [
    ("sm_javelin_toss", dict(kind="javelin", reuses="", amount=3.0, battle_fx="bolt",
        description="Swap to the javelin on your back and throw it: a heavy line that pierces up to 3 foes, 20% weaker each.")),
    ("sm_spear_long_reach", dict(kind="thrust", reuses="", range_px=64.0, duration=0.0, battle_fx="dash_slash",
        description="A fast spear thrust in a long narrow line. You hold your ground.")),
    ("bt_kunoichi_knife", dict(kind="knife", reuses="", duration=4.0, amount=1.15, battle_fx="bolt",
        description="Throw the curved knife: fast and light. The foe it hits is marked for 4 s and your Popples go for it.")),
    ("ll_twin_lumen_spears", dict(kind="twin_spears", reuses="", range_px=52.0, duration=0.0, battle_fx="spin_slash",
        description="Thrust with the left light spear, then the right, then spin both in a small circle.")),
    ("ll_spear_volley", dict(kind="spear_volley", reuses="", amount=3.0, battle_fx="bolt",
        description="Throw a fan of 3 light spears.")),
    ("lb_propulse", dict(kind="propel", reuses="", battle_fx="spin_slash",
        description="Push a cone of light particles forward: it throws enemies back and hits hardest up close.")),
    ("bm_shogun_draw", dict(kind="iai_draw", reuses="", range_px=84.0, duration=0.25, amount=1.5, battle_fx="spin_slash",
        description="Sheathe, hold a beat, then one wide line cut in Shogun gear. The first foe it reaches takes a critical.")),
]


def main():
    for sid, f in RACE_SKILLS:
        fields = dict(RACE_BASE)
        fields.update(f)
        fields["id"] = ("raw", '&"%s"' % sid)
        clone(SK, "tender_treat_toss", sid, fields)
    for sid, f in RETARGET:
        p = os.path.join(SK, sid + ".tres")
        with open(p) as fh:
            t = fh.read()
        t = re.sub(r"\n{3,}", "\n\n", set_fields(t, f))
        with open(p, "w") as fh:
            fh.write(t)
    print("wrote %d race skills, retargeted %d skills" % (len(RACE_SKILLS), len(RETARGET)))


if __name__ == "__main__":
    main()
