class_name LegionTest
extends CampaignTest
## 「瞭望塔掛梯、槍枝型號、荒野軍團」這一批功能的自動測試。
## 執行：-- --campaign-test=<資料夾> 再加上下面其中一個模式
##   --ctest-ladder   每張有瞭望塔的地圖都實際爬一次梯子（上去、下來）
##   --ctest-models   槍枝型號：數值、軍械庫購買與切換、戰場上的槍模
##   --ctest-car      裝甲車：行駛、機槍、打爆輪胎、擊斃駕駛、乘員下車
##   --ctest-lair     巢穴地圖與整個流程：討伐、仇恨值、獎勵、裝甲車突襲
##   --ctest-legion   以上全部
## 開發時用的小範圍模式：--ctest-gunner（只測機槍手）、--ctest-lairmap（只檢查巢穴地圖）、--ctest-mapshot（只拍世界地圖的巢穴情報）

const TOWER_MAPS: Array[String] = ["desert", "town", "farm", "port", "forest", "factory", "base", "city", "lair"]


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var args := OS.get_cmdline_user_args()
	var all := args.has("--ctest-legion")
	await _wait(0.5)
	_had_save = FileAccess.file_exists(Campaign.SAVE_PATH)
	if _had_save:
		_backup = FileAccess.get_file_as_bytes(Campaign.SAVE_PATH)
	Campaign.force_raid = false
	if all or args.has("--ctest-ladder"):
		await _run_ladders()
	if all or args.has("--ctest-models"):
		await _run_models()
	if all or args.has("--ctest-car"):
		await _run_car()
	if args.has("--ctest-gunner"):
		await _run_gunner_only()
	if args.has("--ctest-mapshot"):
		await _run_mapshot()
	if all or args.has("--ctest-lair") or args.has("--ctest-lairmap"):
		await _run_lair()
	_restore_save()
	print("[ctest] done, failures=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- 梯子

func _run_ladders() -> void:
	for map in TOWER_MAPS:
		if not Campaign.MAP_NAMES.has(map):
			continue
		var g := await _load_debug(map, "day", 1)
		_check("%s: has a climbable ladder (%d)" % [map, g.level.ladders.size()], not g.level.ladders.is_empty())
		var n := 0
		for lad in g.level.ladders:
			await _climb_test(g, lad, "%s#%d" % [map, n], n == 0)
			n += 1
		g._leave()


## 把玩家放在梯腳，按住前進爬上平台，再倒退走下來
func _climb_test(g: Game, lad: Dictionary, tag: String, shot: bool) -> void:
	var p := g.player
	var out: Vector3 = lad["out"]
	var foot: Vector3 = lad["pos"]
	var top: float = lad["top"]
	var base: float = lad["base"]
	# 梯腳前面要有站得下一個人的空間
	var space := g.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = 1
	var clear := true
	for d in [0.5, 1.0, 1.6]:
		for y in [base + 1.0, (base + top) * 0.5, top - 0.9]:
			var yy: float = y
			var dd: float = d
			if dd > 0.6 and yy > base + 1.2:
				continue
			q.transform = Transform3D(Basis.IDENTITY, foot + out * dd + Vector3(0, yy - base + 0.02, 0))
			if not space.intersect_shape(q, 1).is_empty():
				clear = false
	_check("%s: room to stand at the foot of the ladder and to climb it" % tag, clear)

	p.global_position = foot + out * 1.4 + Vector3(0, 0.1, 0)
	p.velocity = Vector3.ZERO
	p.yaw = atan2(out.x, out.z)
	p.pitch = 0.0
	await _wait(0.3)
	_check("%s: hint shows only once you step up to the ladder" % tag, not p.ladder_hint())
	_press("move_forward", true)
	var grabbed := false
	var max_y := p.global_position.y
	for i in 60:
		await _wait(0.1)
		grabbed = grabbed or p.on_ladder
		max_y = maxf(max_y, p.global_position.y)
		if i == 9 and shot:
			await _snap("ladder_%s_climbing" % tag.replace("#", "_"))
		if not p.on_ladder and p.is_on_floor() and p.global_position.y > top - 0.3:
			break
	await _wait(0.4)
	_press("move_forward", false)
	await _wait(0.3)
	var centre: Vector3 = foot - out * 1.9
	var flat := Vector2(p.global_position.x - centre.x, p.global_position.z - centre.z).length()
	print("[ctest] ", tag, " after climbing: y=", snappedf(p.global_position.y, 0.01), " (deck ", snappedf(top - 0.05, 0.01),
		") dist from tower centre=", snappedf(flat, 0.01), " on_floor=", p.is_on_floor())
	_check("%s: grabbed the ladder" % tag, grabbed)
	_check("%s: standing on the deck after holding forward" % tag,
		p.is_on_floor() and absf(p.global_position.y - (top - 0.05)) < 0.12 and flat < 1.75)
	if shot:
		p.yaw += PI
		p.pitch = deg_to_rad(-12.0)
		await _wait(0.3)
		await _snap("ladder_%s_top" % tag.replace("#", "_"))
		p.yaw -= PI
		p.pitch = 0.0

	# 倒退走出平台：要抓住梯子慢慢下來，不是直接摔下去
	_press("move_back", true)
	var hung := false
	var fastest := 0.0
	for i in 60:
		await _wait(0.1)
		hung = hung or p.on_ladder
		fastest = minf(fastest, p.velocity.y)
		if p.is_on_floor() and p.global_position.y < base + 0.4:
			break
	_press("move_back", false)
	await _wait(0.2)
	print("[ctest] ", tag, " after backing off: y=", snappedf(p.global_position.y, 0.01), " fastest fall=", snappedf(fastest, 0.01))
	_check("%s: backing off the deck catches the ladder and climbs down" % tag,
		hung and p.global_position.y < base + 0.4 and fastest > -Player.CLIMB_SPEED - 0.6)

	# 爬到一半放開按鍵：停在梯子上；按跳躍：放手落地
	_press("move_forward", true)
	await _wait(0.9)
	_press("move_forward", false)
	await _wait(0.5)
	var y0 := p.global_position.y
	await _wait(0.5)
	_check("%s: letting go of the keys half-way just hangs there" % tag,
		p.on_ladder and absf(p.global_position.y - y0) < 0.05 and y0 > base + 0.8)
	await _tap("jump")
	await _wait(1.2)
	_check("%s: jump lets go of the ladder" % tag, not p.on_ladder and p.is_on_floor() and p.global_position.y < base + 0.4)


# ---------------------------------------------------------------- 共用

## 等「遊戲時間」t 秒。
## CampaignTest 的 _wait 用的是忽略 time_scale 的計時器，實測在高幀數下比遊戲時間快兩倍多（等 0.5 秒其實只過了 0.22 秒），
## 這裡的檢查很多和時間有關（射速、車速、繞一圈要多久），所以改成自己累加每一幀的 delta。
func _wait(t: float) -> void:
	var left := t
	while left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()


## 測試會動到戰役存檔：結束時還原成跑測試之前的樣子
func _restore_save() -> void:
	Campaign.force_legion = null
	Campaign.force_lair_gun = null
	Campaign.debug_cars = -1
	Campaign.debug_models = {}
	Campaign.battle = {}
	if _had_save:
		var f := FileAccess.open(Campaign.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Campaign.SAVE_PATH))
	Campaign.load_save()


