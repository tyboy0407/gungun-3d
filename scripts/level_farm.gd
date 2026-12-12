@tool
class_name LevelFarm
extends RefCounted
## 地圖「農莊糧倉」：開闊的麥田與農場建築，視野遠、掩體少，適合中長距離交戰。
##
##   南端 (z 22~30)        ：圍牆內的出發點，三個出口
##   中段 (z 4~22)         ：道路兩側的麥田（矮石牆圍起來）
##   中央 (z -12~4)        ：曬穀場、風車、拖拉機；東側是農舍（可進入）
##   西北 (x -24~-10)      ：大穀倉（可進入）      北側中央：筒倉
##   東北 (x 10~26)        ：糧倉平台（有斜坡可上）  西北角：瞭望塔

static func build(l: Level) -> void:
	_ground(l)
	_perimeter(l)
	_gate_yard(l)
	_fields(l)
	_yard(l)
	_barn(l)
	_silos(l)
	_farmhouse(l)
	_dock(l)
	_hills(l)
	l.watchtower(Vector3(-26.5, 0, -26))
	# 夜晚：大門內、曬穀場、農舍旁的路燈，筒倉邊的火桶
	l.street_lamp(4.2, 20.6)
	l.street_lamp(-9.2, -4.4)
	l.street_lamp(10.8, 3.2)
	l.fire_barrel(2.6, -18.4)

	l.player_spawn = Vector3(0, 0.1, 27)
	l.add_spawn("rifle", Vector3(1, 0.1, 2), [Vector3(0, 0.1, -8)])
	l.add_spawn("rifle", Vector3(-16, 0.1, 13), [Vector3(-10, 0.1, 8)])
	l.add_spawn("shotgun", Vector3(-17, 0.1, -13), [Vector3(-13, 0.1, -9)])
	l.add_spawn("rifle", Vector3(16, 0.1, 13), [Vector3(22, 0.1, 9)])
	l.add_spawn("rifle", Vector3(8, 0.1, -5), [Vector3(3, 0.1, -11)])
	l.add_spawn("shotgun", Vector3(18, 0.1, -3), [Vector3(15, 0.1, -4.5)])
	l.add_spawn("rifle", Vector3(16, 1.75, -21), [Vector3(21, 1.75, -20)])
	l.add_spawn("rifle", Vector3(-6.5, 0.1, -13), [Vector3(-6, 0.1, -5)])
	l.add_spawn("shotgun", Vector3(-26.5, 0.1, -3), [Vector3(-26.5, 0.1, 2)])
	l.add_spawn("sniper", Vector3(-26.5, 4.4, -26), [], true, 225.0)
	l.add_spawn("rifle", Vector3(27, 0.1, -11), [Vector3(27, 0.1, -2)])
	l.add_spawn("sniper", Vector3(24, 1.75, -24.5), [], true, 135.0)
	l.add_spawn("shotgun", Vector3(6, 0.1, -28), [Vector3(-6, 0.1, -28.3)])
	l.add_spawn("rifle", Vector3(-27.5, 0.1, 15), [Vector3(-27.5, 0.1, 7)])


static func _ground(l: Level) -> void:
	l.box(Vector3(0, -0.5, 0), Vector3(96, 1, 96), Tex.mat("grass_dry"), "sand")
	# 泥土路與曬穀場
	l.box(Vector3(0, -0.03, 9), Vector3(5, 0.1, 42), Tex.mat("dirt"), "sand")
	l.box(Vector3(1.25, -0.035, -6), Vector3(21.5, 0.1, 12), Tex.mat("dirt"), "sand")


