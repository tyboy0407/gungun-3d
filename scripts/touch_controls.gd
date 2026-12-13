class_name TouchControls
extends Control
## 手機觸控介面：左側浮動搖桿移動、右側滑動瞄準，加上射擊／開鏡／換彈／跳／蹲／繃帶／處決與切換武器按鈕。
## 搖桿輕推是慢走（沒有腳步聲），推到底才是跑步。
## 支援多點觸控；按住射擊鍵的同一根手指也能拖曳瞄準（方便壓槍）。

const JOY_RADIUS := 85.0

var game: Game
var player: Player
## 每滑動 1 像素轉動的弧度
var look_sens := 0.0052
## 除錯用：把滑鼠左鍵當成觸控（執行時加上 -- --touch）
var mouse_debug := false

var _buttons: Array[Dictionary] = []
var _roles: Dictionary = {}
var _joy_idx := -1
var _joy_origin := Vector2.ZERO
var _joy_vec := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	var w := size.x
	var h := size.y
	_buttons = [
		{"id": "fire", "pos": Vector2(w - 165, h - 170), "r": 70.0, "label": "射擊"},
		{"id": "aim", "pos": Vector2(w - 72, h - 315), "r": 44.0, "label": "開鏡"},
		{"id": "reload", "pos": Vector2(w - 305, h - 255), "r": 42.0, "label": "換彈"},
		{"id": "jump", "pos": Vector2(w - 320, h - 100), "r": 46.0, "label": "跳"},
		{"id": "crouch", "pos": Vector2(w - 62, h - 72), "r": 42.0, "label": "蹲"},
		{"id": "pause", "pos": Vector2(w - 46, 46), "r": 30.0, "label": "II"},
		{"id": "bandage", "pos": Vector2(w - 400, h - 180), "r": 40.0, "label": "繃帶"},
		{"id": "exec", "pos": Vector2(w - 215, h - 340), "r": 48.0, "label": "處決"},
		{"id": "light", "pos": Vector2(w - 68, h - 412), "r": 34.0, "label": "燈"},
		{"id": "sil", "pos": Vector2(w - 150, h - 434), "r": 34.0, "label": "消音"},
		{"id": "nade", "pos": Vector2(w - 410, h - 285), "r": 40.0, "label": "投擲"},
		{"id": "nade_next", "pos": Vector2(w - 498, h - 238), "r": 30.0, "label": "換"},
	]
	var count := 5
	if player != null and not player.weapons.data.is_empty():
		count = player.weapons.data.size()
	var bw := 104.0
	var x0 := w * 0.5 - bw * count * 0.5
	for i in count:
		_buttons.append({
			"id": "w%d" % i, "rect": Rect2(x0 + i * bw + 4.0, h - 62.0, bw - 8.0, 50.0),
			"pos": Vector2.ZERO, "r": 0.0, "label": "",
		})
	queue_redraw()


func _active() -> bool:
	return visible and game != null and game.state == Game.GS.PLAYING


func _input(event: InputEvent) -> void:
	if not _active():
		return
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event
		if t.pressed:
			_press(t.index, t.position)
		else:
			_release(t.index)
	elif event is InputEventScreenDrag:
		var dg: InputEventScreenDrag = event
		_drag(dg.index, dg.position, dg.relative)
	elif mouse_debug and event.device != InputEvent.DEVICE_ID_EMULATION:
		# 只接受真正的滑鼠；觸控模擬出來的滑鼠事件要忽略，否則同一根手指會被算兩次
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_press(0, mb.position)
				else:
					_release(0)
		elif event is InputEventMouseMotion:
			var mm: InputEventMouseMotion = event
			if _roles.has(0):
				_drag(0, mm.position, mm.relative)


func _hit(b: Dictionary, p: Vector2) -> bool:
	if b.has("rect"):
		var r: Rect2 = b["rect"]
		return r.grow(4.0).has_point(p)
	var pos: Vector2 = b["pos"]
	var rad: float = b["r"]
	return pos.distance_to(p) <= rad * 1.15


func _usable(id: String) -> bool:
	if id == "aim":
		return player.weapons.current_data().scope_fov > 0.0
	if id == "exec":
		# 只有站在還沒發現你的敵人背後時才出現
		return player.execute_target() != null
	if id == "bandage":
		return player.bandages > 0
	if id == "light":
		# 目前拿的槍有裝手電筒才出現
		return player.weapons.has_torch()
	if id == "sil":
		# 目前拿的槍有消音管才出現
		return player.weapons.has_silencer()
	if id == "nade":
		return player.grenade_total() > 0
	if id == "nade_next":
		# 身上有兩種以上的投擲物才需要切換
		var kinds := 0
		for k in Grenade.ORDER:
			if player.grenade_count(k) > 0:
				kinds += 1
		return kinds >= 2
	if id.length() == 2 and id.begins_with("w"):
		# 還沒買的槍不顯示切換按鈕
		return player.weapons.owned[int(id.substr(1))]
	return true


func _press(idx: int, p: Vector2) -> void:
	for b in _buttons:
		var id: String = b["id"]
		if _usable(id) and _hit(b, p):
			_roles[idx] = id
			_button_down(id)
			return
	if p.x < size.x * 0.42 and _joy_idx == -1:
		_joy_idx = idx
		_joy_origin = p
		_joy_vec = Vector2.ZERO
		_roles[idx] = "joy"
	else:
		_roles[idx] = "look"


