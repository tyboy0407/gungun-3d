class_name Enemy
extends CharacterBody3D
## 敵人 AI：巡邏 → 察覺（看到／聽到腳步聲或槍聲／被打）→ 交戰 → 死亡。
## 交戰時不會直接衝到玩家面前：會先找掩體，躲在後面，再探頭（或站起來）射擊；
## 找不到掩體才在空地上保持距離對射。帶著繃帶的敵人生命過低時會躲起來包紮。
## 碰撞層：3 = enemy（身體）、4 = hitbox（頭／身體／腿的受擊判定區）。

signal died(enemy: Enemy, headshot: bool)

enum St { PATROL, ALERT, COMBAT, DEAD }
## 交戰中的行為：OPEN 空地對射、TO_COVER 跑向掩體、HIDE 躲在掩體後、PEEK 探頭射擊、HEAL 包紮
enum Mode { OPEN, TO_COVER, HIDE, PEEK, HEAL }

## 蹲下時身體降低的高度
const CROUCH_DROP := 0.45
## 包紮需要的時間（秒）與回復的生命
const HEAL_TIME := 2.5
const HEAL_AMOUNT := 30.0
## 生命低於這個比例就想包紮
const HEAL_BELOW := 0.45
## 找掩體時搜尋的距離（公尺），每一圈取 10 個方向
const COVER_RINGS: Array[float] = [2.5, 5.0, 8.0, 11.5]
## 夜晚：巡邏的守軍帶手電筒的機率、一場戰鬥最多幾支
const TORCH_CHANCE := 0.45
const MAX_TORCHES := 5
## 敵人手電筒照得到的距離（公尺）與光束半角（度）
const TORCH_RANGE := 20.0
const TORCH_ANGLE := 24.0
## 夜裡看不到沒被照亮的玩家時，視距剩下的比例（巡邏中／交戰中）
const NIGHT_SIGHT := 0.4
const NIGHT_SIGHT_COMBAT := 0.6
## 玩家手電筒的光束照到還沒發現他的敵人：多遠以內、偏離光束中心幾度以內會被注意到
const BEAM_RANGE := 24.0
const BEAM_ANGLE := 14.0
## 手榴彈：帶著手榴彈的步槍兵比例、丟的距離範圍（公尺）、全體共用的冷卻時間（秒）
const GRENADE_CHANCE := 0.22
const GRENADE_MIN := 8.0
const GRENADE_MAX := 26.0
const GRENADE_CD_MIN := 11.0
const GRENADE_CD_MAX := 17.0
## 垂降（直升機突襲）時往下滑的速度（公尺／秒）
const RAPPEL_SPEED := 5.5
## 離玩家超過這個距離、還在巡邏的敵人，每三個物理幀才更新一次（大型地圖省效能）
const FAR_DIST := 55.0

## 各兵種的數值。想調難度改這裡：dmg 傷害、sigma 瞄準誤差（度，越大越不準）、react 反應時間。
const KINDS := {
	"rifle": {
		"label": "步槍兵", "hp": 100.0, "gun": "rifle", "dmg": 5.0, "pellets": 1,
		"interval": 0.12, "burst_min": 3, "burst_max": 4, "pause_min": 0.9, "pause_max": 1.6,
		"sigma": 2.6, "pref": 16.0, "speed": 3.6, "sight": 48.0,
		"react_min": 0.55, "react_max": 0.9, "sound": "rifle",
		"uniform": Color(0.4, 0.37, 0.26), "vest": Color(0.2, 0.22, 0.17), "skin": Color(0.72, 0.55, 0.42),
	},
	"shotgun": {
		"label": "散彈兵", "hp": 110.0, "gun": "shotgun", "dmg": 4.0, "pellets": 6,
		"interval": 1.1, "burst_min": 1, "burst_max": 1, "pause_min": 1.0, "pause_max": 1.4,
		"sigma": 3.4, "pref": 6.0, "speed": 4.4, "sight": 36.0,
		"react_min": 0.45, "react_max": 0.75, "sound": "shotgun",
		"uniform": Color(0.17, 0.18, 0.21), "vest": Color(0.1, 0.1, 0.11), "skin": Color(0.13, 0.13, 0.14),
	},
	"sniper": {
		"label": "狙擊手", "hp": 80.0, "gun": "sniper", "dmg": 42.0, "pellets": 1,
		"interval": 3.0, "burst_min": 1, "burst_max": 1, "pause_min": 2.8, "pause_max": 3.5,
		"sigma": 0.75, "pref": 70.0, "speed": 3.0, "sight": 85.0,
		"react_min": 1.7, "react_max": 2.1, "sound": "sniper",
		"uniform": Color(0.26, 0.32, 0.2), "vest": Color(0.2, 0.25, 0.16), "skin": Color(0.68, 0.52, 0.4),
	},
}

static var _mat_cache: Dictionary = {}
## 所有敵人共用：距離下一顆手榴彈還要多久（由 Game 每幀遞減，免得手榴彈滿天飛）
static var grenade_cd := 0.0

var kind := "rifle"
var stationary := false
var patrol_points: Array[Vector3] = []
var label := ""
var hp := 100.0
var state: St = St.PATROL
var player: Player
## 戰役難度倍率（由 Game 在生成時設定）
var hp_mult := 1.0
var dmg_mult := 1.0
var sigma_mult := 1.0
## 身上的繃帶數量（由 Game 在生成時隨機決定）
var bandages := 0
## 死因："shot" 槍殺、"knife" 小刀、"execute" 處決
var death_cause := "shot"
var mode: Mode = Mode.OPEN
## 夜晚的戰鬥、這名敵人有沒有帶手電筒（由 Game 在生成時設定）
var night := false
var torch := false
## 身上的手榴彈數量（由 Game 在生成時決定，只有少數步槍兵有）
var grenades := 0

var _cfg: Dictionary = {}
var _nav: NavigationAgent3D
var _model: Node3D
var _upper: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _gun: Node3D
var _muzzle: Node3D
var _laser: MeshInstance3D
var _hitboxes: Array[Area3D] = []