static func _perimeter(l: Level) -> void:
	# 農莊外圍的水泥防禦牆，內側牆面在 ±30
	var m := Tex.mat("concrete")
	var cap := Tex.mat("rust")
	l.box(Vector3(0, 2.25, -30.6), Vector3(62.4, 4.5, 1.2), m)
	l.box(Vector3(0, 2.25, 30.6), Vector3(62.4, 4.5, 1.2), m)
	l.box(Vector3(-30.6, 2.25, 0), Vector3(1.2, 4.5, 62.4), m)
	l.box(Vector3(30.6, 2.25, 0), Vector3(1.2, 4.5, 62.4), m)
	l.decor(Vector3(0, 4.75, -30.3), Vector3(62, 0.5, 0.1), cap)
	l.decor(Vector3(0, 4.75, 30.3), Vector3(62, 0.5, 0.1), cap)
	l.decor(Vector3(-30.3, 4.75, 0), Vector3(0.1, 0.5, 62), cap)
	l.decor(Vector3(30.3, 4.75, 0), Vector3(0.1, 0.5, 62), cap)
	# 牆上的支柱
	for i in 11:
		var p := -30.0 + i * 6.0
		l.decor(Vector3(p, 2.5, -29.9), Vector3(0.5, 5.0, 0.3), m, Vector3.ZERO, null, false)
		l.decor(Vector3(p, 2.5, 29.9), Vector3(0.5, 5.0, 0.3), m, Vector3.ZERO, null, false)
		l.decor(Vector3(-29.9, 2.5, p), Vector3(0.3, 5.0, 0.5), m, Vector3.ZERO, null, false)
		l.decor(Vector3(29.9, 2.5, p), Vector3(0.3, 5.0, 0.5), m, Vector3.ZERO, null, false)


## 圓形乾草捆（掩體）
static func _bale(l: Level, x: float, z: float, rot_y := 0.0) -> void:
	l.cyl(Vector3(x, 0.7, z), 0.7, 1.3, Tex.mat("hay"), "sand", true, Vector3(0, rot_y, 90))


## 枯樹
static func _tree(l: Level, x: float, z: float, h := 4.0) -> void:
	var m := Tex.mat("tree_dead")
	l.box(Vector3(x, h * 0.5, z), Vector3(0.4, h, 0.4), m, "wood")
	l.decor(Vector3(x + 0.6, h * 0.8, z), Vector3(1.6, 0.16, 0.16), m, Vector3(0, 0, 38))
	l.decor(Vector3(x - 0.5, h * 0.9, z + 0.2), Vector3(1.4, 0.14, 0.14), m, Vector3(0, 30, -42))
	l.decor(Vector3(x, h * 0.72, z - 0.5), Vector3(0.14, 0.14, 1.3), m, Vector3(34, 0, 0))


# ================================================================ 南端：出發點

static func _gate_yard(l: Level) -> void:
	l.wall_x(-30, 30, 22, 3.2, Tex.mat("plaster_e"),
		[[-22.0, -19.0, 0.0, 2.6], [-3.0, 3.0, 0.0, 2.9], [18.0, 21.0, 0.0, 2.6]], 0.5)
	l.decor(Vector3(0, 3.26, 22), Vector3(60, 0.12, 0.7), Tex.mat("concrete"))
	l.sandbags(0.0, 23.8, 3.4)
	l.truck(Vector3(9.0, 0, 26.5), 82.0)
	l.crate(-6.0, 25.0, 1.3)
	l.crate(-7.3, 25.3, 1.0, 0.0, 14.0)
	l.crate(-6.1, 25.0, 0.9, 1.3, 24.0)
	l.barrel(-14.0, 28.4)
	l.barrel(-14.8, 28.8, "barrel_blue")
	l.crate(22.0, 27.5, 1.2, 0.0, 8.0)
	l.stall(-23.0, 27.0, "cloth_red")


# ================================================================ 麥田

static func _fields(l: Level) -> void:
	var wheat := Tex.mat("wheat")
	var stone := Tex.mat("brick")
	# 西南麥田：x -27~-6、z 5~20，麥壟沿東西向（純裝飾，可以穿過去）
	for i in 12:
		var z := 5.6 + i * 1.3
		l.decor(Vector3(-16.5, 0.42, z), Vector3(21.0, 0.85, 0.55), wheat)
	l.wall_x(-28, -5, 4, 1.0, stone, [[-19.0, -16.0, 0.0, 1.0]], 0.4)
	l.wall_z(-5, 4, 21.75, 1.0, stone, [[10.0, 13.0, 0.0, 1.0]], 0.4)
	# 東南麥田：x 6~27、z 6~20，麥壟沿南北向
	for i in 16:
		var x := 6.6 + i * 1.3
		l.decor(Vector3(x, 0.42, 13.0), Vector3(0.55, 0.85, 14.0), wheat)
	l.wall_z(5, 4.5, 21.75, 1.0, stone, [[12.0, 15.0, 0.0, 1.0]], 0.4)
	l.wall_x(5, 28.5, 4.5, 1.0, stone, [[15.0, 18.0, 0.0, 1.0]], 0.4)
	_tree(l, -28.5, 20.0, 4.5)
	_tree(l, 28.8, 8.0)


