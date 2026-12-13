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
			m.albedo_color = Color(0.72, 0.74, 0.77)
			m.metallic = 0.7
			m.roughness = 0.3
			# 刀身是自己拼的網格，兩面都要畫
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"blade_dark":
			m.albedo_color = Color(0.36, 0.37, 0.4)
			m.metallic = 0.6
			m.roughness = 0.45
		"grip":
			m.albedo_color = Color(0.17, 0.19, 0.14)
			m.roughness = 0.85
		"brass":
			m.albedo_color = Color(0.78, 0.6, 0.25)
			m.metallic = 0.7
			m.roughness = 0.35
		"shell":
			m.albedo_color = Color(0.62, 0.12, 0.1)
			m.roughness = 0.6
		"cloth":
			m.albedo_color = Color(0.9, 0.88, 0.8)
			m.roughness = 0.95
		"steel":
			m.albedo_color = Color(0.56, 0.57, 0.6)
			m.metallic = 0.75
			m.roughness = 0.32
		"rust_red":
			m.albedo_color = Color(0.42, 0.2, 0.13)
			m.roughness = 0.7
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


## 消音管的尺寸：半徑、長度（公尺）。只有這裡列出的槍能裝。
const SILENCER := {
	"pistol": Vector2(0.0135, 0.13),
	"rifle": Vector2(0.021, 0.2),
}


## 在槍口加一支消音管（節點 "Silencer"）。裝上／卸下用 set_silencer()。
static func add_silencer(root: Node3D, id: String, viewmodel: bool) -> void:
	if not SILENCER.has(id) or root.has_node("Silencer"):
		return
	_vm = viewmodel
	var dim: Vector2 = SILENCER[id]
	var mk: Node3D = root.get_node("Muzzle")
	var rest: Vector3 = mk.get_meta("rest")
	var s := Node3D.new()
	s.name = "Silencer"
	s.position = rest
	s.set_meta("len", dim.y - 0.02)
	root.add_child(s)
	# 往後套住槍口 2 公分，其餘往前伸
	_cyl(s, dim.x, dim.y, Vector3(0, 0, -dim.y * 0.5 + 0.02), "poly")
	_cyl(s, dim.x * 1.08, dim.y * 0.16, Vector3(0, 0, 0.01), "metal")
	_cyl(s, dim.x * 1.04, 0.012, Vector3(0, 0, -dim.y + 0.03), "metal")
	s.visible = false


## 裝上或卸下消音管：槍口（火光、彈道的起點）跟著往前或往後移
static func set_silencer(root: Node3D, on: bool) -> void:
	var s: Node3D = root.get_node_or_null("Silencer")
	if s == null:
		return
	s.visible = on
	var mk: Node3D = root.get_node("Muzzle")
	var rest: Vector3 = mk.get_meta("rest")
	var length: float = s.get_meta("len")
	mk.position = rest + Vector3(0, 0, -length if on else 0.0)


## 開關手電筒時換鏡片的材質
static func set_torch_lens(lens: MeshInstance3D, on: bool) -> void:
	if lens != null:
		lens.material_override = mat("torch_on" if on else "lens")


## model：同一個槍種的其他型號（WeaponData.MODELS 的 key），外觀會在基本款上做修改
static func build(id: String, viewmodel: bool, model := "") -> Node3D:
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
	if model != "":
		_variant(root, model)
	return root


## 把所有用 from 材質的零件換成 to 材質
static func _swap(node: Node, from: String, to: String) -> void:
	var mi := node as MeshInstance3D
	if mi != null and mi.material_override == mat(from):
		mi.material_override = mat(to)
	for ch in node.get_children():
		_swap(ch, from, to)


