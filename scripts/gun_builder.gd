class_name GunBuilder
extends RefCounted
## 以基本幾何體組出四把槍與小刀的模型（槍口朝 -Z，原點在握把上方）。
## 第一人稱視角與敵人手上拿的槍共用同一套模型。
## 之後想換成正式模型：讓 build() 改為載入 .glb 場景，並保留名為 "Muzzle" 的節點即可。

static var _mats: Dictionary = {}
static var _vm := false


static func mat(n: String) -> StandardMaterial3D:
	if _mats.has(n):
		return _mats[n]
	var m := StandardMaterial3D.new()
	match n:
		"metal":
			m.albedo_color = Color(0.2, 0.2, 0.21)
			m.metallic = 0.3
			m.roughness = 0.5
		"poly":
			m.albedo_color = Color(0.115, 0.115, 0.12)
			m.roughness = 0.72
		"wood":
			m.albedo_color = Color(0.37, 0.23, 0.12)
			m.roughness = 0.62
		"olive":
			m.albedo_color = Color(0.27, 0.3, 0.2)
			m.roughness = 0.8
		"tan":
			m.albedo_color = Color(0.5, 0.42, 0.3)
			m.roughness = 0.8
		"glove":
			m.albedo_color = Color(0.16, 0.15, 0.14)
			m.roughness = 0.9
		"sleeve":
			m.albedo_color = Color(0.42, 0.44, 0.31)
			m.roughness = 0.95
		"lens":
			m.albedo_color = Color(0.08, 0.2, 0.32)
			m.metallic = 0.9
			m.roughness = 0.1
		"blade":
			m.albedo_color = Color(0.74, 0.76, 0.78)
			m.metallic = 0.75
			m.roughness = 0.28
		"cloth":
			m.albedo_color = Color(0.9, 0.88, 0.8)
			m.roughness = 0.95
		"torch_on":
			m.albedo_color = Color(1.0, 0.97, 0.82)
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats[n] = m
	return m


## 槍上的手電筒要裝在哪裡（槍的座標系；鏡片朝 -Z）
const TORCH_POS := {
	"pistol": Vector3(0, -0.02, -0.085),
	"rifle": Vector3(-0.038, 0.04, -0.42),
	"shotgun": Vector3(-0.03, 0.045, -0.52),
	"sniper": Vector3(-0.032, 0.046, -0.3),
}


## 在槍上加一支手電筒。回傳鏡片（開燈時換成發亮的材質）；節點 "Torch" 是燈頭的位置。
static func add_torch(root: Node3D, id: String, viewmodel: bool) -> MeshInstance3D:
	_vm = viewmodel
	var pos: Vector3 = TORCH_POS.get(id, Vector3(-0.03, 0.04, -0.4))
	var small := id == "pistol"
	var radius := 0.011 if small else 0.014
	var length := 0.06 if small else 0.1
	var t := Node3D.new()
	t.name = "Torch"
	t.position = pos + Vector3(0, 0, -length * 0.5)
	root.add_child(t)
	_cyl(root, radius, length, pos, "poly")                                          # 燈身
	_cyl(root, radius * 1.25, length * 0.3, pos + Vector3(0, 0, -length * 0.4), "metal")   # 燈頭
	if not small:
		_box(root, Vector3(0.018, 0.02, 0.03), pos + Vector3(0.016, 0, 0.01), "metal")      # 夾具
	return _cyl(root, radius * 1.05, 0.004, pos + Vector3(0, 0, -length * 0.56), "lens")


## 開關手電筒時換鏡片的材質
static func set_torch_lens(lens: MeshInstance3D, on: bool) -> void:
	if lens != null:
		lens.material_override = mat("torch_on" if on else "lens")


static func build(id: String, viewmodel: bool) -> Node3D:
	_vm = viewmodel
	var root := Node3D.new()
	root.name = id
	match id:
		"pistol":
			_pistol(root)
		"rifle":
			_rifle(root)
		"sniper":
			_sniper(root)
		"knife":
			_knife(root)
		"grab":
			_grab(root)
		"bandage":
			_bandage(root)
		_:
			_shotgun(root)
	return root


# ---------------------------------------------------------------- 零件工具

static func _add(p: Node3D, mesh: Mesh, pos: Vector3, m: String, rot_deg: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat(m)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if _vm:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi


static func _box(p: Node3D, size: Vector3, pos: Vector3, m: String, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _add(p, bm, pos, m, rot_deg)


## 沿 Z 軸（槍管方向）的圓柱
static func _cyl(p: Node3D, radius: float, length: float, pos: Vector3, m: String, rot_deg := Vector3(90, 0, 0)) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = length
	cm.radial_segments = 10
	cm.rings = 1
	return _add(p, cm, pos, m, rot_deg)


static func _muzzle(p: Node3D, pos: Vector3) -> void:
	var mk := Marker3D.new()
	mk.name = "Muzzle"
	mk.position = pos
	p.add_child(mk)


## 第一人稱的手臂：手套 + 往畫面外延伸的前臂
static func _arm(p: Node3D, hand: Vector3, elbow: Vector3) -> void:
	if not _vm:
		return
	var dir := elbow - hand
	var length := dir.length()
	var pivot := Node3D.new()
	pivot.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), hand)
	p.add_child(pivot)
	_box(pivot, Vector3(0.078, 0.09, 0.11), Vector3(0, 0, -0.01), "glove")
	_box(pivot, Vector3(0.068, 0.07, length), Vector3(0, 0, -length * 0.5 - 0.05), "sleeve")


