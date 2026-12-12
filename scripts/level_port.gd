@tool
class_name LevelPort
extends RefCounted
## 地圖「貨櫃港口」：貨櫃排成的窄巷、一座可以進去的倉庫、裝卸平台，北邊停著一艘貨輪。
## 巷子裡視線很短，轉角常常就是敵人；倉庫屋頂下與平台上則能看得比較遠。
##
##   南端 (z 19~30)        ：出發點，被一排貨櫃擋在外面，有三個缺口
##   中央 (x -11~11)       ：貨櫃場（四排貨櫃、三條南北向的巷子），上方是龍門吊
##   西側 (x -28~-15)      ：倉庫（可進入）與堆貨空地
##   東側 (x 15~28)        ：裝卸平台（南北各一道斜坡），上面有調度室
##   北端 (z -25~-15)      ：碼頭，貨輪的船身就是北邊的牆；東北角有瞭望塔

static func build(l: Level) -> void:
	l.ground("concrete", "stone")
	l.patch(-30, 30, -25.4, -15, "asphalt")
	_walls(l)
	_ship(l)
	_south_row(l)
	_yard(l)
	_crane(l)
	_warehouse(l)
	_dock(l)
	_quay(l)
	_lights(l)

	l.player_spawn = Vector3(0, 0.1, 26)
	l.add_spawn("rifle", Vector3(0, 0.1, 6), [Vector3(0, 0.1, -3)])
	l.add_spawn("rifle", Vector3(-6, 0.1, -2), [Vector3(-6, 0.1, 10)])
	l.add_spawn("shotgun", Vector3(6, 0.1, 9), [Vector3(6, 0.1, -6)])
	l.add_spawn("rifle", Vector3(-13.6, 0.1, 13), [Vector3(-13.6, 0.1, 7)])
	l.add_spawn("shotgun", Vector3(-20, 0.1, -3), [Vector3(-18, 0.1, -10)])
	l.add_spawn("rifle", Vector3(-22, 0.1, 11.5), [Vector3(-16, 0.1, 15.5)])
	l.add_spawn("rifle", Vector3(19, 1.75, 2), [Vector3(24.5, 1.75, 6.2), Vector3(17, 1.75, -6)])
	l.add_spawn("shotgun", Vector3(22, 0.1, 16), [Vector3(16, 0.1, 13)])
	l.add_spawn("rifle", Vector3(-10, 0.1, -19), [Vector3(2, 0.1, -17)])
	l.add_spawn("sniper", Vector3(25.5, 4.4, -21), [], true, 135.0)
	l.add_spawn("rifle", Vector3(12, 0.1, -19), [Vector3(20, 0.1, -17)])
	l.add_spawn("shotgun", Vector3(-25, 0.1, -19), [Vector3(-23, 0.1, -15.5)])
	l.add_spawn("rifle", Vector3(0, 0.1, -12), [Vector3(-6, 0.1, -14.5)])
	l.add_spawn("rifle", Vector3(13.3, 0.1, -7), [Vector3(13.3, 0.1, 9)])
	l.add_spawn("rifle", Vector3(-25, 0.1, 15), [Vector3(-27, 0.1, 6)])


static func _walls(l: Level) -> void:
	var m := Tex.mat("concrete")
	l.box(Vector3(-30.6, 2.6, 0), Vector3(1.2, 5.2, 62.4), m)
	l.box(Vector3(30.6, 2.6, 0), Vector3(1.2, 5.2, 62.4), m)
	l.box(Vector3(0, 2.6, 30.6), Vector3(62.4, 5.2, 1.2), m)
	var cap := Tex.mat("rust")
	l.decor(Vector3(-30.3, 5.4, 0), Vector3(0.1, 0.4, 62), cap)
	l.decor(Vector3(30.3, 5.4, 0), Vector3(0.1, 0.4, 62), cap)
	l.decor(Vector3(0, 5.4, 30.3), Vector3(62, 0.4, 0.1), cap)
	# 牆外堆得老高的貨櫃與遠方的吊車（純裝飾）
	var colors := ["container_blue", "container_red", "container_green", "rust"]
	for i in 12:
		var z := -22.0 + i * 5.0
		for side in [-1.0, 1.0]:
			var n := l.rng.randi_range(2, 4)
			for k in n:
				var c: String = colors[l.rng.randi_range(0, 3)]
				l.decor(Vector3(side * (33.5 + l.rng.randf_range(0.0, 0.6)), 1.3 + k * 2.6, z), Vector3(2.44, 2.6, 6.06),
					Tex.mat(c), Vector3.ZERO, null, false)
	for i in 10:
		var x := -27.0 + i * 6.2
		var n2 := l.rng.randi_range(2, 4)
		for k in n2:
			var c2: String = colors[l.rng.randi_range(0, 3)]
			l.decor(Vector3(x, 1.3 + k * 2.6, 33.2), Vector3(6.06, 2.6, 2.44), Tex.mat(c2), Vector3.ZERO, null, false)
	var steel := Tex.mat("yellow_paint")
	for p in [Vector3(-46, 0, -6), Vector3(47, 0, 12), Vector3(-44, 0, 26)]:
		var base: Vector3 = p
		l.decor(base + Vector3(0, 13, 0), Vector3(1.6, 26, 1.6), steel, Vector3.ZERO, null, false)
		l.decor(base + Vector3(0, 25, -7), Vector3(1.2, 1.2, 26), steel, Vector3(12, 0, 0), null, false)


