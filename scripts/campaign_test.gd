class_name CampaignTest
extends Node
## 戰役自動測試：執行時加上 -- --campaign-test=<資料夾>。
## 會實際操作世界地圖（買槍、升級、買食物、治療、加裝手電筒、補充投擲物）、依序打完十三個邦國
## （白天與夜晚輪流，其中一場有直升機突襲）、測試撤退與戰死歸零，並把各畫面與十張地圖的截圖
## 存到指定資料夾，最後還原原本的存檔並結束。
## 另有幾個只跑一部分的模式：--ctest-night、--ctest-combat=地圖、--ctest-anim、
## --ctest-big（兩張大型地圖）、--ctest-nade（投擲物）、--ctest-raid（突襲事件）、--ctest-touch（手機多指觸控）、
## --ctest-limb（部位破壞、死亡動作、屍體、消音管）。

var out_dir := ""
var _backup := PackedByteArray()
var _had_save := false
## 模擬網頁版觸控事件用：引擎記「上一次位置」的那個陣列（見 _web_touch）
var _web_slots: Array[Vector2] = []
var _fails := 0
## 夜戰的「正面黑暗視野」測試實際跑了幾次（地圖上找不到夠長的空地時會跳過）
var _night_front_runs := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _snap(shot: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(shot + ".png"))
	print("[ctest] saved ", shot)


func _check(what: String, ok: bool) -> void:
	if not ok:
		_fails += 1
	print("[ctest] ", "PASS" if ok else "FAIL", "  ", what)


func _map() -> WorldMap:
	return get_tree().current_scene as WorldMap


func _game() -> Game:
	return get_tree().current_scene as Game


func _wait_scene(want_game: bool) -> void:
	for i in 200:
		await get_tree().process_frame
		var s := get_tree().current_scene
		if s != null and s.is_node_ready() and ((s is Game) == want_game):
			await get_tree().process_frame
			return
	_check("scene change timed out", false)


## 只跑夜戰檢查（加上 --ctest-night）：每張地圖用靶場模式載入夜晚版本，不動存檔，一兩分鐘就跑完
func _run_night_only() -> void:
	await _wait(0.5)
	for map in ["desert", "town", "farm", "port", "forest", "quarry", "factory", "base", "city", "fortress"]:
		Campaign.battle = {}
		Campaign.debug_map = map
		Campaign.debug_sky = "night"
		var old := get_tree().current_scene
		get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)
		await _wait_new_game(old)
		var g := _game()
		g.player.god_mode = true
		g.start_game()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		await _wait(1.5)
		await _test_night(g, map, "n_" + map)
		g._leave()
	print("[ctest] done, failures=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)


## 只跑交戰檢查（加上 --ctest-combat=地圖,地圖）：每張地圖白天打一次、夜霧打兩次
func _run_combat_only(maps: PackedStringArray) -> void:
	await _wait(0.5)
	for map in maps:
		for i in 3:
			Campaign.battle = {}
			Campaign.debug_map = map
			Campaign.debug_sky = "day" if i == 0 else "night_fog"
			var old := get_tree().current_scene
			get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)
			await _wait_new_game(old)
			var g := _game()
			g.player.god_mode = true
			g.start_game()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			await _wait(1.5)
			await _test_combat(g, map, "c%d_%s" % [i, map])
			g._leave()
	print("[ctest] done, failures=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)


## 用靶場模式載入一張地圖並開始戰鬥（玩家無敵）
func _load_debug(map: String, sky: String, count := 10) -> Game:
	Campaign.battle = {}
	Campaign.debug_map = map
	Campaign.debug_sky = sky
	Campaign.debug_count = count
	var old := get_tree().current_scene
	get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)
	await _wait_new_game(old)
	var g := _game()
	g.player.god_mode = true
	g.start_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return g


## 只檢查兩張大型地圖（加上 --ctest-big）：部署、導航、取景截圖、俯視圖、幀數、交戰
func _run_big_only() -> void:
	await _wait(0.5)
	Campaign.force_raid = false
	for map in ["city", "fortress"]:
		for sky in ["day", "night"]:
			var t0 := Time.get_ticks_msec()
			var g := await _load_debug(map, sky, 99)
			var tag := "big_%s_%s" % [map, sky]
			print("[ctest] ", tag, " loaded in ", Time.get_ticks_msec() - t0, " ms, spawns=", g.level.spawns.size(),
				" enemies=", g.enemies_total, " nodes=", g.level.get_node("Generated").get_child(0).get_child_count())
			_check("%s: %d spawn slots, all %d deployed" % [tag, g.level.spawns.size(), g.enemies_total],
				g.level.spawns.size() >= 40 and g.enemies_total == g.level.spawns.size())
			await _wait(1.2)
			await _snap(tag + "_1_spawn")
			if sky == "day":
				var bad := _nav_bad(g)
				_check("%s: all spawn slots are walkable %s" % [tag, bad], bad == "")
			# 每個敵人都好好站在自己的出生點上（沒有卡進牆裡被擠開，也沒有掉下去）
			var off := ""
			for n in get_tree().get_nodes_in_group("enemies"):
				var e := n as Enemy
				var home := e.patrol_points[0]
				if e.stationary and (absf(e.global_position.y - home.y) > 0.5
						or Vector2(e.global_position.x - home.x, e.global_position.z - home.z).length() > 0.6):
					off += "%s%s " % [e.kind, home]
				elif not e.stationary and e.global_position.y < home.y - 0.6:
					off += "%s%s fell to %.1f " % [e.kind, home, e.global_position.y]
			_check("%s: every enemy stands where it was placed %s" % [tag, off], off == "")
			# 所有敵人都在活動時的幀數
			await _wait(2.5)
			print("[ctest] ", tag, " fps with ", g.enemies_total, " enemies at spawn: ", Engine.get_frames_per_second())
			var top := Camera3D.new()
			top.projection = Camera3D.PROJECTION_ORTHOGONAL
			top.size = g.level.half * 2.2
			top.far = 200.0
			g.add_child(top)
			top.global_position = Vector3(0, 90, 0)
			top.rotation_degrees = Vector3(-90, 0, 0)
			top.current = true
			g._ui_root.visible = false
			await _wait(0.3)
			await _snap(tag + "_2_overview")
			top.queue_free()
			g.player.cam.current = true
			g._ui_root.visible = true
			var views := _views(map)
			var worst := 999.0
			for i in views.size():
				if sky == "night" and i % 3 != 0:
					continue
				var v: Array = views[i]
				g._look(v[1], v[2], v[3])
				await _wait(0.6)
				worst = minf(worst, Engine.get_frames_per_second())
				await _snap("%s_3_%02d_%s" % [tag, i, v[0]])
			print("[ctest] ", tag, " lowest fps over the views: ", worst)
			if sky == "day":
				await _test_combat(g, map, tag)
				print("[ctest] ", tag, " fps in combat: ", Engine.get_frames_per_second())
			g._leave()
	print("[ctest] done, failures=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)


## 敵人正前方 dist 公尺、中間沒有東西擋住的位置；找不到回傳 Vector3.INF
func _front_spot(g: Game, e: Enemy, dist: float) -> Vector3:
	var space := g.get_world_3d().direct_space_state
	var fwd := -e.global_basis.z
	fwd.y = 0.0
	var p := e.global_position + fwd.normalized() * dist
	var eye := e.global_position + Vector3(0, 1.6, 0)
	if absf(p.x) > g.level.half - 2.0 or absf(p.z) > g.level.half - 2.0:
		return Vector3.INF
	for h in [0.4, 1.3]:
		var hh: float = h
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, p + Vector3(0, hh, 0), 1)).is_empty():
			return Vector3.INF
	# 腳下要有地面，而且和敵人差不多高
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.0, 0), p + Vector3(0, -1.0, 0), 1))
	if down.is_empty():
		return Vector3.INF
	return p


## 找一個正前方有空地的敵人（必要時把他轉個方向）。回傳 [敵人, 他面前 dist 公尺的位置]
func _face_off(g: Game, dist: float, skip: Array) -> Array:
	for turn in 8:
		for n in get_tree().get_nodes_in_group("enemies"):
			var e := n as Enemy
			if skip.has(e) or e.state == Enemy.St.DEAD or e.stationary or e.global_position.y > 0.6:
				continue
			var yaw0 := e.rotation.y
			e.rotation.y = yaw0 + turn * TAU / 8.0
			e.force_update_transform()
			var p := _front_spot(g, e, dist)
			if p != Vector3.INF:
				return [e, p]
			e.rotation.y = yaw0
	return []


## 找一條開闊的直線（投擲測試用）：回傳 [位置, 水平角（度）]
func _open_lane(g: Game, length: float) -> Array:
	var space := g.get_world_3d().direct_space_state
	for gx in range(-24, 25, 4):
		for gz in range(-24, 25, 4):
			var p := Vector3(gx, 0.1, gz)
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 3.0, 0), p + Vector3(0, -1.0, 0), 1))
			if down.is_empty() or absf((down["position"] as Vector3).y) > 0.2:
				continue
			for k in 8:
				var yaw := k * 45.0
				var dir := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(yaw))
				var end := p + dir * length
				if absf(end.x) > g.level.half - 3.0 or absf(end.z) > g.level.half - 3.0:
					continue
				var ok := true
				for h in [0.4, 1.6, 4.5]:
					var hh: float = h
					if not space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, hh, 0), end + Vector3(0, hh, 0), 1)).is_empty():
						ok = false
						break
				if ok:
					return [p, yaw]
	return []


## 讓玩家站在 pos、面向 target
func _look_at(g: Game, pos: Vector3, target: Vector3) -> void:
	var to := target - (pos + Vector3(0, 1.6, 0))
	g._look(pos, rad_to_deg(atan2(-to.x, -to.z)), rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length())))


