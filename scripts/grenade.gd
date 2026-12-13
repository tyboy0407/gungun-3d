class_name Grenade
extends RigidBody3D
## 投擲物：手榴彈（frag）、閃光彈（flash）、煙霧彈（smoke）。丟出去後會彈跳，引信燒完就生效。
## 玩家和少數敵人都會丟手榴彈；閃光彈與煙霧彈只有玩家有。
## 碰撞層：5 = grenade，只會撞到場景（layer 1）。
##
## 想調整威力改 KINDS：
##   fuse    丟出去到生效的秒數
##   radius  影響半徑（公尺）
##   手榴彈：dmg 中心傷害、inner 這個距離內吃滿傷害、player_dmg 對玩家的中心傷害
##   閃光彈：blind 最近距離時致盲的秒數
##   煙霧彈：life 煙霧持續的秒數

const KINDS := {
	"frag": {"name": "手榴彈", "short": "雷", "fuse": 2.6, "radius": 7.0, "inner": 2.5, "dmg": 220.0,
		"player_dmg": 85.0, "color": Color(0.24, 0.3, 0.18)},
	"flash": {"name": "閃光彈", "short": "閃", "fuse": 1.7, "radius": 16.0, "blind": 5.0,
		"color": Color(0.62, 0.64, 0.66)},
	"smoke": {"name": "煙霧彈", "short": "煙", "fuse": 1.5, "radius": 5.0, "life": 16.0,
		"color": Color(0.36, 0.4, 0.44)},
}
const ORDER: Array[String] = ["frag", "flash", "smoke"]

## 場上還沒爆的投擲物（HUD 用來警告玩家附近有手榴彈）
static var live: Array[Grenade] = []
## 場上的煙霧：[{"pos": 中心, "r": 目前半徑}]。敵人的視線穿過煙霧就看不到玩家。
static var smokes: Array[Dictionary] = []

var kind := "frag"
var from_enemy := false
var fuse := 2.6
var player: Player

var _t := 0.0
var _beep := 0.0
var _led: MeshInstance3D
var _done := false


static func reset() -> void:
	live.clear()
	smokes.clear()


## 丟出一顆投擲物。fuse_override > 0 時用指定的引信時間（敵人丟的會多留一點反應時間）。
static func throw(parent: Node, p_kind: String, pos: Vector3, vel: Vector3, p_player: Player,
		p_from_enemy := false, fuse_override := -1.0) -> Grenade:
	var g := Grenade.new()
	g.kind = p_kind if KINDS.has(p_kind) else "frag"
	g.player = p_player
	g.from_enemy = p_from_enemy
	g.fuse = fuse_override if fuse_override > 0.0 else float(KINDS[g.kind]["fuse"])
	parent.add_child(g)
	g.global_position = pos
	g.linear_velocity = vel
	g.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
	return g


