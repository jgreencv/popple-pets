#!/usr/bin/env python3
"""v0.4b class paths (Jerome's class memo, Dec 4 2026): writes the new ClassData / SkillData .tres files.

Three starting PATHS: Sword Master (pick a main weapon: sword, spear or bow), Light Bearer, Beast Tamer.
The 15 v0.3 classes stay and become BRANCH classes under a path (their .tres get a `path = "..."` line).
New branch classes from the memo: Blade Master (Sword Master's sword / javelin route, "Shogun gear") and
Lumen Lancer (Light Bearer's offensive route: two ethereal light spears, propulsion, mid range).

Every new file is cloned from an existing .tres (same script, same sub-resources) and then edited, so the
format always matches what Godot writes. Re-run from the repo root:  python3 tools/gen_paths_v04b.py
Names marked [working name] in the docs are placeholders until Jerome confirms them.
"""
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CLS = os.path.join(ROOT, "data", "classes")
SK = os.path.join(ROOT, "data", "skills")

# Elements enum (scripts/core/elements.gd): Neutral 0 Water 1 Fire 2 Plant 3 Earth 4 Wind 5 Lightning 6 Frost 7 Light 8 Shadow 9


def lit(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, tuple) and v and v[0] == "raw":
        return v[1]
    if isinstance(v, list):
        return "PackedStringArray(" + ", ".join(json.dumps(x) for x in v) + ")"
    if isinstance(v, dict):
        if not v:
            return "{}"
        return "{\n" + ",\n".join("%s: %s" % (json.dumps(k), lit(x)) for k, x in v.items()) + "\n}"
    return json.dumps(v)


def set_fields(text, fields):
    head, sep, res = text.partition("[resource]\n")
    lines = res.rstrip("\n").split("\n")
    # drop multi-line values of keys we replace (dicts / arrays spanning lines)
    out, skip = [], False
    for ln in lines:
        if skip:
            if ln.startswith("}") or ln.startswith("]"):
                skip = False
            continue
        key = ln.split(" = ", 1)[0] if " = " in ln else None
        if key in fields:
            if ln.rstrip().endswith("{") or ln.rstrip().endswith("["):
                skip = True
            continue
        out.append(ln)
    for k, v in fields.items():
        if v is None:
            continue
        out.append("%s = %s" % (k, lit(v)))
    return head + sep + "\n".join(out) + "\n"


def set_sub(text, sub_id_key, fields):
    """Edit fields of the first sub_resource whose script is `sub_id_key` (e.g. 'stats.gd')."""
    m = re.search(r'\[ext_resource type="Script" path="res://scripts/core/%s" id="([^"]+)"\]' % re.escape(sub_id_key), text)
    if not m:
        return text
    ext = m.group(1)
    blocks = re.split(r"(?=\n\[)", text)
    for i, b in enumerate(blocks):
        if b.lstrip("\n").startswith("[sub_resource") and 'script = ExtResource("%s")' % ext in b:
            ls = b.split("\n")
            ls = [l for l in ls if (l.split(" = ", 1)[0] not in fields)]
            ls += ["%s = %s" % (k, lit(v)) for k, v in fields.items()]
            blocks[i] = "\n".join([l for l in ls if l != ""] ) + "\n"
            if not blocks[i].startswith("\n"):
                blocks[i] = "\n" + blocks[i]
            break
    return "".join(blocks)


def clone(src_dir, src, dst, fields, subs=None):
    with open(os.path.join(src_dir, src + ".tres")) as f:
        t = f.read()
    t = set_fields(t, fields)
    for script, sf in (subs or {}).items():
        t = set_sub(t, script, sf)
    t = re.sub(r"\n{3,}", "\n\n", t)
    with open(os.path.join(src_dir, dst + ".tres"), "w") as f:
        f.write(t)


def sn_array(ids):
    return ("raw", "Array[StringName]([" + ", ".join('&"%s"' % i for i in ids) + "])")


