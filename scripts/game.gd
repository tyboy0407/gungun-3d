class_name Game
extends Node3D
## 一場戰鬥的主流程：依戰役設定（Campaign.battle_config()）建立地圖、玩家與守軍，
## 管理 HUD／觸控介面，判定勝負後把結果交回戰役系統。
##
## 除錯參數（放在 -- 之後）：
##   --touch            在 PC 上強制使用觸控介面（滑鼠左鍵當作手指）
##   --autotest=<資料夾> 直接執行這個場景時，自動跑一輪靶場關卡並把截圖存到該資料夾

enum GS { MENU, PLAYING, PAUSED, WON, LOST }

const SETTINGS_PATH := "user://settings.cfg"

var state: GS = GS.MENU
## 這場戰鬥的設定（邦國、地圖、敵人強度、飢餓造成的生命與速度懲罰）
var cfg: Dictionary = {}
var touch_mode := false
var player: Player
var hud: Hud
var touch: TouchControls
var level: Level
var world: Node3D
var enemies_total := 0
var enemies_alive := 0
var elapsed := 0.0
var kills := 0
var headshot_kills := 0
var sensitivity := 1.0

var _force_touch := false
var _autotest_dir := ""
var _ui_root: Control


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	InputSetup.ensure()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--touch":
			_force_touch = true
		elif a.begins_with("--autotest="):
			_autotest_dir = a.substr(11)
	_load_settings()
	cfg = Campaign.battle_config()

	level = $Level
	level.build(cfg["map"], cfg["sky"])
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	world = Node3D.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	var fx := Node3D.new()
	fx.name = "Fx"
	world.add_child(fx)
	Fx.reset(fx)

	player = Player.new()
	player.name = "Player"
	world.add_child(player)
	player.global_position = level.player_spawn
	player.spawn_pos = level.player_spawn
	player.yaw = level.player_yaw
	# 飢餓的影響：生命上限與移動速度
	player.max_hp = int(cfg["max_hp"])
	# 生命值會跨戰鬥繼承：上一場受的傷不會自己好
	player.hp = clampi(int(cfg.get("hp", player.max_hp)), 1, player.max_hp)
	player.night = level.is_night()
	player.level = level
	player.speed_scale = float(cfg["speed"])
	player.bandages = int(cfg.get("bandages", 0))
	player.died.connect(_on_player_died)
	player.bandaged.connect(_on_bandaged)

	_spawn_enemies()
	_build_ui()
	set_sensitivity(sensitivity, false)

	var mobile := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	set_touch_mode(mobile or _force_touch)

	get_tree().paused = true
	hud.show_start()
	if _autotest_dir != "":
		_autotest.call_deferred()


# ---------------------------------------------------------------- 建立

## 依這場戰鬥的守軍人數，從地圖登記的出生點由前往後部署敵人
func _spawn_enemies() -> void:
	var want := int(cfg["count"])
	var night := level.is_night()
	var torches := 0
	for s in level.spawns:
		if enemies_total >= want:
			break
		var pos: Vector3 = s["pos"]
		# 不要讓敵人一開場就貼在玩家旁邊
		if pos.distance_to(level.player_spawn) < 14.0:
			continue
		var points: Array[Vector3] = [pos]
		var path: Array = s["path"]
		for p in path:
			var wp: Vector3 = p
			points.append(wp)
		var e := Enemy.new()
		e.name = "Enemy_%d" % enemies_total
		e.setup(s["kind"], s["still"], points)
		e.hp_mult = float(cfg["hp_mult"])
		e.dmg_mult = float(cfg["dmg_mult"])
		e.sigma_mult = float(cfg["sigma_mult"])
		# 有些敵人身上帶著繃帶，生命過低時會躲起來包紮
		if randf() < float(cfg.get("bandage_chance", 0.4)):
			e.bandages = 1
		# 夜晚：一部分巡邏的守軍會打著手電筒（定點的狙擊手不會，以免暴露位置）
		e.night = night
		if night and not bool(s["still"]) and torches < Enemy.MAX_TORCHES and randf() < Enemy.TORCH_CHANCE:
			e.torch = true
			torches += 1
		e.player = player
		world.add_child(e)
		e.global_position = pos
		e.rotation.y = deg_to_rad(float(s["yaw"]))
		e.died.connect(_on_enemy_died)
		enemies_total += 1
	enemies_alive = enemies_total


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "UI"
	add_child(layer)
	_ui_root = Control.new()
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.theme = UiKit.make_theme()
	layer.add_child(_ui_root)

	hud = Hud.new()
	hud.name = "Hud"
	hud.game = self
	hud.player = player
	_ui_root.add_child(hud)

	touch = TouchControls.new()
	touch.name = "Touch"
	touch.game = self
	touch.player = player
	touch.mouse_debug = _force_touch
	_ui_root.add_child(touch)

	hud.build_menu(_ui_root)


