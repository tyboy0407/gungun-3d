class_name Fx
extends RefCounted
## 視覺特效：彈道曳光、彈孔、擊中粉塵、血霧、槍口火光。

const MAX_HOLES := 70

static var root: Node3D

static var _box: BoxMesh
static var _tracer_mats: Dictionary = {}
static var _hole_mesh: QuadMesh
static var _hole_mat: StandardMaterial3D
static var _puff_mesh: QuadMesh
static var _fade: Gradient
static var _flash_mesh: QuadMesh
static var _flash_mat: StandardMaterial3D
static var _white_mat: StandardMaterial3D
static var _holes: Array[MeshInstance3D] = []
static var _hole_i := 0


static func reset(new_root: Node3D) -> void:
	root = new_root
	_holes.clear()
	_hole_i = 0
	if _box != null:
		return
	_box = BoxMesh.new()
	_box.size = Vector3.ONE

	var spot := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.03, 0.03, 0.03, 0.95))
	g.set_color(1, Color(0.1, 0.09, 0.08, 0.0))
	g.add_point(0.45, Color(0.05, 0.05, 0.05, 0.85))
	spot.gradient = g
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(1.0, 0.5)
	spot.width = 32
	spot.height = 32
	_hole_mesh = QuadMesh.new()
	_hole_mesh.size = Vector2(0.075, 0.075)
	_hole_mat = StandardMaterial3D.new()
	_hole_mat.albedo_texture = spot
	_hole_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hole_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hole_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_puff_mesh = QuadMesh.new()
	_puff_mesh.size = Vector2(1, 1)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.vertex_color_use_as_albedo = true
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.billboard_keep_scale = true
	_puff_mesh.material = pm
	_fade = Gradient.new()
	_fade.set_color(0, Color(1, 1, 1, 0.9))
	_fade.set_color(1, Color(1, 1, 1, 0.0))

	_flash_mesh = QuadMesh.new()
	_flash_mesh.size = Vector2(1, 1)
	_flash_mat = flash_material()
	_flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flash_mat.billboard_keep_scale = true


## 槍口火光用的加亮材質（第一人稱槍模也會用到）
static func flash_material() -> StandardMaterial3D:
	var tex := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.97, 0.85, 1.0))
	g.set_color(1, Color(1.0, 0.45, 0.05, 0.0))
	g.add_point(0.35, Color(1.0, 0.75, 0.3, 0.75))
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m


static func _ok() -> bool:
	return root != null and is_instance_valid(root) and root.is_inside_tree()


## 彈道曳光：一條很快變細消失的亮線
static func tracer(from: Vector3, to: Vector3, width := 0.012, color := Color(1.0, 0.9, 0.6)) -> void:
	if not _ok():
		return
	var d := to - from
	var length := d.length()
	if length < 0.6:
		return
	var key := color.to_html(false)
	var mat: StandardMaterial3D
	if _tracer_mats.has(key):
		mat = _tracer_mats[key]
	else:
		mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		_tracer_mats[key] = mat
	var mi := MeshInstance3D.new()
	mi.mesh = _box
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var dir := d / length
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(dir, up), from + d * 0.5)
	mi.scale = Vector3(width, width, length)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(0.0005, 0.0005, length), 0.085)
	tw.tween_callback(mi.queue_free)


## 子彈擊中場景：留下彈孔並噴出粉塵
static func impact(pos: Vector3, normal: Vector3, surf: String) -> void:
	if not _ok():
		return
	# 彈孔（環狀緩衝，超過上限就回收最舊的）
	var hole: MeshInstance3D
	if _holes.size() < MAX_HOLES:
		hole = MeshInstance3D.new()
		hole.mesh = _hole_mesh
		hole.material_override = _hole_mat
		hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(hole)
		_holes.append(hole)
	else:
		hole = _holes[_hole_i]
		_hole_i = (_hole_i + 1) % MAX_HOLES
	var up := Vector3.UP if absf(normal.y) < 0.98 else Vector3.RIGHT
	hole.global_transform = Transform3D(Basis.looking_at(-normal, up), pos + normal * 0.008)
	hole.rotate_object_local(Vector3.FORWARD, randf() * TAU)

	var color := Color(0.74, 0.66, 0.52)
	var speed := 2.6
	match surf:
		"wood":
			color = Color(0.62, 0.47, 0.3)
		"metal":
			color = Color(1.0, 0.85, 0.5)
			speed = 5.5
		"stone":
			color = Color(0.68, 0.66, 0.62)
	_burst(pos + normal * 0.03, normal, color, 7, speed, 0.45, Vector3(0, -5.0, 0), 0.03, 0.085)


