@tool
class_name LevelForest
extends RefCounted
## 地圖「枯林營地」：枯死的樹林，沒有牆也沒有街道，掩體是樹幹、倒木、岩石和帳篷。
## 樹幹很細，擋不住整個人；能擋住視線的是岩石、木屋和東邊的岩脊。
##
##   南端 (z 18~30)        ：出發點，沒有圍牆，只有樹和幾塊岩石
##   中央 (z -8~-4)        ：東西向的泥土路；南北向的小路從出發點通到這裡
##   北側中央 (z -21~-9)   ：匪幫的營地：營火、四頂帳篷
##   西北 (x -26~-16)      ：木屋（可進入）      西側 (z 2~16)：伐木場
##   東側 (x 15~28)        ：岩脊（南邊與西邊有斜坡可上）  東北角：瞭望塔

static var _keep: Array = []
static var _trees: Array[Vector2] = []


static func build(l: Level) -> void:
	_keep.clear()
	_trees.clear()
	l.ground("forest_floor", "sand")
	l.patch(-2.2, 2.2, -4, 28, "dirt", "sand")
	l.patch(-28, 28, -8, -4, "dirt", "sand")
	l.border("rock", 4.5, 8.0)
	_camp(l)
	_cabin(l)
	_lumber(l)
	_ridge(l)
	_cover(l)
	l.watchtower(Vector3(23, 0, -22))
	_outside(l)
	# 夜晚：營火之外，路邊與伐木場各有一個火桶
	l.fire_barrel(7.5, -2.9)
	l.fire_barrel(-13.5, 9.0)

	l.player_spawn = Vector3(0, 0.1, 26)
	l.add_spawn("rifle", Vector3(-2.5, 0.1, -10.5), [Vector3(4.6, 0.1, -15.5)])
	l.add_spawn("rifle", Vector3(2, 0.1, 2), [Vector3(-1, 0.1, 12)])
	l.add_spawn("shotgun", Vector3(-20, 0.1, -12.5), [Vector3(-13, 0.1, -11)])
	l.add_spawn("rifle", Vector3(-21, 0.1, -19.5), [Vector3(-18, 0.1, -21)])
	l.add_spawn("rifle", Vector3(-18, 0.1, 10), [Vector3(-13, 0.1, 5)])
	l.add_spawn("shotgun", Vector3(-26, 0.1, 3), [Vector3(-26.5, 0.1, -6)])
	l.add_spawn("rifle", Vector3(20, 1.75, 4), [Vector3(25, 1.75, 9), Vector3(18, 1.75, 0.5)])
	l.add_spawn("rifle", Vector3(22, 0.1, -8), [Vector3(12, 0.1, -6)])
	l.add_spawn("shotgun", Vector3(8, 0.1, -22), [Vector3(14, 0.1, -17)])
	l.add_spawn("sniper", Vector3(23, 4.4, -22), [], true, 135.0)
	l.add_spawn("rifle", Vector3(-8, 0.1, -25), [Vector3(0, 0.1, -24.5)])
	l.add_spawn("rifle", Vector3(9, 0.1, 11), [Vector3(6, 0.1, 17)])
	l.add_spawn("shotgun", Vector3(-9, 0.1, 14), [Vector3(-6, 0.1, 6)])
	l.add_spawn("rifle", Vector3(26, 0.1, -14), [Vector3(17, 0.1, -12)])
	l.add_spawn("sniper", Vector3(26, 1.75, 12), [], true, 118.0)
	l.add_spawn("rifle", Vector3(-12, 0.1, -23), [Vector3(-13, 0.1, -17)])

	# 樹要避開所有出生點、巡邏點和玩家的出發點，所以最後才種
	for s in l.spawns:
		var p: Vector3 = s["pos"]
		_keep.append(Rect2(p.x - 1.8, p.z - 1.8, 3.6, 3.6))
		var path: Array = s["path"]
		for q in path:
			var w: Vector3 = q
			_keep.append(Rect2(w.x - 1.8, w.z - 1.8, 3.6, 3.6))
	_keep.append(Rect2(-4, 22, 8, 8))
	_plant(l)


## 這塊範圍不種樹
static func _reserve(x0: float, x1: float, z0: float, z1: float) -> void:
	_keep.append(Rect2(x0, z0, x1 - x0, z1 - z0))


