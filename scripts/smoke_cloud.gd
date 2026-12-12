class_name SmokeCloud
extends Node3D
## 煙霧彈放出來的一團煙：幾秒內擴散到最大，持續一陣子後散掉。
## 煙是一堆永遠面向鏡頭的半透明圓片；同時在 Grenade.smokes 登記一顆球，敵人的視線穿過它就看不到玩家。

const PUFFS := 16

static var _mesh: QuadMesh
static var _mats: Dictionary = {}

var radius := 5.0
var life := 16.0
var night := false

var _t := 0.0
var _entry: Dictionary = {}
var _puffs: Array[MeshInstance3D] = []
var _offsets: Array[Vector3] = []
var _mat: StandardMaterial3D
var _base_alpha := 1.0


static func _material(dark: bool) -> StandardMaterial3D:
	if _mats.has(dark):
		return _mats[dark]
	var tex := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.8))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.55, Color(1, 1, 1, 0.55))
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	# 夜裡的煙是暗的，不然會像一團發光的雲
	m.albedo_color = Color(0.2, 0.21, 0.24) if dark else Color(0.78, 0.78, 0.76)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[dark] = m
	return m


func _ready() -> void:
	if _mesh == null:
		_mesh = QuadMesh.new()
		_mesh.size = Vector2(1, 1)
	_entry = {"pos": global_position + Vector3(0, 1.2, 0), "r": 0.0}
	Grenade.smokes.append(_entry)
	# 每團煙用自己的材質，才能各自淡入淡出
	_mat = _material(night).duplicate()
	_base_alpha = _mat.albedo_color.a
	for i in PUFFS:
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_puffs.append(mi)
		# 第一片在正中央，其餘散在半球裡
		var dir := Vector3(randf_range(-1, 1), randf_range(0.0, 0.75), randf_range(-1, 1))
		_offsets.append(Vector3.ZERO if i == 0 else dir.normalized() * randf_range(0.25, 0.8))


func _exit_tree() -> void:
	Grenade.smokes.erase(_entry)


func _process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
		return
	# 2.5 秒擴散到最大，最後 3 秒散掉
	var grow := smoothstep(0.0, 2.5, _t)
	var fade := 1.0 - smoothstep(life - 3.0, life, _t)
	var r := radius * grow
	# 位置每幀更新：這個節點是先加進場景、之後才被移到落點的
	_entry["pos"] = global_position + Vector3(0, 1.2, 0)
	_entry["r"] = r * (1.0 if fade > 0.5 else 0.0)
	for i in _puffs.size():
		var mi := _puffs[i]
		var off := _offsets[i]
		mi.position = Vector3(off.x * r, 0.9 + off.y * r * 0.7 + sin(_t * 0.5 + i) * 0.15, off.z * r)
		var s := (2.2 + r * 0.75) * (1.0 + 0.08 * sin(_t * 0.7 + i * 1.7))
		mi.scale = Vector3(s, s, s)
	_mat.albedo_color.a = _base_alpha * fade * minf(grow * 2.0, 1.0)