func _to_map() -> WorldMap:
	Campaign.battle = {}
	get_tree().paused = false
	get_tree().change_scene_to_file(Campaign.MAP_SCENE)
	await _wait_scene(false)
	await _wait(0.3)
	return _map()


func _freeze_enemies() -> void:
	for n in get_tree().get_nodes_in_group("enemies"):
		n.set_physics_process(false)


func _legion_enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and str(e.name).begins_with("Legion_") and e.state != Enemy.St.DEAD:
			out.append(e)
	return out


func _kill_all(g: Game) -> void:
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and e.state != Enemy.St.DEAD:
			e.take_hit(9999.0, "body", Vector3.FORWARD, g.player.global_position)
	for c in g.cars:
		if c.gunner_alive:
			c.hit("gunner_head", 9999.0, c.global_position + Vector3(0, 3, 0), Vector3.DOWN)


## 讓還在跑的車癱瘓，等車裡的人下車
func _stop_cars(g: Game) -> void:
	for c in g.cars:
		if not c.halted:
			c.hit("tire0", 9999.0, c.global_position, Vector3.RIGHT)
			c.hit("tire1", 9999.0, c.global_position, Vector3.RIGHT)
	for i in 40:
		var out := true
		for c in g.cars:
			if not c.crew_out:
				out = false
		if out:
			return
		await _wait(0.25)


## 換到第 i 把槍並等它舉好
func _take(g: Game, i: int) -> void:
	g.player.weapons.switch_to(i)
	await _wait(0.9)


## 站在 pos、瞄準 target 開 n 槍（每槍之間等一下，讓後座力回正）
func _shoot_at(g: Game, pos: Vector3, target: Vector3, shots := 1, gap := 0.45) -> void:
	for i in shots:
		_look_at(g, pos, target)
		await _wait(0.12)
		_look_at(g, pos, target)
		await _tap("fire", 0.05)
		await _wait(gap)


# ---------------------------------------------------------------- 槍枝型號