# ---------------------------------------------------------------- skills
# (new id, template, fields)
SKILLS = [
    # Sword Master: shared tool skill (the memo's lance / javelin attachments)
    ("sm_javelin_toss", "archer_reed_shot", dict(display_name="Javelin Toss", hero_class="sword_master", slot="F", element=0, move_kind=0,
        icon_color=("raw", "Color(0.86, 0.78, 0.62, 1)"), description="Swap to the javelin on your back and throw it: a heavy piercing line.", cooldown=6.0, power=66, range_px=130.0, battle_power=58)),
    # Sword Master - Sword
    ("sm_sword_draw_cut", "swordsman_lotus_cut", dict(display_name="Drawing Cut", hero_class="sword_master_sword", slot="Q",
        description="A fast draw from the scabbard: a wide arc in front.")),
    ("sm_sword_iron_lunge", "swordsman_koi_leap", dict(display_name="Iron Lunge", hero_class="sword_master_sword", slot="E",
        description="Close the gap in one step and cut through.")),
    # Sword Master - Spear
    ("sm_spear_long_reach", "reedlancer_heron_strike", dict(display_name="Long Reach", hero_class="sword_master_spear", slot="Q",
        element=0, description="A fast spear thrust that hits from two steps away.")),
    ("sm_spear_vault_step", "reedlancer_pole_vault", dict(display_name="Vault Step", hero_class="sword_master_spear", slot="E",
        element=0, description="Plant the spear and vault over enemies or gaps.")),
    # Sword Master - Bow
    ("sm_bow_draw_shot", "archer_reed_shot", dict(display_name="Draw Shot", hero_class="sword_master_bow", slot="Q",
        element=0, description="A full draw: an arrow that pierces in a line.")),
    ("sm_bow_roll_shot", "archer_duck_dive", dict(display_name="Roll Shot", hero_class="sword_master_bow", slot="E",
        element=0, description="Roll back and loose a quick arrow.")),
    ("sm_bow_close_draw", "swordsman_lotus_cut", dict(display_name="Close Draw", hero_class="sword_master_bow", slot="F",
        description="Swap to the short sword at your hip for one close arc.", power=48)),
    # Light Bearer (caster with propulsion)
    ("lb_lumen_bolt", "wizard_ember_charm", dict(display_name="Lumen Bolt", hero_class="light_bearer", slot="Q", element=8,
        icon_color=("raw", "Color(1, 0.94, 0.7, 1)"), description="A bolt of condensed light particles.")),
    ("lb_propulse", "brawler_palm_wave", dict(display_name="Propulse", hero_class="light_bearer", slot="E", element=8, move_kind=1,
        icon_color=("raw", "Color(1, 0.94, 0.7, 1)"), description="Push a wave of light particles forward that throws enemies back.")),
    ("lb_light_ward", "tender_mend_song", dict(display_name="Light Ward", hero_class="light_bearer", slot="F", element=8,
        icon_color=("raw", "Color(1, 0.94, 0.7, 1)"), description="A ring of warm light heals you and your Popples.")),
    # Lumen Lancer (Light Bearer offensive branch: two light spears, keyblade-like, mid range)
    ("ll_twin_lumen_spears", "crescent_arc", dict(display_name="Twin Lumen Spears", hero_class="lumen_lancer", slot="Q", element=8,
        icon_color=("raw", "Color(1, 0.94, 0.7, 1)"), description="Spin both light spears: a full circle of cuts.", power=56, range_px=40.0)),
    ("ll_propulsion_dash", "swordsman_koi_leap", dict(display_name="Propulsion Dash", hero_class="lumen_lancer", slot="E", element=8,
        icon_color=("raw", "Color(1, 0.94, 0.7, 1)"), description="Propel yourself on a burst of particles and strike through.")),
    ("ll_spear_volley", "archer_reed_shot", dict(display_name="Spear Volley", hero_class="lumen_lancer", slot="F", element=8, move_kind=1,
        icon_color=("raw", "Color(1, 0.94, 0.7, 1)"), description="Throw a light spear; it pierces and returns to your hand.", power=62)),
    # Beast Tamer (stacks buffs on Popples, fights by directing them; kunoichi knife)
    ("bt_bond_stack", "tender_treat_toss", dict(display_name="Bond Stack", hero_class="beast_tamer", slot="Q", effect="stack", element=0,
        icon_color=("raw", "Color(1, 0.72, 0.5, 1)"), description="Lay a stacking blessing on every Popple out: +8% Popple damage per stack, up to 5. Stacks fade 12 s after the last one.",
        cooldown=4.0, duration=12.0, amount=1.0)),
    ("bt_sic", "saddle_knight_leap_down", dict(display_name="Sic 'Em", hero_class="beast_tamer", slot="E", element=0,
        description="Point and send every Popple at the nearest foe. They never refuse while it lasts.")),
    ("bt_kunoichi_knife", "archer_reed_shot", dict(display_name="Kunoichi Knife", hero_class="beast_tamer", slot="F", element=9, move_kind=0,
        icon_color=("raw", "Color(0.62, 0.56, 0.78, 1)"), description="Throw the curved knife: fast, light, it pierces.", cooldown=2.5, power=44, range_px=120.0, battle_power=40)),
    # Blade Master (Sword Master sword / javelin route; Shogun gear)
    ("bm_shogun_draw", "crescent_arc", dict(display_name="Shogun Draw", hero_class="blade_master", slot="Q",
        description="A full-circle draw cut in Shogun gear.", power=58, range_px=38.0)),
    ("bm_red_line", "swordsman_koi_leap", dict(display_name="Red Line", hero_class="blade_master", slot="E",
        description="A blur of a dash that cuts everything on the line.", power=62)),
    ("bm_banner_of_blades", "swordsman_rally_cry", dict(display_name="Banner of Blades", hero_class="blade_master", slot="F",
        description="Raise the blade: you and your Popples hit harder for a while.")),
]

