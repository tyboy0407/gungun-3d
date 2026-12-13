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
## 突襲事件：這一場要垂降的人數（0 = 沒有）、狀態（0 還沒來、1 進行中或已結束）、觸發的時間
var raid_count := 0
var raid_started := false
var _raid_at := 0.0
var _raider_n := 0
## 荒野軍團的裝甲車突襲：這一場要來幾輛（0 = 沒有）、來了沒
var legion_count := 0
var legion_started := false
var cars: Array[ArmoredCar] = []
## 上一次提示「守軍發現了屍體」的時間（免得一直洗版）
var _corpse_note := -99.0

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
	# 這一場帶的投擲物
	Grenade.reset()
	Enemy.grenade_cd = randf_range(8.0, 14.0)
	Enemy.corpses.clear()
	var carried: Dictionary = cfg.get("grenades", {})
	for k in Grenade.ORDER:
		player.grenades[k] = int(carried.get(k, 0))
	for k in Grenade.ORDER:
		if player.grenade_count(k) > 0:
			player.grenade_sel = k
			break
	player.died.connect(_on_player_died)
	player.bandaged.connect(_on_bandaged)

	_spawn_enemies()
	_spawn_patrol_cars()
	# 突襲：開打一陣子之後（或守軍被打掉大半時）直升機或軍團的裝甲車才會來
	raid_count = int(cfg.get("raid", 0))
	legion_count = int(cfg.get("legion", 0))
	_raid_at = randf_range(22.0, 48.0)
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
	var nades := 0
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
		# 少數步槍兵帶著一顆手榴彈：玩家躲著不出來時會丟過來
		if str(s["kind"]) == "rifle" and nades < _grenadier_cap() and randf() < Enemy.GRENADE_CHANCE:
			e.grenades = 1
			nades += 1
		# 夜晚：一部分巡邏的守軍會打著手電筒（定點的狙擊手不會，以免暴露位置）
		e.night = night
		if night and not bool(s["still"]) and torches < Enemy.MAX_TORCHES and randf() < Enemy.TORCH_CHANCE:
			e.torch = true
			torches += 1
		e.player = player
		world.add_child(e)
		e.global_position = pos
		e.rotation.y = deg_to_rad(float(s["yaw"]))
		_wire(e)
		enemies_total += 1
	enemies_alive = enemies_total


# ---------------------------------------------------------------- 裝甲車

## 巢穴裡巡邏的裝甲車：沿著地圖登記的環形道路繞行，幾輛車平均分散在路線上
func _spawn_patrol_cars() -> void:
	var want := int(cfg.get("cars", 0))
	if want <= 0 or level.car_routes.is_empty():
		return
	for i in want:
		var route: Array = level.car_routes[i % level.car_routes.size()]
		var pts: Array[Vector3] = []
		for p in route:
			var v: Vector3 = p
			pts.append(v)
		if pts.size() < 2:
			continue
		# 起點離玩家越遠越好；第二輛排在下一個路口，兩輛一前一後巡邏
		var far_i := 0
		var far_d := -1.0
		for k in pts.size():
			var dd := pts[k].distance_to(level.player_spawn)
			if dd > far_d:
				far_d = dd
				far_i = k
		_add_car(pts, true, (far_i + i) % pts.size(), 0.0)


## 放一輛裝甲車到場上，並把車上的人（駕駛、機槍手、乘員）算進敵人數量
func _add_car(route: Array[Vector3], loop: bool, start_index: int, hold: float) -> ArmoredCar:
	var car := ArmoredCar.new()
	car.name = "ArmoredCar_%d" % cars.size()
	car.game = self
	car.player = player
	car.route = route
	car.loop = loop
	car.start_index = start_index
	car.hold = hold
	car.hp_mult = float(cfg["hp_mult"])
	car.dmg_mult = float(cfg["dmg_mult"])
	car.sigma_mult = float(cfg["sigma_mult"])
	car.night = level.is_night()
	world.add_child(car)
	cars.append(car)
	enemies_total += ArmoredCar.CREW
	enemies_alive += ArmoredCar.CREW
	return car


## 裝甲車上的人（駕駛或機槍手）被擊斃
func vehicle_kill(label: String, headshot: bool) -> void:
	kills += 1
	enemies_alive -= 1
	if headshot:
		headshot_kills += 1
	hud.add_feed("%s  %s" % ["爆頭擊殺" if headshot else "擊殺", label], Hud.C_ACCENT)
	if enemies_alive <= 0 and state == GS.PLAYING:
		_finish(true)


