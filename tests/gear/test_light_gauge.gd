extends SceneTree
## Headless checks for LightGauge and matching-set Resonance.
## Run: godot --headless --path . --script res://tests/gear/test_light_gauge.gd

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		printerr("  FAIL ", msg)


func _init() -> void:
	print("light gauge tests")
	var g := LightGauge.new()
	check(g.add("kill") == 0.0, "plain kills give no Light")
	g.add("player_move"); g.add("popple_move"); g.add("chain_link")
	check(g.value > 0 and not g.full(), "chain moves build Light")
	check(not g.spend(), "Divinity waits for a full gauge")
	for i in 10:
		g.add("finisher")
	check(g.full() and g.value == LightGauge.cap(), "the gauge fills and stops at the cap")
	check(g.spend() and g.value == 0.0, "casting Divinity empties it")

	var bag := {"root_amber": 10, "glow_moss": 10, "lantern_silk": 10, "star_flake": 2}
	var arm := ResonanceGear.forge("lillyflower_armband", bag)
	check(arm.get("set", "") == "lillyflower", "Popple Lillyflower pieces belong to the set")
	var master := {"weapon": ResonanceGear.set_piece("lillyflower", "weapon", "master", "gusther"),
		"necklace": ResonanceGear.set_piece("lillyflower", "necklace", "master", "radium")}
	var one_piece := {"weapon": ResonanceGear.set_piece("lillyflower", "weapon", "master", "gusther")}
	check(ResonanceGear.matching_popples(master, [{"armband": arm}, {}]) == 1, "one Popple wears the same set")
	check(ResonanceGear.resonance_mult(master, [{"armband": arm}]) > 1.0, "matching sets raise Resonance")
	check(ResonanceGear.resonance_mult(one_piece, [{"armband": arm}]) == 1.0, "the master needs 2 pieces to match")
	var g2 := LightGauge.new()
	g2.mult = ResonanceGear.resonance_mult(master, [{"armband": arm}])
	check(g2.add("chain_link") > LightGauge.new().add("chain_link"), "matching sets fill the gauge faster")
	print("light gauge: %s" % ("all pass" if failures == 0 else "%d failures" % failures))
	quit(1 if failures else 0)