var _speed := 3.6
var _sight := 48.0
var _pref := 16.0
var _sees := false
var _dist := 999.0
var _think := 0.0
var _awareness := 0.0
var _patrol_i := 0
var _wait := 0.0
var _invest := Vector3.ZERO
var _last_known := Vector3.ZERO
var _lost_t := 0.0
var _react := 0.0
var _burst_left := 0
var _shot_t := 0.0
var _strafe_t := 0.0
var _strafe_dir := 0.0
var _repath := 0.0
var _nav_target := Vector3(INF, INF, INF)
var _flinch := 0.0
var _radar_t := 0.0
var _anim_t := 0.0
var _moving := false
var _max_hp := 100.0
## 聽到腳步聲的累積量，滿 1 就會去查看
var _heard := 0.0
## 最近被打中過（定點的敵人會在兩次射擊之間蹲下）
var _hurt_t := 0.0
## 掩體
var _mode_t := 0.0
var _cover_ok := false
var _cover_pos := Vector3.ZERO
var _peek_pos := Vector3.ZERO
var _cover_low := false
var _can_peek := false
var _cover_cd := 0.0
var _exposed := false
var _unseen_t := 0.0
var _want_heal := false
var _heal_t := 0.0
var _crouch := false
var _crouch_k := 0.0
var _hitbox_y: Array[float] = []
var _bandage_mesh: MeshInstance3D
## 被玩家從背後壓制（處決中）
var _held := false
var _held_t := 0.0
## 手電筒
var _torch_light: SpotLight3D
var _torch_lens: MeshInstance3D
## 夜裡這一刻玩家是不是被照亮、玩家的手電筒有沒有照到自己
var _player_lit := true
var _in_beam := false
## 被閃光彈閃到：這段時間看不見、站在原地
var _blind_t := 0.0
var _blind_src := Vector3.ZERO
var _nade_try := 0.0
## 正在從直升機垂降，要降到的高度
var _rappel := false
var _rappel_y := 0.0
var _far_skip := 0
var _far_dt := 0.0


func setup(p_kind: String, p_stationary: bool, points: Array[Vector3]) -> void:
	kind = p_kind if KINDS.has(p_kind) else "rifle"
	stationary = p_stationary
	patrol_points = points


func _ready() -> void:
	_cfg = KINDS[kind]
	label = _cfg["label"]
	hp = float(_cfg["hp"]) * hp_mult
	_max_hp = hp
	_speed = _cfg["speed"]
	_sight = _cfg["sight"]
	_pref = _cfg["pref"]
	collision_layer = 4
	collision_mask = 1 | 2
	floor_snap_length = 0.35
	add_to_group("enemies")

	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)

	_nav = NavigationAgent3D.new()
	_nav.path_desired_distance = 0.7
	_nav.target_desired_distance = 0.9
	_nav.radius = 0.4
	_nav.height = 1.8
	add_child(_nav)

	_build_model()
	_build_hitboxes()
	_think = randf() * 0.12
	_wait = randf_range(0.5, 2.5)
	_last_known = global_position
	_invest = global_position


# ---------------------------------------------------------------- 外觀

static func _mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html(false)
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	_mat_cache[key] = m
	return m


func _part(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(color)
	mi.position = pos
	parent.add_child(mi)
	return mi


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _build_model() -> void:
	var uniform: Color = _cfg["uniform"]
	var vest: Color = _cfg["vest"]
	var skin: Color = _cfg["skin"]
	var pants := uniform.darkened(0.12)
	var boot := Color(0.09, 0.08, 0.07)

	_model = Node3D.new()
	_model.name = "Model"
	add_child(_model)

	_leg_l = _pivot(_model, Vector3(-0.11, 0.86, 0))
	_part(_leg_l, Vector3(0.17, 0.78, 0.2), Vector3(0, -0.39, 0), pants)
	_part(_leg_l, Vector3(0.18, 0.12, 0.29), Vector3(0, -0.8, -0.04), boot)
	_leg_r = _pivot(_model, Vector3(0.11, 0.86, 0))
	_part(_leg_r, Vector3(0.17, 0.78, 0.2), Vector3(0, -0.39, 0), pants)
	_part(_leg_r, Vector3(0.18, 0.12, 0.29), Vector3(0, -0.8, -0.04), boot)

	_part(_model, Vector3(0.44, 0.6, 0.25), Vector3(0, 1.17, 0), uniform)          # 軀幹
	_part(_model, Vector3(0.47, 0.42, 0.3), Vector3(0, 1.23, 0), vest)             # 戰術背心
	_part(_model, Vector3(0.32, 0.13, 0.07), Vector3(0, 1.1, -0.18), vest.darkened(0.25))  # 彈匣袋
	_part(_model, Vector3(0.3, 0.3, 0.12), Vector3(0, 1.22, 0.2), vest.darkened(0.15))     # 背包
	_part(_model, Vector3(0.14, 0.1, 0.14), Vector3(0, 1.5, 0), skin)              # 脖子
	_part(_model, Vector3(0.2, 0.23, 0.21), Vector3(0, 1.63, 0), skin)             # 頭
	_part(_model, Vector3(0.25, 0.13, 0.27), Vector3(0, 1.745, 0.005), vest)       # 頭盔
	if kind != "shotgun":
		_part(_model, Vector3(0.21, 0.05, 0.03), Vector3(0, 1.66, -0.115), Color(0.05, 0.05, 0.06))  # 護目鏡

	_upper = _pivot(_model, Vector3(0, 1.36, 0))
	var arm_r := _pivot(_upper, Vector3(0.26, 0, 0))
	arm_r.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(22.0), 0.0)
	_part(arm_r, Vector3(0.11, 0.11, 0.5), Vector3(0, 0, -0.22), uniform)
	var arm_l := _pivot(_upper, Vector3(-0.26, 0, 0))
	arm_l.rotation = Vector3(deg_to_rad(-22.0), deg_to_rad(-38.0), 0.0)
	_part(arm_l, Vector3(0.11, 0.11, 0.62), Vector3(0, 0, -0.28), uniform)

	var gun_id: String = _cfg["gun"]
	_gun = GunBuilder.build(gun_id, false)
	_gun.position = Vector3(0.1, -0.2, -0.28)
	_upper.add_child(_gun)
	_muzzle = _gun.get_node("Muzzle")
	# 槍的小零件不投影：敵人一多，影子的繪製量會很可觀
	for part in _gun.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = part
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if torch:
		# 槍上的手電筒：光束跟著槍口走
		_torch_lens = GunBuilder.add_torch(_gun, gun_id, false)
		GunBuilder.set_torch_lens(_torch_lens, true)
		var head: Node3D = _gun.get_node("Torch")
		_torch_light = SpotLight3D.new()
		_torch_light.light_color = Color(1.0, 0.95, 0.8)
		_torch_light.light_energy = 2.4
		_torch_light.spot_range = TORCH_RANGE
		_torch_light.spot_angle = TORCH_ANGLE
		_torch_light.spot_angle_attenuation = 0.7
		_torch_light.spot_attenuation = 0.8
		_torch_light.position = head.position + Vector3(0, 0, -0.06)
		_gun.add_child(_torch_light)

	# 包紮時纏在左手臂上的繃帶
	_bandage_mesh = _part(arm_l, Vector3(0.13, 0.13, 0.2), Vector3(0, 0, -0.3), Color(0.9, 0.88, 0.8))
	_bandage_mesh.visible = false

	if kind == "sniper":
		# 狙擊手瞄準時的紅色雷射，給玩家找掩護的提示
		_laser = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE
		_laser.mesh = bm
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.albedo_color = Color(1.0, 0.1, 0.08)
		_laser.material_override = lm
		_laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_laser.top_level = true
		_laser.visible = false
		add_child(_laser)


