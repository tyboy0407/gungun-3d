@tool
class_name LevelFortress
extends RefCounted
## 大型地圖「山城要塞」：依山而建的層層要塞，可活動範圍 ±56（面積是一般地圖的三倍多）。
## 玩家從最南邊的山腳出發，穿過外城牆，再沿著坡道一層一層往北打上去，最頂端是主堡。
## 每一層都比前一層高 1.6 公尺，守軍躲在城垛後面居高臨下。
##
##   山腳   (z 22~56，高度 0)    ：出發點、亂石、兩間小屋、壕溝沙包
##   外城牆 (z 22)               ：中央城門（兩側門樓上有狙擊手），東西兩端各有一個缺口
##   外城   (z 0~22，高度 0)     ：兵營（可進入）、馬廄、水井、市集
##   第一層 (z -22~0，高 1.6)    ：三道坡道上來；軍械庫（可進入）、鐵匠鋪
##   第二層 (z -40~-22，高 3.2)  ：兩道坡道 + 東西兩側各一道側坡；倉庫（可進入）
##   第三層 (z -56~-40，高 4.8)  ：一道坡道 + 兩道側坡；主堡（可進入，屋頂有狙擊手）
##
## 出生點的順序很重要：守軍 36 人時取前 36 個。

const Y1 := 1.62
const Y2 := 3.22
const Y3 := 4.82


