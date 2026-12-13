@tool
class_name LevelTown
extends RefCounted
## 地圖「廢墟城鎮」：十字路口把城鎮切成四個街區，巷弄狹窄、室內多，適合近距離交戰。
##
##   主街（南北向）x -4~4；橫街（東西向）z -4~4
##   西南街區：雜貨店（可進入）      東南街區：加油站、車庫（可進入）
##   西北街區：診所（可進入）        東北街區：塌陷的停車場平台（有斜坡可上）
##   橫街東端：檢查哨瞭望塔

static func build(l: Level) -> void:
	_ground(l)
	l.perimeter(["plaster_d", "brick", "plaster_e", "plaster_d", "plaster_b", "brick"])
	_block_sw(l)
	_block_se(l)
	_block_nw(l)
	_block_ne(l)
	_streets(l)
	l.skyline(["plaster_d", "plaster_e", "brick"])
	# 夜晚：路口與街邊的路燈、巷子裡的火桶
	l.street_lamp(5.2, 5.4)
	l.street_lamp(-5.2, -5.4)
	l.street_lamp(-17.5, 5.5)
	l.fire_barrel(-21.5, 19.2)

	l.player_spawn = Vector3(0, 0.1, 27)
	l.add_spawn("rifle", Vector3(-2, 0.1, 2), [Vector3(6, 0.1, 1)])
	l.add_spawn("rifle", Vector3(1.5, 0.1, -6.5), [Vector3(5.2, 0.1, -21)])
	l.add_spawn("shotgun", Vector3(-11, 0.1, 13), [Vector3(-9.5, 0.1, 11.5)])
	l.add_spawn("rifle", Vector3(-20, 0.1, 1.5), [Vector3(-10, 0.1, -1)])
	l.add_spawn("shotgun", Vector3(18, 0.1, 25), [Vector3(11, 0.1, 24)])
	l.add_spawn("rifle", Vector3(14, 0.1, 2), [Vector3(20, 0.1, -1.5)])
	l.add_spawn("rifle", Vector3(14, 1.75, -15), [Vector3(20, 1.75, -15)])
	l.add_spawn("shotgun", Vector3(-11, 0.1, -10), [Vector3(-9, 0.1, -15.5)])
	l.add_spawn("sniper", Vector3(26.5, 4.4, 0), [], true, 90.0)
	l.add_spawn("rifle", Vector3(26.5, 0.1, 12), [Vector3(26.5, 0.1, 6.5)])
	l.add_spawn("rifle", Vector3(-17.5, 0.1, 20), [Vector3(-10, 0.1, 20)])
	l.add_spawn("sniper", Vector3(20.5, 1.75, -13), [], true, 200.0)
	l.add_spawn("shotgun", Vector3(-24, 0.1, -20), [Vector3(-12, 0.1, -20)])
	l.add_spawn("rifle", Vector3(2, 0.1, -26), [Vector3(-3, 0.1, -25)])


static func _ground(l: Level) -> void:
	l.box(Vector3(0, -0.5, 0), Vector3(96, 1, 96), Tex.mat("concrete"), "stone")
	# 柏油路（頂面比人行道高 2 公分）
	l.box(Vector3(0, -0.03, 0), Vector3(8, 0.1, 60), Tex.mat("asphalt"), "stone")
	l.box(Vector3(0, -0.03, 0), Vector3(60, 0.1, 8), Tex.mat("asphalt"), "stone")
	# 褪色的分隔線
	var paint := Tex.mat("plaster_b")
	for i in 10:
		var p := -27.0 + i * 6.0
		if absf(p) < 5.0:
			continue
		l.decor(Vector3(0, 0.025, p), Vector3(0.18, 0.01, 2.2), paint, Vector3.ZERO, null, false)
		l.decor(Vector3(p, 0.025, 0), Vector3(2.2, 0.01, 0.18), paint, Vector3.ZERO, null, false)


