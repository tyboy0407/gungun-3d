@tool
class_name LevelCity
extends RefCounted
## 大型地圖「廢墟都市」：被戰火燒毀的大都會，可活動範圍 ±56（面積是一般地圖的三倍多）。
## 三條南北向大道（x = -28、0、28）和三條東西向街道（z = -28、0、28）把城市切成十六個街區，
## 玩家從南端的中央大道出發，一路打到最北邊的議會大樓。
##
##            西二 (x -56~-32)   西一 (x -24~-4)    東一 (x 4~24)      東二 (x 32~56)
##   北二     工地                議會大樓（橫跨中央兩個街區，屋頂有狙擊手）   檢查哨（哨塔）
##   北一     倉庫（可進入）      公園、噴水池        立體停車場（兩層）  殘樓
##   南一     公寓廢墟（可進入）  塌樓瓦礫堆（高台）  銀行（可進入）      市集
##   南二     殘樓                商店（可進入）      停車場              殘樓
##
## 出生點的順序很重要：守軍 30 人時取前 30 個，所以前面的要平均分布在整張地圖上。

static func build(l: Level) -> void:
	_ground(l)
	l.border("ruin_a", 9.0, 16.0, "stone", 14.0)
	_facades(l)
	_row_south(l)
	_row_mid_south(l)
	_row_mid_north(l)
	_row_north(l)
	_streets(l)
	_skyline(l)
	_lights(l)

	l.player_spawn = Vector3(0, 0.1, 52)
	# ---- 前 30 個：平均分布在整座城市 ----
	l.add_spawn("rifle", Vector3(-3, 0.1, 31), [Vector3(-10, 0.1, 28)])
	l.add_spawn("shotgun", Vector3(-15, 0.1, 42), [Vector3(-11, 0.1, 44)])
	l.add_spawn("rifle", Vector3(14, 0.1, 44), [Vector3(17, 0.1, 40)])
	l.add_spawn("rifle", Vector3(-28, 0.1, 38), [Vector3(-28, 0.1, 30)])
	l.add_spawn("rifle", Vector3(-40, 0.1, 10), [Vector3(-40, 0.1, 18)])
	l.add_spawn("rifle", Vector3(-15, 1.75, 12), [Vector3(-11, 1.75, 17), Vector3(-19, 1.75, 17)])
	l.add_spawn("sniper", Vector3(-20, 1.75, 10), [], true, 180.0)
	l.add_spawn("rifle", Vector3(10, 0.1, 14), [Vector3(18, 0.1, 18)])
	l.add_spawn("rifle", Vector3(38, 0.1, 18), [Vector3(44, 0.1, 20)])
	l.add_spawn("rifle", Vector3(0, 0.1, 12), [Vector3(-2, 0.1, 20)])
	l.add_spawn("shotgun", Vector3(28, 0.1, 14), [Vector3(28, 0.1, 6)])
	l.add_spawn("rifle", Vector3(-14, 0.1, 0), [Vector3(-22, 0.1, 1)])
	l.add_spawn("rifle", Vector3(14, 0.1, -1), [Vector3(22, 0.1, -1.5)])
	l.add_spawn("shotgun", Vector3(5, 0.1, 3), [Vector3(-5, 0.1, -3)])
	l.add_spawn("rifle", Vector3(-45, 0.1, -14), [Vector3(-40, 0.1, -9)])
	l.add_spawn("rifle", Vector3(-14, 0.1, -10), [Vector3(-9, 0.1, -18)])
	l.add_spawn("rifle", Vector3(10, 1.75, -14), [Vector3(15.5, 1.75, -12.5)])
	l.add_spawn("sniper", Vector3(18, 3.35, -18), [], true, 180.0)
	l.add_spawn("rifle", Vector3(34, 0.1, -14), [Vector3(34, 0.1, -6)])
	l.add_spawn("rifle", Vector3(28, 0.1, -14), [Vector3(28, 0.1, -22)])
	l.add_spawn("rifle", Vector3(-10, 0.1, -28), [Vector3(-20, 0.1, -28)])
	l.add_spawn("shotgun", Vector3(5, 0.1, -30), [Vector3(12, 0.1, -28)])
	l.add_spawn("rifle", Vector3(40, 0.1, -28), [Vector3(50, 0.1, -28)])
	l.add_spawn("rifle", Vector3(-44, 0.1, -38), [Vector3(-38, 0.1, -48)])
	l.add_spawn("rifle", Vector3(-6, 0.1, -36), [Vector3(6, 0.1, -36)])
	l.add_spawn("rifle", Vector3(-12, 0.1, -46), [Vector3(-4, 0.1, -48)])
	l.add_spawn("shotgun", Vector3(12, 0.1, -46), [Vector3(4, 0.1, -50)])
	l.add_spawn("sniper", Vector3(-10, 6.95, -41.6), [], true, 180.0)
	l.add_spawn("sniper", Vector3(10, 6.95, -41.6), [], true, 180.0)
	l.add_spawn("sniper", Vector3(50, 4.4, -50), [], true, 135.0)
	# ---- 之後的：守軍更多時才會用到 ----
	l.add_spawn("rifle", Vector3(28, 0.1, 40), [Vector3(28, 0.1, 30)])
	l.add_spawn("shotgun", Vector3(-34, 0.1, 50), [Vector3(-30, 0.1, 46)])
	l.add_spawn("shotgun", Vector3(-50, 0.1, 15), [Vector3(-50, 0.1, 9)])
	l.add_spawn("shotgun", Vector3(14, 0.1, 9), [Vector3(9, 0.1, 10)])
	l.add_spawn("rifle", Vector3(40, 0.1, 8), [Vector3(36, 0.1, 12)])
	l.add_spawn("rifle", Vector3(-28, 0.1, 0), [Vector3(-28, 0.1, -10)])
	l.add_spawn("shotgun", Vector3(-47, 0.1, -19), [Vector3(-47, 0.1, -9)])
	l.add_spawn("rifle", Vector3(-18, 0.1, -19), [Vector3(-20, 0.1, -9)])
	l.add_spawn("shotgun", Vector3(17, 0.1, -7.5), [Vector3(22, 0.1, -5.5)])
	l.add_spawn("rifle", Vector3(-42, 0.1, -28), [Vector3(-50, 0.1, -28)])
	l.add_spawn("shotgun", Vector3(-50, 0.1, -50), [Vector3(-44, 0.1, -52)])
	l.add_spawn("rifle", Vector3(0, 0.1, -49), [Vector3(-10, 0.1, -52)])
	l.add_spawn("rifle", Vector3(40, 0.1, -40), [Vector3(46, 0.1, -44)])
	l.add_spawn("shotgun", Vector3(44, 0.1, -50), [Vector3(38, 0.1, -52)])
	l.add_spawn("rifle", Vector3(22, 0.1, -36), [Vector3(22, 0.1, -46)])
	l.add_spawn("rifle", Vector3(-22, 0.1, -36), [Vector3(-22, 0.1, -46)])


