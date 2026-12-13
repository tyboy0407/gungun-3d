class_name InputSetup
extends RefCounted
## 以程式註冊所有輸入動作（PC 鍵鼠）。手機觸控由 TouchControls 直接觸發同名動作。


static func ensure() -> void:
	if InputMap.has_action("move_forward"):
		return
	_keys("move_forward", [KEY_W, KEY_UP])
	_keys("move_back", [KEY_S, KEY_DOWN])
	_keys("move_left", [KEY_A, KEY_LEFT])
	_keys("move_right", [KEY_D, KEY_RIGHT])
	_keys("jump", [KEY_SPACE])
	_keys("crouch", [KEY_CTRL, KEY_C])
	_keys("walk", [KEY_SHIFT])
	_keys("reload", [KEY_R])
	_keys("weapon_1", [KEY_1])
	_keys("weapon_2", [KEY_2])
	_keys("weapon_3", [KEY_3])
	_keys("weapon_4", [KEY_4])
	_keys("weapon_5", [KEY_5])
	_keys("bandage", [KEY_Q])
	_keys("interact", [KEY_E])
	_keys("flashlight", [KEY_F])
	_keys("silencer", [KEY_X])
	_keys("grenade", [KEY_G])
	_keys("grenade_next", [KEY_T])
	_keys("pause", [KEY_ESCAPE, KEY_P])
	_keys("fire", [])
	_keys("aim", [])
	_mouse("weapon_next", MOUSE_BUTTON_WHEEL_DOWN)
	_mouse("weapon_prev", MOUSE_BUTTON_WHEEL_UP)
	set_mouse_actions(true)


## 觸控模式下，系統會把觸控模擬成滑鼠左鍵；為避免「碰螢幕就開槍」，
## 進入觸控模式時要把滑鼠從 fire / aim 動作上移除。
static func set_mouse_actions(enabled: bool) -> void:
	var pairs := [["fire", MOUSE_BUTTON_LEFT], ["aim", MOUSE_BUTTON_RIGHT]]
	for pair in pairs:
		var action: String = pair[0]
		var button: int = pair[1]
		InputMap.action_erase_events(action)
		if enabled:
			var ev := InputEventMouseButton.new()
			ev.button_index = button as MouseButton
			InputMap.action_add_event(action, ev)
		Input.action_release(action)


static func release_all() -> void:
	for a in ["fire", "aim", "reload", "jump", "crouch", "walk", "bandage", "interact",
			"move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(a)


static func _keys(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for k in keys:
		var code: int = k
		var ev := InputEventKey.new()
		ev.physical_keycode = code as Key
		InputMap.action_add_event(action, ev)


static func _mouse(action: String, button: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	var ev := InputEventMouseButton.new()
	ev.button_index = button as MouseButton
	InputMap.action_add_event(action, ev)