func _build_hitboxes() -> void:
	var head := SphereShape3D.new()
	head.radius = 0.18
	_hitbox(head, Vector3(0, 1.66, 0), "head")
	var body := BoxShape3D.new()
	body.size = Vector3(0.5, 0.66, 0.34)
	_hitbox(body, Vector3(0, 1.17, 0), "body")
	var legs := BoxShape3D.new()
	legs.size = Vector3(0.42, 0.86, 0.28)
	_hitbox(legs, Vector3(0, 0.43, 0), "legs")


func _hitbox(shape: Shape3D, pos: Vector3, part: String) -> void:
	var a := Area3D.new()
	a.collision_layer = 8
	a.collision_mask = 0
	a.monitoring = false
	a.monitorable = true
	a.set_meta("enemy", self)
	a.set_meta("part", part)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	a.add_child(cs)
	a.position = pos
	add_child(a)
	_hitboxes.append(a)
	_hitbox_y.append(pos.y)


# ---------------------------------------------------------------- 對外介面

## 小地圖上是否顯示（交戰中或剛開過槍）
func radar_visible() -> bool:
	return state == St.COMBAT or _radar_t > 0.0


## 還沒發現玩家（巡邏中，或只是聽到聲音在查看），或是被閃光彈閃到看不見
func is_unaware() -> bool:
	return state == St.PATROL or state == St.ALERT or _blind_t > 0.0


## 被閃光彈閃到：t 秒內看不見也不能行動，pos 是閃光的位置（回神後會去查看）
func blind(t: float, pos: Vector3) -> void:
	if state == St.DEAD or _held or _rappel:
		return
	_blind_t = maxf(_blind_t, t)
	_blind_src = pos
	_sees = false
	_set_laser(false, Vector3.ZERO)
	if state == St.COMBAT and mode == Mode.PEEK:
		mode = Mode.HIDE


func is_blind() -> bool:
	return _blind_t > 0.0


## 從直升機垂降：沿著繩子滑到 ground_y，落地後往玩家的方向搜索
func start_rappel(ground_y: float) -> void:
	_rappel = true
	_rappel_y = ground_y
	velocity = Vector3.ZERO


func is_rappelling() -> bool:
	return _rappel


## pos 是否在這個敵人的背後
func is_behind(pos: Vector3) -> bool:
	var to := pos - global_position
	to.y = 0.0
	if to.length() < 0.05:
		return false
	return global_basis.z.dot(to.normalized()) > 0.3


## 能不能被處決：還活著、還沒發現玩家、沒有正在被處決
func can_be_executed() -> bool:
	return is_unaware() and not _held


## 聽到槍聲：前往聲音來源查看；交戰中則直接知道玩家的位置
func hear_noise(pos: Vector3, radius: float) -> void:
	if state == St.DEAD or _held:
		return
	if global_position.distance_to(pos) > radius:
		return
	if state == St.COMBAT:
		if not _sees:
			_last_known = pos
		return
	alert_to(pos + Vector3(randf_range(-1.0, 1.0), 0, randf_range(-1.0, 1.0)))


## 聽到腳步聲（玩家用跑的，沒有靜步或蹲下）。越近越容易聽到，隔著牆聲音會變小。
func hear_step(pos: Vector3, radius: float) -> void:
	if state == St.DEAD or _held:
		return
	var d := global_position.distance_to(pos)
	if d > radius:
		return
	var reach := radius
	if _blocked(get_world_3d().direct_space_state, global_position + Vector3(0, 1.5, 0), pos + Vector3(0, 1.0, 0)):
		reach *= 0.6
		if d > reach:
			return
	if state == St.COMBAT:
		if not _sees:
			_last_known = pos
		return
	_heard += lerpf(1.0, 0.45, d / reach)
	if _heard >= 1.0:
		_heard = 0.6
		alert_to(pos)


func alert_to(pos: Vector3) -> void:
	if state == St.DEAD or state == St.COMBAT or _held:
		return
	state = St.ALERT
	_invest = pos
	_wait = randf_range(3.0, 5.0)
	_repath = 0.0


## 被打中（子彈或小刀）。回傳 true 代表這一下擊殺。
func take_hit(dmg: float, part: String, dir: Vector3, from_pos: Vector3, cause := "shot") -> bool:
	if state == St.DEAD:
		return false
	hp -= dmg
	_flinch = 0.4
	_hurt_t = 4.0
	if hp <= 0.0:
		death_cause = cause
		_die(part == "head" and cause == "shot", dir)
		return true
	if _held:
		return false
	if state != St.COMBAT:
		_last_known = from_pos
		_enter_combat()
		_react *= 0.6
	elif mode == Mode.PEEK:
		# 探頭時被打中：趕快縮回去
		_mode_t = minf(_mode_t, 0.3)
	return false