# ================================================================ 共用積木

static func _ground(l: Level) -> void:
	l.ground("concrete", "stone")
	# 柏油路：三條大道整條鋪，橫街在大道之間一段一段鋪（避免兩層路面疊在一起閃爍）
	l.patch(-4, 4, -32, 56, "asphalt")
	l.patch(-32, -24, -56, 56, "asphalt")
	l.patch(24, 32, -56, 56, "asphalt")
	for z in [-28.0, 0.0, 28.0]:
		var cz: float = z
		for seg in [[-56.0, -32.0], [-24.0, -4.0], [4.0, 24.0], [32.0, 56.0]]:
			var s: Array = seg
			l.patch(s[0], s[1], cz - 4.0, cz + 4.0, "asphalt")
	# 議會前的廣場鋪石
	l.patch(-24, 24, -40, -32, "paving")
	# 中央大道褪色的分隔線
	var paint := Tex.mat("plaster_b")
	for i in 11:
		var p := -22.0 + i * 7.0
		if absf(p) < 5.0 or absf(p - 28.0) < 5.0:
			continue
		l.decor(Vector3(0, 0.025, p), Vector3(0.18, 0.01, 2.4), paint, Vector3.ZERO, null, false)


## 外牆（整圈殘樓）內側的兩排窗帶
static func _facades(l: Level) -> void:
	var win := Tex.mat("window")
	for wy in [3.0, 6.4]:
		var y: float = wy
		l.decor(Vector3(0, y, -55.96), Vector3(108, 1.3, 0.08), win, Vector3.ZERO, null, false)
		l.decor(Vector3(0, y, 55.96), Vector3(108, 1.3, 0.08), win, Vector3.ZERO, null, false)
		l.decor(Vector3(-55.96, y, 0), Vector3(0.08, 1.3, 108), win, Vector3.ZERO, null, false)
		l.decor(Vector3(55.96, y, 0), Vector3(0.08, 1.3, 108), win, Vector3.ZERO, null, false)


