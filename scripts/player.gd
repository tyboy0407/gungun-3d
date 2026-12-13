class_name Player
extends CharacterBody3D
## 第一人稱玩家：移動、跳躍、蹲下、視角，以及後座力造成的鏡頭上跳與回正。
## 碰撞層：2 = player；會與 1 = world、3 = enemy 碰撞。

signal died
signal health_changed(hp: int)
signal damaged(from_pos: Vector3)
## 包紮完成（回復了 amount 生命）
signal bandaged(amount: int)
## 處決了一名敵人
signal executed(enemy: Enemy)
## 被閃光彈閃到（strength 0~1）
signal blinded(strength: float)

## 繃帶：包紮需要的時間（秒）與回復的生命
const BANDAGE_TIME := 2.5
const BANDAGE_HEAL := 30
## 處決：整段動畫的長度，以及刀子刺入（敵人死亡）的時間點
const EXEC_TIME := 1.25
const EXEC_KILL_AT := 0.5
## 可以處決的距離（公尺）
const EXEC_RANGE := 2.3
## 跑步腳步聲、跳躍落地聲能被多遠的敵人聽見（公尺）。靜步與蹲下移動沒有聲音。
const STEP_NOISE := 12.0
const LAND_NOISE := 10.0
## 移動速度超過這個值才算「跑」，會發出腳步聲（靜步 2.8、蹲走 2.3 都低於它）
const STEP_SPEED := 3.4
## 投擲物：出手速度（公尺／秒）、往上多帶的速度、兩次投擲的間隔（秒）
const THROW_SPEED := 17.0
const THROW_LIFT := 3.2
const THROW_COOLDOWN := 0.9

const EYE_STAND := 1.62
const EYE_CROUCH := 1.05
const RUN_SPEED := 5.6
const WALK_SPEED := 2.8
const CROUCH_SPEED := 2.3
const JUMP_VELOCITY := 5.2
## 爬梯子的速度（公尺／秒）
const CLIMB_SPEED := 3.0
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
## 身上的繃帶數量
var bandages := 0
var bandaging := false
## 正在處決敵人（期間無敵、不能操作）
var executing := false
## 夜晚的戰鬥（由 Game 設定）。夜裡敵人看不遠，除非玩家被照亮。
var night := false
var level: Level
## 身上的投擲物 {"frag": 數量, "flash": …, "smoke": …} 與目前選的種類
var grenades: Dictionary = {}
var grenade_sel := "frag"
var grenades_thrown := 0
## 正抓著梯子（瞭望塔的掛梯）。貼著梯子往前推就會往上爬，往後拉往下，按跳躍放手。
var on_ladder := false

var _ladder_cd := 0.0
var _climb_acc := 0.0

var _reveal_t := 0.0
var _throw_cd := 0.0
## 按下投擲後，手揮到一半才真的出手
var _throw_wait := -1.0
var _throw_kind := ""

var _bandage_t := 0.0
var _exec_t := 0.0
var _exec_target: Enemy
var _exec_done := false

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
	elif event.is_action_pressed("bandage"):
		use_bandage()
	elif event.is_action_pressed("grenade"):
		throw_grenade()
	elif event.is_action_pressed("grenade_next"):
		next_grenade()
	elif event.is_action_pressed("interact"):
		try_execute()


## 正在包紮或處決：不能開槍、換彈、切槍
func busy() -> bool:
	return bandaging or executing


## 開槍的火光會讓玩家暴露一小段時間
func reveal(t: float) -> void:
	_reveal_t = maxf(_reveal_t, t)


## 敵人能不能在正常距離看到玩家。白天一定可以；夜裡要開著手電筒、剛開過槍，或站在燈光下。
func lit() -> bool:
	if not night:
		return true
	if weapons.torch_on() or _reveal_t > 0.0:
		return true
	return level != null and level.lit_at(global_position)


# ---------------------------------------------------------------- 投擲物

func grenade_count(kind: String) -> int:
	return int(grenades.get(kind, 0))


func grenade_total() -> int:
	var total := 0
	for k in Grenade.ORDER:
		total += grenade_count(k)
	return total


## 換下一種還有存量的投擲物
func next_grenade() -> void:
	var i := Grenade.ORDER.find(grenade_sel)
	for step in Grenade.ORDER.size():
		i = (i + 1) % Grenade.ORDER.size()
		if grenade_count(Grenade.ORDER[i]) > 0:
			if Grenade.ORDER[i] != grenade_sel:
				grenade_sel = Grenade.ORDER[i]
				Sfx.play("click", -8.0, 1.3)
			return


## 丟出目前選的投擲物。成功開始投擲回傳 true。
func throw_grenade() -> bool:
	if not alive or not input_enabled or busy() or _throw_cd > 0.0 or _throw_wait >= 0.0:
		return false
	if grenade_count(grenade_sel) <= 0:
		next_grenade()
		if grenade_count(grenade_sel) <= 0:
			return false
	_throw_kind = grenade_sel
	_throw_wait = 0.2
	_throw_cd = THROW_COOLDOWN
	weapons.throw_anim()
	Sfx.play("pin", -5.0)
	return true