static func blood(pos: Vector3, dir: Vector3) -> void:
	if not _ok():
		return
	_burst(pos, dir, Color(0.5, 0.03, 0.03), 8, 2.4, 0.4, Vector3(0, -7.0, 0), 0.025, 0.07)


static func _burst(pos: Vector3, dir: Vector3, color: Color, amount: int, speed: float,
		life: float, gravity: Vector3, size_min: float, size_max: float, spread := 38.0) -> void:
	var p := CPUParticles3D.new()
	p.mesh = _puff_mesh
	p.amount = amount
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = life
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = gravity
	p.scale_amount_min = size_min
	p.scale_amount_max = size_max
	p.color = color
	p.color_ramp = _fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	var tw := p.create_tween()
	tw.tween_interval(life + 0.3)
	tw.tween_callback(p.queue_free)


## 敵人槍口的火光
static func flash(pos: Vector3, size := 0.45) -> void:
	if not _ok():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _flash_mesh
	mi.material_override = _flash_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * size * randf_range(0.8, 1.2)
	var tw := mi.create_tween()
	tw.tween_interval(0.05)
	tw.tween_callback(mi.queue_free)

## 爆炸：火球、閃光、往外噴的火花與碎屑、一團黑煙
static func explosion(pos: Vector3) -> void:
	if not _ok():
		return
	var ball := MeshInstance3D.new()
	ball.mesh = _flash_mesh
	ball.material_override = _flash_mat
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ball)
	ball.global_position = pos + Vector3(0, 0.5, 0)
	ball.scale = Vector3.ONE * 2.0
	var tw := ball.create_tween()
	tw.tween_property(ball, "scale", Vector3.ONE * 7.5, 0.16)
	tw.tween_property(ball, "scale", Vector3.ONE * 0.1, 0.12)
	tw.tween_callback(ball.queue_free)
	_light(pos + Vector3(0, 0.8, 0), Color(1.0, 0.7, 0.35), 9.0, 18.0, 0.35)
	_burst(pos + Vector3(0, 0.2, 0), Vector3.UP, Color(1.0, 0.75, 0.3), 26, 15.0, 0.55, Vector3(0, -14.0, 0), 0.06, 0.16, 85.0)
	_burst(pos + Vector3(0, 0.2, 0), Vector3.UP, Color(0.3, 0.27, 0.22), 18, 8.0, 0.9, Vector3(0, -12.0, 0), 0.08, 0.2, 80.0)
	_burst(pos + Vector3(0, 0.6, 0), Vector3.UP, Color(0.16, 0.15, 0.14), 14, 3.2, 2.2, Vector3(0, 1.2, 0), 1.0, 2.4, 70.0)


## 閃光彈：一瞬間的強烈白光
static func flash_burst(pos: Vector3) -> void:
	if not _ok():
		return
	var ball := MeshInstance3D.new()
	ball.mesh = _flash_mesh
	ball.material_override = _white_flash()
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ball)
	ball.global_position = pos + Vector3(0, 0.3, 0)
	ball.scale = Vector3.ONE * 3.0
	var tw := ball.create_tween()
	tw.tween_property(ball, "scale", Vector3.ONE * 16.0, 0.08)
	tw.tween_property(ball, "scale", Vector3.ONE * 0.1, 0.22)
	tw.tween_callback(ball.queue_free)
	_light(pos + Vector3(0, 0.6, 0), Color(1, 1, 1), 16.0, 30.0, 0.3)
	_burst(pos + Vector3(0, 0.2, 0), Vector3.UP, Color(1, 1, 0.9), 16, 9.0, 0.35, Vector3(0, -9.0, 0), 0.04, 0.09, 85.0)


static func _white_flash() -> StandardMaterial3D:
	if _white_mat == null:
		_white_mat = flash_material()
		var tex: GradientTexture2D = _white_mat.albedo_texture
		tex.gradient.set_color(0, Color(1, 1, 1, 1))
		tex.gradient.set_color(1, Color(1, 1, 1, 0.85))
		tex.gradient.set_color(2, Color(0.8, 0.9, 1.0, 0.0))
		_white_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_white_mat.billboard_keep_scale = true
	return _white_mat


## 一盞很快熄掉的燈（爆炸、閃光彈照亮周圍）
static func _light(pos: Vector3, color: Color, energy: float, reach: float, life: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	root.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, life)
	tw.tween_callback(l.queue_free)