func _run_models() -> void:
	# ---- 數值與槍模 ----
	for m in WeaponData.MODELS:
		var info: Dictionary = WeaponData.MODELS[m]
		var cat := str(info["cat"])
		var base: WeaponData
		var mod: WeaponData
		for d in WeaponData.all():
			if d.id == cat:
				base = d
		for d2 in WeaponData.all():
			if d2.id == cat:
				mod = d2
		WeaponData.apply_model(mod, m)
		print("[ctest] model %s (%s): dmg %.0f -> %.0f, mag %d -> %d, interval %.2f -> %.2f, auto %s -> %s, cycle '%s' -> '%s'" % [
			m, info["name"], base.damage, mod.damage, base.mag_size, mod.mag_size, base.fire_interval, mod.fire_interval,
			base.auto, mod.auto, base.cycle, mod.cycle])
		_check("model %s: applies on top of the %s, renamed to %s" % [m, cat, mod.display_name],
			mod.model == m and mod.id == cat and mod.display_name == str(info["name"]) and mod.display_name != base.display_name)
		_check("model %s: plays differently from the base gun" % m,
			not is_equal_approx(mod.damage, base.damage) or mod.mag_size != base.mag_size
			or not is_equal_approx(mod.fire_interval, base.fire_interval))
		_check("model %s: sane numbers" % m, mod.damage > 0.0 and mod.mag_size > 0 and mod.fire_interval > 0.03
			and mod.reserve_max >= mod.reserve and int(info["price"]) > 0 and int(info["mag_price"]) > 0)
		var vm := GunBuilder.build(cat, true, m)
		var wm := GunBuilder.build(cat, false, m)
		var plain := GunBuilder.build(cat, true)
		_check("model %s: has its own gun model (%d parts, base %d)" % [m, vm.get_child_count(), plain.get_child_count()],
			vm != null and wm != null and vm.get_child_count() > 0 and wm.get_child_count() > 0)
		vm.free()
		wm.free()
		plain.free()
	_check("every gun category lists its models",
		WeaponData.models_for("rifle").size() == 2 and WeaponData.models_for("pistol").size() == 1
		and WeaponData.models_for("sniper").size() == 1 and WeaponData.models_for("shotgun").size() == 1
		and WeaponData.models_for("knife").is_empty())

	# ---- 戰役：購買、切換、存檔 ----
	var map := await _to_map()
	map._start_new_run()
	await _wait(0.2)
	map.close_modal()
	Campaign.gold = 5000
	_check("new run: no models, base guns", Campaign.models.is_empty() and Campaign.model_of("pistol") == ""
		and Campaign.models_missing().size() == WeaponData.MODELS.size())
	_check("cannot swap to a model you do not own", not Campaign.equip_model("pistol", "pistol_heavy"))
	var gold0 := Campaign.gold
	_check("buy the heavy pistol: paid, owned, equipped at once",
		Campaign.buy_model("pistol_heavy") and Campaign.gold == gold0 - int(WeaponData.MODELS["pistol_heavy"]["price"])
		and Campaign.owns_model("pistol_heavy") and Campaign.model_of("pistol") == "pistol_heavy")
	_check("cannot buy the same model twice", not Campaign.buy_model("pistol_heavy"))
	var pistol := Campaign.weapon_list()[0]
	_check("armory list shows the heavy pistol (%s, dmg %.0f, mag %d)" % [pistol.display_name, pistol.damage, pistol.mag_size],
		pistol.model == "pistol_heavy" and pistol.mag_size == 7)
	_check("ammo is priced per model", Campaign.mag_price("pistol") == int(WeaponData.MODELS["pistol_heavy"]["mag_price"]))
	_check("swap back to the base pistol and forth again",
		Campaign.equip_model("pistol", "") and Campaign.weapon_list()[0].model == ""
		and Campaign.mag_price("pistol") == int(Campaign.SHOP["pistol"]["mag_price"])
		and Campaign.equip_model("pistol", "pistol_heavy") and not Campaign.equip_model("pistol", "pistol_heavy"))
	# 還沒有步槍就買衝鋒槍：連槍種一起到手
	_check("buying an SMG without owning a rifle gives you the rifle slot too",
		not Campaign.owns("rifle") and Campaign.buy_model("rifle_smg") and Campaign.owns("rifle")
		and Campaign.model_of("rifle") == "rifle_smg" and int(Campaign.ammo.get("rifle", 0)) > 0)
	_check("a model only fits its own category", not Campaign.equip_model("rifle", "pistol_heavy"))
	_check("second rifle model: both stay owned, the new one is equipped",
		Campaign.buy_model("rifle_battle") and Campaign.model_of("rifle") == "rifle_battle"
		and Campaign.owns_model("rifle_smg") and Campaign.equip_model("rifle", "rifle_smg"))
	# 升級跟著槍種
	var smg0 := Campaign.weapon_list()[1]
	_check("upgrades belong to the category and still apply to the model",
		Campaign.buy_upgrade("rifle", "dmg") and Campaign.weapon_list()[1].damage > smg0.damage
		and Campaign.weapon_list()[1].model == "rifle_smg")
	Campaign.save()
	Campaign.models = {}
	Campaign.models_owned = {}
	Campaign.load_save()
	_check("models survive save / load", Campaign.model_of("rifle") == "rifle_smg" and Campaign.model_of("pistol") == "pistol_heavy"
		and Campaign.owns_model("rifle_battle") and Campaign.models_missing().size() == WeaponData.MODELS.size() - 3)
	map = _map()
	map._refresh()
	map.show_armory()
	await _wait(0.4)
	await _snap("m1_armory_models")
	Campaign.gold = 0
	Campaign.changed.emit()
	await _wait(0.3)
	await _snap("m2_armory_broke")
	map.close_modal()

	# ---- 帶上戰場 ----
	Campaign.gold = 5000
	Campaign.buy_model("sniper_semi")
	Campaign.buy_model("shotgun_auto")
	var nation_id := _first_nation()
	Campaign.force_legion = false
	Campaign.force_raid = false
	_check("march out with the new guns (%s)" % nation_id, nation_id != "" and Campaign.begin_battle(nation_id))
	get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)
	await _wait_scene(true)
	var g := _game()
	g.player.god_mode = true
	g.start_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_freeze_enemies()
	var ws := g.player.weapons
	var want := ["pistol_heavy", "rifle_smg", "sniper_semi", "shotgun_auto"]
	var lane := _open_lane(g, 14.0)
	if not lane.is_empty():
		g._look(lane[0], lane[1], 0.0)
	for i in 4:
		await _take(g, i)
		var d := ws.current_data()
		_check("battle: slot %d is the %s with a full %d-round magazine" % [i + 1, d.display_name, d.mag_size],
			ws.current == i and d.model == want[i] and ws.mags[i] == d.mag_size)
		await _snap("m3_hands_%s" % want[i])
		var shots0 := ws.shots_total
		var frames0 := Engine.get_process_frames()
		_press("fire", true)
		await _wait(0.5)
		_press("fire", false)
		await _wait(0.4)
		var fired := ws.shots_total - shots0
		print("[ctest] ", want[i], " fired ", fired, " shots in 0.5 s of holding the trigger (",
			Engine.get_process_frames() - frames0, " frames in 0.9 s, mag ", ws.mags[i], ")")
		match want[i]:
			"pistol_heavy":
				_check("heavy pistol is semi-auto: one shot per pull", fired == 1)
			"rifle_smg":
				_check("SMG sprays fast (%d shots in 0.5 s)" % fired, fired >= 5)
			"sniper_semi":
				_check("semi-auto sniper fires without working a bolt", fired == 1 and d.cycle == "")
			"shotgun_auto":
				# 半自動：扣一下一發，不用拉護木，所以半秒內可以再補一槍（泵動式要等 0.85 秒）
				var s0 := ws.shots_total
				await _tap("fire", 0.05)
				await _wait(0.42)
				await _tap("fire", 0.05)
				await _wait(0.3)
				_check("semi-auto shotgun: one shell per pull, two quick pulls = two blasts (%d)" % (ws.shots_total - s0),
					fired == 1 and ws.shots_total - s0 == 2 and d.cycle == "")
	# 半自動狙擊槍：開鏡開槍後不會退鏡
	await _take(g, 2)
	_press("aim", true)
	await _wait(0.6)
	var was_scoped := ws.scoped
	await _tap("fire", 0.05)
	await _wait(0.3)
	_check("semi-auto sniper stays scoped after a shot (scoped %s -> %s)" % [was_scoped, ws.scoped], was_scoped and ws.scoped)
	_press("aim", false)
	await _wait(0.2)
	g._leave()
	Campaign.battle = {}


func _first_nation() -> String:
	for n in Campaign.NATIONS:
		if Campaign.can_attack(n["id"]):
			return n["id"]
	return ""


# ---------------------------------------------------------------- 裝甲車

func _load_car_range(count := 1) -> Game:
	Campaign.debug_cars = 1
	var g := await _load_debug("lair", "day", count)
	_freeze_enemies()
	return g