# ================================================================ 中央：曬穀場

static func _yard(l: Level) -> void:
	var wood := Tex.mat("wood_dark")
	var metal := Tex.mat("metal_dark")
	# 風車抽水機
	l.box(Vector3(-5, 3.5, 0.5), Vector3(0.35, 7.0, 0.35), metal, "metal")
	for k in 4:
		l.decor(Vector3(-5, 7.0, 0.25), Vector3(0.3, 3.4, 0.05), Tex.mat("rust"), Vector3(0, 0, k * 45.0), null, false)
	l.decor(Vector3(-5, 7.0, 1.3), Vector3(0.06, 0.9, 1.4), Tex.mat("rust"), Vector3.ZERO, null, false)
	l.box(Vector3(-5, 0.3, 2.3), Vector3(2.4, 0.6, 0.9), wood, "wood")                       # 水槽
	l.decor(Vector3(-5, 0.58, 2.3), Vector3(2.1, 0.04, 0.6), Tex.mat("water"), Vector3.ZERO, null, false)
	_tractor(l, Vector3(7.5, 0, 0.5), -24.0)
	_bale(l, -8.0, 0.0, 20.0)
	_bale(l, -6.6, -1.4, 70.0)
	_bale(l, 2.0, -7.0, 10.0)
	_bale(l, 7.0, -12.5, 95.0)
	_bale(l, -4.0, -10.0, 40.0)
	_bale(l, 0.0, -13.5, 0.0)
	_bale(l, -21.0, -2.0, 60.0)
	_bale(l, 26.0, 2.6, 30.0)
	l.crate(2.6, -2.0, 1.2, 0.0, 12.0)
	l.barrel(10.6, -9.5, "barrel_blue")
	l.barrel(11.2, -10.1)
	_tree(l, -28.5, -12.0, 4.4)
	_tree(l, 28.6, -14.0, 3.8)
	_tree(l, 4.5, -16.5, 4.2)


static func _tractor(l: Level, pos: Vector3, rot_y: float) -> void:
	var t := Node3D.new()
	t.position = pos
	t.rotation_degrees = Vector3(0, rot_y, 0)
	l.nav_region.add_child(t)
	var paint := Tex.mat("car_a")
	var rubber := Tex.mat("rubber")
	l.box(Vector3(0, 1.0, 0.5), Vector3(1.3, 0.9, 1.8), paint, "metal", Vector3.ZERO, t)     # 後車身
	l.box(Vector3(0, 0.95, -1.2), Vector3(0.95, 0.75, 1.7), paint, "metal", Vector3.ZERO, t) # 引擎蓋
	l.box(Vector3(0, 0.35, -0.2), Vector3(0.8, 0.7, 3.2), Tex.mat("metal_dark"), "metal", Vector3.ZERO, t)
	for sx in [-0.6, 0.6]:
		for sz in [-0.2, 1.3]:
			l.decor(Vector3(sx, 2.05, sz), Vector3(0.08, 1.3, 0.08), Tex.mat("metal_dark"), Vector3.ZERO, t)
	l.decor(Vector3(0, 2.72, 0.55), Vector3(1.4, 0.08, 1.7), paint, Vector3.ZERO, t)
	for wx in [-0.85, 0.85]:
		l.cyl(Vector3(wx, 0.78, 0.7), 0.78, 0.42, rubber, "wood", false, Vector3(0, 0, 90), t)
		l.cyl(Vector3(wx * 0.82, 0.42, -1.6), 0.42, 0.28, rubber, "wood", false, Vector3(0, 0, 90), t)


# ================================================================ 西北：大穀倉