## 北邊的貨輪：船身當作圍牆
static func _ship(l: Level) -> void:
	l.box(Vector3(0, 4.5, -28.5), Vector3(66, 9, 6.2), Tex.mat("hull"), "metal")
	l.decor(Vector3(0, 0.9, -25.37), Vector3(66, 1.8, 0.06), Tex.mat("hull_red"), Vector3.ZERO, null, false)
	l.decor(Vector3(0, 9.3, -25.6), Vector3(66, 0.6, 0.12), Tex.mat("white_paint"), Vector3.ZERO, null, false)
	var white := Tex.mat("white_paint")
	l.decor(Vector3(19, 13.5, -29.5), Vector3(12, 9, 5), white, Vector3.ZERO, null, false)        # 船橋
	l.decor(Vector3(19, 18.6, -29.5), Vector3(14, 1.2, 6), white, Vector3.ZERO, null, false)
	l.decor(Vector3(22, 21.5, -30), Vector3(2.6, 5, 2.6), Tex.mat("hull_red"), Vector3.ZERO, null, false)   # 煙囪
	var win := Tex.mat("window")
	for i in 5:
		l.decor(Vector3(14.6 + i * 2.2, 15.5, -26.98), Vector3(1.2, 0.9, 0.06), win, Vector3.ZERO, null, false)
	# 甲板上的貨櫃
	for i in 6:
		var x := -26.0 + i * 6.4
		var c: String = ["container_red", "container_blue", "container_green"][i % 3]
		l.decor(Vector3(x, 10.3, -28.6), Vector3(6.06, 2.6, 2.44), Tex.mat(c), Vector3.ZERO, null, false)
		if i % 2 == 0:
			l.decor(Vector3(x, 12.9, -28.6), Vector3(6.06, 2.6, 2.44), Tex.mat("rust"), Vector3.ZERO, null, false)


# ================================================================ 南端：出發點外的一排貨櫃

static func _south_row(l: Level) -> void:
	l.container(-25.0, 19.0, true, "red")
	l.container(-14.5, 19.0, true, "blue")
	l.container(-14.5, 19.0, true, "green", 2.6)
	l.container(-8.4, 19.0, true, "green")
	l.container(8.4, 19.0, true, "red")
	l.container(14.5, 19.0, true, "green")
	l.container(14.5, 19.0, true, "blue", 2.6)
	l.container(25.0, 19.0, true, "blue")
	l.crate(29.1, 19.0, 1.3)
	l.sandbags(0.0, 21.2, 3.4)
	l.crate(-6.5, 24.5, 1.3)
	l.crate(-5.2, 24.8, 1.0, 0.0, 14.0)
	l.barrel(7.5, 27.5, "barrel_blue")
	l.barrel(8.2, 28.1)
	_forklift(l, Vector3(18.5, 0, 25.5), 30.0)
	l.crate(-20.0, 26.5, 1.2, 0.0, 8.0)