## 不能進入的實心大樓：每層樓一圈窗帶。broken = 樓頂被炸得參差不齊。
static func _tower(l: Level, x0: float, x1: float, z0: float, z1: float, h: float, mat_name: String,
		broken := false) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var w := x1 - x0
	var d := z1 - z0
	var m := Tex.mat(mat_name)
	l.box(Vector3(cx, h * 0.5, cz), Vector3(w, h, d), m)
	var win := Tex.mat("window")
	var floors := int((h - 1.0) / 3.2)
	for f in floors:
		var wy := 2.0 + f * 3.2
		l.decor(Vector3(cx, wy, z0 - 0.03), Vector3(w - 1.6, 1.3, 0.08), win, Vector3.ZERO, null, false)
		l.decor(Vector3(cx, wy, z1 + 0.03), Vector3(w - 1.6, 1.3, 0.08), win, Vector3.ZERO, null, false)
		l.decor(Vector3(x0 - 0.03, wy, cz), Vector3(0.08, 1.3, d - 1.6), win, Vector3.ZERO, null, false)
		l.decor(Vector3(x1 + 0.03, wy, cz), Vector3(0.08, 1.3, d - 1.6), win, Vector3.ZERO, null, false)
	if broken:
		# 殘存的牆角與露出來的樓板
		l.decor(Vector3(x0 + w * 0.2, h + 1.6, z0 + d * 0.2), Vector3(w * 0.4, 3.2, d * 0.4), m)
		l.decor(Vector3(x1 - w * 0.15, h + 0.8, z1 - d * 0.25), Vector3(w * 0.3, 1.6, d * 0.5), m)
		l.decor(Vector3(cx, h + 0.1, cz), Vector3(w * 0.9, 0.2, d * 0.9), Tex.mat("concrete"))
	else:
		l.decor(Vector3(cx, h + 0.12, cz), Vector3(w + 0.5, 0.24, d + 0.5), Tex.mat("concrete"))


## 可以進入的建築。四面牆各自指定開口：北、南兩面用 x 座標，西、東兩面用 z 座標，
## 每個開口是 [起點, 終點, 窗台高, 門楣高]。roof = false 是屋頂塌掉的廢墟。y0 是地板的高度（蓋在平台上時用）。
static func _house(l: Level, x0: float, x1: float, z0: float, z1: float, h: float, mat_name: String,
		north: Array, south: Array, west: Array, east: Array, roof := true, t := 0.4, y0 := 0.0) -> void:
	var m := Tex.mat(mat_name)
	l.wall_x(x0, x1, z0, h, m, north, t, y0)
	l.wall_x(x0, x1, z1, h, m, south, t, y0)
	l.wall_z(x0, z0, z1, h, m, west, t, y0)
	l.wall_z(x1, z0, z1, h, m, east, t, y0)
	if roof:
		l.box(Vector3((x0 + x1) * 0.5, y0 + h + 0.15, (z0 + z1) * 0.5), Vector3(x1 - x0 + 0.8, 0.3, z1 - z0 + 0.8),
			Tex.mat("roof"), "metal")


## 一堆瓦礫（矮掩體）
static func _rubble(l: Level, x: float, z: float, s := 1.0, y := 0.0) -> void:
	var m := Tex.mat("concrete")
	var rot := l.rng.randf_range(0.0, 90.0)
	l.box(Vector3(x, y + 0.45 * s, z), Vector3(2.6, 0.9, 1.8) * s, m, "stone", Vector3(0, rot, 0))
	l.decor(Vector3(x + 0.9 * s, y + 0.25 * s, z + 1.1 * s), Vector3(1.2, 0.5, 0.9) * s, Tex.mat("ruin_a"),
		Vector3(8, rot + 30.0, 6), null, false)
	l.decor(Vector3(x - 0.7 * s, y + 1.0 * s, z - 0.2 * s), Vector3(0.9, 0.5, 1.1) * s, m,
		Vector3(-10, rot + 60.0, 12), null, false)


## 被燒毀的公車（大型掩體）
static func _bus(l: Level, x: float, z: float, rot_y: float) -> void:
	l.box(Vector3(x, 1.45, z), Vector3(2.5, 2.9, 9.0), Tex.mat("soot"), "metal", Vector3(0, rot_y, 0))
	var n := Node3D.new()
	n.position = Vector3(x, 0, z)
	n.rotation_degrees = Vector3(0, rot_y, 0)
	l.nav_region.add_child(n)
	l.decor(Vector3(-1.27, 1.9, 0), Vector3(0.05, 0.9, 7.6), Tex.mat("window"), Vector3.ZERO, n, false)
	l.decor(Vector3(1.27, 1.9, 0), Vector3(0.05, 0.9, 7.6), Tex.mat("window"), Vector3.ZERO, n, false)
	l.decor(Vector3(0, 0.6, 0), Vector3(2.56, 0.3, 9.06), Tex.mat("rust_plain"), Vector3.ZERO, n, false)


## 被擊毀的戰車：城市正中央的地標，也是很大的掩體
static func _tank(l: Level, pos: Vector3, rot_y: float) -> void:
	var t := Node3D.new()
	t.position = pos
	t.rotation_degrees = Vector3(0, rot_y, 0)
	l.nav_region.add_child(t)
	var olive := Tex.mat("olive")
	var dark := Tex.mat("metal_dark")
	l.box(Vector3(0, 0.55, 0), Vector3(3.4, 1.1, 6.4), dark, "metal", Vector3.ZERO, t)        # 履帶
	l.box(Vector3(0, 1.25, 0.2), Vector3(3.0, 0.7, 5.6), olive, "metal", Vector3.ZERO, t)     # 車身
	l.box(Vector3(0, 1.95, 0.4), Vector3(2.2, 0.8, 2.6), olive, "metal", Vector3(0, 24, 0), t)  # 砲塔
	l.cyl(Vector3(-1.2, 2.0, -2.2), 0.13, 4.2, dark, "metal", false, Vector3(84, 24, 0), t)   # 砲管
	l.decor(Vector3(0.5, 2.45, 0.7), Vector3(0.7, 0.2, 0.7), dark, Vector3(0, 24, 0), t)


