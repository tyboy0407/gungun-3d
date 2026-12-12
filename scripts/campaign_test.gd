class_name CampaignTest
extends Node
## 戰役自動測試：執行時加上 -- --campaign-test=<資料夾>。
## 會實際操作世界地圖（買槍、升級、買食物、治療、加裝手電筒）、依序打完十一個邦國
## （白天與夜晚輪流）、測試撤退與戰死歸零，並把各畫面與八張地圖的截圖存到指定資料夾，
## 最後還原原本的存檔並結束。

var out_dir := ""
var _backup := PackedByteArray()
var _had_save := false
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
	for map in ["desert", "town", "farm", "port", "forest", "quarry", "factory", "base"]:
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


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	if OS.get_cmdline_user_args().has("--ctest-night"):
		await _run_night_only()
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ctest-combat="):
			await _run_combat_only(a.trim_prefix("--ctest-combat=").split(","))
			return
	_had_save = FileAccess.file_exists(Campaign.SAVE_PATH)
	if _had_save:
		_backup = FileAccess.get_file_as_bytes(Campaign.SAVE_PATH)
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
	_check("world has %d nations" % Campaign.NATIONS.size(), Campaign.NATIONS.size() == 11)
	_check("only neighbours attackable",
		Campaign.can_attack("sandwell") and Campaign.can_attack("rusttown")
		and not Campaign.can_attack("blackrye") and not Campaign.can_attack("granary")
		and not Campaign.can_attack("mistport") and not Campaign.can_attack("stackcity"))
	_check("cannot fit a flashlight to a gun you do not own", not Campaign.buy_light("rifle"))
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
	_map().show_armory()
	await _wait(0.2)
	await _snap("w07_armory_bought")
	_map().close_modal()
	_map().selected = "home"
	_map()._refresh_info()
	await _wait(0.2)
	await _snap("w08_map_home_lights")

	# ---------- 其餘十場：白天與夜晚輪流 ----------
	var order := ["rusttown", "blackrye", "saltridge", "ironrail", "mistport", "deadwood", "stonegorge",
		"stackcity", "ironveil", "granary"]
	for i in order.size():
		if order[i] == "granary":
			_check("granary only opens once a northern nation falls", Campaign.can_attack("granary"))
		await _battle(order[i], i + 1, false)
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
	_check("death also resets health, time and flashlights", Campaign.hp == Campaign.MAX_HP and Campaign.clock == 0
		and Campaign.lights.is_empty())
	g.to_map()
	await _wait_scene(false)
	await _wait(0.3)
	await _snap("w30_title_after_death")

	# ---------- 地圖預覽：戰役裡沒遇到的日夜組合 ----------
	for pv in [["port", "overcast"], ["forest", "night"], ["quarry", "dust"], ["factory", "night_fog"],
			["base", "day"], ["farm", "night"], ["desert", "night_fog"]]:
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
func _test_stealth(g: Game) -> void:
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
	g._look(spot, 0.0, 0.0)
	await _wait(0.3)
	var list: Array[Enemy] = []
	var patient: Enemy = null
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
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
		_check("%s: wounded enemy hid and bandaged itself (hp %.0f -> %.0f)" % [id, hp0, patient.hp],
			patient.bandages == 0 and patient.hp >= hp0 + 25.0)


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

	# 俯視全圖
	var top := Camera3D.new()
	top.projection = Camera3D.PROJECTION_ORTHOGONAL
	top.size = 66.0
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
	return [["plaza", Vector3(-13, 0.1, 16), -40.0, -3.0], ["north", Vector3(-2, 0.1, -11), 20.0, 2.0]]


## 夜戰：黑暗中敵人看不遠；手電筒會暴露自己，光束照到敵人背後也會引起注意
func _test_night(g: Game, id: String, tag: String) -> void:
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
	top.size = 66.0
	top.far = 200.0
	g.add_child(top)
	top.global_position = Vector3(0, 80, 0)
	top.rotation_degrees = Vector3(-90, 0, 0)
	top.current = true
	g._ui_root.visible = false
	await _wait(0.3)
	await _snap(tag + "_2_overview")
	g._leave()
