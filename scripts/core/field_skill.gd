class_name FieldSkill
extends Resource
## A world / life skill a Popple can use outside fights ("one skill, two worlds", features-alignment F-19).

@export var id: StringName = &""
@export var display_name: String = ""
@export var life_skill: StringName = &""  ## fishing, foraging, gardening, ... (systems.md 2.3)
@export_multiline var world_effect: String = ""