COVENANT = dict(display_name="Covenant Bloom", hero_class="any", slot="", kind="covenant_bloom", effect="", reuses="", element=8, move_kind=1,
    icon_color=("raw", "Color(1, 0.9, 0.55, 1)"),
    description="[working name, COMBAT-v0.2] Lv 60 Final Form. The Light Contract shows: every foe on screen is struck, harder the stronger your bond, and you and your Popples hit harder for 6 s.",
    cooldown=90.0, power=90, range_px=320.0, duration=6.0, amount=1.25, battle_power=70, range_min=1, range_max=9, sp_cost=8, battle_cd=6)

# ---------------------------------------------------------------- classes
SHOGUN = ("Shogun gear: Shogun armour cut with Kingdom Hearts overflow, a red, blue and white palette, and the fluid, "
          "readable motion of classic handheld action platformers (Jerome's reference). Original design only.")

CLASSES = [
    ("sword_master_sword", "swordsman", dict(display_name="Sword Master", house="Sword", tier="path", path="sword_master", weapon="sword",
        unlock="start choice (path)", field_text="Tools of war, your choice of main weapon. Sword: close arcs, a gap-closing lunge, and a javelin on your back.",
        equipment="Main weapon sword; javelin and lance attachments; light or medium armor.", from_classes=[], races={},
        skill_ids=sn_array(["sm_sword_draw_cut", "sm_sword_iron_lunge", "sm_javelin_toss"]), starter_set_name="Reedmouth Guard")),
    ("sword_master_spear", "reedlancer", dict(display_name="Sword Master", house="Spear", tier="path", path="sword_master", weapon="spear",
        unlock="start choice (path)", field_text="Tools of war, your choice of main weapon. Spear: long reach, a vault over enemies, and a javelin throw.",
        equipment="Main weapon spear; javelin and lance attachments; light or medium armor.", from_classes=[], races={},
        skill_ids=sn_array(["sm_spear_long_reach", "sm_spear_vault_step", "sm_javelin_toss"]))),
    ("sword_master_bow", "archer", dict(display_name="Sword Master", house="Bow", tier="path", path="sword_master", weapon="bow",
        unlock="start choice (path)", field_text="Tools of war, your choice of main weapon. Bow: piercing shots, a rolling shot, and a short sword for close calls.",
        equipment="Main weapon bow; short sword; quiver; light armor.", from_classes=[], races={},
        skill_ids=sn_array(["sm_bow_draw_shot", "sm_bow_roll_shot", "sm_bow_close_draw"]))),
    ("light_bearer", "wizard", dict(display_name="Light Bearer", house="Lumen", tier="path", path="light_bearer", weapon="light",
        unlock="start choice (path)", field_text="A caster who propels light particles: bolts, a push wave, and a healing ward. Branches into a spear-wielding offensive style.",
        equipment="Light focus (staff or lantern); robes; later two ethereal light spears.", from_classes=[], races={},
        skill_ids=sn_array(["lb_lumen_bolt", "lb_propulse", "lb_light_ward"]), element=8)),
    ("beast_tamer", "tender", dict(display_name="Beast Tamer", house="Kizuna", tier="path", path="beast_tamer", weapon="knife",
        unlock="start choice (path)", field_text="Fights mainly through Popples: stacks blessings on them and sends them in. Carries a kunoichi knife, later a bow or staff.",
        equipment="Kunoichi knife; bow or staff; light armor.", from_classes=[], races={},
        skill_ids=sn_array(["bt_bond_stack", "bt_sic", "bt_kunoichi_knife"]), attack_style="slash")),
    ("blade_master", "banner_knight", dict(display_name="Blade Master", house="Shogun", tier="advanced", path="sword_master", weapon="sword",
        unlock="Sword Master (sword or spear) mastered + 1 dojo seal [not built yet: open for testing]",
        field_text="The sword or javelin route of the Sword Master, in Shogun gear: full-circle draws and blurring dash cuts.",
        equipment="Katana-style blade, javelin; Shogun gear.", from_classes=["sword_master_sword", "sword_master_spear"], races={},
        skill_ids=sn_array(["bm_shogun_draw", "bm_red_line", "bm_banner_of_blades"]), starter_set_name="Shogun Gear",
        looks={"any": SHOGUN})),
    ("lumen_lancer", "wave_duelist", dict(display_name="Lumen Lancer", house="Lumen", tier="advanced", path="light_bearer", weapon="light_spears",
        unlock="Light Bearer mastered + a Light Popple at bond 2 [not built yet: open for testing]",
        field_text="Light Bearer's offensive route: dual-wields two ethereal light spears, propels particles, fights mid range beside the Popples.",
        equipment="Two ethereal light spears; light armor.", from_classes=["light_bearer"], races={},
        skill_ids=sn_array(["ll_twin_lumen_spears", "ll_propulsion_dash", "ll_spear_volley"]), element=8,
        looks={"any": "Two ethereal light spears, a keyblade-like silhouette (inspiration only), particle trails."})),
]