static func build(l: Level) -> void:
	l.ground("grass_dry", "sand")
	l.patch(-3.5, 3.5, 22, 56, "dirt", "sand")
	l.patch(-48, 48, 0, 22, "dirt", "sand")
	l.border("rock", 11.0, 19.0, "stone", 14.0)
	_terraces(l)
	_outer_wall(l)
	_foothill(l)
	_bailey(l)
	_tier1(l)
	_tier2(l)
	_tier3(l)
	l.far_hills("rock", 22, 84.0, 104.0, 22.0, 44.0)
	_lights(l)

	l.player_spawn = Vector3(0, 0.1, 52)
	# ---- 山腳 ----
	l.add_spawn("rifle", Vector3(-10, 0.1, 36), [Vector3(-18, 0.1, 30)])
	l.add_spawn("rifle", Vector3(12, 0.1, 30), [Vector3(20, 0.1, 34)])
	l.add_spawn("shotgun", Vector3(-28, 0.1, 42), [Vector3(-28, 0.1, 35)])
	l.add_spawn("rifle", Vector3(28, 0.1, 44), [Vector3(20, 0.1, 44)])
	l.add_spawn("rifle", Vector3(-40, 0.1, 28), [Vector3(-46, 0.1, 34)])
	# ---- 城門 ----
	l.add_spawn("sniper", Vector3(-7, 9.15, 22), [], true, 180.0)
	l.add_spawn("sniper", Vector3(7, 9.15, 22), [], true, 180.0)
	l.add_spawn("rifle", Vector3(0, 0.1, 18), [Vector3(-4, 0.1, 10)])
	# ---- 外城 ----
	l.add_spawn("rifle", Vector3(-34, 0.1, 13), [Vector3(-30, 0.1, 15)])
	l.add_spawn("shotgun", Vector3(-39, 0.1, 13), [Vector3(-36, 0.1, 11)])
	l.add_spawn("rifle", Vector3(32, 0.1, 14), [Vector3(36, 0.1, 12)])
	l.add_spawn("rifle", Vector3(-10, 0.1, 6), [Vector3(-18, 0.1, 4)])
	l.add_spawn("rifle", Vector3(14, 0.1, 4), [Vector3(22, 0.1, 6)])
	l.add_spawn("shotgun", Vector3(-46, 0.1, 14), [Vector3(-46, 0.1, 6)])
	# ---- 第一層 ----
	l.add_spawn("rifle", Vector3(-10, 1.75, -3), [Vector3(-22, 1.75, -3)])
	l.add_spawn("rifle", Vector3(10, 1.75, -3), [Vector3(22, 1.75, -3)])
	l.add_spawn("sniper", Vector3(-40, 1.75, -2.5), [], true, 180.0)
	l.add_spawn("sniper", Vector3(40, 1.75, -2.5), [], true, 180.0)
	l.add_spawn("rifle", Vector3(-37, 1.75, -13), [Vector3(-33, 1.75, -16)])
	l.add_spawn("shotgun", Vector3(-26, 1.75, -13.5), [Vector3(-24, 1.75, -6)])
	l.add_spawn("rifle", Vector3(34, 1.75, -13), [Vector3(26, 1.75, -10)])
	l.add_spawn("shotgun", Vector3(0, 1.75, -12), [Vector3(6, 1.75, -17)])
	l.add_spawn("rifle", Vector3(44, 1.75, -27), [Vector3(44, 1.75, -44)])
	# ---- 第二層 ----
	l.add_spawn("rifle", Vector3(-8, 3.35, -25), [Vector3(-14, 3.35, -25)])
	l.add_spawn("rifle", Vector3(8, 3.35, -25), [Vector3(14, 3.35, -25)])
	l.add_spawn("rifle", Vector3(-30, 3.35, -24.5), [Vector3(-24, 3.35, -26)])
	l.add_spawn("shotgun", Vector3(-26, 3.35, -33), [Vector3(-24, 3.35, -36)])
	l.add_spawn("rifle", Vector3(26, 3.35, -30), [Vector3(32, 3.35, -36)])
	l.add_spawn("shotgun", Vector3(10, 3.35, -35), [Vector3(4, 3.35, -30)])
	l.add_spawn("rifle", Vector3(-33, 3.35, -43), [Vector3(-33, 3.35, -53)])
	# ---- 第三層與主堡 ----
	l.add_spawn("rifle", Vector3(-8, 4.95, -42.5), [Vector3(-18, 4.95, -42.5)])
	l.add_spawn("rifle", Vector3(8, 4.95, -42.5), [Vector3(18, 4.95, -42.5)])
	l.add_spawn("sniper", Vector3(0, 10.27, -46.4), [], true, 180.0)
	l.add_spawn("shotgun", Vector3(-6, 4.95, -50), [Vector3(6, 4.95, -48)])
	l.add_spawn("rifle", Vector3(8, 4.95, -52), [Vector3(-8, 4.95, -52)])
	l.add_spawn("shotgun", Vector3(20, 4.95, -52), [Vector3(20, 4.95, -44)])
	# ---- 之後的：守軍更多時才會用到 ----
	l.add_spawn("shotgun", Vector3(40, 0.1, 27), [Vector3(46, 0.1, 32)])
	l.add_spawn("rifle", Vector3(46, 0.1, 16), [Vector3(46, 0.1, 6)])
	l.add_spawn("rifle", Vector3(22, 0.1, 18), [Vector3(12, 0.1, 19)])
	l.add_spawn("rifle", Vector3(-44, 1.75, -27), [Vector3(-44, 1.75, -44)])
	l.add_spawn("rifle", Vector3(33, 3.35, -43), [Vector3(33, 3.35, -53)])
	l.add_spawn("rifle", Vector3(-20, 4.95, -52), [Vector3(-20, 4.95, -44)])


# ================================================================ 共用積木

## 一整層平台：從地面一路墊高到第 level 層（頂面在 1.6 × level + 0.02）
static func _terrace(l: Level, x0: float, x1: float, z0: float, z1: float, level: int) -> void:
	var top := 1.6 * level
	var c := Vector3((x0 + x1) * 0.5, top * 0.5, (z0 + z1) * 0.5)
	l.box(c, Vector3(x1 - x0, top, z1 - z0), Tex.mat("castle_dark"))
	l.box(Vector3(c.x, top - 0.03, c.z), Vector3(x1 - x0, 0.1, z1 - z0), Tex.mat("paving"))


