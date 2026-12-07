extends RefCounted
## v0.6 live combat, hero side (pure logic: scripts/core/action_kit.gd + data/action_kits.json).
## Plug-in for tests/core/test_core.gd: run(t) where t.check(cond, msg) is test_core's helper.


func run(t) -> void:
	print("v0.6 live combat: hero")
	var sm := ActionKit.kit_for("sword_master_sword", "slash")
	var df := ActionKit.kit_for("swordsman", "slash")
	t.check(ActionKit.step_count(sm) == 3, "SM sword kit has 3 chain steps")
	t.check(ActionKit.kit_for("no_such_class", "slash") == df and ActionKit.step_count(df) == 3, "unknown slash class falls back to default_slash")
	t.check(ActionKit.kit_for("sword_master_sword", "orb").is_empty() and ActionKit.kit_for("light_bearer", "orb").is_empty(), "orb classes get no kit (old attack)")
	# chain step selection and wrap
	t.check(ActionKit.next_step(sm, -1, true) == 0 and ActionKit.next_step(sm, 0, true) == 1 and ActionKit.next_step(sm, 1, true) == 2, "chain 1 > 2 > 3")
	t.check(ActionKit.next_step(sm, 2, true) == 0, "chain wraps after step 3")
	t.check(ActionKit.next_step(sm, 1, false) == 0, "a dead chain restarts at step 1")
	var s1 := ActionKit.step(sm, 0)
	var s2 := ActionKit.step(sm, 1)
	var s3 := ActionKit.step(sm, 2)
	t.check(float(s1["lunge_px"]) == 8.0 and float(s2["lunge_px"]) == 10.0 and float(s3["lunge_px"]) == 16.0, "SM lunges 8 / 10 / 16 px")
	t.check(float(s1["power"]) < float(s2["power"]) and float(s2["power"]) < float(s3["power"]) and is_equal_approx(float(s3["power"]), 1.5), "later steps hit harder (x1.0 / 1.1 / 1.5)")
	t.check(bool(s3["launch"]) and String(s3["hit_stop"]) == "heavy" and float(s3["kick_px"]) == 3.0, "step 3 launches, heavy stop, 3 px kick")
	t.check(float(ActionKit.step(df, 0)["lunge_px"]) == 6.0, "default_slash = today + 6 px lunge")
	# timings and cancel predicates (boy v5: slash1/2 5f@14 hit 2, rising 6f@14 hit 3)
	var t1 := ActionKit.timings(s1, 14.0, 5, 2)
	var t2 := ActionKit.timings(s2, 14.0, 5, 2)
	var t3 := ActionKit.timings(s3, 14.0, 6, 3)
	t.check(not ActionKit.can_dodge(t1, 0.05) and ActionKit.can_dodge(t1, 0.06), "dodge cancels from 0.06 s")
	t.check(not ActionKit.can_chain(t1, 0.2) and ActionKit.can_chain(t1, 0.21), "chain from 0.21 s")
	t.check(not ActionKit.can_move(t1, 0.27) and ActionKit.can_move(t1, 0.29), "walking cancels the recovery from 0.28 s")
	t.check(is_equal_approx(float(t1["skill_t"]), float(t1["hit_t"])) and not ActionKit.can_skill(t1, float(t1["hit_t"]) - 0.01) and ActionKit.can_skill(t1, float(t1["hit_t"])), "skills cancel from the hit frame")
	t.check(ActionKit.in_hit_window(t1, float(t1["hit_t"]) + 0.001) and not ActionKit.in_hit_window(t1, 0.0), "hit window on the hit frames")
	var mashed := float(t1["chain_t"]) + float(t2["chain_t"]) + float(t3["length"])
	t.check(mashed < 0.8 and mashed > 0.6, "mashed chain ~0.75 s (got %.3f)" % mashed)
	var dt1 := ActionKit.timings(ActionKit.step(df, 0), 14.0, 5, 2)
	t.check(is_equal_approx(float(dt1["chain_t"]), 5.0 / 14.0) and is_equal_approx(float(dt1["dodge_t"]), 0.18), "default_slash keeps today's timings")
	# expiring buffer
	var b := ActionKit.Buffer.new(0.2)
	t.check(not b.alive(0.0), "empty buffer")
	b.press(1.0)
	t.check(b.alive(1.19) and not b.alive(1.21), "buffer expires after 0.2 s")
	t.check(b.take(1.1) and not b.alive(1.1), "take consumes the press")
	b.press(2.0)
	t.check(not b.take(2.5), "an expired press is not taken")
	# lunge curve: the per-frame steps add up to the table value
	for st in [s1, s2, s3]:
		var sum := 0.0
		var prev := 0.0
		var integ := 0.0
		var tt := 0.0
		var dt := 1.0 / 60.0
		while tt < 0.6:
			tt += dt
			var o := ActionKit.lunge_offset(st, tt)
			sum += o - prev
			prev = o
		var k := 0.0
		while k < 0.6:
			integ += ActionKit.lunge_speed(st, k + 0.0005) * 0.001
			k += 0.001
		t.check(is_equal_approx(sum, float(st["lunge_px"])) and absf(integ - float(st["lunge_px"])) < 0.1,
			"lunge integral = %.0f px (steps %.3f, speed %.3f)" % [float(st["lunge_px"]), sum, integ])
	t.check(ActionKit.lunge_offset(s1, 0.0) == 0.0 and ActionKit.lunge_speed(s1, 0.5) == 0.0, "lunge starts after its delay and stops")
	# aim assist clamp
	var aim := Vector2.RIGHT
	var r1 := ActionKit.assist_dir(aim, Vector2(30, 30), 25.0, 48.0, 70.0)
	t.check(is_equal_approx(rad_to_deg(aim.angle_to(r1)), 25.0), "assist turns at most 25 deg (target at 45)")
	var r2 := ActionKit.assist_dir(aim, Vector2(30, 5), 25.0, 48.0, 70.0)
	t.check(absf(r2.angle_to(Vector2(30, 5))) < 0.001, "a target inside the clamp is aimed at exactly")
	t.check(ActionKit.assist_dir(aim, Vector2(0, 30), 25.0, 48.0, 70.0) == aim, "no assist outside the cone")
	t.check(ActionKit.assist_dir(aim, Vector2(60, 0), 25.0, 48.0, 70.0) == aim, "no assist beyond reach")
	t.check(is_equal_approx(rad_to_deg(aim.angle_to(ActionKit.assist_dir(aim, Vector2(30, 30), 40.0, 48.0, 70.0))), 40.0), "touch assist turns further (40 deg)")
	t.check(ActionKit.pick_target(aim, [Vector2(40, 0), Vector2(20, 5), Vector2(-10, 0), Vector2(100, 0)], 48.0, 70.0) == 1, "assist picks the nearest foe in the cone")
	t.check(ActionKit.pick_target(aim, [Vector2(-10, 0)], 48.0, 70.0) == -1, "nothing behind is picked")
	t.check(ActionKit.lunge_toward(16.0, 20.0, 11.0) == 9.0 and ActionKit.lunge_toward(16.0, 8.0, 11.0) == 0.0 and ActionKit.lunge_toward(8.0, 40.0, 11.0) == 8.0, "the lunge stops short of the target")