func _update_throw(delta: float) -> void:
	_throw_cd = maxf(_throw_cd - delta, 0.0)
	if _throw_wait < 0.0:
		return
	_throw_wait -= delta
	if _throw_wait > 0.0:
		return
	_throw_wait = -1.0
	if not alive or grenade_count(_throw_kind) <= 0:
		return
	grenades[_throw_kind] = grenade_count(_throw_kind) - 1
	grenades_thrown += 1
	var aim := cam.global_basis
	var from := cam.global_position - aim.z * 0.45 + aim.x * 0.18 - aim.y * 0.12
	# 手不能伸進牆裡：前面太近有牆就從眼前出手
	var space := get_world_3d().direct_space_state
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, from, 1)).is_empty():
		from = cam.global_position - aim.y * 0.1
	var vel := -aim.z * THROW_SPEED + Vector3.UP * THROW_LIFT + Vector3(velocity.x, 0.0, velocity.z) * 0.6
	Grenade.throw(get_parent(), _throw_kind, from, vel, self)
	Sfx.play("swing", -9.0, 1.2)
	if grenade_count(grenade_sel) <= 0:
		next_grenade()


## 爆炸的震動（amount 0~1）
func shake(amount: float) -> void:
	if amount <= 0.0:
		return
	_roll += randf_range(-0.12, 0.12) * amount
	_land_dip = maxf(_land_dip, 0.1 * amount)


## 被閃光彈閃到：通知 HUD 把畫面閃白
func flashed(strength: float) -> void:
	if strength <= 0.03 or not alive:
		return
	blinded.emit(clampf(strength, 0.0, 1.0))
	Sfx.play("ring", -8.0 + strength * 6.0)


# ---------------------------------------------------------------- 繃帶

## 開始包紮。包紮期間不能開槍、移動變慢，受傷不會中斷；完成後回復生命。
func use_bandage() -> bool:
	if not alive or not input_enabled or busy() or bandages <= 0 or hp >= max_hp:
		return false
	weapons.interrupt()
	bandaging = true
	_bandage_t = 0.0
	Sfx.play("bandage", -4.0)
	return true


## 包紮進度 0~1；沒有在包紮時回傳 -1
func bandage_progress() -> float:
	return clampf(_bandage_t / BANDAGE_TIME, 0.0, 1.0) if bandaging else -1.0


func _update_bandage(delta: float) -> void:
	if not bandaging:
		return
	if not alive:
		bandaging = false
		return
	var before := _bandage_t
	_bandage_t += delta
	if before < BANDAGE_TIME * 0.5 and _bandage_t >= BANDAGE_TIME * 0.5:
		Sfx.play("bandage", -5.0, 1.15)
	if _bandage_t >= BANDAGE_TIME:
		bandaging = false
		bandages -= 1
		var was := hp
		hp = mini(hp + BANDAGE_HEAL, max_hp)
		health_changed.emit(hp)
		bandaged.emit(hp - was)
		Sfx.play("pickup", -6.0)


# ---------------------------------------------------------------- 處決

## 目前可以處決的敵人：就在面前、玩家在他背後、而且他還沒發現玩家。沒有就回傳 null。
func execute_target() -> Enemy:
	if not alive or not input_enabled or busy() or not is_on_floor():
		return null
	var look := -cam.global_basis.z
	var look_flat := Vector3(look.x, 0.0, look.z).normalized()
	var space := get_world_3d().direct_space_state
	var best: Enemy = null
	var best_d := EXEC_RANGE
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or not e.can_be_executed():
			continue
		var to := e.global_position - global_position
		if absf(to.y) > 1.0:
			continue
		to.y = 0.0
		var dist := to.length()
		if dist > best_d or dist < 0.2:
			continue
		var dir := to / dist
		# 玩家要面向敵人，而且站在敵人背後
		if look_flat.dot(dir) < 0.5 or not e.is_behind(global_position):
			continue
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, e.global_position + Vector3(0, 1.2, 0), 1)
		if not space.intersect_ray(q).is_empty():
			continue
		best = e
		best_d = dist
	return best


## 按下處決鍵。成功開始處決回傳 true。
func try_execute() -> bool:
	var e := execute_target()
	if e == null:
		return false
	executing = true
	_exec_t = 0.0
	_exec_done = false
	_exec_target = e
	velocity = Vector3.ZERO
	recoil_target = Vector2.ZERO
	recoil_current = Vector2.ZERO
	e.hold()
	weapons.begin_execution(EXEC_TIME)
	Sfx.play("swing", -8.0, 0.8)
	return true


func _update_execution(delta: float) -> void:
	_exec_t += delta
	var e := _exec_target
	var valid := e != null and is_instance_valid(e)
	if valid and not _exec_done:
		# 貼到敵人背後，視角對準後頸
		var want := e.global_position + e.global_basis.z * 0.8
		var k := 1.0 - exp(-14.0 * delta)
		global_position = global_position.lerp(Vector3(want.x, global_position.y, want.z), k)
		var to := e.global_position + Vector3(0, e.neck_y(), 0) - cam.global_position
		yaw = lerp_angle(yaw, atan2(-to.x, -to.z), k)
		pitch = lerpf(pitch, atan2(to.y, Vector2(to.x, to.z).length()), k)
	if _exec_t >= EXEC_KILL_AT and not _exec_done:
		_exec_done = true
		_land_dip = 0.06
		_roll += 0.05
		if valid:
			e.execute_kill(-global_basis.z)
			executed.emit(e)
	if _exec_t >= EXEC_TIME:
		executing = false
		_exec_target = null