# ---------------------------------------------------------------- 輸入模式

func set_touch_mode(on: bool) -> void:
	touch_mode = on
	InputSetup.set_mouse_actions(not on)
	touch.release_all()
	touch.visible = on
	hud.set_touch_mode(on)
	# 觸控瞄準比滑鼠難，後座力打個折
	player.recoil_scale = 0.65 if on else 1.0
	if on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif state == GS.PLAYING:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func set_sensitivity(v: float, save := true) -> void:
	sensitivity = clampf(v, 0.3, 3.0)
	player.mouse_sens = 0.0022 * sensitivity
	touch.look_sens = 0.0052 * sensitivity
	if save:
		var file := ConfigFile.new()
		file.set_value("input", "sensitivity", sensitivity)
		file.save(SETTINGS_PATH)


func _load_settings() -> void:
	var file := ConfigFile.new()
	if file.load(SETTINGS_PATH) == OK:
		sensitivity = float(file.get_value("input", "sensitivity", 1.0))


func _input(event: InputEvent) -> void:
	# 依實際使用的輸入裝置自動切換介面
	if event is InputEventScreenTouch and not touch_mode:
		set_touch_mode(true)
	elif event is InputEventKey and touch_mode and not _force_touch:
		set_touch_mode(false)
	# PC：遊戲中若滑鼠沒被鎖定（例如瀏覽器按了 Esc），點一下畫面重新鎖定
	if state == GS.PLAYING and not touch_mode and event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			player.weapons.lock_fire(0.2)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and (state == GS.PLAYING or state == GS.PAUSED):
		toggle_pause()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == GS.PLAYING and _autotest_dir == "" \
			and not Campaign.has_node("CampaignTest"):
		toggle_pause()


# ---------------------------------------------------------------- 流程

func start_game() -> void:
	hud.hide_menu()
	state = GS.PLAYING
	get_tree().paused = false
	player.input_enabled = true
	player.weapons.lock_fire(0.25)
	if not touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		UiKit.enter_mobile_fullscreen()


func toggle_pause() -> void:
	if state == GS.PLAYING:
		state = GS.PAUSED
		get_tree().paused = true
		touch.release_all()
		InputSetup.release_all()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		hud.show_pause()
	elif state == GS.PAUSED:
		start_game()


func _leave() -> void:
	touch.release_all()
	InputSetup.release_all()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## 靶場測試用：重新載入這一關
func restart() -> void:
	_leave()
	get_tree().reload_current_scene()


## 回到世界地圖
func to_map() -> void:
	_leave()
	get_tree().change_scene_to_file(Campaign.MAP_SCENE)


## 暫停選單的「撤退」：沒有獎勵，已消耗的糧食與子彈不會退還
func retreat() -> void:
	if state != GS.PAUSED:
		return
	Campaign.retreat(player.weapons)
	to_map()


func _process(delta: float) -> void:
	if state == GS.PLAYING:
		elapsed += delta


func _on_enemy_died(enemy: Enemy, headshot: bool) -> void:
	kills += 1
	enemies_alive -= 1
	if enemy.death_cause == "execute":
		hud.add_feed("處決  %s" % enemy.label, Hud.C_ACCENT)
	elif enemy.death_cause == "knife":
		hud.add_feed("刀殺  %s" % enemy.label, Hud.C_ACCENT)
	elif headshot:
		headshot_kills += 1
		hud.add_feed("爆頭擊殺  %s" % enemy.label, Hud.C_ACCENT)
	else:
		hud.add_feed("擊殺  %s" % enemy.label)
	# 掉落：只會掉少量彈藥或糧食（不會掉治療包；回血要靠自己帶的繃帶）
	var roll := randf()
	if roll < Campaign.DROP_AMMO:
		_drop("ammo", enemy.global_position)
	elif roll < Campaign.DROP_AMMO + Campaign.DROP_FOOD and Campaign.in_battle():
		_drop("food", enemy.global_position)
	if enemies_alive <= 0 and state == GS.PLAYING:
		_finish(true)


func _drop(kind: String, pos: Vector3) -> void:
	var p := Pickup.new()
	p.kind = kind
	world.add_child(p)
	p.global_position = pos + Vector3(0, 0.45, 0)
	p.collected.connect(_on_pickup)


func _on_pickup(kind: String) -> void:
	if kind == "food":
		hud.notify("撿到糧食　飽食度 +%d" % Campaign.FOOD_PICKUP)
	else:
		hud.notify("撿到少量彈藥")


