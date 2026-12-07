class_name SuirenSpots
extends Node2D
## v0.6 story: "look around Suiren". Three paper lanterns hung by the Lantern Keeper (act1.json suiren_chain.spots:
## the bridge, the Popple House, the dojo gate). Walking into one shows its name and line once and sets
## act1_spot_<id>; all three set act1_explored. The goal line shows 2/3. Positions come from the world's
## StoryMarkers/spot_<id> when the environment farm adds them, else from StoryDirector.FALLBACK.

const RANGE := 30.0

var director: StoryDirector
var hero: Node2D
var spots: Array = []  ## [{id, name, line, pos}]
var _t := 0.0


func setup(d: StoryDirector, h: Node2D, list: Array) -> void:
	director = d
	hero = h
	spots = list


func _ready() -> void:
	z_index = 4
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if hero == null or director == null or director.mode() != "":
		return
	for s in spots:
		var f := StoryAct1.spot_flag(String(s["id"]))
		if Game.flags.has(f):
			continue
		if hero.global_position.distance_to(s["pos"]) <= RANGE:
			visit(String(s["id"]))
			return


## Marks a spot as seen and shows its line. Public so the shots can drive it.
func visit(id: String) -> void:
	for s in spots:
		if String(s["id"]) != id:
			continue
		director.flag(StoryAct1.spot_flag(id))
		var seen := StoryAct1.spots_seen(Game.flags)
		if seen >= StoryAct1.SPOT_IDS.size():
			director.flag(StoryAct1.EXPLORED_FLAG)
		director.say([[String(s.get("name", "")), String(s.get("line", ""))]], func() -> void:
			Events.toast.emit("Lantern marks %d/%d" % [mini(seen, 3), StoryAct1.SPOT_IDS.size()]))
		return


func _draw() -> void:
	if not Game.flags.has(StoryAct1.TALKED_FLAG):
		return  # the Keeper hangs them when he tells you about them
	for s in spots:
		if Game.flags.has(StoryAct1.spot_flag(String(s["id"]))):
			continue
		var p: Vector2 = to_local(s["pos"])
		var bob := roundf(sin(_t * 2.4 + p.x) * 1.5)
		draw_circle(p, 16.0 + sin(_t * 3.0) * 1.5, Color("ffd27a", 0.10))
		draw_set_transform(p, 0, Vector2(1, 0.4))
		draw_circle(Vector2.ZERO, 10, Color("ffd27a", 0.22))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		draw_line(p, p + Vector2(0, -26), Color("3a2a2a"), 1.0)
		draw_line(p + Vector2(0, -26), p + Vector2(6, -26), Color("3a2a2a"), 1.0)
		var l := p + Vector2(6, -24 + bob)
		draw_rect(Rect2(l.x - 3, l.y, 7, 9), Color("ffb466"))
		draw_rect(Rect2(l.x - 3, l.y, 7, 1), Color("fff0c8"))
		draw_rect(Rect2(l.x - 3, l.y + 8, 7, 1), Color("b8443a"))
		draw_circle(l + Vector2(0.5, 4.5), 6.0, Color("ffe2a8", 0.18))