## 從停下來的裝甲車下車的人：已經算在敵人數量裡了，下車後朝玩家的方向搜索
func spawn_dismount(kind: String, pos: Vector3, car: ArmoredCar) -> void:
	var e := Enemy.new()
	_raider_n += 1
	e.name = "Legion_%d" % _raider_n
	var points: Array[Vector3] = [pos]
	e.setup(kind, false, points)
	e.hp_mult = float(cfg["hp_mult"])
	e.dmg_mult = float(cfg["dmg_mult"])
	e.sigma_mult = float(cfg["sigma_mult"])
	e.night = level.is_night()
	e.player = player
	world.add_child(e)
	e.global_position = pos
	var away := pos - car.global_position
	e.rotation.y = atan2(-away.x, -away.z)
	_wire(e)
	e.alert_to(player.global_position + Vector3(randf_range(-3.0, 3.0), 0, randf_range(-3.0, 3.0)))


## 荒野軍團突襲：裝甲車撞破圍牆衝進戰場。找不到車開得進來的地方（地圖太擠）就改用直升機送人。
func start_legion_raid() -> void:
	if legion_started or legion_count <= 0:
		return
	legion_started = true
	var came := 0
	for i in legion_count:
		var lane := _pick_car_lane()
		if lane.is_empty():
			break
		var start: Vector3 = lane[0]
		var end: Vector3 = lane[1]
		var pts: Array[Vector3] = [start, end]
		_add_car(pts, false, 0, 1.6 + i * 1.2)
		_breach_fx(start, (end - start).normalized())
		came += 1
	if came == 0:
		raid_count = randi_range(Campaign.RAID_MIN, Campaign.RAID_MAX)
		start_raid()
		hud.notify("突襲！荒野軍團搭直升機來了", 5.0)
		return
	hud.notify("突襲！荒野軍團的裝甲車撞進了戰場", 5.0)
	hud.add_feed("荒野軍團：%d 輛裝甲車、%d 人" % [came, came * ArmoredCar.CREW], Hud.C_RED)
	Sfx.play("explosion", -2.0, 0.8)
	Sfx.play("headshot", -4.0, 0.6)
	player.shake(0.5)


## 替突襲的裝甲車找一條開得進來的直線：從圍牆內側出發，往場內至少有 9 公尺的空地（車身寬度都要淨空、地面要平），
## 終點要走得到玩家那裡。回傳 [起點, 終點]；找不到就回傳空陣列。
func _pick_car_lane() -> Array:
	var space := get_world_3d().direct_space_state
	var nav := level.nav_region.get_navigation_map()
	var lim := level.half - 3.4
	var me := player.global_position
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.0, 1.9, 2.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1 | 4
	var best: Array = []
	var best_score := -INF
	for i in 160:
		var side := randi() % 4
		var t := randf_range(-lim + 2.0, lim - 2.0)
		var start := Vector3(t, 0.0, -lim)
		var dir := Vector3(0, 0, 1)
		match side:
			1:
				start = Vector3(t, 0.0, lim)
				dir = Vector3(0, 0, -1)
			2:
				start = Vector3(-lim, 0.0, t)
				dir = Vector3(1, 0, 0)
			3:
				start = Vector3(lim, 0.0, t)
				dir = Vector3(-1, 0, 0)
		dir = dir.rotated(Vector3.UP, randf_range(-0.3, 0.3))
		if start.distance_to(me) < 16.0:
			continue
		# 別和已經進場的車疊在一起
		var crowded := false
		for c in cars:
			if c.global_position.distance_to(start) < 9.0:
				crowded = true
		if crowded:
			continue
		var y0 := _ground_y(space, start)
		if is_nan(y0):
			continue
		var face := Basis.looking_at(dir, Vector3.UP)
		var length := 0.0
		var step := 0.0
		while step <= 34.0:
			var p := start + dir * step
			if absf(p.x) > lim + 0.1 or absf(p.z) > lim + 0.1:
				break
			var y := _ground_y(space, p)
			if is_nan(y) or absf(y - y0) > 0.15:
				break
			q.transform = Transform3D(face, Vector3(p.x, y0 + 1.3, p.z))
			if not space.intersect_shape(q, 1).is_empty():
				break
			length = step
			step += 1.0
		# 車頭前面留一點空間，別頂著牆停
		length -= 2.0
		if length < 9.0:
			continue
		var end := start + dir * length
		end.y = y0
		start.y = y0
		# 別直接停在玩家臉上
		if end.distance_to(me) < 10.0:
			continue
		var on_nav := NavigationServer3D.map_get_closest_point(nav, end)
		if on_nav.distance_to(end) > 1.5:
			continue
		var path := NavigationServer3D.map_get_path(nav, on_nav, me, true)
		if path.is_empty() or path[path.size() - 1].distance_to(me) > 3.0:
			continue
		var seen := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			player.cam.global_position, end + Vector3(0, 1.6, 0), 1)).is_empty()
		var score := (3.0 if seen else 0.0) + minf(length, 24.0) * 0.12 - absf(end.distance_to(me) - 20.0) * 0.08 + randf()
		if score > best_score:
			best_score = score
			best = [start, end]
	return best


