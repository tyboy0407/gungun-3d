class_name Helicopter
extends Node3D
## 突襲事件的直升機：從地圖外飛進來，在空降點上空懸停、放下兩條繩索，
## 讓增援的敵人一個接一個垂降到地面，全部下去之後收繩飛走。
## 直升機本身沒有碰撞也打不下來；垂降中的敵人可以被打中。
##
## 想調整：懸停高度 HOVER_H、飛進來／飛走的秒數 FLY_IN / FLY_OUT、每個人垂降的間隔 DROP_GAP。

enum Phase { IN, HOVER, OUT }

const HOVER_H := 15.0
const FLY_IN := 7.5
const FLY_OUT := 8.0
const DROP_GAP := 0.85
const START_DIST := 190.0
const START_H := 42.0
## 兩條繩索離機身中心的距離
const ROPE_SIDE := 1.5

var game: Game
## 空降點（地面）
var drop_pos := Vector3.ZERO
## 要放下來的人數
var count := 6
## 飛進來的方向（水平單位向量，從起點指向空降點）
var dir := Vector3.FORWARD

var phase: Phase = Phase.IN
var dropped := 0

var _t := 0.0
var _from := Vector3.ZERO
var _hover := Vector3.ZERO
var _drop_t := 1.6
var _leave_t := 0.0
var _rotor: Node3D
var _tail_rotor: Node3D
var _ropes: Array[MeshInstance3D] = []
var _rope_len := 0.0
var _audio: AudioStreamPlayer3D
var _body: Node3D
var _night := false


func _ready() -> void:
	add_to_group("heli")
	_hover = drop_pos + Vector3(0, HOVER_H, 0)
	_from = _hover - dir * START_DIST + Vector3(0, START_H - HOVER_H, 0)
	global_position = _from
	rotation.y = atan2(-dir.x, -dir.z)
	_night = game != null and is_instance_valid(game) and game.level.is_night()
	_build()
	_audio = AudioStreamPlayer3D.new()
	_audio.stream = Sfx.stream("heli")
	_audio.unit_size = 38.0
	_audio.max_distance = 420.0
	_audio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_audio.volume_db = 4.0
	add_child(_audio)
	_audio.play()


func _mat(c: Color, metallic := 0.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.7
	m.metallic = metallic
	if _night:
		# 夜裡機身帶一點微光，不然整架融進夜空裡完全看不到
		m.emission_enabled = true
		m.emission = Color(0.5, 0.56, 0.62) * (0.18 + c.v * 0.5)
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi


## 機頭朝 -Z
func _build() -> void:
	_body = Node3D.new()
	add_child(_body)
	var hull := _mat(Color(0.2, 0.24, 0.19))
	var dark := _mat(Color(0.09, 0.1, 0.1), 0.4)
	var glass := _mat(Color(0.12, 0.2, 0.26), 0.6)
	glass.roughness = 0.2
	# 機身、機鼻、座艙玻璃
	_box(_body, Vector3(2.5, 2.3, 6.2), Vector3(0, 0, 0), hull)
	_box(_body, Vector3(2.2, 1.5, 1.8), Vector3(0, -0.3, -3.6), hull, Vector3(-12, 0, 0))
	_box(_body, Vector3(2.1, 1.1, 1.5), Vector3(0, 0.55, -3.3), glass, Vector3(28, 0, 0))
	# 兩側敞開的艙門（深色）
	_box(_body, Vector3(0.06, 1.5, 2.4), Vector3(-1.26, -0.1, 0.2), dark)
	_box(_body, Vector3(0.06, 1.5, 2.4), Vector3(1.26, -0.1, 0.2), dark)
	# 引擎艙與主旋翼軸
	_box(_body, Vector3(1.8, 0.8, 3.4), Vector3(0, 1.5, 0.4), hull)
	_box(_body, Vector3(0.3, 0.7, 0.3), Vector3(0, 2.2, 0), dark)
	# 尾桁、垂直尾翼、水平安定面
	_box(_body, Vector3(0.6, 0.7, 6.4), Vector3(0, 0.5, 6.0), hull)
	_box(_body, Vector3(0.16, 2.2, 1.3), Vector3(0, 1.5, 9.0), hull, Vector3(-22, 0, 0))
	_box(_body, Vector3(2.6, 0.1, 0.8), Vector3(0, 0.7, 8.2), hull)
	# 起落橇
	for sx in [-1.2, 1.2]:
		_box(_body, Vector3(0.12, 0.12, 4.6), Vector3(sx, -1.75, -0.2), dark)
		_box(_body, Vector3(0.1, 0.7, 0.1), Vector3(sx, -1.4, -1.6), dark)
		_box(_body, Vector3(0.1, 0.7, 0.1), Vector3(sx, -1.4, 1.2), dark)
	# 垂降用的吊臂（繩索從這裡放下去）
	for sx in [-ROPE_SIDE, ROPE_SIDE]:
		_box(_body, Vector3(absf(sx) - 0.9, 0.1, 0.1), Vector3(sx * 0.8, 1.0, 0.2), dark)
	# 主旋翼：轉得很快，用兩片半透明的大圓盤感覺 + 兩根槳葉
	_rotor = Node3D.new()
	_rotor.position = Vector3(0, 2.6, 0)
	_body.add_child(_rotor)
	_box(_rotor, Vector3(13.0, 0.06, 0.42), Vector3.ZERO, dark)
	_box(_rotor, Vector3(0.42, 0.06, 13.0), Vector3.ZERO, dark)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 6.5
	cm.bottom_radius = 6.5
	cm.height = 0.02
	cm.radial_segments = 24
	disc.mesh = cm
	var blur := StandardMaterial3D.new()
	blur.albedo_color = Color(0.05, 0.05, 0.05, 0.16)
	blur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blur.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blur.cull_mode = BaseMaterial3D.CULL_DISABLED
	disc.material_override = blur
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rotor.add_child(disc)
	# 尾旋翼
	_tail_rotor = Node3D.new()
	_tail_rotor.position = Vector3(0.22, 1.9, 9.2)
	_body.add_child(_tail_rotor)
	_box(_tail_rotor, Vector3(0.05, 2.2, 0.2), Vector3.ZERO, dark)
	_box(_tail_rotor, Vector3(0.05, 0.2, 2.2), Vector3.ZERO, dark)
	# 繩索：一開始收著
	var rope_mat := _mat(Color(0.07, 0.07, 0.06), 0.0)
	for sx in [-ROPE_SIDE, ROPE_SIDE]:
		var rope := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.06, 1.0, 0.06)
		rope.mesh = bm
		rope.material_override = rope_mat
		rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rope.position = Vector3(sx, 1.0, 0.2)
		rope.visible = false
		add_child(rope)
		_ropes.append(rope)
	# 夜裡看得到的航行燈
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.25, 0.2)
	lamp.light_energy = 1.2
	lamp.omni_range = 9.0
	lamp.position = Vector3(0, -1.4, 0)
	add_child(lamp)
	# 夜裡打開探照燈照著空降點（也讓玩家看得到直升機和垂降的人）
	if _night:
		# 看得見的光柱（半透明圓錐），不受場景燈光數量上限影響
		var beam := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.25
		cone.bottom_radius = 5.5
		cone.height = HOVER_H - 1.5
		cone.radial_segments = 20
		cone.cap_top = false
		cone.cap_bottom = false
		beam.mesh = cone
		var bm2 := StandardMaterial3D.new()
		bm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm2.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		bm2.cull_mode = BaseMaterial3D.CULL_DISABLED
		bm2.albedo_color = Color(0.8, 0.88, 1.0, 0.07)
		beam.material_override = bm2
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.position = Vector3(0, -1.5 - cone.height * 0.5, 0)
		add_child(beam)
		var spot := SpotLight3D.new()
		spot.light_color = Color(0.92, 0.95, 1.0)
		spot.light_energy = 3.2
		spot.spot_range = HOVER_H + 14.0
		spot.spot_angle = 24.0
		spot.spot_attenuation = 0.6
		spot.shadow_enabled = false
		spot.position = Vector3(0, -1.5, -0.6)
		spot.rotation_degrees = Vector3(-90, 0, 0)
		add_child(spot)
		# 機身上的白色閃燈
		var strobe := _box(_body, Vector3(0.18, 0.12, 0.18), Vector3(0, -1.2, -1.2), _mat(Color(1, 1, 1)))
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = Color(1.0, 0.96, 0.85)
		strobe.material_override = glow


