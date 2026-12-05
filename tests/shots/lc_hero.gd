extends RefCounted
## v0.6 live combat, hero side: shots + timing checks for the Sword Master (sword) chain on the boy.
## Plug-in for tests/shots/shots.gd (scenarios lc_hero and lc_mobile): run(s), s = the shots SceneTree.
## Prints "[lc] ok ..." / "[lc] FAIL ..." lines; screenshots are lc-hero-*.png (lc-mobile-* in portrait touch).

var s
var hero: Node2D
var pre := "lc-hero-"
var fails := 0
var hits: Array = []


func ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
	print("[lc] ", "ok   " if cond else "FAIL ", msg)


## Press an action: a key press on desktop, a tap on the touch button in the mobile pass.
func act(a: StringName, hold := 0.06) -> void:
	if s.lc_mobile:
		var tl: Node = s.touch_layer()
		if tl:
			await s.tap(tl.call("button_pos", String(a)), hold)
			return
	await s.press(a, hold)


## Aim: hold a direction for a moment (keyboard) or set the stick (touch), then let go.
func aim(d: Vector2) -> void:
	if s.lc_mobile:
		hero.set("touch_vector", d * 0.5)
		await s.wait(0.05)
		hero.set("touch_vector", Vector2.ZERO)
		await s.process_frame
		return
	var a: StringName = &"move_right"
	if d.x < -0.5:
		a = &"move_left"
	elif d.y < -0.5:
		a = &"move_up"
	elif d.y > 0.5:
		a = &"move_down"
	await s.press(a, 0.03)


func st() -> String:
	return String(hero.call("action_state"))


func tt() -> float:
	return float(hero.get("_state_t"))


## Wait (frame by frame, max `limit` s) until cond() is true.
func until(cond: Callable, limit := 1.5) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		if cond.call():
			return true
		await s.process_frame
	return false


func reset_spot(p := Vector2(1180, 650)) -> void:
	hero.global_position = p
	hero.set("velocity", Vector2.ZERO)
	await s.wait(0.5)


