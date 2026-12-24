class_name StoryAct1
extends RefCounted
## v0.6 story play: the opening of Act 1 and the first Suiren chain, up to the first run-in with the Hollows.
## Pure data and decisions, no nodes (tested in tests/core). The words live in data/story/act1.json (StoryScript);
## this file holds the flags, the step rules and the lookups the scenes use.
##
## Flow (Jerome, Dec 5): New Game > "Play the tutorial" / "Skip the tutorial" > the light cutscene > choose
## yourself (hero, name, race, path, weapon) > the home town (two friends show you the game "Popple") > log in
## > that night > the Pale Keep with Lyra > you wake on the Suiren docks > the Froggle Light Contract tutorial
## > talk to the Lantern Keeper, ride a mount, look around Suiren > the Hollows > "The road north is open".
## Names (Jerome): the hero is Zeke or Mika by default; Ren leads the Hollows (Dec 23: the faction's name in every world); its masked foot soldiers are Hollows too.

const CROSSED_FLAG := "act1_crossed"  ## came through the Pale Keep into Hunto
const WOKE_FLAG := "act1_woke"  ## saw the wake-up on the docks
const FROGGLE_FLAG := "act1_froggle"  ## the Froggle Light Contract tutorial is done
const TALKED_FLAG := "act1_talked"  ## spoke with the Lantern Keeper
const MOUNTED_FLAG := "act1_mounted"  ## called a mount once
const EXPLORED_FLAG := "act1_explored"  ## visited the three marked spots in Suiren
const HOLLOWS_FLAG := "act1_hollows_met"  ## fought the Hollow Binders, heard Ren's name: the road north is open
const SCENE2_FLAG := "act1_scene2_open"  ## kept from v0.5: set together with HOLLOWS_FLAG
const SKIPPED_FLAG := "act1_tutorial_skipped"  ## New Game > Skip the tutorial
const HOME_FLAG := "act1_home_done"  ## played the home town
const SPOT_PREFIX := "act1_spot_"
const CROSSING_VISIT := "crossing"  ## the Pale Keep visit after the night scene (data/dream_keep.json)
const SPOT_IDS := ["bridge", "house", "dojo"]
const TUTORIAL_SPECIES := "froggle"
const FOX_FLAG := "act1_fox_gift"  ## v0.6.1: Suzu gave you the Fox Kit (after the Froggle contract)
const FOX_SPECIES := "foxkit"  ## v0.6.1: no longer a starter on the story path; a gift from Suzu
const HOME_SCENE := "res://scenes/story/home_town.tscn"
const LOGIN_SCENE := "res://scenes/story/login_night.tscn"

## The Suiren chain, in the order the goal line shows it (mirrors data/story/act1.json "suiren_chain").
const STEPS := [
	{"id": "froggle", "goal": "Make a Light Contract with the Froggle on the docks", "short": "Contract the Froggle"},
	{"id": "talk", "goal": "Talk to the Lantern Keeper on the docks", "short": "Talk to the Lantern Keeper"},
	{"id": "mount", "goal": "Call a mount: hold M (or tap M)", "short": "Call a mount (M)"},
	{"id": "explore", "goal": "Look around Suiren: visit the three lantern marks", "short": "Look around Suiren"},
	{"id": "hollows", "goal": "Something is wrong at the edge of town. Go and see", "short": "Go to the edge of town"},
]

const TICKET_BEAT := "lantern_hall"  ## the Ren beat that hands over Ren's lantern (flag act1_ren_lantern_hall)
const KEEPER_NAME := "LANTERN KEEPER"
const UNLOCK_TITLE := "THE ROAD NORTH IS OPEN"


# ---------- the opening (text from data/story/act1.json) ----------

## The light cutscene's lines (plain strings).
static func light_lines() -> Array:
	return StoryScript.opening("light").get("lines", [])


static func light_title() -> String:
	return String(StoryScript.opening("light").get("title", "THE SPARK"))


## The heading over each "choose yourself" step: pick | name | race | path | weapon | class.
static func choose_prompt(step: String) -> String:
	var p: Variant = StoryScript.opening("choose").get("prompt", {})
	return String((p as Dictionary).get(step, "")) if p is Dictionary else ""


static func choose_prompts() -> Dictionary:
	var p: Variant = StoryScript.opening("choose").get("prompt", {})
	return p if p is Dictionary else {}


static func wake_lines(hero_name: String) -> Array:
	return StoryScript.fill_lines(StoryScript.opening("wake").get("lines", []), hero_name)


