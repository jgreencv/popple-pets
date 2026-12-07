extends Control
## Pixel world map prototype: the map UI, drawn at 640x360 so every icon and letter is a real pixel.
## Nodes (towns, dojos, harvest sites, storehouse, market, crane decks), worker and courier links,
## the waypoint route, compass letters, quest list, zoom ladder and a node card.

var main  ## world_map_proto.gd
var font: Font

const INK := Color("1c1424")
const INK_SOFT := Color(0.11, 0.08, 0.14, 0.72)
const GOLD := Color("ffd27a")
const GOLD_DK := Color("9a6a2a")
const CREAM := Color("fff4dc")
const FOGGED := Color("8f879c")
const TEAL := Color("7fe0d0")
const ELEMENT := {"fire": Color("ff7a4a"), "ice": Color("9fe2ff"), "lightning": Color("ffe25a"), "leaf": Color("8ee070"), "earth": Color("d0a060")}
const JOB := {"fishing": "fish", "reeds": "leaf", "tea": "leaf", "picking": "leaf", "foraging": "leaf", "insects": "leaf",
	"mining": "pick", "logging": "tree", "ice": "snow", "firing": "flame"}

## 5x5 glyphs ('#' = pixel)
const GLYPH := {
	"town": ["..#..", ".###.", "#####", ".#.#.", ".###."],
	"dojo": ["#####", ".#.#.", "#####", ".#.#.", ".#.#."],
	"fish": [".....", "#.##.", "#####", "#.##.", "....."],
	"leaf": ["...##", "..###", ".###.", "###..", "#...."],
	"pick": ["####.", "...#.", "..#.#", ".#...", "#...."],
	"tree": ["..#..", ".###.", "#####", "..#..", "..#.."],
	"snow": ["#.#.#", ".###.", "##.##", ".###.", "#.#.#"],
	"flame": ["..#..", ".##..", ".###.", "#####", ".###."],
	"house": ["..#..", ".###.", "#####", "#.#.#", "#####"],
	"coin": [".###.", "#.#.#", "#.###", "###.#", ".###."],
	"crane": ["#...#", ".#.#.", "..#..", "..#..", ".#..."],
	"unknown": [".###.", "#...#", "..##.", ".....", "..#.."],
}

const QUESTS := [
	["M4.6", "Your First Stall", "Hanyao"],
	["M4.5", "Storm Kiln Court", "Hanyao"],
	["S-4-a", "Cedar Crews", "Sugimine"],
	["PH-6", "The Stone Warden's Moss", "Hanyao"],
	["M3.4", "Shaft Nine (done)", "Kanaoka"],
]


func _ready() -> void:
	font = load("res://assets/fonts/px.fnt")
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func proj(pos: Array) -> Variant:
	var v := Vector3(pos[0], pos[1], pos[2])
	if main.cam.is_position_behind(v):
		return null
	var p: Vector2 = main.cam.unproject_position(v) * (size.x / float(main.LOW.x))
	return p.round()


func glyph(p: Vector2, name: String, col: Color) -> void:
	var g: Array = GLYPH[name]
	for y in 5:
		for x in 5:
			if g[y][x] == "#":
				draw_rect(Rect2(p + Vector2(x - 2, y - 2), Vector2.ONE), col)


func medallion(p: Vector2, r: int, fill: Color, rim: Color, gl: String, gl_col: Color) -> void:
	draw_circle(p, r + 1, INK)
	draw_circle(p, r, rim)
	draw_circle(p, r - 1, fill)
	if gl != "":
		glyph(p, gl, gl_col)


func text(p: Vector2, s: String, col: Color, outline := INK) -> void:
	for o in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(1, 1)]:
		draw_string(font, p + o, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, outline)
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col)


func text_w(s: String) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x