## 被玩家從背後壓制：停止一切行動，等著被處決
func hold() -> void:
	_held = true
	_held_t = 0.0
	velocity = Vector3.ZERO
	_set_laser(false, Vector3.ZERO)


## 處決：刀子刺入的那一刻
func execute_kill(dir: Vector3) -> void:
	if state == St.DEAD:
		return
	hp = 0.0
	death_cause = "execute"
	Fx.blood(global_position + Vector3(0, 1.45, 0), -dir)
	Sfx.play("stab", -3.0, 0.9)
	_die(false, dir)


# ---------------------------------------------------------------- 主迴圈

func _physics_process(delta: float) -> void:
	if state == St.DEAD:
		return
	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player
		if player == null:
			return

	_flinch = maxf(_flinch - delta, 0.0)
	_radar_t = maxf(_radar_t - delta, 0.0)
	_hurt_t = maxf(_hurt_t - delta, 0.0)
	_shot_t = maxf(_shot_t - delta, 0.0)
	_heard = maxf(_heard - delta * 0.3, 0.0)

	if _held:
		# 被壓制中：動彈不得。萬一處決沒有完成（例如玩家剛好死了）就掙脫並開戰
		_held_t += delta
		_moving = false
		_stop(delta)
		move_and_slide()
		_animate(delta)
		if _held_t > Player.EXEC_TIME + 0.5:
			_held = false
			_last_known = player.global_position
			_enter_combat()
		return

	if _rappel:
		# 垂降中：只會沿著繩子往下滑，落地後朝玩家大概的位置搜索
		velocity = Vector3.ZERO
		global_position.y = move_toward(global_position.y, _rappel_y, RAPPEL_SPEED * delta)
		_moving = false
		_animate(delta)
		if global_position.y <= _rappel_y + 0.01:
			_rappel = false
			alert_to(player.global_position + Vector3(randf_range(-3.0, 3.0), 0, randf_range(-3.0, 3.0)))
		return

	if _blind_t > 0.0:
		# 被閃到：摀著眼睛站在原地，什麼都做不了
		_blind_t -= delta
		_sees = false
		_moving = false
		_crouch = false
		_stop(delta)
		if is_on_floor():
			velocity.y = -0.5
		else:
			velocity.y -= 15.0 * delta
		move_and_slide()
		_animate(delta)
		if _blind_t <= 0.0 and state != St.COMBAT:
			alert_to(_blind_src)
		return

	# 很遠又還在巡邏：三幀更新一次，移動量照補（看起來一樣，但省下三分之二的運算）
	var far := state == St.PATROL and _dist > FAR_DIST and _dist < 900.0 and not _sees
	if far:
		_far_dt += delta
		_far_skip = (_far_skip + 1) % 3
		if _far_skip != 0:
			return
		delta = _far_dt
	_far_dt = 0.0

	_think -= delta
	if _think <= 0.0:
		_think = 0.12
		_perceive()

	_moving = false
	match state:
		St.PATROL:
			_crouch = false
			_patrol(delta)
		St.ALERT:
			_crouch = false
			_alert(delta)
		St.COMBAT:
			_combat(delta)

	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 15.0 * delta
	if far:
		# move_and_slide 只會走一個物理幀的距離，所以把水平速度乘回三倍
		var keep := velocity
		velocity = Vector3(keep.x * 3.0, keep.y, keep.z * 3.0)
		move_and_slide()
		velocity = Vector3(keep.x, velocity.y, keep.z)
	else:
		move_and_slide()
	_animate(delta)


## 視線判定：距離、視野角度、是否被牆擋住
func _perceive() -> void:
	_sees = false
	_exposed = false
	_in_beam = false
	_player_lit = true
	if not player.alive:
		return
	var eye := global_position + Vector3(0, 1.6 - CROUCH_DROP * _crouch_k, 0)
	var target := player.global_position + Vector3(0, 0.8 if player.crouching else 1.3, 0)
	var to := target - eye
	_dist = to.length()
	var space := get_world_3d().direct_space_state
	var sight := _sight
	if night:
		# 夜裡看不遠，除非玩家被照亮（他自己的手電筒、槍口火光、路燈，或是我的手電筒照到他）
		_player_lit = player.lit() or _torch_hits(to)
		if not _player_lit:
			sight *= NIGHT_SIGHT_COMBAT if state == St.COMBAT else NIGHT_SIGHT
		# 玩家的手電筒照在身上：就算背對著也會注意到光
		if state != St.COMBAT and _dist < BEAM_RANGE and player.weapons.torch_on():
			var beam := -player.cam.global_basis.z
			if beam.angle_to(-to.normalized()) < deg_to_rad(BEAM_ANGLE):
				_in_beam = not _blocked(space, eye, player.cam.global_position)
	if _dist > sight:
		return
	if state == St.COMBAT:
		# 躲在掩體後面時，玩家是否已經繞到看得見自己身體的位置
		_exposed = not _blocked(space, global_position + Vector3(0, 0.7, 0), player.cam.global_position)
	else:
		# 還沒開戰時只看得到前方；貼身時視野比較寬，但正後方仍然是死角（可以摸到背後處決）
		var fwd := -global_basis.z
		var flat := Vector3(to.x, 0, to.z).normalized()
		var limit := 62.0 if state == St.PATROL else 95.0
		if _dist <= 3.0:
			limit = 110.0
		if fwd.angle_to(flat) > deg_to_rad(limit):
			return
	# 中間隔著牆或煙霧就看不到
	if not _blocked(space, eye, target) and not Grenade.smoke_blocks(eye, target):
		_sees = true


## 我的手電筒有沒有照到玩家（to 是從眼睛到玩家的向量）
func _torch_hits(to: Vector3) -> bool:
	if _torch_light == null or _dist > TORCH_RANGE:
		return false
	return (-global_basis.z).angle_to(to.normalized()) < deg_to_rad(TORCH_ANGLE + 4.0)