static func _tree(l: Level, x: float, z: float, h := 5.0, y := 0.0) -> void:
	var m := Tex.mat("tree_dead")
	l.box(Vector3(x, y + h * 0.5, z), Vector3(0.42, h, 0.42), m, "wood")
	l.decor(Vector3(x + 0.7, y + h * 0.78, z), Vector3(1.9, 0.16, 0.16), m, Vector3(0, 0, 36))
	l.decor(Vector3(x - 0.6, y + h * 0.9, z + 0.2), Vector3(1.6, 0.14, 0.14), m, Vector3(0, 30, -42))
	l.decor(Vector3(x, y + h * 0.7, z - 0.6), Vector3(0.14, 0.14, 1.5), m, Vector3(34, 0, 0))
	_trees.append(Vector2(x, z))


## 倒在地上的樹幹（矮掩體）
static func _log(l: Level, x: float, z: float, rot_y: float, length := 5.0) -> void:
	l.cyl(Vector3(x, 0.45, z), 0.45, length, Tex.mat("log"), "wood", true, Vector3(0, rot_y, 90))
	_reserve(x - length * 0.5, x + length * 0.5, z - length * 0.5, z + length * 0.5)


static func _rock(l: Level, x: float, z: float, size: Vector3, rot_y: float, y := 0.0) -> void:
	l.rock(x, z, size, rot_y, y)
	_reserve(x - 2.2, x + 2.2, z - 2.2, z + 2.2)


static func _tent(l: Level, x: float, z: float, rot_y: float) -> void:
	l.box(Vector3(x, 0.8, z), Vector3(2.6, 1.6, 3.2), Tex.mat("canvas"), "wood", Vector3(0, rot_y, 0))
	var n := Node3D.new()
	n.position = Vector3(x, 0, z)
	n.rotation_degrees = Vector3(0, rot_y, 0)
	l.nav_region.add_child(n)
	l.decor(Vector3(-0.72, 1.82, 0), Vector3(1.75, 0.08, 3.3), Tex.mat("camo"), Vector3(0, 0, 32), n)
	l.decor(Vector3(0.72, 1.82, 0), Vector3(1.75, 0.08, 3.3), Tex.mat("camo"), Vector3(0, 0, -32), n)


## 隨機種樹：位置由固定的亂數種子決定，所以每次都一樣
static func _plant(l: Level) -> void:
	var tries := 0
	var planted := 0
	while planted < 62 and tries < 900:
		tries += 1
		var x := l.rng.randf_range(-28.3, 28.3)
		var z := l.rng.randf_range(-28.3, 28.3)
		var ok := true
		for r in _keep:
			var rect: Rect2 = r
			if rect.has_point(Vector2(x, z)):
				ok = false
				break
		if not ok:
			continue
		for t in _trees:
			if t.distance_to(Vector2(x, z)) < 2.6:
				ok = false
				break
		if not ok:
			continue
		_tree(l, x, z, l.rng.randf_range(4.2, 7.5))
		planted += 1


# ================================================================ 營地

static func _camp(l: Level) -> void:
	_reserve(-9.5, 9.5, -21.5, -8)
	_reserve(-3.2, 3.2, -8, 29)
	_reserve(-29, 29, -9, -3)
	# 營火
	l.cyl(Vector3(0, 0.15, -14), 0.8, 0.3, Tex.mat("rock"), "stone")
	l.decor(Vector3(0, 0.4, -14), Vector3(0.9, 0.14, 0.14), Tex.mat("log"), Vector3(0, 30, 20), null, false)
	l.decor(Vector3(0, 0.4, -14), Vector3(0.9, 0.14, 0.14), Tex.mat("log"), Vector3(0, -50, -20), null, false)
	if l.is_night():
		l.decor(Vector3(0, 0.55, -14), Vector3(0.5, 0.5, 0.5), Tex.mat("fire"), Vector3(0, 45, 0), null, false)
	l.night_light(Vector3(0, 1.1, -14), 2.6, 15.0, Color(1.0, 0.55, 0.22))
	# 圍著營火的木頭座位
	l.cyl(Vector3(0, 0.3, -11.3), 0.3, 2.6, Tex.mat("log"), "wood", true, Vector3(0, 0, 90))
	l.cyl(Vector3(2.9, 0.3, -14.6), 0.3, 2.4, Tex.mat("log"), "wood", true, Vector3(0, 80, 90))
	l.cyl(Vector3(-2.9, 0.3, -14.9), 0.3, 2.4, Tex.mat("log"), "wood", true, Vector3(0, -75, 90))
	_tent(l, -6.4, -12.0, 20.0)
	_tent(l, 6.6, -11.4, -15.0)
	_tent(l, -5.2, -18.8, 80.0)
	_tent(l, 5.8, -18.4, 100.0)
	l.crate(1.5, -19.4, 1.2, 0.0, 12.0)
	l.crate(0.2, -19.6, 1.0)
	l.barrel(-8.6, -15.6, "barrel_blue")
	l.barrel(8.8, -15.0)


