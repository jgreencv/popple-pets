class_name StoryAct1
extends RefCounted
## v0.5 story play: Act 1, scenes 1-3 (Story Guide v0.1 beats 1, 4-5 and 10-12, cut down) and the Act 1 scene 1
## exit test in Suiren. Pure data and decisions, no nodes (tested in tests/core).
##
## Flow: New Game > intro (3 short scenes) > the Pale Keep, where Lyra guides "choose yourself" (hero, race,
## path, weapon) > the crossing > you wake on the Suiren docks > the scene 1 quest chain. Finishing it sets
## SCENE2_FLAG and shows the "Act 1, scene 2 unlocked" beat.
## Locked names (Jerome, Dec 4): Dora, Morae, Vax, Lyra, the Hollow Accord, the Pale Keep. Everything else here
## is original working text, inspiration only.

const CROSSED_FLAG := "act1_crossed"  ## made your self in the Pale Keep and crossed over
const WOKE_FLAG := "act1_woke"  ## saw the wake-up on the docks
const TALKED_FLAG := "act1_talked"  ## spoke with the Lantern Keeper
const MOUNTED_FLAG := "act1_mounted"  ## called a mount once
const SCENE2_FLAG := "act1_scene2_open"  ## the exit test: Act 1 scene 2 is unlocked
const CROSSING_VISIT := "crossing"  ## the Pale Keep visit that hosts character creation (data/dream_keep.json)

## The three opening scenes. Each line types out, holds, then moves on; a tap or key hurries it.
const INTRO := [
	{"id": "spark", "title": "I. THE SPARK", "lines": [
		"Before anything had a name, there was still water, and one small blue star.",
		"Every Popple begins like this: a spark of Essence, waiting to become something.",
		"Threads of light ran out from it, toward creatures not yet born and a town built on water.",
		"One of those sparks was you.",
	]},
	{"id": "everyday", "title": "II. THE EVERYDAY WORLD", "lines": [
		"You grew up somewhere ordinary: a harbour town of buses, phones and trade-wind rain.",
		"Five peoples share its streets. Hunfolk, Sagiri, Rillkin, Iwabe, Yomayu. Nobody here has any magic.",
		"And everyone, on the bus, at lunch, under the big tree, plays the same game: Popple Pets.",
	]},
	{"id": "night", "title": "III. THE NIGHT THE GAME PULLS YOU IN", "lines": [
		"Near midnight. Headset on. Your friends pop up in little windows on the title screen.",
		"\"Log in together.\" A blue star turns slowly on the screen.",
		"You never sign out. Somewhere past one, you fall asleep at the desk.",
		"The little blue star drifts out of the screen, and pulls you in after it.",
	]},
]

## Lyra's line over each step of "choose yourself" in the Pale Keep.
const GUIDE := {
	"pick": "LYRA: WHO LOOKS BACK FROM THE WATER?",
	"race": "LYRA: FIVE PEOPLES SHARE HUNTO. WHICH ARE YOU?",
	"path": "LYRA: THREE PATHS. YOU CAN GROW ALONG ANY OF THEM.",
	"weapon": "LYRA: PICK WHAT FEELS RIGHT IN YOUR HAND.",
	"class": "LYRA: THESE OPEN LATER. LOOK ALL YOU LIKE.",
}

## Act 1 scene 1, "Waking in Suiren": the exit test, in the order the goal line shows them.
const STEPS := [
	{"id": "talk", "goal": "Talk to the Lantern Keeper on the docks", "short": "Talk to the Lantern Keeper"},
	{"id": "contract", "goal": "Weaken a wild Popple, then offer a Light Contract", "short": "Make a Light Contract"},
	{"id": "mount", "goal": "Call a mount: hold M (or tap M)", "short": "Call a mount (M)"},
	{"id": "tide", "goal": "Clear the Tide Dojo, south across the bridge", "short": "Clear the Tide Dojo"},
]

