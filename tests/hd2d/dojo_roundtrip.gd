extends SceneTree
## First-hour demo check (Dec 23): Suiren -> Ironcrest Dojo hall 1 (played by the battle's own auto mode) -> back to
## Suiren with the hall counted. Run: godot --headless --path . -s res://tests/hd2d/dojo_roundtrip.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var look := HD2DLook.new()
	HD2DSave.write({"look": look.to_dict(), "area": "suiren", "at": [40.0, 0.5, 5.0], "tod": 0.35, "party": [],
		"home": [], "knowledge": {}, "contracted": [], "nation": true, "met_taiga": true,
		"story": {"froggle": true, "trials": 3, "foxkit": true, "halls": 0}})
	HD2DSave.battle = {"dojo": "ironcrest", "fight": "hall_1", "level": 5}
	change_scene_to_file("res://three_d/hd2d/turn/tb_battle.tscn")
	await process_frame
	await process_frame
	var b := current_scene
	if b and "auto" in b:
		b.auto = true
		b.in_formation = false
	var t := 0.0
	while t < 600.0:
		await create_timer(1.0).timeout
		t += 1.0
		if current_scene and String(current_scene.scene_file_path).ends_with("hd2d_slice.tscn"):
			break
		if current_scene and "auto" in current_scene:
			current_scene.auto = true
			current_scene.in_formation = false  # skip the formation key press
	await create_timer(3.0).timeout
	var d := HD2DSave.read()
	var halls := int((d.get("story", {}) as Dictionary).get("halls", -1))
	var back := current_scene != null and String(current_scene.scene_file_path).ends_with("hd2d_slice.tscn")
	print("Dojo round trip: back in Suiren %s, halls cleared %d, after %d s" % [back, halls, int(t)])
	quit(0 if back and halls == 1 else 1)
