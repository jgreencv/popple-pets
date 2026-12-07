class_name Popple
extends RefCounted
## One owned (or wild) Popple: species + level + bond + current HP. Pure data.

static var _next_uid := 1

var uid: int = 0
var species: PoppleSpecies
var nickname: String = ""
var level: int = 5
var xp: int = 0
## Bond 0-100. Tier = 1 + bond / 20 (1..6). v4.1 (Jerome): it drifts down while benched; under 35 the
## Popple may refuse commands and works slower (Contract.refuse_chance / work_speed).
var bond: float = 20.0
var hp: int = 1
var flags: PackedStringArray = PackedStringArray()
## v0.6: progress toward evolution triggers (EvoRules): "skill", "calm", "harvest", "town:<id>" -> count.
var counters: Dictionary = {}
## v0.7: nature id (data/natures.json; "" = none, wild Popples) and the three artifact slots ("" = empty). PoppleKit.
var nature: String = ""
var artifacts: Array = ["", "", ""]


static func create(p_species: PoppleSpecies, p_level: int = 5) -> Popple:
	var p := Popple.new()
	p.uid = _next_uid
	_next_uid += 1
	p.species = p_species
	p.level = p_level
	p.hp = p.stats().hp
	return p


func display_name() -> String:
	return nickname if nickname != "" else species.display_name


func stats() -> Stats:
	var s := species.base_stats.at_level(level)
	if nature == "" and artifacts == ["", "", ""]:
		return s
	return PoppleKit.apply(s, nature, artifacts)


func max_hp() -> int:
	return stats().hp


func is_fainted() -> bool:
	return hp <= 0


func heal_full() -> void:
	hp = max_hp()


func bond_tier() -> int:
	return clampi(1 + int(bond) / 20, 1, 6)


func add_bond(amount: float) -> void:
	bond = clampf(bond + amount, 0.0, 100.0)


## Adds XP and returns the number of levels gained.
func add_xp(amount: int) -> int:
	var gained := 0
	xp += amount
	while level < Stats.LEVEL_CAP and xp >= Stats.xp_to_next(level):
		xp -= Stats.xp_to_next(level)
		level += 1
		gained += 1
	if gained > 0:
		hp = mini(max_hp(), hp + gained * 5)
	return gained


func can_evolve() -> bool:
	var nxt := species.next_stage()
	return nxt != null and nxt.is_met(level, bond_tier(), flags)


## v0.5: the species this Popple would evolve into now, or null (not ready, or the next form has no data yet).
func evolve_target(db: SpeciesDB) -> PoppleSpecies:
	if not can_evolve():
		return null
	var nxt := species.next_stage()
	return db.get_species(nxt.species_id) if db.has(nxt.species_id) else null


## v0.5 test option: raise level, bond and flags just enough to meet the next stage. False when there is no next
## form with data (Fox Kit's stage 2 is still [TBD]).
func meet_next_stage(db: SpeciesDB) -> bool:
	var nxt := species.next_stage()
	if nxt == null or not db.has(nxt.species_id):
		return false
	level = maxi(level, nxt.min_level)
	bond = maxf(bond, float(maxi(0, nxt.min_bond_tier - 1) * 20))
	for f in nxt.required_flags:
		if not flags.has(f):
			flags.append(f)
	hp = mini(hp, max_hp())
	return can_evolve()


## Evolves in place if the next species exists in the database. Returns true on success.
func evolve(db: SpeciesDB) -> bool:
	var nxt := species.next_stage()
	if nxt == null or not db.has(nxt.species_id):
		return false
	var ratio := float(hp) / float(max_hp())
	species = db.get_species(nxt.species_id)
	hp = maxi(1, int(round(ratio * max_hp())))
	for k in ["skill", "calm", "harvest"]:  # v0.6: each form earns its own field triggers
		counters.erase(k)
	return true


func to_dict() -> Dictionary:
	return {"uid": uid, "species": String(species.id), "nickname": nickname, "level": level, "xp": xp, "bond": bond,
		"hp": hp, "flags": Array(flags), "counters": counters.duplicate(), "nature": nature, "artifacts": artifacts.duplicate()}


static func from_dict(d: Dictionary, db: SpeciesDB) -> Popple:
	var sp := db.get_species(StringName(d.get("species", "foxkit")))
	if sp == null:
		return null
	var p := Popple.create(sp, int(d.get("level", 5)))
	p.uid = int(d.get("uid", p.uid))
	_next_uid = maxi(_next_uid, p.uid + 1)
	p.nickname = String(d.get("nickname", ""))
	p.xp = int(d.get("xp", 0))
	p.bond = float(d.get("bond", 20.0))
	# v0.7: older saves have no nature; it is rolled from the uid so it never changes
	p.nature = String(d.get("nature", "")) if d.has("nature") else PoppleKit.roll(p.uid, String(sp.id))
	if PoppleKit.nature(p.nature).is_empty():
		p.nature = PoppleKit.roll(p.uid, String(sp.id))
	p.artifacts = PoppleKit.clean_slots(d.get("artifacts", []))
	p.hp = clampi(int(d.get("hp", p.max_hp())), 0, p.max_hp())
	p.flags = PackedStringArray(d.get("flags", []))
	var cd: Variant = d.get("counters", {})  # v0.6, absent in older saves
	if cd is Dictionary:
		for k in cd:
			p.counters[String(k)] = int(cd[k])
	return p