# ---------------------------------------------------------------- 手槍

static func _pistol(g: Node3D) -> void:
	_box(g, Vector3(0.03, 0.036, 0.19), Vector3(0, 0.03, -0.04), "metal")            # 滑套
	_box(g, Vector3(0.028, 0.022, 0.15), Vector3(0, 0.004, -0.03), "poly")           # 槍身
	_box(g, Vector3(0.029, 0.105, 0.046), Vector3(0, -0.052, 0.036), "poly", Vector3(-14, 0, 0))  # 握把
	_box(g, Vector3(0.018, 0.007, 0.055), Vector3(0, -0.026, -0.022), "poly")        # 扳機護弓
	_box(g, Vector3(0.018, 0.02, 0.006), Vector3(0, -0.015, -0.049), "poly")
	_cyl(g, 0.0075, 0.012, Vector3(0, 0.031, -0.14), "poly")                         # 槍口
	_box(g, Vector3(0.006, 0.008, 0.008), Vector3(0, 0.052, -0.125), "poly")         # 準星
	_box(g, Vector3(0.016, 0.008, 0.008), Vector3(0, 0.052, 0.045), "poly")          # 照門
	_muzzle(g, Vector3(0, 0.031, -0.15))
	_arm(g, Vector3(0.0, -0.055, 0.04), Vector3(0.13, -0.2, 0.42))
	_arm(g, Vector3(-0.035, -0.072, 0.03), Vector3(-0.3, -0.22, 0.32))


# ---------------------------------------------------------------- 小刀、處決與包紮用的手

static func _knife(g: Node3D) -> void:
	_box(g, Vector3(0.008, 0.046, 0.24), Vector3(0, 0.016, -0.17), "blade")           # 刀身
	_box(g, Vector3(0.008, 0.028, 0.07), Vector3(0, 0.006, -0.31), "blade", Vector3(-20, 0, 0))  # 刀尖
	_box(g, Vector3(0.05, 0.062, 0.014), Vector3(0, 0.01, -0.044), "metal")           # 護手
	_box(g, Vector3(0.03, 0.038, 0.12), Vector3(0, 0.004, 0.022), "poly")             # 握柄
	_muzzle(g, Vector3(0, 0.016, -0.33))
	_arm(g, Vector3(0.0, -0.03, 0.05), Vector3(0.1, -0.2, 0.45))


## 處決時伸出去壓制敵人的左手
static func _grab(g: Node3D) -> void:
	_arm(g, Vector3.ZERO, Vector3(-0.2, -0.16, 0.5))


## 包紮：兩隻手與一捲繃帶
static func _bandage(g: Node3D) -> void:
	_cyl(g, 0.03, 0.05, Vector3(0.03, 0.0, -0.02), "cloth", Vector3(0, 0, 90))
	_box(g, Vector3(0.05, 0.004, 0.16), Vector3(-0.03, -0.022, 0.03), "cloth", Vector3(0, 28, 0))
	_arm(g, Vector3(0.07, -0.02, 0.0), Vector3(0.22, -0.2, 0.42))
	_arm(g, Vector3(-0.08, -0.04, 0.05), Vector3(-0.26, -0.2, 0.36))


# ---------------------------------------------------------------- 步槍

static func _rifle(g: Node3D) -> void:
	_box(g, Vector3(0.05, 0.075, 0.27), Vector3(0, 0.035, -0.05), "metal")           # 機匣
	_box(g, Vector3(0.048, 0.056, 0.27), Vector3(0, 0.04, -0.315), "tan")            # 護木
	_box(g, Vector3(0.05, 0.012, 0.2), Vector3(0, 0.012, -0.315), "poly")
	_cyl(g, 0.011, 0.2, Vector3(0, 0.046, -0.545), "metal")                          # 槍管
	_cyl(g, 0.017, 0.055, Vector3(0, 0.046, -0.665), "metal")                        # 制退器
	_cyl(g, 0.008, 0.2, Vector3(0, 0.07, -0.5), "metal")                             # 導氣管
	_box(g, Vector3(0.012, 0.052, 0.014), Vector3(0, 0.095, -0.44), "metal")         # 準星座
	_box(g, Vector3(0.022, 0.012, 0.3), Vector3(0, 0.079, -0.09), "poly")            # 上導軌
	_box(g, Vector3(0.03, 0.03, 0.04), Vector3(0, 0.098, 0.02), "poly")              # 照門
	_box(g, Vector3(0.03, 0.17, 0.062), Vector3(0, -0.078, -0.11), "metal", Vector3(13, 0, 0))   # 彈匣
	_box(g, Vector3(0.036, 0.1, 0.046), Vector3(0, -0.055, 0.062), "poly", Vector3(-18, 0, 0))   # 握把
	_box(g, Vector3(0.04, 0.058, 0.23), Vector3(0, 0.03, 0.195), "tan")              # 槍托
	_box(g, Vector3(0.043, 0.11, 0.04), Vector3(0, 0.012, 0.32), "poly")             # 托底板
	_muzzle(g, Vector3(0, 0.046, -0.7))
	_arm(g, Vector3(0.0, -0.06, 0.066), Vector3(0.16, -0.22, 0.44))
	_arm(g, Vector3(0.0, -0.01, -0.31), Vector3(-0.24, -0.2, 0.1))