## 沿 X 方向的城垛：一道矮牆加上間隔排列的垛口。gaps 是要留空的區段（坡道）：[[起點, 終點], ...]
static func _battlement(l: Level, x0: float, x1: float, z: float, y: float, gaps: Array) -> void:
	var m := Tex.mat("castle")
	var openings: Array = []
	for g in gaps:
		var gg: Array = g
		openings.append([gg[0], gg[1], 0.0, 1.0])
	l.wall_x(x0, x1, z, 1.0, m, openings, 0.5, y)
	var x := x0 + 0.75
	while x < x1:
		var skip := false
		for g in gaps:
			var g2: Array = g
			if x > float(g2[0]) - 0.9 and x < float(g2[1]) + 0.9:
				skip = true
		if not skip:
			l.box(Vector3(x, y + 1.4, z), Vector3(1.5, 0.8, 0.5), m)
		x += 3.0


## 兩輪貨車（掩體）
static func _cart(l: Level, x: float, z: float, rot_y: float, y := 0.0) -> void:
	var n := Node3D.new()
	n.position = Vector3(x, y, z)
	n.rotation_degrees = Vector3(0, rot_y, 0)
	l.nav_region.add_child(n)
	var wood := Tex.mat("wood_light")
	l.box(Vector3(0, 0.85, 0), Vector3(1.6, 0.9, 2.8), wood, "wood", Vector3.ZERO, n)
	l.decor(Vector3(0, 0.5, -2.1), Vector3(0.12, 0.12, 1.6), Tex.mat("wood_dark"), Vector3(-12, 0, 0), n)
	for wx in [-0.9, 0.9]:
		l.cyl(Vector3(wx, 0.55, 0.2), 0.55, 0.14, Tex.mat("wood_dark"), "wood", false, Vector3(0, 0, 90), n)


## 掛在牆上的旗幟（純裝飾）
static func _banner(l: Level, pos: Vector3, along_x := true) -> void:
	var size := Vector3(1.6, 3.2, 0.05) if along_x else Vector3(0.05, 3.2, 1.6)
	l.decor(pos, size, Tex.mat("banner"), Vector3.ZERO, null, false)


# ================================================================ 山體：三層平台、坡道、城垛、兩側岩壁

static func _terraces(l: Level) -> void:
	# 越高的平台越窄；北端各自多伸出去一點，避免背面重疊在一起閃爍
	_terrace(l, -48, 48, -56.3, 0, 1)
	_terrace(l, -36, 36, -56.6, -22, 2)
	_terrace(l, -24, 24, -56.9, -40, 3)
	var mat := "castle_dark"
	# 地面 → 第一層
	l.ramp(-30.0, 3.0, "n", mat, 0.0, 5.0)
	l.ramp(0.0, 3.0, "n", mat, 0.0, 5.0)
	l.ramp(30.0, 3.0, "n", mat, 0.0, 5.0)
	# 第一層 → 第二層：正面兩道，東西兩側各一道側坡
	l.ramp(-18.0, -19.0, "n", mat, 1.6, 5.0)
	l.ramp(18.0, -19.0, "n", mat, 1.6, 5.0)
	l.ramp(39.0, -32.0, "w", mat, 1.6, 5.0)
	l.ramp(-39.0, -32.0, "e", mat, 1.6, 5.0)
	# 第二層 → 第三層：正面一道，東西兩側各一道側坡
	l.ramp(0.0, -37.0, "n", mat, 3.2, 5.0)
	l.ramp(27.0, -48.0, "w", mat, 3.2, 5.0)
	l.ramp(-27.0, -48.0, "e", mat, 3.2, 5.0)

	# 各層南緣的城垛（坡道的位置留空）
	_battlement(l, -48, 48, -0.3, Y1, [[-33.0, -27.0], [-3.0, 3.0], [27.0, 33.0]])
	_battlement(l, -36, 36, -22.3, Y2, [[-21.0, -15.0], [15.0, 21.0]])
	_battlement(l, -24, 24, -40.3, Y3, [[-3.0, 3.0]])
	# 第二、三層東西兩側的矮牆（側坡的位置留空）
	var m := Tex.mat("castle")
	for side in [-1.0, 1.0]:
		var s: float = side
		l.wall_z(s * 35.7, -56, -22, 1.0, m, [[-35.0, -29.0, 0.0, 1.0]], 0.5, Y2)
		l.wall_z(s * 23.7, -56, -40, 1.0, m, [[-51.0, -45.0, 0.0, 1.0]], 0.5, Y3)
		# 兩側的岩壁：越往北越高，把要塞夾在山谷裡
		var z := -56.0
		while z < -1.0:
			var h := lerpf(5.5, 15.0, clampf(-z / 56.0, 0.0, 1.0)) + l.rng.randf_range(-1.0, 2.5)
			l.box(Vector3(s * 53.0, h * 0.5, z + 4.6), Vector3(10.0, h, 9.6), Tex.mat("rock"), "stone",
				Vector3(0, l.rng.randf_range(-5.0, 5.0), 0))
			z += 9.2