## 只測投擲物（加上 --ctest-nade）：玩家丟、三種效果、敵人丟、HUD 與觸控按鈕
func _run_nade_only() -> void:
	await _wait(0.5)
	Campaign.force_raid = false
	var g := await _load_debug("desert", "day")
	var pl := g.player
	await _wait(1.0)
	for n in get_tree().get_nodes_in_group("enemies"):
		n.set_physics_process(false)
	_check("range mode carries one of each grenade (%s)" % pl.grenades,
		pl.grenade_count("frag") == 1 and pl.grenade_count("flash") == 1 and pl.grenade_count("smoke") == 1
		and pl.grenade_sel == "frag")
	await _snap("n01_hud")

	# ---- 玩家丟手榴彈：往前丟，落在空地上爆炸 ----
	var lane := _open_lane(g, 28.0)
	_check("found an open lane to throw down", lane.size() == 2)
	var from: Vector3 = lane[0] if lane.size() == 2 else Vector3(0, 0.1, 26)
	g._look(from, float(lane[1]) if lane.size() == 2 else 0.0, 8.0)
	await _wait(0.3)
	await _tap("grenade")
	await _wait(0.12)
	await _snap("n02_throw_anim")
	await _wait(0.3)
	_check("G throws the selected grenade (live %d, frag left %d, now holding %s)" % [
		Grenade.live.size(), pl.grenade_count("frag"), pl.grenade_sel],
		Grenade.live.size() == 1 and pl.grenade_count("frag") == 0 and pl.grenade_sel == "flash")
	var thrown: Grenade = Grenade.live[0] if Grenade.live.size() > 0 else null
	await _wait(0.5)
	await _snap("n03_in_flight")
	var land := Vector3.ZERO
	for i in 240:
		if thrown == null or not is_instance_valid(thrown):
			break
		land = thrown.global_position
		await get_tree().process_frame
	await _snap("n04_explosion")
	print("[ctest] frag landed ", snappedf(Vector2(land.x - from.x, land.z - from.z).length(), 0.1), " m away at ", land.snappedf(0.1))
	_check("the grenade flew 10-30 m and went off", Grenade.live.is_empty()
		and Vector2(land.x - from.x, land.z - from.z).length() > 10.0 and Vector2(land.x - from.x, land.z - from.z).length() < 30.0)
	# T 切換種類
	await _tap("grenade_next")
	await _wait(0.1)
	_check("T cycles to the next kind in stock (%s)" % pl.grenade_sel, pl.grenade_sel == "smoke")
	await _tap("grenade_next")
	await _wait(0.1)
	_check("T skips the kind that ran out (%s)" % pl.grenade_sel, pl.grenade_sel == "flash")
	await _wait(0.6)

	# ---- 手榴彈的殺傷：貼著敵人爆炸會炸死，遠處的沒事，隔著牆的沒事 ----
	var foes: Array[Enemy] = []
	for n in get_tree().get_nodes_in_group("enemies"):
		foes.append(n as Enemy)
	var victim: Enemy = null
	for e in foes:
		if not e.stationary:
			victim = e
			break
	var far_one: Enemy = null
	for e in foes:
		if e != victim and e.global_position.distance_to(victim.global_position) > 12.0:
			far_one = e
			break
	var far_hp := far_one.hp
	var kills0 := g.kills
	Grenade.throw(g.world, "frag", victim.global_position + Vector3(1.2, 0.4, 0.4), Vector3.ZERO, pl, false, 0.25)
	await _wait(0.7)
	_check("frag next to an enemy kills it (kills %d -> %d), one 12 m away is untouched (%.0f -> %.0f)" % [
		kills0, g.kills, far_hp, far_one.hp],
		g.kills == kills0 + 1 and victim.death_cause == "grenade" and far_one.hp == far_hp)
	# 對玩家的傷害：3 公尺外爆炸會受傷但不會死；20 公尺外沒事
	pl.god_mode = false
	pl.hp = 100
	g._look(Vector3(20, 0.1, 26), 0.0, 0.0)
	await _wait(0.2)
	Grenade.throw(g.world, "frag", pl.global_position + Vector3(0, 0.3, -3.0), Vector3.ZERO, pl, false, 0.2)
	await _wait(0.12)
	await _snap("n05_warning")
	await _wait(0.5)
	var hp_near := pl.hp
	Grenade.throw(g.world, "frag", pl.global_position + Vector3(0, 0.3, -20.0), Vector3.ZERO, pl, false, 0.2)
	await _wait(0.6)
	_check("frag 3 m away hurts but does not kill (hp %d), 20 m away does nothing (hp %d)" % [hp_near, pl.hp],
		hp_near < 75 and hp_near > 0 and pl.hp == hp_near)
	pl.hp = 100
	pl.god_mode = true

	# ---- 閃光彈：正面被閃的敵人看不見玩家，時間到了才恢復 ----
	var pair := _face_off(g, 9.0, [victim])
	_check("found an enemy with open ground in front of it", pair.size() == 2)
	if pair.size() == 2:
		var e1: Enemy = pair[0]
		var spot: Vector3 = pair[1]
		_look_at(g, spot, e1.global_position + Vector3(0, 1.4, 0))
		await _wait(0.2)
		Grenade.throw(g.world, "flash", e1.global_position + (spot - e1.global_position).normalized() * 3.0
			+ Vector3(0, 0.4, 0), Vector3.ZERO, pl, false, 0.2)
		await _wait(0.3)
		await _snap("n06_flash_whiteout")
		_check("flash in front of an enemy blinds it; facing it also whites out the player (%.2f)" % g.hud.white_out(),
			e1.is_blind() and g.hud.white_out() > 0.6)
		# 閃到之後才讓他開始行動：他應該看不到站在面前的玩家
		e1.set_physics_process(true)
		await _wait(1.6)
		_check("blinded enemy does not notice a player standing in front of it (state %d), and can be executed" % e1.state,
			e1.state != Enemy.St.COMBAT and e1.can_be_executed())
		await _snap("n07_blinded_enemy")
		var woke := false
		for i in 40:
			await _wait(0.25)
			if e1.state == Enemy.St.COMBAT:
				woke = true
				break
		_check("once the blindness wears off it spots the player again; screen is clear (%.2f)" % g.hud.white_out(),
			woke and g.hud.white_out() < 0.05)
		e1.set_physics_process(false)
		# 背對閃光的玩家只會被閃一下
		g._look(spot, rad_to_deg(pl.yaw) + 180.0, 0.0)
		await _wait(0.2)
		Grenade.throw(g.world, "flash", spot + (e1.global_position - spot).normalized() * 4.0 + Vector3(0, 0.4, 0),
			Vector3.ZERO, pl, false, 0.2)
		await _wait(0.3)
		_check("a flash behind your back barely affects you (%.2f)" % g.hud._white, g.hud._white < 1.3)
		await _wait(1.5)

	# ---- 煙霧彈：煙擋住敵人的視線，散掉之後又看得到 ----
	pair = _face_off(g, 12.0, [victim, pair[0] if pair.size() == 2 else null])
	_check("found a second enemy with open ground in front of it", pair.size() == 2)
	if pair.size() == 2:
		var e2: Enemy = pair[0]
		var spot2: Vector3 = pair[1]
		_look_at(g, spot2, e2.global_position + Vector3(0, 1.4, 0))
		await _wait(0.3)
		e2._perceive()
		var saw := e2._sees
		var mid := (e2.global_position + spot2) * 0.5
		Grenade.throw(g.world, "smoke", mid + Vector3(0, 0.3, 0), Vector3.ZERO, pl, false, 0.1)
		await _wait(3.2)
		e2._perceive()
		await _snap("n08_smoke")
		_check("smoke between us blocks the enemy's sight (saw %s -> %s, %d cloud)" % [saw, e2._sees, Grenade.smokes.size()],
			saw and not e2._sees and Grenade.smokes.size() == 1)
		# 從側面繞過煙霧就看得到
		var side := (spot2 - e2.global_position).normalized().cross(Vector3.UP) * 9.0
		_check("smoke only blocks lines that pass through it",
			not Grenade.smoke_blocks(e2.global_position + Vector3(0, 1.6, 0) + side, spot2 + Vector3(0, 1.3, 0) + side))
		await _wait(float(Grenade.KINDS["smoke"]["life"]) - 2.6)
		e2._perceive()
		_check("when the smoke clears the enemy can see again (%s, %d cloud)" % [e2._sees, Grenade.smokes.size()],
			e2._sees and Grenade.smokes.is_empty())

		# ---- 敵人丟手榴彈：玩家躲著不出來時丟向最後看到的位置 ----
		e2.set_physics_process(true)
		e2.take_hit(0.0, "body", Vector3.FORWARD, pl.global_position)
		await _wait(0.4)
		e2.set_physics_process(false)
		e2.grenades = 1
		e2.mode = Enemy.Mode.HIDE
		e2._sees = false
		e2._lost_t = 3.0
		e2._last_known = pl.global_position
		Enemy.grenade_cd = 5.0
		e2._nade_try = 0.0
		e2._try_grenade(0.1)
		_check("no enemy grenade while the shared cooldown runs", Grenade.live.is_empty() and e2.grenades == 1)
		Enemy.grenade_cd = 0.0
		e2._nade_try = 0.0
		e2._try_grenade(0.1)
		print("[ctest] enemy thrower: state ", e2.state, " mode ", e2.mode, " dist ",
			snappedf(e2.global_position.distance_to(pl.global_position), 0.1))
		_check("enemy lobs its grenade at the player's last known position (cooldown now %.0f s)" % Enemy.grenade_cd,
			Grenade.live.size() == 1 and Grenade.live[0].from_enemy and e2.grenades == 0 and Enemy.grenade_cd > 10.0)
		var eg: Grenade = Grenade.live[0] if Grenade.live.size() > 0 else null
		var rest := Vector3.INF
		var warned := false
		pl.god_mode = false
		pl.hp = 100
		var foe_hp := e2.hp
		for i in 400:
			if eg == null or not is_instance_valid(eg):
				break
			rest = eg.global_position
			if not warned and rest.distance_to(pl.global_position) < 6.0 and eg.linear_velocity.length() < 3.0:
				warned = true
				await _snap("n09_enemy_grenade_warning")
			await get_tree().process_frame
		await _snap("n10_enemy_grenade_blast")
		print("[ctest] enemy grenade came to rest ", snappedf(rest.distance_to(pl.global_position), 0.1), " m from the player; hp ", pl.hp)
		_check("it lands within 5 m of the player and hurts if you stay put (hp %d)" % pl.hp,
			rest.distance_to(pl.global_position) < 5.0 and pl.hp < 100 and pl.hp > 0)
		_check("enemy grenades do not hurt their own side (%.0f -> %.0f)" % [foe_hp, e2.hp], e2.hp == foe_hp)
		pl.hp = 100
		pl.god_mode = true

	# ---- 觸控介面的投擲按鈕 ----
	pl.grenades = {"frag": 1, "flash": 1, "smoke": 1}
	pl.grenade_sel = "frag"
	g._force_touch = true
	g.set_touch_mode(true)
	g._look(Vector3(0, 0.1, 26), 0.0, 0.0)
	await _wait(0.4)
	await _snap("n11_touch")
	var ft := get_viewport().get_final_transform()
	var sz := g.touch.size
	var btn: Vector2 = ft * Vector2(sz.x - 498, sz.y - 238)
	g._touch(6, btn, true)
	await _wait(0.06)
	g._touch(6, btn, false)
	await _wait(0.2)
	_check("touch: the switch button changes the kind (%s)" % pl.grenade_sel, pl.grenade_sel == "flash")
	btn = ft * Vector2(sz.x - 410, sz.y - 285)
	g._touch(6, btn, true)
	await _wait(0.06)
	g._touch(6, btn, false)
	await _wait(0.5)
	_check("touch: the throw button throws it (flash left %d)" % pl.grenade_count("flash"), pl.grenade_count("flash") == 0)
	g.set_touch_mode(false)
	g._leave()
	print("[ctest] done, failures=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)


## 只測突襲事件（加上 --ctest-raid）：三張地圖各來一次直升機垂降
func _run_raid_only() -> void:
	await _wait(0.5)
	Campaign.force_raid = true
	for map in ["desert", "city", "fortress"]:
		var g := await _load_debug(map, "day" if map != "city" else "night", 10)
		var pl := g.player
		var tag: String = "r_" + str(map)
		await _wait(1.0)
		var total0 := g.enemies_total
		_check("%s: a raid of %d is scheduled, not started yet" % [tag, g.raid_count], g.raid_count == 6 and not g.raid_started)
		g._raid_at = g.elapsed + 0.5
		await _wait(1.0)
		var heli := g.world.get_node_or_null("Helicopter") as Helicopter
		_check("%s: the helicopter arrives and the reinforcements count as garrison (%d -> %d)" % [tag, total0, g.enemies_total],
			g.raid_started and heli != null and g.enemies_total == total0 + 6 and g.enemies_alive == total0 + 6)
		if heli == null:
			g._leave()
			continue
		var drop := heli.drop_pos
		var nav := g.level.nav_region.get_navigation_map()
		var d := Vector2(drop.x - pl.global_position.x, drop.z - pl.global_position.z).length()
		print("[ctest] ", tag, " drop point ", drop.snappedf(0.1), " ", snappedf(d, 0.1), " m from the player")
		_check("%s: drop point is 18-45 m away, on the navmesh" % tag,
			d > 18.0 and d < 45.0 and NavigationServer3D.map_get_closest_point(nav, drop).distance_to(drop) < 0.8)
		# 看著直升機飛進來、懸停、垂降
		var shots := {3.0: "_1_approach", 8.2: "_2_ropes", 10.4: "_3_rappel", 12.6: "_4_rappel2"}
		var t := 0.0
		var saw_rappel := 0
		while t < 17.0:
			await _wait(0.2)
			t += 0.2
			if is_instance_valid(heli):
				_look_at(g, pl.global_position, heli.global_position + Vector3(0, -5.0, 0))
			for n in get_tree().get_nodes_in_group("enemies"):
				if (n as Enemy).is_rappelling():
					saw_rappel += 1
			for k in shots.keys():
				if t >= float(k) and t < float(k) + 0.2:
					await _snap(tag + str(shots[k]))
		var raiders: Array[Enemy] = []
		var bad := ""
		for n in get_tree().get_nodes_in_group("enemies"):
			var e := n as Enemy
			if not str(e.name).begins_with("Raider"):
				continue
			raiders.append(e)
			# 落地後會離開空降點去找玩家，所以只檢查沒有掛在半空中、也沒有掉出地圖
			if e.is_rappelling() or e.global_position.y > drop.y + 1.0 or e.global_position.y < -0.5:
				bad += "%s y=%.1f " % [e.name, e.global_position.y]
			if e.state == Enemy.St.PATROL:
				bad += "%s still patrolling " % e.name
		_check("%s: all 6 rappelled down and went looking for the player (rappel frames %d) %s" % [tag, saw_rappel, bad],
			raiders.size() == 6 and saw_rappel > 10 and bad == "")
		await _snap(tag + "_5_landed")
		await _wait(9.0)
		_check("%s: the helicopter flies off afterwards" % tag, not is_instance_valid(heli) or heli.phase == Helicopter.Phase.OUT)
		# 原本的守軍全滅還不算贏，要連增援一起殲滅
		for n in get_tree().get_nodes_in_group("enemies"):
			var e := n as Enemy
			if not str(e.name).begins_with("Raider"):
				e.take_hit(9999.0, "body", Vector3.FORWARD, pl.global_position)
		await _wait(0.5)
		_check("%s: garrison wiped out but the raid is still alive -> battle goes on (%d left)" % [tag, g.enemies_alive],
			g.state == Game.GS.PLAYING and g.enemies_alive == 6)
		for e in raiders:
			if is_instance_valid(e):
				e.take_hit(9999.0, "body", Vector3.FORWARD, pl.global_position)
		await _wait(0.5)
		_check("%s: killing the raiders wins the battle" % tag, g.state == Game.GS.WON)
		await _wait(2.0)
		g._leave()
	# 靶場模式沒加 --raid 就不會有突襲
	Campaign.force_raid = false
	var g2 := await _load_debug("desert", "day")
	_check("no raid when it is switched off", g2.raid_count == 0)
	g2._leave()
	print("[ctest] done, failures=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)


## 照 Godot 網頁版的方式送出一次觸控事件（手機上玩的是網頁版）。
## 瀏覽器一次事件只列出「這次有變化的手指」，引擎把上一次的位置記在「這次事件裡的第幾個」而不是「哪一根手指」，
## 所以兩根手指同時滑動時，事件裡的 relative 會拿另一根手指的位置去減——這裡原樣重現。
## kind：0 按下、1 放開、2 滑動；changed：[[手指編號, 畫布座標], ...]
func _web_touch(g: Game, kind: int, changed: Array) -> void:
	var ft := g.get_viewport().get_final_transform()
	for i in changed.size():
		var id: int = changed[i][0]
		var canvas_pos: Vector2 = changed[i][1]
		var pos: Vector2 = ft * canvas_pos
		while _web_slots.size() <= i:
			_web_slots.append(Vector2.ZERO)
		if kind == 2:
			g._touch_drag(id, pos, pos - _web_slots[i])
		else:
			g._touch(id, pos, kind == 0)
		_web_slots[i] = pos


## 只測手機的多指觸控（加上 --ctest-touch）：一手推搖桿、一手滑視角，視角只能跟著右手走
func _run_touch_only() -> void:
	await _wait(0.5)
	var g := await _load_debug("desert", "day", 1)
	for n in get_tree().get_nodes_in_group("enemies"):
		n.set_physics_process(false)
	g.set_touch_mode(true)
	await _wait(0.3)
	g.hud.show_start()
	await _wait(0.2)
	await _snap("t0_briefing")
	g.hud.hide_menu()
	var pl := g.player
	var tc := g.touch
	var sz := tc.size
	var joy := Vector2(150, sz.y - 150)
	var look := Vector2(sz.x * 0.62, sz.y * 0.4)
	var per_px := rad_to_deg(tc.look_sens * pl.sens_scale)
	print("[ctest] touch canvas ", sz, ", ", snappedf(per_px, 0.001), " deg per pixel")

	# ---- 單指滑視角（對照組）
	g._look(Vector3(0, 0.1, 14), 0.0, 0.0)
	_web_slots.clear()
	_web_touch(g, 0, [[1, look]])
	await _wait(0.05)
	for i in 20:
		_web_touch(g, 2, [[1, look + Vector2((i + 1) * 6.0, 0)]])
		await _wait(0.02)
	_web_touch(g, 1, [[1, look + Vector2(120, 0)]])
	await _wait(0.1)
	var one := rad_to_deg(pl.yaw)
	_check("touch: one finger dragging 120 px turns the view %.1f deg (%.1f)" % [-120.0 * per_px, one],
		absf(one + 120.0 * per_px) < 0.5 and absf(rad_to_deg(pl.pitch)) < 0.5)

	# ---- 左手推搖桿（一直在動）、右手同時滑視角
	g._look(Vector3(0, 0.1, 14), 0.0, 0.0)
	_web_slots.clear()
	var start := pl.global_position
	_web_touch(g, 0, [[0, joy]])
	await _wait(0.05)
	_web_touch(g, 0, [[1, look]])
	await _wait(0.05)
	var worst := 0.0
	var prev_yaw := 0.0
	var jp := joy
	var lp := look
	for i in 40:
		# 搖桿往前推著、左右晃；視角穩定往右滑，每步 3 像素
		jp = joy + Vector2(sin(i * 0.5) * 30.0, -70.0)
		lp = look + Vector2((i + 1) * 3.0, 0)
		match i % 3:
			0:
				_web_touch(g, 2, [[0, jp], [1, lp]])
			1:
				_web_touch(g, 2, [[1, lp]])
			_:
				_web_touch(g, 2, [[1, lp], [0, jp]])
		await _wait(0.02)
		var now := rad_to_deg(pl.yaw)
		worst = maxf(worst, absf(now - prev_yaw))
		prev_yaw = now
	var two := rad_to_deg(pl.yaw)
	var pitch := rad_to_deg(pl.pitch)
	print("[ctest] touch two fingers: yaw ", snappedf(two, 0.1), " (want ", snappedf(-120.0 * per_px, 0.1), "), pitch ",
		snappedf(pitch, 0.1), ", biggest single jump ", snappedf(worst, 0.1), " deg (a 3 px step is ", snappedf(3.0 * per_px, 0.01), ")")
	_check("touch: moving and looking at once, the view follows only the looking finger (yaw %.1f, want %.1f)" % [
		two, -120.0 * per_px], absf(two + 120.0 * per_px) < 0.5)
	_check("touch: ...with no vertical drift (pitch %.1f) and no jumps (worst step %.2f deg)" % [pitch, worst],
		absf(pitch) < 0.5 and worst < 3.0 * per_px * 2.5)
	_check("touch: the joystick still reads the left thumb (%.2f, %.2f)" % [pl.touch_move.x, pl.touch_move.y],
		pl.touch_move.y < -0.7 and pl.touch_move.distance_to(((jp - joy) / TouchControls.JOY_RADIUS).limit_length(1.0)) < 0.05)
	await _wait(0.4)
	_check("touch: and the player actually walked (%.1f m)" % pl.global_position.distance_to(start),
		pl.global_position.distance_to(start) > 0.5)

	# ---- 左邊是移動專用區：搖桿按著的時候，再有手指落在左邊也不會轉視角
	var yaw0 := pl.yaw
	var stray := Vector2(sz.x * 0.3, sz.y * 0.35)
	_web_touch(g, 0, [[2, stray]])
	await _wait(0.03)
	for i in 10:
		_web_touch(g, 2, [[2, stray + Vector2((i + 1) * 12.0, (i + 1) * 5.0)]])
		await _wait(0.02)
	_web_touch(g, 1, [[2, stray + Vector2(120, 50)]])
	await _wait(0.05)
	_check("touch: a stray touch in the movement zone does not turn the view (%.2f deg)" % rad_to_deg(pl.yaw - yaw0),
		is_equal_approx(pl.yaw, yaw0))
	_check("touch: ...and does not disturb the joystick", pl.touch_move.y < -0.7)

	# ---- 放開搖桿就停；視角那根手指繼續有效
	_web_touch(g, 1, [[0, jp]])
	await _wait(0.05)
	_check("touch: letting go of the joystick stops the movement input", pl.touch_move == Vector2.ZERO)
	yaw0 = pl.yaw
	_web_touch(g, 2, [[1, lp + Vector2(30, 0)]])
	await _wait(0.05)
	_check("touch: the looking finger keeps working after the other one lifts (%.2f deg, want %.2f)" % [
		rad_to_deg(pl.yaw - yaw0), -30.0 * per_px], absf(rad_to_deg(pl.yaw - yaw0) + 30.0 * per_px) < 0.3)
	_web_touch(g, 1, [[1, lp + Vector2(30, 0)]])

	# ---- 按住射擊鍵拖曳（壓槍）＋ 搖桿
	g._look(Vector3(0, 0.1, 14), 0.0, 0.0)
	_web_slots.clear()
	var fire := Vector2(sz.x - 165, sz.y - 170)
	_web_touch(g, 0, [[0, joy]])
	await _wait(0.03)
	_web_touch(g, 0, [[1, fire]])
	await _wait(0.03)
	for i in 20:
		_web_touch(g, 2, [[0, joy + Vector2(cos(i * 0.7) * 40.0, -60.0)], [1, fire + Vector2(-(i + 1) * 3.0, 0)]])
		await _wait(0.02)
	_web_touch(g, 1, [[1, fire + Vector2(-60, 0)]])
	_web_touch(g, 1, [[0, joy]])
	await _wait(0.2)
	# 開槍有後座力，所以只看水平方向
	_check("touch: dragging on the fire button while moving aims by that finger only (yaw %.1f, want %.1f)" % [
		rad_to_deg(pl.yaw), 60.0 * per_px], absf(rad_to_deg(pl.yaw) - 60.0 * per_px) < 0.5)
	_check("touch: nothing is left held down", tc._roles.is_empty() and not Input.is_action_pressed("fire")
		and pl.touch_move == Vector2.ZERO)

	# ---- 搖桿上方的射擊鍵（左手開槍，右手瞄準）
	g._look(Vector3(0, 0.1, 14), 0.0, 0.0)
	_web_slots.clear()
	var ws := pl.weapons
	ws.switch_to(1)
	await _wait(1.0)
	var fire_l := Vector2(TouchControls.JOY_HOME.x, sz.y - TouchControls.JOY_HOME.y - TouchControls.FIRE_L_UP)
	_check("touch: the left fire button sits clear above the joystick, inside the movement zone",
		fire_l.y + 52.0 < joy.y - TouchControls.JOY_RADIUS and fire_l.x < sz.x * TouchControls.MOVE_ZONE and fire_l.y - 52.0 > 180.0)
	await _snap("t1_touch_ui")
	var shots := ws.shots_total
	_web_touch(g, 0, [[0, fire_l]])
	await _wait(0.5)
	_check("touch: holding the left fire button fires (%d shots), and it is not taken for the joystick" % (ws.shots_total - shots),
		ws.shots_total - shots >= 2 and tc._joy_idx == -1 and pl.touch_move == Vector2.ZERO)
	await _snap("t2_left_fire_held")
	# 右手同時滑視角：只有右手那根手指轉視角
	_web_touch(g, 0, [[1, look]])
	await _wait(0.03)
	for i in 20:
		_web_touch(g, 2, [[0, fire_l + Vector2(sin(i * 0.8) * 10.0, cos(i * 0.8) * 10.0)], [1, look + Vector2((i + 1) * 3.0, 0)]])
		await _wait(0.02)
	_check("touch: left thumb fires while the right one aims (yaw %.1f, want %.1f)" % [rad_to_deg(pl.yaw), -60.0 * per_px],
		absf(rad_to_deg(pl.yaw) + 60.0 * per_px) < 0.5 and Input.is_action_pressed("fire"))
	_web_touch(g, 1, [[1, look + Vector2(60, 0)]])
	# 左手的射擊鍵自己拖曳不會轉視角
	yaw0 = pl.yaw
	for i in 8:
		_web_touch(g, 2, [[0, fire_l + Vector2((i + 1) * 6.0, 0)]])
		await _wait(0.02)
	_check("touch: dragging on the left fire button does not turn the view", is_equal_approx(pl.yaw, yaw0))
	# 兩顆射擊鍵一起按，放開一顆還在開火，兩顆都放開才停
	_web_touch(g, 0, [[1, fire]])
	await _wait(0.1)
	_web_touch(g, 1, [[0, fire_l]])
	await _wait(0.1)
	var still := Input.is_action_pressed("fire")
	_web_touch(g, 1, [[1, fire]])
	await _wait(0.1)
	_check("touch: with both fire buttons held, letting one go keeps firing; both released stops",
		still and not Input.is_action_pressed("fire"))
	shots = ws.shots_total
	await _wait(0.4)
	_check("touch: no more shots after release", ws.shots_total == shots)
	# 搖桿 + 左手射擊鍵（兩根手指都在左邊）
	_web_slots.clear()
	_web_touch(g, 0, [[0, joy]])
	await _wait(0.03)
	_web_touch(g, 2, [[0, joy + Vector2(0, -70)]])
	_web_touch(g, 0, [[1, fire_l]])
	shots = ws.shots_total
	await _wait(0.4)
	_check("touch: joystick and left fire button work together (move %.2f, %d shots)" % [pl.touch_move.y, ws.shots_total - shots],
		pl.touch_move.y < -0.7 and ws.shots_total > shots)
	# 暫停之類的情況：全部放開
	tc.release_all()
	_check("touch: release_all lets go of everything", tc._roles.is_empty() and not Input.is_action_pressed("fire")
		and pl.touch_move == Vector2.ZERO)
	g.set_touch_mode(false)
	g._leave()
	print("[ctest] done, failures=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)


## 擷取畫面右下方（槍模所在的區域）並縮小，之後拼成一張連環圖
func _grab_vm() -> Image:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var part := img.get_region(Rect2i(img.get_width() * 0.3, img.get_height() * 0.22,
		img.get_width() * 0.7, img.get_height() * 0.78))
	part.resize(448, 280, Image.INTERPOLATE_BILINEAR)
	return part


func _save_sheet(frames: Array, shot: String, cols := 4) -> void:
	if frames.is_empty():
		return
	var rows := int(ceil(frames.size() / float(cols)))
	var sheet := Image.create(448 * cols, 280 * rows, false, Image.FORMAT_RGBA8)
	for i in frames.size():
		var f: Image = frames[i]
		f.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(f, Rect2i(0, 0, 448, 280), Vector2i((i % cols) * 448, (i / cols) * 280))
	sheet.save_png(out_dir.path_join(shot + ".png"))
	print("[ctest] saved ", shot)


## 只拍槍模動畫（加上 --ctest-anim）：小刀、各把槍的換彈過程，拼成連環圖方便檢查
func _run_anim_only() -> void:
	await _wait(0.5)
	Campaign.battle = {}
	Campaign.debug_map = "desert"
	Campaign.debug_sky = "day"
	var old := get_tree().current_scene
	get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)
	await _wait_new_game(old)
	var g := _game()
	g.player.god_mode = true
	g.start_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(1.0)
	# 找個安靜的角落，面向牆壁
	g._look(Vector3(27, 0.1, 27), 200.0, 0.0)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.process_mode = Node.PROCESS_MODE_DISABLED
	var ws := g.player.weapons
	# 小刀：待機與揮擊
	ws.switch_to(ws.knife_index)
	await _wait(0.9)
	var frames: Array = [await _grab_vm()]
	ws._fire(ws.current_data())
	for t in [0.08, 0.08, 0.1]:
		await _wait(t)
		frames.append(await _grab_vm())
	await _save_sheet(frames, "a_knife")
	await _snap("a_knife_full")
	# 每把槍：空倉換彈（8 格）＋ 還有子彈時換彈（4 格）
	for i in 4:
		var d := ws.data[i]
		ws.switch_to(i)
		await _wait(1.0)
		frames = [await _grab_vm()]
		if d.shell_reload:
			ws.mags[i] = d.mag_size - 3
			ws.start_reload()
			for k in 11:
				await _wait(0.2)
				frames.append(await _grab_vm())
			_check("%s: shell reload filled the tube (%d / %d)" % [d.id, ws.mags[i], d.mag_size], ws.mags[i] == d.mag_size)
		else:
			ws.mags[i] = 0
			ws.start_reload()
			var total := ws._reload_total
			for k in 11:
				await _wait(total / 11.5)
				frames.append(await _grab_vm())
			await _wait(0.4)
			_check("%s: empty reload refilled the magazine" % d.id,
				ws.mags[i] == d.mag_size and ws.state == WeaponSystem.St.READY)
			await _save_sheet(frames, "a_reload_%s_empty" % d.id)
			frames = []
			ws.mags[i] = d.mag_size - 2
			ws.start_reload()
			var t2 := ws._reload_total
			_check("%s: reloading with rounds left takes %.2f s (empty %.2f s)" % [d.id, t2, total], t2 <= total)
			for k in 4:
				await _wait(t2 / 4.3)
				frames.append(await _grab_vm())
			await _wait(0.5)
		await _save_sheet(frames, "a_reload_%s" % d.id)
	# 狙擊槍開槍後拉栓、手槍打到空倉
	ws.switch_to(2)
	await _wait(1.0)
	ws._fire(ws.current_data())
	frames = []
	for k in 8:
		await _wait(0.15)
		frames.append(await _grab_vm())
	await _save_sheet(frames, "a_sniper_bolt")
	ws.switch_to(0)
	await _wait(0.8)
	ws.mags[0] = 1
	ws.reserves[0] = 0
	ws._fire(ws.current_data())
	await _wait(0.5)
	await _save_sheet([await _grab_vm()], "a_pistol_empty", 1)
	print("[ctest] done, failures=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)


## 測試時讓敵人暫時不理會屍體（潛行、夜戰、投擲物的檢查需要安靜的戰場），或恢復正常
func _ignore_corpses(on: bool) -> void:
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		e._corpse_tick = -100000000 if on else 0


## 屍體測試：記下每一次「發現屍體」的回報
var g_found: Array = []


func _note_corpse(_who: Enemy, corpse: Enemy) -> void:
	g_found.append(corpse)


## 用一台獨立的攝影機近拍（不會被玩家手上的槍和介面擋住）；拍完呼叫 _cam_off()
var _cam: Camera3D


func _cam_on(g: Game, pos: Vector3, target: Vector3) -> void:
	if _cam == null or not is_instance_valid(_cam):
		_cam = Camera3D.new()
		_cam.fov = 55.0
		g.add_child(_cam)
	_cam.look_at_from_position(pos, target)
	_cam.current = true
	g._ui_root.visible = false


func _cam_off(g: Game) -> void:
	if _cam != null and is_instance_valid(_cam):
		_cam.queue_free()
	_cam = null
	g.player.cam.current = true
	g._ui_root.visible = true


## 擊殺紀錄最新的一行字
func _last_feed(g: Game) -> String:
	var n := g.hud._feed.get_child_count()
	if n == 0:
		return ""
	var row := g.hud._feed.get_child(n - 1) as Label
	return row.text if row != null else ""


## 模型所有零件在世界座標裡最低與最高的 y
func _y_span(root: Node3D) -> Vector2:
	var lo := INF
	var hi := -INF
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if not mi.visible:
			continue
		var box := mi.get_aabb()
		for i in 8:
			var c := mi.global_transform * box.get_endpoint(i)
			lo = minf(lo, c.y)
			hi = maxf(hi, c.y)
	return Vector2(lo, hi)


## 把一個敵人搬到 at、面向 yaw，用指定的方式殺掉，拍下倒地途中與倒地後的畫面。回傳倒地的姿勢名稱。
func _kill_shot(g: Game, e: Enemy, at: Vector3, yaw: float, how: String, tag: String) -> String:
	e.set_physics_process(false)
	e.global_position = at
	e.rotation.y = yaw
	e.velocity = Vector3.ZERO
	e.force_update_transform()
	var back := e.global_basis.z
	var side := e.global_basis.x
	_cam_on(g, at + side * 3.0 - back * 2.2 + Vector3(0, 1.5, 0), at + Vector3(0, 0.6, 0))
	await _wait(0.3)
	var from := at - back * 6.0
	match how:
		"front":
			e.take_hit(9999.0, "body", back, from)
		"behind":
			e.take_hit(9999.0, "body", -back, from)
		"side":
			e.take_hit(9999.0, "body", side, from)
		"head":
			e.take_hit(9999.0, "head", back, from)
		"grenade":
			e.take_hit(9999.0, "body", back, from, "grenade")
		_:
			e.execute_kill(-back)
	await _wait(0.2)
	await _snap(tag + "_a")
	await _wait(0.22)
	await _snap(tag + "_b")
	await _wait(1.4)
	_cam_on(g, e.corpse_pos + side * 2.4 - back * 1.6 + Vector3(0, 2.0, 0), e.corpse_pos + Vector3(0, 0.1, 0))
	await _wait(0.25)
	await _snap(tag + "_c")
	_cam_off(g)
	var span := _y_span(e._model)
	print("[ctest] death '", how, "' -> pose ", e.death_pose, ", body spans y ", snappedf(span.x - at.y, 0.01),
		" .. ", snappedf(span.y - at.y, 0.01), ", gun at y ", snappedf(e._gun.global_position.y - at.y, 0.01))
	_check("death %s: the body stays on the field, lying on the ground (pose %s, %.2f .. %.2f m)" % [
		how, e.death_pose, span.x - at.y, span.y - at.y],
		is_instance_valid(e) and Enemy.corpses.has(e) and not e.is_physics_processing()
		and span.x - at.y > -0.25 and span.y - at.y < (1.15 if e.death_pose == "heap" else 0.8))
	_check("death %s: the gun fell out of its hands onto the ground" % how,
		e._gun.get_parent() == g.world and e._gun.global_position.y - at.y < 0.2)
	return e.death_pose


## 只測部位破壞、死亡動作、屍體與消音管（加上 --ctest-limb）
func _run_limb_only() -> void:
	await _wait(0.5)
	Campaign.force_raid = false
	var g := await _load_debug("desert", "day", 14)
	var pl := g.player
	var ws := pl.weapons
	await _wait(1.0)
	_hold_grenades(true)
	_ignore_corpses(true)
	for n in get_tree().get_nodes_in_group("enemies"):
		n.set_physics_process(false)
	print("[ctest] limb test: ", g.enemies_total, " enemies")
	_check("range mode starts with the rifle in hand", ws.current == 1)
	var used: Array = []

	# ---- 姿勢：蹲下與跌坐（新的膝關節） ----
	var pair := _face_off(g, 5.0, used)
	_check("found an enemy with open ground in front of it", pair.size() == 2)
	if pair.size() == 2:
		var e0: Enemy = pair[0]
		var side0 := e0.global_basis.x
		var fwd0 := -e0.global_basis.z
		var c0 := e0.global_position
		_cam_on(g, c0 + fwd0 * 2.3 + side0 * 2.3 + Vector3(0, 1.3, 0), c0 + Vector3(0, 0.8, 0))
		await _wait(0.2)
		await _snap("l00_pose_stand")
		_cam_on(g, c0 + side0 * 3.2 + Vector3(0, 1.0, 0), c0 + Vector3(0, 0.8, 0))
		await _wait(0.2)
		await _snap("l00_pose_stand_side")
		e0._crouch = true
		for i in 12:
			e0._animate(0.1)
		await _wait(0.2)
		await _snap("l00_pose_crouch_side")
		_cam_on(g, c0 + fwd0 * 2.3 + side0 * 2.3 + Vector3(0, 1.3, 0), c0 + Vector3(0, 0.6, 0))
		await _wait(0.2)
		await _snap("l00_pose_crouch")
		var cr := _y_span(e0._model)
		_check("crouch pose keeps the feet on the ground (lowest point %.2f m)" % (cr.x - e0.global_position.y),
			cr.x - e0.global_position.y > -0.12)
		e0._crouch = false
		e0.leg_broken = true
		for i in 14:
			e0._animate(0.1)
		await _wait(0.2)
		await _snap("l00_pose_down")
		_cam_on(g, c0 + side0 * 3.2 + Vector3(0, 1.0, 0), c0 + Vector3(0, 0.6, 0))
		await _wait(0.2)
		await _snap("l00_pose_down_side")
		_cam_off(g)
		var dn := _y_span(e0._model)
		_check("sitting pose rests on the ground (%.2f .. %.2f m)" % [dn.x - e0.global_position.y, dn.y - e0.global_position.y],
			dn.x - e0.global_position.y > -0.12 and dn.y - e0.global_position.y < 1.2)
		e0.leg_broken = false
		for i in 14:
			e0._animate(0.1)

	# ---- 手：真的開槍打手臂。打中一槍還不會廢，第二槍槍就掉了 ----
	pair = _face_off(g, 5.0, used)
	_check("arm: found an enemy to shoot at", pair.size() == 2)
	if pair.size() == 2:
		var e1: Enemy = pair[0]
		var spot: Vector3 = pair[1]
		used.append(e1)
		e1.bandages = 1
		# 子彈有散布，偶爾會偏到軀幹上：先把血量墊高，免得還沒測完人就死了
		e1.hp = 400.0
		var arm: Area3D = e1._hitboxes[3]
		var arm_hits := 0
		var broke_on := 0
		for shot in 8:
			_look_at(g, spot, arm.global_position)
			await _wait(0.5)
			if shot == 0:
				await _snap("l01_aim_arm")
			var before_a := e1._arm_dmg
			await _tap("fire", 0.05)
			await _wait(0.25)
			if e1._arm_dmg > before_a + 10.0:
				arm_hits += 1
				if arm_hits == 1:
					_check("arm: one rifle round in the arm (damage %.1f) is not enough to disarm" % e1._arm_dmg,
						not e1.arm_broken and e1.armed())
			if e1.arm_broken:
				broke_on = arm_hits
				break
		print("[ctest] arm: ", arm_hits, " arm hits, hp left ", e1.hp, ", arm damage ", e1._arm_dmg)
		e1.hp = minf(e1.hp, e1._max_hp * 0.8)
		_check("arm: the second round in the arm disables it - gun drops, enemy unarmed (after %d arm hits)" % broke_on,
			broke_on == 2 and e1.arm_broken and not e1.armed() and e1._gun.get_parent() == g.world
			and e1.state != Enemy.St.DEAD)
		_check("arm: the kill feed reports it (%s)" % _last_feed(g), _last_feed(g).begins_with("打落武器"))
		# 讓他動起來：逃去找掩體、包紮、回來撿槍。沒有槍的期間不能開槍。
		e1.set_physics_process(true)
		var dmg0 := pl.damage_taken
		var fired_unarmed := false
		var saw_heal := false
		var saw_cover := false
		var rearmed_at := -1
		for i in 80:
			await _wait(0.25)
			if i == 3:
				_look_at(g, spot, e1.global_position + Vector3(0, 1.0, 0))
				await _wait(0.05)
				await _snap("l02_disarmed")
			if e1.mode == Enemy.Mode.HEAL:
				saw_heal = true
			if e1.mode == Enemy.Mode.TO_COVER or e1.mode == Enemy.Mode.HIDE:
				saw_cover = true
			if not e1.armed() and (e1._radar_t > 0.0 or pl.damage_taken > dmg0):
				fired_unarmed = true
			if e1.armed():
				rearmed_at = i
				break
		print("[ctest] arm: took cover ", saw_cover, ", bandaged ", saw_heal, ", re-armed after ", rearmed_at * 0.25, " s, hp ", e1.hp)
		_check("arm: a disarmed enemy cannot shoot", not fired_unarmed)
		_check("arm: it bandaged the arm and picked the gun back up (bandages %d)" % e1.bandages,
			saw_heal and rearmed_at >= 0 and e1.bandages == 0 and not e1.arm_broken
			and e1._gun.get_parent() == e1._upper)
		_look_at(g, spot, e1.global_position + Vector3(0, 1.0, 0))
		var shoots := false
		for i in 60:
			await _wait(0.25)
			if e1._radar_t > 0.0:
				shoots = true
				break
		_check("arm: once re-armed it fights again", shoots)
		e1.set_physics_process(false)

	# ---- 手：沒有繃帶的人一直沒辦法開槍 ----
	pair = _face_off(g, 7.0, used)
	_check("arm: found a second enemy", pair.size() == 2)
	var no_gun: Enemy = null
	if pair.size() == 2:
		no_gun = pair[0]
		var spot2: Vector3 = pair[1]
		used.append(no_gun)
		no_gun.bandages = 0
		_look_at(g, spot2, no_gun.global_position + Vector3(0, 1.0, 0))
		await _wait(0.2)
		no_gun.take_hit(Enemy.ARM_BREAK + 5.0, "arms", -no_gun.global_basis.z, pl.global_position)
		no_gun.set_physics_process(true)
		var dmg1 := pl.damage_taken
		var d0 := no_gun.global_position.distance_to(pl.global_position)
		var fired := false
		for i in 36:
			await _wait(0.25)
			if no_gun._radar_t > 0.0 or pl.damage_taken > dmg1:
				fired = true
		await _snap("l03_unarmed_no_bandage")
		print("[ctest] arm (no bandage): mode ", no_gun.mode, ", sees player ", no_gun._sees, ", distance ", snappedf(d0, 0.1),
			" -> ", snappedf(no_gun.global_position.distance_to(pl.global_position), 0.1))
		_check("arm: without a bandage it stays unarmed and never fires", not fired and no_gun.arm_broken and not no_gun.armed())
		_check("arm: it ran for cover or backed away instead of standing there",
			no_gun.mode == Enemy.Mode.HIDE or no_gun.mode == Enemy.Mode.TO_COVER or not no_gun._sees
			or no_gun.global_position.distance_to(pl.global_position) > d0 + 1.5)
		no_gun.set_physics_process(false)

	# ---- 腳：打兩槍倒地，動不了但還是會開槍；有繃帶包紮後才站得起來 ----
	pair = _face_off(g, 8.0, used)
	_check("leg: found an enemy to shoot at", pair.size() == 2)
	var sitter: Enemy = null
	if pair.size() == 2:
		sitter = pair[0]
		var spot3: Vector3 = pair[1]
		used.append(sitter)
		sitter.bandages = 0
		var knee := sitter.global_position + Vector3(0, 0.45, 0)
		_look_at(g, spot3, knee)
		await _wait(0.4)
		await _tap("fire", 0.05)
		await _wait(0.3)
		_check("leg: the first round hits the legs (leg damage %.1f) without crippling yet" % sitter._leg_dmg,
			sitter._leg_dmg > 10.0 and not sitter.leg_broken)
		_look_at(g, spot3, knee)
		await _wait(0.4)
		await _tap("fire", 0.05)
		await _wait(0.3)
		_check("leg: the second round cripples it (leg damage %.1f)" % sitter._leg_dmg,
			sitter.leg_broken and sitter.state != Enemy.St.DEAD and sitter.armed())
		_check("leg: the kill feed reports it (%s)" % _last_feed(g), _last_feed(g).begins_with("打傷腿部"))
		sitter.set_physics_process(true)
		var at0 := sitter.global_position
		var dmg2 := pl.damage_taken
		var shot_back := false
		for i in 24:
			await _wait(0.25)
			if sitter._radar_t > 0.0 or pl.damage_taken > dmg2:
				shot_back = true
			if i == 8:
				_look_at(g, spot3, sitter.global_position + Vector3(0, 0.6, 0))
				await _wait(0.05)
				await _snap("l04_leg_down")
		_check("leg: a crippled enemy cannot move (moved %.2f m, sitting %.2f)" % [
			sitter.global_position.distance_to(at0), sitter._down_k],
			sitter.global_position.distance_to(at0) < 0.3 and sitter._down_k > 0.9)
		_check("leg: but it still shoots from the ground", shot_back)
		_check("leg: its head is down at sitting height (%.2f m)" % sitter._hitboxes[0].position.y,
			sitter._hitboxes[0].position.y < 1.1)
		_check("leg: with no bandage it stays down", sitter.leg_broken)
		# 給他一個繃帶：停火幾秒後會包紮，然後站起來繼續行動
		sitter.bandages = 1
		var up_at := -1
		for i in 60:
			await _wait(0.25)
			if not sitter.leg_broken:
				up_at = i
				break
		_check("leg: with a bandage it patches the leg and gets up (after %.1f s, bandages %d)" % [up_at * 0.25, sitter.bandages],
			up_at >= 0 and sitter.bandages == 0)
		var walked := 0.0
		for i in 40:
			await _wait(0.25)
			walked = maxf(walked, sitter.global_position.distance_to(at0))
			if walked > 0.8:
				break
		_check("leg: once patched up it can move again (%.1f m, sitting %.2f)" % [walked, sitter._down_k],
			walked > 0.8 and sitter._down_k < 0.3)
		await _snap("l05_leg_recovered")
		# 再打廢一次，等一下拍坐著死掉的樣子
		sitter.take_hit(Enemy.LEG_BREAK * 1.3, "legs", -sitter.global_basis.z, pl.global_position)
		await _wait(1.0)
		_check("leg: can be crippled again after recovering", sitter.leg_broken)
		sitter.set_physics_process(false)

	# ---- 死亡動作：依中彈方向倒下，屍體留在場上 ----
	var lane := _open_lane(g, 27.0)
	_check("found an open lane for the death poses", lane.size() == 2)
	var lane_p: Vector3 = lane[0] if lane.size() == 2 else Vector3(0, 0.1, 26)
	var lane_yaw := deg_to_rad(float(lane[1]) if lane.size() == 2 else 0.0)
	var lane_dir := Vector3.FORWARD.rotated(Vector3.UP, lane_yaw)
	var fresh: Array[Enemy] = []
	for n in get_tree().get_nodes_in_group("enemies"):
		var en := n as Enemy
		if not used.has(en):
			fresh.append(en)
	print("[ctest] ", fresh.size(), " untouched enemies left for the death and corpse checks")
	var hows := ["front", "behind", "side", "head", "grenade", "execute"]
	var steps := [5.0, 8.0, 11.0, 14.0, 21.5, 24.5]
	var wants := {"front": "back", "behind": "front", "head": "back", "grenade": "back", "execute": "front"}
	var first_corpse: Enemy = null
	var first_t := 0
	var kills0 := g.kills
	for i in hows.size():
		var victim: Enemy = null
		if i == 0 and no_gun != null:
			victim = no_gun
		elif not fresh.is_empty():
			victim = fresh.pop_back()
		if victim == null:
			_check("ran out of enemies for death pose %s" % hows[i], false)
			continue
		var how: String = hows[i]
		var at := lane_p + lane_dir * float(steps[i])
		at.y = lane_p.y - 0.1
		var pose := await _kill_shot(g, victim, at, lane_yaw, how, "l1%d_death_%s" % [i, how])
		if wants.has(how):
			_check("death %s: falls the way the hit pushed it (%s)" % [how, pose], pose == str(wants[how]))
		else:
			_check("death %s: topples sideways or finds another way down (%s)" % [how, pose], pose != "")
		if first_corpse == null:
			first_corpse = victim
			first_t = Time.get_ticks_msec()
	_check("every death counted as a kill (%d)" % (g.kills - kills0), g.kills - kills0 == hows.size())
	if sitter != null:
		var seat_at := lane_p + lane_dir * 17.0 + Vector3(0, -0.1, 0)
		var pose_s := await _kill_shot(g, sitter, seat_at, lane_yaw, "front", "l17_death_sitting")
		_check("death while sitting: slumps onto its back where it sat (%s)" % pose_s, pose_s == "back")

	# ---- 屍體：巡邏的人看到會警戒並過去搜索；背後的看不到；同一個現場不會再驚動第二次 ----
	if not fresh.is_empty():
		var watcher: Enemy = fresh.pop_back()
		var found: Array = []
		g_found = found
		watcher.found_corpse.connect(_note_corpse)
		# 站在那排屍體的起點、背對它們。視力調到幾乎看不見，這樣他不會因為看到玩家而開戰。
		var w_at := lane_p + lane_dir * 0.3 + Vector3(0, -0.1, 0)
		watcher.global_position = w_at
		watcher.rotation.y = lane_yaw + PI
		watcher.stationary = true
		watcher.state = Enemy.St.PATROL
		watcher._sight = 0.3
		watcher._awareness = 0.0
		watcher._known_corpses.clear()
		watcher._corpse_tick = 0
		watcher.force_update_transform()
		g._look(lane_p + lane_dir * 12.0 + Vector3(0, 0.05, 0), rad_to_deg(lane_yaw) + 180.0, -4.0)
		watcher.set_physics_process(true)
		await _wait(2.5)
		_check("corpse: bodies behind a patrolling enemy go unnoticed (state %d, %d reports)" % [watcher.state, found.size()],
			watcher.state == Enemy.St.PATROL and found.is_empty())
		# 轉過身來：最近的屍體就在 4 公尺外
		watcher.rotation.y = lane_yaw
		watcher.force_update_transform()
		var noticed := false
		for i in 16:
			await _wait(0.25)
			if watcher.state == Enemy.St.ALERT:
				noticed = true
				break
		_cam_on(g, w_at - lane_dir * 2.5 + lane_dir.cross(Vector3.UP) * 1.5 + Vector3(0, 2.4, 0), w_at + lane_dir * 5.0)
		await _wait(0.15)
		await _snap("l20_corpse_found")
		_cam_off(g)
		var near := 99.0
		for c in Enemy.corpses:
			near = minf(near, c.corpse_pos.distance_to(watcher._invest))
		_check("corpse: a patrolling enemy that sees a body goes on alert and heads for it (state %d, target %.1f m from a body)" % [
			watcher.state, near], noticed and near < 2.5 and found.size() == 1)
		_check("corpse: the player is told a body was found", g._corpse_note > 0.0)
		# 回到巡邏後，同一個現場的屍體不會再讓他警戒（12 公尺外的另一堆屍體算另一個現場，可以再警戒一次）
		var first_target := watcher._invest
		var alarms := 1
		var repeat := false
		for round in 3:
			watcher.state = Enemy.St.PATROL
			watcher._awareness = 0.0
			watcher.rotation.y = lane_yaw
			await _wait(2.5)
			if watcher.state == Enemy.St.PATROL:
				break
			alarms += 1
			if watcher._invest.distance_to(first_target) < 8.0:
				repeat = true
		_check("corpse: the same bodies do not alarm him twice (%d alarms for %d bodies, final state %d)" % [
			alarms, Enemy.corpses.size(), watcher.state],
			not repeat and alarms <= 2 and watcher.state == Enemy.St.PATROL and found.size() == alarms)
		# 沒有槍的人看到屍體也不會跑去查看
		watcher.set_physics_process(false)
		watcher.take_hit(Enemy.ARM_BREAK + 5.0, "arms", Vector3.FORWARD, watcher.global_position)
		watcher.state = Enemy.St.PATROL
		watcher._known_corpses.clear()
		watcher.rotation.y = lane_yaw
		watcher.force_update_transform()
		var reports := found.size()
		watcher.set_physics_process(true)
		await _wait(2.0)
		_check("corpse: an unarmed enemy does not go investigating (state %d)" % watcher.state,
			watcher.state != Enemy.St.ALERT and found.size() == reports)
		watcher.set_physics_process(false)
	else:
		_check("not enough enemies left for the corpse checks", false)
	# 屍體不會消失（以前 12 秒後會沉進地面）
	if first_corpse != null:
		var waited := (Time.get_ticks_msec() - first_t) / 1000.0
		if waited < 15.0:
			await _wait(15.0 - waited)
		_check("corpses never despawn (%d bodies on the field after %.0f s)" % [Enemy.corpses.size(), maxf(waited, 15.0)],
			is_instance_valid(first_corpse) and first_corpse.is_inside_tree() and first_corpse._model.visible
			and first_corpse._model.position.y > -0.1 and Enemy.corpses.size() >= hows.size())
		_look_at(g, lane_p + Vector3(0, 0.05, 0) - lane_dir * 1.0, lane_p + lane_dir * 12.0)
		await _wait(0.3)
		await _snap("l21_bodies_remain")
	g._leave()

	# ---- 消音管：重新載入一場乾淨的戰鬥 ----
	g = await _load_debug("desert", "day")
	pl = g.player
	ws = pl.weapons
	await _wait(1.0)
	_hold_grenades(true)
	_ignore_corpses(true)
	_check("silencer: the rifle and pistol can take one, the sniper and shotgun cannot (%s)" % [ws.silencers],
		ws.silencers[0] and ws.silencers[1] and not ws.silencers[2] and not ws.silencers[3] and not ws.silencers[4])
	_check("silencer: range mode starts with it off", not ws.is_silenced())
	var listener := _unaware_enemy(g, 15.0, [])
	_check("silencer: found an unaware enemy with 15 m of open ground behind it", listener != null)
	for n in get_tree().get_nodes_in_group("enemies"):
		if n != listener:
			n.set_physics_process(false)
	if listener != null:
		_stand_behind(g, listener, 15.0, 55.0)
		await _wait(0.4)
		var model := ws._models[1]
		var muzzle0: Vector3 = (model.get_node("Muzzle") as Node3D).position
		await _tap("silencer")
		await _wait(0.2)
		await _snap("l30_silencer_fitting")
		await _wait(0.7)
		var sil_node := model.get_node_or_null("Silencer") as Node3D
		_check("silencer: X screws it on (muzzle moved %.2f m forward)" % (muzzle0.z - (model.get_node("Muzzle") as Node3D).position.z),
			ws.is_silenced() and sil_node != null and sil_node.visible
			and (model.get_node("Muzzle") as Node3D).position.z < muzzle0.z - 0.1)
		_check("silencer: the HUD shows it (%s)" % g.hud._sil.text, g.hud._sil.visible and g.hud._sil.text.contains("裝上"))
		g._look(pl.global_position, rad_to_deg(pl.yaw), 0.0)
		await _wait(0.3)
		await _snap("l31_silencer_on")
		_stand_behind(g, listener, 15.0, 55.0)
		await _wait(0.3)
		var shots0 := ws.shots_total
		_press("fire", true)
		await _wait(0.35)
		_press("fire", false)
		await _wait(0.6)
		var woke := 0
		for n in get_tree().get_nodes_in_group("enemies"):
			var en2 := n as Enemy
			if en2.state != Enemy.St.PATROL and en2.global_position.distance_to(pl.global_position) > 8.0:
				woke += 1
		_check("silencer: %d suppressed rounds 15 m behind an enemy go unheard (state %d, %d others alerted)" % [
			ws.shots_total - shots0, listener.state, woke],
			ws.shots_total - shots0 >= 2 and listener.state == Enemy.St.PATROL and woke == 0)
		_check("silencer: no muzzle flash to give you away at night", pl._reveal_t <= 0.0)
		await _tap("silencer")
		await _wait(0.9)
		_check("silencer: X takes it off again", not ws.is_silenced() and not sil_node.visible
			and is_equal_approx((model.get_node("Muzzle") as Node3D).position.z, muzzle0.z))
		_stand_behind(g, listener, 15.0, 55.0)
		await _wait(0.3)
		await _tap("fire", 0.05)
		await _wait(0.4)
		_check("silencer: the same shot without it is heard (state %d)" % listener.state,
			listener.state != Enemy.St.PATROL and pl._reveal_t > 0.0)
	# 手槍也能裝；狙擊槍不行
	ws.switch_to(0)
	await _wait(0.6)
	await _tap("silencer")
	await _wait(0.9)
	_check("silencer: fits the pistol too", ws.current == 0 and ws.is_silenced())
	g._look(pl.global_position, rad_to_deg(pl.yaw), 0.0)
	await _wait(0.2)
	await _snap("l32_silencer_pistol")
	var p_shots := ws.shots_total
	await _tap("fire", 0.05)
	await _wait(0.3)
	_check("silencer: the silenced pistol fires", ws.shots_total == p_shots + 1)
	ws.switch_to(2)
	await _wait(0.9)
	await _tap("silencer")
	await _wait(0.9)
	_check("silencer: nothing happens on the sniper rifle", ws.current == 2 and not ws.has_silencer() and not ws.is_silenced()
		and not g.hud._sil.visible)
	# 觸控介面的「消音」按鈕
	ws.switch_to(1)
	await _wait(0.7)
	g._force_touch = true
	g.set_touch_mode(true)
	await _wait(0.3)
	await _snap("l33_touch_silencer")
	_check("silencer: touch button appears for the rifle", g.touch._usable("sil"))
	g.touch._button_down("sil")
	await _wait(0.9)
	_check("silencer: the touch button toggles it", ws.is_silenced())
	g.set_touch_mode(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g._leave()
	print("[ctest] done, failures=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	if OS.get_cmdline_user_args().has("--ctest-limb"):
		await _run_limb_only()
		return
	if OS.get_cmdline_user_args().has("--ctest-night"):
		await _run_night_only()
		return
	if OS.get_cmdline_user_args().has("--ctest-anim"):
		await _run_anim_only()
		return
	if OS.get_cmdline_user_args().has("--ctest-big"):
		await _run_big_only()
		return
	if OS.get_cmdline_user_args().has("--ctest-nade"):
		await _run_nade_only()
		return
	if OS.get_cmdline_user_args().has("--ctest-touch"):
		await _run_touch_only()
		return
	if OS.get_cmdline_user_args().has("--ctest-raid"):
		await _run_raid_only()
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ctest-combat="):
			await _run_combat_only(a.trim_prefix("--ctest-combat=").split(","))
			return
	_had_save = FileAccess.file_exists(Campaign.SAVE_PATH)
	if _had_save:
		_backup = FileAccess.get_file_as_bytes(Campaign.SAVE_PATH)
	# 突襲是隨機事件：測試時先關掉，只在指定的那一場打開
	Campaign.force_raid = false
	await _wait(0.5)
	await _snap("w00_title")

	# ---------- 新戰役、開場故事、地圖 ----------
	_map()._start_new_run()
	await _wait(0.3)
	await _snap("w01_intro")
	_map().close_modal()
	await _wait(0.2)
	await _snap("w02_map")
	_check("new run: gold=%d satiety=%d" % [Campaign.gold, Campaign.satiety],
		Campaign.gold == Campaign.START_GOLD and Campaign.satiety == Campaign.START_SATIETY)
	_check("new run: pistol has 48 rounds, %d bandage" % Campaign.bandages,
		int(Campaign.ammo.get("pistol", 0)) == 48 and Campaign.bandages == Campaign.START_BANDAGES)
	_check("new run: full health, daytime, no flashlights (hp=%d clock=%d)" % [Campaign.hp, Campaign.clock],
		Campaign.hp == Campaign.MAX_HP and Campaign.clock == 0 and not Campaign.is_night() and Campaign.lights.is_empty())
	_check("world has %d nations" % Campaign.NATIONS.size(), Campaign.NATIONS.size() == 13)
	_check("only neighbours attackable",
		Campaign.can_attack("sandwell") and Campaign.can_attack("rusttown")
		and not Campaign.can_attack("blackrye") and not Campaign.can_attack("granary")
		and not Campaign.can_attack("mistport") and not Campaign.can_attack("stackcity"))
	_check("the two big nations sit between the mid-game and the granary",
		bool(Campaign.nation("ashfall").get("big", false)) and bool(Campaign.nation("eyrie").get("big", false))
		and int(Campaign.nation("ashfall")["count"]) >= 25 and int(Campaign.nation("eyrie")["count"]) <= 40
		and not Campaign.can_attack("ashfall") and not Campaign.can_attack("eyrie"))
	_check("no grenades at the start, and none affordable beyond the purse",
		Campaign.grenade_total() == 0)
	_check("cannot fit a flashlight to a gun you do not own", not Campaign.buy_light("rifle"))
	_check("no silencers at the start, and none for a gun you do not own",
		Campaign.silencers.is_empty() and not Campaign.buy_silencer("rifle"))
	_check("cannot sortie to a locked nation", not Campaign.begin_battle("granary"))
	_map().selected = "granary"
	_map()._refresh_info()
	await _wait(0.2)
	await _snap("w03_map_locked")
	_map().selected = "home"
	_map()._refresh_info()
	await _wait(0.2)
	await _snap("w04_map_home")

	# ---------- 商店 ----------
	_check("cannot afford rifle at start", not Campaign.buy_weapon("rifle"))
	_map().show_armory()
	await _wait(0.2)
	await _snap("w05_armory_start")
	_map().show_supply()
	await _wait(0.2)
	await _snap("w06_supply")
	_map().close_modal()

	# ---------- 第一場：只有手槍 ----------
	await _battle("sandwell", 0, true)
	_check("sandwell conquered, neighbours unlocked",
		Campaign.is_conquered("sandwell") and Campaign.can_attack("blackrye") and Campaign.can_attack("saltridge"))

	# 第一場把手槍子彈打光、繃帶用掉了：都要花錢補
	_check("spent pistol ammo and bandage carried back (ammo=%d bandages=%d)" % [
		int(Campaign.ammo.get("pistol", -1)), Campaign.bandages],
		int(Campaign.ammo.get("pistol", -1)) == 0 and Campaign.bandages == 0)
	print("[ctest] gold after the first battle: ", Campaign.gold)

	# 生命值會帶回來：第一場把生命弄到 40、包紮回 70
	_check("hp carried back from battle (hp=%d)" % Campaign.hp, Campaign.hp == 70)
	_check("time moved on to night (clock=%d, next sky %s)" % [Campaign.clock, Campaign.battle_sky("rusttown")],
		Campaign.is_night() and Campaign.clock == 1 and Campaign.battle_sky("rusttown").begins_with("night"))
	_map().selected = "rusttown"
	_map()._refresh_info()
	await _wait(0.2)
	await _snap("w05b_map_night_wounded")
	_map().show_supply()
	await _wait(0.2)
	await _snap("w05c_supply_wounded")
	_map().close_modal()
	# 治療：錢不夠只能治一部分；錢夠就補滿
	var purse := Campaign.gold
	Campaign.gold = 12
	var offer := Campaign.heal_offer()
	_check("heal: with 12 gold only +10 hp is on offer (%s)" % offer, int(offer["hp"]) == 10 and int(offer["cost"]) == 12)
	_check("heal: partial heal", Campaign.buy_heal() and Campaign.hp == 80 and Campaign.gold == 0)
	_check("heal: nothing without gold", not Campaign.buy_heal())
	Campaign.gold = purse + 3000
	_check("heal: full heal costs 24 for 20 hp", Campaign.buy_heal() and Campaign.hp == 100
		and Campaign.gold == purse + 3000 - 24)
	_check("heal: nothing to heal at full health", not Campaign.buy_heal())
	Campaign.changed.emit()
	var gold_a := Campaign.gold
	_check("buy pistol ammo", Campaign.buy_ammo("pistol") and int(Campaign.ammo["pistol"]) == 12
		and Campaign.gold == gold_a - 12)
	_check("buy bandage", Campaign.buy_bandage() and Campaign.bandages == 1
		and Campaign.gold == gold_a - 12 - Campaign.BANDAGE_PRICE)
	_map().show_supply()
	await _wait(0.2)
	await _snap("w06b_supply_bandage")
	_map().close_modal()
	# 在世界地圖上用繃帶回血
	Campaign.hp = 60
	_check("bandage on the map: +30 hp, uses one up", Campaign.use_bandage() and Campaign.hp == 90
		and Campaign.bandages == 0 and not Campaign.use_bandage())
	_check("re-buy the bandage, heal the rest", Campaign.buy_bandage() and Campaign.buy_heal() and Campaign.hp == 100)

	# 用第一場的賞金買東西
	var gold0 := Campaign.gold
	_check("buy shotgun", Campaign.buy_weapon("shotgun") and Campaign.gold == gold0 - 220)
	_check("shotgun comes with ammo", int(Campaign.ammo.get("shotgun", 0)) == 21)
	_check("buy rifle + sniper", Campaign.buy_weapon("rifle") and Campaign.buy_weapon("sniper"))
	_check("cannot buy a gun twice", not Campaign.buy_weapon("rifle"))
	var before := Campaign.weapon_list()[1]
	_check("upgrade rifle x3 tracks",
		Campaign.buy_upgrade("rifle", "dmg") and Campaign.buy_upgrade("rifle", "ctrl") and Campaign.buy_upgrade("rifle", "mag"))
	var after := Campaign.weapon_list()[1]
	print("[ctest] rifle dmg %.1f -> %.1f, mag %d -> %d, recoil[3] %.2f -> %.2f" % [
		before.damage, after.damage, before.mag_size, after.mag_size, before.pattern[3].x, after.pattern[3].x])
	_check("upgrade changes stats", after.damage > before.damage and after.mag_size > before.mag_size
		and after.pattern[3].x < before.pattern[3].x)
	_check("buy ammo", Campaign.buy_ammo("rifle") and int(Campaign.ammo["rifle"]) == 90 + after.mag_size)
	var sat0 := Campaign.satiety
	var price0 := Campaign.food_price(0)
	_check("buy food", Campaign.buy_food(0) and Campaign.satiety == mini(sat0 + 20, 100))
	_check("food gets pricier", Campaign.food_price(0) > price0)
	_check("bandages cap at %d" % Campaign.BANDAGE_MAX, Campaign.buy_bandage() and Campaign.buy_bandage()
		and not Campaign.buy_bandage() and Campaign.bandages == Campaign.BANDAGE_MAX)
	# 手電筒：每把槍各自加裝
	var gold_l := Campaign.gold
	_check("fit a flashlight to the rifle", Campaign.buy_light("rifle") and Campaign.gold == gold_l - Campaign.LIGHT_PRICE
		and bool(Campaign.lights.get("rifle", false)))
	_check("cannot fit a second flashlight to the same gun", not Campaign.buy_light("rifle"))
	_check("fit a flashlight to the pistol", Campaign.buy_light("pistol"))
	# 消音管：只有步槍和手槍能裝，每把各買一支
	var gold_s := Campaign.gold
	_check("fit a silencer to the rifle", Campaign.buy_silencer("rifle") and Campaign.gold == gold_s - Campaign.SILENCER_PRICE
		and bool(Campaign.silencers.get("rifle", false)) and not Campaign.silencers.has("pistol"))
	_check("cannot fit a second silencer to the same gun", not Campaign.buy_silencer("rifle"))
	_check("the sniper rifle and shotgun cannot take a silencer", not Campaign.buy_silencer("sniper")
		and not Campaign.buy_silencer("shotgun") and not Campaign.buy_silencer("knife")
		and Campaign.gold == gold_s - Campaign.SILENCER_PRICE)
	_check("fit a silencer to the pistol", Campaign.buy_silencer("pistol") and bool(Campaign.silencers.get("pistol", false))
		and Campaign.gold == gold_s - Campaign.SILENCER_PRICE * 2)
	# 投擲物：三種加起來最多三個，可以退回換別種
	var gold_g := Campaign.gold
	_check("buy two frags and a smoke", Campaign.buy_grenade("frag") and Campaign.buy_grenade("frag")
		and Campaign.buy_grenade("smoke") and Campaign.grenade_total() == 3
		and Campaign.gold == gold_g - 35 - 35 - 20)
	_check("a fourth grenade of any kind is refused", not Campaign.buy_grenade("flash") and not Campaign.buy_grenade("frag")
		and Campaign.gold == gold_g - 90)
	_check("hand one frag back for half price, take a flash instead", Campaign.sell_grenade("frag")
		and Campaign.gold == gold_g - 90 + 17 and Campaign.buy_grenade("flash")
		and Campaign.grenade_count("frag") == 1 and Campaign.grenade_count("flash") == 1
		and Campaign.grenade_count("smoke") == 1 and not Campaign.sell_grenade("nope"))
	Campaign.changed.emit()
	_map().show_supply()
	await _wait(0.2)
	await _snap("w06c_supply_grenades")
	_map().close_modal()
	_map().show_armory()
	await _wait(0.2)
	await _snap("w07_armory_bought")
	_map().close_modal()
	_map().selected = "home"
	_map()._refresh_info()
	await _wait(0.2)
	await _snap("w08_map_home_lights")

	# ---------- 其餘十二場：白天與夜晚輪流 ----------
	var order := ["rusttown", "blackrye", "saltridge", "ironrail", "mistport", "deadwood", "stonegorge",
		"stackcity", "ironveil", "ashfall", "eyrie", "granary"]
	for i in order.size():
		if order[i] == "ashfall":
			_check("granary stays locked until a big nation falls", not Campaign.can_attack("granary")
				and Campaign.can_attack("ashfall") and Campaign.can_attack("eyrie"))
			_map().selected = "ashfall"
			_map()._refresh_info()
			await _wait(0.2)
			await _snap("w09_map_big_nation")
		if order[i] == "granary":
			_check("granary opens once a big nation falls", Campaign.can_attack("granary"))
		# 其中一場（疊城）會遇到直升機突襲
		Campaign.force_raid = order[i] == "stackcity"
		await _battle(order[i], i + 1, false)
	Campaign.force_raid = false
	_check("campaign won", Campaign.won and Campaign.conquered.size() == Campaign.NATIONS.size())
	_check("night: the dark-vision test ran in %d night battles" % _night_front_runs, _night_front_runs >= 1)
	await _wait(0.3)
	await _snap("w20_victory")

	# ---------- 撤退 ----------
	_map()._start_new_run()
	_map().close_modal()
	_check("begin battle", Campaign.begin_battle("sandwell"))
	get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)
	await _wait_scene(true)
	var g := _game()
	g.player.god_mode = true
	g.start_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(0.5)
	g.toggle_pause()
	await _wait(0.2)
	await _snap("b7_pause")
	g.player.hp = 60
	g.retreat()
	await _wait_scene(false)
	_check("retreat: no conquest, satiety paid (%d)" % Campaign.satiety,
		Campaign.active and not Campaign.is_conquered("sandwell")
		and Campaign.satiety == Campaign.START_SATIETY - 20 and Campaign.gold == Campaign.START_GOLD)
	_check("retreat: wounds come home, time still passes (hp=%d clock=%d)" % [Campaign.hp, Campaign.clock],
		Campaign.hp == 60 and Campaign.clock == 1)

	# ---------- 飢餓懲罰 ----------
	Campaign.satiety = 30
	Campaign.hp = 100
	_check("begin battle hungry", Campaign.begin_battle("sandwell"))
	get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)
	await _wait_scene(true)
	g = _game()
	print("[ctest] hungry: satiety=", Campaign.satiety, " max_hp=", g.player.max_hp, " hp=", g.player.hp,
		" speed=", g.player.speed_scale, " sky=", g.cfg["sky"])
	_check("hunger lowers hp and speed", g.player.max_hp == 65 and g.player.hp == 65
		and is_equal_approx(g.player.speed_scale, 0.82))
	_check("second sortie of the run is at night", g.level.is_night())
	await _wait(0.3)
	await _snap("b8_brief_hungry")

	# ---------- 戰死：全部重來 ----------
	g.start_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(0.4)
	var deaths0 := Campaign.deaths
	g.player.take_damage(999.0, g.player.global_position + Vector3(0, 0, -5))
	await _wait(2.4)
	await _snap("b9_death")
	_check("death wipes the run", not Campaign.active and Campaign.conquered.is_empty()
		and Campaign.gold == 0 and Campaign.deaths == deaths0 + 1)
	_check("death also resets health, time, flashlights, silencers and grenades", Campaign.hp == Campaign.MAX_HP and Campaign.clock == 0
		and Campaign.lights.is_empty() and Campaign.silencers.is_empty() and Campaign.grenade_total() == 0)
	g.to_map()
	await _wait_scene(false)
	await _wait(0.3)
	await _snap("w30_title_after_death")

	# ---------- 地圖預覽：戰役裡沒遇到的日夜組合 ----------
	for pv in [["port", "overcast"], ["forest", "night"], ["quarry", "dust"], ["factory", "night_fog"],
			["base", "day"], ["farm", "night"], ["desert", "night_fog"], ["city", "night_fog"], ["fortress", "dust"]]:
		await _preview(pv[0], pv[1])

	# ---------- 還原存檔 ----------
	if _had_save:
		var f := FileAccess.open(Campaign.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Campaign.SAVE_PATH))
	print("[ctest] done, failures=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)


func _press(action: String, on: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = on
	Input.parse_input_event(ev)


func _tap(action: String, hold := 0.08) -> void:
	_press(action, true)
	await _wait(hold)
	_press(action, false)


## 找一個還沒發現玩家、背後 dist 公尺處有空地可站、中間沒有東西擋住的敵人，並讓他停在原地
func _unaware_enemy(g: Game, dist: float, skip: Array) -> Enemy:
	var space := g.get_world_3d().direct_space_state
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e.state != Enemy.St.PATROL or skip.has(e):
			continue
		# 從敵人往背後量：要有 dist + 0.6 公尺的淨空（腳邊與胸口高度都沒有東西），而且地面是平的
		var back := e.global_basis.z
		var clear := true
		for h in [0.3, 1.2]:
			var from := e.global_position + Vector3(0, float(h), 0)
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + back * (dist + 0.6), 1)).is_empty():
				clear = false
		var spot := e.global_position + back * dist
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(spot + Vector3(0, 0.5, 0), spot + Vector3(0, -0.5, 0), 1))
		if not clear or down.is_empty() or absf(float(down["position"].y) - e.global_position.y) > 0.15:
			continue
		e.stationary = true
		return e
	return null


## 把玩家放到敵人正後方 dist 公尺，面向敵人
func _stand_behind(g: Game, e: Enemy, dist: float, pitch_deg: float) -> void:
	var pos := e.global_position + e.global_basis.z * dist
	g._look(pos + Vector3(0, 0.05, 0), rad_to_deg(e.rotation.y), pitch_deg)


## 第一場戰鬥裡測試：處決、小刀、腳步聲、繃帶、子彈打光
## 潛行／夜戰檢查需要安靜的戰場：清掉還沒爆的手榴彈，並讓敵人暫時不丟新的
## （爆炸聲會驚動受測的敵人）。交戰檢查開始時再恢復。
func _hold_grenades(hold: bool) -> void:
	if hold:
		print("[ctest] holding grenades (", Grenade.live.size(), " live removed)")
		for gr in Grenade.live.duplicate():
			gr.queue_free()
		Enemy.grenade_cd = 600.0
	else:
		Enemy.grenade_cd = 0.0


func _test_stealth(g: Game) -> void:
	_hold_grenades(true)
	# 這裡測的是潛行本身：處決留下的屍體先不要驚動其他人（屍體的檢查在 --ctest-limb）
	_ignore_corpses(true)
	await get_tree().process_frame
	var pl := g.player
	var ws := pl.weapons
	var used: Array = []

	# ---------- 處決 ----------
	var e := _unaware_enemy(g, 1.1, used)
	_check("stealth: found an unaware enemy to sneak up on", e != null)
	if e != null:
		used.append(e)
		await _wait(0.3)
		_stand_behind(g, e, 1.1, -4.0)
		await _wait(0.25)
		await _snap("b0_s1_behind_enemy")
		_check("execute: prompt appears behind an unaware enemy", pl.execute_target() == e)
		await _tap("interact")
		await _wait(0.25)
		_check("execute: animation running, enemy held, player invulnerable", pl.executing and e._held)
		await _snap("b0_s2_execute_grab")
		await _wait(0.3)
		await _snap("b0_s3_execute_stab")
		_check("execute: enemy dies at the stab", e.state == Enemy.St.DEAD and e.death_cause == "execute")
		# 等動畫播完（第一次執行要編譯著色器，可能會卡一下，所以不用固定的等待時間）
		for i in 30:
			await _wait(0.1)
			if not pl.executing and ws._exec_t < 0.0 and ws.state == WeaponSystem.St.READY:
				break
		await _wait(0.15)
		_check("execute: control returns, pistol back in hand, kill counted",
			not pl.executing and ws.current == 0 and g.kills == 1)

	# ---------- 小刀背刺 ----------
	ws.switch_to(ws.knife_index)
	await _wait(0.5)
	_check("knife: can be drawn", ws.current_data().melee)
	e = _unaware_enemy(g, 1.2, used)
	_check("knife: found a second unaware enemy", e != null)
	if e != null:
		used.append(e)
		await _wait(0.3)
		_stand_behind(g, e, 1.2, -15.0)
		await _wait(0.25)
		await _snap("b0_s4_knife_ready")
		await _tap("fire")
		await _wait(0.12)
		await _snap("b0_s5_knife_stab")
		await _wait(0.3)
		_check("knife: backstab kills an unaware enemy in one hit (state %d, cause %s)" % [e.state, e.death_cause],
			e.state == Enemy.St.DEAD and e.death_cause == "knife")
	ws.switch_to(0)
	await _wait(0.5)

	# ---------- 腳步聲 ----------
	# 其他敵人先暫停，免得他們看到玩家後通知目標，干擾測試
	e = _unaware_enemy(g, 9.0, used)
	_check("hearing: found an enemy with a clear approach from behind", e != null)
	if e != null:
		used.append(e)
		for n in get_tree().get_nodes_in_group("enemies"):
			if n != e:
				n.set_physics_process(false)
		await _wait(0.3)
		_stand_behind(g, e, 9.0, 0.0)
		await _wait(0.25)
		_press("walk", true)
		_press("move_forward", true)
		await _wait(1.0)
		_press("move_forward", false)
		await _wait(0.1)
		_check("hearing: sneaking with Shift is not heard (dist %.1f m, state %d)" % [
			pl.global_position.distance_to(e.global_position), e.state], e.state == Enemy.St.PATROL)
		_press("walk", false)
		await _wait(0.1)
		_press("move_forward", true)
		await _wait(0.9)
		_press("move_forward", false)
		await _wait(0.2)
		_check("hearing: running footsteps alert the enemy (dist %.1f m, state %d)" % [
			pl.global_position.distance_to(e.global_position), e.state], e.state != Enemy.St.PATROL)
		# 已經發現玩家的敵人不能被處決
		e.take_hit(0.0, "body", Vector3.FORWARD, pl.global_position)
		_stand_behind(g, e, 1.1, -4.0)
		await _wait(0.2)
		_check("execute: not possible once the enemy has found you", pl.execute_target() == null)
		e.stationary = false
		for n in get_tree().get_nodes_in_group("enemies"):
			n.set_physics_process(true)

	# ---------- 繃帶 ----------
	g._look(g.level.player_spawn, rad_to_deg(g.level.player_yaw), 0.0)
	await _wait(0.3)
	pl.hp = 40
	var b0 := pl.bandages
	var shots0 := ws.shots_total
	await _tap("bandage")
	await _wait(1.0)
	await _tap("fire", 0.2)
	_check("bandage: takes time and blocks shooting (hp %d)" % pl.hp,
		pl.bandaging and pl.hp == 40 and ws.shots_total == shots0)
	await _snap("b0_s6_bandaging")
	await _wait(1.6)
	_check("bandage: +30 hp after 2.5 s (hp %d, left %d)" % [pl.hp, pl.bandages],
		not pl.bandaging and pl.hp == 70 and pl.bandages == b0 - 1)
	await _tap("bandage")
	await _wait(0.2)
	_check("bandage: cannot use one you do not have", not pl.bandaging)

	# ---------- 子彈打光 ----------
	ws.mags[0] = 0
	ws.reserves[0] = 0
	await _tap("fire")
	await _wait(0.7)
	_check("out of ammo: only the knife is left", ws.current == ws.knife_index)
	await _snap("b0_s7_knife_only")


## 讓所有敵人進入交戰，觀察一段時間：會不會找掩體、會不會衝到玩家臉上、受傷會不會包紮
func _test_combat(g: Game, id: String, tag: String) -> void:
	_hold_grenades(false)
	var pl := g.player
	var spot := Vector3(0, 0.1, 10)
	match str(g.cfg["map"]):
		"town":
			spot = Vector3(0, 0.1, 19)
		"farm":
			spot = Vector3(0, 0.1, 6)
		"port":
			spot = Vector3(0, 0.1, 14)
		"forest":
			spot = Vector3(0, 0.1, 8)
		"quarry", "base":
			spot = Vector3(0, 0.1, 12)
		"factory":
			spot = Vector3(0, 0.1, 13)
		"city":
			spot = Vector3(-2, 0.1, 22)
		"fortress":
			spot = Vector3(0, 0.1, 30)
	g._look(spot, 0.0, 0.0)
	await _wait(0.3)
	var list: Array[Enemy] = []
	var patient: Enemy = null
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		# 大型地圖只看 60 公尺內的敵人（一般地圖全部都在範圍內）
		if e.global_position.distance_to(pl.global_position) > 60.0:
			continue
		list.append(e)
		e.take_hit(0.0, "body", Vector3.FORWARD, pl.global_position)
		if patient == null and not e.stationary:
			patient = e
	var hp0 := 0.0
	if patient != null:
		patient.bandages = 1
		patient.hp = patient._max_hp * 0.3
		hp0 = patient.hp
	var in_cover: Dictionary = {}
	var nearest := 999.0
	var nearest_who := ""
	var nearest_e: Enemy = null
	var trace: Dictionary = {}
	var seen_for: Dictionary = {}
	var dmg0 := pl.damage_taken
	for step in 52:
		await _wait(0.25)
		for e in list:
			if not is_instance_valid(e) or e.state == Enemy.St.DEAD:
				continue
			if e.state == Enemy.St.COMBAT and (e.mode == Enemy.Mode.HIDE or e.mode == Enemy.Mode.PEEK):
				in_cover[e] = true
			# 前 3 秒不算：玩家是瞬間移動過來的，剛好站在旁邊的敵人需要時間退開。
			# 只算「已經連續看到玩家 0.75 秒以上」的敵人：隔著貨櫃的、或是搜索時剛繞過轉角
			# 才撞見玩家的不算衝到臉上（後者會馬上退去找掩體，只要有退開就不會被算進來）
			var dist := e.global_position.distance_to(pl.global_position)
			if dist < 9.0:
				if not trace.has(e):
					trace[e] = []
				trace[e].append("    step %d %s pos %s mode %d sees %s lost %.1f dist %.1f cover %s" % [step, e.kind,
					e.global_position.snappedf(0.1), e.mode, e._sees, e._lost_t, dist, e._cover_pos.snappedf(0.1)])
			seen_for[e] = int(seen_for.get(e, 0)) + 1 if e._sees else 0
			if step >= 12 and dist < nearest and int(seen_for[e]) >= 3:
				nearest = dist
				nearest_who = "%s mode %d at step %d" % [e.kind, e.mode, step]
				nearest_e = e
		if step == 30:
			await _snap(tag + "_5_combat")
	var mobile := 0
	var line := ""
	for e in list:
		if not is_instance_valid(e) or e.state == Enemy.St.DEAD:
			continue
		if not e.stationary:
			mobile += 1
		line += "%s:s%dm%d(%.0fm) " % [e.kind.substr(0, 2), e.state, e.mode, e.global_position.distance_to(pl.global_position)]
	print("[ctest] ", id, " combat 13s: ", line, "| used cover ", in_cover.size(), "/", mobile,
		" closest ", snappedf(nearest, 0.1), "m dmg_taken ", pl.damage_taken - dmg0)
	_check("%s: %d of %d mobile enemies fought from cover" % [id, in_cover.size(), mobile],
		in_cover.size() * 2 >= mobile)
	_check("%s: nobody runs into the player's face (closest %.1f m: %s)" % [id, nearest, nearest_who], nearest >= 3.0)
	if nearest < 3.0 and trace.has(nearest_e):
		# 印出那個敵人靠近的過程，方便找原因
		print("[ctest]   player at ", pl.global_position.snappedf(0.1))
		for row in trace[nearest_e]:
			print("[ctest] ", row)
	if patient != null and is_instance_valid(patient):
		# 電腦忙的時候遊戲時間會走得比較慢：還沒包紮完就再多等幾秒
		var extra := 0
		while extra < 32 and patient.state != Enemy.St.DEAD and patient.bandages > 0:
			await _wait(0.25)
			extra += 1
		if extra > 0:
			print("[ctest] ", id, " wounded enemy needed ", extra * 0.25, " s more (mode ", patient.mode, ", sees ", patient._sees,
				", lost ", snappedf(patient._lost_t, 0.1), ", fps ", Engine.get_frames_per_second(), ")")
		_check("%s: wounded enemy hid and bandaged itself (hp %.0f -> %.0f)" % [id, hp0, patient.hp],
			patient.bandages == 0 and patient.hp >= hp0 + 25.0)


## 導航網格檢查：回傳有問題的出生點說明（空字串 = 全部正常）
func _nav_bad(g: Game) -> String:
	var nav_map := g.level.nav_region.get_navigation_map()
	var bad := ""
	var slot := 0
	for s in g.level.spawns:
		slot += 1
		if bool(s["still"]):
			continue
		var sp: Vector3 = s["pos"]
		var on_mesh := NavigationServer3D.map_get_closest_point(nav_map, sp)
		if Vector2(on_mesh.x - sp.x, on_mesh.z - sp.z).length() > 0.6 or absf(on_mesh.y - sp.y) > 0.6:
			bad += "slot%d off-mesh(%.1f) " % [slot, on_mesh.distance_to(sp)]
			continue
		var targets: Array = s["path"].duplicate()
		targets.append(g.level.player_spawn)
		for t in targets:
			var to: Vector3 = t
			var path := NavigationServer3D.map_get_path(nav_map, sp, to, true)
			if path.is_empty():
				bad += "slot%d->%s no-path " % [slot, to]
				continue
			var end := path[path.size() - 1]
			if Vector2(end.x - to.x, end.z - to.z).length() > 1.0 or absf(end.y - to.y) > 0.8:
				bad += "slot%d->%s stops %.1fm short " % [slot, to, end.distance_to(to)]
	return bad


## 打一場：檢查部署、導航與結算，並截圖
func _battle(id: String, index: int, pistol_only: bool) -> void:
	var n := Campaign.nation(id)
	var gold0 := Campaign.gold
	var sat0 := Campaign.satiety
	var hp0 := Campaign.hp
	var night0 := Campaign.is_night()
	var clock0 := Campaign.clock
	_check("begin battle %s" % id, Campaign.begin_battle(id))
	get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)
	await _wait_scene(true)
	var g := _game()
	var ws := g.player.weapons
	var tag := "b%02d_%s" % [index, id]
	print("[ctest] ", id, ": map=", g.cfg["map"], " sky=", g.cfg["sky"], " enemies=", g.enemies_total,
		" hp=", g.player.hp, "/", g.player.max_hp, " owned=", ws.owned, " lights=", ws.lights,
		" mags=", ws.mags, " reserves=", ws.reserves)
	_check("%s: garrison size %d" % [id, int(n["count"])], g.enemies_total == int(n["count"]))
	_check("%s: march cost paid" % id, Campaign.satiety == maxi(sat0 - int(n["march"]), 0))
	var start_hp := g.player.hp
	_check("%s: starts with the health left from before (%d, campaign %d)" % [id, start_hp, hp0],
		start_hp == clampi(hp0, 1, g.player.max_hp))
	_check("%s: fought at %s, then the clock moves on" % [id, "night" if night0 else "day"],
		g.level.is_night() == night0 and g.player.night == night0 and Campaign.clock == clock0 + 1)
	await _wait(0.3)
	await _snap(tag + "_0_brief")
	g.player.god_mode = true
	g.start_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(0.8)
	await _snap(tag + "_1_spawn")
	if night0 and ws.has_torch():
		await _tap("flashlight")
		await _wait(0.3)
		await _snap(tag + "_1b_torch")
		await _tap("flashlight")
		await _wait(0.1)
	if pistol_only:
		_check("pistol + knife only at start", ws.owned == [true, false, false, false, true] and ws.current == 0)
		_check("pistol starts with 12 / 36", ws.mags[0] == 12 and ws.reserves[0] == 36)
		ws.switch_to(1)
		await _wait(0.5)
		_check("cannot switch to an unowned gun", ws.current == 0)
		await _test_stealth(g)
	else:
		_check("%s: bandages carried into battle (%d)" % [id, g.player.bandages], g.player.bandages == Campaign.bandages)
		_check("%s: silencers bought in the armory are on the guns, fitted by default %s" % [id, ws.silenced],
			ws.silencers == [true, true, false, false, false] and ws.silenced == [true, true, false, false, false])
		_check("%s: grenades carried into battle %s" % [id, g.player.grenades],
			g.player.grenade_total() == Campaign.grenade_total()
			and g.player.grenade_count("frag") == Campaign.grenade_count("frag"))
	_check("%s: raid %s (%d to drop)" % [id, "expected" if Campaign.force_raid else "off", g.raid_count],
		(g.raid_count >= Campaign.RAID_MIN and g.raid_count <= Campaign.RAID_MAX) if Campaign.force_raid else g.raid_count == 0)

	# 俯視全圖
	var top := Camera3D.new()
	top.projection = Camera3D.PROJECTION_ORTHOGONAL
	top.size = g.level.half * 2.2
	top.far = 200.0
	g.add_child(top)
	top.global_position = Vector3(0, 80, 0)
	top.rotation_degrees = Vector3(-90, 0, 0)
	top.current = true
	g._ui_root.visible = false
	await _wait(0.3)
	await _snap(tag + "_2_overview")
	top.queue_free()
	g.player.cam.current = true
	g._ui_root.visible = true

	# 幾個場景視角
	for v in _views(str(g.cfg["map"])):
		var vn: String = v[0]
		var pos: Vector3 = v[1]
		var yw: float = v[2]
		var pt: float = v[3]
		g._look(pos, yw, pt)
		await _wait(0.45)
		await _snap("%s_3_%s" % [tag, vn])

	# 導航網格：地圖上每個出生點（不只這場用到的）都要站在網格上，
	# 而且走得到自己的巡邏點，也走得到玩家出生點
	var bad := _nav_bad(g)
	_check("%s: all %d spawn slots are walkable %s" % [id, g.level.spawns.size(), bad], bad == "")

	# 讓敵人活動一陣子，確認巡邏會動、沒有掉出地圖
	g._look(g.level.player_spawn, 0.0, 0.0)
	var start: Dictionary = {}
	var far: Dictionary = {}
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		start[en] = en.global_position
		far[en] = 0.0
	for step in 12:
		await _wait(1.0)
		for e in get_tree().get_nodes_in_group("enemies"):
			var en := e as Enemy
			var from: Vector3 = start.get(en, en.global_position)
			far[en] = maxf(float(far.get(en, 0.0)), en.global_position.distance_to(from))
	var moved := 0
	var fell := 0
	var movers := 0
	var line := ""
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		var d := float(far.get(en, 0.0))
		if not en.stationary:
			movers += 1
			if d > 1.0:
				moved += 1
		if en.global_position.y < -1.0:
			fell += 1
		line += "%s%d:%.1f " % [en.kind.substr(0, 2), en.state, d]
	print("[ctest] ", id, " after 12s (kind+state:max moved m): ", line, " fps=", Engine.get_frames_per_second())
	_check("%s: %d of %d mobile enemies moved" % [id, moved, movers], moved >= movers - 1)
	_check("%s: nobody fell out of the map" % id, fell == 0)

	if night0:
		await _test_night(g, id, tag)
	await _test_combat(g, id, tag)

	# 第三場故意帶傷離開，下一場要帶著傷上場
	if index == 2:
		g.player.hp = maxi(g.player.hp - 25, 1)

	# 第二場丟掉一顆手榴彈：用掉的不會回來
	var nades0 := Campaign.grenade_total()
	if index == 1:
		g._look(g.level.player_spawn, 0.0, 20.0)
		await _wait(0.6)
		await _tap("grenade")
		await _wait(0.6)
		_check("%s: threw one grenade (%d left of %d)" % [id, g.player.grenade_total(), nades0],
			g.player.grenade_total() == nades0 - 1 and g.player.grenades_thrown == 1)
		await _wait(3.0)

	# 突襲：直升機把增援全部放下來之後才算打完
	if g.raid_count > 0:
		var before := g.enemies_total if g.raid_started else g.enemies_total + g.raid_count
		if not g.raid_started:
			g.start_raid()
		await _wait(0.3)
		var heli := g.world.get_node_or_null("Helicopter") as Helicopter
		_check("%s: raid adds %d to the garrison (%d total)" % [id, g.raid_count, g.enemies_total],
			g.enemies_total == before and g.enemies_total == int(n["count"]) + g.raid_count)
		await _snap(tag + "_6_raid_notice")
		for i in 120:
			if heli == null or not is_instance_valid(heli) or heli.dropped >= heli.count:
				break
			await _wait(0.25)
			if is_instance_valid(heli) and i == 34:
				_look_at(g, g.player.global_position, heli.global_position + Vector3(0, -5.0, 0))
				await _wait(0.2)
				await _snap(tag + "_7_raid_rappel")
		await _wait(3.5)
		_check("%s: every reinforcement is on the field (%d enemies in play)" % [id, get_tree().get_nodes_in_group("enemies").size()],
			get_tree().get_nodes_in_group("enemies").size() >= g.enemies_alive)

	# 殲滅所有敵人 → 結算
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en.state != Enemy.St.DEAD:
			en.take_hit(9999.0, "body", Vector3.FORWARD, g.player.global_position)
	await _wait(0.3)
	# 掉落物只會有彈藥或糧食
	var drops := {"ammo": 0, "food": 0}
	var bad_drop := ""
	for ch in g.world.get_children():
		var pk := ch as Pickup
		if pk == null:
			continue
		if drops.has(pk.kind):
			drops[pk.kind] = int(drops[pk.kind]) + 1
		else:
			bad_drop += pk.kind + " "
	print("[ctest] ", id, " drops from ", g.kills, " kills: ", drops)
	_check("%s: enemies drop only ammo or food %s" % [id, bad_drop], bad_drop == "")
	await _wait(2.1)
	await _snap(tag + "_4_result")
	var expect := int(n["reward"]) + g.kills * Campaign.KILL_GOLD + g.headshot_kills * Campaign.HEADSHOT_GOLD
	print("[ctest] ", id, " result: gold ", gold0, " -> ", Campaign.gold, " (expect +", expect, "), satiety=",
		Campaign.satiety, " conquered=", Campaign.conquered)
	_check("%s: reward paid and nation conquered" % id,
		Campaign.gold == gold0 + expect and Campaign.is_conquered(id) and not Campaign.in_battle())
	_check("%s: health after the battle carries over (%d -> %d)" % [id, hp0, Campaign.hp],
		Campaign.hp == clampi(hp0 + g.player.hp - start_hp, 1, Campaign.MAX_HP))
	_check("%s: unused grenades come home (%d of %d)" % [id, Campaign.grenade_total(), nades0],
		Campaign.grenade_total() == (nades0 - 1 if index == 1 else nades0))
	g.to_map()
	await _wait_scene(false)
	await _wait(0.3)
	await _snap("w1%02d_map_after_%s" % [index, id])
	# 第四場起：帶傷回來就先把生命補滿（前幾場的傷留給其他檢查用）
	if index >= 3 and Campaign.hp < Campaign.MAX_HP:
		Campaign.buy_heal()


