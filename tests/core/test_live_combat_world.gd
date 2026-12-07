extends RefCounted
## v0.6 live combat, the world reacting: pure rules (CombatFeel). Loaded by tests/core/test_core.gd when present:
##   run(t) with t = the test_core SceneTree (t.check(cond, msg)).


func run(t) -> void:
	print("live combat world tests")
	var cam := CombatFeel.section("camera")
	t.check(not cam.is_empty() and cam.has("default"), "combat_feel.json loads (camera.default)")
	# zoom clamp: landscape 480x270, portrait 270x480 (and a tall phone 270x585) inside Suiren 1920x1152
	var map := Vector2(1920, 1152)
	t.check(is_equal_approx(CombatFeel.clamp_zoom(0.6, Vector2(480, 270), map), 0.6), "landscape: 0.6 fits Suiren")
	t.check(is_equal_approx(CombatFeel.clamp_zoom(0.6, Vector2(270, 480), map), 0.6), "portrait: 0.6 fits Suiren")
	var small := Vector2(640, 400)
	var zl := CombatFeel.clamp_zoom(0.5, Vector2(480, 270), small)
	t.check(480.0 / zl <= small.x + 0.01 and 270.0 / zl <= small.y + 0.01, "landscape: view never exceeds a small map (z %.3f)" % zl)
	var zp := CombatFeel.clamp_zoom(0.5, Vector2(270, 585), small)
	t.check(270.0 / zp <= small.x + 0.01 and 585.0 / zp <= small.y + 0.01, "portrait: view never exceeds a small map (z %.3f)" % zp)
	t.check(is_equal_approx(CombatFeel.clamp_zoom(0.1, Vector2(480, 270), map, 0.4), 0.4), "min_zoom floor")
	t.check(is_equal_approx(CombatFeel.clamp_zoom(3.0, Vector2(480, 270), map, 0.4, 1.25), 1.25), "max_zoom cap")
	# override merge: default < area < meta
	var src := {"default": {"explore_zoom": 0.75, "combat_zoom": 0.6, "look_ahead": 24.0},
		"areas": {"cave": {"explore_zoom": 0.9, "combat_zoom": null}}}
	var p := CombatFeel.camera_params("cave", {"look_ahead": 10.0}, src)
	t.check(is_equal_approx(float(p["explore_zoom"]), 0.9), "area override replaces explore_zoom")
	t.check(is_equal_approx(float(p["combat_zoom"]), 0.6), "a null area value keeps the default")
	t.check(is_equal_approx(float(p["look_ahead"]), 10.0), "world meta overrides the area")
	t.check(is_equal_approx(float(CombatFeel.camera_params("nowhere", {}, src)["explore_zoom"]), 0.75), "unknown area = default")
	var dp := CombatFeel.camera_params("suiren")
	t.check(is_equal_approx(float(dp["explore_zoom"]), 0.75) and is_equal_approx(float(dp["combat_zoom"]), 0.45), "Suiren: explore 0.75, combat 0.45 (Jerome, Dec 6)")
	# engage ramp: 0.6 s out, 1.2 s back, calm-down 2.5 s
	var e := 0.0
	for i in 30:
		e = CombatFeel.engage_step(e, true, dp, 0.01)
	t.check(e > 0.45 and e < 0.55, "engage ramps out over 0.6 s (0.3 s -> %.2f)" % e)
	for i in 40:
		e = CombatFeel.engage_step(e, true, dp, 0.01)
	t.check(is_equal_approx(e, 1.0), "fully engaged after 0.6 s")
	for i in 60:
		e = CombatFeel.engage_step(e, false, dp, 0.01)
	t.check(e > 0.45 and e < 0.55, "eases back over 1.2 s (0.6 s -> %.2f)" % e)
	t.check(CombatFeel.engaged(2.4, dp) and not CombatFeel.engaged(2.6, dp), "calm-down 2.5 s after the last enemy / hit")
	t.check(is_equal_approx(CombatFeel.zoom_for(0.0, dp), 0.75) and is_equal_approx(CombatFeel.zoom_for(1.0, dp), 0.45), "zoom_for: explore at 0, combat 0.45 at 1")
	# big fights (Jerome, Dec 6: "Wider, pulls back for big fights"): 0.35 for 6+ enemies or a boss; phones keep 0.45
	t.check(is_equal_approx(CombatFeel.zoom_for(1.0, dp, 1.0), 0.35), "big fight pulls back to 0.35")
	t.check(is_equal_approx(CombatFeel.zoom_for(1.0, dp, 1.0, true), 0.45) and is_equal_approx(CombatFeel.zoom_for(1.0, dp, 0.0, true), 0.45), "phones: fight zoom never under 0.45")
	t.check(is_equal_approx(CombatFeel.zoom_for(0.0, dp, 1.0, true), 0.75), "phones: explore zoom unchanged")
	t.check(not CombatFeel.is_big_fight(5, false, dp) and CombatFeel.is_big_fight(6, false, dp) and CombatFeel.is_big_fight(1, true, dp), "big fight = 6+ threats or any boss")
	var bn := Node2D.new()
	t.check(not CombatFeel.is_boss(bn), "a plain enemy is not a boss")
	bn.set_meta(&"boss", true)
	t.check(CombatFeel.is_boss(bn), "meta boss marks a boss")
	bn.free()
	t.check(CombatFeel.look_ahead(Vector2(100, 0), Vector2.DOWN, dp).is_equal_approx(Vector2(24, 0)), "look-ahead 24 px in the move direction")
	var pull := CombatFeel.pull_toward(Vector2.ZERO, [Vector2(150, 0), Vector2(150, 0), Vector2(900, 0)], dp)
	t.check(pull.is_equal_approx(Vector2(48, 0)), "pull toward the near enemies' centroid, at most 48 px (%s)" % str(pull))
	t.check(CombatFeel.pull_toward(Vector2.ZERO, [Vector2(400, 0)], dp) == Vector2.ZERO, "no pull for enemies beyond 160 px")
	# telegraph phases and the >= 0.3 s rule
	var tg := CombatFeel.section("telegraph")
	var minw := CombatFeel.num(tg, "min_windup", 0.3)
	for k in ["wild_lunge", "grunt_cleave", "grunt_bind_shot"]:
		t.check(CombatFeel.num(tg[k], "windup", 0.0) >= minw, "%s wind-up >= %.2f s" % [k, minw])
	t.check(is_equal_approx(CombatFeel.num(tg["wild_lunge"], "windup", 0), 0.35) and is_equal_approx(CombatFeel.num(tg["wild_lunge"], "recovery", 0), 0.5), "wild lunge: 0.35 s wind-up, 0.5 s recovery")
	t.check(CombatFeel.phase(0.2, 0.35, 0.18, 0.5) == "windup", "phase windup")
	t.check(CombatFeel.phase(0.4, 0.35, 0.18, 0.5) == "active", "phase active (commit + dash)")
	t.check(CombatFeel.phase(0.6, 0.35, 0.18, 0.5) == "recovery", "phase recovery")
	t.check(CombatFeel.phase(1.1, 0.35, 0.18, 0.5) == "done", "phase done")
	t.check(is_equal_approx(CombatFeel.fill(0.175, 0.35), 0.5), "telegraph fill grows to the commit")
	# shapes: outside = never hit
	t.check(CombatFeel.in_fan(Vector2.ZERO, Vector2.RIGHT, 38, 110, Vector2(30, 5)), "fan contains a point in front")
	t.check(not CombatFeel.in_fan(Vector2.ZERO, Vector2.RIGHT, 38, 110, Vector2(-20, 0)), "fan excludes a point behind")
	t.check(not CombatFeel.in_fan(Vector2.ZERO, Vector2.RIGHT, 38, 110, Vector2(40, 0)), "fan excludes a point past the radius")
	t.check(CombatFeel.in_line(Vector2.ZERO, Vector2.DOWN, 150, 12, Vector2(4, 100)), "line contains a point on it")
	t.check(not CombatFeel.in_line(Vector2.ZERO, Vector2.DOWN, 150, 12, Vector2(7, 100)), "line excludes a point 7 px to the side")
	var dims := {"length": 40.0, "width": 12.0}
	var esc := CombatFeel.escape("line", Vector2.ZERO, Vector2.RIGHT, dims, Vector2(20, 2))
	t.check(not CombatFeel.in_shape("line", Vector2.ZERO, Vector2.RIGHT, dims, Vector2(20, 2) + esc), "escape takes a follower out of a line")
	var fesc := CombatFeel.escape("fan", Vector2.ZERO, Vector2.RIGHT, {"radius": 38.0, "angle": 110.0}, Vector2(10, 0))
	t.check(not CombatFeel.in_fan(Vector2.ZERO, Vector2.RIGHT, 38, 110, Vector2(10, 0) + fesc), "escape takes a follower out of a fan")
	# poise: every 2nd hit or any heavy hit
	t.check(not CombatFeel.poise_breaks(1, false, 2) and CombatFeel.poise_breaks(2, false, 2) and not CombatFeel.poise_breaks(3, false, 2) and CombatFeel.poise_breaks(4, false, 2), "poise breaks on every 2nd hit")
	t.check(CombatFeel.poise_breaks(1, true, 2), "a heavy hit always staggers")
	# reactions from hit_ctx (and fallbacks)
	var r0 := CombatFeel.reaction({}, "slash", 1.0)
	t.check(not r0["heavy"] and not r0["launch"] and is_equal_approx(float(r0["knock"]), 20.0) and int(r0["freeze"]) == 2, "no hit_ctx: today's slash knock, light")
	var r1 := CombatFeel.reaction({"step": 3, "heavy": true, "launch": true, "knock": 30.0, "stagger": 0.7, "dir": Vector2.RIGHT}, "slash", 1.5)
	t.check(r1["heavy"] and r1["launch"] and is_equal_approx(float(r1["knock"]), 30.0) and is_equal_approx(float(r1["stagger"]), 0.7) and int(r1["freeze"]) == 4, "hit_ctx: launch, knock 30, stagger 0.7, 4 freeze frames")
	t.check(CombatFeel.reaction({}, "slash", 1.6)["heavy"], "no hit_ctx: a x1.6 charged hit counts as heavy")
	t.check(is_equal_approx(CombatFeel.knock_speed(20.0, 500.0) ** 2 / 1000.0, 20.0), "knock speed travels the knock distance")
	t.check(CombatFeel.launch_height(0.25, 0.5, 16.0) > 15.9 and CombatFeel.launch_height(0.6, 0.5, 16.0) == 0.0, "launch arc peaks mid-way and lands")
	var rs := CombatFeel.React.new()
	rs.hit(r1, -1.0, true)
	var frames := 0
	while rs.freeze > 0 and frames < 10:
		rs.update(1.0 / 60.0, null)
		frames += 1
	t.check(frames == 4, "per-entity freeze lasts 4 frames on a heavy hit (%d)" % frames)
	t.check(rs.update(0.1, null), "AI stays idle while staggered / airborne")
	for i in 60:
		rs.update(1.0 / 60.0, null)
	t.check(not rs.busy(), "reaction ends")
	# assist cooldown by bond
	var a := CombatFeel.section("assist")
	var i0 := CombatFeel.assist_interval(0.0, a)
	var i20 := CombatFeel.assist_interval(20.0, a)
	var i100 := CombatFeel.assist_interval(100.0, a)
	t.check(i0 > i20 and i20 > i100, "assist: higher bond attacks more often (%.2f > %.2f > %.2f)" % [i0, i20, i100])
	t.check(is_equal_approx(i100, 2.0) and is_equal_approx(i0, 3.5), "assist: 2.5 s x1.4 at bond 0, x0.8 at bond 100")
	t.check(CombatFeel.num(a, "first_delay", 9.0) + CombatFeel.num(a, "stagger_per_follower", 9.0) < 3.0, "first two followers act within 3 s")
	# encounters
	var enc := CombatFeel.section("encounters")
	var grunts := 0
	for e2 in enc.get("hollow_patrol", []):
		if String(e2.get("kind", "")) == "grunt":
			grunts += 1
	t.check(grunts == 2, "hollow_patrol = 2 grunts")
	t.check(enc.has("test_pack") and enc.has("arena_mix"), "test_pack and arena_mix exist")
	var sheets: Array = CombatFeel.section("grunt").get("sheets", [])
	t.check(not sheets.is_empty() and ResourceLoader.exists(String(sheets[0])), "grunt stand-in sheet path is data and exists")
