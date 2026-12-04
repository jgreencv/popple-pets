class_name Popple
extends RefCounted
## One owned (or wild) Popple: species + level + bond + current HP. Pure data.

var species: PoppleSpecies
var nickname: String = ""
var level: int = 5
var xp: int = 0
## Bond 0-100. Tier = 1 + bond / 20 (1..6). Bond never drops (features-alignment pillar 4).
var bond: int = 20
var hp: int = 1
var flags: PackedStringArray = PackedStringArray()


static func create(p_species: PoppleSpecies, p_level: int = 5) -> Popple:
	var p := Popple.new()
	p.species = p_species
	p.level = p_level
	p.hp = p.stats().hp
	return p


func display_name() -> String:
	return nickname if nickname != "" else species.display_name


func stats() -> Stats:
	return species.base_stats.at_level(level)


func max_hp() -> int:
	return stats().hp


func is_fainted() -> bool:
	return hp <= 0


func heal_full() -> void:
	hp = max_hp()


func bond_tier() -> int:
	return clampi(1 + bond / 20, 1, 6)


func add_bond(amount: int) -> void:
	bond = clampi(bond + maxi(0, amount), 0, 100)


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


## Evolves in place if the next species exists in the database. Returns true on success.
func evolve(db: SpeciesDB) -> bool:
	var nxt := species.next_stage()
	if nxt == null or not db.has(nxt.species_id):
		return false
	var ratio := float(hp) / float(max_hp())
	species = db.get_species(nxt.species_id)
	hp = maxi(1, int(round(ratio * max_hp())))
	return true