## 垃圾子車
static func _dumpster(l: Level, x: float, z: float, rot_y := 0.0) -> void:
	l.box(Vector3(x, 0.65, z), Vector3(2.0, 1.3, 1.1), Tex.mat("machine"), "metal", Vector3(0, rot_y, 0))


# ================================================================ 南二排（z 32~56）：出發點附近

static func _row_south(l: Level) -> void:
	# 西二：殘樓
	_tower(l, -54, -36, 36, 54, 16.0, "ruin_a", true)
	# 東二：燒黑的大樓
	_tower(l, 36, 54, 36, 54, 12.0, "soot")

	# 西一：商店 x -22~-8、z 36~48
	_house(l, -22, -8, 36, 48, 3.6, "plaster_e",
		[[-17.0, -14.5, 0.0, 2.6], [-12.5, -10.0, 1.0, 2.4]],
		[[-18.0, -15.5, 1.0, 2.4]],
		[[42.0, 44.5, 0.0, 2.6]],
		[[40.0, 42.5, 0.0, 2.6]])
	var wood := Tex.mat("wood_dark")
	l.box(Vector3(-18.0, 0.95, 46.6), Vector3(5.0, 1.9, 0.6), wood, "wood")          # 貨架
	l.box(Vector3(-20.6, 0.95, 39.2), Vector3(0.6, 1.9, 3.0), wood, "wood")
	l.box(Vector3(-11.0, 0.5, 38.2), Vector3(3.0, 1.0, 0.8), wood, "wood")           # 櫃台
	l.crate(-9.4, 46.6, 1.1, 0.0, 14.0)
	l.lamp(Vector3(-15, 3.0, 42), 1.2, 9.0)
	# 商店後巷
	_dumpster(l, -19.0, 51.5)
	_dumpster(l, -11.0, 52.5, 90.0)
	l.barrel(-7.0, 50.0, "barrel_blue")
	l.crate(-6.6, 34.0, 1.2, 0.0, 10.0)

	# 東一：停車場
	var brick := Tex.mat("ruin_b")
	l.wall_x(5, 23, 33, 1.0, brick, [[12.0, 16.0, 0.0, 1.0]], 0.4)
	LevelTown._car(l, 8.0, 38.0, 2.0, "car_a")
	LevelTown._car(l, 11.5, 38.3, 178.0, "car_c")
	LevelTown._car(l, 20.5, 37.5, 6.0, "car_b")
	LevelTown._car(l, 8.0, 50.0, 184.0, "car_b")
	LevelTown._car(l, 14.0, 50.5, 4.0, "car_a")
	LevelTown._car(l, 21.0, 46.5, 92.0, "car_c")
	l.box(Vector3(22.0, 1.3, 53.2), Vector3(2.4, 2.6, 2.4), Tex.mat("plaster_d"))     # 收費亭
	l.decor(Vector3(22.0, 2.7, 53.2), Vector3(3.0, 0.16, 3.0), Tex.mat("roof"))
	_rubble(l, 6.5, 44.5)


# ================================================================ 南一排（z 4~24）