# ================================================================ 西北：木屋

static func _cabin(l: Level) -> void:
	_reserve(-27.5, -14.5, -25.5, -13.5)
	var w := Tex.mat("log")
	# 範圍 x -26~-16、z -24~-15，牆高 3.2
	l.wall_x(-26, -16, -15, 3.2, w, [[-22.0, -20.0, 0.0, 2.4], [-18.6, -17.2, 1.0, 2.1]], 0.4)   # 南牆：門 + 窗
	l.wall_z(-16, -24, -15, 3.2, w, [[-21.0, -19.0, 0.0, 2.4]], 0.4)                             # 東牆：門
	l.wall_x(-26, -16, -24, 3.2, w, [[-22.0, -20.4, 1.0, 2.1]], 0.4)                             # 北牆：窗
	l.wall_z(-26, -24, -15, 3.2, w, [], 0.4)
	l.box(Vector3(-21, 3.35, -19.5), Vector3(10.8, 0.3, 9.8), Tex.mat("wood_dark"), "wood")
	var roof := Tex.mat("rust")
	l.decor(Vector3(-21, 4.3, -17.1), Vector3(11.4, 0.2, 5.4), roof, Vector3(20, 0, 0))
	l.decor(Vector3(-21, 4.3, -21.9), Vector3(11.4, 0.2, 5.4), roof, Vector3(-20, 0, 0))
	var wood := Tex.mat("wood_dark")
	l.box(Vector3(-25.0, 0.4, -22.6), Vector3(1.4, 0.8, 2.2), Tex.mat("canvas"), "wood")         # 床
	l.box(Vector3(-17.2, 0.45, -23.0), Vector3(1.8, 0.9, 1.0), wood, "wood")                     # 桌子
	l.box(Vector3(-25.4, 0.95, -16.6), Vector3(0.6, 1.9, 2.0), wood, "wood")                     # 櫃子
	l.lamp(Vector3(-21, 2.7, -19.5), 1.2, 9.0)
	# 屋外的柴堆
	l.box(Vector3(-14.6, 0.5, -19.6), Vector3(1.0, 1.0, 2.6), Tex.mat("wood_light"), "wood")
	l.barrel(-24.5, -13.9, "barrel_blue")


# ================================================================ 西側：伐木場

static func _lumber(l: Level) -> void:
	_reserve(-28.5, -11.5, 0.5, 17.5)
	var wood := Tex.mat("wood_light")
	l.box(Vector3(-22, 0.6, 6), Vector3(5.0, 1.2, 1.4), wood, "wood")
	l.box(Vector3(-22, 1.7, 6), Vector3(4.2, 1.0, 1.2), wood, "wood")
	l.box(Vector3(-22, 0.6, 9.5), Vector3(5.0, 1.2, 1.4), wood, "wood")
	l.box(Vector3(-15, 0.6, 12), Vector3(1.4, 1.2, 5.0), wood, "wood")
	l.box(Vector3(-15, 1.6, 12.6), Vector3(1.2, 0.8, 3.4), wood, "wood")
	var log_m := Tex.mat("log")
	for i in 3:
		l.cyl(Vector3(-17.0, 0.4, 1.9 + i * 0.82), 0.4, 4.2, log_m, "wood", true, Vector3(0, 0, 90))
	l.cyl(Vector3(-17.0, 1.1, 2.3), 0.4, 4.2, log_m, "wood", true, Vector3(0, 0, 90))
	l.truck(Vector3(-24.8, 0, 13.6), 8.0)
	# 鋸木台
	l.box(Vector3(-19.5, 0.5, 14.6), Vector3(2.6, 1.0, 1.0), Tex.mat("wood_dark"), "wood")
	l.crate(-27.2, 8.0, 1.2)