## Waking on the Suiren docks after the crossing (board 13), once.
const WAKE := [
	["", "Mist on a canal dock. Lanterns, a red bridge, water lilies, and the smell of rain."],
	["", "Your friends are nowhere. But two small Popples are staring at you as if they already know you."],
	["", "A paper lantern bobs further along the dock. Someone is waiting there."],
]

## The Lantern Keeper (a Yomayu dock-keeper; a title, not a name, until Jerome names her).
const KEEPER_NAME := "LANTERN KEEPER"
const KEEPER_FIRST := [
	["LANTERN KEEPER", "You came down with the mist. I saw a light fall into the canal and thought: another one."],
	["LANTERN KEEPER", "I light the lanterns, and I help whoever washes up. So: welcome to Suiren, {hero}."],
	["LANTERN KEEPER", "The Popples are skittish lately. Weaken a wild one, then offer it a Light Contract. A promise, not a leash."],
	["LANTERN KEEPER", "Your stable Popples will carry you, too. Hold M to call one."],
	["LANTERN KEEPER", "And when you feel ready, the Tide Dojo is south across the bridge. Kaito will want to see you fight."],
]
const KEEPER_HINT := {
	"contract": "Wear a wild Popple down, then stand close and press Space (ACT) to offer the contract.",
	"mount": "Hold M and pick a mount. Akarima runs, Whalesy swims.",
	"tide": "The dojo gate glows south of here, across the bridge. Bring your best Popples.",
	"": "You've found your feet. The rest of Hunto is waiting, and so are your friends.",
}

const UNLOCK_TITLE := "ACT 1, SCENE 2 UNLOCKED"
const UNLOCK_BODY := "Waking in Suiren is done. Next: your first sleep in Suiren, and the Pale Keep. Coming in the next build."


static func step_done(id: String, flags: PackedStringArray, contracts: int, dojos: PackedStringArray) -> bool:
	match id:
		"talk":
			return flags.has(TALKED_FLAG)
		"contract":
			return contracts > 0
		"mount":
			return flags.has(MOUNTED_FLAG)
		"tide":
			return dojos.has("tide")
	return false


## The first unfinished step id, or "" when the whole chain is done. Steps can be finished in any order.
static func current(flags: PackedStringArray, contracts: int, dojos: PackedStringArray) -> String:
	for s in STEPS:
		if not step_done(String(s["id"]), flags, contracts, dojos):
			return String(s["id"])
	return ""


static func done_count(flags: PackedStringArray, contracts: int, dojos: PackedStringArray) -> int:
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


## The HUD goal line: "GOAL 2/4  Make a Light Contract", or "" once scene 2 is open.
static func goal_line(flags: PackedStringArray, contracts: int, dojos: PackedStringArray) -> String:
	if flags.has(SCENE2_FLAG):
		return ""
	var cur := current(flags, contracts, dojos)
	if cur == "":
		return ""
	return "GOAL %d/%d  %s" % [done_count(flags, contracts, dojos) + 1, STEPS.size(), step(cur)["short"]]


## True once every step is done and the unlock beat has not been shown yet.
static func should_unlock(flags: PackedStringArray, contracts: int, dojos: PackedStringArray) -> bool:
	return not flags.has(SCENE2_FLAG) and current(flags, contracts, dojos) == ""


## What the Lantern Keeper says now: the full welcome the first time, then a hint for the current goal.
static func keeper_lines(flags: PackedStringArray, contracts: int, dojos: PackedStringArray, hero_name: String) -> Array:
	var out: Array = []
	if not flags.has(TALKED_FLAG):
		for l in KEEPER_FIRST:
			out.append([l[0], String(l[1]).replace("{hero}", hero_name)])
		return out
	var cur := current(flags, contracts, dojos)
	out.append([KEEPER_NAME, String(KEEPER_HINT.get(cur, KEEPER_HINT[""]))])
	return out


static func intro_line_count() -> int:
	var n := 0
	for s in INTRO:
		n += (s["lines"] as Array).size()
	return n
