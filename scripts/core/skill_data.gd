class_name SkillData
extends Resource
## A hero skill, shared by the field (Q / E / F) and the dojo battle (action strip).
## Data, not code: the Popple Scroll's Skills tab equips 3 of the skills a class has learned.
## `kind` picks the behaviour in scripts/actors/hero_skills.gd (field) and tactics_battle.gd (battle).

@export var id: StringName = &""
@export var display_name: String = ""
@export var hero_class: String = "swordsman"  ## swordsman | wizard
@export_enum("dash_slash", "guard", "shout", "ember_orb", "blink", "bind", "spin_slash", "bolt") var kind: String = "dash_slash"
@export_enum("Neutral", "Water", "Fire", "Plant", "Earth", "Wind", "Lightning", "Frost", "Light", "Shadow") var element: int = Elements.Type.NEUTRAL
@export var move_kind: MoveData.Kind = MoveData.Kind.PHYSICAL
@export var icon_color: Color = Color("ffd27a")
@export_multiline var description: String = ""

@export_group("Field")
@export var cooldown: float = 4.0  ## seconds
@export var power: int = 50  ## run through Damage.compute_action (x0.35)
@export var range_px: float = 56.0
@export var duration: float = 0.0  ## guard window, buff length, root time...
@export var amount: float = 0.0  ## buff multiplier, blink distance...

@export_group("Battle")
@export var battle_power: int = 50
@export var range_min: int = 1
@export var range_max: int = 1
@export var sp_cost: int = 3
@export var battle_cd: int = 2  ## own turns
@export_enum("enemy", "self", "allies", "empty_cell") var battle_target: String = "enemy"


func to_move() -> MoveData:
	var m := MoveData.new()
	m.id = id
	m.display_name = display_name
	m.power = power
	m.kind = move_kind
	m.element = element
	m.min_range = range_min
	m.range_cells = range_max
	m.cooldown = battle_cd
	return m


func battle_move() -> MoveData:
	var m := to_move()
	m.power = battle_power
	return m
