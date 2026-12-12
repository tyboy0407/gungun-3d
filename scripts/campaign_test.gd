class_name CampaignTest
extends Node
## 戰役自動測試：執行時加上 -- --campaign-test=<資料夾>。
## 會實際操作世界地圖（買槍、升級、買食物）、依序打完六個邦國、測試撤退與戰死歸零，
## 並把各畫面與三張地圖的截圖存到指定資料夾，最後還原原本的存檔並結束。

var out_dir := ""
var _backup := PackedByteArray()
var _had_save := false
var _fails := 0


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


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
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
	_check("only neighbours attackable",
		Campaign.can_attack("sandwell") and Campaign.can_attack("rusttown")
		and not Campaign.can_attack("blackrye") and not Campaign.can_attack("granary"))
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

	# 用第一場的賞金買東西
	var gold0 := Campaign.gold
	_check("buy shotgun", Campaign.buy_weapon("shotgun") and Campaign.gold == gold0 - 220)
	_check("shotgun comes with ammo", int(Campaign.ammo.get("shotgun", 0)) == 21)
	Campaign.gold += 3000
	Campaign.changed.emit()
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
	_map().show_armory()
	await _wait(0.2)
	await _snap("w07_armory_bought")
	_map().close_modal()

	# ---------- 其餘五場 ----------
	var order := ["rusttown", "blackrye", "saltridge", "ironrail", "granary"]
	for i in order.size():
		await _battle(order[i], i + 1, false)
	_check("campaign won", Campaign.won and Campaign.conquered.size() == 6)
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
	g.retreat()
	await _wait_scene(false)
	_check("retreat: no conquest, satiety paid (%d)" % Campaign.satiety,
		Campaign.active and not Campaign.is_conquered("sandwell")
		and Campaign.satiety == Campaign.START_SATIETY - 20 and Campaign.gold == Campaign.START_GOLD)

	# ---------- 飢餓懲罰 ----------
	Campaign.satiety = 30
	_check("begin battle hungry", Campaign.begin_battle("sandwell"))
	get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)
	await _wait_scene(true)
	g = _game()
	print("[ctest] hungry: satiety=", Campaign.satiety, " max_hp=", g.player.max_hp, " speed=", g.player.speed_scale)
	_check("hunger lowers hp and speed", g.player.max_hp == 65 and is_equal_approx(g.player.speed_scale, 0.82))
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
	g.to_map()
	await _wait_scene(false)
	await _wait(0.3)
	await _snap("w30_title_after_death")

	# ---------- 還原存檔 ----------
	if _had_save:
		var f := FileAccess.open(Campaign.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Campaign.SAVE_PATH))
	print("[ctest] done, failures=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)


## 打一場：檢查部署、導航與結算，並截圖
func _battle(id: String, index: int, pistol_only: bool) -> void:
	var n := Campaign.nation(id)
	var gold0 := Campaign.gold
	var sat0 := Campaign.satiety
	_check("begin battle %s" % id, Campaign.begin_battle(id))
	get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)
	await _wait_scene(true)
	var g := _game()
	var ws := g.player.weapons
	var tag := "b%d_%s" % [index, id]
	print("[ctest] ", id, ": map=", g.cfg["map"], " sky=", g.cfg["sky"], " enemies=", g.enemies_total,
		" max_hp=", g.player.max_hp, " owned=", ws.owned, " mags=", ws.mags, " reserves=", ws.reserves)
	_check("%s: garrison size %d" % [id, int(n["count"])], g.enemies_total == int(n["count"]))
	_check("%s: march cost paid" % id, Campaign.satiety == maxi(sat0 - int(n["march"]), 0))
	await _wait(0.3)
	await _snap(tag + "_0_brief")
	g.player.god_mode = true
	g.start_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(0.8)
	await _snap(tag + "_1_spawn")
	if pistol_only:
		_check("pistol only at start", ws.owned == [true, false, false, false] and ws.current == 0)
		ws.switch_to(1)
		await _wait(0.5)
		_check("cannot switch to an unowned gun", ws.current == 0)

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
	var views: Array = []
	match str(g.cfg["map"]):
		"town":
			views = [
				["street", Vector3(0, 0.1, 19), 0.0, 0.0], ["cross_east", Vector3(-6, 0.1, 0), -90.0, 2.0],
				["shop", Vector3(-9, 0.1, 15), 45.0, 0.0], ["deck", Vector3(16, 1.75, -12), 180.0, -8.0],
				["alley", Vector3(-3, 0.1, -20), 90.0, 0.0], ["gas", Vector3(20, 0.1, 19), -30.0, 3.0]]
		"farm":
			views = [
				["gate", Vector3(0, 0.1, 25), 0.0, 0.0], ["yard", Vector3(0, 0.1, 6), 0.0, 3.0],
				["barn", Vector3(-17, 0.1, -1), 0.0, 6.0], ["barn_in", Vector3(-12, 0.1, -8), 50.0, 0.0],
				["dock", Vector3(9, 0.1, -11), -50.0, 4.0], ["field", Vector3(10, 0.1, 20), -30.0, 0.0],
				["silos", Vector3(-7, 0.1, -14), -25.0, 12.0]]
		_:
			views = [["plaza", Vector3(-13, 0.1, 16), -40.0, -3.0], ["north", Vector3(-2, 0.1, -11), 20.0, 2.0]]
	for v in views:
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

	# 殲滅所有敵人 → 結算
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if en.state != Enemy.St.DEAD:
			en.take_hit(9999.0, "body", Vector3.FORWARD, g.player.global_position)
	await _wait(2.4)
	await _snap(tag + "_4_result")
	var expect := int(n["reward"]) + g.kills * Campaign.KILL_GOLD + g.headshot_kills * Campaign.HEADSHOT_GOLD
	print("[ctest] ", id, " result: gold ", gold0, " -> ", Campaign.gold, " (expect +", expect, "), satiety=",
		Campaign.satiety, " conquered=", Campaign.conquered)
	_check("%s: reward paid and nation conquered" % id,
		Campaign.gold == gold0 + expect and Campaign.is_conquered(id) and not Campaign.in_battle())
	g.to_map()
	await _wait_scene(false)
	await _wait(0.3)
	await _snap("w1%d_map_after_%s" % [index, id])