# ================================================================ 東側：岩脊

static func _ridge(l: Level) -> void:
	_reserve(8.5, 29, -3, 21)
	# 岩脊 x 15~28、z -2~14、高 1.6；南邊與西邊各有一道斜坡
	l.platform(15, 28, -2, 14, "rock", "forest_floor", 0.0, "sand")
	l.ramp(21.5, 17.0, "n", "rock")
	l.ramp(12.0, 6.0, "e", "rock")
	l.box(Vector3(29.0, 1.6, 6), Vector3(2.0, 3.2, 16), Tex.mat("rock"))
	var y := 1.62
	l.rock(21.0, 10.6, Vector3(2.2, 1.4, 1.8), 15.0, y)
	l.rock(24.6, 1.0, Vector3(1.8, 1.2, 2.0), -20.0, y)
	l.rock(16.4, 11.6, Vector3(1.6, 1.0, 1.6), 40.0, y)
	_tree(l, 17.0, -0.6, 5.5, y)
	_tree(l, 26.5, 5.5, 6.0, y)
	_tree(l, 23.0, 13.0, 5.0, y)
	l.cyl(Vector3(17.6, y + 0.45, 7.4), 0.45, 3.6, Tex.mat("log"), "wood", true, Vector3(0, 70, 90))


# ================================================================ 散落的岩石與倒木

static func _cover(l: Level) -> void:
	_rock(l, -8.0, 22.0, Vector3(2.6, 1.5, 1.8), 20.0)
	_rock(l, 7.0, 21.5, Vector3(2.0, 1.3, 2.4), -30.0)
	_rock(l, -14.0, -1.2, Vector3(2.2, 1.4, 1.8), 10.0)
	_rock(l, 11.0, -11.0, Vector3(2.4, 1.7, 2.0), 40.0)
	_rock(l, 5.2, -1.4, Vector3(1.8, 1.2, 1.6), -15.0)
	_rock(l, 16.0, -24.5, Vector3(2.4, 1.6, 2.0), 25.0)
	_rock(l, 27.0, -4.6, Vector3(2.0, 1.5, 2.0), 0.0)
	_rock(l, -27.2, -10.2, Vector3(1.8, 1.4, 1.8), 30.0)
	_rock(l, 4.6, 9.4, Vector3(1.6, 1.1, 1.6), 20.0)
	_rock(l, -22.0, 22.5, Vector3(2.4, 1.6, 2.2), -10.0)
	_rock(l, 22.0, 25.0, Vector3(2.2, 1.4, 2.0), 35.0)
	_log(l, -6.0, 17.5, 30.0)
	_log(l, 6.4, 1.6, 100.0, 4.0)
	_log(l, -5.0, -1.0, 10.0, 4.4)
	_log(l, 15.5, -9.6, 20.0, 4.4)
	_log(l, -14.0, 21.0, -20.0)
	_log(l, 15.0, 24.5, 50.0)
	_log(l, -3.0, -27.0, 5.0, 4.4)
	_reserve(20.5, 25.5, -24.5, -19.5)


static func _outside(l: Level) -> void:
	l.far_hills("forest_floor", 16, 60.0, 74.0, 10.0, 17.0)
	var tree := Tex.mat("tree_dead")
	for i in 44:
		var ang := float(i) / 44.0 * TAU + l.rng.randf_range(-0.05, 0.05)
		var d := l.rng.randf_range(35.0, 46.0)
		var th := l.rng.randf_range(7.0, 11.0)
		var p := Vector3(cos(ang) * d, th * 0.5, sin(ang) * d)
		l.decor(p, Vector3(0.55, th, 0.55), tree, Vector3.ZERO, null, false)
		l.decor(p + Vector3(0.8, th * 0.3, 0), Vector3(2.4, 0.2, 0.2), tree, Vector3(0, 0, 35), null, false)
		l.decor(p + Vector3(-0.7, th * 0.38, 0.3), Vector3(2.0, 0.18, 0.18), tree, Vector3(0, 40, -40), null, false)