func _draw() -> void:
	if main == null or main.cam == null:
		return
	var z: float = main.zoom
	var nodes: Dictionary = main.nodes_by_id

	# --- links (worker = cream dashes, courier = teal dashes), only between known nodes
	if main.show_links and z < 0.9:
		for l in main.map.links:
			if l.kind == "road":
				continue
			if not (main.is_node_known(l.a) and main.is_node_known(l.b)):
				continue
			var a = proj(nodes[l.a].pos)
			var b = proj(nodes[l.b].pos)
			if a == null or b == null:
				continue
			if l.kind == "worker":
				if z > 0.62:
					continue
				draw_dashed_line(a, b, Color(CREAM, 0.85), 1.0, 2.0)
			else:
				draw_dashed_line(a, b, Color(TEAL, 0.9), 1.0, 4.0)

	# --- waypoint route: white-gold line along the real roads from the hero's town to the target
	if main.waypoint_id != "":
		_route()

	# --- nodes
	var label_jobs: Array = []
	for n in main.map.nodes:
		var p = proj(n.pos)
		if p == null or not Rect2(Vector2(-20, -20), size + Vector2(40, 40)).has_point(p):
			continue
		var known: bool = main.is_node_known(n.id)
		match n.kind:
			"town":
				if known:
					var hue_col := Color.from_hsv(float(n.hue) / 360.0, 0.55, 0.95)
					medallion(p, 6 if n.id == "hanyao" else 5, Color("2a2036"), GOLD, "town", hue_col)
					label_jobs.append([p + Vector2(-text_w(n.name) / 2.0, -9), n.name, CREAM])
					if z < 0.6:
						var lv := "Lv %d-%d" % [n.level[0], n.level[1]]
						label_jobs.append([p + Vector2(-text_w(lv) / 2.0, 16), lv, Color("e8d8ff")])
				else:
					medallion(p, 4, Color("3a3444"), FOGGED, "unknown", Color("c8c0d4"))
			"dojo":
				if known:
					var ec: Color = ELEMENT.get(n.element, GOLD)
					medallion(p, 5, Color("2a1820"), ec, "dojo", ec)
					if z < 0.6:
						label_jobs.append([p + Vector2(8, 3), n.name, ec.lerp(CREAM, 0.4)])
			"site":
				if known and z < 0.9:
					var r := 3 if z > 0.62 else 4
					medallion(p, r, Color("243424"), Color("b8e08a"), JOB.get(n.job, "leaf") if r >= 4 else "", Color("e8ffd0"))
					if z < 0.3:
						label_jobs.append([p + Vector2(6, 3), n.name, Color("d8f0c0")])
			"storehouse":
				if known and z < 0.9:
					medallion(p, 5, Color("302418"), GOLD, "house", GOLD)
					if z < 0.6:
						label_jobs.append([p + Vector2(8, 3), n.name, GOLD])
			"market":
				if known and z < 0.9:
					medallion(p, 5, Color("302418"), GOLD, "coin", GOLD)
					if z < 0.6:
						label_jobs.append([p + Vector2(8, 3), n.name, GOLD])
			"crane":
				if known and z < 0.5:
					medallion(p, 4, Color("18283a"), Color("9fd0ff"), "crane", Color("e0f0ff"))
			"road":
				if known and z > 0.25 and z < 0.62:
					label_jobs.append([p + Vector2(-text_w(n.name) / 2.0, 0), n.name, Color("f0e4c8", 0.9)])
	for lj in label_jobs:
		text(lj[0], lj[1], lj[2])

	# --- the hero marker and compass letters
	var pp: Vector3 = main.player.position
	var hp = proj([pp.x, pp.y, pp.z])
	if hp != null and z >= 0.3:
		draw_colored_polygon(PackedVector2Array([hp + Vector2(0, -6), hp + Vector2(4, 3), hp + Vector2(0, 1), hp + Vector2(-4, 3)]), CREAM)
		draw_polyline(PackedVector2Array([hp + Vector2(0, -6), hp + Vector2(4, 3), hp + Vector2(0, 1), hp + Vector2(-4, 3), hp + Vector2(0, -6)]), INK, 1.0)
	if z < 0.92:
		var rv = main.terrain_mat.get_shader_parameter("ring_radii")  # null on the first frame, before the main scene sets it
		var rr: float = (rv as Vector3).y if rv != null else 16.0
		for c in [["N", Vector3(0, 0, -1)], ["E", Vector3(1, 0, 0)], ["S", Vector3(0, 0, 1)], ["W", Vector3(-1, 0, 0)]]:
			var wp: Vector3 = pp + c[1] * rr * 1.9
			var q = proj([wp.x, main.ground_h(Vector2(wp.x, wp.z) / main.world_size * 100.0), wp.z])
			if q != null:
				text(q + Vector2(-2, -4), c[0], Color("f4f0ff"))
		# time of day, on the outer ring like the reference
		var sp: Vector3 = pp + Vector3(1, 0, 0.35).normalized() * rr * 1.9
		var sq = proj([sp.x, main.ground_h(Vector2(sp.x, sp.z) / main.world_size * 100.0), sp.z])
		if sq != null:
			draw_circle(sq, 4, Color("ffb040"))
			draw_circle(sq, 2, Color("fff0a0"))
			text(sq + Vector2(7, 3), "18:40 dusk", Color("ffe0b0"))

	_chrome()
	if main.tooltip_id != "":
		_card(main.tooltip_id)