static func _row_mid_south(l: Level) -> void:
	# ---- 西二：公寓廢墟 x -54~-36、z 6~22（西半邊還有樓板，東半邊屋頂塌了）----
	_house(l, -54, -36, 6, 22, 4.2, "ruin_a",
		[[-50.0, -47.5, 0.0, 2.6], [-42.0, -40.0, 1.0, 2.4]],
		[[-52.0, -49.5, 0.0, 2.6], [-41.0, -39.0, 1.0, 2.4]],
		[],
		[[9.0, 11.5, 0.0, 2.6], [16.0, 18.0, 1.0, 2.4]], false)
	l.wall_z(-45, 6, 22, 4.2, Tex.mat("ruin_a"), [[12.5, 15.0, 0.0, 2.6]], 0.3)
	l.box(Vector3(-49.6, 4.35, 14), Vector3(9.0, 0.3, 16.4), Tex.mat("concrete"))
	var canvas := Tex.mat("canvas")
	l.box(Vector3(-52.6, 0.4, 19.4), Vector3(1.0, 0.8, 2.2), canvas, "wood")          # 床
	l.box(Vector3(-46.2, 0.45, 8.0), Vector3(1.0, 0.9, 2.0), Tex.mat("wood_dark"), "wood")
	_rubble(l, -38.4, 20.2, 0.8)
	l.crate(-37.4, 7.4, 1.1)
	l.lamp(Vector3(-49.5, 3.4, 14), 0.9, 8.0)

	# ---- 西一：塌樓的瓦礫堆（高 1.6 的平台）x -22~-8、z 8~20，南邊和東邊各有一道坡 ----
	l.platform(-22, -8, 8, 20, "ruin_a", "concrete")
	l.ramp(-15.0, 23.0, "n", "concrete")
	l.ramp(-5.0, 14.0, "w", "concrete")
	var y := 1.62
	var ruin := Tex.mat("ruin_a")
	l.wall_x(-22, -18, 8.2, 1.0, ruin, [], 0.4, y)
	l.wall_x(-12, -8, 8.2, 1.0, ruin, [], 0.4, y)
	l.wall_z(-21.8, 8, 14, 1.0, ruin, [], 0.4, y)
	l.wall_z(-21.8, 16, 20, 2.4, ruin, [], 0.4, y)
	for p in [Vector3(-20.5, 0, 18.6), Vector3(-9.5, 0, 9.6), Vector3(-9.5, 0, 18.6)]:
		var pp: Vector3 = p
		var ph := l.rng.randf_range(2.2, 3.6)
		l.box(Vector3(pp.x, y + ph * 0.5, pp.z), Vector3(0.7, ph, 0.7), Tex.mat("concrete"))
	l.sandbags(-19.6, 19.3, 3.0, true, y)
	l.sandbags(-10.6, 19.3, 2.6, true, y)
	l.crate(-18.0, 11.5, 1.2, y)
	_rubble(l, -13.5, 9.8, 0.8, y)

	# ---- 東一：銀行 x 6~22、z 6~22，牆很厚 ----
	_house(l, 6, 22, 6, 22, 5.0, "plaster_b",
		[[9.0, 11.0, 1.1, 2.6], [17.0, 19.0, 1.1, 2.6]],
		[[16.0, 18.5, 0.0, 2.8], [9.0, 11.0, 1.1, 2.6]],
		[[12.5, 15.5, 0.0, 3.2]],
		[[15.0, 17.5, 0.0, 2.6]], true, 0.6)
	l.box(Vector3(11.0, 0.55, 18.6), Vector3(6.0, 1.1, 0.8), Tex.mat("wood_dark"), "wood")    # 櫃台
	l.box(Vector3(19.3, 1.5, 8.3), Vector3(4.4, 3.0, 3.4), Tex.mat("metal_dark"), "metal")    # 金庫
	l.box(Vector3(10.0, 2.5, 11.6), Vector3(0.7, 5.0, 0.7), Tex.mat("concrete"))
	l.box(Vector3(16.0, 2.5, 13.4), Vector3(0.7, 5.0, 0.7), Tex.mat("concrete"))
	l.lamp(Vector3(14, 4.2, 14), 1.3, 11.0)

	# ---- 東二：市集 ----
	l.stall(37.0, 9.0, "cloth_red")
	l.stall(43.0, 15.0, "cloth_blue", false)
	l.stall(37.0, 21.0, "cloth_blue")
	l.container(50.0, 19.0, true, "red")
	l.crate(46.0, 21.8, 1.3)
	l.crate(47.4, 22.0, 1.0, 0.0, 16.0)
	l.barrel(34.0, 15.0, "barrel_blue")
	l.barrel(34.6, 15.7)
	_tower(l, 46, 54, 5.5, 13, 9.0, "ruin_b", true)


# ================================================================ 北一排（z -24~-4）

