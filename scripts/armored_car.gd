class_name ArmoredCar
extends AnimatableBody3D
## 荒野軍團的裝甲車：沿著路線在場中行駛，車頂的機槍手看到玩家就掃射。
## 車身打不穿。要讓它停下來只有兩個辦法：
##   1. 打爆輪胎（爆 TIRES_TO_STOP 個就動不了；爆一個會變慢）
##   2. 從擋風窗或側窗擊斃駕駛
## 車子一停，車裡的乘員（駕駛還活著的話也算）就會下車作戰；機槍手會守在機槍上直到被擊斃。
## 車子不會刻意撞人：前面有人擋路會煞車。
##
## 駕駛、機槍手與乘員都算在這場戰鬥的敵人數量裡（全部殲滅才算贏）。
## 想調整：速度 SPEED、輪胎與乘員的血量 *_HP、機槍的威力與準度 MG_*、乘員人數 PASSENGERS。
## 碰撞：車身在第 1 層（world），子彈、視線與玩家都會被擋住；輪胎、駕駛、機槍手是第 4 層的受擊判定區。

## 車內的乘員人數（不含駕駛與機槍手）
const PASSENGERS := 3
## 一輛車總共幾個人
const CREW := PASSENGERS + 2
const SPEED := 6.5
const ACCEL := 4.0
const TURN_RATE := 1.25
## 輪胎：每個的耐久（步槍大約兩槍）、爆幾個就動不了、爆一個時速度剩下的比例
const TIRE_HP := 55.0
const TIRES_TO_STOP := 2
const FLAT_SPEED := 0.55
const DRIVER_HP := 60.0
const GUNNER_HP := 90.0
## 機槍手被打中頭的傷害倍率
const GUNNER_HEAD_MULT := 3.5
## 車頂機槍：每發傷害、瞄準誤差（度）、射速、一次點放的發數、兩次點放的間隔、看得到玩家的距離、反應時間
const MG_DMG := 4.0
const MG_SIGMA := 3.3
const MG_INTERVAL := 0.09
const MG_BURST_MIN := 6
const MG_BURST_MAX := 10
const MG_PAUSE_MIN := 1.2
const MG_PAUSE_MAX := 2.0
const MG_SIGHT := 58.0
const MG_REACT := 0.9
## 夜裡看不到沒被照亮的玩家時，視距剩下的比例
const MG_NIGHT := 0.45
## 手榴彈要在輪胎旁邊這麼近才炸得爆它（丟到車底下四個都會爆，丟在一角只爆那一兩個）
const BLAST_TIRE := 3.0
## 開到終點多近算到站
const STOP_REACH := 1.0
## 前方這麼近有人（或別的車）就煞車
const BRAKE_AHEAD := 6.5
## 輪子的位置（車頭朝 -Z）：左前、右前、左後、右後
const WHEELS: Array[Vector3] = [
	Vector3(-1.12, 0.5, -1.55), Vector3(1.12, 0.5, -1.55), Vector3(-1.12, 0.5, 1.6), Vector3(1.12, 0.5, 1.6),
]
const WHEEL_NAMES: Array[String] = ["左前輪", "右前輪", "左後輪", "右後輪"]
## 砲塔（機槍座）在車頂的位置
const TURRET_POS := Vector3(0, 2.2, 0.55)
## 機槍手的頭相對於砲塔的位置（露在防盾上面）
const GUNNER_HEAD := Vector3(0, 0.8, 0)

static var _mats: Dictionary = {}

var game: Game
var player: Player
## 行駛路線（地面上的點）。loop = 繞圈；不繞圈的話開到最後一個點就停車、放人下來。
var route: Array[Vector3] = []
var loop := true
## 從路線的第幾個點開始
var start_index := 0
## 開始行駛前先等幾秒（突襲時讓玩家先聽到引擎聲）
var hold := 0.0
var hp_mult := 1.0
var dmg_mult := 1.0
var sigma_mult := 1.0
var night := false