## 轉動視角（弧度）。往下拉時會先抵銷尚未回正的後座力——這就是「壓槍」。
func add_look(dx: float, dy: float) -> void:
	if executing:
		return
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
	_reveal_t = maxf(_reveal_t - delta, 0.0)
	_update_bandage(delta)
	_update_throw(delta)
	if executing:
		_update_execution(delta)
		velocity = Vector3.ZERO
		return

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
	if bandaging:
		speed *= 0.5
	speed *= speed_scale

	var wish := Basis(Vector3.UP, yaw) * Vector3(iv.x, 0.0, iv.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	_ladder_cd = maxf(_ladder_cd - delta, 0.0)
	if _climb(wish, speed / RUN_SPEED, active, delta):
		return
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
		if not crouching:
			_make_noise(LAND_NOISE)
	_was_on_floor = on_floor

	# 腳步聲：跑步才有聲音，附近的敵人聽得到；靜步（Shift）與蹲下移動是安靜的
	if on_floor and hv.length() > STEP_SPEED:
		_step_acc += hv.length() * delta
		if _step_acc > 2.3:
			_step_acc = 0.0
			Sfx.play("step", -13.0, randf_range(0.9, 1.1))
			_make_noise(STEP_NOISE)

	# 掉出地圖的保險
	if global_position.y < -20.0:
		global_position = spawn_pos + Vector3(0, 1, 0)
		velocity = Vector3.ZERO


## 爬梯子。正抓著梯子時回傳 true（這一幀的移動已經處理完）。
## 規則：站在梯腳貼著梯子往前推就開始爬；人在半空中碰到梯子會自動抓住，不會摔下去；
## 往梯子的方向推是往上、往反方向是往下、不動就停在原地；爬到頂繼續推就踏上平台；按跳躍放手。
func _climb(wish: Vector3, speed_k: float, active: bool, delta: float) -> bool:
	on_ladder = false
	if level == null or not alive or _ladder_cd > 0.0:
		return false
	var lad := level.ladder_at(global_position)
	if lad.is_empty():
		return false
	var out: Vector3 = lad["out"]
	var lat: Vector3 = lad["lat"]
	var top: float = lad["top"]
	var rel: Vector3 = global_position - lad["pos"]
	var push := -wish.dot(out)
	if is_on_floor() and push < 0.3:
		return false
	# 站在平台上（腳已經踩在平台高度）往外走：先讓他正常走出去，離開平台邊緣後才會抓住梯子
	if is_on_floor() and global_position.y >= top - 0.08:
		return false
	on_ladder = true
	_set_crouch(false)
	if active and Input.is_action_just_pressed("jump"):
		# 放手：往外跳開
		on_ladder = false
		_ladder_cd = 0.45
		velocity = out * 3.2 + Vector3.UP * 2.0
		move_and_slide()
		return true
	var hv := lat * clampf(-rel.dot(lat) * 6.0, -2.0, 2.0)
	var vy := 0.0
	if push > 0.3:
		vy = CLIMB_SPEED * speed_k
	elif push < -0.3:
		vy = -CLIMB_SPEED * speed_k
	if global_position.y >= top - 0.03:
		# 到頂了：不再往上，繼續推就往平台上走
		global_position.y = minf(global_position.y, top)
		vy = minf(vy, 0.0)
		if push > 0.3:
			hv -= out * 3.0
	else:
		# 身體和梯子保持固定的距離（才不會卡進平台邊緣或從梯子底下鑽過去）
		hv += out * clampf((0.45 - rel.dot(out)) * 6.0, -2.0, 2.0)
		if vy > 0.0:
			vy = minf(vy, (top - global_position.y) / delta)
	velocity = Vector3(hv.x, vy, hv.z)
	move_and_slide()
	if absf(vy) > 0.1:
		_climb_acc += absf(vy) * delta
		if _climb_acc > 0.5:
			_climb_acc = 0.0
			Sfx.play("step", -15.0, randf_range(1.2, 1.4))
	_was_on_floor = true
	return true


## 站在梯腳、還沒開始爬（HUD 用來顯示提示）
func ladder_hint() -> bool:
	return alive and not on_ladder and level != null and is_on_floor() \
		and not level.ladder_at(global_position).is_empty() \
		and global_position.y < float(level.ladder_at(global_position)["top"]) - 0.5


## 目前的移動方式會不會發出腳步聲（HUD 顯示用）
func is_noisy() -> bool:
	return is_on_floor() and Vector2(velocity.x, velocity.z).length() > STEP_SPEED


func _make_noise(radius: float) -> void:
	if alive:
		get_tree().call_group("enemies", "hear_step", global_position, radius)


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
	if not alive or executing:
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