# ================================================================ 外城牆（z 22）

static func _outer_wall(l: Level) -> void:
	var m := Tex.mat("castle")
	# 中央城門 + 東西兩端被炸開的缺口
	l.wall_x(-56, 56, 22, 6.0, m, [[-3.5, 3.5, 0.0, 4.4], [-41.0, -37.0, 0.0, 6.0], [37.0, 41.0, 0.0, 6.0]], 1.6)
	# 牆頂的垛口（純裝飾）
	var x := -55.0
	while x < 56.0:
		if absf(x) > 10.0 and (absf(x) < 36.0 or absf(x) > 42.0):
			l.decor(Vector3(x, 6.45, 22.55), Vector3(1.5, 0.9, 0.5), m, Vector3.ZERO, null, false)
		x += 3.0
	# 城門兩側的門樓：頂上各站一名狙擊手
	for side in [-1.0, 1.0]:
		var s: float = side
		var tx := s * 7.0
		l.box(Vector3(tx, 4.5, 22), Vector3(5.0, 9.0, 5.4), Tex.mat("castle_dark"))
		l.box(Vector3(tx, 9.4, 24.5), Vector3(5.0, 0.8, 0.4), m)
		l.box(Vector3(tx, 9.4, 19.5), Vector3(5.0, 0.8, 0.4), m)
		l.box(Vector3(tx - 2.3, 9.4, 22), Vector3(0.4, 0.8, 4.6), m)
		l.box(Vector3(tx + 2.3, 9.4, 22), Vector3(0.4, 0.8, 4.6), m)
		_banner(l, Vector3(tx, 6.0, 24.74))
	# 缺口旁的碎石
	l.rock(-36.0, 24.5, Vector3(2.2, 1.4, 1.8), 20.0)
	l.rock(-42.5, 20.0, Vector3(2.0, 1.2, 1.6), -30.0)
	l.rock(36.0, 24.5, Vector3(2.4, 1.3, 1.8), -15.0)
	l.rock(42.5, 20.2, Vector3(1.8, 1.5, 1.8), 40.0)


# ================================================================ 山腳（z 22~56）：出發點

