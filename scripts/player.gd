class_name Player
extends CharacterBody3D
## 第一人稱玩家：移動、跳躍、蹲下、視角，以及後座力造成的鏡頭上跳與回正。
## 碰撞層：2 = player；會與 1 = world、3 = enemy 碰撞。

signal died
signal health_changed(hp: int)
signal damaged(from_pos: Vector3)

const EYE_STAND := 1.62
const EYE_CROUCH := 1.05
const RUN_SPEED := 5.6
const WALK_SPEED := 2.8
const CROUCH_SPEED := 2.3
const JUMP_VELOCITY := 5.2
const GRAVITY := 15.5
const BASE_FOV := 74.0

var max_hp := 100
var hp := 100
var alive := true
var god_mode := false
var input_enabled := false
var yaw := 0.0
var pitch := 0.0
var mouse_sens := 0.0022
## 開鏡時會降低靈敏度
var sens_scale := 1.0
## 後座力倍率（觸控模式會調低一些）
var recoil_scale := 1.0
## 觸控搖桿輸入（x 右、y 後），長度 0~1
var touch_move := Vector2.ZERO
var touch_crouch := false
var crouching := false
var damage_taken := 0
## 移動速度倍率（飢餓時會降低）
var speed_scale := 1.0
## 掉出地圖時送回的位置
var spawn_pos := Vector3(0, 1, 26)

## 後座力：target 是累積的目標偏移，current 會快速追上 target（單位：度；x 上跳、y 水平）
var recoil_target := Vector2.ZERO
var recoil_current := Vector2.ZERO

var head: Node3D
var cam: Camera3D
var weapons: WeaponSystem

var _recoil_hold := 0.0
var _recoil_recover := 8.0
var _col: CollisionShape3D
var _capsule: CapsuleShape3D
var _eye := EYE_STAND
var _step_acc := 0.0
var _was_on_floor := true
var _land_dip := 0.0
var _roll := 0.0
var _look_accum := Vector2.ZERO
var _death_t := 0.0


func _init() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(50.0)
	add_to_group("player")

	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.35
	_capsule.height = 1.8
	_col = CollisionShape3D.new()
	_col.shape = _capsule
	_col.position.y = 0.9
	add_child(_col)

	head = Node3D.new()
	head.name = "Head"
	head.position.y = EYE_STAND
	add_child(head)

	cam = Camera3D.new()
	cam.fov = BASE_FOV
	cam.near = 0.02
	cam.far = 220.0
	cam.current = true
	head.add_child(cam)

	weapons = WeaponSystem.new()
	weapons.name = "Weapons"
	weapons.player = self
	cam.add_child(weapons)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not alive:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		var rel := motion.screen_relative
		add_look(rel.x * mouse_sens * sens_scale, rel.y * mouse_sens * sens_scale)


## 轉動視角（弧度）。往下拉時會先抵銷尚未回正的後座力——這就是「壓槍」。
func add_look(dx: float, dy: float) -> void:
	_look_accum += Vector2(dx, dy)
	yaw -= dx
	if dy > 0.0 and recoil_target.x > 0.0:
		var down := rad_to_deg(dy)
		var absorbed := minf(down, recoil_target.x)
		recoil_target.x -= absorbed
		recoil_current.x = maxf(recoil_current.x - absorbed, 0.0)
		dy = deg_to_rad(down - absorbed)
	pitch = clampf(pitch - dy, deg_to_rad(-88.0), deg_to_rad(88.0))


## 取出這一幀累積的視角移動量（給槍模晃動用）
func take_look_delta() -> Vector2:
	var d := _look_accum
	_look_accum = Vector2.ZERO
	return d


## 開槍時由武器系統呼叫：鏡頭上跳 pitch_deg、水平偏移 yaw_deg
func apply_recoil(pitch_deg: float, yaw_deg: float, recover: float, delay: float) -> void:
	recoil_target += Vector2(pitch_deg, yaw_deg) * recoil_scale
	_recoil_hold = delay
	_recoil_recover = recover


func speed_ratio() -> float:
	return Vector2(velocity.x, velocity.z).length() / RUN_SPEED