## 一棟不能進入的實心建築，附假窗
static func _building(l: Level, x0: float, x1: float, z0: float, z1: float, h: float, mat_name: String) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	l.box(Vector3(cx, h * 0.5, cz), Vector3(x1 - x0, h, z1 - z0), Tex.mat(mat_name))
	l.decor(Vector3(cx, h + 0.12, cz), Vector3(x1 - x0 + 0.5, 0.24, z1 - z0 + 0.5), Tex.mat("concrete"))
	var win := Tex.mat("window")
	var floors := int(h / 3.0)
	for f in floors:
		var wy := 1.9 + f * 3.0
		if wy + 0.8 > h:
			break
		var nx := int((x1 - x0) / 3.2)
		for i in nx:
			var wx := x0 + (i + 0.5) * (x1 - x0) / nx
			l.decor(Vector3(wx, wy, z0 - 0.02), Vector3(1.1, 1.3, 0.06), win, Vector3.ZERO, null, false)
			l.decor(Vector3(wx, wy, z1 + 0.02), Vector3(1.1, 1.3, 0.06), win, Vector3.ZERO, null, false)
		var nz := int((z1 - z0) / 3.2)
		for i in nz:
			var wz := z0 + (i + 0.5) * (z1 - z0) / nz
			l.decor(Vector3(x0 - 0.02, wy, wz), Vector3(0.06, 1.3, 1.1), win, Vector3.ZERO, null, false)
			l.decor(Vector3(x1 + 0.02, wy, wz), Vector3(0.06, 1.3, 1.1), win, Vector3.ZERO, null, false)


## 廢棄車輛（掩體）
static func _car(l: Level, x: float, z: float, rot_y: float, paint: String, y := 0.0) -> void:
	var n := Node3D.new()
	n.position = Vector3(x, y, z)
	n.rotation_degrees = Vector3(0, rot_y, 0)
	l.nav_region.add_child(n)
	var body := Tex.mat(paint)
	l.box(Vector3(0, 0.62, 0), Vector3(1.8, 0.7, 4.2), body, "metal", Vector3.ZERO, n)
	l.box(Vector3(0, 1.22, 0.25), Vector3(1.6, 0.55, 2.1), body, "metal", Vector3.ZERO, n)
	l.decor(Vector3(0, 1.22, -0.82), Vector3(1.45, 0.42, 0.05), Tex.mat("glass"), Vector3.ZERO, n, false)
	l.decor(Vector3(0, 1.22, 1.32), Vector3(1.45, 0.42, 0.05), Tex.mat("glass"), Vector3.ZERO, n, false)
	for wx in [-0.9, 0.9]:
		for wz in [-1.35, 1.35]:
			l.cyl(Vector3(wx, 0.34, wz), 0.34, 0.24, Tex.mat("rubber"), "wood", false, Vector3(0, 0, 90), n)


# ================================================================ 西南：雜貨店

static func _block_sw(l: Level) -> void:
	var w := Tex.mat("plaster_e")
	# 雜貨店 x -16~-6、z 8~18，牆高 3.6
	l.wall_z(-6, 8, 18, 3.6, w, [[11.5, 13.7, 0.0, 2.6], [15.0, 17.0, 1.0, 2.4]], 0.4)      # 東牆：門 + 櫥窗
	l.wall_x(-16, -6, 8, 3.6, w, [[-13.5, -10.5, 1.0, 2.4]], 0.4)                            # 北牆：櫥窗
	l.wall_z(-16, 8, 18, 3.6, w, [[14.0, 16.0, 0.0, 2.6]], 0.4)                              # 西牆：後門
	l.wall_x(-16, -6, 18, 3.6, w, [], 0.4)                                                   # 南牆
	l.box(Vector3(-11, 3.75, 13), Vector3(10.8, 0.3, 10.8), Tex.mat("roof"), "metal")
	var wood := Tex.mat("wood_dark")
	l.box(Vector3(-13.5, 0.5, 10.6), Vector3(3.2, 1.0, 0.8), wood, "wood")                   # 櫃台
	l.box(Vector3(-9.0, 0.95, 16.6), Vector3(4.2, 1.9, 0.6), wood, "wood")                   # 貨架
	l.box(Vector3(-12.6, 0.95, 14.2), Vector3(0.6, 1.9, 2.6), wood, "wood")
	l.crate(-8.0, 9.6, 1.0, 0.0, 12.0)
	l.lamp(Vector3(-11, 3.0, 13), 1.2, 9.0)
	# 街區其他建築
	_building(l, -28.5, -19, 7, 17, 8.0, "plaster_d")
	_building(l, -28.5, -8, 22, 29.5, 6.5, "brick")
	# 巷子裡的雜物
	l.crate(-18.0, 9.5, 1.2)
	l.barrel(-17.0, 16.5, "barrel_blue")
	l.barrel(-25.0, 19.0)
	l.crate(-24.0, 20.5, 1.3, 0.0, 14.0)
	l.sandbags(-6.0, 21.0, 2.6, false)


