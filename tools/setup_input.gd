extends SceneTree
## Writes the input map into project.godot (keyboard + gamepad). Touch is handled by scenes/ui/touch_controls.tscn.
## Run: godot --headless --path . --script res://tools/setup_input.gd

func key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e

func pad_btn(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	return e

func pad_axis(a: JoyAxis, v: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = v
	return e

func _init() -> void:
	var map := {
		"move_up": [key(KEY_W), key(KEY_UP), pad_btn(JOY_BUTTON_DPAD_UP), pad_axis(JOY_AXIS_LEFT_Y, -1.0)],
		"move_down": [key(KEY_S), key(KEY_DOWN), pad_btn(JOY_BUTTON_DPAD_DOWN), pad_axis(JOY_AXIS_LEFT_Y, 1.0)],
		"move_left": [key(KEY_A), key(KEY_LEFT), pad_btn(JOY_BUTTON_DPAD_LEFT), pad_axis(JOY_AXIS_LEFT_X, -1.0)],
		"move_right": [key(KEY_D), key(KEY_RIGHT), pad_btn(JOY_BUTTON_DPAD_RIGHT), pad_axis(JOY_AXIS_LEFT_X, 1.0)],
		"run": [key(KEY_SHIFT), pad_btn(JOY_BUTTON_RIGHT_SHOULDER), pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)],
		"dodge": [key(KEY_C), key(KEY_K), pad_btn(JOY_BUTTON_B)],
		"attack": [key(KEY_SPACE), key(KEY_J), pad_btn(JOY_BUTTON_A)],
		"pets": [key(KEY_F), key(KEY_L), pad_btn(JOY_BUTTON_Y)],
		"confirm": [key(KEY_ENTER), key(KEY_SPACE), key(KEY_Z), pad_btn(JOY_BUTTON_A)],
		"cancel": [key(KEY_ESCAPE), key(KEY_X), key(KEY_BACKSPACE), pad_btn(JOY_BUTTON_B)],
		"pause": [key(KEY_P), pad_btn(JOY_BUTTON_START)],
	}
	for action in map:
		var events: Array = map[action]
		ProjectSettings.set_setting("input/" + action, {"deadzone": 0.3, "events": events})
	var err := ProjectSettings.save()
	print("input map saved: ", err == OK)
	quit()