## 各地圖的幾個取景點：[名稱, 位置, 水平角, 俯仰角]
func _views(map: String) -> Array:
	match map:
		"town":
			return [
				["street", Vector3(0, 0.1, 19), 0.0, 0.0], ["cross_east", Vector3(-6, 0.1, 0), -90.0, 2.0],
				["shop", Vector3(-9, 0.1, 15), 45.0, 0.0], ["deck", Vector3(16, 1.75, -12), 180.0, -8.0],
				["alley", Vector3(-3, 0.1, -20), 90.0, 0.0], ["gas", Vector3(20, 0.1, 19), -30.0, 3.0]]
		"farm":
			return [
				["gate", Vector3(0, 0.1, 25), 0.0, 0.0], ["yard", Vector3(0, 0.1, 6), 0.0, 3.0],
				["barn", Vector3(-17, 0.1, -1), 0.0, 6.0], ["barn_in", Vector3(-12, 0.1, -8), 50.0, 0.0],
				["dock", Vector3(9, 0.1, -11), -50.0, 4.0], ["field", Vector3(10, 0.1, 20), -30.0, 0.0],
				["silos", Vector3(-7, 0.1, -14), -25.0, 12.0]]
		"port":
			return [
				["lanes", Vector3(0, 0.1, 17), 0.0, 2.0], ["quay", Vector3(4, 0.1, -19), 80.0, 2.0],
				["ship", Vector3(-6, 0.1, -16), -20.0, 12.0], ["yard_w", Vector3(-12, 0.1, 10), 50.0, 3.0],
				["deck", Vector3(17, 1.75, 6), 0.0, -4.0], ["crane", Vector3(6, 0.1, 12), -25.0, 14.0]]
		"forest":
			return [
				["path", Vector3(0, 0.1, 14), 0.0, 0.0], ["camp", Vector3(0, 0.1, -5), 0.0, -3.0],
				["cabin", Vector3(-11, 0.1, -12), 60.0, 0.0], ["ridge", Vector3(20, 1.75, 10), 60.0, -6.0],
				["lumber", Vector3(-8, 0.1, 6), 70.0, 0.0], ["tower", Vector3(12, 0.1, -12), -45.0, 10.0]]
		"quarry":
			return [
				["pit", Vector3(0, 0.1, 17), 0.0, 2.0], ["west", Vector3(-8, 0.1, 4), 70.0, 6.0],
				["east_top", Vector3(20, 1.75, -1), 55.0, -8.0], ["crusher", Vector3(0, 0.1, -9), 0.0, 3.0],
				["crusher_in", Vector3(0, 0.1, -19), 30.0, 4.0], ["tier2", Vector3(14, 0.1, -6), -55.0, 12.0]]
		"factory":
			return [
				["yard", Vector3(0, 0.1, 20), 0.0, 4.0], ["hall_s", Vector3(0, 0.1, 2.4), 55.0, 3.0],
				["hall_s2", Vector3(-17, 0.1, 2), -80.0, 3.0], ["hall_n", Vector3(0, 0.1, -11), -60.0, 4.0],
				["deck", Vector3(15, 1.75, -17), 110.0, -8.0], ["alley_w", Vector3(-25, 0.1, 2), 0.0, 2.0],
				["alley_n", Vector3(-12, 0.1, -26), -90.0, 4.0]]
		"base":
			return [
				["gate", Vector3(0, 0.1, 24), 0.0, 2.0], ["helipad", Vector3(-6, 0.1, 13), -25.0, 2.0],
				["hangar", Vector3(-8, 0.1, -14), 80.0, 3.0], ["barracks", Vector3(11, 0.1, 8), -70.0, 2.0],
				["barracks_in", Vector3(15.5, 0.1, 7), -90.0, 0.0], ["bunker", Vector3(1, 0.1, -11), 0.0, 5.0],
				["depot", Vector3(-12, 0.1, 15), 60.0, 4.0]]
		"city":
			return [
				["avenue", Vector3(0, 0.1, 50), 0.0, 3.0], ["cross_s", Vector3(-7, 0.1, 31), -55.0, 4.0],
				["tank", Vector3(-2, 0.1, 16), -25.0, 2.0], ["rubble_top", Vector3(-15, 1.75, 14), 200.0, -6.0],
				["bank_in", Vector3(8, 0.1, 14), -70.0, 3.0], ["market", Vector3(33, 0.1, 14), -90.0, 3.0],
				["park", Vector3(-5, 0.1, -5), 45.0, 3.0], ["carpark", Vector3(8, 0.1, -3), -30.0, 10.0],
				["warehouse_in", Vector3(-37.5, 0.1, -13.5), 90.0, 3.0], ["hall", Vector3(0, 0.1, -22), 0.0, 10.0],
				["hall_in", Vector3(0, 0.1, -42), 25.0, 5.0], ["hall_roof", Vector3(0, 6.95, -42), 180.0, -10.0],
				["site", Vector3(-33, 0.1, -38), 70.0, 12.0], ["checkpoint", Vector3(33, 0.1, -36), -70.0, 5.0]]
		"fortress":
			return [
				["foot", Vector3(0, 0.1, 52), 0.0, 6.0], ["gate", Vector3(3, 0.1, 33), 5.0, 10.0],
				["breach", Vector3(-39, 0.1, 30), 0.0, 6.0], ["bailey", Vector3(0, 0.1, 19.5), 0.0, 6.0],
				["bailey_w", Vector3(-18, 0.1, 9), 70.0, 3.0], ["stables", Vector3(20, 0.1, 9), -70.0, 3.0],
				["tier1", Vector3(0, 1.75, -2), 0.0, 6.0], ["tier1_w", Vector3(-22, 1.75, -11), 80.0, 2.0],
				["flank", Vector3(44, 1.75, -24), 15.0, 6.0], ["tier2", Vector3(0, 3.35, -24), 0.0, 7.0],
				["keep", Vector3(0, 4.95, -41.5), 0.0, 10.0], ["keep_in", Vector3(0, 4.95, -46.5), 25.0, 3.0],
				["keep_roof", Vector3(0, 10.27, -46.5), 180.0, -12.0]]
	return [["plaza", Vector3(-13, 0.1, 16), -40.0, -3.0], ["north", Vector3(-2, 0.1, -11), 20.0, 2.0]]