func _route() -> void:
	var seq := ["suiren", "town_2", "kirimori", "town_4", "town_5", "town_6", "hanyao", "town_8", "town_9", "town_10"]
	var wn: Dictionary = main.nodes_by_id[main.waypoint_id]
	var target_town: String = wn.get("town", wn.id) if wn.kind != "town" else wn.id
	# nearest town to the hero
	var best := 0
	var bd := 1e9
	for i in seq.size():
		var tn: Dictionary = main.nodes_by_id[seq[i]]
		var d := Vector2(tn.map[0], tn.map[1]).distance_to(main.player_map)
		if d < bd:
			bd = d
			best = i
	var ti := seq.find(target_town)
	if ti < 0:
		return
	var pts: Array = []
	var pm: Vector2 = main.player_map
	pts.append(Vector2(pm.x, pm.y) / 100.0 * main.world_size)
	var lo: int = min(best, ti)
	var hi: int = max(best, ti)
	var paths: Dictionary = main.map.road_paths
	var legs: Array = []
	for i in range(lo, hi):
		var key := "road_%d_%d" % [i + 1, i + 2]
		var leg: Array = paths.get(key, [])
		legs.append(leg)
	if ti < best:
		legs.reverse()
		for k in legs.size():
			var l: Array = legs[k].duplicate()
			l.reverse()
			legs[k] = l
	for leg in legs:
		for q in leg:
			pts.append(Vector2(q[0], q[1]))
	pts.append(Vector2(wn.pos[0], wn.pos[2]))
	# skip leading road points behind the hero (hero stands on the road already)
	var line := PackedVector2Array()
	for q in pts:
		var y: float = main.ground_h(q / main.world_size * 100.0)
		var s = proj([q.x, y + 0.2, q.y])
		if s != null:
			line.append(s)
	if line.size() > 1:
		draw_polyline(line, Color(INK, 0.7), 3.0)
		draw_polyline(line, Color("fffaf0"), 1.0)