## 堆高機（掩體）
static func _forklift(l: Level, pos: Vector3, rot_y: float) -> void:
	var t := Node3D.new()
	t.position = pos
	t.rotation_degrees = Vector3(0, rot_y, 0)
	l.nav_region.add_child(t)
	var paint := Tex.mat("yellow_paint")
	var dark := Tex.mat("metal_dark")
	l.box(Vector3(0, 0.75, 0.2), Vector3(1.3, 1.1, 2.0), paint, "metal", Vector3.ZERO, t)
	l.box(Vector3(0, 1.1, -1.05), Vector3(1.1, 2.2, 0.16), dark, "metal", Vector3.ZERO, t)    # 門架
	l.decor(Vector3(0, 0.12, -1.7), Vector3(0.9, 0.06, 1.2), dark, Vector3.ZERO, t)          # 貨叉
	for sx in [-0.55, 0.55]:
		for sz in [-0.3, 1.25]:
			l.decor(Vector3(sx, 1.85, sz), Vector3(0.07, 1.1, 0.07), dark, Vector3.ZERO, t)
	l.decor(Vector3(0, 2.42, 0.48), Vector3(1.3, 0.06, 1.75), dark, Vector3.ZERO, t)
	for wx in [-0.68, 0.68]:
		for wz in [-0.45, 0.9]:
			l.cyl(Vector3(wx, 0.32, wz), 0.32, 0.22, Tex.mat("rubber"), "wood", false, Vector3(0, 0, 90), t)


# ================================================================ 中央：貨櫃場

static func _yard(l: Level) -> void:
	# 四排南北向的貨櫃，中間留下三條巷子（x ≈ -6、0、6）
	l.container(-9.0, 10.0, false, "blue")
	l.container(-9.0, 1.0, false, "red")
	l.container(-9.0, 1.0, false, "green", 2.6)
	l.container(-9.0, -9.0, false, "green")
	l.container(-3.0, 12.0, false, "green")
	l.container(-3.0, 12.0, false, "red", 2.6)
	l.container(-3.0, -4.0, false, "blue")
	l.container(3.0, 5.0, false, "red")
	l.container(3.0, -10.0, false, "green")
	l.container(3.0, -10.0, false, "blue", 2.6)
	l.container(9.0, 11.0, false, "blue")
	l.container(9.0, 1.5, false, "green")
	l.container(9.0, 1.5, false, "red", 2.6)
	l.container(9.0, -8.5, false, "blue")
	# 巷口的雜物
	l.crate(-6.9, 16.0, 1.2)
	l.barrel(0.9, 16.4)
	l.barrel(-0.9, -8.6, "barrel_blue")
	l.crate(5.0, -14.3, 1.2, 0.0, 10.0)
	l.crate(-3.0, 4.6, 1.3)
	l.crate(3.0, 12.2, 1.3, 0.0, 8.0)
	l.crate(3.0, 13.6, 1.0, 0.0, 20.0)


## 橫跨貨櫃場的龍門吊
static func _crane(l: Level) -> void:
	var steel := Tex.mat("yellow_paint")
	for lx in [-11.3, 11.3]:
		for lz in [-2.0, 4.0]:
			l.box(Vector3(lx, 4.7, lz), Vector3(0.6, 9.4, 0.6), steel, "metal")
		l.decor(Vector3(lx, 9.2, 1.0), Vector3(0.5, 0.5, 6.6), steel)
		l.decor(Vector3(lx, 4.6, 1.0), Vector3(0.24, 0.24, 8.4), steel, Vector3(45, 0, 0))
	l.decor(Vector3(0, 9.7, -2.0), Vector3(24.0, 0.9, 0.8), steel)
	l.decor(Vector3(0, 9.7, 4.0), Vector3(24.0, 0.9, 0.8), steel)
	l.decor(Vector3(2.0, 8.7, 1.0), Vector3(3.0, 1.6, 5.0), Tex.mat("metal_dark"))            # 吊車台
	l.decor(Vector3(2.0, 6.9, 1.0), Vector3(0.08, 2.4, 0.08), Tex.mat("metal_dark"), Vector3.ZERO, null, false)
	l.decor(Vector3(2.0, 4.6, 1.0), Vector3(2.44, 2.6, 6.06), Tex.mat("container_red"))        # 吊在半空的貨櫃


# ================================================================ 西側：倉庫