## 夜戰：黑暗中敵人看不遠；手電筒會暴露自己，光束照到敵人背後也會引起注意
func _test_night(g: Game, id: String, tag: String) -> void:
	_hold_grenades(true)
	await get_tree().process_frame
	var pl := g.player
	var ws := pl.weapons
	var all: Array[Enemy] = []
	var torches := 0
	for n in get_tree().get_nodes_in_group("enemies"):
		var en := n as Enemy
		all.append(en)
		if en.torch:
			torches += 1
	print("[ctest] ", id, " night: sky=", g.level.sky_id, " enemy torches=", torches, "/", all.size(),
		" lamps=", g.level.lights.size(), " fps=", Engine.get_frames_per_second())
	_check("%s: night battle, at most %d enemy flashlights (%d)" % [id, Enemy.MAX_TORCHES, torches],
		pl.night and torches <= Enemy.MAX_TORCHES)
	if not ws.has_torch():
		print("[ctest] ", id, " night: current gun has no flashlight, skipping the flashlight checks")
		return
	if ws.light_on:
		ws.toggle_light()
	for en in all:
		en.set_physics_process(false)

	# ---------- 光束照到敵人背後 ----------
	var e := _unaware_enemy(g, 8.0, [])
	if e == null:
		print("[ctest] ", id, " night: no enemy with 8 m of clear ground behind, skipping the beam check")
	else:
		e.set_physics_process(true)
		_stand_behind(g, e, 8.0, 0.0)
		await _wait(1.2)
		_check("%s: standing in the dark behind an enemy goes unnoticed" % id, e.state == Enemy.St.PATROL)
		await _tap("flashlight")
		await _wait(0.2)
		_check("%s: F switches the flashlight on" % id, ws.torch_on() and pl.lit())
		await _snap(tag + "_n1_beam_on_back")
		var noticed := false
		for i in 14:
			await _wait(0.25)
			if e.state != Enemy.St.PATROL:
				noticed = true
				break
		_check("%s: a flashlight beam on an enemy's back gets noticed" % id, noticed)
		e.set_physics_process(false)
		e.stationary = false
		await _tap("flashlight")
		await _wait(0.15)
		_check("%s: F switches the flashlight off again" % id, not ws.torch_on())

	# ---------- 正面：站在暗處不會被看到，一開燈就被發現 ----------
	var space := g.get_world_3d().direct_space_state
	var target: Enemy = null
	var spot := Vector3.ZERO
	var facing := Vector3.ZERO
	for en in all:
		if en.state != Enemy.St.PATROL or en.torch or en.stationary or en == e:
			continue
		# 在這個敵人的一半視距上找一個沒被燈照到、中間沒有東西擋住的位置
		var dist := en._sight * 0.5
		for k in 16:
			var dir := Vector3(cos(TAU * k / 16.0), 0.0, sin(TAU * k / 16.0))
			var clear := true
			for h in [0.4, 1.4]:
				var from := en.global_position + Vector3(0, float(h), 0)
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * (dist + 0.8), 1)).is_empty():
					clear = false
			var p := en.global_position + dir * dist
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.6, 0), p + Vector3(0, -0.6, 0), 1))
			if not clear or down.is_empty() or absf(float(down["position"].y) - en.global_position.y) > 0.2:
				continue
			if g.level.lit_at(p) or absf(p.x) > 29.0 or absf(p.z) > 29.0:
				continue
			# 敵人實際用來看人的那條視線（眼睛 → 玩家胸口）也要是通的
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(
					en.global_position + Vector3(0, 1.6, 0), p + Vector3(0, 1.35, 0), 1)).is_empty():
				continue
			target = en
			spot = p
			facing = dir
			break
		if target != null:
			break
	if target == null:
		print("[ctest] ", id, " night: no long dark sight line on this map, skipping the dark-vision check")
	else:
		_night_front_runs += 1
		target.stationary = true
		target.rotation.y = atan2(-facing.x, -facing.z)
		target._awareness = 0.0
		target.set_physics_process(true)
		g._look(spot + Vector3(0, 0.05, 0), rad_to_deg(atan2(facing.x, facing.z)), 0.0)
		await _wait(1.6)
		var d := pl.global_position.distance_to(target.global_position)
		_check("%s: in the dark a %s facing you at %.0f m does not see you (lit=%s)" % [id, target.kind, d, pl.lit()],
			target.state == Enemy.St.PATROL and not pl.lit())
		await _snap(tag + "_n2_dark_unseen")
		await _tap("flashlight")
		var spotted := false
		for i in 14:
			await _wait(0.25)
			if target.state == Enemy.St.COMBAT:
				spotted = true
				break
		await _snap(tag + "_n3_torch_spotted")
		_check("%s: switching the flashlight on gives you away" % id, spotted)
		if not spotted:
			# 沒被發現：印出敵人的視線被什麼擋住，方便找原因
			var eye := target.global_position + Vector3(0, 1.6, 0)
			var aim := pl.global_position + Vector3(0, 1.3, 0)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, aim, 1))
			var fwd := -target.global_basis.z
			print("[ctest]   enemy ", target.kind, " at ", target.global_position, " state ", target.state,
				" sees ", target._sees, " dist ", snappedf(target._dist, 0.1), " lit ", target._player_lit,
				" beam ", target._in_beam, " torch_on ", ws.torch_on(), " player at ", pl.global_position,
				" fov deg ", snappedf(rad_to_deg(fwd.angle_to((aim - eye).normalized())), 0.1),
				" blocked by ", "nothing" if hit.is_empty() else "%s at %s" % [hit["collider"], hit["position"]])
		await _tap("flashlight")
		await _wait(0.1)
		target.stationary = false
	for en in all:
		if is_instance_valid(en):
			en.set_physics_process(true)