func run(shots) -> void:
	s = shots
	pre = "lc-mobile-" if s.lc_mobile else "lc-hero-"
	var g: Node = s.game()
	g.create_character("boy", "hunfolk", "sword_master_sword")
	g.hero_level = 8
	g.world_pos = Vector2(1180, 650)
	g.has_world_pos = true
	await s.goto(g.WORLD_SCENE)
	await s.wait(0.6)
	s._hide_wilds()
	hero = s.hero_node()
	hero.landed_hit.connect(func(target: Node2D, info: Dictionary) -> void:
		hits.append(info)
		print("[lc] landed_hit step=%d heavy=%s launch=%s knock=%.0f stagger=%.2f dir=%s" % [int(info.get("step", 0)),
			str(info.get("heavy")), str(info.get("launch")), float(info.get("knock", 0.0)), float(info.get("stagger", 0.0)), str(info.get("dir"))]))
	ok(String(g.hero_class) == "sword_master_sword" and not (hero.get("kit") as Dictionary).is_empty(), "boy is a Sword Master (sword) with a kit")
	# ---- run start lean and run stop skid (HeroAnim) ----
	if not s.lc_mobile:
		await reset_spot(Vector2(1100, 650))
		Input.action_press(&"run")
		Input.action_press(&"move_right")
		await s.wait(0.06)
		await s.shot(pre + "run-start-lean")
		await s.wait(0.5)
		Input.action_release(&"move_right")
		Input.action_release(&"run")
		await s.wait(0.05)
		await s.shot(pre + "run-stop-skid")
		await s.wait(0.4)
	# ---- J-J-J mashed, facing E, N, S: three forward steps, a shot mid-lunge of each ----
	for dname in ["e", "n", "s"]:
		var d: Vector2 = {"e": Vector2.RIGHT, "n": Vector2.UP, "s": Vector2.DOWN}[dname]
		await reset_spot()
		await aim(d)
		await s.wait(0.25)
		var starts: Array = []
		var on_step := func(_k: String) -> void: starts.append(hero.global_position)  # emitted at each step start
		hero.attacked.connect(on_step)
		var t_start := 0.0
		var t_end := 0.0
		var mash := func() -> void:
			for i in 5:
				if s.lc_mobile:
					var tl: Node = s.touch_layer()
					await s.tap(tl.call("button_pos", "attack"), 0.04)
				else:
					await s.press(&"attack", 0.04)
				await s.wait(0.05)
		mash.call()
		var seen := 0
		var t0 := Time.get_ticks_msec()
		var shot_taken := {}
		while Time.get_ticks_msec() - t0 < 1600:
			var cs := int(hero.call("chain_step"))
			if cs > seen:
				seen = cs
				if cs == 1:
					t_start = float(hero.get("_now"))
			if cs > 0 and not shot_taken.has(cs) and tt() >= 0.07:
				shot_taken[cs] = true
				await s.shot("%schain-%s-step%d" % [pre, dname, cs])
				continue
			if seen >= 3 and cs != 3:
				t_end = float(hero.get("_now"))
				break
			await s.process_frame
		hero.attacked.disconnect(on_step)
		starts = starts.slice(0, 3)
		starts.append(hero.global_position)
		var dist: Array = []
		for i in range(1, starts.size()):
			var v: Vector2 = starts[i] - starts[i - 1]
			dist.append(snappedf(v.x if dname == "e" else v.y / 0.85, 0.1))
		print("[lc] chain %s steps=%d step travel=%s total %.3f s (game time)" % [dname, seen, str(dist), t_end - t_start])
		ok(seen == 3, "chain %s reaches step 3" % dname)
		if dist.size() >= 3:
			ok(absf(absf(dist[0]) - 8.0) < 0.6 and absf(absf(dist[1]) - 10.0) < 0.6 and absf(absf(dist[2]) - 16.0) < 0.6, "%s steps travel 8 / 10 / 16 px (ground plane)" % dname.to_upper())
		if dname == "e":
			ok(t_end > t_start and t_end - t_start < 0.8, "mashed chain under 0.8 s (%.3f s)" % (t_end - t_start))
		await s.wait(0.5)
	# ---- a single buffered press chains: press once during step 1 (before chain_from), step 2 follows ----
	await reset_spot()
	await act(&"attack", 0.04)
	await until(func() -> bool: return int(hero.call("chain_step")) == 1)
	await s.wait(0.08)
	await act(&"attack", 0.04)  # inside the buffer, before 0.21 s
	var chained := await until(func() -> bool: return int(hero.call("chain_step")) == 2, 0.6)
	ok(chained, "a press buffered during step 1 chains into step 2")
	await s.wait(0.6)
	# ---- dodge cancel from 0.06 s ----
	await reset_spot()
	await aim(Vector2.RIGHT)
	await act(&"attack", 0.04)
	await until(func() -> bool: return st() == "attack")
	var t_press := tt()
	act(&"dodge", 0.04)
	var t_cancel := [0.0]
	var watch := func() -> bool:
		if st() == "attack":
			t_cancel[0] = tt()
		return st() == "dodge"
	await until(watch, 0.4)
	print("[lc] dodge pressed at swing t=%.3f, roll began at swing t~%.3f -> %s" % [t_press, t_cancel[0], st()])
	ok(st() == "dodge" and t_cancel[0] < 0.12, "dodge cancels the swing from 0.06 s")
	await s.wait(0.05)
	await s.shot(pre + "dodge-cancel")
	await s.wait(0.6)
	# ---- walking cancels the recovery tail (step 3: rising) ----
	await reset_spot()
	var mash3 := func() -> void:
		for i in 3:
			await act(&"attack", 0.04)
			await s.wait(0.12)
	await mash3.call()
	await until(func() -> bool: return int(hero.call("chain_step")) == 3, 0.8)
	await until(func() -> bool: return tt() >= 0.2, 0.6)
	if s.lc_mobile:
		hero.set("touch_vector", Vector2(-0.6, 0))
	else:
		Input.action_press(&"move_left")
	var walked := await until(func() -> bool: return st() == "move", 0.4)
	var t_walk := tt()
	if s.lc_mobile:
		hero.set("touch_vector", Vector2.ZERO)
	else:
		Input.action_release(&"move_left")
	ok(walked, "walking cancels the step-3 recovery")
	await s.wait(0.4)
	# ---- skill cancels after the hit frame (Q Drawing Cut, E Iron Lunge, F Javelin Toss) ----
	for sk in [&"skill_1", &"skill_2", &"skill_3"]:
		await reset_spot()
		await aim(Vector2.RIGHT)
		await act(&"attack", 0.04)
		await until(func() -> bool: return int(hero.call("chain_step")) == 1)
		await until(func() -> bool: return tt() >= 0.13, 0.5)
		var t_sk := tt()
		await act(sk, 0.04)
		var left := await until(func() -> bool: return st() != "attack" and st() != "move", 0.3)
		print("[lc] %s pressed at swing t=%.3f -> state %s" % [sk, t_sk, st()])
		ok(left, "%s cancels the swing after its hit frame" % sk)
		if sk == &"skill_2":
			await s.wait(0.08)
			await s.shot(pre + "iron-lunge-ribbon")
		elif sk == &"skill_1":
			await s.wait(0.05)
			await s.shot(pre + "drawing-cut")
		else:
			await s.wait(0.12)
			await s.shot(pre + "javelin-toss")
		await s.wait(1.0)
	# ---- perfect dodge vs a wild lunge; never on a plain roll ----
	await reset_spot()
	var w: Node2D = await _wild_at(hero.global_position + Vector2(22, 0))
	var hp0 := int(hero.get("hp"))
	await aim(Vector2.RIGHT)
	_force_lunge(w)
	# with a telegraph, the read is: dodge on the commit flash at the end of the wind-up
	var windup := float(CombatFeel.sub("telegraph", "wild_lunge").get("windup", 0.0)) if w.has_method("_start_lunge") else 0.0
	if windup > 0.0:
		await until(func() -> bool: return float(w.get("_lunge_t")) >= windup - 0.04, windup + 0.3)
	await act(&"dodge", 0.04)
	var perfect := await until(func() -> bool: return bool(hero.get("_perfect_done")), 0.4)
	await s.shot(pre + "perfect-dodge")
	print("[lc] perfect=%s hp %d -> %d heavy_t=%.2f" % [str(perfect), hp0, int(hero.get("hp")), float(hero.get("_heavy_t"))])
	ok(perfect and int(hero.get("hp")) == hp0, "perfect dodge vs a wild lunge: no damage")
	ok(float(hero.get("_heavy_t")) > 0.0, "perfect dodge opens the heavy-hit window")
	await s.wait(0.4)
	# the reward: the next swing is a guaranteed heavy hit
	hits.clear()
	if is_instance_valid(w):
		w.global_position = hero.global_position + Vector2(18, 0)
		w.set("_lunge_t", -1.0)
		w.set("_lunge_cd", 3.0)
		await aim(Vector2.RIGHT)
		await act(&"attack", 0.04)
		await until(func() -> bool: return not hits.is_empty(), 0.6)
		await s.shot(pre + "heavy-reward-hit")
		ok(not hits.is_empty() and bool(hits[0].get("heavy")), "the swing after a perfect dodge lands heavy")
		await s.wait(0.6)
		if is_instance_valid(w):
			w.queue_free()
	# a plain roll with nothing near: no perfect dodge
	await reset_spot()
	await act(&"dodge", 0.04)
	await s.wait(0.5)
	ok(not bool(hero.get("_perfect_done")), "a plain roll is never a perfect dodge")
	# a late hit (after the window, in the roll's i-frames) is dodged but not perfect
	await reset_spot()
	var w2: Node2D = await _wild_at(hero.global_position + Vector2(40, 0))
	await aim(Vector2.RIGHT)
	await act(&"dodge", 0.04)
	await until(func() -> bool: return tt() >= 0.17, 0.4)
	_force_lunge(w2)
	await s.wait(0.3)
	ok(not bool(hero.get("_perfect_done")), "a hit after the 0.14 s window is not a perfect dodge")
	if is_instance_valid(w2):
		w2.queue_free()
	await s.wait(0.6)
	# ---- J-J-J on a wild: later steps hit harder (landed_hit info) ----
	await reset_spot()
	var w3: Node2D = await _wild_at(hero.global_position + Vector2(30, 4))
	w3.set("_lunge_cd", 9.0)
	w3.set("hp", 999)
	w3.set("max_hp", 999)
	hits.clear()
	await aim(Vector2.RIGHT)
	var mash2 := func() -> void:
		for i in 6:
			await act(&"attack", 0.04)
			await s.wait(0.06)
	mash2.call()
	var shot3 := false
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 1500:
		if not shot3 and int(hero.call("chain_step")) == 3 and tt() >= 0.12:
			shot3 = true
			await s.shot(pre + "chain-hit-step3")
		await s.process_frame
	var steps_hit: Array = []
	for h in hits:
		steps_hit.append(int(h["step"]))
	print("[lc] wild chain hits steps=%s" % str(steps_hit))
	ok(steps_hit.size() >= 2, "the chain lands on a wild (aim assist + lunge)")
	if hits.size() >= 3:
		ok(float(hits[2]["knock"]) > float(hits[0]["knock"]) and bool(hits[2]["launch"]), "step 3 knocks harder and launches")
	if is_instance_valid(w3):
		w3.queue_free()
	print("[lc] hero done, fails=%d" % fails)


func _wild_at(p: Vector2) -> Node2D:
	var sc: Node = s.current_scene
	var before: int = s.get_nodes_in_group(&"enemies").size()
	sc.call("_spawn_wild", &"ripplet", p)
	await s.process_frame
	await s.process_frame
	var best: Node2D = null
	for e in s.get_nodes_in_group(&"enemies"):
		var en := e as Node2D
		if en.global_position.distance_to(p) < 6.0:
			best = en
	if best:
		best.set("_lunge_cd", 5.0)
	print("[lc] wild spawned %s (%d -> %d enemies)" % [str(best != null), before, s.get_nodes_in_group(&"enemies").size()])
	return best


func _force_lunge(w: Node2D) -> void:
	if not is_instance_valid(w):
		return
	w.set("_lunge_cd", 5.0)
	if w.has_method("_start_lunge"):  # v0.6 world: telegraphed lunge (wind-up, then the dash)
		w.call("_start_lunge", hero.global_position - w.global_position)
		return
	w.set("_lunge_dir", (hero.global_position - w.global_position).normalized())
	w.set("_lunge_t", 0.0)