## 再也不會動了（輪胎爆了、駕駛死了，或已經開到定點）
var halted := false
var halt_reason := ""
var driver_alive := true
var gunner_alive := true
var crew_out := false
var speed := 0.0
var tire_hp: Array[float] = [TIRE_HP, TIRE_HP, TIRE_HP, TIRE_HP]
## 機槍手這一刻看不看得到玩家、已經開了幾槍（測試用）
var gunner_sees := false
var mg_shots := 0

var _wp := 0
var _yaw := 0.0
var _driver_hp := DRIVER_HP
var _gunner_hp := GUNNER_HP
var _wheel_nodes: Array[Node3D] = []
var _turret: Node3D
var _gunner: Node3D
var _mg_muzzle: Node3D
var _audio: AudioStreamPlayer3D
var _think := 0.0
var _aware := 0.0
var _burst := 0
var _shot_t := 0.0
var _blocked := false
var _blocked_t := 0.0
var _blocked_soft := false
var _block_check := 0.0
var _out_t := 0.0
var _lean := 0.0
var _driver_mesh: Node3D
var _radar_t := 0.0


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	sync_to_physics = false
	set_meta("surf", "metal")
	add_to_group("vehicles")
	_build()
	_build_hitboxes()
	if not route.is_empty():
		_wp = clampi(start_index, 0, route.size() - 1)
		global_position = route[_wp]
		var nxt := route[(_wp + 1) % route.size()]
		var to := nxt - global_position
		if Vector2(to.x, to.z).length() > 0.1:
			_yaw = atan2(-to.x, -to.z)
		_wp = (_wp + 1) % route.size()
	rotation.y = _yaw
	_driver_hp = DRIVER_HP * hp_mult
	_gunner_hp = GUNNER_HP * hp_mult
	_audio = AudioStreamPlayer3D.new()
	_audio.stream = Sfx.stream("engine")
	_audio.unit_size = 12.0
	_audio.max_distance = 120.0
	_audio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_audio.volume_db = -2.0
	_audio.position = Vector3(0, 1.2, -1.6)
	add_child(_audio)
	_audio.play()


# ---------------------------------------------------------------- 外觀