## 等到目前的場景換成一個新的戰鬥場景
func _wait_new_game(old: Node) -> void:
	for i in 300:
		await get_tree().process_frame
		var s := get_tree().current_scene
		if s != null and s != old and s is Game and s.is_node_ready():
			await get_tree().process_frame
			return
	_check("scene change timed out", false)


## 用靶場模式載入一張地圖，拍出生點、手電筒、俯視圖與幾個取景點
func _preview(map: String, sky: String) -> void:
	Campaign.battle = {}
	Campaign.debug_map = map
	Campaign.debug_sky = sky
	var old := get_tree().current_scene
	get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)
	await _wait_new_game(old)
	var g := _game()
	var tag := "p_%s_%s" % [map, sky]
	_check("preview %s/%s: level built with %d spawn slots, %d enemies" % [map, sky, g.level.spawns.size(), g.enemies_total],
		g.level.map_id == map and g.level.sky_id == sky and g.enemies_total == 10)
	g.player.god_mode = true
	g.start_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for n in get_tree().get_nodes_in_group("enemies"):
		n.set_physics_process(false)
	await _wait(0.6)
	await _snap(tag + "_1_spawn")
	var night := g.level.is_night()
	if night:
		await _tap("flashlight")
		await _wait(0.3)
		if not g.player.weapons.torch_on():
			print("[ctest] preview ", map, "/", sky, ": light_on ", g.player.weapons.light_on, " has_torch ",
				g.player.weapons.has_torch(), " active ", g.player.weapons.active, " current ", g.player.weapons.current,
				" fps ", Engine.get_frames_per_second())
		_check("preview %s/%s: flashlight on" % [map, sky], g.player.weapons.torch_on())
		await _snap(tag + "_1b_torch")
	var views := _views(map)
	for i in mini(views.size(), 4):
		var v: Array = views[i]
		g._look(v[1], v[2], v[3])
		await _wait(0.4)
		await _snap("%s_3_%s" % [tag, v[0]])
	print("[ctest] preview ", map, "/", sky, " fps=", Engine.get_frames_per_second())
	var top := Camera3D.new()
	top.projection = Camera3D.PROJECTION_ORTHOGONAL
	top.size = g.level.half * 2.2
	top.far = 200.0
	g.add_child(top)
	top.global_position = Vector3(0, 80, 0)
	top.rotation_degrees = Vector3(-90, 0, 0)
	top.current = true
	g._ui_root.visible = false
	await _wait(0.3)
	await _snap(tag + "_2_overview")
	g._leave()