func _blocked(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _patrol(delta: float) -> void:
	if _sees:
		# 越近越快被發現；玩家蹲著或慢慢走比較不顯眼，用跑的最容易被看到
		var rate := lerpf(5.0, 1.3, clampf(_dist / _sight, 0.0, 1.0))
		if player.crouching or player.speed_ratio() < 0.55:
			rate *= 0.6
		elif player.speed_ratio() > 0.8:
			rate *= 1.4
		if night:
			# 黑暗中的人影不容易認出來；打著手電筒的人則一眼就看到
			if player.weapons.torch_on():
				rate *= 1.6
			elif not _player_lit:
				rate *= 0.6
		_awareness += delta * rate
		_face(player.global_position - global_position, delta, 4.0)
		_stop(delta)
		if _awareness >= 1.0:
			_last_known = player.global_position
			_enter_combat()
		return
	if _in_beam:
		# 被玩家的手電筒照到：過一會兒就會轉身去看光是從哪裡來的
		_awareness += delta * 0.9
		if _awareness >= 1.0:
			_awareness = 0.4
			alert_to(player.global_position)
			return
	else:
		_awareness = maxf(_awareness - delta * 0.5, 0.0)
	if stationary or patrol_points.size() < 2:
		_stop(delta)
		return
	if _wait > 0.0:
		_wait -= delta
		_stop(delta)
		return
	if _nav_move(patrol_points[_patrol_i], 1.7, delta):
		_patrol_i = (_patrol_i + 1) % patrol_points.size()
		_wait = randf_range(1.5, 3.5)


func _alert(delta: float) -> void:
	if _sees:
		_last_known = player.global_position
		_enter_combat()
		return
	if _nav_move(_invest, _speed, delta):
		_wait -= delta
		rotation.y += delta * 1.2
		if _wait <= 0.0:
			state = St.PATROL
			_wait = 1.0
			_awareness = 0.0


func _enter_combat() -> void:
	state = St.COMBAT
	_react = randf_range(_cfg["react_min"], _cfg["react_max"])
	_burst_left = 0
	_shot_t = 0.0
	_lost_t = 0.0
	_strafe_t = 0.0
	mode = Mode.OPEN
	_cover_ok = false
	_cover_cd = randf_range(0.1, 0.6)
	_want_heal = false
	# 通知附近的同伴
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and e != self and e.global_position.distance_to(global_position) < 14.0:
			e.alert_to(_last_known)


## 脫離交戰：回到警戒狀態，去最後看到玩家的位置搜索
func _leave_combat(next: St) -> void:
	state = next
	mode = Mode.OPEN
	_cover_ok = false
	_crouch = false
	_invest = _last_known
	_wait = randf_range(2.5, 4.0)
	_awareness = 0.0
	_bandage_mesh.visible = false
	_set_laser(false, Vector3.ZERO)


func _combat(delta: float) -> void:
	if not player.alive:
		_leave_combat(St.PATROL)
		return
	_react -= delta
	_cover_cd -= delta
	if _sees:
		_last_known = player.global_position
		_lost_t = 0.0
	else:
		_lost_t += delta
	if _lost_t > 14.0:
		_leave_combat(St.ALERT)
		return
	if mode != Mode.HEAL:
		_want_heal = bandages > 0 and hp < _max_hp * HEAL_BELOW
	if _laser != null:
		_set_laser(_sees and _crouch_k < 0.3,
			player.global_position + Vector3(0, 0.8 if player.crouching else 1.2, 0))
	if grenades > 0:
		_try_grenade(delta)

	match mode:
		Mode.HEAL:
			_combat_heal(delta)
		Mode.TO_COVER:
			_combat_to_cover(delta)
		Mode.HIDE:
			_combat_hide(delta)
		Mode.PEEK:
			_combat_peek(delta)
		_:
			if stationary:
				_combat_still(delta)
			else:
				_combat_open(delta)


## 玩家躲著不出來時，往最後看到他的位置丟一顆手榴彈逼他移動
func _try_grenade(delta: float) -> void:
	_nade_try -= delta
	if _nade_try > 0.0 or grenade_cd > 0.0 or mode == Mode.HEAL or mode == Mode.TO_COVER:
		return
	_nade_try = 1.0
	if _sees or _lost_t < 2.2 or _lost_t > 10.0:
		return
	var to := _flat(_last_known - global_position)
	var d := to.length()
	if d < GRENADE_MIN or d > GRENADE_MAX:
		return
	var from := global_position + Vector3(0, 1.7, 0) + to.normalized() * 0.45
	var flight := clampf(d / 11.0, 0.9, 1.9)
	var grav := Vector3(0, -float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)), 0)
	var vel := (_last_known + Vector3(0, 0.3, 0) - from) / flight - grav * flight * 0.5
	# 拋物線上不能有東西擋著（最後一小段落地不算）
	var space := get_world_3d().direct_space_state
	var prev := from
	for k in range(1, 8):
		var t := flight * k / 8.0
		var p := from + vel * t + grav * t * t * 0.5
		if _blocked(space, prev, p):
			return
		prev = p
	grenades -= 1
	grenade_cd = randf_range(GRENADE_CD_MIN, GRENADE_CD_MAX)
	_flinch = 0.25
	Grenade.throw(get_parent(), "frag", from, vel, player, true, flight + 1.7)
	Sfx.play_at("pin", from, 3.0)


## 看得到玩家、反應時間過了、槍口也對準了才開槍
func _try_shoot() -> void:
	if not _sees or _react > 0.0:
		return
	var to := _flat(player.global_position - global_position)
	if to.length() < 0.01 or (-global_basis.z).angle_to(to.normalized()) < deg_to_rad(14.0):
		_shoot()


func _go_to_cover(purpose: String) -> bool:
	_cover_cd = randf_range(1.8, 2.6)
	if not _find_cover(purpose):
		return false
	mode = Mode.TO_COVER
	_mode_t = 7.0
	return true


## 空地對射（附近沒有掩體時）：保持在慣用距離，玩家逼近就後退，不會貼到玩家臉上
func _combat_open(delta: float) -> void:
	_crouch = false
	if _cover_cd <= 0.0:
		var purpose := "fight"
		if _want_heal:
			purpose = "heal"
		elif _lost_t > 3.0:
			purpose = "advance"
		if _go_to_cover(purpose):
			return
	if _want_heal and _lost_t > 0.6:
		_start_heal()
		return
	if _sees:
		_face(player.global_position - global_position, delta, 7.0)
		if _dist > _pref * 1.25:
			_nav_move(player.global_position, _speed, delta)
		elif _dist < maxf(_pref * 0.55, 4.0):
			_back_off(delta)
		else:
			_strafe(delta)
		_try_shoot()
	elif _lost_t > 1.5:
		# 視線斷了：等一下再往最後看到玩家的位置推進，但不會一路衝到那個位置上
		var close := _flat(_last_known - global_position).length() < 5.0
		if close:
			_stop(delta)
			_face(_last_known - global_position, delta, 5.0)
		if (close or _nav_move(_last_known, _speed * 0.85, delta)) and _lost_t > 5.0:
			_leave_combat(St.ALERT)
	else:
		_stop(delta)


