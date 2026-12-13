@tool
class_name Level
extends Node3D
## 關卡產生器：十張原創地圖全部以程式產生幾何體。
##   desert 沙漠據點（這個檔案）、town 廢墟城鎮（level_town.gd）、farm 農莊糧倉（level_farm.gd）、
##   port 貨櫃港口（level_port.gd）、forest 枯林營地（level_forest.gd）、quarry 採石礦場（level_quarry.gd）、
##   factory 廢棄工廠（level_factory.gd）、base 軍事基地（level_base.gd）
## 兩張大型地圖（大國的戰場，可活動範圍約 ±56，面積是一般地圖的三倍多）：
##   city 廢墟都市（level_city.gd）、fortress 山城要塞（level_fortress.gd）
## 每張地圖都能配任何天候（SKIES），包含夜晚：夜晚時 night_light() 登記的燈才會亮。
## 這是 @tool 腳本，在 Godot 編輯器開啟 main.tscn 時會依 preview_map 顯示地圖。
##
## 座標：X 往東為正、Z 往南為正、Y 往上。可活動範圍約 X、Z ∈ [-30, 30]。
## 每張地圖除了幾何體，還要設定 player_spawn 並用 add_spawn() 登記敵人出生點；
## 戰鬥時依邦國的守軍人數，從前面開始取用出生點。
##
## 沙漠據點的分區：
##   南區 (z 18~30)   ：玩家出生的院子
##   中區 (z -10~18)  ：西側倉庫、中央廣場、東側高台
##   北區 (z -30~-10) ：貨櫃場、瞭望塔、警衛室

@export_enum("desert", "town", "farm", "port", "forest", "quarry", "factory", "base", "city", "fortress", "lair") var preview_map := "desert"
@export_enum("day", "dusk", "dust", "overcast", "night", "night_fog") var preview_sky := "day"

var map_id := "desert"
var sky_id := "day"
var player_spawn := Vector3(0, 0.1, 26)
var player_yaw := 0.0
## 敵人出生點：{kind, pos, path, still, yaw}
var spawns: Array[Dictionary] = []
## 場景裡亮著的燈：{pos, radius}。夜晚時玩家站在燈光下會比較容易被看到。
var lights: Array[Dictionary] = []
## 可以攀爬的梯子：{pos 梯腳（梯子平面上）, out 朝外的方向, lat 橫向, base 地面高度, top 爬到頂時腳底的高度}
var ladders: Array[Dictionary] = []
## 裝甲車的巡邏路線：每條是一串路面上的點（Vector3），車子照順序繞圈。只有有道路的地圖才有（目前是巢穴）。
var car_routes: Array = []
var nav_region: NavigationRegion3D
## 可活動範圍的一半（外牆內側的座標）：一般地圖 30，大型地圖 56
var half := 30.0
## 大型地圖用：小東西超過這個距離就不畫（0 = 不啟用），省下遠處看不清楚的繪製量
var far_cull := 0.0
var rng := RandomNumberGenerator.new()
var _geo: Node3D
var _decor: Node3D


func _ready() -> void:
	if Engine.is_editor_hint():
		build(preview_map, preview_sky)


func build(p_map := "desert", p_sky := "day") -> void:
	map_id = p_map
	sky_id = p_sky
	var old := get_node_or_null("Generated")
	if old != null:
		remove_child(old)
		old.queue_free()
	rng.seed = 20260
	spawns.clear()
	lights.clear()
	ladders.clear()
	car_routes.clear()
	player_spawn = Vector3(0, 0.1, 26)
	player_yaw = 0.0
	half = 30.0
	far_cull = 0.0
	if map_id == "city" or map_id == "fortress":
		half = 56.0
		far_cull = 70.0
	elif map_id == "lair":
		half = 46.0
		far_cull = 70.0
	var holder := Node3D.new()
	holder.name = "Generated"
	add_child(holder)
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Nav"
	holder.add_child(nav_region)
	_geo = nav_region
	_decor = Node3D.new()
	_decor.name = "Decor"
	holder.add_child(_decor)

	_environment(holder)
	match map_id:
		"town":
			LevelTown.build(self)
		"farm":
			LevelFarm.build(self)
		"port":
			LevelPort.build(self)
		"forest":
			LevelForest.build(self)
		"quarry":
			LevelQuarry.build(self)
		"factory":
			LevelFactory.build(self)
		"base":
			LevelBase.build(self)
		"city":
			LevelCity.build(self)
		"fortress":
			LevelFortress.build(self)
		"lair":
			LevelLair.build(self)
		_:
			_build_desert()
	if not Engine.is_editor_hint():
		_bake_navigation()