static func _foothill(l: Level) -> void:
	# 出發點附近的岩石
	l.rock(-4.5, 47.0, Vector3(3.0, 1.4, 2.0), 20.0)
	l.rock(5.5, 45.0, Vector3(2.6, 1.5, 2.2), -15.0)
	l.rock(-14.0, 50.0, Vector3(2.4, 1.6, 2.4), 35.0)
	l.rock(16.0, 51.0, Vector3(2.8, 1.3, 2.0), 10.0)
	_cart(l, 3.0, 39.5, 70.0)
	# 守軍的壕溝沙包
	l.sandbags(-12.0, 34.0, 4.0)
	l.sandbags(12.0, 34.0, 4.0)
	l.sandbags(0.0, 28.5, 3.4)
	l.sandbags(-24.0, 28.0, 3.2, false)
	l.sandbags(24.0, 29.0, 3.2, false)
	# 兩間小屋
	LevelCity._house(l, -32, -24, 38, 46, 3.0, "wood_light",
		[[-29.2, -26.8, 0.0, 2.4]], [], [], [[41.0, 43.0, 1.0, 2.2]])
	l.box(Vector3(-30.8, 0.4, 44.4), Vector3(1.0, 0.8, 2.2), Tex.mat("canvas"), "wood")
	l.crate(-25.2, 44.6, 1.1)
	LevelCity._house(l, 24, 32, 40, 48, 3.0, "wood_light",
		[[27.0, 29.0, 1.0, 2.2]], [], [[43.0, 45.4, 0.0, 2.4]], [])
	l.box(Vector3(30.6, 0.45, 46.6), Vector3(2.0, 0.9, 1.0), Tex.mat("wood_dark"), "wood")
	# 枯樹與亂石
	for p in [Vector2(-20, 44), Vector2(-38, 50), Vector2(-46, 40), Vector2(-8, 26), Vector2(20, 38),
			Vector2(38, 36), Vector2(46, 46), Vector2(34, 52), Vector2(-16, 53), Vector2(50, 27)]:
		var tp: Vector2 = p
		LevelFarm._tree(l, tp.x, tp.y, l.rng.randf_range(3.4, 5.6))
	l.rock(-36.0, 33.0, Vector3(3.0, 1.8, 2.4), 15.0)
	l.rock(-50.0, 30.0, Vector3(2.6, 1.6, 2.6), -25.0)
	l.rock(32.0, 31.0, Vector3(2.8, 1.5, 2.2), 30.0)
	l.rock(44.0, 40.0, Vector3(3.2, 2.0, 2.6), -10.0)
	l.rock(-44.0, 52.0, Vector3(3.4, 2.2, 2.8), 5.0)
	l.rock(8.0, 33.5, Vector3(1.8, 1.1, 1.6), 50.0)
	l.barrel(-21.5, 36.0)
	l.crate(21.0, 30.5, 1.2, 0.0, 12.0)


# ================================================================ 外城（z 0~22）

