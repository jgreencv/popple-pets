class_name SheetLoader
extends RefCounted
## Builds SpriteFrames from sprite sheets + JSON, and picks direction animations.
##
## Sheet JSON layouts understood:
##   * v4 production (sprites/v4): anims "walk_se" etc., frames[] rects, "mirror" {"w": "e", ...}
##   * prescale_sprites.py (attack rows): anims "attack" etc., frames[] rects
##   * Phaser lane: anims "idle-left" etc., grid "columns" + per-anim "grid_frames" (no frames[]), index = row * columns + col
## Several sheets can be merged into one SpriteFrames (e.g. v4 movement + attack row). Each sheet has its
## own cell and anchor; AtlasTexture.margin shifts every frame so all anchors land on one common anchor.
## Use with an AnimatedSprite2D: centered = false, offset = -anchor (apply_to does this).

static var _cache: Dictionary = {}

const LONG := {"s": "down", "se": "downright", "e": "right", "ne": "upright", "n": "up", "nw": "upleft", "w": "left", "sw": "downleft"}
const FOUR := {"s": "down", "se": "right", "e": "right", "ne": "right", "n": "up", "nw": "left", "w": "left", "sw": "left"}
## Non-directional attack rows drawn facing left (Phaser lane trainer); everything else faces right.
const FACES_LEFT := ["strike", "gust"]


static func _read_meta(png_path: String) -> Dictionary:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(png_path.get_basename() + ".json"))
	var frames: Array = meta.get("frames", [])
	# Phaser-lane sheets give only "grid_frames" (row * columns + col) per anim
	for an in meta["anims"]:
		var a: Dictionary = meta["anims"][an]
		if not a.has("frames") and a.has("grid_frames"):
			a["frames"] = a["grid_frames"]
			frames = []
	if frames.is_empty():
		var cols := int(meta.get("cols", meta.get("columns", 8)))
		var cw := int(meta["cell"][0])
		var ch := int(meta["cell"][1])
		var max_index := 0
		for an in meta["anims"]:
			for idx in meta["anims"][an]["frames"]:
				max_index = maxi(max_index, int(idx))
		for i in max_index + 1:
			frames.append({"x": (i % cols) * cw, "y": (i / cols) * ch, "w": cw, "h": ch})
		meta["frames"] = frames
	return meta


## Loads one or more sheets into a single SpriteFrames. Returns {frames, anchor, cell, mirror, metas}.
static func load_sheets(paths: Array) -> Dictionary:
	var key := ",".join(paths)
	if _cache.has(key):
		return _cache[key]
	var metas: Array = []
	var anchor := Vector2.ZERO
	var bottom := 0.0
	for p in paths:
		var m := _read_meta(p)
		metas.append(m)
		anchor.x = maxf(anchor.x, float(m["anchor"][0]))
		anchor.y = maxf(anchor.y, float(m["anchor"][1]))
		bottom = maxf(bottom, float(m["cell"][1]) - float(m["anchor"][1]))
	var sf := SpriteFrames.new()
	sf.remove_animation(&"default")
	var mirror: Dictionary = {}
	var events: Dictionary = {}  ## anim name -> the sheet's gameplay hints (v5: hit_frame, iframes, release_frame)
	for i in paths.size():
		var m: Dictionary = metas[i]
		var tex: Texture2D = load(paths[i])
		var shift := anchor - Vector2(m["anchor"][0], m["anchor"][1])
		mirror.merge(m.get("mirror", {}))
		var frames: Array = m["frames"]
		for anim_name in m["anims"]:
			if sf.has_animation(anim_name):
				continue
			var a: Dictionary = m["anims"][anim_name]
			if a.get("events") is Dictionary:
				events[String(anim_name)] = a["events"]
			sf.add_animation(anim_name)
			sf.set_animation_speed(anim_name, float(a["fps"]))
			sf.set_animation_loop(anim_name, bool(a.get("loop", true)))
			for idx in a["frames"]:
				var f: Dictionary = frames[int(idx)]
				var at := AtlasTexture.new()
				at.atlas = tex
				at.region = Rect2(f["x"], f["y"], f["w"], f["h"])
				# pad so the frame's anchor sits on the common anchor; width padded symmetrically so flip_h keeps the feet
				at.margin = Rect2(shift.x, shift.y, shift.x * 2.0, shift.y + maxf(0.0, bottom - (float(m["cell"][1]) - float(m["anchor"][1]))))
				sf.add_frame(anim_name, at)
	var out := {"frames": sf, "anchor": anchor, "mirror": mirror, "metas": metas, "events": events,
		"cell": Vector2(metas[0]["cell"][0], metas[0]["cell"][1]), "meta": metas[0]}
	_cache[key] = out
	return out


static func load_sheet(png_path: String) -> Dictionary:
	return load_sheets([png_path])


## Node scale that draws a sheet at its native pixels: sheets made for the 960x540 base (v6 Popples and mounts,
## "native_resolution": [960, 540] in the JSON) draw at 0.5 in the game's 480x270 world units; older sheets at 1.
## v0.4 decision: v6 Popples draw at native pixels (crisp, the art lane's size ratio to the v5 hero) rather than
## being scaled up to the v4 world size. POPPLE_SCALE_OVERRIDE > 0 would force another node scale for them.
const POPPLE_SCALE_OVERRIDE := 0.0