# ================================================================ 東南：加油站、車庫

static func _block_se(l: Level) -> void:
	_building(l, 7, 19, 7, 17, 9.0, "plaster_d")
	# 加油站：四根柱子撐起的頂棚
	var metal := Tex.mat("metal_dark")
	for px in [22.0, 28.0]:
		for pz in [8.0, 16.0]:
			l.box(Vector3(px, 1.9, pz), Vector3(0.4, 3.8, 0.4), metal, "metal")
	l.box(Vector3(25, 3.95, 12), Vector3(8.0, 0.3, 10.0), Tex.mat("rust"), "metal")
	l.box(Vector3(25, 0.75, 10), Vector3(0.9, 1.5, 0.6), Tex.mat("barrel_red"), "metal")     # 加油機
	l.box(Vector3(25, 0.75, 14), Vector3(0.9, 1.5, 0.6), Tex.mat("barrel_red"), "metal")
	_car(l, 22.6, 12.0, 8.0, "car_b")
	l.barrel(28.6, 5.6)
	l.barrel(29.0, 6.4, "barrel_blue")
	# 車庫 x 8~22、z 21~29，牆高 4.2，北面是大門
	var w := Tex.mat("brick")
	l.wall_x(8, 22, 21, 4.2, w, [[11.5, 17.0, 0.0, 3.3]], 0.4)
	l.wall_z(8, 21, 30, 4.2, w, [[24.0, 26.0, 1.1, 2.4]], 0.4)
	l.wall_z(22, 21, 30, 4.2, w, [[23.0, 25.0, 0.0, 2.6]], 0.4)
	l.box(Vector3(15, 4.35, 25.6), Vector3(14.6, 0.3, 9.4), Tex.mat("roof"), "metal")
	l.box(Vector3(19.5, 0.45, 28.3), Vector3(3.4, 0.9, 1.0), Tex.mat("wood_dark"), "wood")   # 工作台
	l.crate(9.4, 28.0, 1.3)
	l.crate(9.3, 26.6, 1.0, 0.0, 10.0)
	l.barrel(20.8, 22.2, "barrel_blue")
	l.lamp(Vector3(15, 3.5, 25), 1.3, 10.0)
	# 車庫外
	l.crate(25.5, 26.0, 1.3, 0.0, 6.0)
	l.crate(26.8, 26.3, 1.0, 0.0, 24.0)
	l.sandbags(6.0, 19.0, 2.6, false)


# ================================================================ 西北：診所

static func _block_nw(l: Level) -> void:
	var w := Tex.mat("plaster_b")
	# 診所 x -18~-6、z -18~-7，牆高 3.6，中間有隔間
	l.wall_x(-18, -6, -7, 3.6, w, [[-13.0, -11.0, 0.0, 2.6], [-9.6, -7.6, 1.0, 2.4], [-16.6, -14.6, 1.0, 2.4]], 0.4)
	l.wall_z(-6, -18, -7, 3.6, w, [[-15.5, -13.5, 0.0, 2.6], [-11.0, -9.0, 1.0, 2.4]], 0.4)
	l.wall_x(-18, -6, -18, 3.6, w, [[-11.0, -9.0, 1.0, 2.4]], 0.4)
	l.wall_z(-18, -18, -7, 3.6, w, [[-17.0, -15.0, 0.0, 2.6]], 0.4)
	l.wall_x(-18, -6, -12.5, 3.6, w, [[-14.5, -12.5, 0.0, 2.6], [-9.5, -7.5, 0.0, 2.6]], 0.25)   # 隔間牆
	l.box(Vector3(-12, 3.75, -12.5), Vector3(12.8, 0.3, 11.8), Tex.mat("roof"), "metal")
	var wood := Tex.mat("wood_dark")
	l.box(Vector3(-16.6, 0.4, -9.6), Vector3(1.0, 0.8, 2.2), Tex.mat("canvas"), "wood")      # 病床
	l.box(Vector3(-7.4, 0.4, -16.4), Vector3(1.0, 0.8, 2.2), Tex.mat("canvas"), "wood")
	l.box(Vector3(-16.9, 0.95, -15.5), Vector3(0.6, 1.9, 2.4), wood, "wood")                 # 藥櫃
	l.box(Vector3(-10.5, 0.45, -8.3), Vector3(2.0, 0.9, 0.8), wood, "wood")
	l.lamp(Vector3(-12, 3.0, -9.8), 1.0, 8.0, Color(0.85, 0.92, 1.0))
	l.lamp(Vector3(-12, 3.0, -15.3), 1.0, 8.0, Color(0.85, 0.92, 1.0))
	# 街區其他建築
	_building(l, -28.5, -21, -17, -6, 7.0, "brick")
	_building(l, -28.5, -10, -29.5, -22, 8.5, "plaster_d")
	l.crate(-20.0, -21.2, 1.3)
	l.crate(-18.6, -21.4, 1.0, 0.0, 18.0)
	l.barrel(-7.0, -20.5)
	l.container(-7.5, -25.5, false, "blue")