static func _bailey(l: Level) -> void:
	var wood := Tex.mat("wood_dark")
	# ---- 西側：兵營 x -42~-26、z 9~18 ----
	LevelCity._house(l, -42, -26, 9, 18, 3.4, "castle",
		[[-36.0, -33.5, 0.0, 2.6]],
		[[-31.0, -28.5, 0.0, 2.6], [-39.0, -37.0, 1.0, 2.2]],
		[],
		[[12.5, 15.0, 0.0, 2.6]])
	for bx in [-40.6, -38.2]:
		l.box(Vector3(bx, 0.4, 16.6), Vector3(1.0, 0.8, 2.0), Tex.mat("canvas"), "wood")
	l.box(Vector3(-28.0, 0.45, 10.2), Vector3(2.4, 0.9, 1.0), wood, "wood")
	l.lamp(Vector3(-34, 2.8, 13.5), 1.1, 9.0)
	# ---- 東側：馬廄 x 26~42、z 10~18（北面敞開）----
	var plank := Tex.mat("wood_light")
	l.wall_x(26, 42, 18, 3.0, plank, [], 0.3)
	l.wall_z(26, 10, 18, 3.0, plank, [], 0.3)
	l.wall_z(42, 10, 18, 3.0, plank, [], 0.3)
	l.box(Vector3(34, 3.15, 14), Vector3(16.8, 0.25, 8.8), Tex.mat("roof"), "metal")
	for dx in [30.0, 34.0, 38.0]:
		var x: float = dx
		l.box(Vector3(x, 0.7, 15.4), Vector3(0.3, 1.4, 4.6), plank, "wood")
		l.box(Vector3(x, 1.5, 10.2), Vector3(0.3, 3.0, 0.3), wood, "wood")
	LevelFarm._bale(l, 28.0, 16.4)
	LevelFarm._bale(l, 40.2, 16.2, 30.0)
	# ---- 中央：水井、市集、沙包 ----
	var stone := Tex.mat("castle_dark")
	l.cyl(Vector3(-10, 0.4, 12), 1.3, 0.8, stone, "stone")
	l.cyl(Vector3(-10, 0.81, 12), 1.0, 0.02, Tex.mat("water"), "stone", false)
	l.decor(Vector3(-10, 2.3, 12), Vector3(2.4, 0.14, 2.4), wood)
	l.cyl(Vector3(-10, 1.3, 13.2), 0.12, 2.6, wood, "wood", false)
	l.stall(12.0, 14.0, "cloth_red")
	l.stall(16.0, 8.0, "cloth_blue", false)
	l.sandbags(0.0, 13.0, 3.4)
	l.sandbags(-6.0, 6.5, 3.0)
	l.sandbags(6.0, 6.5, 3.0)
	_cart(l, -18.0, 16.5, 20.0)
	_cart(l, 21.0, 12.0, -60.0)
	l.crate(-22.0, 8.5, 1.3)
	l.crate(-23.4, 8.7, 1.0, 0.0, 14.0)
	l.crate(8.0, 19.5, 1.2, 0.0, 8.0)
	l.barrel(-4.6, 19.6)
	l.barrel(4.6, 19.8, "barrel_blue")
	l.barrel(24.0, 4.0)
	# 外城兩端的角落
	l.rock(-52.0, 10.0, Vector3(3.0, 2.0, 2.6), 20.0)
	l.rock(52.0, 12.0, Vector3(2.8, 1.8, 2.8), -20.0)
	l.crate(-45.0, 20.0, 1.3)
	l.crate(45.5, 19.8, 1.3, 0.0, 12.0)
	_banner(l, Vector3(-12.0, 4.0, 21.16))
	_banner(l, Vector3(12.0, 4.0, 21.16))


# ================================================================ 第一層（z -22~0，高 1.6）