func _process(delta: float) -> void:
	_t += delta
	_rotor.rotation.y += delta * 26.0
	_tail_rotor.rotation.x += delta * 40.0
	match phase:
		Phase.IN:
			var k := clampf(_t / FLY_IN, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - k, 2.4)
			global_position = _from.lerp(_hover, e)
			# 飛行時機頭往下壓，快到時拉平
			_body.rotation.x = -0.26 * (1.0 - k) * (1.0 - k) - 0.03
			if k >= 1.0:
				phase = Phase.HOVER
				_t = 0.0
		Phase.HOVER:
			global_position = _hover + Vector3(sin(_t * 0.9) * 0.25, sin(_t * 1.3) * 0.18, cos(_t * 0.7) * 0.25)
			_body.rotation.x = sin(_t * 1.1) * 0.02
			_body.rotation.z = sin(_t * 0.8) * 0.025
			var all_out := dropped >= count
			# 繩索放下去；全部的人都下去之後收回來
			var want := 0.0 if all_out and _leave_t > 2.2 else HOVER_H - 0.6
			_rope_len = move_toward(_rope_len, want, delta * 14.0)
			_update_ropes()
			if not all_out:
				_drop_t -= delta
				if _drop_t <= 0.0 and _rope_len > HOVER_H - 2.0:
					_drop_t = DROP_GAP
					_drop_one()
			else:
				_leave_t += delta
				if _leave_t > 3.4:
					phase = Phase.OUT
					_t = 0.0
		Phase.OUT:
			var k2 := clampf(_t / FLY_OUT, 0.0, 1.0)
			var e2 := k2 * k2
			global_position = _hover + dir * START_DIST * e2 + Vector3(0, (START_H - HOVER_H) * e2, 0)
			_body.rotation.x = -0.24 * minf(k2 * 3.0, 1.0)
			_body.rotation.z = 0.0
			_audio.volume_db = lerpf(4.0, -18.0, k2)
			if k2 >= 1.0:
				queue_free()


func _update_ropes() -> void:
	for rope in _ropes:
		rope.visible = _rope_len > 0.1
		rope.scale.y = maxf(_rope_len, 0.01)
		rope.position.y = 1.0 - _rope_len * 0.5


## 放一個人下去：兩條繩索輪流，落點在繩索正下方稍微錯開
func _drop_one() -> void:
	if game == null or not is_instance_valid(game):
		dropped = count
		return
	var side := -ROPE_SIDE if dropped % 2 == 0 else ROPE_SIDE
	var right := global_basis.x
	var ang := dropped * 2.4
	var foot := drop_pos + right * side + Vector3(cos(ang), 0, sin(ang)) * 0.7
	var start := Vector3(foot.x, global_position.y - 1.6, foot.z)
	var kind := "shotgun" if dropped % 3 == 2 else "rifle"
	game.spawn_raider(kind, start, drop_pos.y + 0.1)
	dropped += 1