## 兩點之間的視線有沒有被煙霧擋住
static func smoke_blocks(a: Vector3, b: Vector3) -> bool:
	for s in smokes:
		var c: Vector3 = s["pos"]
		var r: float = s["r"]
		if r < 1.0:
			continue
		var ab := b - a
		var k := clampf((c - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		if (a + ab * k).distance_to(c) < r * 0.85:
			return true
	return false


func _init() -> void:
	collision_layer = 16
	collision_mask = 1
	mass = 0.4
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 2
	linear_damp = 0.15
	angular_damp = 1.2
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.32
	pm.friction = 0.9
	physics_material_override = pm
	var shape := SphereShape3D.new()
	shape.radius = 0.07
	var cs := CollisionShape3D.new()
	cs.shape = shape
	add_child(cs)


func _ready() -> void:
	live.append(self)
	var cfg: Dictionary = KINDS[kind]
	var body := MeshInstance3D.new()
	if kind == "frag":
		var sm := SphereMesh.new()
		sm.radius = 0.06
		sm.height = 0.14
		sm.radial_segments = 10
		sm.rings = 5
		body.mesh = sm
	else:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.045
		cm.bottom_radius = 0.045
		cm.height = 0.15
		cm.radial_segments = 10
		body.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = cfg["color"]
	m.roughness = 0.6
	m.metallic = 0.3
	body.material_override = m
	add_child(body)
	var cap := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.035, 0.035, 0.035)
	cap.mesh = bm
	cap.material_override = GunBuilder.mat("metal")
	cap.position.y = 0.085
	add_child(cap)
	if kind == "frag":
		# 快爆炸時會閃的紅燈，讓人看得到它在哪裡
		_led = MeshInstance3D.new()
		var lm := SphereMesh.new()
		lm.radius = 0.028
		lm.height = 0.056
		_led.mesh = lm
		var red := StandardMaterial3D.new()
		red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		red.albedo_color = Color(1.0, 0.15, 0.1)
		_led.material_override = red
		_led.position.y = 0.12
		add_child(_led)
	body_entered.connect(_on_bounce)


func _exit_tree() -> void:
	live.erase(self)


func _on_bounce(_body: Node) -> void:
	if linear_velocity.length() > 1.2:
		Sfx.play_at("bounce", global_position, -6.0, randf_range(0.9, 1.15))


func _physics_process(delta: float) -> void:
	if _done:
		return
	_t += delta
	if _led != null:
		# 越接近爆炸閃得越快，同時發出嗶嗶聲
		var left := maxf(fuse - _t, 0.0)
		var period := clampf(left * 0.22, 0.08, 0.45)
		_beep -= delta
		if _beep <= 0.0:
			_beep = period
			_led.visible = not _led.visible
			if _led.visible:
				Sfx.play_at("beep", global_position, 0.0, 1.0 + (1.0 - clampf(left / fuse, 0.0, 1.0)) * 0.5)
	if _t >= fuse:
		_done = true
		_detonate()
	elif global_position.y < -30.0:
		queue_free()


func _detonate() -> void:
	var pos := global_position
	match kind:
		"flash":
			_flash(pos)
		"smoke":
			var cloud := SmokeCloud.new()
			cloud.radius = float(KINDS["smoke"]["radius"])
			cloud.life = float(KINDS["smoke"]["life"])
			cloud.night = player != null and is_instance_valid(player) and player.night
			cloud.position = pos
			get_parent().add_child(cloud)
			cloud.global_position = pos
			Sfx.play_at("hiss", pos, 2.0)
		_:
			_explode(pos)
	queue_free()


## 中間有沒有牆擋著
func _wall(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()


func _explode(pos: Vector3) -> void:
	var cfg: Dictionary = KINDS["frag"]
	var radius: float = cfg["radius"]
	var inner: float = cfg["inner"]
	var space := get_world_3d().direct_space_state
	var src := pos + Vector3(0, 0.35, 0)
	Fx.explosion(pos)
	Sfx.play_at("explosion", pos, 6.0, randf_range(0.92, 1.05))
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		# 敵人丟的手榴彈不會炸到自己人（不然玩家會平白拿到擊殺）
		if e == null or from_enemy:
			continue
		var chest := e.global_position + Vector3(0, 1.1, 0)
		var d := src.distance_to(chest)
		if d > radius:
			continue
		# 隔著牆：只有貼得很近才會被震到
		var k := 1.0 - clampf((d - inner) / (radius - inner), 0.0, 1.0)
		if _wall(space, src, chest) and _wall(space, src, e.global_position + Vector3(0, 0.3, 0)):
			if d > inner:
				continue
			k *= 0.3
		e.take_hit(float(cfg["dmg"]) * k, "body", (chest - src).normalized(),
			player.global_position if _valid_player() else pos, "grenade")
	# 裝甲車：炸得到輪胎和車頂的機槍手（敵人丟的不算）
	if not from_enemy:
		for v in get_tree().get_nodes_in_group("vehicles"):
			var car := v as ArmoredCar
			if car != null:
				car.blast(src, radius, float(cfg["dmg"]))
	if _valid_player() and player.alive:
		var body := player.global_position + Vector3(0, 0.9, 0)
		var pd := src.distance_to(body)
		if pd < radius:
			var pk := 1.0 - clampf((pd - 1.5) / (radius - 1.5), 0.0, 1.0)
			if _wall(space, src, body) and _wall(space, src, player.global_position + Vector3(0, 0.3, 0)):
				pk *= 0.15 if pd < inner else 0.0
			if pk > 0.02:
				player.take_damage(float(cfg["player_dmg"]) * pk, pos)
		player.shake(clampf(1.0 - pd / 22.0, 0.0, 1.0))
	get_tree().call_group("enemies", "hear_noise", pos, 45.0)


func _flash(pos: Vector3) -> void:
	var cfg: Dictionary = KINDS["flash"]
	var radius: float = cfg["radius"]
	var space := get_world_3d().direct_space_state
	var src := pos + Vector3(0, 0.4, 0)
	Fx.flash_burst(pos)
	Sfx.play_at("flashbang", pos, 6.0)
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null:
			continue
		var eye := e.global_position + Vector3(0, 1.6, 0)
		var d := src.distance_to(eye)
		if d > radius or _wall(space, src, eye):
			continue
		# 背對閃光的人只會被閃一下
		var facing := (-e.global_basis.z).angle_to((src - eye).normalized()) < deg_to_rad(100.0)
		var t := lerpf(float(cfg["blind"]), 1.6, d / radius) * (1.0 if facing else 0.45)
		e.blind(t, pos)
	if _valid_player() and player.alive:
		var eye_p := player.cam.global_position
		var pd := src.distance_to(eye_p)
		if pd < radius + 4.0 and not _wall(space, src, eye_p):
			var ang := (-player.cam.global_basis.z).angle_to((src - eye_p).normalized())
			var f := 1.0 if ang < deg_to_rad(65.0) else (0.5 if ang < deg_to_rad(110.0) else 0.22)
			player.flashed((1.0 - pd / (radius + 4.0)) * f)
	get_tree().call_group("enemies", "hear_noise", pos, 32.0)


func _valid_player() -> bool:
	return player != null and is_instance_valid(player)
