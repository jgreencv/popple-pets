class_name SkillProgress
extends RefCounted
## v0.4 skill evolution and learning (data/skill_progression.json). Pure data, no nodes.
## - Every hero skill has a stage I / II / III. A stage is READY when the skill's use count and the hero level
##   both reach the stage's numbers; the player then confirms it on the Scroll's skill board (evolve()).
## - A stage multiplies the skill's power (field and battle) and its field cooldown.
## - A class knows its three class skills from the start and learns more at hero levels (learned()).

const PATH := "res://data/skill_progression.json"

static var _data: Dictionary = {}
## v0.6: skills every class of this hero also knows from the start (the race's active skill, RaceActions.skill_ids).
## Set by Game when a character is created or loaded; board() and learned() append them after the class skills.
static var extra_ids: Array[StringName] = []

var uses: Dictionary = {}  ## skill id (String) -> times used
var stages: Dictionary = {}  ## skill id (String) -> 1..3


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {"stages": [{"stage": 1, "label": "I", "uses": 0, "level": 0, "power": 1.0, "cooldown": 1.0}], "learn": {}}
	return _data


static func stage_table() -> Array:
	return data()["stages"]


static func max_stage() -> int:
	return stage_table().size()


static func roman(stage: int) -> String:
	var t := stage_table()
	return String(t[clampi(stage, 1, t.size()) - 1]["label"])


## The requirement row for reaching `stage` ({stage, label, uses, level, power, cooldown}), or {} past the top.
static func requirement(stage: int) -> Dictionary:
	var t := stage_table()
	return t[stage - 1] if stage >= 1 and stage <= t.size() else {}


## [{skill: StringName, level: int}] a class learns beyond its three class skills.
static func learn_list(cls: String) -> Array:
	var out: Array = []
	for e in (data().get("learn", {}) as Dictionary).get(cls, []):
		out.append({"skill": StringName(e["skill"]), "level": int(e["level"])})
	return out


## Every skill the class can ever have on its board, in board order: class skills first, then learnables.
static func board(cls: String) -> Array[StringName]:
	var out: Array[StringName] = SkillDB.default_loadout(cls)
	for e in learn_list(cls):
		if not out.has(e["skill"]):
			out.append(e["skill"])
	for id in extra_ids:
		if id != &"" and not out.has(id):
			out.append(id)
	return out


## Hero level at which `id` is learned by `cls` (0 = known from the start, -1 = never).
static func learn_level(cls: String, id: StringName) -> int:
	if SkillDB.default_loadout(cls).has(id):
		return 0
	for e in learn_list(cls):
		if e["skill"] == id:
			return int(e["level"])
	if extra_ids.has(id):
		return 0
	return -1


static func learned(cls: String, level: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for id in board(cls):
		var l := learn_level(cls, id)
		if l >= 0 and l <= level:
			out.append(id)
	return out


## Skills learned by going from level `a` to level `b`.
static func newly_learned(cls: String, a: int, b: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for e in learn_list(cls):
		if int(e["level"]) > a and int(e["level"]) <= b:
			out.append(e["skill"])
	return out


func get_stage(id: StringName) -> int:
	return int(stages.get(String(id), 1))


func get_uses(id: StringName) -> int:
	return int(uses.get(String(id), 0))


## Counts one use. Returns true when this use made the skill ready to evolve (for a "can evolve" toast).
func add_use(id: StringName, hero_level: int, n: int = 1) -> bool:
	var before := can_evolve(id, hero_level)
	uses[String(id)] = get_uses(id) + n
	return not before and can_evolve(id, hero_level)


## The next stage's requirement for this skill, or {} at the top stage.
func next_req(id: StringName) -> Dictionary:
	return requirement(get_stage(id) + 1)


func can_evolve(id: StringName, hero_level: int) -> bool:
	var r := next_req(id)
	return not r.is_empty() and get_uses(id) >= int(r["uses"]) and hero_level >= int(r["level"])


## 0..1 progress toward the next stage's use count (1.0 at the top stage).
func use_progress(id: StringName) -> float:
	var r := next_req(id)
	if r.is_empty():
		return 1.0
	var prev := int(requirement(get_stage(id))["uses"])
	return clampf(float(get_uses(id) - prev) / maxf(1.0, float(int(r["uses"]) - prev)), 0.0, 1.0)


func evolve(id: StringName, hero_level: int) -> bool:
	if not can_evolve(id, hero_level):
		return false
	stages[String(id)] = get_stage(id) + 1
	return true


func power_mult(id: StringName) -> float:
	return float(requirement(get_stage(id)).get("power", 1.0))


func cooldown_mult(id: StringName) -> float:
	return float(requirement(get_stage(id)).get("cooldown", 1.0))


## Skills in `ids` that are ready to evolve at `hero_level`.
func ready_list(ids: Array, hero_level: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for id in ids:
		if can_evolve(StringName(id), hero_level):
			out.append(StringName(id))
	return out


func to_dict() -> Dictionary:
	return {"uses": uses.duplicate(), "stages": stages.duplicate()}


static func from_dict(d: Dictionary) -> SkillProgress:
	var p := SkillProgress.new()
	for k in d.get("uses", {}):
		p.uses[String(k)] = int(d["uses"][k])
	for k in d.get("stages", {}):
		p.stages[String(k)] = clampi(int(d["stages"][k]), 1, max_stage())
	return p