# v0.3 classes -> path (branch classes)
BRANCHES = {
    "swordsman": "sword_master", "archer": "sword_master", "brawler": "sword_master", "tinker": "sword_master",
    "banner_knight": "sword_master", "wave_duelist": "sword_master", "reedlancer": "sword_master",
    "spring_monk": "sword_master", "ferrywright": "sword_master",
    "wizard": "light_bearer", "ink_sage": "light_bearer", "storm_caller": "light_bearer",
    "tender": "beast_tamer", "lantern_warden": "beast_tamer", "saddle_knight": "beast_tamer",
}


def main():
    for sid, tpl, f in SKILLS:
        f = dict(f)
        f["id"] = ("raw", '&"%s"' % sid)
        clone(SK, tpl, sid, f)
    cf = dict(COVENANT)
    cf["id"] = ("raw", '&"covenant_bloom"')
    clone(SK, "crescent_arc", "covenant_bloom", cf)
    for cid, tpl, f in CLASSES:
        f = dict(f)
        f["id"] = ("raw", '&"%s"' % cid)
        # path classes are open to every race: affinity comes from ClassRules.path_affinity, not this dict
        f.setdefault("starter_race_variants", {})
        f.setdefault("looks", {})
        clone(CLS, tpl, cid, f)
    for cid, path in BRANCHES.items():
        p = os.path.join(CLS, cid + ".tres")
        with open(p) as fh:
            t = fh.read()
        fields = {"path": path}
        if 'tier = "advanced"' not in t:
            fields["tier"] = "branch"  # v0.3 base classes are now branches you reach from a path
        t = set_fields(t, fields)
        with open(p, "w") as fh:
            fh.write(t)
    print("wrote %d skills, %d classes, tagged %d branches" % (len(SKILLS) + 1, len(CLASSES), len(BRANCHES)))


if __name__ == "__main__":
    main()
