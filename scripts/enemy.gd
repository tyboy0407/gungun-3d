class_name Enemy
extends CharacterBody3D
## 敵人 AI：巡邏 → 察覺（看到／聽到槍聲／被打）→ 交戰（追擊、橫移、點放射擊）→ 死亡。
## 碰撞層：3 = enemy（身體）、4 = hitbox（頭／身體／腿的受擊判定區）。

signal died(enemy: Enemy, headshot: bool)

enum St { PATROL, ALERT, COMBAT, DEAD }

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


func setup(p_kind: String, p_stationary: bool, points: Array[Vector3]) -> void:
	kind = p_kind if KINDS.has(p_kind) else "rifle"
	stationary = p_stationary
	patrol_points = points


func _ready() -> void:
	_cfg = KINDS[kind]
	label = _cfg["label"]
	hp = float(_cfg["hp"]) * hp_mult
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


# ---------------------------------------------------------------- 對外介面

## 小地圖上是否顯示（交戰中或剛開過槍）
func radar_visible() -> bool:
	return state == St.COMBAT or _radar_t > 0.0


## 聽到槍聲：前往聲音來源調查
func hear_noise(pos: Vector3, radius: float) -> void:
	if state == St.DEAD or state == St.COMBAT:
		return
	if global_position.distance_to(pos) > radius:
		return
	alert_to(pos + Vector3(randf_range(-2.0, 2.0), 0, randf_range(-2.0, 2.0)))


func alert_to(pos: Vector3) -> void:
	if state == St.DEAD or state == St.COMBAT:
		return
	state = St.ALERT
	_invest = pos
	_wait = randf_range(3.0, 5.0)
	_repath = 0.0


## 被子彈打中。回傳 true 代表這一槍擊殺。
func take_hit(dmg: float, part: String, dir: Vector3, from_pos: Vector3) -> bool:
	if state == St.DEAD:
		return false
	hp -= dmg
	_flinch = 0.4
	if hp <= 0.0:
		_die(part == "head", dir)
		return true
	if state != St.COMBAT:
		_last_known = from_pos
		_enter_combat()
		_react *= 0.6
	return false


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
	_think -= delta
	if _think <= 0.0:
		_think = 0.12
		_perceive()

	_moving = false
	match state:
		St.PATROL:
			_patrol(delta)
		St.ALERT:
			_alert(delta)
		St.COMBAT:
			_combat(delta)

	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 15.0 * delta
	move_and_slide()
	_animate(delta)


## 視線判定：距離、視野角度、是否被牆擋住
func _perceive() -> void:
	_sees = false
	if not player.alive:
		return
	var eye := global_position + Vector3(0, 1.6, 0)
	var target := player.global_position + Vector3(0, 0.8 if player.crouching else 1.3, 0)
	var to := target - eye
	_dist = to.length()
	if _dist > _sight:
		return
	if state != St.COMBAT and _dist > 3.0:
		var fwd := -global_basis.z
		var flat := Vector3(to.x, 0, to.z).normalized()
		var limit := deg_to_rad(62.0) if state == St.PATROL else deg_to_rad(95.0)
		if fwd.angle_to(flat) > limit:
			return
	var q := PhysicsRayQueryParameters3D.create(eye, target, 1)
	if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		_sees = true


func _patrol(delta: float) -> void:
	if _sees:
		# 越近越快被發現
		_awareness += delta * lerpf(5.0, 1.3, clampf(_dist / _sight, 0.0, 1.0))
		_face(player.global_position - global_position, delta, 4.0)
		_stop(delta)
		if _awareness >= 1.0:
			_last_known = player.global_position
			_enter_combat()
		return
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
	# 通知附近的同伴
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e != null and e != self and e.global_position.distance_to(global_position) < 14.0:
			e.alert_to(_last_known)


func _combat(delta: float) -> void:
	if not player.alive:
		state = St.PATROL
		_set_laser(false, Vector3.ZERO)
		return
	_react -= delta
	if _sees:
		_last_known = player.global_position
		_lost_t = 0.0
		var to := player.global_position - global_position
		_face(to, delta, 7.0)
		if stationary:
			_stop(delta)
		elif _dist > _pref * 1.25:
			_nav_move(player.global_position, _speed, delta)
		else:
			_strafe(delta)
		var flat := Vector3(to.x, 0, to.z).normalized()
		var aligned := (-global_basis.z).angle_to(flat) < deg_to_rad(14.0)
		if _laser != null:
			_set_laser(true, player.global_position + Vector3(0, 0.8 if player.crouching else 1.2, 0))
		if _react <= 0.0 and aligned:
			_shoot(delta)
	else:
		_set_laser(false, Vector3.ZERO)
		_lost_t += delta
		var arrived := true
		if _lost_t > 0.8:
			arrived = _nav_move(_last_known, _speed, delta)
		else:
			_stop(delta)
		if _lost_t > 8.0 or (arrived and _lost_t > 3.0):
			state = St.ALERT
			_invest = _last_known
			_wait = randf_range(2.5, 4.0)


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


func _shoot(delta: float) -> void:
	_shot_t -= delta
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
	var eye := global_position + Vector3(0, 1.55, 0)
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
	_leg_l.rotation.x = swing
	_leg_r.rotation.x = -swing
	_model.position.y = absf(sin(_anim_t)) * 0.035 * ratio
	# 交戰時槍口上下對準玩家
	var pitch := 0.0
	if state == St.COMBAT and player != null:
		var to := player.global_position + Vector3(0, 1.1, 0) - (global_position + Vector3(0, 1.36, 0))
		pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.7, 0.7)
	elif state == St.PATROL:
		pitch = -0.35
	_upper.rotation.x = lerpf(_upper.rotation.x, pitch, 1.0 - exp(-8.0 * delta))
	if _flinch > 0.0:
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