## 裝甲車撞破圍牆的地方：牆上一個黑洞、一地瓦礫和一團塵土（車子就從這團塵土裡開出來）
func _breach_fx(start: Vector3, dir: Vector3) -> void:
	var wall := start - dir * 3.0
	var face := Basis.looking_at(dir, Vector3.UP)
	var hole := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.6, 3.0, 0.5)
	hole.mesh = bm
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.015, 0.014, 0.012)
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hole.material_override = black
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(hole)
	hole.global_transform = Transform3D(face, wall + Vector3(0, 1.5, 0) - dir * 0.2)
	for i in 9:
		var s := randf_range(0.35, 0.95)
		level.decor(wall + face.x * randf_range(-2.6, 2.6) + dir * randf_range(0.2, 2.6) + Vector3(0, s * 0.3, 0),
			Vector3(s * 1.3, s * 0.6, s), Tex.mat("concrete"),
			Vector3(randf_range(-12, 12), randf_range(0, 180), randf_range(-12, 12)), world)
	var cloud := SmokeCloud.new()
	cloud.radius = 4.5
	cloud.life = 7.0
	cloud.night = level.is_night()
	cloud.position = start + Vector3(0, 0.3, 0) - dir * 1.0
	world.add_child(cloud)
	Fx.explosion(wall + Vector3(0, 1.2, 0))
	Sfx.play_at("explosion", wall, 4.0, 0.7)


## 這一場最多有幾個敵人帶手榴彈：一般邦國 2 個，大國 5 個
func _grenadier_cap() -> int:
	return 5 if bool(cfg.get("big", false)) else 2


# ---------------------------------------------------------------- 突襲事件

## 直升機來襲：選一個空降點，把增援算進守軍人數（全部殲滅才算贏）
func start_raid() -> void:
	if raid_started or raid_count <= 0:
		return
	raid_started = true
	var drop := _pick_drop_point()
	enemies_total += raid_count
	enemies_alive += raid_count
	var heli := Helicopter.new()
	heli.name = "Helicopter"
	heli.game = self
	heli.count = raid_count
	heli.drop_pos = drop
	# 從離玩家比較遠的那一側飛進來
	var away := Vector3(drop.x - player.global_position.x, 0, drop.z - player.global_position.z)
	if away.length() < 1.0:
		away = Vector3(0, 0, -1)
	heli.dir = -away.normalized().rotated(Vector3.UP, randf_range(-0.5, 0.5))
	world.add_child(heli)
	hud.notify("突襲！敵方直升機正在垂降增援", 5.0)
	hud.add_feed("突襲：%d 名增援垂降中" % raid_count, Hud.C_RED)
	Sfx.play("headshot", -4.0, 0.6)


## 找一個空降點：離玩家 20~42 公尺、頭上沒有東西、四周平坦，而且走得到玩家那裡
func _pick_drop_point() -> Vector3:
	var space := get_world_3d().direct_space_state
	var nav := level.nav_region.get_navigation_map()
	var lim := level.half - 5.0
	var me := player.global_position
	var best := Vector3(clampf(me.x, -lim, lim), 0.0, clampf(me.z - 24.0, -lim, lim))
	var best_score := -INF
	for i in 80:
		var ang := randf() * TAU
		var dist := randf_range(20.0, 42.0)
		var p := Vector3(me.x + cos(ang) * dist, 0.0, me.z + sin(ang) * dist)
		if absf(p.x) > lim or absf(p.z) > lim:
			continue
		var y := _ground_y(space, p)
		if is_nan(y):
			continue
		# 四周 2.4 公尺內要一樣高（不能落在箱子、牆頭或斜坡上）
		var flat := true
		for off in [Vector3(2.4, 0, 0), Vector3(-2.4, 0, 0), Vector3(0, 0, 2.4), Vector3(0, 0, -2.4)]:
			var o: Vector3 = off
			var y2 := _ground_y(space, p + o)
			if is_nan(y2) or absf(y2 - y) > 0.12:
				flat = false
				break
		if not flat:
			continue
		p.y = y
		# 必須在導航網格上，而且和玩家所在的區域連通（屋頂之類的孤島不行）
		var on_nav := NavigationServer3D.map_get_closest_point(nav, p)
		if on_nav.distance_to(p) > 0.8:
			continue
		var path := NavigationServer3D.map_get_path(nav, p, me, true)
		if path.is_empty() or path[path.size() - 1].distance_to(me) > 3.0:
			continue
		# 盡量挑玩家看得到的地方（這樣才看得到垂降），距離適中
		var seen := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			player.cam.global_position, p + Vector3(0, 8.0, 0), 1)).is_empty()
		var score := (4.0 if seen else 0.0) - absf(dist - 30.0) * 0.1 + randf()
		if score > best_score:
			best_score = score
			best = p
	return best