## 定點的敵人（瞭望塔上的狙擊手等）：不離開崗位，被打中後會在兩次射擊之間蹲下
func _combat_still(delta: float) -> void:
	_stop(delta)
	if _want_heal:
		_start_heal()
		return
	_crouch = _hurt_t > 0.0 and _shot_t > 0.45 and _burst_left <= 0
	if _sees:
		_face(player.global_position - global_position, delta, 7.0)
		_try_shoot()


func _back_off(delta: float) -> void:
	var away := _flat(global_position - player.global_position)
	if away.length() < 0.01:
		_stop(delta)
		return
	var want := global_position + away.normalized() * 3.5
	var target := NavigationServer3D.map_get_closest_point(_nav.get_navigation_map(), want)
	_nav_move(target, _speed * 0.8, delta)


## 跑向掩體（途中看得到玩家就邊跑邊開槍，但比較不準）
func _combat_to_cover(delta: float) -> void:
	_crouch = false
	_mode_t -= delta
	var arrived := _nav_move(_cover_pos, _speed, delta)
	if _sees:
		_face(player.global_position - global_position, delta, 7.0)
		_try_shoot()
		# 繞路繞到玩家面前了：放棄這個掩體，改成邊打邊退，不從玩家身邊跑過去
		var to_player := _flat(player.global_position - global_position)
		if _dist < 4.5 and _flat(velocity).dot(to_player.normalized()) > 0.5:
			mode = Mode.OPEN
			_cover_ok = false
			_cover_cd = 1.5
			return
	if arrived or _flat(_cover_pos - global_position).length() < 0.6:
		if _want_heal:
			_start_heal()
		else:
			mode = Mode.HIDE
			_mode_t = randf_range(0.5, 1.4)
	elif _want_heal and _lost_t > 2.0:
		# 受傷要包紮、玩家又已經看不到我：不用硬跑到掩體，原地包紮
		# （大型地圖上掩體可能要繞很遠的路才到得了）
		_cover_ok = false
		_start_heal()
	elif _mode_t <= 0.0:
		mode = Mode.OPEN
		_cover_ok = false


## 蹲在掩體後面。時間到就探頭射擊；被繞到側面就換掩體；太久沒看到玩家就往前推進。
func _combat_hide(delta: float) -> void:
	var off := _flat(_cover_pos - global_position)
	if off.length() > 0.3:
		_hvel(off.normalized() * minf(_speed, off.length() * 6.0), delta)
		_moving = true
		_crouch = off.length() < 1.0
	else:
		_stop(delta)
		_crouch = true
	_mode_t -= delta
	if _exposed:
		_last_known = player.global_position
	_face(_last_known - global_position, delta, 5.0)
	if _exposed and _cover_cd <= 0.0:
		if not _go_to_cover("heal" if _want_heal else "fight"):
			mode = Mode.OPEN
			_cover_ok = false
		return
	if _mode_t > 0.0:
		return
	if _want_heal:
		_start_heal()
	elif _lost_t > 4.0:
		if not _go_to_cover("advance"):
			mode = Mode.OPEN
			_cover_ok = false
	elif _can_peek:
		mode = Mode.PEEK
		_mode_t = randf_range(1.6, 2.8)
		_unseen_t = 0.0
		_burst_left = 0
		_shot_t = maxf(_shot_t, randf_range(0.25, 0.5))
	else:
		mode = Mode.OPEN


## 探頭射擊：矮掩體直接站起來打，牆角則往旁邊跨一步；打一兩輪就縮回去
func _combat_peek(delta: float) -> void:
	_crouch = false
	var off := _flat(_peek_pos - global_position)
	if not _cover_low and off.length() > 0.25:
		_hvel(off.normalized() * _speed * 0.8, delta)
		_moving = true
	else:
		_stop(delta)
	var look := player.global_position if _sees else _last_known
	_face(look - global_position, delta, 7.0)
	_try_shoot()
	_unseen_t = 0.0 if _sees else _unseen_t + delta
	_mode_t -= delta
	if _unseen_t > 1.2:
		# 探出來卻看不到人：玩家換位置了，重新找掩體
		mode = Mode.HIDE
		_mode_t = 0.3
		if _cover_cd <= 0.0:
			_go_to_cover("advance" if _lost_t > 3.0 else "fight")
	elif _mode_t <= 0.0 and _burst_left <= 0:
		mode = Mode.HIDE
		_mode_t = randf_range(0.7, 1.8)


func _start_heal() -> void:
	mode = Mode.HEAL
	_heal_t = HEAL_TIME
	_crouch = true
	_bandage_mesh.visible = true
	Sfx.play_at("bandage", global_position + Vector3(0, 1, 0), -2.0)


## 蹲著包紮：期間不能開槍也不能移動，被打也不會中斷
func _combat_heal(delta: float) -> void:
	_stop(delta)
	_crouch = true
	_heal_t -= delta
	if _heal_t > 0.0:
		return
	bandages -= 1
	hp = minf(hp + HEAL_AMOUNT, _max_hp)
	_want_heal = false
	_bandage_mesh.visible = false
	mode = Mode.HIDE if _cover_ok else Mode.OPEN
	_mode_t = randf_range(0.3, 0.8)