func _run_car() -> void:
	var g := await _load_car_range()
	var pl := g.player
	var car: ArmoredCar = g.cars[0] if not g.cars.is_empty() else null
	_check("car: one armored car patrols the lair, its crew of %d counts as garrison (%d total)" % [ArmoredCar.CREW, g.enemies_total],
		car != null and g.enemies_total == 1 + ArmoredCar.CREW and g.enemies_alive == g.enemies_total)
	if car == null:
		g._leave()
		return
	_check("car: starts far from the player (%.0f m)" % car.global_position.distance_to(pl.global_position),
		car.global_position.distance_to(pl.global_position) > 55.0)
	# ---- 繞一圈：一直在路上、不會卡住 ----
	var start := car.global_position
	var lo := LevelLair.ROAD - LevelLair.ROAD_W * 0.5
	var hi := LevelLair.ROAD + LevelLair.ROAD_W * 0.5
	var off_road := -99.0
	var travelled := 0.0
	var last := start
	var top_speed := 0.0
	var lap := -1.0
	var t := 0.0
	var shot_at := {4.0: "c1_driving", 9.5: "c1_corner"}
	while t < 60.0:
		await _wait(0.25)
		t += 0.25
		var p := car.global_position
		travelled += p.distance_to(last)
		last = p
		top_speed = maxf(top_speed, car.speed)
		# 四個輪子都要壓在柏油上（環形道路，或轉角內側多鋪的那一塊）
		var pad := lo - LevelLair.CORNER_PAD
		for w in ArmoredCar.WHEELS:
			var wp := car.to_global(w)
			var ring := maxf(absf(wp.x), absf(wp.z))
			var inner := lo - ring
			if absf(wp.x) >= pad and absf(wp.z) >= pad:
				inner = -1.0
			off_road = maxf(off_road, maxf(inner, ring - hi))
		for k in shot_at.keys():
			if t >= float(k) and t < float(k) + 0.25:
				_cam_on(g, p + Vector3(7, 4.5, 9).rotated(Vector3.UP, car.rotation.y), p + Vector3(0, 1.2, 0))
				await _wait(0.1)
				await _snap(str(shot_at[k]))
				_cam_off(g)
		if travelled > 60.0 and p.distance_to(start) < 4.0:
			lap = t
			break
	print("[ctest] car lap: ", snappedf(lap, 0.1), " s, ", snappedf(travelled, 1.0), " m, top speed ", snappedf(top_speed, 0.1),
		", margin to the edge of the asphalt ", snappedf(-off_road, 0.1))
	_check("car: drives a whole lap of the ring road and comes back (%.0f s, %.0f m)" % [lap, travelled],
		lap > 20.0 and travelled > 180.0)
	_check("car: keeps its wheels on the asphalt all the way round (margin %.1f m)" % -off_road, off_road <= 0.0)
	_check("car: cruises at about %.1f m/s (%.1f)" % [ArmoredCar.SPEED, top_speed],
		top_speed > ArmoredCar.SPEED * 0.9 and top_speed <= ArmoredCar.SPEED + 0.01)
	_check("car: nobody noticed the player hiding behind the rocks (%d shots)" % car.mg_shots, car.mg_shots == 0)

	# ---- 前面有人就煞車 ----
	await _wait_straight(car)
	var fwd := _flat(-car.global_basis.z)
	g._look(car.global_position + fwd * 8.5 + Vector3(0, 0.1, 0), 0.0, 0.0)
	await _wait(1.8)
	var gap := car.global_position.distance_to(pl.global_position)
	_check("car: brakes for someone standing in the road (speed %.1f, stopped %.1f m short)" % [car.speed, gap],
		car.speed < 0.3 and gap > 2.8 and not car.halted)
	await _snap("c2_braking")
	# ---- 機槍手：看到人就轉過來掃射 ----
	var shots0 := car.mg_shots
	var hurt0 := pl.damage_taken
	await _wait(3.5)
	var mg := car.mg_shots - shots0
	var hurt := pl.damage_taken - hurt0
	_check("car: the roof gunner opens up on a player in plain sight (%d shots, %d damage)" % [mg, hurt],
		car.gunner_sees and mg >= 6)
	_check("car: some of those rounds hit, but it is not a laser (%d damage from %d shots)" % [hurt, mg],
		hurt > 0 and hurt < int(mg * ArmoredCar.MG_DMG))
	# 讓開之後繼續開
	g._look(Vector3(0, 0.1, 41.5), 0.0, 0.0)
	await _wait(3.0)
	_check("car: drives on once the road is clear (speed %.1f)" % car.speed, car.speed > 3.0)

	# ---- 車身打不穿 ----
	await _park_south(car)
	await _take(g, 1)
	var side := _flat(car.global_basis.x)
	var hull := car.to_global(Vector3(1.1, 1.0, 0.6))
	var kills0 := g.kills
	await _shoot_at(g, hull + side * 9.0 - Vector3(0, 1.0, 0), hull, 3, 0.3)
	_check("car: the hull shrugs off rifle fire", car.flat_tires() == 0 and car.driver_alive and g.kills == kills0)
	# ---- 打爆一個輪胎：變慢；兩個：癱瘓 ----
	var wheel := car.to_global(ArmoredCar.WHEELS[1] + Vector3(0.2, 0.0, 0.0))
	var stand := wheel + side * 9.0 + Vector3(0, -0.4, 0)
	var n := 0
	while car.tire_hp[1] > 0.0 and n < 8:
		await _shoot_at(g, stand, wheel, 1, 0.35)
		n += 1
	_check("car: %d rifle rounds burst a tire" % n, car.tire_hp[1] <= 0.0 and n >= 2 and n <= 4 and not car.halted)
	_cam_on(g, wheel + side * 4.0 + Vector3(0, 1.2, 0) - car.global_basis.z * 2.0, wheel)
	await _wait(0.2)
	await _snap("c3_flat_tire")
	_cam_off(g)
	g._look(Vector3(0, 0.1, 41.5), 0.0, 0.0)
	car.hold = 0.0
	await _wait(1.0)
	await _wait_straight(car)
	await _wait(1.0)
	_check("car: limps along on one flat (%.1f m/s)" % car.speed,
		car.speed > 1.0 and car.speed <= ArmoredCar.SPEED * ArmoredCar.FLAT_SPEED + 0.05)
	await _park_south(car)
	side = _flat(car.global_basis.x)
	wheel = car.to_global(ArmoredCar.WHEELS[3] + Vector3(0.2, 0.0, 0.0))
	stand = wheel + side * 9.0 + Vector3(0, -0.4, 0)
	var alive0 := g.enemies_alive
	n = 0
	while car.tire_hp[3] > 0.0 and n < 8:
		await _shoot_at(g, stand, wheel, 1, 0.35)
		n += 1
	car.hold = 0.0
	_check("car: a second flat immobilises it for good", car.halted and car.halt_reason == "tires" and car.flat_tires() == 2)
	g._look(Vector3(0, 0.1, 41.5), 0.0, 0.0)
	await _wait(2.6)
	var crew := _legion_enemies()
	var hunting := 0
	var stuck := ""
	for e in crew:
		if e.state != Enemy.St.PATROL:
			hunting += 1
		var local := car.to_local(e.global_position)
		if absf(local.x) < 1.2 and absf(local.z) < 2.6:
			stuck += "%s inside the hull " % e.name
	_check("car: the passengers and the driver pile out (%d on foot, %d hunting) %s" % [crew.size(), hunting, stuck],
		car.crew_out and crew.size() == ArmoredCar.PASSENGERS + 1 and hunting == crew.size() and stuck == "")
	_check("car: nobody was counted twice (%d alive, %d total)" % [g.enemies_alive, g.enemies_total],
		g.enemies_alive == alive0 and g.enemies_total == 1 + ArmoredCar.CREW)
	_freeze_enemies()
	_cam_on(g, car.global_position + Vector3(8, 5, 8), car.global_position + Vector3(0, 1, 0))
	await _wait(0.2)
	await _snap("c4_dismounted")
	_cam_off(g)
	await _wait(1.0)
	_check("car: it never moves again (speed %.2f)" % car.speed, car.speed < 0.05)
	await _gunner_checks(g, car)
	_check("car: the battle is not over while its crew is alive", g.state == Game.GS.PLAYING)
	_kill_all(g)
	await _wait(0.5)
	_check("car: wiping out the crew and the garrison wins", g.state == Game.GS.WON)
	await _wait(1.8)
	g._leave()

	# ---- 第二輛：擊斃駕駛 ----
	g = await _load_car_range()
	pl = g.player
	car = g.cars[0]
	await _wait(3.0)
	await _wait_straight(car)
	car.hold = 999.0
	await _wait(1.6)
	await _take(g, 1)
	var ahead := _flat(-car.global_basis.z)
	var slit := car.to_global(Vector3(-0.4, 1.9, -1.24))
	var spot := car.global_position + ahead * 11.0 - _flat(car.global_basis.x) * 0.4
	kills0 = g.kills
	alive0 = g.enemies_alive
	_cam_on(g, car.global_position + ahead * 7.0 + Vector3(0, 2.2, 0) - car.global_basis.x * 2.5, slit)
	await _wait(0.2)
	await _snap("c6_driver_window")
	_cam_off(g)
	n = 0
	while car.driver_alive and n < 6:
		await _shoot_at(g, spot, slit, 1, 0.35)
		n += 1
	car.hold = 0.0
	_check("car: %d rifle rounds through the windscreen slit kill the driver" % n,
		not car.driver_alive and n <= 3 and g.kills == kills0 + 1 and g.enemies_alive == alive0 - 1)
	_check("car: with the driver dead it stops for good", car.halted and car.halt_reason == "driver")
	g._look(Vector3(0, 0.1, 41.5), 0.0, 0.0)
	await _wait(3.4)
	crew = _legion_enemies()
	_check("car: only the %d passengers get out, the driver stays slumped at the wheel (%d)" % [ArmoredCar.PASSENGERS, crew.size()],
		car.crew_out and crew.size() == ArmoredCar.PASSENGERS and car.speed < 0.05)
	_freeze_enemies()
	# ---- 手榴彈炸輪胎 ----
	var by_wheel := car.to_global(ArmoredCar.WHEELS[0] + Vector3(-1.0, -0.3, 0))
	var nade := Grenade.new()
	nade.player = pl
	nade.set_physics_process(false)
	g.world.add_child(nade)
	nade.global_position = by_wheel
	nade._explode(by_wheel)
	nade.queue_free()
	await _wait(0.3)
	_check("car: a frag grenade next to a wheel bursts it (%d flat)" % car.flat_tires(), car.tire_hp[0] <= 0.0)
	# ---- 小地圖 ----
	_check("car: still a threat while the gunner lives", car.is_threat() and car.gunner_alive)
	car.hit("gunner_body", 9999.0, car.global_position, Vector3.FORWARD)
	_check("car: an empty wreck is no longer a threat", not car.is_threat() and not car.gunner_alive)
	_kill_all(g)
	await _wait(0.5)
	_check("car: second battle won", g.state == Game.GS.WON)
	await _wait(1.8)
	g._leave()
	Campaign.debug_cars = -1