# ================================================================ 東北：塌陷的停車場

static func _block_ne(l: Level) -> void:
	var stone := Tex.mat("concrete")
	var brick := Tex.mat("plaster_d")
	# 平台 x 9~23、z -22~-10、高 1.6，南側有斜坡
	l.box(Vector3(16, 0.8, -16), Vector3(14, 1.6, 12), brick)
	l.box(Vector3(16, 1.57, -16), Vector3(14, 0.1, 12), stone)
	l.box(Vector3(16, 0.645, -7), Vector3(4, 0.3, 6.21), stone, "stone", Vector3(14.93, 0, 0))
	var y := 1.62
	l.wall_x(9, 14, -10.2, 0.9, brick, [], 0.4, y)
	l.wall_x(18, 23, -10.2, 0.9, brick, [], 0.4, y)
	l.wall_x(9, 23, -21.8, 0.9, brick, [], 0.4, y)
	l.wall_z(9.2, -22, -10, 0.9, brick, [], 0.4, y)
	l.wall_z(22.8, -22, -10, 0.9, brick, [], 0.4, y)
	# 殘存的柱子與上層樓板
	for px in [10.5, 21.5]:
		for pz in [-20.5, -11.5]:
			l.box(Vector3(px, y + 1.6, pz), Vector3(0.6, 3.2, 0.6), stone)
	l.box(Vector3(13.5, y + 3.3, -18.5), Vector3(7.0, 0.3, 5.0), stone, "stone", Vector3(0, 0, -6))
	l.crate(12.0, -13.0, 1.2, y)
	l.crate(19.5, -19.5, 1.2, y, 16.0)
	l.sandbags(16.0, -13.5, 2.6, true, y)
	_car(l, 14.0, -19.0, 80.0, "car_c", y)
	# 街區其他建築
	_building(l, 25, 29.5, -28, -7, 7.5, "plaster_e")
	_building(l, 6, 21, -29.5, -25, 6.0, "brick")
	l.barrel(7.0, -23.0, "barrel_blue")
	l.crate(6.6, -6.0, 1.2, 0.0, 9.0)


# ================================================================ 街道上的掩體

static func _streets(l: Level) -> void:
	# 路口中央翻倒的軍卡
	l.truck(Vector3(1.0, 0, -1.0), 62.0)
	# 主街
	_car(l, -2.2, 17.0, 6.0, "car_a")
	_car(l, 2.4, 10.0, 172.0, "car_c")
	l.container(-1.5, 21.5, true, "green")
	l.box(Vector3(-0.5, 1.45, -15.5), Vector3(2.5, 2.9, 9.0), Tex.mat("car_b"), "metal", Vector3(0, 24, 0))   # 橫在路上的公車
	_car(l, 2.6, -22.0, 12.0, "car_a")
	l.sandbags(-2.4, -9.0, 2.8)
	l.barrel(3.4, -8.2)
	l.barrel(3.3, 5.6, "barrel_blue")
	# 橫街
	_car(l, -12.0, 2.0, 96.0, "car_b")
	_car(l, -21.0, -1.8, 84.0, "car_c")
	l.sandbags(-15.5, -2.8, 2.8, false)
	_car(l, 11.0, -1.6, 100.0, "car_a")
	l.container(18.5, 2.4, true, "red")
	l.sandbags(22.0, -2.4, 3.0, false)
	l.crate(-27.5, 3.0, 1.3)
	l.crate(-27.6, 1.6, 1.0, 0.0, 20.0)
	# 橫街東端的檢查哨
	l.watchtower(Vector3(26.5, 0, 0), "w")