func _drag(idx: int, p: Vector2, rel: Vector2) -> void:
	var role: String = _roles.get(idx, "")
	if role == "joy":
		_joy_vec = ((p - _joy_origin) / JOY_RADIUS).limit_length(1.0)
		player.touch_move = _joy_vec
	elif role == "look" or role == "fire":
		var s := look_sens * player.sens_scale
		player.add_look(rel.x * s, rel.y * s * 0.8)


func _release(idx: int) -> void:
	if not _roles.has(idx):
		return
	var role: String = _roles[idx]
	_roles.erase(idx)
	if role == "joy":
		_joy_idx = -1
		_joy_vec = Vector2.ZERO
		player.touch_move = Vector2.ZERO
	else:
		_button_up(role)


func _button_down(id: String) -> void:
	match id:
		"fire", "aim", "reload", "jump":
			Input.action_press(id)
		"crouch":
			player.touch_crouch = not player.touch_crouch
		"pause":
			game.toggle_pause()
		"bandage":
			player.use_bandage()
		"exec":
			player.try_execute()
		"light":
			player.weapons.toggle_light()
		"sil":
			player.weapons.toggle_silencer()
		"nade":
			player.throw_grenade()
		"nade_next":
			player.next_grenade()
		_:
			if id.begins_with("w"):
				player.weapons.switch_to(int(id.substr(1)))


func _button_up(id: String) -> void:
	match id:
		"fire", "aim", "reload", "jump":
			Input.action_release(id)


## 暫停、死亡或離開觸控模式時，放開所有按住的東西
func release_all() -> void:
	for idx in _roles.keys():
		var role: String = _roles[idx]
		_button_up(role)
	_roles.clear()
	_joy_idx = -1
	_joy_vec = Vector2.ZERO
	if player != null:
		player.touch_move = Vector2.ZERO


func _is_down(id: String) -> bool:
	return _roles.values().has(id)


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if game == null or player == null or game.state != Game.GS.PLAYING:
		return
	var font := get_theme_default_font()
	var h := size.y

	# 搖桿
	var base := Vector2(150, h - 150)
	if _joy_idx != -1:
		base = _joy_origin
	draw_circle(base, JOY_RADIUS, Color(1, 1, 1, 0.08 if _joy_idx == -1 else 0.14))
	draw_arc(base, JOY_RADIUS, 0.0, TAU, 40, Color(1, 1, 1, 0.3), 2.0)
	draw_circle(base + _joy_vec * JOY_RADIUS, 34.0, Color(1, 1, 1, 0.22 if _joy_idx == -1 else 0.42))

	var ws := player.weapons
	for b in _buttons:
		var id: String = b["id"]
		if not _usable(id):
			continue
		var down := _is_down(id)
		if b.has("rect"):
			var r: Rect2 = b["rect"]
			var i := int(id.substr(1))
			var sel := i == ws.current
			draw_rect(r, Color(1.0, 0.72, 0.2, 0.32) if sel else Color(0, 0, 0, 0.35))
			draw_rect(r, Color(1.0, 0.72, 0.2, 0.9) if sel else Color(1, 1, 1, 0.35), false, 2.0)
			var name := ws.data[i].short_name
			draw_string(font, r.position + Vector2(0, 26), name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 19,
				Color(1, 1, 1, 0.95))
			if not ws.data[i].melee:
				var ammo := "%d / %d" % [ws.mags[i], ws.reserves[i]]
				draw_string(font, r.position + Vector2(0, 44), ammo, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13,
					Color(1.0, 0.45, 0.4, 0.8) if not ws.has_ammo(i) else Color(1, 1, 1, 0.6))
			continue
		var pos: Vector2 = b["pos"]
		var rad: float = b["r"]
		var label: String = b["label"]
		var on := down
		if id == "crouch":
			on = player.touch_crouch
		elif id == "aim":
			on = ws.scoped
		elif id == "light":
			on = ws.light_on
		elif id == "sil":
			on = ws.is_silenced()
		var fill := Color(1, 1, 1, 0.3) if on else Color(0, 0, 0, 0.28)
		if id == "fire":
			fill = Color(1.0, 0.45, 0.2, 0.5) if on else Color(0.9, 0.3, 0.15, 0.28)
		elif id == "exec":
			fill = Color(1.0, 0.72, 0.2, 0.55)
		elif id == "bandage":
			label = "繃帶 %d" % player.bandages
			if player.bandaging:
				fill = Color(1, 1, 1, 0.3)
		draw_circle(pos, rad, fill)
		draw_arc(pos, rad, 0.0, TAU, 36, Color(1, 1, 1, 0.55), 2.0)
		if id == "nade":
			# 兩行：種類與剩餘數量
			var kind := player.grenade_sel
			if player.grenade_count(kind) <= 0:
				for k in Grenade.ORDER:
					if player.grenade_count(k) > 0:
						kind = k
						break
			draw_string(font, pos + Vector2(-rad, -3.0), Grenade.KINDS[kind]["name"], HORIZONTAL_ALIGNMENT_CENTER,
				rad * 2.0, 15, Color(1, 1, 1, 0.92))
			draw_string(font, pos + Vector2(-rad, 17.0), "×%d" % player.grenade_count(kind), HORIZONTAL_ALIGNMENT_CENTER,
				rad * 2.0, 16, Color(1.0, 0.8, 0.4, 0.95))
			continue
		var fs := 22 if rad > 50.0 else 17
		draw_string(font, pos + Vector2(-rad, fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, rad * 2.0, fs,
			Color(1, 1, 1, 0.92))