## 在周圍找一個掩體：蹲下後玩家打不到，而且能探頭（站起來或往旁邊跨一步）還擊。
## purpose："fight" 找適合交戰距離的、"advance" 找更靠近玩家的、"heal" 找最隱蔽的。
## 點 c 到線段 a–b 的水平距離
func _seg_dist(a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := _flat(b - a)
	var ac := _flat(c - a)
	var len2 := ab.length_squared()
	if len2 < 0.0001:
		return ac.length()
	return (ac - ab * clampf(ac.dot(ab) / len2, 0.0, 1.0)).length()


func _find_cover(purpose: String) -> bool:
	var nav_map := _nav.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(nav_map) == 0:
		return false
	var space := get_world_3d().direct_space_state
	var origin := global_position
	var threat := _last_known
	var threat_eye := threat + Vector3(0, 1.5, 0)
	var threat_chest := threat + Vector3(0, 1.1, 0)
	var here_d := _flat(origin - threat).length()
	var best := -INF
	var found := false
	for radius in COVER_RINGS:
		var start := randf() * TAU
		for k in 10:
			var ang := start + TAU * k / 10.0
			var c := origin + Vector3(cos(ang), 0.0, sin(ang)) * radius
			var p := NavigationServer3D.map_get_closest_point(nav_map, c)
			if _flat(p - c).length() > 1.0 or absf(p.y - origin.y) > 2.0:
				continue
			var d := _flat(p - threat).length()
			if d < 4.5:
				continue
			# 跑過去的路線不能從玩家身邊擦過（例如掩體在玩家背後）
			if _seg_dist(origin, p, threat) < minf(4.0, here_d * 0.8):
				continue
			# 蹲下後，腿和胸口都要被擋住
			if not _blocked(space, p + Vector3(0, 0.45, 0), threat_eye) \
					or not _blocked(space, p + Vector3(0, 0.95, 0), threat_eye):
				continue
			if _taken(p):
				continue
			var full := _blocked(space, p + Vector3(0, 1.3, 0), threat_eye)
			# 矮掩體：站起來就能越過去開槍
			var low := not _blocked(space, p + Vector3(0, 1.55, 0), threat_chest)
			var peek := p
			var can_shoot := low
			if not low:
				# 牆角：往左或往右跨一步能看到玩家
				var side := Vector3(threat.z - p.z, 0.0, p.x - threat.x).normalized()
				for s in [1.0, -1.0]:
					var sign_f: float = s
					var want := p + side * (1.4 * sign_f)
					var q := NavigationServer3D.map_get_closest_point(nav_map, want)
					if _flat(q - want).length() > 0.5 or absf(q.y - p.y) > 0.5:
						continue
					if _blocked(space, p + Vector3(0, 1.0, 0), q + Vector3(0, 1.0, 0)):
						continue
					if _blocked(space, q + Vector3(0, 1.55, 0), threat_chest):
						continue
					peek = q
					can_shoot = true
					break
			var score := -_flat(p - origin).length() * 0.35
			if full:
				score += 2.0
			if purpose == "heal":
				score += minf(d, 25.0) * 0.1
				if full:
					score += 3.0
			else:
				if not can_shoot:
					continue
				if purpose == "advance":
					if d > here_d - 1.5:
						continue
					score += (here_d - d) * 0.5 - absf(d - _pref) * 0.15
				else:
					score -= absf(d - _pref) * 0.3
					if low:
						score += 1.0
			if score > best:
				best = score
				found = true
				_cover_pos = p
				_peek_pos = peek
				_cover_low = low
				_can_peek = can_shoot
	_cover_ok = found
	return found


## 這個位置是不是已經被別的同伴佔了
func _taken(p: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e == self:
			continue
		if _flat(e.global_position - p).length() < 1.1:
			return true
		if e._cover_ok and _flat(e._cover_pos - p).length() < 1.6:
			return true
	return false


func _strafe(delta: float) -> void:
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(0.7, 1.6)
		_strafe_dir = [-1.0, 0.0, 0.0, 1.0][randi() % 4]
	if _strafe_dir == 0.0:
		_stop(delta)
		return
	var side := global_basis.x * _strafe_dir * _speed * 0.55
	_hvel(side, delta)
	_moving = true


func _shoot() -> void:
	if _shot_t > 0.0:
		return
	if _burst_left <= 0:
		_burst_left = randi_range(_cfg["burst_min"], _cfg["burst_max"])
	_fire()
	_burst_left -= 1
	if _burst_left > 0:
		_shot_t = _cfg["interval"]
	else:
		_shot_t = randf_range(_cfg["pause_min"], _cfg["pause_max"])


func _fire() -> void:
	var eye := global_position + Vector3(0, 1.55 - CROUCH_DROP * _crouch_k, 0)
	var muzzle := _muzzle.global_position
	var target := player.global_position + Vector3(0, 0.75 if player.crouching else 1.15, 0)
	var base := (target - eye).normalized()
	var sigma: float = _cfg["sigma"]
	sigma *= sigma_mult
	sigma *= 1.0 + 0.9 * clampf(player.speed_ratio(), 0.0, 1.0)
	if _moving:
		sigma *= 1.5
	if _flinch > 0.0:
		sigma *= 1.7
	var dmg: float = _cfg["dmg"]
	dmg *= dmg_mult
	var pellets: int = _cfg["pellets"]
	var space := get_world_3d().direct_space_state
	for i in pellets:
		var dir := _jitter(base, sigma)
		var q := PhysicsRayQueryParameters3D.create(eye, eye + dir * 150.0, 1 | 2)
		var hit := space.intersect_ray(q)
		var end := eye + dir * 100.0
		if not hit.is_empty():
			end = hit["position"]
			var collider: Object = hit["collider"]
			if collider == player:
				player.take_damage(dmg, global_position)
			else:
				var normal: Vector3 = hit["normal"]
				var surf := "sand"
				if collider.has_meta("surf"):
					surf = collider.get_meta("surf")
				Fx.impact(end, normal, surf)
		Fx.tracer(muzzle, end, 0.012, Color(1.0, 0.75, 0.45))
	Fx.flash(muzzle + (-global_basis.z) * 0.12)
	var sound: String = _cfg["sound"]
	Sfx.play_at(sound, muzzle, -2.0, randf_range(0.88, 0.96))
	_radar_t = 3.0


func _jitter(dir: Vector3, sigma_deg: float) -> Vector3:
	var right := dir.cross(Vector3.UP)
	if right.length() < 0.01:
		right = Vector3.RIGHT
	right = right.normalized()
	var up := right.cross(dir).normalized()
	var ex := tan(deg_to_rad(randfn(0.0, sigma_deg)))
	var ey := tan(deg_to_rad(randfn(0.0, sigma_deg)))
	return (dir + right * ex + up * ey).normalized()


func _set_laser(on: bool, target: Vector3) -> void:
	if _laser == null:
		return
	_laser.visible = on
	if not on:
		return
	var from := _muzzle.global_position
	var d := target - from
	var length := d.length()
	if length < 0.5:
		_laser.visible = false
		return
	var dir := d / length
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	_laser.global_transform = Transform3D(Basis.looking_at(dir, up), from + d * 0.5)
	_laser.scale = Vector3(0.006, 0.006, length)


# ---------------------------------------------------------------- 移動

## 沿導航路徑走向目標；回傳 true 代表已抵達（或無法移動）
func _nav_move(target: Vector3, speed: float, delta: float) -> bool:
	if stationary:
		_stop(delta)
		return true
	if NavigationServer3D.map_get_iteration_id(_nav.get_navigation_map()) == 0:
		_stop(delta)
		return false
	_repath -= delta
	# 定時重新尋路；目標換了（例如換下一個巡邏點）就立刻重算，
	# 否則會拿舊目標判定「已抵達」而站在原地不走
	if _repath <= 0.0 or target.distance_squared_to(_nav_target) > 2.25:
		_repath = 0.35
		_nav_target = target
		_nav.target_position = target
	if _nav.is_navigation_finished():
		_stop(delta)
		return true
	var next := _nav.get_next_path_position()
	var d := next - global_position
	d.y = 0.0
	if d.length() < 0.05:
		_stop(delta)
		return false
	var dir := d.normalized()
	_hvel(dir * speed, delta)
	_moving = true
	if not (state == St.COMBAT and _sees):
		_face(dir, delta, 6.0)
	return false


func _hvel(target: Vector3, delta: float) -> void:
	var hv := Vector2(velocity.x, velocity.z).move_toward(Vector2(target.x, target.z), 22.0 * delta)
	velocity.x = hv.x
	velocity.z = hv.y


func _stop(delta: float) -> void:
	_hvel(Vector3.ZERO, delta)


func _face(dir: Vector3, delta: float, turn: float) -> void:
	if Vector2(dir.x, dir.z).length() < 0.01:
		return
	var want := atan2(-dir.x, -dir.z)
	var diff := wrapf(want - rotation.y, -PI, PI)
	rotation.y += clampf(diff, -turn * delta, turn * delta)


func _animate(delta: float) -> void:
	var hs := Vector2(velocity.x, velocity.z).length()
	var ratio := clampf(hs / 3.6, 0.0, 1.3)
	_anim_t += delta * (2.0 + hs * 2.4)
	var swing := sin(_anim_t) * 0.6 * ratio
	# 蹲下：身體降低，兩腿一前一後跪低；受擊判定區跟著降低
	_crouch_k = lerpf(_crouch_k, 1.0 if _crouch else 0.0, 1.0 - exp(-9.0 * delta))
	var ck := _crouch_k
	_leg_l.rotation.x = swing * (1.0 - ck) + 1.02 * ck
	_leg_r.rotation.x = -swing * (1.0 - ck) - 1.02 * ck
	_model.position.y = absf(sin(_anim_t)) * 0.035 * ratio - CROUCH_DROP * ck
	_hitboxes[0].position.y = _hitbox_y[0] - CROUCH_DROP * ck
	_hitboxes[1].position.y = _hitbox_y[1] - CROUCH_DROP * ck
	# 交戰時槍口上下對準玩家
	var pitch := 0.0
	var lean := 0.0
	if _held:
		# 被從背後壓制：身體後仰、雙手亂揮
		pitch = 0.6 + sin(_held_t * 26.0) * 0.25
		lean = -0.2
	elif _blind_t > 0.0:
		# 被閃到：槍垂下來、彎著腰搖搖晃晃
		pitch = -1.0 + sin(_blind_t * 7.0) * 0.12
		lean = 0.28
	elif _rappel:
		pitch = -0.25
	elif state == St.COMBAT and mode == Mode.HEAL:
		pitch = -0.95
	elif state == St.COMBAT and player != null:
		var to := player.global_position + Vector3(0, 1.1, 0) - (global_position + Vector3(0, 1.36 - CROUCH_DROP * ck, 0))
		pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.7, 0.7)
	elif state == St.PATROL:
		# 打著手電筒巡邏的人把槍端平，光才照得遠
		pitch = -0.07 if _torch_light != null else -0.35
	_upper.rotation.x = lerpf(_upper.rotation.x, pitch, 1.0 - exp(-8.0 * delta))
	_model.rotation.x = lerpf(_model.rotation.x, lean, 1.0 - exp(-12.0 * delta))
	if _blind_t > 0.0:
		_model.rotation.z = sin(_blind_t * 5.0) * 0.07
	elif _flinch > 0.0:
		_model.rotation.z = sin(_flinch * 30.0) * 0.04
	else:
		_model.rotation.z = 0.0


# ---------------------------------------------------------------- 死亡

func _die(headshot: bool, dir: Vector3) -> void:
	state = St.DEAD
	remove_from_group("enemies")
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	for a in _hitboxes:
		a.collision_layer = 0
	_set_laser(false, Vector3.ZERO)
	_held = false
	_cover_ok = false
	_blind_t = 0.0
	_bandage_mesh.visible = false
	if _rappel:
		# 垂降途中被打死：直接摔到地上
		_rappel = false
		var drop := create_tween()
		drop.tween_property(self, "global_position:y", _rappel_y, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if _torch_light != null:
		_torch_light.visible = false
		GunBuilder.set_torch_lens(_torch_lens, false)
	died.emit(self, headshot)
	Sfx.play_at("flesh", global_position + Vector3(0, 1, 0), -2.0, 0.7)

	# 子彈從正面來就往後倒，從背後來就往前倒
	var from_front := dir.dot(-global_basis.z) < 0.0
	var fall := deg_to_rad(86.0) if from_front else deg_to_rad(-86.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_model, "rotation:x", fall, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_model, "position:y", 0.14, 0.5)
	tw.tween_property(_upper, "rotation:x", -0.9, 0.4)
	tw.set_parallel(false)
	tw.tween_interval(12.0)
	tw.tween_property(_model, "position:y", -0.6, 1.5)
	tw.tween_callback(queue_free)