## 讓車子停在南邊馬路的正中央（車頭朝西）。它的右側是通往大廈的泥土路，沒有樹和石頭，站在那裡打得到右邊的輪子。
func _park_south(car: ArmoredCar) -> void:
	car.hold = 0.0
	for i in 2000:
		await _wait(0.05)
		var p := car.global_position
		if absf(p.z - LevelLair.ROAD) < 1.5 and p.x > -3.0 and p.x <= car.speed * car.speed / 16.0 + 0.15:
			break
	car.hold = 999.0
	await _wait(1.6)
	print("[ctest] car parked at ", car.global_position.snappedf(0.1), ", speed ", snappedf(car.speed, 0.01))


## 去掉垂直分量的方向（車身爆胎或轉彎時會傾斜，站位要用水平方向算，不然會把玩家放到地面下）
func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


## 等車子開到一段直路上（車頭對正、離轉角夠遠）
func _wait_straight(car: ArmoredCar) -> void:
	for i in 200:
		await _wait(0.25)
		var p := car.global_position
		var yaw := fposmod(rad_to_deg(car.rotation.y), 90.0)
		if minf(absf(p.x), absf(p.z)) < 12.0 and (yaw < 3.0 or yaw > 87.0) and car.speed > 2.0:
			return
	_check("car never reached a straight stretch", false)


## 機槍手：防盾擋得住打胸口的子彈，頭露在外面，打頭才殺得掉
func _gunner_checks(g: Game, car: ArmoredCar) -> void:
	await _take(g, 1)
	var side := _flat(car.global_basis.x)
	var front := car.global_position + side * 12.0 + Vector3(0, 0.1, 0)
	g._look(front, 0.0, 0.0)
	await _wait(1.5)
	var turret := car._turret
	var hp0 := car._gunner_hp
	await _shoot_at(g, front, turret.to_global(Vector3(0, 0.3, 0)), 3, 0.3)
	_check("car: the gun shield stops rounds aimed at the gunner's chest", car.gunner_alive and is_equal_approx(car._gunner_hp, hp0))
	_cam_on(g, front + Vector3(0, 2.4, 0) - side * 6.5, turret.global_position + Vector3(0, 0.4, 0))
	await _wait(0.2)
	await _snap("c5_gunner_aiming")
	_cam_off(g)
	await _take(g, 2)
	var alive0 := g.enemies_alive
	var kills0 := g.kills
	var heads0 := g.headshot_kills
	_look_at(g, front, turret.to_global(ArmoredCar.GUNNER_HEAD))
	_press("aim", true)
	await _wait(0.7)
	await _shoot_at(g, front, turret.to_global(ArmoredCar.GUNNER_HEAD), 1, 0.4)
	_press("aim", false)
	_check("car: a sniper round to the head kills the gunner (kill +%d, headshot +%d)" % [g.kills - kills0, g.headshot_kills - heads0],
		not car.gunner_alive and g.kills == kills0 + 1 and g.headshot_kills == heads0 + 1 and g.enemies_alive == alive0 - 1)
	var quiet0 := car.mg_shots
	await _wait(2.0)
	_check("car: the machine gun falls silent", car.mg_shots == quiet0)
	_cam_on(g, car.global_position + side * 5.0 + Vector3(0, 3.4, 0) - car.global_basis.z * 3.0, turret.global_position)
	await _wait(0.2)
	await _snap("c5_gunner_down")
	_cam_off(g)


## 只測機槍手（加上 --ctest-gunner）：直接讓車癱瘓在南邊的馬路上
func _run_gunner_only() -> void:
	var g := await _load_car_range()
	var car := g.cars[0]
	await _park_south(car)
	car.hit("tire1", 9999.0, car.global_position, Vector3.RIGHT)
	car.hit("tire3", 9999.0, car.global_position, Vector3.RIGHT)
	car.hold = 0.0
	g._look(Vector3(0, 0.1, 41.5), 0.0, 0.0)
	await _wait(2.6)
	_freeze_enemies()
	await _gunner_checks(g, car)
	g._leave()
	Campaign.debug_cars = -1


