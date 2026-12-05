class_name TownBeats
extends RefCounted
## v0.6 story: light story through the ten Hunto towns (act1.json towns / dojos / ren). Pure lookups; the scenes
## play the lines. Each area of the environment farm calls ONE line on load:
##   StoryDirector.attach(self, hero, "kirimori", spawn)   # plays the arrival beat once, shows the goal line
## The dojo farm calls, before the master fight and after a win:
##   TownBeats.play_dojo(self, "tide", "pre", cb)   /   TownBeats.play_dojo(self, "tide", "post", cb)
## (each plays once per save and sets act1_dojo_pre_<id> / act1_dojo_post_<id>; dojo 4's post adds Ren's barge beat).


## The arrival lines for a town if they have not played yet, else []. Suiren's arrival is the wake-up instead.
static func pending_arrival(area_id: String, flags: PackedStringArray, hero_name: String, display := "") -> Array:
	if area_id == "" or area_id == "suiren" or StoryScript.town(area_id).is_empty():
		return []
	if flags.has(StoryScript.arrival_flag(area_id)):
		return []
	return StoryScript.town_arrival(area_id, hero_name, display)


## The next Ren beat that plays by itself in this town: an entry in act1.json "ren" with `town` == area_id and a
## `requires_flag` that is set, not played yet (act1_ren_<id>). Returns {"id", "lines"} or {}.
## v0.6 uses it for `lantern_hall` (town_10, after act1_ren_lantern_barge): the skyship ticket.
static func pending_ren(area_id: String, flags: PackedStringArray, hero_name: String, popple := "your Popple") -> Dictionary:
	for r in StoryScript.ren_appearances():
		if not (r is Dictionary) or String(r.get("town", "")) != area_id:
			continue
		var need := String(r.get("requires_flag", ""))
		var id := String(r.get("id", ""))
		if need == "" or id == "" or not flags.has(need) or flags.has(StoryScript.ren_flag(id)):
			continue
		return {"id": id, "lines": StoryScript.ren_lines(id, hero_name, popple)}
	return {}


## The dojo lines for `which` ("pre" / "post") if not seen yet; dojo 4's post lines end with Ren on the barge.
static func pending_dojo(dojo_id: String, which: String, flags: PackedStringArray, hero_name: String, popple := "your Popple") -> Array:
	if flags.has(StoryScript.dojo_flag(dojo_id, which)):
		return []
	var lines := StoryScript.dojo_lines(dojo_id, which, hero_name)
	if dojo_id == "lantern_river" and which == "post" and not flags.has(StoryScript.ren_flag("lantern_barge")):
		lines.append_array(StoryScript.ren_lines("lantern_barge", hero_name, popple))
	return lines


## Plays a dojo beat once (StoryTalk on `host`), sets its flags, then calls `done` (also right away if seen).
## Reads the Game autoload through the tree so this file also loads in the headless core tests.
static func play_dojo(host: Node, dojo_id: String, which: String, done: Callable = Callable()) -> void:
	var g: Node = host.get_node("/root/Game")
	var flags: PackedStringArray = g.get("flags")
	var party: Object = g.get("party")
	var lead: Object = party.call(&"lead") if party != null else null
	var pname: String = String(lead.call(&"display_name")) if lead != null else "your Popple"
	var lines := pending_dojo(dojo_id, which, flags, String(g.call(&"hero_name")), pname)
	for f in [StoryScript.dojo_flag(dojo_id, which), StoryScript.ren_flag("lantern_barge") if dojo_id == "lantern_river" and which == "post" else ""]:
		if f != "" and not flags.has(f):
			flags.append(f)
	g.set("flags", flags)
	if which == "post" and g.has_method(&"award_story_xp"):  # v06-story: a dojo win's story beat pays once
		g.call(&"award_story_xp", -1, StoryScript.dojo_flag(dojo_id, which))
	if lines.is_empty():
		if done.is_valid():
			done.call()
		return
	(load("res://scripts/story/story_talk.gd") as GDScript).call(&"play", host, lines, done)  # loaded late: the core tests run without autoloads