static func _tier1(l: Level) -> void:
	var y := Y1
	var wood := Tex.mat("wood_dark")
	# ---- 西側：軍械庫 x -44~-30、z -19~-8 ----
	LevelCity._house(l, -44, -30, -19, -8, 3.4, "castle_dark",
		[[-39.0, -36.5, 0.0, 2.6]],
		[[-36.0, -33.5, 0.0, 2.6]],
		[],
		[[-15.0, -12.5, 0.0, 2.6]], true, 0.4, y)
	l.box(Vector3(-42.8, y + 0.95, -13.5), Vector3(0.7, 1.9, 5.0), wood, "wood")        # 槍架
	l.crate(-31.4, -17.4, 1.3, y)
	l.crate(-31.3, -9.4, 1.1, y, 10.0)
	l.barrel(-41.0, -9.2, "barrel_red", y)
	l.lamp(Vector3(-37, y + 2.8, -13.5), 1.1, 9.0)
	# ---- 東側：鐵匠鋪（只有北牆和東牆，屋頂用柱子撐著）----
	var plank := Tex.mat("wood_light")
	l.wall_x(30, 42, -18, 3.0, plank, [], 0.3, y)
	l.wall_z(42, -18, -9, 3.0, plank, [], 0.3, y)
	for p in [Vector2(30.3, -9.3), Vector2(41.7, -9.3), Vector2(30.3, -17.7)]:
		var pp: Vector2 = p
		l.box(Vector3(pp.x, y + 1.5, pp.y), Vector3(0.3, 3.0, 0.3), wood, "wood")
	l.box(Vector3(36, y + 3.15, -13.5), Vector3(12.8, 0.25, 9.8), Tex.mat("roof"), "metal")
	l.box(Vector3(40.0, y + 0.6, -16.2), Vector3(2.0, 1.2, 1.6), Tex.mat("castle_dark"))   # 鍛造爐
	l.box(Vector3(37.0, y + 0.4, -16.0), Vector3(0.5, 0.8, 1.0), Tex.mat("metal_dark"), "metal")
	l.night_light(Vector3(40.0, y + 1.8, -16.2), 1.6, 9.0, Color(1.0, 0.5, 0.2))
	# ---- 中央 ----
	l.sandbags(-8.0, -6.5, 3.4, true, y)
	l.sandbags(8.0, -6.5, 3.4, true, y)
	l.crate(-3.5, -15.0, 1.3, y)
	l.crate(-2.2, -15.3, 1.0, y, 16.0)
	l.crate(12.0, -12.0, 1.2, y, 8.0)
	l.barrel(-13.0, -18.5, "barrel_blue", y)
	l.barrel(24.0, -18.0, "barrel_red", y)
	_cart(l, 14.0, -5.5, 80.0, y)
	l.crate(-46.0, -4.0, 1.2, y)
	l.crate(46.0, -4.2, 1.2, y, 14.0)
	# ---- 東西兩側通往側坡的走道 ----
	l.rock(46.9, -38.0, Vector3(2.0, 1.3, 2.4), 0.0, y)
	l.rock(-46.9, -38.0, Vector3(2.0, 1.3, 2.4), 0.0, y)
	l.crate(40.0, -50.0, 1.3, y)
	l.crate(-40.0, -50.0, 1.3, y, 10.0)
	l.sandbags(44.0, -24.0, 3.0, true, y)
	l.sandbags(-44.0, -24.0, 3.0, true, y)


# ================================================================ 第二層（z -40~-22，高 3.2）

static func _tier2(l: Level) -> void:
	var y := Y2
	# ---- 西側：倉庫 x -31~-22、z -38~-29 ----
	LevelCity._house(l, -31, -22, -38, -29, 3.2, "castle",
		[],
		[[-28.0, -25.5, 0.0, 2.6]],
		[],
		[[-35.0, -32.5, 0.0, 2.6]], true, 0.4, y)
	l.crate(-29.6, -36.6, 1.3, y)
	l.crate(-29.7, -35.2, 1.0, y, 12.0)
	l.lamp(Vector3(-26.5, y + 2.6, -33.5), 1.0, 8.0)
	# ---- 東側 ----
	l.sandbags(28.0, -26.5, 3.4, true, y)
	l.crate(30.0, -33.0, 1.3, y)
	l.crate(31.4, -33.2, 1.0, y, 18.0)
	l.crate(30.6, -33.1, 1.0, y + 1.3, 30.0)
	l.rock(22.0, -37.0, Vector3(2.0, 1.2, 1.6), 20.0, y)
	l.barrel(34.0, -24.5, "barrel_blue", y)
	# ---- 中央 ----
	l.sandbags(-8.0, -31.0, 3.4, true, y)
	l.sandbags(8.0, -31.0, 3.4, true, y)
	l.crate(-13.0, -37.5, 1.2, y)
	l.crate(15.0, -28.5, 1.2, y, 10.0)
	_cart(l, -10.0, -35.5, 110.0, y)
	# ---- 東西兩側通往第三層側坡的走道 ----
	l.crate(27.0, -55.0, 1.3, y)
	l.crate(-27.0, -55.0, 1.3, y, 8.0)
	l.barrel(26.0, -42.0, "barrel_red", y)
	l.barrel(-26.0, -42.0, "barrel_blue", y)


# ================================================================ 第三層（z -56~-40，高 4.8）：主堡

