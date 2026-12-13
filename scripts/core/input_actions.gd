class_name InputActions
extends RefCounted
## Registra ações de entrada padrão no InputMap sem precisar alterar project.godot.

static var _registered: bool = false


static func ensure_registered() -> void:
	if _registered:
		return
	_registered = true

	_bind_keys(&"move_forward", [KEY_W, KEY_UP])
	_bind_keys(&"move_back", [KEY_S, KEY_DOWN])
	_bind_keys(&"move_left", [KEY_A, KEY_LEFT])
	_bind_keys(&"move_right", [KEY_D, KEY_RIGHT])
	_bind_keys(&"sprint", [KEY_SHIFT])
	_bind_keys(&"jump", [KEY_SPACE])
	_bind_keys(&"brake", [KEY_SPACE])
	_bind_keys(&"interact", [KEY_E])
	_bind_keys(&"toggle_camera", [KEY_V])
	_bind_keys(&"toggle_phone", [KEY_TAB])
	_bind_keys(&"camp_menu", [KEY_B])
	_bind_keys(&"bike_bell", [KEY_H])
	_bind_keys(&"toggle_headlight", [KEY_L, KEY_F])
	_bind_keys(&"rotate_left", [KEY_Q])
	_bind_keys(&"rotate_right", [KEY_R])
	_bind_keys(&"cancel", [KEY_ESCAPE])


static func _bind_keys(action_name: StringName, keys: Array[int]) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for k: int in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k as Key
		if not InputMap.action_has_event(action_name, ev):
			InputMap.action_add_event(action_name, ev)