func _chrome() -> void:
	var z: float = main.zoom
	# top bar
	draw_rect(Rect2(0, 0, size.x, 13), INK_SOFT)
	text(Vector2(6, 10), "HUNTO", GOLD)
	text(Vector2(42, 10), "World Map", CREAM)
	var names := ["Street", "Region", "Overworld", "Cloud sea"]
	var zi := 0 if z < 0.3 else (1 if z < 0.7 else (2 if z < 0.95 else 3))
	text(Vector2(110, 10), "- " + names[zi], Color("d8ccf0"))
	var right := "Workers 5/7   Couriers 2   Petals 1,240"
	text(Vector2(size.x - text_w(right) - 8, 10), right, Color("f0e6d0"))

	# zoom ladder on the right edge
	var x := size.x - 12
	draw_rect(Rect2(x - 1, 40, 3, 100), INK_SOFT)
	for i in 4:
		var y := 40 + int([0.0, 0.5, 0.85, 1.0][i] * 100.0)
		draw_rect(Rect2(x - 3, y - 1, 7, 3), GOLD if i == zi else Color("6a6078"))
	var ky := 40 + z * 100.0
	draw_circle(Vector2(x + 0.5, ky), 3, CREAM)
	draw_circle(Vector2(x + 0.5, ky), 2, GOLD)

	# quest list (left), like the reference's filter list
	if main.show_quests and z > 0.25:
		draw_rect(Rect2(4, 18, 122, 14 + QUESTS.size() * 11), INK_SOFT)
		draw_rect(Rect2(4, 18, 122, 1), GOLD_DK)
		text(Vector2(9, 28), "Quests  Act 4", GOLD)
		for i in QUESTS.size():
			var q: Array = QUESTS[i]
			var y := 40 + i * 11
			draw_rect(Rect2(9, y - 6, 3, 3), GOLD if i == 0 else Color("b8a8d0"))
			text(Vector2(15, y), q[1], CREAM if i == 0 else Color("d8d0e8"))
	# legend (bottom-left)
	if z > 0.25 and z < 0.95:
		var lx := 6.0
		var ly := size.y - 9
		draw_rect(Rect2(0, size.y - 15, size.x, 15), INK_SOFT)
		for e in [["town", GOLD, "Town"], ["dojo", Color("ffe25a"), "Dojo"], ["leaf", Color("b8e08a"), "Harvest site"], ["coin", GOLD, "Market"], ["crane", Color("9fd0ff"), "Crane deck"]]:
			medallion(Vector2(lx + 5, ly - 2), 4, Color("2a2036"), e[1], e[0], e[1])
			text(Vector2(lx + 12, ly + 1), e[2], CREAM)
			lx += 20 + text_w(e[2])
		draw_dashed_line(Vector2(lx, ly - 2), Vector2(lx + 14, ly - 2), CREAM, 1.0, 2.0)
		text(Vector2(lx + 18, ly + 1), "Worker", CREAM)
		lx += 54
		draw_dashed_line(Vector2(lx, ly - 2), Vector2(lx + 14, ly - 2), TEAL, 1.0, 4.0)
		text(Vector2(lx + 18, ly + 1), "Courier", CREAM)
		lx += 58
		draw_rect(Rect2(lx, ly - 3, 14, 2), GOLD)
		text(Vector2(lx + 18, ly + 1), "Road", CREAM)


func _card(id: String) -> void:
	var n: Dictionary = main.nodes_by_id[id]
	var p = proj(n.pos)
	if p == null:
		return
	var lines := [
		[n.name + "  Lv %d-%d" % [n.level[0], n.level[1]], GOLD],
		["Storm Kiln Court  - lightning", ELEMENT.lightning],
		["Harvest Market  open", CREAM],
		["Sites  quarry, cedars, meadow, kiln", Color("d8f0c0")],
		["Workers here  3 / 7", Color("d8f0c0")],
		["Couriers  Nagawa, Ishikiri, Sagihara", TEAL],
	]
	var w := 0.0
	for l in lines:
		w = max(w, text_w(l[0]))
	var box := Rect2(p + Vector2(14, -30), Vector2(w + 12, lines.size() * 11 + 30))
	if box.end.x > size.x - 20:
		box.position.x = p.x - box.size.x - 14
	draw_rect(box.grow(1), INK)
	draw_rect(box, Color(0.13, 0.1, 0.17, 0.94))
	draw_rect(Rect2(box.position, Vector2(box.size.x, 1)), GOLD)
	for i in lines.size():
		text(box.position + Vector2(6, 11 + i * 11), lines[i][0], lines[i][1])
	var by: float = box.position.y + lines.size() * 11 + 8
	var bx: float = box.position.x + 6
	for b in ["Set route", "Send workers", "Crane"]:
		var bw := text_w(b) + 8
		draw_rect(Rect2(bx, by, bw, 13), Color("3a2c48"))
		draw_rect(Rect2(bx, by, bw, 1), GOLD_DK)
		text(Vector2(bx + 4, by + 10), b, CREAM)
		bx += bw + 4
	draw_line(p + Vector2(6, 0), Vector2(box.position.x if box.position.x > p.x else box.end.x, box.position.y + 8), Color(GOLD, 0.8), 1.0)