static func _tier3(l: Level) -> void:
	var y := Y3
	var stone := Tex.mat("castle")
	# ---- 主堡 x -14~14、z -55~-45 ----
	LevelCity._house(l, -14, 14, -55, -45, 5.0, "castle_dark",
		[],
		[[-2.0, 2.0, 0.0, 3.2], [-9.0, -7.0, 1.2, 2.6], [7.0, 9.0, 1.2, 2.6]],
		[[-51.0, -48.5, 0.0, 2.6]],
		[[-51.0, -48.5, 0.0, 2.6]], false, 0.6, y)
	# 屋頂（狙擊手站在上面）與垛口
	l.box(Vector3(0, y + 5.15, -50), Vector3(28.8, 0.3, 10.8), stone)
	var top := y + 5.3
	_battlement(l, -14.4, 14.4, -44.9, top, [])
	l.wall_z(-14.1, -55, -45, 1.0, stone, [], 0.5, top)
	l.wall_z(14.1, -55, -45, 1.0, stone, [], 0.5, top)
	# 室內
	for px in [-9.0, 9.0]:
		l.box(Vector3(px, y + 2.5, -50.0), Vector3(0.8, 5.0, 0.8), stone)
	l.box(Vector3(0, y + 0.3, -53.9), Vector3(6.0, 0.6, 1.4), stone)                    # 王座的台階
	l.decor(Vector3(0, y + 1.5, -54.2), Vector3(1.4, 2.2, 0.6), Tex.mat("wood_dark"))
	l.decor(Vector3(0, y + 3.4, -54.65), Vector3(3.0, 3.0, 0.06), Tex.mat("banner"), Vector3.ZERO, null, false)
	l.crate(-12.6, -53.6, 1.2, y)
	l.crate(12.4, -46.4, 1.2, y, 12.0)
	l.lamp(Vector3(-6, y + 4.2, -50), 1.3, 11.0)
	l.lamp(Vector3(6, y + 4.2, -50), 1.3, 11.0)
	# 主堡正面的旗幟與兩座角樓（純裝飾）
	_banner(l, Vector3(-5.0, y + 3.6, -44.66))
	_banner(l, Vector3(5.0, y + 3.6, -44.66))
	for side in [-1.0, 1.0]:
		var s: float = side
		l.box(Vector3(s * 15.6, y + 4.5, -54.6), Vector3(3.0, 9.0, 3.0), Tex.mat("castle_dark"))
		l.decor(Vector3(s * 15.6, y + 9.4, -54.6), Vector3(3.6, 0.8, 3.6), stone)
	# ---- 主堡前的平台 ----
	l.crate(-21.0, -41.6, 1.2, y)
	l.crate(21.0, -41.6, 1.2, y, 10.0)
	l.sandbags(-18.0, -47.0, 3.0, false, y)
	l.sandbags(18.0, -47.0, 3.0, false, y)
	l.barrel(-19.0, -54.6, "barrel_red", y)
	l.barrel(19.4, -54.8, "barrel_blue", y)


## 夜晚：各層的火盆與火把
static func _lights(l: Level) -> void:
	l.fire_barrel(-11.5, 24.6)
	l.fire_barrel(11.5, 24.6)
	l.fire_barrel(-20.0, 20.0)
	l.fire_barrel(20.0, 20.0)
	l.fire_barrel(-12.0, 34.9)
	l.fire_barrel(-24.5, 2.0)
	l.fire_barrel(24.5, 2.0)
	l.fire_barrel(-5.0, -2.0, Y1)
	l.fire_barrel(5.0, -2.0, Y1)
	l.fire_barrel(-22.0, -20.0, Y1)
	l.fire_barrel(22.0, -20.0, Y1)
	l.fire_barrel(-5.0, -24.0, Y2)
	l.fire_barrel(5.0, -24.0, Y2)
	l.fire_barrel(-5.0, -38.6, Y2)
	l.fire_barrel(5.0, -38.6, Y2)
	l.fire_barrel(-4.0, -42.0, Y3)
	l.fire_barrel(4.0, -42.0, Y3)