# ---------------------------------------------------------------- 巢穴與軍團

func _run_lair() -> void:
	# ---- 地圖本身 ----
	for sky in ["day", "night"]:
		Campaign.debug_cars = 2
		var g := await _load_debug("lair", sky, 16)
		_freeze_enemies()
		var tag := "l_%s" % sky
		# 導航地圖要過一個物理幀才會同步
		await _wait(0.5)
		var bad := _nav_bad(g)
		_check("lair %s: %d spawn slots, 16 defenders + 2 cars (%d enemies)" % [sky, g.level.spawns.size(), g.enemies_total],
			g.level.spawns.size() >= 16 and g.enemies_total == 16 + 2 * ArmoredCar.CREW and g.cars.size() == 2)
		_check("lair %s: every spawn can walk its patrol and reach the player %s" % [sky, bad], bad == "")
		# 出生點和巡邏點都不在馬路上
		var on_road := ""
		var lo := LevelLair.ROAD - LevelLair.ROAD_W * 0.5 - 0.5
		var hi := LevelLair.ROAD + LevelLair.ROAD_W * 0.5 + 0.5
		for s in g.level.spawns:
			var pts: Array = [s["pos"]]
			pts.append_array(s["path"])
			for q in pts:
				var v: Vector3 = q
				var ring := maxf(absf(v.x), absf(v.z))
				if ring > lo and ring < hi:
					on_road += "%s " % v
		_check("lair %s: nobody is posted on the road %s" % [sky, on_road], on_road == "")
		# 路面淨空：沿著路線每 2 公尺掃一次車身大小的方塊
		var space := g.get_world_3d().direct_space_state
		var shape := BoxShape3D.new()
		shape.size = Vector3(3.0, 1.8, 3.0)
		var q2 := PhysicsShapeQueryParameters3D.new()
		q2.shape = shape
		q2.collision_mask = 1
		var ex: Array[RID] = []
		for c in g.cars:
			ex.append(c.get_rid())
		q2.exclude = ex
		var blocked := ""
		var route: Array = g.level.car_routes[0]
		for i in route.size():
			var a: Vector3 = route[i]
			var b: Vector3 = route[(i + 1) % route.size()]
			var steps := int(a.distance_to(b) / 2.0)
			for k in steps + 1:
				var p := a.lerp(b, float(k) / float(maxi(steps, 1)))
				q2.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, 1.2, p.z))
				if not space.intersect_shape(q2, 1).is_empty():
					blocked += "%s " % p.snappedf(0.1)
		_check("lair %s: the patrol route is clear of obstacles %s" % [sky, blocked], blocked == "")
		_check("lair %s: the two cars start apart, both away from the player" % sky,
			g.cars[0].global_position.distance_to(g.cars[1].global_position) > 12.0
			and g.cars[0].global_position.distance_to(g.player.global_position) > 50.0
			and g.cars[1].global_position.distance_to(g.player.global_position) > 50.0)
		for c2 in g.cars:
			c2.hold = 999.0
		await _wait(0.5)
		await _snap(tag + "_1_spawn")
		for v in [["tower", Vector3(0, 0.1, 24), 0.0, 14.0], ["lobby", Vector3(0, 0.1, 0.5), 0.0, 0.0],
				["road", Vector3(-22, 0.1, 25.5), -62.0, 2.0], ["yard", Vector3(-10, 0.1, -20), -90.0, 4.0]]:
			g._look(v[1], v[2], v[3])
			await _wait(0.35)
			await _snap("%s_2_%s" % [tag, v[0]])
		print("[ctest] lair ", sky, " fps=", Engine.get_frames_per_second())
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
		await _snap(tag + "_3_overview")
		top.queue_free()
		g._ui_root.visible = true
		g._leave()
	Campaign.debug_cars = -1
	# 只看地圖（--ctest-lairmap）就到這裡
	if OS.get_cmdline_user_args().has("--ctest-lairmap"):
		return

	# ---- 兩輛車一起巡邏 30 秒：不會撞在一起、不會卡住 ----
	Campaign.debug_cars = 2
	var g2 := await _load_debug("lair", "day", 1)
	_freeze_enemies()
	var d0 := [g2.cars[0].global_position, g2.cars[1].global_position]
	var moved := [0.0, 0.0]
	var closest := 999.0
	for i in 120:
		await _wait(0.25)
		for k in 2:
			var here: Vector3 = g2.cars[k].global_position
			var was: Vector3 = d0[k]
			moved[k] = float(moved[k]) + here.distance_to(was)
			d0[k] = here
		closest = minf(closest, g2.cars[0].global_position.distance_to(g2.cars[1].global_position))
	_check("lair: two cars patrol for 30 s without jamming (%.0f m and %.0f m, never closer than %.0f m)" % [
		moved[0], moved[1], closest], float(moved[0]) > 120.0 and float(moved[1]) > 120.0 and closest > 7.0)
	g2._leave()
	Campaign.debug_cars = -1

	# ---- 戰役流程 ----
	var map := await _to_map()
	map._start_new_run()
	await _wait(0.2)
	map.close_modal()
	Campaign.force_raid = false
	Campaign.force_legion = null
	_check("new run: the legion ignores you (hatred %d, raid chance %.0f%%, %d lairs)" % [
		Campaign.hatred, Campaign.legion_raid_chance() * 100.0, Campaign.LAIRS.size()],
		Campaign.hatred == 0 and is_zero_approx(Campaign.legion_raid_chance()) and Campaign.legion_alive()
		and Campaign.LAIRS.size() == 3 and Campaign._roll_legion() == 0)
	Campaign.force_legion = false
	var open := 0
	for l in Campaign.LAIRS:
		if Campaign.can_attack(l["id"]) and Campaign.is_lair(l["id"]):
			open += 1
	_check("all three lairs can be attacked from day one, borders or not", open == 3)
	await _snap("g1_map_with_lairs")
	map.selected = "lair_rust"
	map._refresh()
	await _wait(0.3)
	await _snap("g2_lair_info")
	# 第一個巢穴
	Campaign.force_lair_gun = true
	await _lair_battle("lair_rust", 1)
	_check("after one lair: hatred %d = attack %d + win %d, raid chance %.0f%%" % [Campaign.hatred, Campaign.HATRED_ATTACK,
		Campaign.HATRED_WIN, Campaign.legion_raid_chance() * 100.0],
		Campaign.hatred == Campaign.HATRED_ATTACK + Campaign.HATRED_WIN
		and is_equal_approx(Campaign.legion_raid_chance(), Campaign.hatred * Campaign.LEGION_RAID_PER_HATRED))
	_check("a cleared lair is not territory and does not count towards unification",
		Campaign.conquered.is_empty() and not Campaign.won and Campaign.is_conquered("lair_rust")
		and not Campaign.can_attack("lair_rust"))
	map = _map()
	map.selected = "home"
	map._refresh()
	await _wait(0.3)
	await _snap("g4_map_hatred")
	map.selected = "lair_rust"
	map._refresh()
	await _wait(0.2)
	await _snap("g5_lair_destroyed")

	# ---- 仇恨帶來的突襲：攻打邦國時裝甲車闖進來 ----
	var nation_id := _first_nation()
	map.selected = nation_id
	map._refresh()
	await _wait(0.2)
	await _snap("g6_nation_raid_warning")
	Campaign.force_legion = true
	var hatred0 := Campaign.hatred
	_check("march on %s with the legion on your tail" % nation_id, Campaign.begin_battle(nation_id))
	_check("raid: one car at hatred %d, no helicopter on top of it, hatred unchanged by attacking a nation" % hatred0,
		int(Campaign.battle["legion"]) == 1 and int(Campaign.battle["raid"]) == 0 and Campaign.hatred == hatred0
		and not bool(Campaign.battle["lair"]) and int(Campaign.battle["cars"]) == 0)
	get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)
	await _wait_scene(true)
	var g3 := _game()
	g3.player.god_mode = true
	g3.start_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_freeze_enemies()
	await _wait(0.5)
	var count := int(Campaign.nation(nation_id)["count"])
	_check("raid: scheduled, nothing on the field yet", g3.legion_count == 1 and not g3.legion_started and g3.cars.is_empty()
		and g3.enemies_total == count)
	await _raid_arrives(g3, "g7_%s" % nation_id, count)
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Enemy
		if not str(en.name).begins_with("Legion_") and en.state != Enemy.St.DEAD:
			en.take_hit(9999.0, "body", Vector3.FORWARD, g3.player.global_position)
	await _wait(0.4)
	_check("raid: garrison dead but the raiders are not -> the battle goes on (%d left)" % g3.enemies_alive,
		g3.state == Game.GS.PLAYING and g3.enemies_alive > 0)
	await _stop_cars(g3)
	_kill_all(g3)
	await _wait(0.5)
	_check("raid: the battle is won once the raiders are dead too", g3.state == Game.GS.WON)
	await _wait(2.2)
	await _snap("g8_nation_result")
	_check("raid: the nation is conquered as usual", Campaign.is_conquered(nation_id) and Campaign.conquered.size() == 1)
	g3.to_map()
	await _wait_scene(false)

	# ---- 仇恨高了來兩輛；軍團瓦解後就不來了 ----
	Campaign.hatred = Campaign.LEGION_TWO_CARS
	_check("hatred %d: two cars per raid, %.0f%% chance" % [Campaign.hatred, Campaign.legion_raid_chance() * 100.0],
		Campaign._roll_legion() == 2 and Campaign.hatred_label() != "")
	Campaign.hatred = Campaign.HATRED_MAX
	_check("the raid chance is capped at %.0f%%" % (Campaign.LEGION_RAID_MAX * 100.0),
		is_equal_approx(Campaign.legion_raid_chance(), Campaign.LEGION_RAID_MAX))
	Campaign.hatred = hatred0
	Campaign.force_lair_gun = false
	Campaign.force_legion = false
	await _lair_battle("lair_bone", 2)
	Campaign.force_lair_gun = true
	# 槍全都有了：改拿金幣
	for m in WeaponData.MODELS:
		Campaign.grant_model(m)
	await _lair_battle("lair_crown", 3)
	Campaign.force_legion = true
	_check("all three lairs gone: the legion has collapsed, hatred stays but nobody comes (chance %.0f%%)" % (
		Campaign.legion_raid_chance() * 100.0), not Campaign.legion_alive() and is_zero_approx(Campaign.legion_raid_chance())
		and Campaign._roll_legion() == 0 and Campaign.hatred > 0)
	Campaign.force_legion = false
	_map().selected = "home"
	_map()._refresh()
	await _wait(0.3)
	await _snap("g9_map_legion_gone")
	# 存檔
	var h := Campaign.hatred
	Campaign.save()
	Campaign.hatred = 0
	Campaign.lairs_cleared = []
	Campaign.load_save()
	_check("hatred and cleared lairs survive save / load", Campaign.hatred == h and Campaign.lairs_cleared.size() == 3)
	# 戰死：全部歸零
	Campaign.begin_battle(_first_nation())
	Campaign.die()
	_check("dying resets the legion too", Campaign.hatred == 0 and Campaign.lairs_cleared.is_empty() and Campaign.models.is_empty())

	# ---- 每張地圖都試一次突襲：車子找得到路開進來，開到定點放人 ----
	Campaign.force_legion = true
	for map_id in Campaign.MAP_NAMES:
		if map_id == "lair":
			continue
		var g4 := await _load_debug(map_id, "day", 6)
		_freeze_enemies()
		await _wait(0.4)
		await _raid_arrives(g4, "r_%s" % map_id, 6)
		g4._leave()
	Campaign.force_legion = false


