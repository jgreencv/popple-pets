extends RefCounted
## v0.6.1 patch, live combat lane: the dash key (DashSlot) and the calm Popple's choice (CalmChoice).
## Loaded by tests/core/test_core.gd: run(t) with t = the test_core SceneTree (t.check(cond, msg)).

const CLASSES := ["swordsman", "wizard", "sword_master_sword", "sword_master_spear", "sword_master_bow", "light_bearer",
	"beast_tamer", "blade_master", "lumen_lancer", "brawler", "archer", "reedlancer", "storm_caller", "wave_duelist",
	"saddle_knight", "banner_knight", "ferrywright", "ink_sage", "lantern_warden", "spring_monk", "tender", "tinker"]


func run(t) -> void:
	print("live combat v0.6.1 tests (dash key, calm choice)")
	# --- every class has a dash on its own key ---
	t.check(InputMap.has_action(DashSlot.ACTION), "input action dash_skill exists")
	var on_r := false
	for ev in InputMap.action_get_events(DashSlot.ACTION):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_R:
			on_r = true
	t.check(on_r, "dash_skill is on R")
	t.check(SkillDB.get_skill(&"quick_dash") != null, "the shared Quick Dash exists")
	for cls in CLASSES:
		if RaceClassDB.cls(cls) == null:
			continue
		var sd := DashSlot.dash_skill(cls)
		t.check(sd != null and DashSlot.is_move(sd), "%s has a dash (%s)" % [cls, sd.id if sd else &"none"])
		var slots := DashSlot.slot_skills(cls, SkillProgress.learned(cls, 1))
		t.check(not slots.has(DashSlot.dash_id(cls)), "%s: the dash is not a Q / E / F skill" % cls)
	t.check(DashSlot.dash_id("blade_master") == &"bm_red_line", "Blade Master's dash = Red Line (was its E)")
	t.check(DashSlot.dash_id("sword_master_sword") == &"sm_sword_iron_lunge", "Sword Master (sword) dash = Iron Lunge")
	# --- the cooldown shortens with level, with a floor ---
	t.check(is_equal_approx(DashSlot.level_mult(1), 1.0), "level 1: full dash cooldown")
	t.check(DashSlot.level_mult(2) < DashSlot.level_mult(1), "one level up: a quicker dash cooldown")
	var mono := true
	for lv in range(2, 71):
		if DashSlot.level_mult(lv) > DashSlot.level_mult(lv - 1):
			mono = false
	t.check(mono, "dash cooldown never grows with level")
	t.check(DashSlot.level_mult(70) >= CombatFeel.num(DashSlot.cfg(), "min_mult", 0.45) - 0.0001, "dash cooldown floor at Lv 70")
	t.check(is_equal_approx(DashSlot.cooldown(4.0, 1), 4.0) and DashSlot.cooldown(4.0, 30) < 4.0, "cooldown(4 s): 4 at Lv 1, less at Lv 30")
	# Game (E back to a class skill, old saves, level cooldown): tests/save/test_save.gd _v061_dash_tests
	# --- the calm Popple's choice ---
	var grace := CombatFeel.num(CalmChoice.cfg(), "finish_grace", 0.8)
	t.check(not CalmChoice.can_finish(0.1, false), "no finish in the grace (a combo in flight doesn't finish it)")
	t.check(CalmChoice.can_finish(grace + 0.01, false), "after the grace, an attack finishes it")
	t.check(not CalmChoice.can_finish(5.0, true), "no finish while the contract circle is drawn")
	var far := CombatFeel.num(CalmChoice.cfg(), "walk_away_px", 220.0) + 10.0
	t.check(is_equal_approx(CalmChoice.walk_step(0.9, 40.0, 0.1), 0.0), "close by: the walk-away timer resets")
	t.check(CalmChoice.walk_step(0.0, far, 0.5) > 0.0, "far: the walk-away timer runs")
	var wt := 0.0
	var steps := 0
	while wt >= 0.0 and steps < 100:
		wt = CalmChoice.walk_step(wt, far, 0.1)
		steps += 1
	t.check(wt < 0.0 and steps <= 16, "walking away for ~1.5 s lets it be (%d steps)" % steps)
