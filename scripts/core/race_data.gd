class_name RaceData
extends Resource
## A playable race (farm/races-classes, v0.3 proposal). Written by tools/import_races_classes.gd from
## data/races_classes.json (the design source) + data/races_classes_tuning.json (game numbers). Pure data.

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var identity: String = ""  ## the doc's full identity line
@export var one_line: String = ""  ## short identity for the creation screen
@export var homeland: String = ""
@export var silhouette: String = ""
@export var height: float = 1.0  ## vs Hunfolk (art only; never scaled at runtime)
## Growth multipliers per doc stat (hp, sp, atk, def, mag, res, spd). They multiply the class growth.
@export var growth: Dictionary = {}
@export var stat_summary: String = ""
@export var move_bonus: int = 0
@export var jump_bonus: int = 0
## Class id -> "strong" | "normal". Classes not listed are locked unless `flexible`.
@export var class_affinities: Dictionary = {}
@export var start_classes: PackedStringArray = PackedStringArray()
## The story heroes' race: can take ANY class, at a lower base output (DECISIONS.md 1).
@export var flexible: bool = false

@export_group("Popple affinity (doc text)")
@export var popple_headline: String = ""
@export var popple_short: String = ""  ## one line for the creation screen
@export var popple_bond: String = ""
@export var popple_work: String = ""
@export var popple_combat: String = ""
@export var popple_contract: String = ""

@export_group("Popple affinity (numbers)")
## Bond growth: element (Elements.Type) -> multiplier, and Popple lines (base species id) -> multiplier.
@export var bond_elements: Dictionary = {}
@export var bond_lines: Dictionary = {}
@export var essence_decay_mult: float = 1.0  ## bench drift (the Popple's Essence dropping) x this
@export var rekindle_mult: float = 1.0  ## bond regained x this while the Popple is below Contract.BOND.low
@export var water_bond_floor: float = 0.0  ## Water Popples in the party never drop below this bond
@export var knowledge_see_mult: float = 1.0  ## "watching" knowledge gain x this
## Light Contract compatibility multipliers: habitat keyword -> mult, element -> mult, at night, in a town with your Harvest.
@export var compat_habitats: Dictionary = {}
@export var compat_elements: Dictionary = {}
@export var compat_night_mult: float = 1.0
@export var compat_harvest_town_mult: float = 1.0
@export var harvest_slots_bonus: int = 0

@export_group("Resonance")
@export var resonance_fast: PackedInt32Array = PackedInt32Array()  ## Elements.Type that resonate x resonance_rate
@export var resonance_first_contract: bool = false  ## Hunfolk: the first contracted Popple's element also resonates fast
@export var resonance_rate: float = 1.25
@export var resonance_why: String = ""

@export_group("Look (placeholder)")
## Placeholder visual until race sprites exist: the current hero recoloured toward `tint` (flash.gdshader recolor).
@export var tint: Color = Color.WHITE
@export var tint_strength: float = 0.0
@export var body_male: String = ""
@export var body_female: String = ""


func affinity(class_id: String) -> String:
	return String(class_affinities.get(class_id, ""))


func growth_of(stat: String) -> float:
	return float(growth.get(stat, 1.0))
