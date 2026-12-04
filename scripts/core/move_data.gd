class_name MoveData
extends Resource
## A combat skill (battle move). Field skills live in FieldSkill.

enum Kind { PHYSICAL, SPIRIT, SUPPORT }

@export var id: StringName = &""
@export var display_name: String = ""
@export_enum("Neutral", "Water", "Fire", "Plant", "Earth", "Wind", "Lightning", "Frost", "Light", "Shadow") var element: int = Elements.Type.NEUTRAL
@export var kind: Kind = Kind.PHYSICAL
@export var power: int = 40
## Tactics range in grid cells (Manhattan): min_range..range_cells. 1..1 = melee.
@export var range_cells: int = 1
@export var min_range: int = 1
## Own turns before the move can be used again (0 = basic attack).
@export var cooldown: int = 0
## Action-combat range in world pixels (used by the field version of the move).
@export var field_range_px: float = 48.0
@export var tags: PackedStringArray = PackedStringArray()
@export_multiline var description: String = ""
