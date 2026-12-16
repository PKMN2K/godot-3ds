extends RefCounted
## Handheld-style controls without any dependency on a second viewport.
const DIRECTIONS := ["left", "right", "up", "down"]


static func install() -> void:
	var bindings := {
		"left": [KEY_LEFT, KEY_A, JOY_BUTTON_DPAD_LEFT],
		"right": [KEY_RIGHT, KEY_D, JOY_BUTTON_DPAD_RIGHT],
		"up": [KEY_UP, KEY_W, JOY_BUTTON_DPAD_UP],
		"down": [KEY_DOWN, KEY_S, JOY_BUTTON_DPAD_DOWN],
		"accept": [KEY_ENTER, KEY_SPACE, KEY_Z, JOY_BUTTON_A],
		"back": [KEY_ESCAPE, KEY_X, KEY_BACKSPACE, JOY_BUTTON_B],
		"menu": [KEY_TAB, KEY_M, JOY_BUTTON_START, JOY_BUTTON_Y],
		"run": [KEY_SHIFT, JOY_BUTTON_X, JOY_BUTTON_LEFT_SHOULDER]
	}
	for action in bindings:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.35)
		for value in bindings[action]:
			if value < 32:
				var button := InputEventJoypadButton.new()
				button.button_index = value
				InputMap.action_add_event(action, button)
			else:
				var key := InputEventKey.new()
				key.physical_keycode = value
				InputMap.action_add_event(action, key)
		if action in DIRECTIONS:
			var axis := InputEventJoypadMotion.new()
			axis.axis = JOY_AXIS_LEFT_X if action in ["left", "right"] else JOY_AXIS_LEFT_Y
			axis.axis_value = -1.0 if action in ["up", "left"] else 1.0
			InputMap.action_add_event(action, axis)