static func _warehouse(l: Level) -> void:
	var w := Tex.mat("sheet")
	# 範圍 x -28~-15、z -13~3，牆高 4.6
	l.wall_z(-15, -13, 3, 4.6, w, [[-7.0, -3.0, 0.0, 3.4]], 0.4)                 # 東牆：大門
	l.wall_x(-28, -15, 3, 4.6, w, [[-24.0, -22.0, 0.0, 2.6]], 0.4)               # 南牆：門
	l.wall_x(-28, -15, -13, 4.6, w, [[-20.0, -18.0, 0.0, 2.6]], 0.4)             # 北牆：門
	l.wall_z(-28, -13, 3, 4.6, w, [], 0.4)                                       # 西牆
	l.box(Vector3(-21.5, 4.75, -5), Vector3(13.8, 0.3, 16.8), Tex.mat("roof"), "metal")
	var wood := Tex.mat("wood_dark")
	l.crate(-26.5, 1.5, 1.3)
	l.crate(-26.5, 0.1, 1.0, 0.0, 12.0)
	l.crate(-26.5, 1.5, 1.0, 1.3, 22.0)
	l.crate(-16.8, -11.5, 1.3)
	l.crate(-16.9, -10.1, 1.0, 0.0, 18.0)
	l.box(Vector3(-27.3, 1.0, -6.0), Vector3(0.6, 2.0, 5.0), wood, "wood")       # 貨架
	l.crate(-24.5, -8.0, 1.2, 0.0, 30.0)
	l.crate(-23.5, -1.5, 1.2)
	l.barrel(-16.0, 1.8, "barrel_blue")
	l.lamp(Vector3(-21.5, 3.9, -5), 1.4, 12.0)
	# 倉庫南邊的堆貨空地
	l.crate(-24.0, 9.0, 1.3)
	l.crate(-22.7, 9.2, 1.0, 0.0, 15.0)
	l.barrel(-17.0, 13.6)
	l.sandbags(-19.0, 6.5, 3.0)


# ================================================================ 東側：裝卸平台

static func _dock(l: Level) -> void:
	# 平台 x 15~28、z -8~8、高 1.6，南北各一道斜坡
	l.platform(15, 28, -8, 8, "brick")
	l.ramp(21.5, 11.0, "n")
	l.ramp(21.5, -11.0, "s")
	var y := 1.62
	var m := Tex.mat("brick")
	l.wall_z(15.2, -8, 8, 0.9, m, [], 0.4, y)
	l.wall_x(15, 19.5, 7.8, 0.9, m, [], 0.4, y)
	l.wall_x(23.5, 28, 7.8, 0.9, m, [], 0.4, y)
	l.wall_x(15, 19.5, -7.8, 0.9, m, [], 0.4, y)
	l.wall_x(23.5, 28, -7.8, 0.9, m, [], 0.4, y)
	# 調度室
	var p := Tex.mat("plaster_d")
	l.wall_z(23.6, -1.2, 4.4, 2.7, p, [[0.4, 1.9, 0.0, 2.1]], 0.3, y)
	l.wall_x(23.6, 27.8, -1.2, 2.7, p, [[24.8, 26.4, 0.9, 1.9]], 0.3, y)
	l.wall_x(23.6, 27.8, 4.4, 2.7, p, [[24.8, 26.4, 0.9, 1.9]], 0.3, y)
	l.wall_z(27.8, -1.2, 4.4, 2.7, p, [], 0.3, y)
	l.box(Vector3(25.7, y + 2.8, 1.6), Vector3(4.8, 0.2, 6.2), Tex.mat("roof"), "metal")
	l.lamp(Vector3(25.7, y + 2.3, 1.6), 1.0, 7.0)
	l.crate(17.0, 5.0, 1.2, y)
	l.crate(18.3, 5.2, 1.0, y, 20.0)
	l.sandbags(19.0, -4.0, 2.6, true, y)
	l.barrel(26.6, 6.6, "barrel_blue", y)
	l.crate(26.5, -6.0, 1.2, y, 12.0)
	# 平台南邊
	l.container(26.2, 14.2, false, "green")
	l.crate(14.5, 16.5, 1.3)
	l.barrel(11.5, 15.6)


# ================================================================ 北端：碼頭

static func _quay(l: Level) -> void:
	var dark := Tex.mat("metal_dark")
	for i in 7:
		l.cyl(Vector3(-24.0 + i * 8.0, 0.35, -24.6), 0.28, 0.7, dark, "metal")     # 繫船柱
	l.container(-18.0, -20.0, true, "red")
	l.crate(-6.0, -21.0, 1.3)
	l.crate(-4.7, -21.2, 1.0, 0.0, 14.0)
	l.crate(-6.0, -21.0, 1.0, 1.3, 25.0)
	l.sandbags(4.0, -19.0, 3.2)
	_forklift(l, Vector3(9.0, 0, -22.3), -70.0)
	l.barrel(16.0, -23.6)
	l.barrel(16.7, -23.9, "barrel_blue")
	l.watchtower(Vector3(25.5, 0, -21))


static func _lights(l: Level) -> void:
	# 龍門吊上的探照燈、碼頭的兩盞路燈、堆貨空地的火桶
	l.night_light(Vector3(0, 8.6, 1.0), 2.6, 17.0, Color(0.95, 0.95, 1.0))
	l.street_lamp(-12.0, -23.6)
	l.street_lamp(10.5, -15.6)
	l.fire_barrel(-20.5, 14.5)