## 從高空往下打一條射線，回傳地面高度；沒打到東西回傳 NAN
func _ground_y(space: PhysicsDirectSpaceState3D, p: Vector3) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(p.x, 70.0, p.z), Vector3(p.x, -2.0, p.z), 1))
	if hit.is_empty():
		return NAN
	var n: Vector3 = hit["normal"]
	if n.y < 0.95:
		return NAN
	var hp: Vector3 = hit["position"]
	return hp.y


## 直升機放下一名增援：從繩索頂端垂降到地面
func spawn_raider(kind: String, start: Vector3, ground_y: float) -> void:
	var e := Enemy.new()
	_raider_n += 1
	e.name = "Raider_%d" % _raider_n
	var points: Array[Vector3] = [Vector3(start.x, ground_y, start.z)]
	e.setup(kind, false, points)
	e.hp_mult = float(cfg["hp_mult"])
	e.dmg_mult = float(cfg["dmg_mult"])
	e.sigma_mult = float(cfg["sigma_mult"])
	e.night = level.is_night()
	e.player = player
	world.add_child(e)
	e.global_position = start
	# 面向玩家
	var to := player.global_position - start
	e.rotation.y = atan2(-to.x, -to.z)
	e.start_rappel(ground_y)
	_wire(e)


## 接上敵人的事件：死亡、手腳被打廢、發現屍體
func _wire(e: Enemy) -> void:
	e.died.connect(_on_enemy_died)
	e.crippled.connect(_on_enemy_crippled)
	e.found_corpse.connect(_on_found_corpse)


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
		Enemy.grenade_cd = maxf(Enemy.grenade_cd - delta, 0.0)
		if raid_count > 0 and not raid_started and player.alive:
			# 時間到了，或守軍只剩不到四成（至少要先開打幾秒）
			var few := elapsed > 6.0 and enemies_alive <= maxi(2, int(ceil(enemies_total * 0.4)))
			if elapsed >= _raid_at or few:
				start_raid()
		if legion_count > 0 and not legion_started and player.alive:
			var few2 := elapsed > 6.0 and enemies_alive <= maxi(2, int(ceil(enemies_total * 0.4)))
			if elapsed >= _raid_at or few2:
				start_legion_raid()


func _on_enemy_died(enemy: Enemy, headshot: bool) -> void:
	kills += 1
	enemies_alive -= 1
	if enemy.death_cause == "execute":
		hud.add_feed("處決  %s" % enemy.label, Hud.C_ACCENT)
	elif enemy.death_cause == "knife":
		hud.add_feed("刀殺  %s" % enemy.label, Hud.C_ACCENT)
	elif enemy.death_cause == "grenade":
		hud.add_feed("炸死  %s" % enemy.label, Hud.C_ACCENT)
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


## 部位破壞：打廢敵人的手或腳
func _on_enemy_crippled(enemy: Enemy, part: String) -> void:
	if part == "arms":
		hud.add_feed("打落武器  %s" % enemy.label, Hud.C_ACCENT)
	else:
		hud.add_feed("打傷腿部  %s" % enemy.label, Hud.C_ACCENT)


## 巡邏的守軍看到了屍體：提示玩家有人過來搜索了
func _on_found_corpse(_enemy: Enemy, _corpse: Enemy) -> void:
	if state != GS.PLAYING or elapsed - _corpse_note < 4.0:
		return
	_corpse_note = elapsed
	hud.notify("守軍發現了屍體，正在附近搜索", 2.6)
	Sfx.play("beep", -8.0, 0.7)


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