## 觸發裝甲車突襲並看著它開進來、停車、放人
func _raid_arrives(g: Game, tag: String, garrison: int) -> void:
	var pl := g.player
	g._raid_at = g.elapsed + 0.3
	await _wait(0.8)
	if g.cars.is_empty():
		# 地圖太擠、車開不進來：改用直升機
		print("[ctest] ", tag, ": no lane for a car, the legion came by helicopter instead")
		_check("%s: no room for a car -> the legion falls back to a helicopter (%d reinforcements)" % [tag, g.raid_count],
			g.legion_started and g.raid_started and g.raid_count > 0 and g.enemies_total == garrison + g.raid_count)
		return
	var car := g.cars[0]
	var from := car.global_position
	var goal := car.route[car.route.size() - 1]
	print("[ctest] ", tag, ": car breaks in at ", from.snappedf(0.1), ", drives ", snappedf(from.distance_to(goal), 0.1),
		" m to ", goal.snappedf(0.1), ", ", snappedf(goal.distance_to(pl.global_position), 0.1), " m from the player")
	_check("%s: an armored car bursts in, its crew joins the garrison (%d -> %d)" % [tag, garrison, g.enemies_total],
		g.legion_started and g.cars.size() == g.legion_count and g.enemies_total == garrison + g.cars.size() * ArmoredCar.CREW
		and g.enemies_alive == g.enemies_total)
	_check("%s: it comes in at the edge of the map, well away from the player, and does not park in his face" % tag,
		maxf(absf(from.x), absf(from.z)) > g.level.half - 4.5 and from.distance_to(pl.global_position) > 15.0
		and goal.distance_to(pl.global_position) >= 10.0)
	_cam_on(g, from + (goal - from).normalized() * 16.0 + Vector3(3.5, 3.0, 0), from + Vector3(0, 1.4, 0))
	await _wait(0.6)
	await _snap(tag + "_1_breach")
	var t := 0.0
	var snapped := false
	while t < 16.0 and not car.crew_out:
		await _wait(0.25)
		t += 0.25
		if not snapped and car.global_position.distance_to(from) > 5.0:
			snapped = true
			await _snap(tag + "_2_charging")
	_cam_off(g)
	var crew := _legion_enemies()
	var bad := ""
	var nav := g.level.nav_region.get_navigation_map()
	for e in crew:
		if e.state == Enemy.St.PATROL:
			bad += "%s still idle " % e.name
		if NavigationServer3D.map_get_closest_point(nav, e.global_position).distance_to(e.global_position) > 1.2:
			bad += "%s off the navmesh " % e.name
	_check("%s: it drives %.0f m to its stop and parks (%.1f s, %.1f m from the goal, reason '%s')" % [
		tag, from.distance_to(goal), t, car.global_position.distance_to(goal), car.halt_reason],
		car.halted and car.halt_reason == "arrived" and car.global_position.distance_to(goal) < 2.0)
	_check("%s: %d men jump out and go for the player %s" % [tag, crew.size(), bad],
		car.crew_out and crew.size() == ArmoredCar.PASSENGERS + 1 and bad == "")
	_freeze_enemies()
	_cam_on(g, car.global_position + Vector3(7, 5, 7), car.global_position + Vector3(0, 1, 0))
	await _wait(0.2)
	await _snap(tag + "_3_unloaded")
	_cam_off(g)