## 型號的外觀：在基本款的模型上換材質、加零件。槍口（Muzzle）與手臂的位置不變，動畫照用。
static func _variant(g: Node3D, model: String) -> void:
	var mag: Node3D = g.get_node_or_null("Mag")
	match model:
		"pistol_heavy":
			# 不鏽鋼滑套、加粗的槍管與配重、木質握把片
			_swap(g, "metal", "steel")
			_box(g, Vector3(0.026, 0.02, 0.085), Vector3(0, 0.004, -0.115), "steel")
			_cyl(g, 0.0125, 0.03, Vector3(0, 0.031, -0.142), "steel")
			_box(g, Vector3(0.032, 0.085, 0.034), Vector3(0, -0.052, 0.037), "wood", Vector3(-14, 0, 0))
		"rifle_battle":
			# 木質護木與槍托、短直彈匣、導軌上的瞄具
			_swap(g, "tan", "wood")
			if mag != null:
				mag.scale = Vector3(1.12, 0.72, 1.18)
			_box(g, Vector3(0.03, 0.034, 0.1), Vector3(0, 0.103, -0.11), "poly")
			_cyl(g, 0.014, 0.012, Vector3(0, 0.106, -0.165), "lens")
			_cyl(g, 0.013, 0.07, Vector3(0, 0.046, -0.69), "metal")
		"rifle_smg":
			# 全黑、細長的彈匣、垂直前握把、短槍管護套
			_swap(g, "tan", "poly")
			if mag != null:
				mag.scale = Vector3(0.82, 1.3, 0.72)
			_box(g, Vector3(0.026, 0.09, 0.028), Vector3(0, -0.035, -0.36), "poly")
			_cyl(g, 0.02, 0.16, Vector3(0, 0.046, -0.53), "poly")
		"sniper_semi":
			# 沙色槍身、加長彈匣、槍管上的護木與導氣管
			_swap(g, "olive", "tan")
			if mag != null:
				mag.scale = Vector3(1.0, 1.9, 1.0)
				mag.position += Vector3(0, -0.03, 0)
				mag.set_meta("rest", mag.position)
			_box(g, Vector3(0.05, 0.05, 0.3), Vector3(0, 0.04, -0.36), "poly")
			_cyl(g, 0.008, 0.3, Vector3(0, 0.074, -0.36), "metal")
		"shotgun_auto":
			# 黑色塑料槍托與護木、彈鼓、槍管上的散熱罩
			_swap(g, "wood", "poly")
			_cyl(g, 0.05, 0.05, Vector3(0, -0.045, -0.06), "metal", Vector3(0, 0, 90))
			_cyl(g, 0.018, 0.012, Vector3(0.027, -0.045, -0.06), "rust_red", Vector3(0, 0, 90))
			_box(g, Vector3(0.04, 0.02, 0.26), Vector3(0, 0.072, -0.36), "poly")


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
	mk.set_meta("rest", pos)
	p.add_child(mk)


## 第一人稱的手臂：手套 + 往畫面外延伸的前臂
## arm_name 給 "ArmL"／"ArmR" 的手臂可以在換彈動畫裡移動（見 pose_arm）
static func _arm(p: Node3D, hand: Vector3, elbow: Vector3, arm_name := "") -> Node3D:
	if not _vm:
		return null
	var pivot := Node3D.new()
	if arm_name != "":
		pivot.name = arm_name
	p.add_child(pivot)
	_box(pivot, Vector3(0.078, 0.09, 0.11), Vector3(0, 0, -0.01), "glove")
	_box(pivot, Vector3(0.068, 0.07, 1.0), Vector3.ZERO, "sleeve").name = "Sleeve"
	pivot.set_meta("hand", hand)
	pivot.set_meta("elbow", elbow)
	pose_arm(pivot, hand, elbow)
	return pivot


## 把手臂擺到新的位置：手套在 hand，前臂往 elbow 延伸
static func pose_arm(pivot: Node3D, hand: Vector3, elbow: Vector3) -> void:
	var dir := elbow - hand
	var length := maxf(dir.length(), 0.05)
	pivot.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), hand)
	var sleeve: Node3D = pivot.get_node("Sleeve")
	sleeve.scale = Vector3(1, 1, length)
	sleeve.position = Vector3(0, 0, -length * 0.5 - 0.05)


