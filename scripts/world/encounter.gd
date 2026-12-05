class_name Encounter
extends Node
## v0.6 live combat: field encounters from data (data/combat_feel.json "encounters"): Hollow patrols, test packs,
## mixed fights. `Encounter.spawn(world, "hollow_patrol", pos) -> Array` places them; the story farm calls it for
## Hollow run-ins. Areas may mark a CombatSpace (a Marker2D in group "combat_space" with meta radius and
## encounter); `combat_space(world, near)` finds it, else the area default (Suiren's open plaza).
## As a node in the world it also gives a dev key: F9 = a Hollow patrol in front of the hero.

const DEV_KEY := KEY_F9


## Spawns encounter `id` around `pos` (Vector2.INF = the nearest CombatSpace). Returns the spawned enemies.
static func spawn(world: Node, id: String, pos: Vector2 = Vector2.INF) -> Array:
	var list: Variant = CombatFeel.section("encounters").get(id)
	if not (list is Array):
		push_warning("Encounter: unknown id %s" % id)
		return []
	var space := combat_space(world, pos if pos != Vector2.INF else _hero_pos(world))
	var center: Vector2 = pos if pos != Vector2.INF else space["pos"]
	var actors: Node = world.get_node_or_null("Actors")
	if actors == null:
		actors = world
	var tokens: Combo.Tokens = null
	var wild_n := 0
	for e in list:
		if String((e as Dictionary).get("kind", "")) == "wild":
			wild_n += 1
	if wild_n > 0:
		tokens = Combo.Tokens.new(int(CombatTuning.section("crowd").get("tokens", 2)))
	var out: Array = []
	var wi := 0
	for e in list:
		var d: Dictionary = e
		var off: Array = d.get("offset", [0, 0])
		var p := center + Vector2(float(off[0]), float(off[1]))
		if pos == Vector2.INF:
			p = clamp_to_space(p, space)
		match String(d.get("kind", "")):
			"grunt":
				var g := HollowGrunt.new()
				g.position = p
				actors.add_child(g)
				out.append(g)
			"wild":
				var w := WildPopple.new()
				w.species_id = StringName(String(d.get("species", "ripplet")))
				w.level = int(d.get("level", CombatTuning.section("crowd").get("level", 4)))
				w.position = p
				w.set_meta(&"home", p)
				w.pack_tokens = tokens
				w.pack_index = wi
				w.pack_size = wild_n
				wi += 1
				actors.add_child(w)
				out.append(w)
	print("[popple] encounter %s spawned %d" % [id, out.size()])
	return out


static func _hero_pos(world: Node) -> Vector2:
	var h: Variant = world.get("hero")
	return (h as Node2D).global_position if h is Node2D else Vector2.ZERO


## The CombatSpace nearest `near`: {pos, radius, encounter}. Falls back to the area default in the data.
static func combat_space(world: Node, near: Vector2) -> Dictionary:
	var best: Node2D = null
	var bd := 1e12
	if world.is_inside_tree():
		for m in world.get_tree().get_nodes_in_group(&"combat_space"):
			var n := m as Node2D
			if n and world.is_ancestor_of(n):
				var dd := n.global_position.distance_squared_to(near)
				if dd < bd:
					bd = dd
					best = n
	if best:
		return {"pos": best.global_position, "radius": float(best.get_meta(&"radius", 120.0)), "encounter": String(best.get_meta(&"encounter", ""))}
	var area := String(world.get_meta(&"area_id", "suiren"))
	var defs: Dictionary = CombatFeel.sub("combat_space", "default")
	var a: Array = defs.get(area, [1180, 700, 120])
	return {"pos": Vector2(float(a[0]), float(a[1])), "radius": float(a[2]), "encounter": ""}


static func clamp_to_space(p: Vector2, space: Dictionary) -> Vector2:
	var c: Vector2 = space["pos"]
	return c + (p - c).limit_length(float(space["radius"]))


## Spawns the encounter a CombatSpace asks for (its meta "encounter", else `fallback`) at its centre.
static func spawn_at_space(world: Node, near: Vector2, fallback: String = "hollow_patrol") -> Array:
	var sp := combat_space(world, near)
	var id: String = sp["encounter"] if String(sp["encounter"]) != "" else fallback
	return spawn(world, id, sp["pos"])


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.physical_keycode != DEV_KEY:
		return
	var w := get_parent()
	var h: Variant = w.get("hero")
	if not (h is Node2D):
		return
	var hero := h as Node2D
	var f: Vector2 = hero.get("facing") if hero.get("facing") is Vector2 else Vector2.RIGHT
	spawn(w, "hollow_patrol", hero.global_position + f.normalized() * 90.0)
	Events.toast.emit("DEV: a Hollow patrol!")
	get_viewport().set_input_as_handled()