static func _mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.roughness = 0.85
	match key:
		"hull":
			m.albedo_color = Color(0.3, 0.27, 0.22)
			m.metallic = 0.25
		"plate":
			m.albedo_color = Color(0.22, 0.2, 0.17)
			m.metallic = 0.3
		"rust":
			m.albedo_color = Color(0.4, 0.2, 0.12)
		"dark":
			m.albedo_color = Color(0.07, 0.07, 0.07)
			m.metallic = 0.4
			m.roughness = 0.6
		"rubber":
			m.albedo_color = Color(0.06, 0.06, 0.06)
			m.roughness = 0.95
		"hub":
			m.albedo_color = Color(0.33, 0.31, 0.28)
			m.metallic = 0.5
		"glass":
			m.albedo_color = Color(0.1, 0.16, 0.2)
			m.metallic = 0.6
			m.roughness = 0.15
		"mark":
			m.albedo_color = Color(0.62, 0.2, 0.75)
		"skin":
			m.albedo_color = Color(0.66, 0.5, 0.38)
		"cloth":
			m.albedo_color = Color(0.2, 0.18, 0.22)
		"lamp":
			m.albedo_color = Color(1.0, 0.95, 0.75)
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"lamp_off":
			m.albedo_color = Color(0.5, 0.48, 0.4)
		"tail":
			m.albedo_color = Color(0.9, 0.12, 0.08)
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats[key] = m
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, key: String, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(key)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, radius: float, length: float, pos: Vector3, key: String, rot_deg: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = length
	cm.radial_segments = 14
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _mat(key)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _solid(size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	add_child(cs)


## 車頭朝 -Z。下車體 y 0.55~1.45、車艙 y 1.45~2.2（z -1.2~2.3），擋風窗在車艙前面。
func _build() -> void:
	# 下車體（含引擎蓋）與車艙：這兩塊有碰撞
	_box(self, Vector3(2.2, 0.9, 5.0), Vector3(0, 1.0, 0), "hull")
	_solid(Vector3(2.2, 0.9, 5.0), Vector3(0, 1.0, 0))
	_box(self, Vector3(1.96, 0.75, 3.5), Vector3(0, 1.825, 0.55), "hull")
	_solid(Vector3(1.96, 0.75, 3.5), Vector3(0, 1.825, 0.55))
	# 車頭的斜裝甲、保險桿、水箱護柵
	_box(self, Vector3(2.1, 0.5, 0.5), Vector3(0, 1.28, -2.45), "plate", Vector3(28, 0, 0))
	_box(self, Vector3(2.3, 0.22, 0.22), Vector3(0, 0.66, -2.6), "dark")
	for i in 5:
		_box(self, Vector3(1.3, 0.05, 0.05), Vector3(0, 0.82 + i * 0.1, -2.52), "dark")
	# 側面的加掛鋼板、鉚釘條、軍團的紫色記號
	for sx in [-1.0, 1.0]:
		var s: float = sx
		_box(self, Vector3(0.06, 0.62, 3.6), Vector3(1.12 * s, 1.14, 0.2), "plate")
		_box(self, Vector3(0.05, 0.3, 0.9), Vector3(1.16 * s, 1.2, 0.5), "mark")
		_box(self, Vector3(0.05, 0.1, 3.4), Vector3(1.0 * s, 1.5, 0.55), "rust")
		# 輪拱
		_box(self, Vector3(0.3, 0.12, 1.3), Vector3(1.14 * s, 1.08, -1.55), "dark")
		_box(self, Vector3(0.3, 0.12, 1.3), Vector3(1.14 * s, 1.08, 1.6), "dark")
		# 側窗（窄窄一條）
		_box(self, Vector3(0.04, 0.24, 0.55), Vector3(0.99 * s, 1.9, -0.7), "glass")
	# 擋風窗：一條窄縫，外面有鋼板框
	_box(self, Vector3(1.5, 0.26, 0.04), Vector3(0, 1.9, -1.215), "glass")
	_box(self, Vector3(1.7, 0.1, 0.08), Vector3(0, 2.08, -1.22), "plate")
	_box(self, Vector3(1.7, 0.1, 0.08), Vector3(0, 1.72, -1.22), "plate")
	_box(self, Vector3(0.08, 0.3, 0.08), Vector3(0, 1.9, -1.22), "plate")
	# 車尾：後門、備胎、尾燈
	_box(self, Vector3(1.1, 0.95, 0.06), Vector3(0, 1.5, 2.52), "plate")
	_cyl(self, 0.42, 0.26, Vector3(0, 1.55, 2.66), "rubber", Vector3(90, 0, 0))
	for sx2 in [-0.85, 0.85]:
		var s2: float = sx2
		_box(self, Vector3(0.18, 0.1, 0.04), Vector3(s2, 1.2, 2.52), "tail")
		_box(self, Vector3(0.22, 0.16, 0.05), Vector3(s2, 1.18, -2.52), "lamp" if night else "lamp_off")
	# 駕駛（從擋風窗看得到頭和肩膀）
	_driver_mesh = Node3D.new()
	_driver_mesh.position = Vector3(-0.42, 0, -0.95)
	add_child(_driver_mesh)
	_box(_driver_mesh, Vector3(0.24, 0.26, 0.24), Vector3(0, 1.9, 0), "skin")
	_box(_driver_mesh, Vector3(0.27, 0.1, 0.27), Vector3(0, 2.05, 0), "cloth")
	_box(_driver_mesh, Vector3(0.46, 0.3, 0.26), Vector3(0, 1.62, 0.04), "cloth")
	# 輪子
	for i2 in WHEELS.size():
		var w := Node3D.new()
		w.position = WHEELS[i2]
		add_child(w)
		_cyl(w, 0.5, 0.36, Vector3.ZERO, "rubber", Vector3(0, 0, 90))
		_cyl(w, 0.24, 0.38, Vector3.ZERO, "hub", Vector3(0, 0, 90))
		_box(w, Vector3(0.39, 0.12, 0.7), Vector3.ZERO, "hub")
		_wheel_nodes.append(w)
	# 車頂的機槍座：圓環、防盾、機槍與機槍手，整個跟著機槍手轉
	_cyl(self, 0.62, 0.12, TURRET_POS + Vector3(0, 0.02, 0), "plate", Vector3.ZERO)
	_turret = Node3D.new()
	_turret.position = TURRET_POS
	add_child(_turret)
	_box(_turret, Vector3(0.36, 0.44, 0.05), Vector3(-0.31, 0.34, -0.42), "plate")
	_box(_turret, Vector3(0.36, 0.44, 0.05), Vector3(0.31, 0.34, -0.42), "plate")
	_box(_turret, Vector3(0.98, 0.14, 0.05), Vector3(0, 0.14, -0.42), "plate")
	_box(_turret, Vector3(0.12, 0.14, 0.5), Vector3(0, 0.52, -0.55), "dark")
	_cyl(_turret, 0.028, 0.95, Vector3(0, 0.54, -1.2), "dark", Vector3(90, 0, 0))
	_box(_turret, Vector3(0.2, 0.18, 0.26), Vector3(0.16, 0.44, -0.5), "plate")
	_mg_muzzle = Node3D.new()
	_mg_muzzle.position = Vector3(0, 0.54, -1.7)
	_turret.add_child(_mg_muzzle)
	_gunner = Node3D.new()
	_turret.add_child(_gunner)
	_box(_gunner, Vector3(0.44, 0.52, 0.28), Vector3(0, 0.34, 0.0), "cloth")
	_box(_gunner, Vector3(0.24, 0.26, 0.24), Vector3(0, 0.78, 0.0), "skin")
	_box(_gunner, Vector3(0.29, 0.12, 0.29), Vector3(0, 0.94, 0.0), "plate")
	_box(_gunner, Vector3(0.12, 0.12, 0.44), Vector3(-0.2, 0.42, -0.24), "cloth")
	_box(_gunner, Vector3(0.12, 0.12, 0.44), Vector3(0.2, 0.42, -0.24), "cloth")
	if night:
		# 夜裡開著大燈
		var beam := SpotLight3D.new()
		beam.light_color = Color(1.0, 0.94, 0.78)
		beam.light_energy = 3.0
		beam.spot_range = 30.0
		beam.spot_angle = 30.0
		beam.shadow_enabled = false
		beam.position = Vector3(0, 1.2, -2.6)
		beam.rotation_degrees = Vector3(-4, 0, 0)
		add_child(beam)


func _area(shape: Shape3D, pos: Vector3, part: String, parent: Node3D) -> Area3D:
	var a := Area3D.new()
	a.collision_layer = 8
	a.collision_mask = 0
	a.monitoring = false
	a.monitorable = true
	a.set_meta("vehicle", self)
	a.set_meta("part", part)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	a.add_child(cs)
	a.position = pos
	parent.add_child(a)
	return a


func _build_hitboxes() -> void:
	# 輪胎：判定區比車身寬一點，從側面、斜前方都打得到
	for i in WHEELS.size():
		var sh := BoxShape3D.new()
		sh.size = Vector3(0.44, 0.98, 1.0)
		var side := signf(WHEELS[i].x)
		_area(sh, Vector3(WHEELS[i].x + side * 0.1, 0.5, WHEELS[i].z), "tire%d" % i, self)
	# 駕駛：擋風窗的左半邊（駕駛座）與兩側的側窗，判定區稍微凸出車艙的碰撞面
	var front := BoxShape3D.new()
	front.size = Vector3(0.7, 0.26, 0.1)
	_area(front, Vector3(-0.4, 1.9, -1.24), "driver", self)
	for sx in [-1.0, 1.0]:
		var win := BoxShape3D.new()
		win.size = Vector3(0.1, 0.24, 0.55)
		_area(win, Vector3(1.0 * float(sx), 1.9, -0.7), "driver", self)
	# 機槍手：頭露在防盾上面；身體正面被防盾擋住，要從側面或後面打
	var head := SphereShape3D.new()
	head.radius = 0.18
	_area(head, GUNNER_HEAD, "gunner_head", _turret)
	var body := BoxShape3D.new()
	body.size = Vector3(0.46, 0.54, 0.3)
	_area(body, Vector3(0, 0.34, 0), "gunner_body", _turret)
	var shield := BoxShape3D.new()
	shield.size = Vector3(1.0, 0.5, 0.06)
	_area(shield, Vector3(0, 0.32, -0.42), "shield", _turret)


# ---------------------------------------------------------------- 對外介面

## 車上還有沒有活著的威脅（小地圖顯示用）
func is_threat() -> bool:
	return gunner_alive or (not crew_out)


func radar_visible() -> bool:
	return is_threat() and (not halted or _radar_t > 0.0 or gunner_alive)


func flat_tires() -> int:
	var n := 0
	for h in tire_hp:
		if h <= 0.0:
			n += 1
	return n


## 被子彈打中某個部位。回傳位元旗標：1 = 有效命中、2 = 爆頭、4 = 擊殺了車上的人。
func hit(part: String, dmg: float, pos: Vector3, dir: Vector3) -> int:
	_aware = MG_REACT
	_radar_t = 4.0
	if part.begins_with("tire"):
		return _hit_tire(int(part.substr(4)), dmg, pos, dir)
	if part == "driver":
		if not driver_alive or crew_out:
			Fx.impact(pos, -dir, "metal")
			return 0
		_driver_hp -= dmg
		Fx.blood(pos, -dir)
		if _driver_hp > 0.0:
			return 1
		driver_alive = false
		_driver_mesh.rotation_degrees = Vector3(38, 0, 22)
		_driver_mesh.position.y -= 0.12
		_halt("driver")
		_kill("裝甲車駕駛", true)
		return 1 | 2 | 4
	if part == "gunner_head" or part == "gunner_body":
		if not gunner_alive:
			return 0
		var head := part == "gunner_head"
		_gunner_hp -= dmg * (GUNNER_HEAD_MULT if head else 1.0)
		Fx.blood(pos, -dir)
		if _gunner_hp > 0.0:
			return 1 | (2 if head else 0)
		_kill_gunner(head)
		return 1 | (2 if head else 0) | 4
	# 防盾或其他鋼板：打不穿
	Fx.impact(pos, -dir, "metal")
	return 0


## 手榴彈爆炸：炸得到輪胎和露在外面的機槍手，車身和駕駛沒事
func blast(pos: Vector3, radius: float, dmg: float) -> void:
	if global_position.distance_to(pos) > radius + 4.0:
		return
	_aware = MG_REACT
	for i in WHEELS.size():
		if tire_hp[i] <= 0.0:
			continue
		var wp := to_global(WHEELS[i])
		var d := wp.distance_to(pos)
		if d < BLAST_TIRE:
			_hit_tire(i, dmg * (1.0 - d / BLAST_TIRE), wp, (wp - pos).normalized())
	if gunner_alive:
		var gp := _turret.global_position + Vector3(0, 0.5, 0)
		var gd := gp.distance_to(pos)
		if gd < radius * 0.8:
			_gunner_hp -= dmg * (1.0 - gd / (radius * 0.8))
			if _gunner_hp <= 0.0:
				_kill_gunner(false)


func _hit_tire(i: int, dmg: float, pos: Vector3, dir: Vector3) -> int:
	if i < 0 or i >= tire_hp.size() or tire_hp[i] <= 0.0:
		Fx.impact(pos, -dir, "metal")
		return 0
	tire_hp[i] -= dmg
	Fx.impact(pos, -dir, "wood")
	if tire_hp[i] > 0.0:
		return 1
	tire_hp[i] = 0.0
	# 爆胎：輪子扁掉、車身往那一角歪
	var w := _wheel_nodes[i]
	w.scale = Vector3(1.0, 0.62, 1.0)
	w.position.y = 0.31
	Sfx.play_at("hiss", to_global(WHEELS[i]), 2.0, 1.6)
	Sfx.play_at("flashbang", to_global(WHEELS[i]), -8.0, 0.7)
	var flats := flat_tires()
	if game != null and is_instance_valid(game):
		if flats >= TIRES_TO_STOP and not halted:
			game.hud.add_feed("裝甲車癱瘓：輪胎全毀", Hud.C_ACCENT)
		else:
			game.hud.add_feed("打爆 %s" % WHEEL_NAMES[i], Hud.C_ACCENT)
	if flats >= TIRES_TO_STOP:
		_halt("tires")
	return 1


func _kill_gunner(headshot: bool) -> void:
	if not gunner_alive:
		return
	gunner_alive = false
	gunner_sees = false
	# 趴倒在機槍上
	_gunner.rotation_degrees = Vector3(-62, 0, 14)
	_gunner.position = Vector3(0, -0.05, -0.12)
	_kill("裝甲車機槍手", headshot)


func _kill(label: String, headshot: bool) -> void:
	if game != null and is_instance_valid(game):
		game.vehicle_kill(label, headshot)


## 車子再也動不了。reason："tires" 輪胎全毀、"driver" 駕駛死了、"arrived" 開到定點、"stuck" 路被堵死
func _halt(reason: String) -> void:
	if halted:
		return
	halted = true
	halt_reason = reason
	_out_t = 1.4 if reason == "driver" else 0.9
	if game != null and is_instance_valid(game):
		match reason:
			"driver":
				game.hud.notify("駕駛陣亡，裝甲車停下來了——車裡的人要下車了", 3.0)
			"tires":
				game.hud.notify("輪胎全毀，裝甲車動不了了——車裡的人要下車了", 3.0)
			_:
				game.hud.notify("裝甲車停車了，車裡的人正在下車", 2.6)


# ---------------------------------------------------------------- 主迴圈

func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player
	_radar_t = maxf(_radar_t - delta, 0.0)
	_drive(delta)
	if player != null:
		_gun(delta)
	if halted and not crew_out and speed < 0.2:
		_out_t -= delta
		if _out_t <= 0.0:
			_dismount()


func _drive(delta: float) -> void:
	var want := 0.0
	if hold > 0.0:
		hold -= delta
	elif not halted and route.size() >= 2:
		var target := route[_wp]
		var to := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
		# 終點（不繞圈的路線的最後一個點）要開到跟前才算到；中途的點差不多到了就轉向下一個
		var last := _wp == route.size() - 1 and not loop
		if to.length() < (STOP_REACH if last else 2.6):
			if last:
				_halt("arrived")
			else:
				_wp = (_wp + 1) % route.size()
			target = route[_wp]
			to = Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
		if not halted:
			var want_yaw := atan2(-to.x, -to.z)
			var diff := angle_difference(_yaw, want_yaw)
			# 轉彎時放慢；速度越快方向盤才轉得動
			want = SPEED * (FLAT_SPEED if flat_tires() > 0 else 1.0) * lerpf(1.0, 0.5, clampf(absf(diff) / 0.9, 0.0, 1.0))
			# 快到終點就提早減速，免得衝過頭
			if _wp == route.size() - 1 and not loop:
				want = minf(want, maxf(1.2, sqrt(2.0 * 3.0 * maxf(to.length() - STOP_REACH, 0.0))))
			_block_check -= delta
			if _block_check <= 0.0:
				_block_check = 0.15
				_blocked = _path_blocked()
			if _blocked:
				# 擋路的是自己人：等一下就慢慢往前擠；是玩家或別的車就一直等
				want = 1.4 if (_blocked_soft and _blocked_t > 2.5) else 0.0
				_blocked_t += delta
				# 路被癱瘓的車堵死了：就地停車放人
				if _blocked_t > 4.0 and _stuck_behind_wreck():
					_halt("stuck")
			else:
				_blocked_t = 0.0
			var turn := TURN_RATE * clampf(speed / 2.5, 0.0, 1.0) * delta
			_yaw += clampf(diff, -turn, turn)
			_lean = lerpf(_lean, clampf(diff, -0.6, 0.6) * speed * 0.012, 1.0 - exp(-4.0 * delta))
	# 駕駛死了：車子慢慢滑行到停；其他情況（爆胎、到站、煞車）停得比較快
	var decel := 3.2 if halted and halt_reason == "driver" else 8.0
	speed = move_toward(speed, want, (ACCEL if want > speed else decel) * delta)
	if speed > 0.01:
		var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
		global_position += fwd * speed * delta
	if halted:
		_lean = lerpf(_lean, 0.0, 1.0 - exp(-4.0 * delta))
	# 爆胎的那一角往下沉
	var sag_x := 0.0
	var sag_z := 0.0
	for i in WHEELS.size():
		if tire_hp[i] <= 0.0:
			sag_z += -signf(WHEELS[i].x) * 0.035
			sag_x += signf(WHEELS[i].z) * -0.02
	rotation = Vector3(sag_x, _yaw, sag_z + _lean)
	for w in _wheel_nodes:
		w.rotation.x -= speed * delta / 0.5
	if _audio != null:
		var running := driver_alive and not crew_out
		_audio.pitch_scale = lerpf(0.75, 1.35, clampf(speed / SPEED, 0.0, 1.0))
		_audio.volume_db = move_toward(_audio.volume_db, -2.0 if running else -60.0, delta * 30.0)
		if not running and _audio.volume_db <= -55.0 and _audio.playing:
			_audio.stop()


## 車頭前面有沒有人或別的車擋著
func _path_blocked() -> bool:
	var inv := global_transform.affine_inverse()
	_blocked_soft = false
	if player != null and player.alive and _ahead(inv * player.global_position, 1.7, BRAKE_AHEAD):
		return true
	for n2 in get_tree().get_nodes_in_group("vehicles"):
		var c := n2 as ArmoredCar
		if c != null and c != self and _ahead(inv * c.global_position, 2.8, 10.0):
			return true
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and e.state != Enemy.St.DEAD and _ahead(inv * e.global_position, 1.5, 4.5):
			_blocked_soft = true
			return true
	return false


func _ahead(local: Vector3, half_width: float, reach: float) -> bool:
	return absf(local.x) < half_width and local.z < -2.3 and local.z > -2.6 - reach and absf(local.y) < 2.5


func _stuck_behind_wreck() -> bool:
	var inv := global_transform.affine_inverse()
	for n in get_tree().get_nodes_in_group("vehicles"):
		var c := n as ArmoredCar
		if c != null and c != self and c.halted and _ahead(inv * c.global_position, 2.8, 10.0):
			return true
	return false


# ---------------------------------------------------------------- 機槍

func _gun(delta: float) -> void:
	_shot_t = maxf(_shot_t - delta, 0.0)
	if not gunner_alive or not player.alive:
		gunner_sees = false
		return
	var eye := _turret.global_position + GUNNER_HEAD
	var target := player.global_position + Vector3(0, 0.8 if player.crouching else 1.25, 0)
	_think -= delta
	if _think <= 0.0:
		_think = 0.15
		gunner_sees = _can_see(eye, target)
	if gunner_sees:
		_aware = minf(_aware + delta, MG_REACT + 0.5)
	else:
		_aware = maxf(_aware - delta * 0.35, 0.0)
		_burst = 0
	if _aware <= 0.05:
		# 沒事的時候機槍朝著車頭
		_turret.rotation.y = lerp_angle(_turret.rotation.y, 0.0, 1.0 - exp(-2.0 * delta))
		return
	# 機槍轉向玩家（砲塔的角度是相對於車身的）
	var to := target - eye
	var want := atan2(-to.x, -to.z) - _yaw
	var diff := angle_difference(_turret.rotation.y, want)
	_turret.rotation.y += clampf(diff, -2.4 * delta, 2.4 * delta)
	if not gunner_sees or _aware < MG_REACT or absf(diff) > 0.14:
		return
	if _shot_t > 0.0:
		return
	if _burst <= 0:
		_burst = randi_range(MG_BURST_MIN, MG_BURST_MAX)
	_fire(eye, target)
	_burst -= 1
	_shot_t = MG_INTERVAL if _burst > 0 else randf_range(MG_PAUSE_MIN, MG_PAUSE_MAX)


func _can_see(eye: Vector3, target: Vector3) -> bool:
	var sight := MG_SIGHT
	if night and not player.lit():
		sight *= MG_NIGHT
	if eye.distance_to(target) > sight:
		return false
	var q := PhysicsRayQueryParameters3D.create(eye, target, 1)
	q.exclude = [get_rid()]
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return false
	return not Grenade.smoke_blocks(eye, target)


func _fire(eye: Vector3, target: Vector3) -> void:
	mg_shots += 1
	_radar_t = 3.0
	var base := (target - eye).normalized()
	var sigma := MG_SIGMA * sigma_mult * (1.0 + 0.9 * clampf(player.speed_ratio(), 0.0, 1.0))
	if speed > 1.0:
		sigma *= 1.35
	var right := base.cross(Vector3.UP).normalized()
	var up := right.cross(base).normalized()
	var dir := (base + right * tan(deg_to_rad(randfn(0.0, sigma))) + up * tan(deg_to_rad(randfn(0.0, sigma)))).normalized()
	var q := PhysicsRayQueryParameters3D.create(eye, eye + dir * 150.0, 1 | 2)
	q.exclude = [get_rid()]
	var res := get_world_3d().direct_space_state.intersect_ray(q)
	var end := eye + dir * 100.0
	if not res.is_empty():
		end = res["position"]
		var collider: Object = res["collider"]
		if collider == player:
			player.take_damage(MG_DMG * dmg_mult, global_position)
		else:
			var surf := "sand"
			if collider.has_meta("surf"):
				surf = collider.get_meta("surf")
			var normal: Vector3 = res["normal"]
			Fx.impact(end, normal, surf)
	var muzzle := _mg_muzzle.global_position
	Fx.tracer(muzzle, end, 0.016, Color(1.0, 0.7, 0.35))
	Fx.flash(muzzle, 0.6)
	Sfx.play_at("rifle", muzzle, 1.0, randf_range(0.74, 0.8))


# ---------------------------------------------------------------- 下車

## 車停了：乘員（和還活著的駕駛）從車子兩側與後面下車，朝玩家的方向搜索
func _dismount() -> void:
	crew_out = true
	if game == null or not is_instance_valid(game):
		return
	var kinds: Array[String] = []
	for i in PASSENGERS:
		kinds.append("shotgun" if i % 3 == 1 else "rifle")
	if driver_alive:
		kinds.append("rifle")
		_driver_mesh.visible = false
	var nav := game.level.nav_region.get_navigation_map()
	var spots: Array[Vector3] = []
	for off in [Vector3(-2.0, 0, 1.6), Vector3(2.0, 0, 1.6), Vector3(0, 0, 3.7), Vector3(-2.0, 0, -0.2), Vector3(2.0, 0, -0.2),
			Vector3(-1.2, 0, 3.9), Vector3(1.2, 0, 3.9), Vector3(-2.1, 0, -1.8), Vector3(2.1, 0, -1.8)]:
		var o: Vector3 = off
		var p := to_global(Vector3(o.x, 0.1, o.z))
		var on_nav := NavigationServer3D.map_get_closest_point(nav, p)
		# 太遠代表那個位置卡在牆或東西裡；也不能落在車身底下
		if on_nav.distance_to(p) > 1.3:
			continue
		var local := to_local(on_nav)
		if absf(local.x) < 1.45 and absf(local.z) < 2.9:
			continue
		spots.append(on_nav)
	if spots.is_empty():
		spots.append(to_global(Vector3(0, 0.1, 4.2)))
	for i2 in kinds.size():
		game.spawn_dismount(kinds[i2], spots[i2 % spots.size()], self)
	Sfx.play_at("mag_in", global_position + Vector3(0, 1.2, 0), 2.0, 0.6)