static func _row_mid_north(l: Level) -> void:
	# ---- 西二：倉庫 x -54~-36、z -22~-6，東面是大門 ----
	_house(l, -54, -36, -22, -6, 6.0, "sheet",
		[[-42.0, -39.5, 0.0, 2.6]],
		[[-50.0, -47.5, 0.0, 2.6]],
		[],
		[[-16.0, -11.0, 0.0, 4.0]])
	l.container(-51.6, -14.0, false, "blue")
	l.box(Vector3(-46.0, 1.2, -20.8), Vector3(5.0, 2.4, 0.8), Tex.mat("wood_dark"), "wood")   # 貨架
	l.crate(-38.0, -20.5, 1.3)
	l.crate(-38.0, -19.1, 1.0, 0.0, 12.0)
	l.crate(-38.0, -20.5, 1.0, 1.3, 20.0)
	l.crate(-42.5, -8.0, 1.3, 0.0, 8.0)
	l.crate(-53.0, -7.4, 1.2)
	l.barrel(-37.2, -7.2, "barrel_red")
	l.lamp(Vector3(-45, 5.2, -10), 1.3, 11.0)
	l.lamp(Vector3(-45, 5.2, -18), 1.3, 11.0)

	# ---- 西一：公園 ----
	l.patch(-22, -6, -22, -6, "grass_dry", "sand")
	var stone := Tex.mat("concrete")
	l.cyl(Vector3(-14, 0.4, -14), 2.4, 0.8, stone, "stone")                            # 噴水池
	l.cyl(Vector3(-14, 0.81, -14), 2.1, 0.02, Tex.mat("water"), "stone", false)
	l.cyl(Vector3(-14, 1.3, -14), 0.35, 2.6, stone, "stone")
	for p in [Vector2(-21, -21), Vector2(-7, -7.5), Vector2(-7.5, -20.5), Vector2(-20.5, -7.5)]:
		var tp: Vector2 = p
		LevelFarm._tree(l, tp.x, tp.y, l.rng.randf_range(3.6, 5.2))
	l.box(Vector3(-18.5, 0.3, -14), Vector3(0.7, 0.6, 2.4), Tex.mat("wood_dark"), "wood")     # 長椅
	l.box(Vector3(-9.5, 0.3, -14), Vector3(0.7, 0.6, 2.4), Tex.mat("wood_dark"), "wood")
	l.box(Vector3(-9.0, 1.1, -10.0), Vector3(1.6, 2.2, 1.6), stone)                    # 銅像的基座
	l.decor(Vector3(-9.0, 3.0, -10.0), Vector3(0.6, 1.6, 0.5), Tex.mat("metal_dark"))
	l.box(Vector3(-14, 0.5, -21.5), Vector3(8.0, 1.0, 0.5), Tex.mat("ruin_b"))         # 矮牆
	l.box(Vector3(-21.5, 0.5, -14), Vector3(0.5, 1.0, 8.0), Tex.mat("ruin_b"))

	# ---- 東一：立體停車場 x 6~22、z -22~-10（第一層高 1.6，東北角還有第二層）----
	l.platform(6, 22, -22, -10, "concrete", "concrete")
	l.ramp(10.0, -7.0, "n", "concrete")
	l.platform(14, 22, -22, -14, "concrete", "concrete", 1.6)
	l.ramp(11.0, -18.0, "e", "concrete", 1.6)
	var y := 1.62
	var y2 := 3.22
	l.wall_x(6, 8, -10.2, 0.9, stone, [], 0.4, y)
	l.wall_x(12, 22, -10.2, 0.9, stone, [], 0.4, y)
	l.wall_z(6.2, -22, -10, 0.9, stone, [], 0.4, y)
	l.wall_z(21.8, -14, -10, 0.9, stone, [], 0.4, y)
	l.wall_x(6, 14, -21.8, 0.9, stone, [], 0.4, y)
	l.wall_x(14, 22, -14.2, 0.9, stone, [], 0.4, y2)
	l.wall_z(21.8, -22, -14, 0.9, stone, [], 0.4, y2)
	l.wall_x(14, 22, -21.8, 0.9, stone, [], 0.4, y2)
	l.wall_z(14.2, -16, -14, 0.9, stone, [], 0.4, y2)
	LevelTown._car(l, 19.5, -11.6, 90.0, "car_c", y)
	l.crate(7.4, -20.4, 1.2, y)
	l.box(Vector3(7.0, y + 1.6, -11.2), Vector3(0.5, 3.2, 0.5), stone)
	l.box(Vector3(13.0, y + 1.6, -11.2), Vector3(0.5, 3.2, 0.5), stone)
	l.decor(Vector3(10.0, y + 3.3, -14.0), Vector3(7.0, 0.3, 6.0), stone, Vector3(0, 0, 5))
	l.sandbags(18.0, -14.9, 3.0, true, y2, 0.7)

	# ---- 東二：兩棟殘樓，中間一條窄巷 ----
	_tower(l, 36, 45, -22, -6, 20.0, "ruin_b")
	_tower(l, 48, 54, -22, -12, 10.0, "ruin_a", true)
	_dumpster(l, 51.0, -8.5)
	_rubble(l, 50.0, -5.6, 0.9)


# ================================================================ 北二排（z -56~-32）

