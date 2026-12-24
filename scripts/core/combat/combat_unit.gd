class_name CombatUnit
extends RefCounted
## Shared combat core: one fighter (a master or a Popple), the same object for turn-based and action combat.
## Stats come from the level curve (scripts/core/stats.gd) plus gear; AP / MP / Jump come from gear (Dofus rule).

var id := ""
var name := ""
var side := 0                 ## 0 = the player's team, 1 = foes
var kind := "master"          ## master | popple
var class_id := "warrior"     ## warrior | light_bearer | beast_tamer | popple
var species := ""
var level := 5
var types: Array = []         ## Elements.Type values
var base: Stats
var gear := {}                ## slot -> item id
var skills: Array = []        ## skill ids (the unit's chain kit)
var sheet := ""               ## sprite sheet json
var tint := Color(1, 1, 1)
var owner_id := ""            ## a Popple's master
var hp := 1
var buffs: Array = []         ## [{stat, mult, turns}]
var extra := {}               ## mode-specific data (turn-based: cell, ct; action: node)


static func from_dict(d: Dictionary) -> CombatUnit:
	var u := CombatUnit.new()
	u.id = String(d.get("id", d.get("name", "unit")))
	u.name = String(d.get("name", u.id))
	u.side = int(d.get("side", 0))
	u.kind = String(d.get("kind", "master"))
	u.class_id = String(d.get("class", "popple" if u.kind == "popple" else "warrior"))
	u.species = String(d.get("species", ""))
	u.level = int(d.get("level", 5))
	u.types = []
	for t in d.get("types", ["neutral"]):
		u.types.append(Elements.from_name(String(t)))
	var b: Array = d.get("base", [40, 40, 40, 40, 50])
	u.base = Stats.make(int(b[0]), int(b[1]), int(b[2]), int(b[3]), int(b[4]))
	u.gear = (d.get("gear", {}) as Dictionary).duplicate()
	u.skills = (d.get("skills", CombatSkills.class_kit(u.class_id) if u.kind == "master" else ["nip"]) as Array).duplicate()
	u.sheet = String(d.get("sheet", ""))
	if d.has("tint"):
		u.tint = Color(String(d["tint"]))
	u.owner_id = String(d.get("owner", ""))
	u.hp = u.max_hp()
	if d.has("hp_frac"):
		u.hp = maxi(1, int(round(u.max_hp() * float(d["hp_frac"]))))
	return u


func gear_bonus() -> Dictionary:
	return CombatGear.bonus(gear)


## Stats at level, plus gear, times active buffs.
func stats() -> Stats:
	var s := base.at_level(level)
	var g := gear_bonus()
	var out := Stats.make(s.hp + int(g["hp"]), s.pwr + int(g["pwr"]), s.grd + int(g["grd"]), s.spr + int(g["spr"]), s.spd + int(g["spd"]))
	for b: Dictionary in buffs:
		match String(b.get("stat", "")):
			"pwr": out.pwr = int(out.pwr * float(b["mult"]))
			"grd": out.grd = int(out.grd * float(b["mult"]))
			"spr": out.spr = int(out.spr * float(b["mult"]))
			"spd": out.spd = maxi(1, int(out.spd * float(b["mult"])))  # Ice Snap and the frost skills slow (PP-S124)
	return out


func max_hp() -> int:
	return maxi(1, stats().hp)


func max_ap() -> int:
	return int(CombatGear.base(kind).get("ap", 6)) + int(gear_bonus()["ap"])


func max_mp() -> int:
	return int(CombatGear.base(kind).get("mp", 3)) + int(gear_bonus()["mp"])


func jump() -> int:
	return int(CombatGear.base(kind).get("jump", 1)) + int(gear_bonus()["jump"])


func speed() -> int:
	return stats().spd


func alive() -> bool:
	return hp > 0


func heal(frac: float) -> int:
	var before := hp
	hp = mini(max_hp(), hp + maxi(1, int(round(max_hp() * frac))))
	return hp - before


func add_buff(stat: String, mult: float, turns: int) -> void:
	buffs.append({"stat": stat, "mult": mult, "turns": turns})


func tick_buffs() -> void:
	for b: Dictionary in buffs:
		b["turns"] = int(b["turns"]) - 1
	buffs = buffs.filter(func(b: Dictionary) -> bool: return int(b["turns"]) > 0)


func equip(slot: String, item_id: String) -> void:
	var frac := float(hp) / float(max_hp())
	if item_id == "":
		gear.erase(slot)
	else:
		gear[slot] = item_id
	hp = clampi(int(round(max_hp() * frac)), 1, max_hp())
