class_name Pickup
extends Area3D
## 敵人掉落的補給：ammo 彈藥箱、med 醫療包、food 糧食。走過去就會撿起來。

signal collected(kind: String)

var kind := "ammo"
var _t := 0.0
var _check := 0.0
var _mesh: Node3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	monitorable = false
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.9
	cs.shape = sh
	add_child(cs)

	_mesh = Node3D.new()
	add_child(_mesh)
	if kind == "med":
		_part(Vector3(0.4, 0.26, 0.3), Vector3.ZERO, Color(0.88, 0.88, 0.85))
		_part(Vector3(0.24, 0.07, 0.31), Vector3.ZERO, Color(0.75, 0.1, 0.1))
		_part(Vector3(0.07, 0.2, 0.31), Vector3.ZERO, Color(0.75, 0.1, 0.1))
	elif kind == "food":
		_part(Vector3(0.36, 0.3, 0.26), Vector3.ZERO, Color(0.78, 0.68, 0.45))
		_part(Vector3(0.37, 0.07, 0.27), Vector3(0, 0.02, 0), Color(0.45, 0.3, 0.15))
		_part(Vector3(0.14, 0.06, 0.14), Vector3(0, 0.17, 0), Color(0.62, 0.52, 0.32))
	else:
		_part(Vector3(0.44, 0.24, 0.26), Vector3.ZERO, Color(0.3, 0.34, 0.2))
		_part(Vector3(0.45, 0.05, 0.27), Vector3(0, 0.04, 0), Color(0.8, 0.65, 0.15))
		_part(Vector3(0.2, 0.03, 0.05), Vector3(0, 0.14, 0), Color(0.12, 0.12, 0.12))


func _part(size: Vector3, pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.7
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.25
	mi.material_override = m
	mi.position = pos
	_mesh.add_child(mi)


func _process(delta: float) -> void:
	_t += delta
	_mesh.rotation.y = _t * 1.6
	_mesh.position.y = sin(_t * 2.6) * 0.07


func _physics_process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.15
	for b in get_overlapping_bodies():
		var p := b as Player
		if p == null or not p.alive:
			continue
		var used := false
		if kind == "med":
			used = p.heal(30)
		elif kind == "food":
			Campaign.add_food(Campaign.FOOD_PICKUP)
			used = true
		else:
			used = p.weapons.add_ammo()
		if used:
			Sfx.play("pickup", -4.0)
			collected.emit(kind)
			queue_free()
			return