static func _row_north(l: Level) -> void:
	var stone := Tex.mat("concrete")
	# ---- 西二：蓋到一半的工地 ----
	for px in [-53.0, -47.0, -41.0]:
		for pz in [-53.0, -47.0, -41.0]:
			l.box(Vector3(px, 2.0, pz), Vector3(0.6, 4.0, 0.6), stone)
	l.box(Vector3(-47, 4.15, -47), Vector3(13.0, 0.3, 13.0), stone)
	l.cyl(Vector3(-37.0, 0.7, -36.2), 0.7, 5.0, stone, "stone", true, Vector3(0, 0, 90))      # 水泥管
	l.cyl(Vector3(-37.0, 0.7, -37.8), 0.7, 5.0, stone, "stone", true, Vector3(0, 0, 90))
	LevelBase._hesco(l, -46.0, -34.4, 4)
	l.crate(-36.6, -52.0, 1.3)
	l.crate(-36.7, -50.6, 1.0, 0.0, 16.0)
	# 塔式起重機（純裝飾，底座有碰撞）
	var yellow := Tex.mat("yellow_paint")
	l.box(Vector3(-54.0, 13.0, -35.0), Vector3(1.2, 26.0, 1.2), yellow, "metal")
	l.decor(Vector3(-46.0, 25.4, -35.0), Vector3(24.0, 0.8, 0.8), yellow, Vector3.ZERO, null, false)
	l.decor(Vector3(-54.0, 26.6, -35.0), Vector3(2.0, 1.6, 2.0), yellow, Vector3.ZERO, null, false)

	# ---- 中央：議會大樓 x -20~20、z -54~-40 ----
	_house(l, -20, 20, -54, -40, 6.5, "plaster_b",
		[],
		[[-12.0, -9.5, 0.0, 2.8], [-2.0, 2.0, 0.0, 3.6], [9.5, 12.0, 0.0, 2.8],
			[-7.0, -5.0, 1.2, 3.0], [5.0, 7.0, 1.2, 3.0], [-17.0, -15.0, 1.2, 3.0], [15.0, 17.0, 1.2, 3.0]],
		[[-49.0, -46.5, 0.0, 2.8]],
		[[-49.0, -46.5, 0.0, 2.8]], false, 0.6)
	l.box(Vector3(0, 6.65, -47), Vector3(40.8, 0.3, 14.8), stone)                      # 屋頂（狙擊手站在上面）
	# 門廊：六根柱子撐著的橫樑
	for cx in [-15.0, -9.0, -3.0, 3.0, 9.0, 15.0]:
		var x: float = cx
		l.cyl(Vector3(x, 3.25, -38.4), 0.45, 6.5, Tex.mat("plaster_b"), "stone")
	l.decor(Vector3(0, 6.9, -38.7), Vector3(34.0, 0.8, 2.6), Tex.mat("plaster_b"))
	l.decor(Vector3(0, 7.9, -39.2), Vector3(16.0, 1.2, 1.4), Tex.mat("plaster_b"))
	# 室內：柱子、講台、長椅
	for px in [-8.0, 8.0]:
		for pz in [-44.5, -50.0]:
			l.box(Vector3(px, 3.25, pz), Vector3(0.8, 6.5, 0.8), stone)
	l.box(Vector3(0, 0.3, -52.6), Vector3(10.0, 0.6, 2.0), Tex.mat("wood_dark"), "wood")
	l.box(Vector3(-5.0, 0.35, -45.0), Vector3(5.0, 0.7, 0.7), Tex.mat("wood_dark"), "wood")
	l.box(Vector3(5.0, 0.35, -45.0), Vector3(5.0, 0.7, 0.7), Tex.mat("wood_dark"), "wood")
	l.box(Vector3(-16.0, 0.45, -52.4), Vector3(3.0, 0.9, 1.2), Tex.mat("wood_dark"), "wood")
	l.crate(16.5, -52.2, 1.3)
	l.crate(17.9, -52.4, 1.0, 0.0, 12.0)
	l.decor(Vector3(0, 4.2, -53.65), Vector3(3.0, 4.0, 0.06), Tex.mat("banner"), Vector3.ZERO, null, false)
	l.lamp(Vector3(-10, 5.4, -47), 1.4, 13.0)
	l.lamp(Vector3(10, 5.4, -47), 1.4, 13.0)
	# 屋頂的沙包
	l.sandbags(-10.0, -40.5, 4.0, true, 6.8, 0.7)
	l.sandbags(10.0, -40.5, 4.0, true, 6.8, 0.7)
	# 門前廣場
	l.sandbags(-8.0, -34.0, 4.0)
	l.sandbags(8.0, -34.0, 4.0)
	LevelBase._barrier(l, -16.0, -33.4)
	LevelBase._barrier(l, 16.0, -33.4)
	for fx in [-19.0, 19.0]:
		var x2: float = fx
		l.box(Vector3(x2, 3.5, -35.0), Vector3(0.14, 7.0, 0.14), Tex.mat("metal_dark"), "metal")
		l.decor(Vector3(x2 + 0.8, 6.2, -35.0), Vector3(1.5, 1.0, 0.04), Tex.mat("banner"), Vector3.ZERO, null, false)

	# ---- 東二：檢查哨 ----
	LevelBase._hesco(l, 34.0, -33.5, 5)
	LevelBase._hesco(l, 44.0, -33.5, 5)
	LevelForest._tent(l, 38.0, -46.0, 0.0)
	LevelForest._tent(l, 44.0, -38.5, 90.0)
	l.truck(Vector3(52.0, 0, -40.0), 0.0)
	l.container(36.0, -54.6, true, "green")
	l.watchtower(Vector3(50, 0, -50))
	l.barrel(47.0, -53.0)
	l.barrel(47.7, -53.6, "barrel_blue")


# ================================================================ 街道上的掩體