static func _barn(l: Level) -> void:
	var w := Tex.mat("barn_red")
	var hay := Tex.mat("hay")
	# 範圍 x -24~-10、z -20~-6，牆高 5
	l.wall_x(-24, -10, -6, 5.0, w, [[-19.0, -15.0, 0.0, 3.6]], 0.4)                          # 南牆：大門
	l.wall_z(-10, -20, -6, 5.0, w, [[-15.0, -12.0, 0.0, 3.0], [-9.5, -8.0, 1.2, 2.4]], 0.4)  # 東牆：側門 + 窗
	l.wall_x(-24, -10, -20, 5.0, w, [[-18.0, -16.0, 1.4, 2.8]], 0.4)                         # 北牆：窗
	l.wall_z(-24, -20, -6, 5.0, w, [], 0.4)                                                  # 西牆
	l.box(Vector3(-17, 5.15, -13), Vector3(14.8, 0.3, 14.8), Tex.mat("roof"), "metal")
	# 斜屋頂與山牆（裝飾）
	var roof := Tex.mat("rust")
	l.decor(Vector3(-17, 6.55, -9.5), Vector3(15.4, 0.22, 7.9), roof, Vector3(20, 0, 0))
	l.decor(Vector3(-17, 6.55, -16.5), Vector3(15.4, 0.22, 7.9), roof, Vector3(-20, 0, 0))
	for gx in [-24.0, -10.0]:
		l.decor(Vector3(gx, 5.6, -13), Vector3(0.3, 0.9, 11.5), w)
		l.decor(Vector3(gx, 6.4, -13), Vector3(0.3, 0.8, 7.2), w)
		l.decor(Vector3(gx, 7.1, -13), Vector3(0.3, 0.7, 3.2), w)
	# 室內：方形乾草捆、板車、木箱
	l.box(Vector3(-22.8, 0.5, -17.2), Vector3(1.4, 1.0, 2.0), hay, "sand")
	l.box(Vector3(-22.8, 0.5, -15.0), Vector3(1.4, 1.0, 2.0), hay, "sand")
	l.box(Vector3(-22.8, 1.5, -16.2), Vector3(1.4, 1.0, 2.0), hay, "sand")
	l.box(Vector3(-19.5, 0.5, -18.8), Vector3(2.0, 1.0, 1.4), hay, "sand")
	l.box(Vector3(-21.5, 0.6, -9.5), Vector3(2.0, 1.2, 3.2), Tex.mat("wood_dark"), "wood")
	l.crate(-11.5, -18.6, 1.3)
	l.crate(-11.6, -17.2, 1.0, 0.0, 12.0)
	l.crate(-11.4, -7.4, 1.2, 0.0, 6.0)
	l.lamp(Vector3(-17, 4.2, -13), 1.5, 13.0)
	# 穀倉外
	l.box(Vector3(-13.0, 0.5, -4.6), Vector3(2.0, 1.0, 1.4), hay, "sand")
	l.box(Vector3(-13.0, 1.5, -4.6), Vector3(1.4, 1.0, 1.4), hay, "sand")
	l.barrel(-23.0, -4.8, "barrel_blue")


# ================================================================ 北側：筒倉

static func _silos(l: Level) -> void:
	var m := Tex.mat("silo")
	var cap := Tex.mat("metal_dark")
	for p in [Vector3(-3.5, 0, -24.5), Vector3(1.5, 0, -25.0), Vector3(-1.0, 0, -20.3)]:
		var pos: Vector3 = p
		l.cyl(pos + Vector3(0, 4.5, 0), 2.2, 9.0, m, "metal")
		l.cyl(pos + Vector3(0, 9.3, 0), 1.6, 0.6, cap, "metal", false)
		l.cyl(pos + Vector3(0, 9.8, 0), 0.8, 0.5, cap, "metal", false)


# ================================================================ 東側：農舍

static func _farmhouse(l: Level) -> void:
	var w := Tex.mat("plaster_b")
	var wood := Tex.mat("wood_dark")
	# 範圍 x 12~24、z -8~2，牆高 3.4
	l.wall_z(12, -8, 2, 3.4, w, [[-4.0, -2.0, 0.0, 2.5], [-0.5, 1.0, 1.0, 2.3]], 0.4)        # 西牆：門 + 窗
	l.wall_x(12, 24, 2, 3.4, w, [[14.0, 16.0, 1.0, 2.3], [19.0, 21.0, 0.0, 2.5]], 0.4)       # 南牆：窗 + 門
	l.wall_x(12, 24, -8, 3.4, w, [[16.0, 18.0, 1.0, 2.3]], 0.4)                              # 北牆：窗
	l.wall_z(24, -8, 2, 3.4, w, [[-4.0, -2.0, 1.0, 2.3]], 0.4)                               # 東牆：窗
	l.box(Vector3(18, 3.55, -3), Vector3(12.8, 0.3, 10.8), Tex.mat("roof"), "metal")
	l.box(Vector3(22.6, 0.4, -6.4), Vector3(1.6, 0.8, 2.2), Tex.mat("canvas"), "wood")       # 床
	l.box(Vector3(14.6, 0.45, -6.6), Vector3(2.2, 0.9, 1.0), wood, "wood")                   # 餐桌
	l.box(Vector3(23.4, 0.95, 0.4), Vector3(0.6, 1.9, 2.0), wood, "wood")                    # 櫥櫃
	l.lamp(Vector3(18, 2.9, -3), 1.2, 9.0)
	# 門廊
	l.decor(Vector3(20, 2.75, 3.1), Vector3(4.0, 0.12, 2.2), wood)
	l.box(Vector3(18.1, 1.35, 4.1), Vector3(0.16, 2.7, 0.16), wood, "wood")
	l.box(Vector3(21.9, 1.35, 4.1), Vector3(0.16, 2.7, 0.16), wood, "wood")