func _process(delta: float) -> void:
	# 後座力：停火一小段時間後才開始回正
	_recoil_hold -= delta
	if _recoil_hold <= 0.0:
		recoil_target = recoil_target.lerp(Vector2.ZERO, 1.0 - exp(-_recoil_recover * delta))
	recoil_current = recoil_current.lerp(recoil_target, 1.0 - exp(-30.0 * delta))

	_roll = lerpf(_roll, 0.0, 1.0 - exp(-8.0 * delta))
	_land_dip = lerpf(_land_dip, 0.0, 1.0 - exp(-10.0 * delta))

	var target_eye := EYE_CROUCH if crouching else EYE_STAND
	if not alive:
		_death_t = minf(_death_t + delta * 1.6, 1.0)
		target_eye = lerpf(EYE_STAND, 0.3, _death_t)
		_roll = lerpf(0.0, 0.9, _death_t)
	_eye = lerpf(_eye, target_eye, 1.0 - exp(-12.0 * delta))

	rotation.y = yaw
	head.position.y = _eye - _land_dip
	head.rotation.x = pitch
	var max_up := deg_to_rad(89.0) - pitch
	cam.rotation = Vector3(minf(deg_to_rad(recoil_current.x), max_up), deg_to_rad(recoil_current.y), _roll)


func _physics_process(delta: float) -> void:
	var iv := Vector2.ZERO
	var active := input_enabled and alive
	if active:
		iv = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if touch_move.length() > 0.12:
			iv = touch_move
	_set_crouch(active and (Input.is_action_pressed("crouch") or touch_crouch))

	var speed := RUN_SPEED
	if crouching:
		speed = CROUCH_SPEED
	elif Input.is_action_pressed("walk"):
		speed = WALK_SPEED
	if weapons.scoped:
		speed *= 0.55
	speed *= speed_scale

	var wish := Basis(Vector3.UP, yaw) * Vector3(iv.x, 0.0, iv.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	var hv := Vector2(velocity.x, velocity.z)
	var target := Vector2(wish.x, wish.z) * speed

	if is_on_floor():
		var accel := 55.0 if target.length() > 0.1 else 40.0
		hv = hv.move_toward(target, accel * delta)
		if active and Input.is_action_just_pressed("jump") and not crouching:
			velocity.y = JUMP_VELOCITY
			Sfx.play("step", -6.0, 1.3)
	else:
		hv = hv.move_toward(target, 9.0 * delta)
		velocity.y -= GRAVITY * delta
	velocity.x = hv.x
	velocity.z = hv.y
	move_and_slide()

	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		_land_dip = 0.12
		Sfx.play("land", -8.0)
	_was_on_floor = on_floor

	# 腳步聲
	if on_floor and hv.length() > 3.4:
		_step_acc += hv.length() * delta
		if _step_acc > 2.3:
			_step_acc = 0.0
			Sfx.play("step", -13.0, randf_range(0.9, 1.1))

	# 掉出地圖的保險
	if global_position.y < -20.0:
		global_position = spawn_pos + Vector3(0, 1, 0)
		velocity = Vector3.ZERO


func _set_crouch(want: bool) -> void:
	if want == crouching:
		return
	if not want:
		# 起身前先確認頭上有空間
		var space := get_world_3d().direct_space_state
		var from := global_position + Vector3(0, 1.1, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, 0.8, 0), 1)
		if not space.intersect_ray(q).is_empty():
			return
	crouching = want
	_capsule.height = 1.25 if crouching else 1.8
	_col.position.y = _capsule.height * 0.5


func take_damage(amount: float, from_pos: Vector3) -> void:
	if not alive:
		return
	var dmg := int(round(amount))
	damage_taken += dmg
	damaged.emit(from_pos)
	if god_mode:
		return
	hp = maxi(hp - dmg, 0)
	_roll += randf_range(-0.05, 0.05)
	Sfx.play("hurt", -3.0, randf_range(0.9, 1.1))
	health_changed.emit(hp)
	if hp <= 0:
		alive = false
		input_enabled = false
		weapons.set_active(false)
		died.emit()


func heal(amount: int) -> bool:
	if hp >= max_hp or not alive:
		return false
	hp = mini(hp + amount, max_hp)
	health_changed.emit(hp)
	return true