## Seconds the light cutscene takes if you only watch (typewriter + hold per line).
static func light_seconds(char_time: float, hold: float) -> float:
	var chars := 0
	for l in light_lines():
		chars += String(l).length()
	return chars * char_time + light_lines().size() * hold


# ---------- the Froggle tutorial ----------

static func tutorial() -> Dictionary:
	return StoryScript.section("tutorial")


## The tutorial step for what is true right now: approach > weaken > offer > confirm > done.
static func tutorial_step(has_froggle: bool, near: bool, downed: bool, panel_open: bool) -> String:
	if has_froggle:
		return "done"
	if panel_open:
		return "confirm"
	if downed:
		return "offer"
	return "weaken" if near else "approach"


## The prompt for a tutorial step, worded for the touch buttons or for keys and pad.
static func tutorial_prompt(step: String, touch: bool) -> String:
	for s in tutorial().get("steps", []):
		if s is Dictionary and String(s.get("id", "")) == step:
			return String(s.get("touch" if touch else "keys", ""))
	return ""


static func tutorial_step_index(step: String) -> int:
	var steps: Array = tutorial().get("steps", [])
	for i in steps.size():
		if String((steps[i] as Dictionary).get("id", "")) == step:
			return i
	return -1


# ---------- the Suiren chain ----------

static func spot_flag(id: String) -> String:
	return SPOT_PREFIX + id


static func spots() -> Array:
	return StoryScript.section("suiren_chain").get("spots", [])


static func spots_seen(flags: PackedStringArray) -> int:
	var n := 0
	for id in SPOT_IDS:
		if flags.has(spot_flag(id)):
			n += 1
	return n


## `_contracts` and `_dojos` are kept for v0.5 callers; the v0.6 chain reads flags only.
static func step_done(id: String, flags: PackedStringArray, _contracts: int = 0, _dojos: PackedStringArray = PackedStringArray()) -> bool:
	match id:
		"froggle":
			return flags.has(FROGGLE_FLAG)
		"talk":
			return flags.has(TALKED_FLAG)
		"mount":
			return flags.has(MOUNTED_FLAG)
		"explore":
			return flags.has(EXPLORED_FLAG) or spots_seen(flags) >= SPOT_IDS.size()
		"hollows":
			return flags.has(HOLLOWS_FLAG)
	return false


## The first unfinished step id, or "" when the whole chain is done. The Hollows only come after the rest.
static func current(flags: PackedStringArray, contracts: int = 0, dojos: PackedStringArray = PackedStringArray()) -> String:
	for s in STEPS:
		if not step_done(String(s["id"]), flags, contracts, dojos):
			return String(s["id"])
	return ""


static func done_count(flags: PackedStringArray, contracts: int = 0, dojos: PackedStringArray = PackedStringArray()) -> int:
	var n := 0
	for s in STEPS:
		if step_done(String(s["id"]), flags, contracts, dojos):
			n += 1
	return n


static func step(id: String) -> Dictionary:
	for s in STEPS:
		if s["id"] == id:
			return s
	return {}


## The HUD goal line: "GOAL 4/5  Look around Suiren 2/3", or "" once the road north is open.
static func goal_line(flags: PackedStringArray, contracts: int = 0, dojos: PackedStringArray = PackedStringArray()) -> String:
	if flags.has(HOLLOWS_FLAG):
		return ""
	var cur := current(flags, contracts, dojos)
	if cur == "":
		return ""
	var txt := String(step(cur)["short"])
	if cur == "explore":
		txt += " %d/%d" % [spots_seen(flags), SPOT_IDS.size()]
	return "GOAL %d/%d  %s" % [done_count(flags, contracts, dojos) + 1, STEPS.size(), txt]


## True once every step before the Hollows is done: the Binders appear at the edge of town.
static func hollows_ready(flags: PackedStringArray) -> bool:
	return current(flags) == "hollows"


## What the Lantern Keeper says now: the full welcome the first time, then a hint for the current goal.
static func keeper_lines(flags: PackedStringArray, contracts: int, dojos: PackedStringArray, hero_name: String) -> Array:
	var chain := StoryScript.section("suiren_chain")
	if not flags.has(TALKED_FLAG):
		return StoryScript.fill_lines(chain.get("keeper_first", []), hero_name)
	var tmp := flags.duplicate()
	var cur := current(tmp, contracts, dojos)
	var hints: Dictionary = chain.get("keeper_hint", {})
	return [[KEEPER_NAME, StoryScript.fill(String(hints.get(cur, hints.get("", ""))), hero_name)]]


static func hollows() -> Dictionary:
	return StoryScript.section("hollows")