static func _streets(l: Level) -> void:
	# ---- 中央大道（x -4~4）----
	l.sandbags(0.0, 47.5, 3.4)
	LevelTown._car(l, -2.4, 43.0, 8.0, "car_a")
	_bus(l, 1.2, 36.5, 68.0)
	l.truck(Vector3(2.5, 0, 25.5), 62.0)
	LevelTown._car(l, 2.5, 17.0, 172.0, "car_c")
	LevelBase._barrier(l, -2.0, 7.0)
	l.barrel(3.2, 8.4)
	_tank(l, Vector3(0, 0, 0), 30.0)
	LevelTown._car(l, -2.2, -10.0, 6.0, "car_b")
	l.container(1.5, -18.5, true, "green")
	LevelBase._barrier(l, -2.6, -25.5)
	LevelBase._barrier(l, 0.0, -25.5)
	LevelBase._barrier(l, 2.6, -25.5)
	# ---- 中央橫街（z -4~4）----
	LevelTown._car(l, -9.0, 1.8, 96.0, "car_b")
	l.sandbags(-18.0, -2.6, 3.0)
	LevelTown._car(l, 10.0, -2.0, 84.0, "car_a")
	l.container(19.0, 2.6, true, "red")
	LevelTown._car(l, -40.0, -1.5, 90.0, "car_c")
	LevelBase._barrier(l, -47.0, 1.5, 90.0)
	LevelTown._car(l, 42.0, 1.5, 100.0, "car_b")
	l.crate(50.0, -2.0, 1.3)
	l.crate(51.3, -2.2, 1.0, 0.0, 18.0)
	# ---- 南邊橫街（z 24~32）----
	LevelTown._car(l, -17.0, 29.5, 88.0, "car_a")
	l.container(14.0, 26.3, true, "blue")
	LevelTown._car(l, 42.0, 27.0, 80.0, "car_c")
	l.sandbags(-44.0, 29.0, 3.0)
	LevelBase._barrier(l, 20.5, 30.5)
	_rubble(l, 49.0, 30.0)
	_rubble(l, -51.0, 26.0)
	# ---- 北邊橫街（z -32~-24）----
	LevelTown._car(l, -14.0, -26.5, 92.0, "car_c")
	LevelTown._car(l, 18.0, -29.5, 85.0, "car_a")
	l.sandbags(44.0, -26.0, 3.0)
	l.crate(-46.0, -30.3, 1.3)
	l.crate(-47.4, -30.4, 1.0, 0.0, 14.0)
	_rubble(l, 52.0, -30.0)
	# ---- 西大道（x -32~-24）----
	LevelTown._car(l, -29.5, 16.0, 4.0, "car_b")
	l.container(-27.0, -40.0, false, "red")
	l.sandbags(-28.0, 22.5, 3.2)
	LevelBase._barrier(l, -28.0, -16.5)
	LevelTown._car(l, -26.6, 47.0, 170.0, "car_c")
	_rubble(l, -29.5, -51.0)
	# ---- 東大道（x 24~32）----
	LevelTown._car(l, 26.5, 20.0, 176.0, "car_a")
	l.sandbags(29.4, 34.5, 2.6)
	LevelTown._car(l, 29.6, -8.0, 10.0, "car_c")
	_bus(l, 27.5, -41.0, 10.0)
	LevelTown._car(l, 29.5, 49.0, 4.0, "car_b")
	_rubble(l, 26.0, -52.0)


## 圍牆外的遠方殘樓（純裝飾，增加景深）
static func _skyline(l: Level) -> void:
	var mats := ["ruin_a", "soot", "ruin_b"]
	for i in 30:
		var ang := float(i) / 30.0 * TAU + l.rng.randf_range(-0.06, 0.06)
		var dist := l.rng.randf_range(72.0, 96.0)
		var h := l.rng.randf_range(16.0, 38.0)
		var w := l.rng.randf_range(9.0, 16.0)
		var name: String = mats[i % mats.size()]
		l.decor(Vector3(cos(ang) * dist, h * 0.5, sin(ang) * dist), Vector3(w, h, w), Tex.mat(name),
			Vector3(0, l.rng.randf_range(0.0, 90.0), 0), null, false)


## 夜晚：路口的路燈與巷子裡的火桶
static func _lights(l: Level) -> void:
	l.street_lamp(4.8, 4.8)
	l.street_lamp(-4.8, -4.8)
	l.street_lamp(-5.2, 33.0)
	l.street_lamp(23.2, 23.2)
	l.street_lamp(-33.0, 5.0)
	l.street_lamp(33.0, -5.0)
	l.street_lamp(5.2, -33.0)
	l.street_lamp(-33.0, -32.8)
	l.street_lamp(33.0, 33.0)
	l.street_lamp(-23.2, -23.2)
	l.fire_barrel(-9.0, 30.6)
	l.fire_barrel(8.0, -36.6)
	l.fire_barrel(36.0, -30.8)
	l.fire_barrel(-34.5, 12.0)
	l.fire_barrel(34.4, 44.0)