func _on_bandaged(amount: int) -> void:
	hud.notify("包紮完成　生命 +%d" % amount)


func _on_player_died() -> void:
	if state == GS.PLAYING:
		_finish(false)


func _finish(win: bool) -> void:
	state = GS.WON if win else GS.LOST
	player.input_enabled = false
	if win:
		player.god_mode = true
	touch.release_all()
	InputSetup.release_all()
	# 立刻結算並存檔：勝利就佔領該邦國並領賞；戰死則整個戰役歸零
	var result: Dictionary = {}
	if not bool(cfg["debug"]):
		if win:
			result = Campaign.win_battle(kills, headshot_kills, player.weapons)
		else:
			result = Campaign.die()
	await get_tree().create_timer(1.6).timeout
	if not is_inside_tree():
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_end(win, result)


# ---------------------------------------------------------------- 自動測試（截圖）

func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _snap(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_autotest_dir.path_join(shot_name + ".png"))
	print("[autotest] saved ", shot_name)


## 以真正的輸入事件觸發動作（下一幀生效，和玩家實際按鍵的時序相同）
func _act(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _touch(index: int, window_pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = window_pos
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _touch_drag(index: int, window_pos: Vector2, rel: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = window_pos
	ev.relative = rel
	Input.parse_input_event(ev)


## 模擬手指操作：射擊鍵、搖桿、滑動瞄準、切槍（座標以視窗像素送出，順便驗證畫面縮放換算）
func _touch_test() -> void:
	var ft := get_viewport().get_final_transform()
	var sz := touch.size
	var ws := player.weapons
	print("[touch] canvas=", sz, " window=", get_window().size)

	var fire_pos: Vector2 = ft * Vector2(sz.x - 165, sz.y - 170)
	var shots := ws.shots_total
	_touch(1, fire_pos, true)
	await _wait(0.5)
	_touch(1, fire_pos, false)
	await _wait(0.2)
	print("[touch] fire button: shots fired = ", ws.shots_total - shots)

	var joy: Vector2 = ft * Vector2(150, sz.y - 150)
	var start := player.global_position
	_touch(2, joy, true)
	await _wait(0.05)
	_touch_drag(2, joy + ft.basis_xform(Vector2(0, -80)), ft.basis_xform(Vector2(0, -80)))
	await _wait(0.8)
	_touch(2, joy, false)
	await _wait(0.2)
	print("[touch] joystick forward: moved = ", player.global_position - start)

	var cr: Vector2 = ft * Vector2(sz.x - 62, sz.y - 72)
	_touch(5, cr, true)
	await _wait(0.05)
	_touch(5, cr, false)
	await _wait(0.4)
	print('[touch] crouch toggle: touch_crouch=', player.touch_crouch, ' crouching=', player.crouching)
	_touch(5, cr, true)
	await _wait(0.05)
	_touch(5, cr, false)
	await _wait(0.4)
	var look_pos: Vector2 = ft * Vector2(sz.x * 0.62, sz.y * 0.4)
	var yaw0 := player.yaw
	_touch(3, look_pos, true)
	await _wait(0.05)
	_touch_drag(3, look_pos + ft.basis_xform(Vector2(120, 0)), ft.basis_xform(Vector2(120, 0)))
	await _wait(0.1)
	_touch(3, look_pos, false)
	await _wait(0.1)
	print("[touch] look drag 120px: yaw change deg = ", rad_to_deg(player.yaw - yaw0))

	var slot: Vector2 = ft * Vector2(sz.x * 0.5 + 104.0, sz.y - 37.0)
	_touch(4, slot, true)
	await _wait(0.05)
	_touch(4, slot, false)
	await _wait(0.8)
	print("[touch] tap 4th weapon slot: current = ", ws.current_data().id)
	ws.switch_to(1)
	await _wait(0.6)


func _look(pos: Vector3, yaw_deg: float, pitch_deg: float) -> void:
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.yaw = deg_to_rad(yaw_deg)
	player.pitch = deg_to_rad(pitch_deg)
	player.recoil_target = Vector2.ZERO
	player.recoil_current = Vector2.ZERO


func _autotest() -> void:
	DirAccess.make_dir_recursive_absolute(_autotest_dir)
	print("[autotest] start, enemies=", enemies_total)
	await _wait(0.4)
	await _snap("00_menu")
	player.god_mode = true
	start_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(1.0)
	await _snap("01_spawn")

	# 敵人近照（走到廣場步槍兵面前）
	_look(Vector3(-2, 0.1, -3.6), 180.0, -2.0)
	await _wait(0.7)
	await _snap("02_enemy")

	# 四把槍：待機與連射中的畫面（檢查槍模與後座力）
	for i in 4:
		_look(Vector3(0, 0.1, 26), 0.0, 0.0)
		player.weapons.switch_to(i)
		await _wait(1.0)
		await _snap("1%d_weapon_idle" % i)
		_act("fire", true)
		var peak := Vector2.ZERO
		for k in 5:
			await _wait(0.09)
			if player.recoil_current.x > peak.x:
				peak = player.recoil_current
		await _snap("1%d_weapon_firing" % i)
		print("[autotest] weapon ", i, " peak recoil = ", peak, " mag=", player.weapons.mags[i],
			" fps=", Engine.get_frames_per_second())
		_act("fire", false)
		await _wait(1.5)
	player.weapons.switch_to(2)
	await _wait(0.9)
	_act("aim", true)
	await _wait(0.1)
	_act("aim", false)
	await _wait(0.5)
	await _snap("20_scope")
	player.weapons.switch_to(1)

	# 幾個場景視角
	var views := [
		["30_plaza", Vector3(-13, 0.1, 16), -40.0, -3.0],
		["31_platform", Vector3(8, 0.1, 15), -60.0, 4.0],
		["32_warehouse", Vector3(-16, 0.1, 2), 90.0, 0.0],
		["33_north", Vector3(-2, 0.1, -11), 20.0, 2.0],
		["34_on_platform", Vector3(14, 1.8, 6), 150.0, -6.0],
	]
	for v in views:
		var shot: String = v[0]
		var pos: Vector3 = v[1]
		var yw: float = v[2]
		var pt: float = v[3]
		_look(pos, yw, pt)
		await _wait(0.5)
		await _snap(shot)

	# 俯視全圖
	var top := Camera3D.new()
	top.projection = Camera3D.PROJECTION_ORTHOGONAL
	top.size = 66.0
	top.far = 200.0
	add_child(top)
	top.global_position = Vector3(0, 80, 0)
	top.rotation_degrees = Vector3(-90, 0, 0)
	top.current = true
	_ui_root.visible = false
	await _wait(0.3)
	await _snap("40_overview")
	top.queue_free()
	player.cam.current = true
	_ui_root.visible = true

	# 觸控介面
	_force_touch = true
	set_touch_mode(true)
	_look(Vector3(0, 0.1, 14), 0.0, 0.0)
	await _wait(0.5)
	await _snap("50_touch_ui")
	await _touch_test()
	set_touch_mode(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# 讓敵人實際交戰一段時間，記錄 AI 行為
	_look(Vector3(0, 0.1, 10), 0.0, 0.0)
	for step in 6:
		await _wait(2.0)
		var line := ""
		for n in get_tree().get_nodes_in_group("enemies"):
			var e := n as Enemy
			line += "%s:%d(%.0f,%.0f) " % [e.kind.substr(0, 2), e.state, e.global_position.x, e.global_position.z]
		print("[autotest] t=", (step + 1) * 2, " dmg_taken=", player.damage_taken, " | ", line)
	await _snap("60_combat")

	# 用步槍掃射最近的敵人，確認命中與擊殺流程
	# 只挑中間沒有牆或掩體擋住的敵人（巡邏中的敵人位置每次不同）
	var nearest: Enemy = null
	var space := get_world_3d().direct_space_state
	for n in get_tree().get_nodes_in_group("enemies"):
		var e2 := n as Enemy
		var ray := PhysicsRayQueryParameters3D.create(player.cam.global_position,
			e2.global_position + Vector3(0, 1.2, 0), 1)
		if not space.intersect_ray(ray).is_empty():
			continue
		if nearest == null or e2.global_position.distance_to(player.global_position) < nearest.global_position.distance_to(player.global_position):
			nearest = e2
	print("[autotest] visible target: ", "none" if nearest == null else nearest.label)
	if nearest != null:
		for k in 40:
			if not is_instance_valid(nearest) or nearest.state == Enemy.St.DEAD:
				break
			var to := nearest.global_position + Vector3(0, 1.2, 0) - player.cam.global_position
			player.yaw = atan2(-to.x, -to.z)
			player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
			player.recoil_target = Vector2.ZERO
			player.recoil_current = Vector2.ZERO
			Input.action_press("fire")
			await _wait(0.1)
		Input.action_release("fire")
	await _wait(0.4)
	await _snap("61_after_kill")
	print("[autotest] kills=", kills, " alive=", enemies_alive, " shots=", player.weapons.shots_total,
		" hits=", player.weapons.hits_total)
	print("[autotest] done")
	get_tree().quit()