static func unlock_body() -> String:
	return String(hollows().get("road_open_body", ""))


## Flags a run starts with when the tutorial is skipped (New Game > Skip the tutorial, and the quick-start hooks):
## you are already on the docks with Froggle contracted.
static func skip_flags() -> PackedStringArray:
	return PackedStringArray([SKIPPED_FLAG, HOME_FLAG, CROSSED_FLAG, WOKE_FLAG, FROGGLE_FLAG, FOX_FLAG])


## SKIP TUTORIAL (title row, home town button): the whole Suiren chain counts as done and the road north is
## open (act1_hollows_met). SCENE2_FLAG is left out on purpose: StoryDirector shows the road-open card once on the
## docks (it names the Hollows and Ren for a player who skipped the run-in) and saves.
static func skip_tutorial_flags() -> PackedStringArray:
	var out := skip_flags()
	out.append_array(PackedStringArray([TALKED_FLAG, MOUNTED_FLAG, EXPLORED_FLAG, HOLLOWS_FLAG]))
	for id in SPOT_IDS:
		out.append(spot_flag(id))
	return out


## `flags` plus skip_tutorial_flags() (no duplicates). Pure.
static func with_tutorial_skipped(flags: PackedStringArray) -> PackedStringArray:
	var out := flags.duplicate()
	for f in skip_tutorial_flags():
		if not out.has(f):
			out.append(f)
	return out


# ---------- v0.6 hooks for other farms ----------

## True once the road out of Suiren is open (after the Hollows run-in; v0.5 saves with scene 2 open count too).
static func road_open(flags: PackedStringArray) -> bool:
	return flags.has(HOLLOWS_FLAG) or flags.has(SCENE2_FLAG)


## True until the Froggle Light Contract tutorial is done. Other farms hold back packs, random dreams and hints.
static func in_tutorial(flags: PackedStringArray) -> bool:
	return not flags.has(FROGGLE_FLAG)


## Old saves (v0.5 and before have no "hero_name" key) start after the tutorial: they get skip_flags(), and a save
## that had already opened scene 2 also gets the rest of the Suiren chain with the road open. Pure: returns the
## new flag list; the caller adds Froggle to the party if `has_froggle` is false (old saves have it as a starter).
static func migrate_flags(flags: PackedStringArray, _has_froggle: bool, is_old: bool) -> PackedStringArray:
	var out := flags.duplicate()
	if not is_old:
		return out
	var add := Array(skip_flags())
	if flags.has(SCENE2_FLAG) or flags.has(HOLLOWS_FLAG):
		add.append_array([TALKED_FLAG, MOUNTED_FLAG, EXPLORED_FLAG, HOLLOWS_FLAG, SCENE2_FLAG])
	for f in add:
		if not out.has(f):
			out.append(f)
	return out


## The Scroll's Journey tab rows ({text, sub}) for the Act 1 story: the Suiren chain, then the road north.
static func journey_rows(flags: PackedStringArray, dojos: PackedStringArray) -> Array:
	if not road_open(flags):
		var cur := current(flags)
		var done: PackedStringArray = []
		for st in STEPS:
			if step_done(String(st["id"]), flags):
				done.append(String(st["short"]).get_slice(" (", 0))
		return [{"text": "Act 1: The Spark  -  Waking in Suiren", "sub": "Goal: " + String(step(cur).get("goal", ""))},
			{"text": "Steps done  %d / %d" % [done.size(), STEPS.size()], "sub": ", ".join(done) if not done.is_empty() else "None yet"}]
	var rows: Array = [{"text": "Act 1: The Spark  -  The road north", "sub": String(hollows().get("road_open_body", ""))}]
	var next := {}
	for d in StoryScript.dojos():
		if d is Dictionary and not dojos.has(String(d.get("id", ""))):
			next = d
			break
	if next.is_empty():
		# Ren's lantern is handed over in the Lantern Hall (ren beat lantern_hall), after Ren's barge
		if flags.has(StoryScript.ren_flag(TICKET_BEAT)):
			rows.append({"text": "All four Hunto seals", "sub": "You hold Ren's lantern. Lyra will send you on to Hoshirai."})
		else:
			rows.append({"text": "All four Hunto seals", "sub": "Someone in the Lantern Hall in " + StoryScript.town_name("town_10") + " owes you the truth."})
	else:
		rows.append({"text": "Next seal: " + String(next.get("name", "")), "sub": "In " + StoryScript.town_name(String(next.get("town", ""))) + ". Seals %d / 4" % mini(dojos.size(), 4)})
	return rows


