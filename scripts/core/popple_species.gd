class_name PoppleSpecies
extends Resource
## Static data for one Popple species. Saved as data/species/<id>.tres (see tools/import_popples.gd).

@export var id: StringName = &""
@export var display_name: String = ""
@export var canon: bool = false
## One or two Elements.Type values.
@export var elements: PackedInt32Array = PackedInt32Array([Elements.Type.NEUTRAL])
@export_enum("Front", "Flank", "Support", "Caster", "Siege") var role: int = 0
@export var base_stats: Stats
## Basic attack (tactics "Attack", no cooldown).
@export var basic_move: MoveData
## Signature combat skill (tactics "Skill", and the field attack on F).
@export var combat_skill: MoveData
@export var extra_moves: Array[MoveData] = []
@export var field_skill: FieldSkill
## The whole line, ordered by stage. This species' own entry has species_id == id.
@export var evolution: Array[EvolutionStage] = []
@export_file("*.png") var sprite_sheet: String = ""
@export var height_px: int = 16
## Where it lives (popples-25 "habitat"). Race Light Contract bonuses match keywords in it (PoppleAffinity).
@export var habitat: String = ""
@export_multiline var description: String = ""


func stage_index() -> int:
	for i in evolution.size():
		if evolution[i].species_id == id:
			return i
	return -1


func next_stage() -> EvolutionStage:
	var i := stage_index()
	if i >= 0 and i + 1 < evolution.size():
		return evolution[i + 1]
	return null


func element_names() -> String:
	var out: PackedStringArray = []
	for e in elements:
		out.append(Elements.name_of(e))
	return " / ".join(out)