func _build_desert() -> void:
	_ground()
	perimeter(["plaster_a", "plaster_b", "plaster_c", "plaster_a", "brick", "plaster_b"])
	_dividers()
	_zone_spawn_yard()
	_zone_warehouse()
	_zone_plaza()
	_zone_platform()
	_zone_north_yard()
	skyline(["plaster_a", "plaster_b", "plaster_c"])
	# 夜晚：廣場與貨櫃場各有一盞路燈，倉庫門口有個火桶
	street_lamp(-9.0, 9.5)
	street_lamp(5.0, -12.5)
	street_lamp(20.0, -18.0)
	fire_barrel(-12.5, 10.5)

	player_spawn = Vector3(0, 0.1, 26)
	add_spawn("rifle", Vector3(-2, 0.1, 0), [Vector3(7, 0.1, 8)])
	add_spawn("rifle", Vector3(0, 0.1, -8), [Vector3(-9, 0.1, -7)])
	add_spawn("shotgun", Vector3(-21, 0.1, 2), [Vector3(-17.5, 0.1, -3)])
	add_spawn("rifle", Vector3(-22, 0.1, 13), [Vector3(-8, 0.1, 16)])
	add_spawn("rifle", Vector3(19, 1.75, 1), [Vector3(25, 1.75, 5), Vector3(15, 1.75, -5)])
	add_spawn("shotgun", Vector3(24, 0.1, 13), [Vector3(29, 0.1, 2)])
	add_spawn("rifle", Vector3(-6, 0.1, -14), [Vector3(4, 0.1, -16)])
	add_spawn("rifle", Vector3(4, 0.1, -26), [Vector3(15, 0.1, -18)])
	add_spawn("sniper", Vector3(22, 4.4, -24), [], true, 180.0)
	add_spawn("shotgun", Vector3(-26, 0.1, -26), [Vector3(-17, 0.1, -24)])
	add_spawn("rifle", Vector3(-24, 0.1, -14), [Vector3(-12, 0.1, -12.5)])
	add_spawn("shotgun", Vector3(12, 0.1, -27), [Vector3(5, 0.1, -27)])


## 登記一個敵人出生點。path 是巡邏路徑上的其他點；still = 站崗不移動；yaw_deg = 初始面向。
func add_spawn(kind: String, pos: Vector3, path: Array = [], still := false, yaw_deg := 0.0) -> void:
	spawns.append({"kind": kind, "pos": pos, "path": path, "still": still, "yaw": yaw_deg})


func is_night() -> bool:
	return sky_id.begins_with("night")


## 室內用的點光源（白天晚上都亮著）
func lamp(pos: Vector3, energy := 1.4, radius := 11.0, color := Color(1.0, 0.86, 0.62)) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy * (1.5 if is_night() else 1.0)
	l.omni_range = radius
	_decor.add_child(l)
	lights.append({"pos": pos, "radius": radius})


## 只有夜晚才亮的燈（路燈、探照燈、火堆）
func night_light(pos: Vector3, energy := 2.2, radius := 13.0, color := Color(1.0, 0.82, 0.55)) -> void:
	if not is_night():
		return
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius
	l.omni_attenuation = 1.3
	_decor.add_child(l)
	lights.append({"pos": pos, "radius": radius})


## 這個位置是不是在燈光底下（夜晚時敵人比較容易看到站在亮處的人）
func lit_at(pos: Vector3) -> bool:
	for l in lights:
		var lp: Vector3 = l["pos"]
		if lp.distance_to(pos + Vector3(0, 1.0, 0)) < float(l["radius"]) * 0.55:
			return true
	return false


## 路燈：一根燈桿，夜晚會亮
func street_lamp(x: float, z: float, h := 4.6, y := 0.0) -> void:
	var metal := Tex.mat("metal_dark")
	box(Vector3(x, y + h * 0.5, z), Vector3(0.16, h, 0.16), metal, "metal")
	decor(Vector3(x, y + h + 0.05, z), Vector3(0.7, 0.1, 0.34), metal, Vector3.ZERO, null, false)
	decor(Vector3(x, y + h - 0.03, z), Vector3(0.5, 0.06, 0.24), Tex.mat("glow" if is_night() else "window"),
		Vector3.ZERO, null, false)
	night_light(Vector3(x, y + h - 0.5, z))


## 燒著火的油桶：夜晚的光源，也是掩體
func fire_barrel(x: float, z: float, y := 0.0) -> void:
	barrel(x, z, "rust_plain", y)
	if is_night():
		decor(Vector3(x, y + 0.98, z), Vector3(0.42, 0.14, 0.42), Tex.mat("fire"), Vector3(0, 45, 0), null, false)
	night_light(Vector3(x, y + 1.5, z), 1.9, 10.0, Color(1.0, 0.55, 0.22))


# ================================================================ 基本積木