# ---------------------------------------------------------------- 狙擊槍

static func _sniper(g: Node3D) -> void:
	_box(g, Vector3(0.056, 0.08, 0.52), Vector3(0, 0.02, 0.04), "olive")             # 槍身
	_box(g, Vector3(0.056, 0.13, 0.13), Vector3(0, -0.002, 0.345), "olive")          # 槍托
	_box(g, Vector3(0.04, 0.03, 0.17), Vector3(0, 0.078, 0.23), "poly")              # 貼腮板
	_box(g, Vector3(0.045, 0.02, 0.03), Vector3(0, -0.06, 0.41), "poly")
	_box(g, Vector3(0.036, 0.09, 0.046), Vector3(0, -0.06, 0.085), "olive", Vector3(-20, 0, 0))  # 握把
	_cyl(g, 0.013, 0.62, Vector3(0, 0.046, -0.5), "metal")                           # 槍管
	_box(g, Vector3(0.042, 0.03, 0.075), Vector3(0, 0.046, -0.835), "metal")         # 制退器
	_cyl(g, 0.022, 0.3, Vector3(0, 0.118, -0.03), "metal")                           # 鏡身
	_cyl(g, 0.033, 0.075, Vector3(0, 0.118, -0.215), "metal")                        # 物鏡
	_cyl(g, 0.029, 0.055, Vector3(0, 0.118, 0.145), "metal")                         # 目鏡
	_cyl(g, 0.03, 0.004, Vector3(0, 0.118, -0.254), "lens")
	_cyl(g, 0.012, 0.03, Vector3(0, 0.148, -0.03), "metal", Vector3.ZERO)            # 調節鈕
	_box(g, Vector3(0.02, 0.04, 0.02), Vector3(0, 0.08, -0.1), "metal")              # 鏡座
	_box(g, Vector3(0.02, 0.04, 0.02), Vector3(0, 0.08, 0.05), "metal")
	_box(g, Vector3(0.036, 0.07, 0.09), Vector3(0, -0.05, -0.08), "metal")           # 彈匣
	_cyl(g, 0.007, 0.05, Vector3(0.05, 0.05, 0.06), "metal", Vector3(0, 0, 90))      # 槍栓
	_cyl(g, 0.012, 0.02, Vector3(0.08, 0.05, 0.06), "poly", Vector3(0, 0, 90))
	_muzzle(g, Vector3(0, 0.046, -0.88))
	_arm(g, Vector3(0.0, -0.062, 0.088), Vector3(0.16, -0.22, 0.46))
	_arm(g, Vector3(0.0, -0.04, -0.2), Vector3(-0.25, -0.22, 0.16))


# ---------------------------------------------------------------- 散彈槍

static func _shotgun(g: Node3D) -> void:
	_box(g, Vector3(0.05, 0.07, 0.25), Vector3(0, 0.03, -0.02), "metal")             # 機匣
	_cyl(g, 0.0135, 0.5, Vector3(0, 0.052, -0.39), "metal")                          # 槍管
	_cyl(g, 0.0125, 0.43, Vector3(0, 0.022, -0.36), "metal")                         # 彈倉管
	_box(g, Vector3(0.006, 0.008, 0.006), Vector3(0, 0.07, -0.63), "metal")          # 準星
	_box(g, Vector3(0.04, 0.066, 0.27), Vector3(0, 0.008, 0.225), "wood", Vector3(-6, 0, 0))     # 槍托
	_box(g, Vector3(0.043, 0.1, 0.03), Vector3(0, -0.008, 0.365), "poly")
	_box(g, Vector3(0.038, 0.085, 0.05), Vector3(0, -0.03, 0.095), "wood", Vector3(-25, 0, 0))   # 握把
	_box(g, Vector3(0.018, 0.007, 0.06), Vector3(0, -0.012, 0.03), "metal")
	var pump := Node3D.new()                                                          # 護木（可前後滑動）
	pump.name = "Pump"
	g.add_child(pump)
	_box(pump, Vector3(0.052, 0.046, 0.17), Vector3(0, 0.018, -0.32), "wood")
	_muzzle(g, Vector3(0, 0.052, -0.65))
	_arm(g, Vector3(0.0, -0.045, 0.1), Vector3(0.16, -0.22, 0.46))
	_arm(pump, Vector3(0.0, -0.02, -0.32), Vector3(-0.24, -0.2, 0.1))
