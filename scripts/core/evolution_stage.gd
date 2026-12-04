class_name EvolutionStage
extends Resource
## One stage of an evolution line. Conditions are data so design can tune them without code.

@export var stage: int = 1
@export var species_id: StringName = &""
@export var display_name: String = ""
@export var min_level: int = 0
@export var min_bond_tier: int = 0
## Free-form unlock flags, e.g. "learned_rain_skill", "beat_water_dojo".
@export var required_flags: PackedStringArray = PackedStringArray()
@export_multiline var note: String = ""


func is_met(level: int, bond_tier: int, flags: PackedStringArray) -> bool:
	if level < min_level or bond_tier < min_bond_tier:
		return false
	for f in required_flags:
		if not flags.has(f):
			return false
	return true