static func sheet_scale(meta: Dictionary) -> float:
	var nr: Variant = meta.get("native_resolution")
	if nr is Array and (nr as Array).size() >= 1 and float(nr[0]) >= 960.0:
		return POPPLE_SCALE_OVERRIDE if POPPLE_SCALE_OVERRIDE > 0.0 else 0.5
	return 1.0


static func apply_to(sprite: AnimatedSprite2D, paths: Variant) -> Dictionary:
	var list: Array = paths if paths is Array else [paths]
	var d := load_sheets(list)
	sprite.sprite_frames = d["frames"]
	var k := sheet_scale(d["meta"])
	sprite.scale = Vector2(k, k)
	sprite.centered = false
	sprite.offset = -d["anchor"]
	sprite.set_meta(&"mirror", d["mirror"])
	sprite.set_meta(&"events", d["events"])
	return d


## The sheet's gameplay hint `key` for the animation the sprite is playing now (or `fallback`).
static func event(sprite: AnimatedSprite2D, key: String, fallback: Variant) -> Variant:
	var ev: Dictionary = sprite.get_meta(&"events", {})
	var a: Variant = ev.get(String(sprite.animation))
	return (a as Dictionary).get(key, fallback) if a is Dictionary else fallback


## 8-way compass name of a screen-space vector (y down): s, se, e, ne, n, nw, w, sw.
static func dir8(v: Vector2) -> String:
	var a := wrapf(rad_to_deg(v.angle()), 0.0, 360.0)
	var names := ["e", "se", "s", "sw", "w", "nw", "n", "ne"]
	return names[int(round(a / 45.0)) % 8]


## Finds the animation for `base` facing `d` (8-way) and returns [name, flip_h], or ["", false].
static func resolve(sf: SpriteFrames, mirror: Dictionary, base: String, d: String) -> Array:
	var tries: Array = [d]
	# popple v4 sheets only draw s / e / n (+ w mirrored): fold diagonals onto the sides
	if d in ["se", "ne"]:
		tries.append("e")
	elif d in ["sw", "nw"]:
		tries.append("w")
	for t in tries:
		if sf.has_animation(base + "_" + t):
			return [base + "_" + t, false]
		if mirror.has(t) and sf.has_animation(base + "_" + String(mirror[t])):
			return [base + "_" + String(mirror[t]), true]
	if sf.has_animation(base + "-" + String(LONG[d])):
		return [base + "-" + String(LONG[d]), false]
	if sf.has_animation(base + "-" + String(FOUR[d])):
		return [base + "-" + String(FOUR[d]), false]
	if sf.has_animation(base):
		var left := d in ["w", "sw", "nw"]
		return [base, left != (base in FACES_LEFT)]
	return ["", false]


## Plays the first base in `bases` that exists for direction `d`. Returns true if something played.
static func play_dir(sprite: AnimatedSprite2D, bases: Array, d: String, restart: bool = false) -> bool:
	var mirror: Dictionary = sprite.get_meta(&"mirror", {})
	for b in bases:
		var r := resolve(sprite.sprite_frames, mirror, String(b), d)
		if r[0] != "":
			sprite.flip_h = r[1]
			if restart or sprite.animation != StringName(r[0]) or not sprite.is_playing():
				sprite.play(StringName(r[0]))
			return true
	return false


## The movement anim base a sheet uses (walk / trot / hop / lope / swim / crawl / fly).
static func move_base(sf: SpriteFrames) -> String:
	for b in ["walk", "trot", "hop", "lope", "swim", "crawl", "fly"]:
		for n in sf.get_animation_names():
			if String(n).begins_with(b):
				return b
	return "idle"


## A texture of the first idle frame cropped around the head/body, for the turn bar.
static func portrait(paths: Variant, height_px: int) -> Texture2D:
	var list: Array = paths if paths is Array else [paths]
	var d := load_sheets(list)
	var meta: Dictionary = d["metas"][0]
	var anim := ""
	for cand in ["idle_s", "idle-left", "idle", "walk-down"]:
		if meta["anims"].has(cand):
			anim = cand
			break
	if anim == "":
		anim = String(meta["anims"].keys()[0])
	var f: Dictionary = meta["frames"][int(meta["anims"][anim]["frames"][0])]
	var ax := float(meta["anchor"][0])
	var ay := float(meta["anchor"][1])
	var k := 1.0 / sheet_scale(meta)  # sheet pixels per world unit
	var h := minf(20.0, float(height_px) + 1.0) * k
	var top := clampf(ay - (height_px + 1.0) * k, 0.0, float(meta["cell"][1]) - h)
	var at := AtlasTexture.new()
	at.atlas = load(list[0])
	at.region = Rect2(f["x"] + ax - 11.0 * k, f["y"] + top, 22.0 * k, h)
	at.set_meta(&"px_scale", 1.0 / k)
	return at


## World-unit size to draw a portrait at (native pixels for 960x540 sheets).
static func portrait_size(tex: Texture2D) -> Vector2:
	return tex.get_size() * float(tex.get_meta(&"px_scale", 1.0))