## v06-story: Story beats that pay team XP once (Game.award_story_xp): the first contract, the Hollows, town arrivals,
## Ren's beats and dojo wins. Tutorial sub-steps do not.
static func pays_xp(f: String) -> bool:
	return f == StoryAct1.FROGGLE_FLAG or f == StoryAct1.HOLLOWS_FLAG or f.begins_with(StoryScript.arrival_flag("")) \
		or f.begins_with(StoryScript.ren_flag("")) or f.begins_with(StoryScript.dojo_flag("", "post"))


# ---------- v0.6 per-town goal line ----------

const TICKET_DREAM := "act_close"  ## the Pale Keep visit after Ren's lantern (data/dream_keep.json)

## The towns of a region in regions.json order (Hunto by default).
static func town_order(region_id := "hunto") -> Array:
	return Regions.get_region(region_id).get("towns", [])


## The built dojo in a town (regions.json), or {}.
static func town_dojo(area_id: String, region_id := "hunto") -> Dictionary:
	for d in Regions.dojos(region_id):
		if d is Dictionary and String(d.get("town", "")) == area_id and String(d.get("status", "")) == "built":
			return d
	return {}


## The town the "Head on" goal points to from an area: the next town in regions.json order; for a road
## (road_<a>_<b>) the town at its far end (b). "" past the last town.
static func next_town(area_id: String, region_id := "hunto") -> String:
	var order := town_order(region_id)
	if area_id.begins_with("road_"):
		var parts := area_id.split("_")
		var b := int(parts[parts.size() - 1]) if parts.size() >= 3 else 0
		return String(order[b - 1]) if b >= 1 and b <= order.size() else ""
	var i := order.find(area_id)
	return String(order[i + 1]) if i >= 0 and i + 1 < order.size() else ""


## The goal text (no "GOAL" prefix) for an area other than Suiren-before-the-Hollows. Pure. In order:
##   1. a Ren beat waiting in this town (act1.json ren entry with requires_flag met, not played): its "goal"
##      (lantern_hall: "Visit the Lantern Hall");
##   2. the town's optional act1.json "goal" string ({town} filled), which overrides the derived lines below;
##   3. an unbeaten built dojo here (regions.json): "Find the dojo in <town>" until its pre lines have played,
##      then "Beat the <dojo name>";
##   4. after the ticket in the last town: "Rest: the Pale Keep is calling" until act_close is seen;
##   5. "Head on to <next town>" (regions.json order); "" when there is nowhere left to go.
static func town_goal(area_id: String, flags: PackedStringArray, dojos: PackedStringArray, dream_seen: PackedStringArray = PackedStringArray()) -> String:
	for r in StoryScript.ren_appearances():
		if not (r is Dictionary) or String(r.get("town", "")) != area_id:
			continue
		var need := String(r.get("requires_flag", ""))
		var rid := String(r.get("id", ""))
		if need != "" and rid != "" and flags.has(need) and not flags.has(StoryScript.ren_flag(rid)):
			return String(r.get("goal", "Find out what waits in " + StoryScript.town_name(area_id)))
	var tname := StoryScript.town_name(area_id)
	var over := String(StoryScript.town(area_id).get("goal", ""))
	if over != "":
		return StoryScript.fill(over, "", tname)
	var dj := town_dojo(area_id)
	if not dj.is_empty() and not dojos.has(String(dj.get("id", ""))):
		if flags.has(StoryScript.dojo_flag(String(dj["id"]), "pre")):
			return "Beat the " + String(dj.get("name", "dojo"))
		return "Find the dojo in " + tname
	if flags.has(StoryScript.ren_flag(TICKET_BEAT)) and not dream_seen.has(TICKET_DREAM):
		return "Rest: the Pale Keep is calling"
	var nxt := next_town(area_id)
	return ("Head on to " + StoryScript.town_name(nxt)) if nxt != "" else ""


## The HUD goal line for the area the hero is in. Suiren shows the tutorial chain (goal_line) until the Hollows;
## every other area (and Suiren after the Hollows) shows town_goal: "GOAL  Beat the Frost Mist Temple". Pure.
static func area_goal_line(area_id: String, flags: PackedStringArray, contracts: int = 0, dojos: PackedStringArray = PackedStringArray(), dream_seen: PackedStringArray = PackedStringArray()) -> String:
	if area_id == "suiren" or area_id == "":
		var chain := goal_line(flags, contracts, dojos)
		if chain != "":
			return chain
		if not road_open(flags):
			return ""
	var g := town_goal("suiren" if area_id == "" else area_id, flags, dojos, dream_seen)
	return ("GOAL  " + g) if g != "" else ""