# ================================================================ 東北：糧倉平台

static func _dock(l: Level) -> void:
	var stone := Tex.mat("concrete")
	var sack := Tex.mat("sack")
	# 平台 x 10~26、z -27~-17、高 1.6，南側有斜坡
	l.box(Vector3(18, 0.8, -22), Vector3(16, 1.6, 10), Tex.mat("brick"))
	l.box(Vector3(18, 1.57, -22), Vector3(16, 0.1, 10), stone)
	l.box(Vector3(18, 0.645, -14), Vector3(4, 0.3, 6.21), stone, "stone", Vector3(14.93, 0, 0))
	var y := 1.62
	# 遮雨棚
	for px in [11.0, 25.0]:
		for pz in [-26.3, -21.5]:
			l.box(Vector3(px, y + 1.6, pz), Vector3(0.35, 3.2, 0.35), Tex.mat("metal_dark"), "metal")
	l.box(Vector3(18, y + 3.35, -23.9), Vector3(15.4, 0.3, 6.0), Tex.mat("rust"), "metal")
	# 成堆的糧袋（掩體）
	l.box(Vector3(14.0, y + 0.5, -25.6), Vector3(4.0, 1.0, 1.4), sack, "sand")
	l.box(Vector3(14.0, y + 1.4, -25.6), Vector3(3.0, 0.8, 1.2), sack, "sand")
	l.box(Vector3(20.3, y + 0.5, -25.7), Vector3(3.4, 1.0, 1.4), sack, "sand")
	l.box(Vector3(13.0, y + 0.5, -18.2), Vector3(3.2, 1.0, 0.8), sack, "sand")
	l.box(Vector3(23.0, y + 0.5, -18.2), Vector3(3.2, 1.0, 0.8), sack, "sand")
	l.crate(11.2, -23.0, 1.2, y)
	# 平台下
	l.crate(8.6, -18.5, 1.3)
	l.crate(8.5, -19.9, 1.0, 0.0, 16.0)
	l.sandbags(18.0, -9.6, 3.0)


# ================================================================ 遠景

static func _hills(l: Level) -> void:
	var m := Tex.mat("grass_dry")
	for i in 18:
		var ang := float(i) / 18.0 * TAU + l.rng.randf_range(-0.1, 0.1)
		# 距離要夠遠：山丘是沒有碰撞的裝飾，不能伸進圍牆裡
		var dist := l.rng.randf_range(62.0, 76.0)
		var h := l.rng.randf_range(11.0, 19.0)
		var w := l.rng.randf_range(16.0, 26.0)
		l.decor(Vector3(cos(ang) * dist, h * 0.5 - 1.5, sin(ang) * dist), Vector3(w, h, w * 0.7), m,
			Vector3(l.rng.randf_range(-7.0, 7.0), l.rng.randf_range(0.0, 180.0), l.rng.randf_range(-7.0, 7.0)),
			null, false)
	# 牆外的枯樹
	var tree := Tex.mat("tree_dead")
	for i in 14:
		var ang2 := float(i) / 14.0 * TAU + 0.2
		var d := l.rng.randf_range(34.0, 40.0)
		var th := l.rng.randf_range(6.0, 9.0)
		var p := Vector3(cos(ang2) * d, th * 0.5, sin(ang2) * d)
		l.decor(p, Vector3(0.5, th, 0.5), tree, Vector3.ZERO, null, false)
		l.decor(p + Vector3(0.8, th * 0.3, 0), Vector3(2.2, 0.2, 0.2), tree, Vector3(0, 0, 35), null, false)
		l.decor(p + Vector3(-0.7, th * 0.38, 0.3), Vector3(1.8, 0.18, 0.18), tree, Vector3(0, 40, -40), null, false)