## 一塊有碰撞的方塊。surf 決定子彈打到時噴出的粉塵顏色（sand / stone / wood / metal）。
func box(center: Vector3, size: Vector3, m: Material, surf := "stone", rot_deg := Vector3.ZERO,
		parent: Node3D = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = center
	body.rotation_degrees = rot_deg
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surf", surf)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	if far_cull > 0.0 and maxf(size.x, maxf(size.y, size.z)) < 1.7:
		mi.visibility_range_end = far_cull + 20.0
	if parent == null:
		_geo.add_child(body)
	else:
		parent.add_child(body)
	return body


## 純裝飾的方塊（沒有碰撞）
func decor(center: Vector3, size: Vector3, m: Material, rot_deg := Vector3.ZERO,
		parent: Node3D = null, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = center
	mi.rotation_degrees = rot_deg
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if far_cull > 0.0 and maxf(size.x, maxf(size.y, size.z)) < 3.0:
		mi.visibility_range_end = far_cull
	if parent == null:
		_decor.add_child(mi)
	else:
		parent.add_child(mi)
	return mi


## 直立圓柱（油桶、水井……）
func cyl(center: Vector3, radius: float, height: float, m: Material, surf := "metal",
		collide := true, rot_deg := Vector3.ZERO, parent: Node3D = null) -> Node3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 14
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	var target: Node3D = parent
	if not collide:
		mi.position = center
		mi.rotation_degrees = rot_deg
		if target == null:
			target = _decor
		target.add_child(mi)
		return mi
	var body := StaticBody3D.new()
	body.position = center
	body.rotation_degrees = rot_deg
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surf", surf)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	body.add_child(cs)
	if target == null:
		target = _geo
	target.add_child(body)
	return body


## 沿 X 方向的牆（x0 → x1），openings 為門窗開口：[起點x, 終點x, 窗台高, 門楣高]
func wall_x(x0: float, x1: float, z: float, h: float, m: Material, openings: Array = [],
		t := 0.5, y0 := 0.0) -> void:
	_wall(true, x0, x1, z, h, m, openings, t, y0)


## 沿 Z 方向的牆（z0 → z1），openings：[起點z, 終點z, 窗台高, 門楣高]
func wall_z(x: float, z0: float, z1: float, h: float, m: Material, openings: Array = [],
		t := 0.5, y0 := 0.0) -> void:
	_wall(false, z0, z1, x, h, m, openings, t, y0)


func _wall(along_x: bool, a0: float, a1: float, fixed: float, h: float, m: Material,
		openings: Array, t: float, y0: float) -> void:
	var sorted := openings.duplicate()
	sorted.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var cursor := a0
	for o in sorted:
		var s: float = o[0]
		var e: float = o[1]
		var sill: float = o[2]
		var head: float = o[3]
		if s > cursor:
			_wall_piece(along_x, cursor, s, fixed, y0, y0 + h, t, m)
		if sill > 0.0:
			_wall_piece(along_x, s, e, fixed, y0, y0 + sill, t, m)
		if head < h:
			_wall_piece(along_x, s, e, fixed, y0 + head, y0 + h, t, m)
		cursor = e
	if cursor < a1:
		_wall_piece(along_x, cursor, a1, fixed, y0, y0 + h, t, m)


func _wall_piece(along_x: bool, s: float, e: float, fixed: float, ya: float, yb: float,
		t: float, m: Material) -> void:
	var mid := (s + e) * 0.5
	var cy := (ya + yb) * 0.5
	if along_x:
		box(Vector3(mid, cy, fixed), Vector3(e - s, yb - ya, t), m)
	else:
		box(Vector3(fixed, cy, mid), Vector3(t, yb - ya, e - s), m)


func crate(x: float, z: float, s := 1.2, y := 0.0, rot_y := 0.0) -> void:
	box(Vector3(x, y + s * 0.5, z), Vector3(s, s, s), Tex.crate_mat(s), "wood", Vector3(0, rot_y, 0))


func barrel(x: float, z: float, mat_name := "barrel_red", y := 0.0) -> void:
	cyl(Vector3(x, y + 0.46, z), 0.3, 0.92, Tex.mat(mat_name), "metal")


func sandbags(x: float, z: float, length: float, along_x := true, y := 0.0, h := 1.0) -> void:
	var size := Vector3(length, h, 0.6) if along_x else Vector3(0.6, h, length)
	box(Vector3(x, y + h * 0.5, z), size, Tex.mat("sandbag"), "sand")


func container(x: float, z: float, along_x: bool, color: String, y := 0.0) -> void:
	var size := Vector3(6.06, 2.6, 2.44) if along_x else Vector3(2.44, 2.6, 6.06)
	box(Vector3(x, y + 1.3, z), size, Tex.mat("container_" + color), "metal")


## 市集攤位：木桌 + 布棚
func stall(x: float, z: float, cloth: String, along_x := true) -> void:
	var wood := Tex.mat("wood_dark")
	var table := Vector3(2.4, 0.9, 1.0) if along_x else Vector3(1.0, 0.9, 2.4)
	box(Vector3(x, 0.45, z), table, wood, "wood")
	var hx := 1.25 if along_x else 0.75
	var hz := 0.75 if along_x else 1.25
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			decor(Vector3(x + sx * hx, 1.2, z + sz * hz), Vector3(0.08, 2.4, 0.08), wood)
	var top := Vector3(2.9, 0.05, 1.9) if along_x else Vector3(1.9, 0.05, 2.9)
	var tilt := Vector3(8, 0, 0) if along_x else Vector3(0, 0, 8)
	decor(Vector3(x, 2.42, z), top, Tex.mat(cloth), tilt)


## 整片地面（比可活動範圍大一圈）
func ground(mat_name: String, surf := "sand") -> void:
	var s := half * 2.0 + 36.0
	box(Vector3(0, -0.5, 0), Vector3(s, 1, s), Tex.mat(mat_name), surf)


## 地面上的一塊鋪面（道路、水泥地……），頂面比地面高 2 公分
func patch(x0: float, x1: float, z0: float, z1: float, mat_name: String, surf := "stone") -> void:
	box(Vector3((x0 + x1) * 0.5, -0.03, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.1, z1 - z0), Tex.mat(mat_name), surf)


## 外圍一圈高低不一的牆（岩壁、土堤、圍牆），內側牆面在 ±half
func border(mat_name: String, h_min: float, h_max: float, surf := "stone", seg := 10.0) -> void:
	var m := Tex.mat(mat_name)
	for side in 4:
		var a := -half - 2.0
		while a < half + 2.0:
			var h := rng.randf_range(h_min, h_max)
			var t := rng.randf_range(2.0, 3.4)
			var mid := a + seg * 0.5
			var off := half + t * 0.5
			match side:
				0:
					box(Vector3(mid, h * 0.5, -off), Vector3(seg, h, t), m, surf)
				1:
					box(Vector3(mid, h * 0.5, off), Vector3(seg, h, t), m, surf)
				2:
					box(Vector3(-off, h * 0.5, mid), Vector3(t, h, seg), m, surf)
				_:
					box(Vector3(off, h * 0.5, mid), Vector3(t, h, seg), m, surf)
			a += seg


## 高 1.6 公尺的平台（頂面在 base_y + 1.62），敵人和玩家要走斜坡上去
func platform(x0: float, x1: float, z0: float, z1: float, side_mat: String, top_mat := "concrete",
		base_y := 0.0, surf := "stone") -> void:
	var c := Vector3((x0 + x1) * 0.5, base_y + 0.8, (z0 + z1) * 0.5)
	box(c, Vector3(x1 - x0, 1.6, z1 - z0), Tex.mat(side_mat), surf)
	box(c + Vector3(0, 0.77, 0), Vector3(x1 - x0, 0.1, z1 - z0), Tex.mat(top_mat), surf)


## 通往平台的斜坡：長 6 公尺、升高 1.6 公尺。(x, z) 是斜坡中心，up 是上坡方向（"n" 北 -Z、"s" 南 +Z、"e" 東 +X、"w" 西 -X）。
## 斜坡高的那一端要貼著平台邊緣：例如平台南緣在 z = 8，往北上坡的斜坡中心就放在 z = 11。
func ramp(x: float, z: float, up: String, mat_name := "concrete", base_y := 0.0, width := 4.0) -> void:
	var m := Tex.mat(mat_name)
	var c := Vector3(x, base_y + 0.645, z)
	match up:
		"n":
			box(c, Vector3(width, 0.3, 6.21), m, "stone", Vector3(14.93, 0, 0))
		"s":
			box(c, Vector3(width, 0.3, 6.21), m, "stone", Vector3(-14.93, 0, 0))
		"e":
			box(c, Vector3(6.21, 0.3, width), m, "stone", Vector3(0, 0, 14.93))
		_:
			box(c, Vector3(6.21, 0.3, width), m, "stone", Vector3(0, 0, -14.93))


## 岩石（掩體）：一塊轉了角度的方塊
func rock(x: float, z: float, size: Vector3, rot_y := 0.0, y := 0.0) -> void:
	box(Vector3(x, y + size.y * 0.5, z), size, Tex.mat("rock"), "stone", Vector3(0, rot_y, 0))


## 牆外的遠山或岩丘（純裝飾）
func far_hills(mat_name: String, count := 18, d_min := 62.0, d_max := 76.0, h_min := 11.0, h_max := 19.0) -> void:
	var m := Tex.mat(mat_name)
	for i in count:
		var ang := float(i) / float(count) * TAU + rng.randf_range(-0.1, 0.1)
		var dist := rng.randf_range(d_min, d_max)
		var h := rng.randf_range(h_min, h_max)
		var w := rng.randf_range(16.0, 26.0)
		decor(Vector3(cos(ang) * dist, h * 0.5 - 1.5, sin(ang) * dist), Vector3(w, h, w * 0.7), m,
			Vector3(rng.randf_range(-7.0, 7.0), rng.randf_range(0.0, 180.0), rng.randf_range(-7.0, 7.0)),
			null, false)


# ================================================================ 環境光影

## 天候設定：晴朗 day、黃昏 dusk、沙塵 dust、陰天 overcast、夜晚 night、霧夜 night_fog
const SKIES := {
	"night": {
		"sun_rot": Vector3(-48, 36, 0), "sun_color": Color(0.56, 0.66, 1.0), "sun_energy": 0.2,
		"top": Color(0.012, 0.018, 0.045), "horizon": Color(0.05, 0.07, 0.13),
		"ambient": Color(0.34, 0.42, 0.62), "ambient_energy": 0.3,
		"fog": Color(0.02, 0.03, 0.055), "fog_density": 0.012, "fog_sky": 0.0, "saturation": 0.8,
	},
	"night_fog": {
		"sun_rot": Vector3(-58, -24, 0), "sun_color": Color(0.6, 0.68, 0.9), "sun_energy": 0.14,
		"top": Color(0.03, 0.035, 0.05), "horizon": Color(0.07, 0.08, 0.1),
		"ambient": Color(0.4, 0.45, 0.56), "ambient_energy": 0.3,
		"fog": Color(0.045, 0.052, 0.068), "fog_density": 0.03, "fog_sky": 0.5, "saturation": 0.7,
	},
	"day": {
		"sun_rot": Vector3(-50, -34, 0), "sun_color": Color(1.0, 0.95, 0.84), "sun_energy": 0.95,
		"top": Color(0.2, 0.38, 0.68), "horizon": Color(0.6, 0.69, 0.78),
		"ambient": Color(0.72, 0.74, 0.78), "ambient_energy": 0.6,
		"fog": Color(0.68, 0.7, 0.7), "fog_density": 0.003, "fog_sky": 0.0, "saturation": 0.95,
	},
	"dusk": {
		"sun_rot": Vector3(-17, -62, 0), "sun_color": Color(1.0, 0.6, 0.34), "sun_energy": 1.0,
		"top": Color(0.2, 0.2, 0.4), "horizon": Color(0.93, 0.52, 0.3),
		"ambient": Color(0.64, 0.52, 0.56), "ambient_energy": 0.55,
		"fog": Color(0.74, 0.47, 0.36), "fog_density": 0.006, "fog_sky": 0.0, "saturation": 1.0,
	},
	"dust": {
		"sun_rot": Vector3(-42, 28, 0), "sun_color": Color(1.0, 0.8, 0.55), "sun_energy": 0.7,
		"top": Color(0.52, 0.43, 0.3), "horizon": Color(0.78, 0.65, 0.44),
		"ambient": Color(0.78, 0.68, 0.54), "ambient_energy": 0.6,
		"fog": Color(0.74, 0.61, 0.42), "fog_density": 0.014, "fog_sky": 0.35, "saturation": 0.85,
	},
	"overcast": {
		"sun_rot": Vector3(-62, 18, 0), "sun_color": Color(0.84, 0.87, 0.92), "sun_energy": 0.5,
		"top": Color(0.4, 0.43, 0.47), "horizon": Color(0.62, 0.64, 0.66),
		"ambient": Color(0.72, 0.75, 0.8), "ambient_energy": 0.78,
		"fog": Color(0.58, 0.6, 0.62), "fog_density": 0.01, "fog_sky": 0.2, "saturation": 0.8,
	},
}


func _environment(holder: Node3D) -> void:
	var cfg: Dictionary = SKIES.get(sky_id, SKIES["day"])
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = cfg["sun_rot"]
	sun.light_color = cfg["sun_color"]
	sun.light_energy = cfg["sun_energy"]
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 75.0 if half <= 30.0 else 95.0
	holder.add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = cfg["top"]
	sky_mat.sky_horizon_color = cfg["horizon"]
	sky_mat.sky_curve = 0.09
	sky_mat.ground_bottom_color = Color(0.3, 0.26, 0.21)
	sky_mat.ground_horizon_color = cfg["horizon"]
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = cfg["ambient"]
	env.ambient_light_energy = cfg["ambient_energy"]
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	env.fog_enabled = true
	env.fog_light_color = cfg["fog"]
	env.fog_density = cfg["fog_density"]
	env.fog_sky_affect = cfg["fog_sky"]
	env.adjustment_enabled = true
	env.adjustment_saturation = cfg["saturation"]
	env.adjustment_contrast = 1.06
	var we := WorldEnvironment.new()
	we.name = "Environment"
	we.environment = env
	holder.add_child(we)


# ================================================================ 地面與外牆

func _ground() -> void:
	box(Vector3(0, -0.5, 0), Vector3(96, 1, 96), Tex.mat("sand"), "sand")
	# 廣場鋪石、北區水泥地（頂面比沙地高 2 公分）
	box(Vector3(-2, -0.03, 4), Vector3(20, 0.1, 26), Tex.mat("paving"), "stone")
	box(Vector3(0, -0.03, -20), Vector3(60, 0.1, 19.4), Tex.mat("concrete"), "stone")


## 外圍一圈高低不一的建築外牆，內側牆面在 ±30（玩家出不去）
func perimeter(mats: Array) -> void:
	var win := Tex.mat("window")
	var wood := Tex.mat("wood_dark")
	var idx := 0
	for side in 4:
		var x := -30.0
		while x < 30.0:
			var seg := 12.0
			var h := rng.randf_range(6.4, 9.2)
			var m := Tex.mat(mats[idx % mats.size()])
			idx += 1
			var mid := x + seg * 0.5
			var center: Vector3
			var size: Vector3
			match side:
				0:
					center = Vector3(mid, h * 0.5, -30.9)
					size = Vector3(seg, h, 1.8)
				1:
					center = Vector3(mid, h * 0.5, 30.9)
					size = Vector3(seg, h, 1.8)
				2:
					center = Vector3(-30.9, h * 0.5, mid)
					size = Vector3(1.8, h, seg)
				_:
					center = Vector3(30.9, h * 0.5, mid)
					size = Vector3(1.8, h, seg)
			box(center, size, m)
			# 假窗與木百葉
			for k in 3:
				var off := -3.6 + k * 3.6 + rng.randf_range(-0.3, 0.3)
				var wy := 4.3 + rng.randf_range(-0.2, 0.2)
				var shutter := wood if rng.randf() < 0.45 else win
				match side:
					0:
						decor(Vector3(mid + off, wy, -29.98), Vector3(1.0, 1.4, 0.08), shutter, Vector3.ZERO, null, false)
					1:
						decor(Vector3(mid + off, wy, 29.98), Vector3(1.0, 1.4, 0.08), shutter, Vector3.ZERO, null, false)
					2:
						decor(Vector3(-29.98, wy, mid + off), Vector3(0.08, 1.4, 1.0), shutter, Vector3.ZERO, null, false)
					_:
						decor(Vector3(29.98, wy, mid + off), Vector3(0.08, 1.4, 1.0), shutter, Vector3.ZERO, null, false)
			x += seg
	# 四個角落補滿
	for cx in [-30.9, 30.9]:
		for cz in [-30.9, 30.9]:
			box(Vector3(cx, 4.5, cz), Vector3(1.8, 9, 1.8), Tex.mat(mats[0]))


func _dividers() -> void:
	# 南牆：把出生院子和中區隔開，左右各一個大門
	wall_x(-30, 30, 18, 4.2, Tex.mat("brick"), [[-17.0, -13.0, 0.0, 3.2], [9.0, 13.0, 0.0, 3.2]], 0.6)
	# 北牆：通往北區貨櫃場，共四個出入口
	wall_x(-30, 30, -10, 4.2, Tex.mat("plaster_b"),
		[[-25.5, -22.5, 0.0, 3.0], [-4.0, 0.0, 0.0, 3.3], [7.5, 10.5, 0.0, 3.0], [24.0, 27.0, 0.0, 3.0]], 0.6)
	# 牆頂壓條
	var cap := Tex.mat("concrete")
	decor(Vector3(0, 4.26, 18), Vector3(60, 0.12, 0.8), cap)
	decor(Vector3(0, 4.26, -10), Vector3(60, 0.12, 0.8), cap)


# ================================================================ 南區：出生院子

func _zone_spawn_yard() -> void:
	crate(-5.0, 22.0, 1.3)
	crate(-3.7, 21.7, 1.0, 0.0, 12.0)
	crate(-5.0, 22.0, 0.9, 1.3, 20.0)
	crate(6.5, 23.5, 1.3, 0.0, 8.0)
	crate(20.0, 26.0, 1.2)
	crate(21.3, 26.3, 1.2, 0.0, 15.0)
	crate(20.6, 26.1, 1.0, 1.2, 30.0)
	barrel(-22.0, 27.5, "barrel_blue")
	barrel(-21.3, 28.0, "barrel_red")
	barrel(-22.2, 28.4, "barrel_blue")
	sandbags(-15.0, 21.0, 3.2)
	sandbags(11.0, 21.0, 3.2)
	stall(-12.0, 27.5, "cloth_blue")
	container(26.0, 22.5, false, "red")


# ================================================================ 中區西側：倉庫

func _zone_warehouse() -> void:
	var w := Tex.mat("brick")
	# 範圍 x:-28~-14、z:-6~8，牆高 4.4
	wall_x(-28, -14, 8, 4.4, w, [[-23.0, -20.8, 0.0, 2.6]], 0.4)                         # 南牆：門
	wall_x(-28, -14, -6, 4.4, w, [[-25.0, -23.0, 1.1, 2.4], [-19.0, -16.8, 0.0, 2.6]], 0.4)  # 北牆：窗 + 門
	wall_z(-14, -6, 8, 4.4, w, [[-4.0, -2.0, 1.1, 2.4], [0.4, 3.0, 0.0, 2.8], [5.0, 6.8, 1.1, 2.4]], 0.4)  # 東牆：窗 + 大門 + 窗
	wall_z(-28, -6, 8, 4.4, w, [], 0.4)                                                  # 西牆
	box(Vector3(-21, 4.55, 1), Vector3(14.8, 0.3, 14.8), Tex.mat("roof"), "metal")       # 屋頂
	# 門框
	var wood := Tex.mat("wood_dark")
	decor(Vector3(-13.8, 2.9, 1.7), Vector3(0.12, 0.2, 2.9), wood)
	# 室內
	crate(-26.6, 6.6, 1.3)
	crate(-26.6, 5.2, 1.0, 0.0, 10.0)
	crate(-26.6, 6.6, 1.0, 1.3, 25.0)
	crate(-26.5, -4.6, 1.3)
	crate(-25.1, -4.7, 1.3, 0.0, 6.0)
	crate(-25.8, -4.6, 1.1, 1.3, 14.0)
	crate(-16.2, 6.3, 1.2)
	crate(-21.0, -1.5, 1.2, 0.0, 30.0)
	box(Vector3(-27.4, 1.0, 1.0), Vector3(0.6, 2.0, 4.0), wood, "wood")                  # 貨架
	box(Vector3(-17.0, 0.45, -4.6), Vector3(2.2, 0.9, 1.0), wood, "wood")                # 工作桌
	barrel(-15.0, -5.0, "barrel_blue")
	lamp(Vector3(-21, 3.7, 1))
	# 倉庫外
	crate(-26.5, 16.2, 1.3)
	crate(-25.1, 16.4, 1.0, 0.0, 18.0)
	barrel(-29.2, 10.0)
	barrel(-29.3, 10.8, "barrel_blue")
	sandbags(-18.5, 11.0, 2.8, false)


# ================================================================ 中區：廣場

func _zone_plaza() -> void:
	var stone := Tex.mat("concrete")
	var wood := Tex.mat("wood_dark")
	# 水井
	cyl(Vector3(-3, 0.4, 5), 1.5, 0.8, stone, "stone")
	cyl(Vector3(-3, 0.81, 5), 1.2, 0.02, Tex.mat("water"), "stone", false)
	cyl(Vector3(-3, 1.3, 5), 0.22, 2.6, wood, "wood")
	decor(Vector3(-3, 2.65, 5), Vector3(2.6, 0.14, 2.6), wood)
	# 矮斷牆（掩體）
	box(Vector3(-3.0, 0.6, -5.0), Vector3(3.4, 1.2, 0.5), Tex.mat("brick"))
	box(Vector3(6.0, 0.55, 15.0), Vector3(0.5, 1.1, 3.0), Tex.mat("brick"))
	# 木箱堆
	crate(-8.0, -3.0, 1.3)
	crate(-9.3, -2.8, 1.0, 0.0, 10.0)
	crate(-8.1, -3.0, 1.0, 1.3, 22.0)
	crate(8.0, 1.5, 1.3, 0.0, 5.0)
	crate(8.2, 3.0, 1.0, 0.0, 30.0)
	crate(-11.5, 1.5, 1.2)
	barrel(-11.0, 6.0)
	barrel(-11.7, 6.5, "barrel_blue")
	barrel(9.0, 14.0)
	sandbags(-2.0, 15.5, 3.2)
	stall(-10.0, 13.0, "cloth_red")
	stall(3.0, -6.5, "cloth_blue")
	truck(Vector3(3.5, 0, 11.0), 16.0)


## 軍用卡車（純積木），當作大型掩體
func truck(pos: Vector3, rot_y: float) -> void:
	var t := Node3D.new()
	t.position = pos
	t.rotation_degrees = Vector3(0, rot_y, 0)
	_geo.add_child(t)
	var olive := Tex.mat("olive")
	var canvas := Tex.mat("canvas")
	var rubber := Tex.mat("rubber")
	box(Vector3(0, 0.78, 0), Vector3(2.1, 0.36, 5.4), Tex.mat("metal_dark"), "metal", Vector3.ZERO, t)   # 底盤
	box(Vector3(0, 1.45, -1.85), Vector3(2.1, 1.3, 1.6), olive, "metal", Vector3.ZERO, t)                # 駕駛艙
	box(Vector3(0, 1.1, -2.9), Vector3(1.9, 0.6, 0.6), olive, "metal", Vector3.ZERO, t)                  # 引擎蓋
	box(Vector3(0, 1.72, 0.85), Vector3(2.2, 1.55, 3.6), canvas, "wood", Vector3.ZERO, t)                # 帆布貨斗
	box(Vector3(0, 0.3, 0), Vector3(1.5, 0.6, 5.0), Tex.mat("metal_dark"), "metal", Vector3.ZERO, t)     # 車底擋板
	decor(Vector3(0, 1.72, -2.67), Vector3(1.8, 0.55, 0.05), Tex.mat("glass"), Vector3.ZERO, t, false)   # 擋風玻璃
	for wx in [-1.0, 1.0]:
		for wz in [-1.9, 0.3, 1.7]:
			cyl(Vector3(wx, 0.48, wz), 0.48, 0.34, rubber, "wood", false, Vector3(0, 0, 90), t)


# ================================================================ 中區東側：高台

func _zone_platform() -> void:
	var stone := Tex.mat("concrete")
	var brick := Tex.mat("brick")
	# 高台本體：x 12~28、z -8~8、高 1.6
	box(Vector3(20, 0.8, 0), Vector3(16, 1.6, 16), brick)
	box(Vector3(20, 1.57, 0), Vector3(16, 0.1, 16), stone)
	# 南側斜坡（由南往北上）與西側斜坡（由西往東上）
	box(Vector3(20, 0.645, 11), Vector3(4, 0.3, 6.21), stone, "stone", Vector3(14.93, 0, 0))
	box(Vector3(9, 0.645, -4), Vector3(6.21, 0.3, 4), stone, "stone", Vector3(0, 0, 14.93))
	# 女兒牆
	var y := 1.62
	wall_x(12, 28, -7.8, 0.9, brick, [], 0.4, y)
	wall_z(27.8, -8, 8, 0.9, brick, [], 0.4, y)
	wall_x(12, 18, 7.8, 0.9, brick, [], 0.4, y)
	wall_x(22, 28, 7.8, 0.9, brick, [], 0.4, y)
	wall_z(12.2, -2, 8, 0.9, brick, [], 0.4, y)
	wall_z(12.2, -8, -6, 0.9, brick, [], 0.4, y)
	# 高台上的小屋
	var p := Tex.mat("plaster_c")
	wall_z(23, -7.6, -3.5, 2.7, p, [[-6.4, -4.8, 0.0, 2.1]], 0.3, y)
	wall_x(23, 27.6, -3.5, 2.7, p, [[24.6, 26.2, 0.9, 1.9]], 0.3, y)
	box(Vector3(25.3, y + 2.8, -5.55), Vector3(5.2, 0.2, 4.8), Tex.mat("roof"), "metal")
	# 高台上的掩體
	crate(15.0, 4.0, 1.2, y)
	crate(16.3, 4.3, 1.0, y, 20.0)
	crate(21.0, -1.5, 1.2, y, 8.0)
	sandbags(17.0, -4.0, 2.6, true, y)
	barrel(26.5, 6.5, "barrel_red", y)
	# 高台南側空地
	crate(26.5, 15.5, 1.3)
	crate(26.7, 14.1, 1.0, 0.0, 14.0)
	barrel(14.5, 16.5, "barrel_blue")
	barrel(15.2, 16.9)
	stall(15.0, 11.5, "cloth_red", false)


# ================================================================ 北區：貨櫃場

func _zone_north_yard() -> void:
	container(-8.0, -18.0, true, "blue")
	container(-8.0, -20.6, true, "red")
	container(-8.0, -20.6, true, "green", 2.6)
	container(10.0, -22.0, false, "green")
	container(15.5, -13.0, true, "blue")
	crate(1.0, -12.6, 1.3)
	crate(2.4, -12.9, 1.0, 0.0, 16.0)
	crate(-17.0, -14.0, 1.3, 0.0, 8.0)
	crate(-17.2, -15.4, 1.0)
	crate(-2.0, -28.0, 1.3)
	crate(-0.6, -28.2, 1.3, 0.0, 10.0)
	crate(-1.3, -28.1, 1.1, 1.3, 20.0)
	barrel(16.0, -27.5)
	barrel(16.8, -27.9, "barrel_blue")
	barrel(16.3, -28.6)
	sandbags(0.0, -24.0, 3.2)
	sandbags(-14.0, -26.0, 2.8, false)

	# 警衛室（西北角）：x -30~-22、z -30~-22
	var p := Tex.mat("plaster_c")
	wall_z(-22, -30, -22, 3.4, p, [[-27.0, -25.0, 0.0, 2.5]], 0.4)
	wall_x(-30, -22, -22, 3.4, p, [[-27.5, -25.5, 1.1, 2.3]], 0.4)
	box(Vector3(-26, 3.5, -26), Vector3(8.6, 0.25, 8.6), Tex.mat("roof"), "metal")
	box(Vector3(-28.8, 0.45, -28.0), Vector3(1.0, 0.9, 2.2), Tex.mat("wood_dark"), "wood")

	watchtower(Vector3(22, 0, -24))


## 瞭望塔：狙擊手站在上面。side 那一側掛著梯子（"e" 東、"w" 西、"n" 北、"s" 南），
## 玩家貼著梯子往前走就能爬上去；那一側的欄杆中間留了缺口。敵人不會爬梯子。
func watchtower(pos: Vector3, side := "e") -> void:
	var wood := Tex.mat("wood_dark")
	var deck_y := 4.1
	for sx in [-1.5, 1.5]:
		for sz in [-1.5, 1.5]:
			box(pos + Vector3(sx, deck_y * 0.5, sz), Vector3(0.3, deck_y, 0.3), wood, "wood")
			decor(pos + Vector3(sx, deck_y + 1.3, sz), Vector3(0.14, 2.4, 0.14), wood)
	box(pos + Vector3(0, deck_y, 0), Vector3(3.6, 0.25, 3.6), wood, "wood")
	decor(pos + Vector3(0, deck_y + 2.55, 0), Vector3(4.2, 0.16, 4.2), Tex.mat("roof"))
	var ry := deck_y + 0.6
	for s in ["n", "s", "w", "e"]:
		var d := side_vec(s)
		# 這一側的欄杆與斜撐是沿著 X 還是沿著 Z
		var along_x := absf(d.z) > 0.5
		var lat := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
		if s != side:
			box(pos + d * 1.72 + Vector3(0, ry, 0), lat * 3.6 + (Vector3.ONE - lat) * Vector3(0.12, 0.95, 0.12), wood, "wood")
			var tilt := 48.0 if (d.x + d.z) < 0.0 else -48.0
			decor(pos + d * 1.5 + Vector3(0, 2.0, 0), lat * 3.6 + (Vector3.ONE - lat) * 0.12, wood,
				Vector3(0, 0, tilt) if along_x else Vector3(tilt, 0, 0))
			continue
		# 掛梯子的這一側：欄杆只留兩邊，中間 1.2 公尺是上下平台的缺口
		for k in [-1.2, 1.2]:
			box(pos + d * 1.72 + lat * k + Vector3(0, ry, 0), lat * 1.2 + (Vector3.ONE - lat) * Vector3(0.12, 0.95, 0.12),
				wood, "wood")
		# 梯子：兩根直桿（高出平台一截當扶手）加橫檔，沒有碰撞，攀爬由 Player 依 ladders 處理
		var rail_h := deck_y + 1.1
		for k2 in [-0.4, 0.4]:
			decor(pos + d * 1.9 + lat * k2 + Vector3(0, rail_h * 0.5, 0), Vector3(0.08, rail_h, 0.08), wood)
		for i in 10:
			decor(pos + d * 1.9 + Vector3(0, 0.35 + i * 0.42, 0), lat * 0.8 + (Vector3.ONE - lat) * 0.06, wood)
		ladders.append({
			"pos": pos + d * 1.9, "out": d, "lat": lat,
			"base": pos.y, "top": pos.y + deck_y + 0.125 + 0.05,
		})


## 方位代號對應的水平方向（"e" 東 +X、"w" 西 -X、"n" 北 -Z、"s" 南 +Z）
static func side_vec(side: String) -> Vector3:
	match side:
		"w":
			return Vector3(-1, 0, 0)
		"n":
			return Vector3(0, 0, -1)
		"s":
			return Vector3(0, 0, 1)
	return Vector3(1, 0, 0)


## p（腳底的位置）是不是在某一座梯子的攀爬範圍裡。不在就回傳空的 Dictionary。
## 範圍：梯子外側 0.95 公尺到內側 0.2 公尺（踏上平台的那一步）、左右 0.55 公尺、從地面到平台。
func ladder_at(p: Vector3) -> Dictionary:
	for l in ladders:
		var rel: Vector3 = p - l["pos"]
		var out: Vector3 = l["out"]
		var lat: Vector3 = l["lat"]
		var along := rel.dot(out)
		if along < -0.2 or along > 0.95 or absf(rel.dot(lat)) > 0.55:
			continue
		if p.y < float(l["base"]) - 0.3 or p.y > float(l["top"]) + 0.2:
			continue
		return l
	return {}


# ================================================================ 遠景

## 牆外的遠方建築，純粹增加景深
func skyline(mats: Array) -> void:
	for i in 22:
		var ang := float(i) / 22.0 * TAU + rng.randf_range(-0.08, 0.08)
		var dist := rng.randf_range(40.0, 52.0)
		var h := rng.randf_range(9.0, 17.0)
		var w := rng.randf_range(7.0, 13.0)
		var m := Tex.mat(mats[i % mats.size()])
		decor(Vector3(cos(ang) * dist, h * 0.5, sin(ang) * dist), Vector3(w, h, w), m,
			Vector3(0, rng.randf_range(0.0, 90.0), 0), null, false)
	# 一座高塔當作地標
	decor(Vector3(-38, 11, -40), Vector3(4, 22, 4), Tex.mat("plaster_b"), Vector3.ZERO, null, false)
	decor(Vector3(-38, 23, -40), Vector3(5, 1.2, 5), Tex.mat("plaster_c"), Vector3.ZERO, null, false)


# ================================================================ 導航網格

## 依場景的靜態碰撞體烘焙導航網格，敵人才知道怎麼繞過牆和掩體
func _bake_navigation() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.25
	nm.agent_max_slope = 40.0
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, nav_region)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	nav_region.navigation_mesh = nm