## 從世界地圖出征一個巢穴，打完看結算
func _lair_battle(id: String, index: int) -> void:
	var n := Campaign.nation(id)
	var gold0 := Campaign.gold
	var hatred0 := Campaign.hatred
	var missing0 := Campaign.models_missing().size()
	var land0 := Campaign.conquered.size()
	_check("%s: march out" % id, Campaign.begin_battle(id))
	_check("%s: attacking alone raises hatred %d -> %d; no raid on a lair" % [id, hatred0, Campaign.hatred],
		Campaign.hatred == mini(hatred0 + Campaign.HATRED_ATTACK, Campaign.HATRED_MAX) and bool(Campaign.battle["lair"])
		and int(Campaign.battle["raid"]) == 0 and int(Campaign.battle["legion"]) == 0
		and int(Campaign.battle["cars"]) == int(n["cars"]) and str(Campaign.battle["map"]) == "lair")
	get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)
	await _wait_scene(true)
	var g := _game()
	var tag := "g3_%d_%s" % [index, id]
	var want := int(n["count"]) + int(n["cars"]) * ArmoredCar.CREW
	_check("%s: %d defenders + %d cars = %d enemies (%d)" % [id, int(n["count"]), int(n["cars"]), want, g.enemies_total],
		g.enemies_total == want and g.cars.size() == int(n["cars"]) and g.level.map_id == "lair")
	await _wait(0.3)
	await _snap(tag + "_0_brief")
	g.player.god_mode = true
	g.start_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_freeze_enemies()
	await _wait(0.6)
	# 守軍殺光了，車上的人還在：不算贏
	for e in get_tree().get_nodes_in_group("enemies"):
		(e as Enemy).take_hit(9999.0, "body", Vector3.FORWARD, g.player.global_position)
	await _wait(0.4)
	_check("%s: garrison dead, the cars still roll -> not over (%d left)" % [id, g.enemies_alive],
		g.state == Game.GS.PLAYING and g.enemies_alive == int(n["cars"]) * ArmoredCar.CREW)
	await _stop_cars(g)
	await _wait(0.3)
	_kill_all(g)
	await _wait(0.4)
	_check("%s: everyone dead -> lair destroyed" % id, g.state == Game.GS.WON)
	await _wait(2.2)
	await _snap(tag + "_1_result")
	var expect := int(n["reward"]) + g.kills * Campaign.KILL_GOLD + g.headshot_kills * Campaign.HEADSHOT_GOLD
	var missing1 := Campaign.models_missing().size()
	var got_gun := missing1 < missing0
	var bonus := Campaign.gold - gold0 - expect
	print("[ctest] ", id, ": gold ", gold0, " -> ", Campaign.gold, " (reward+kills ", expect, ", extra ", bonus, "), kills ", g.kills,
		", new gun ", got_gun, ", models ", Campaign.models, ", hatred ", Campaign.hatred)
	_check("%s: pays well (reward %d)" % [id, int(n["reward"])], int(n["reward"]) >= 500)
	if Campaign.force_lair_gun != null and bool(Campaign.force_lair_gun) and missing0 > 0:
		_check("%s: a new gun model from the armory, already in your hands" % id, got_gun and bonus == 0)
	elif Campaign.force_lair_gun != null and bool(Campaign.force_lair_gun):
		_check("%s: nothing new left to find -> %d gold instead" % [id, Campaign.LAIR_GUN_GOLD],
			not got_gun and bonus == Campaign.LAIR_GUN_GOLD)
	else:
		_check("%s: unlucky, no gun and no consolation gold" % id, not got_gun and bonus == 0)
	_check("%s: marked destroyed, hatred +%d more, land unchanged" % [id, Campaign.HATRED_WIN],
		Campaign.lairs_cleared.has(id) and Campaign.conquered.size() == land0 and not Campaign.in_battle()
		and Campaign.hatred == mini(hatred0 + Campaign.HATRED_ATTACK + Campaign.HATRED_WIN, Campaign.HATRED_MAX))
	g.to_map()
	await _wait_scene(false)
	await _wait(0.3)


## 只拍世界地圖上巢穴的情報面板（--ctest-mapshot）：用現有的存檔，不出征、不寫存檔
func _run_mapshot() -> void:
	var map := await _to_map()
	if not Campaign.active:
		print("[ctest] mapshot: no campaign in progress, nothing to show")
		return
	for id in ["lair_rust", "lair_crown", "home"]:
		map.selected = id
		map._refresh()
		await _wait(0.3)
		await _snap("s_%s" % id)
	_check("mapshot: lairs are listed and selectable", Campaign.is_lair("lair_crown") and Campaign.can_attack("lair_rust") == (
		not Campaign.is_conquered("lair_rust")))