## 換彈動畫會移動的零件（彈匣、滑套、槍栓…）：放在一個具名節點裡，並記下原本的位置
static func _part(p: Node3D, part_name: String, pos: Vector3, rot_deg := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = part_name
	n.position = pos
	n.rotation_degrees = rot_deg
	n.set_meta("rest", pos)
	n.set_meta("rest_rot", n.rotation)
	p.add_child(n)
	return n


# ---------------------------------------------------------------- 手槍

static func _pistol(g: Node3D) -> void:
	var slide := _part(g, "Slide", Vector3.ZERO)                                      # 滑套（射擊與空倉時會後退）
	_box(slide, Vector3(0.03, 0.036, 0.19), Vector3(0, 0.03, -0.04), "metal")
	_box(slide, Vector3(0.006, 0.008, 0.008), Vector3(0, 0.052, -0.125), "poly")      # 準星
	_box(slide, Vector3(0.016, 0.008, 0.008), Vector3(0, 0.052, 0.045), "poly")       # 照門
	_cyl(g, 0.0085, 0.17, Vector3(0, 0.031, -0.045), "blade_dark")                    # 槍管（滑套後退時露出來）
	_box(g, Vector3(0.028, 0.022, 0.15), Vector3(0, 0.004, -0.03), "poly")           # 槍身
	_box(g, Vector3(0.029, 0.105, 0.046), Vector3(0, -0.052, 0.036), "poly", Vector3(-14, 0, 0))  # 握把
	_box(g, Vector3(0.018, 0.007, 0.055), Vector3(0, -0.026, -0.022), "poly")        # 扳機護弓
	_box(g, Vector3(0.018, 0.02, 0.006), Vector3(0, -0.015, -0.049), "poly")
	_cyl(g, 0.0075, 0.012, Vector3(0, 0.031, -0.14), "poly")                         # 槍口
	var mag := _part(g, "Mag", Vector3(0, -0.052, 0.036), Vector3(-14, 0, 0))         # 彈匣（藏在握把裡）
	_box(mag, Vector3(0.02, 0.104, 0.034), Vector3.ZERO, "metal")
	_box(mag, Vector3(0.026, 0.008, 0.042), Vector3(0, -0.055, 0), "poly")            # 彈匣底板
	_box(mag, Vector3(0.012, 0.006, 0.02), Vector3(0, 0.054, -0.004), "brass")        # 最上面那發子彈
	_muzzle(g, Vector3(0, 0.031, -0.15))
	_arm(g, Vector3(0.0, -0.055, 0.04), Vector3(0.13, -0.2, 0.42), "ArmR")
	_arm(g, Vector3(-0.035, -0.072, 0.03), Vector3(-0.3, -0.22, 0.32), "ArmL")


# ---------------------------------------------------------------- 小刀、處決與包紮用的手

## 軍用刺刀式的戰鬥刀：削尖的刀背（clip point）、血槽、刀背鋸齒、帶槍口環的護手、環紋握柄與金屬柄尾
static func _knife(g: Node3D) -> void:
	var blade := MeshInstance3D.new()
	blade.mesh = _blade_mesh()
	blade.material_override = mat("blade")
	if _vm:
		blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(blade)
	_box(g, Vector3(0.0072, 0.0055, 0.125), Vector3(0, 0.0195, -0.135), "blade_dark")           # 血槽
	for i in 7:
		_box(g, Vector3(0.0058, 0.006, 0.006), Vector3(0, 0.0305, -0.064 - i * 0.0105), "blade", Vector3(45, 0, 0))  # 刀背鋸齒
	_box(g, Vector3(0.008, 0.016, 0.03), Vector3(0, -0.006, -0.062), "blade_dark")              # 刀根（未開鋒）
	# 護手：上方是槍口環，下方往前勾
	_box(g, Vector3(0.017, 0.07, 0.011), Vector3(0, 0.004, -0.044), "metal")
	_box(g, Vector3(0.015, 0.011, 0.02), Vector3(0, -0.031, -0.05), "metal")
	var ring := TorusMesh.new()
	ring.inner_radius = 0.0085
	ring.outer_radius = 0.0145
	ring.rings = 14
	ring.ring_segments = 6
	_add(g, ring, Vector3(0, 0.05, -0.044), "metal", Vector3(90, 0, 0))
	# 握柄：橢圓斷面，一圈一圈的防滑環紋
	_cyl(g, 0.0152, 0.118, Vector3(0, 0.004, 0.021), "grip").scale = Vector3(0.8, 1, 1)
	for i in 6:
		_cyl(g, 0.0176, 0.0085, Vector3(0, 0.004, -0.025 + i * 0.0185), "poly").scale = Vector3(0.8, 1, 1)
	# 柄尾：金屬尾蓋與繫繩孔
	_cyl(g, 0.0182, 0.016, Vector3(0, 0.004, 0.088), "metal").scale = Vector3(0.82, 1, 1)
	_box(g, Vector3(0.007, 0.016, 0.01), Vector3(0, 0.004, 0.1), "metal")
	_muzzle(g, Vector3(0, 0.006, -0.35))
	_arm(g, Vector3(0.0, -0.018, 0.03), Vector3(0.1, -0.2, 0.45))


## 刀身：側面輪廓是削尖刀背的形狀，斷面從刀背往刀刃收成一線（看得到研磨面的反光）
static func _blade_mesh() -> ArrayMesh:
	# 每一站：z、刀背 y、刀刃 y、該處的半厚度比例
	var prof := [
		[-0.048, 0.029, -0.014, 1.0],
		[-0.078, 0.029, -0.0185, 1.0],
		[-0.2, 0.029, -0.0185, 1.0],
		[-0.255, 0.029, -0.016, 1.0],
		[-0.29, 0.0215, -0.0105, 0.7],
		[-0.325, 0.0115, -0.002, 0.4],
		[-0.352, 0.004, 0.004, 0.0],
	]
	var half := 0.0029
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in prof.size() - 1:
		var a: Array = prof[i]
		var b: Array = prof[i + 1]
		var za: float = a[0]
		var zb: float = b[0]
		var ta: float = half * float(a[3])
		var tb: float = half * float(b[3])
		# 研磨線：刀面平的部分到這裡為止，再往下收成刀刃
		var ga: float = lerpf(a[2], a[1], 0.48)
		var gb: float = lerpf(b[2], b[1], 0.48)
		# 削尖的那一段刀背也磨薄（假刃）
		var sa: float = ta * (1.0 if i < 3 else 0.45)
		var sb: float = tb * (1.0 if i < 2 else 0.45)
		for side in [-1.0, 1.0]:
			var s: float = side
			_quad(st, Vector3(s * sa, a[1], za), Vector3(s * sb, b[1], zb), Vector3(s * tb, gb, zb), Vector3(s * ta, ga, za))
			_quad(st, Vector3(s * ta, ga, za), Vector3(s * tb, gb, zb), Vector3(0, b[2], zb), Vector3(0, a[2], za))
		_quad(st, Vector3(-sa, a[1], za), Vector3(sa, a[1], za), Vector3(sb, b[1], zb), Vector3(-sb, b[1], zb))
	st.generate_normals()
	return st.commit()


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)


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
	var mag := _part(g, "Mag", Vector3(0, -0.078, -0.11), Vector3(13, 0, 0))          # 彈匣（換彈時整個拔下來）
	_box(mag, Vector3(0.03, 0.17, 0.062), Vector3.ZERO, "metal")
	_box(mag, Vector3(0.032, 0.012, 0.066), Vector3(0, -0.086, 0), "poly")            # 彈匣底板
	_box(mag, Vector3(0.016, 0.008, 0.04), Vector3(0, 0.088, -0.004), "brass")        # 最上面那發子彈
	var bolt := _part(g, "Bolt", Vector3(0.03, 0.05, -0.07))                          # 拉柄（在機匣右側）
	_cyl(bolt, 0.006, 0.03, Vector3.ZERO, "metal", Vector3(0, 0, 90))
	_box(g, Vector3(0.036, 0.1, 0.046), Vector3(0, -0.055, 0.062), "poly", Vector3(-18, 0, 0))   # 握把
	_box(g, Vector3(0.04, 0.058, 0.23), Vector3(0, 0.03, 0.195), "tan")              # 槍托
	_box(g, Vector3(0.043, 0.11, 0.04), Vector3(0, 0.012, 0.32), "poly")             # 托底板
	_muzzle(g, Vector3(0, 0.046, -0.7))
	_arm(g, Vector3(0.0, -0.06, 0.066), Vector3(0.16, -0.22, 0.44), "ArmR")
	_arm(g, Vector3(0.0, -0.01, -0.31), Vector3(-0.24, -0.2, 0.1), "ArmL")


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
	var mag := _part(g, "Mag", Vector3(0, -0.05, -0.08))                              # 彈匣
	_box(mag, Vector3(0.036, 0.07, 0.09), Vector3.ZERO, "metal")
	_box(mag, Vector3(0.014, 0.008, 0.07), Vector3(0, 0.038, 0), "brass")             # 最上面那發子彈
	var bolt := _part(g, "Bolt", Vector3(0, 0.05, 0.06))                              # 槍栓（往上扳再往後拉）
	_cyl(bolt, 0.008, 0.11, Vector3(0, 0, -0.03), "blade_dark")                       # 栓體
	_cyl(bolt, 0.007, 0.05, Vector3(0.05, 0, 0), "metal", Vector3(0, 0, 90))          # 栓柄
	_cyl(bolt, 0.012, 0.02, Vector3(0.08, 0, 0), "poly", Vector3(0, 0, 90))
	_muzzle(g, Vector3(0, 0.046, -0.88))
	_arm(g, Vector3(0.0, -0.062, 0.088), Vector3(0.16, -0.22, 0.46), "ArmR")
	_arm(g, Vector3(0.0, -0.04, -0.2), Vector3(-0.25, -0.22, 0.16), "ArmL")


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
	_box(g, Vector3(0.03, 0.004, 0.07), Vector3(0, -0.006, -0.075), "poly")           # 機匣底部的裝彈口
	if _vm:
		var shell := _part(g, "Shell", Vector3.ZERO)                                  # 裝填時左手拿的那發散彈
		_cyl(shell, 0.0105, 0.05, Vector3.ZERO, "shell")
		_cyl(shell, 0.0108, 0.012, Vector3(0, 0, 0.024), "brass")
		shell.visible = false
	_muzzle(g, Vector3(0, 0.052, -0.65))
	_arm(g, Vector3(0.0, -0.045, 0.1), Vector3(0.16, -0.22, 0.46), "ArmR")
	_arm(g, Vector3(0.0, -0.02, -0.32), Vector3(-0.24, -0.2, 0.1), "ArmL")
