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
	# v0.2 control scheme (Jerome): WASD move, Shift run, J attack, K dodge, Q/E/F skills, L send Popples,
	# Space interact/confirm, Tab Popple Scroll, I bag, Esc pause.
	var map := {
		"move_up": [key(KEY_W), key(KEY_UP), pad_btn(JOY_BUTTON_DPAD_UP), pad_axis(JOY_AXIS_LEFT_Y, -1.0)],
		"move_down": [key(KEY_S), key(KEY_DOWN), pad_btn(JOY_BUTTON_DPAD_DOWN), pad_axis(JOY_AXIS_LEFT_Y, 1.0)],
		"move_left": [key(KEY_A), key(KEY_LEFT), pad_btn(JOY_BUTTON_DPAD_LEFT), pad_axis(JOY_AXIS_LEFT_X, -1.0)],
		"move_right": [key(KEY_D), key(KEY_RIGHT), pad_btn(JOY_BUTTON_DPAD_RIGHT), pad_axis(JOY_AXIS_LEFT_X, 1.0)],
		"run": [key(KEY_SHIFT), pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)],
		"attack": [key(KEY_J), pad_btn(JOY_BUTTON_X)],
		"dodge": [key(KEY_K), pad_btn(JOY_BUTTON_B)],
		"skill_1": [key(KEY_Q), pad_btn(JOY_BUTTON_LEFT_SHOULDER)],
		"skill_2": [key(KEY_E), pad_btn(JOY_BUTTON_RIGHT_SHOULDER)],
		"skill_3": [key(KEY_F), pad_btn(JOY_BUTTON_Y)],
		"dash_skill": [key(KEY_R)],  # v0.6.1 live-combat: every class's dash on its own key
		"pets": [key(KEY_L), pad_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)],
		"interact": [key(KEY_SPACE), pad_btn(JOY_BUTTON_A)],
		"scroll": [key(KEY_TAB), pad_btn(JOY_BUTTON_BACK)],
		"bag": [key(KEY_I), pad_btn(JOY_BUTTON_RIGHT_STICK)],
		"confirm": [key(KEY_ENTER), key(KEY_KP_ENTER), key(KEY_SPACE), key(KEY_Z), pad_btn(JOY_BUTTON_A)],
		"cancel": [key(KEY_ESCAPE), key(KEY_X), key(KEY_BACKSPACE), pad_btn(JOY_BUTTON_B)],
		"pause": [key(KEY_ESCAPE), key(KEY_P), pad_btn(JOY_BUTTON_START)],
		"help": [key(KEY_H)],
		"mount": [key(KEY_M), pad_btn(JOY_BUTTON_LEFT_STICK)],
		"debug_pack": [key(KEY_F3)],
		"debug_level60": [key(KEY_F4)],
		"action_1": [key(KEY_1)],
		"action_2": [key(KEY_2)],
		"action_3": [key(KEY_3)],
		"action_4": [key(KEY_4)],
		"action_5": [key(KEY_5)],
	}
	for action in map:
		var events: Array = map[action]
		ProjectSettings.set_setting("input/" + action, {"deadzone": 0.3, "events": events})
	var err := ProjectSettings.save()
	print("input map saved: ", err == OK)
	quit()
