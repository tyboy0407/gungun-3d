@tool
class_name LevelFactory
extends RefCounted
## 地圖「廢棄工廠」：一座大廠房占了地圖的大半，裡面是機器、輸送帶和死角，幾乎都是近距離交戰。
## 廠房外是南邊的卸貨場和三條窄巷。
##
##   南端 (z 4~30)         ：卸貨場（出發點在最南邊），有卡車、貨櫃、油槽
##   廠房 (x -20~20, z -22~4)：隔間牆 (z -9) 把它分成南廳（生產線）與北廳（桶槽、控制台）
##                           屋頂中央留了一道天窗，白天陽光會照進來
##   西巷、東巷、北巷      ：繞到廠房側門與後門的路；西北角有瞭望塔

static func build(l: Level) -> void:
	l.ground("concrete", "stone")
	l.patch(-30, 30, 4.3, 30, "asphalt")
	l.perimeter(["brick", "plaster_d", "brick", "plaster_e", "plaster_d", "brick"])
	_hall(l)
	_south_hall(l)
	_north_hall(l)
	_yard(l)
	_alleys(l)
	l.skyline(["brick", "plaster_d", "plaster_e"])
	# 煙囪（遠景）
	var stack := Tex.mat("brick")
	for p in [Vector3(-37, 0, -39), Vector3(41, 0, -35), Vector3(36, 0, -44)]:
		var base: Vector3 = p
		l.cyl(base + Vector3(0, 15, 0), 2.2, 30.0, stack, "stone", false)
		l.cyl(base + Vector3(0, 30.4, 0), 2.5, 0.8, Tex.mat("concrete"), "stone", false)
	# 夜晚的燈
	l.street_lamp(-9.5, 6.4)
	l.street_lamp(9.5, 6.4)
	l.fire_barrel(-28.6, -12.0)
	l.fire_barrel(27.6, -19.0)

	l.player_spawn = Vector3(0, 0.1, 27)
	l.add_spawn("rifle", Vector3(0, 0.1, 0), [Vector3(0, 0.1, -6.5)])
	l.add_spawn("rifle", Vector3(-12, 0.1, 1.5), [Vector3(-17, 0.1, -4.5)])
	l.add_spawn("shotgun", Vector3(12, 0.1, 1.5), [Vector3(4, 0.1, -7)])
	l.add_spawn("rifle", Vector3(17, 0.1, -6.8), [Vector3(11, 0.1, -7)])
	l.add_spawn("rifle", Vector3(-10, 0.1, -12), [Vector3(-16, 0.1, -19)])
	l.add_spawn("shotgun", Vector3(3, 0.1, -12), [Vector3(-6, 0.1, -17.5)])
	l.add_spawn("rifle", Vector3(14, 1.75, -18), [Vector3(18, 1.75, -16.5), Vector3(10.5, 1.75, -18.5)])
	l.add_spawn("rifle", Vector3(-25, 0.1, -8), [Vector3(-25, 0.1, 4)])
	l.add_spawn("shotgun", Vector3(25, 0.1, -10), [Vector3(25, 0.1, 0)])
	l.add_spawn("sniper", Vector3(-26, 4.4, -26), [], true, 225.0)
	l.add_spawn("rifle", Vector3(-8, 0.1, -26), [Vector3(6, 0.1, -26)])
	l.add_spawn("rifle", Vector3(16, 0.1, 12), [Vector3(10.5, 0.1, 8)])
	l.add_spawn("shotgun", Vector3(-14, 0.1, 9), [Vector3(-9, 0.1, 13)])
	l.add_spawn("rifle", Vector3(26, 0.1, 16), [Vector3(22, 0.1, 7)])
	l.add_spawn("rifle", Vector3(-26, 0.1, 16), [Vector3(-24, 0.1, 24)])
	l.add_spawn("shotgun", Vector3(-17, 0.1, -25.5), [Vector3(-22, 0.1, -23.5)])


## 機器（高掩體）
static func _machine(l: Level, x: float, z: float, along_x := true) -> void:
	var size := Vector3(3.0, 2.4, 2.2) if along_x else Vector3(2.2, 2.4, 3.0)
	l.box(Vector3(x, 1.2, z), size, Tex.mat("machine"), "metal")
	l.decor(Vector3(x, 2.6, z), size * Vector3(0.5, 0.2, 0.5), Tex.mat("rust_plain"))
	l.decor(Vector3(x + size.x * 0.3, 3.2, z), Vector3(0.3, 1.2, 0.3), Tex.mat("metal_dark"))


# ================================================================ 廠房外殼

static func _hall(l: Level) -> void:
	var w := Tex.mat("brick")
	# 南牆：左門、窗、中央大門、窗、右門
	l.wall_x(-20, 20, 4, 6.0, w, [[-15.0, -12.0, 0.0, 3.0], [-9.0, -6.0, 1.4, 3.2], [-3.0, 3.0, 0.0, 4.2],
		[6.0, 9.0, 1.4, 3.2], [12.0, 15.0, 0.0, 3.0]], 0.5)
	# 北牆：後門 + 兩扇窗
	l.wall_x(-20, 20, -22, 6.0, w, [[-18.5, -16.0, 0.0, 3.0], [-9.0, -6.0, 1.6, 3.2], [3.0, 6.0, 1.6, 3.2]], 0.5)
	# 西牆、東牆：各一扇側門
	l.wall_z(-20, -22, 4, 6.0, w, [[-4.0, -1.0, 0.0, 3.0], [-17.0, -14.0, 1.6, 3.2]], 0.5)
	l.wall_z(20, -22, 4, 6.0, w, [[-16.0, -13.0, 0.0, 3.0], [-3.0, 0.0, 1.6, 3.2]], 0.5)
	# 屋頂：中央留一道天窗
	var roof := Tex.mat("roof")
	l.box(Vector3(-11.0, 6.15, -9), Vector3(18.5, 0.3, 26.6), roof, "metal")
	l.box(Vector3(11.0, 6.15, -9), Vector3(18.5, 0.3, 26.6), roof, "metal")
	var steel := Tex.mat("metal_dark")
	for i in 6:
		l.decor(Vector3(0, 6.1, -20.0 + i * 4.4), Vector3(3.6, 0.2, 0.2), steel, Vector3.ZERO, null, false)
	# 撐住屋頂的柱子
	for cx in [-1.9, 1.9]:
		for cz in [-16.0, -3.0]:
			l.box(Vector3(cx, 3.0, cz), Vector3(0.5, 6.0, 0.5), Tex.mat("concrete"))
	# 隔間牆：把廠房分成南廳與北廳，三個門洞
	l.wall_x(-20, 20, -9, 6.0, Tex.mat("plaster_d"),
		[[-16.0, -13.0, 0.0, 3.0], [-2.0, 2.0, 0.0, 3.6], [13.0, 16.0, 0.0, 3.0]], 0.3)
	l.lamp(Vector3(-10, 5.2, -3), 1.3, 13.0)
	l.lamp(Vector3(10, 5.2, -3), 1.3, 13.0)
	l.lamp(Vector3(-10, 5.2, -15.5), 1.3, 13.0)
	l.lamp(Vector3(12, 5.2, -15.5), 1.3, 13.0)


# ================================================================ 南廳：生產線

static func _south_hall(l: Level) -> void:
	var belt := Tex.mat("machine")
	var rubber := Tex.mat("rubber")
	# 兩條輸送帶（矮掩體）
	l.box(Vector3(-10, 0.45, -2.0), Vector3(12.0, 0.9, 1.2), belt, "metal")
	l.decor(Vector3(-10, 0.93, -2.0), Vector3(12.0, 0.06, 0.9), rubber, Vector3.ZERO, null, false)
	l.box(Vector3(10, 0.45, -4.5), Vector3(12.0, 0.9, 1.2), belt, "metal")
	l.decor(Vector3(10, 0.93, -4.5), Vector3(12.0, 0.06, 0.9), rubber, Vector3.ZERO, null, false)
	_machine(l, -13.0, -6.5)
	_machine(l, -7.0, 0.8)
	_machine(l, 8.0, -0.5)
	_machine(l, 18.0, 0.0, false)
	l.crate(-18.2, 2.6, 1.3)
	l.crate(-18.3, 1.2, 1.0, 0.0, 12.0)
	l.crate(3.8, 2.6, 1.2, 0.0, 8.0)
	l.barrel(18.6, 3.0, "barrel_blue")
	l.crate(-3.6, -7.6, 1.2)
	l.crate(17.6, -3.0, 1.0, 0.0, 20.0)


# ================================================================ 北廳：桶槽與控制台

static func _north_hall(l: Level) -> void:
	var silo := Tex.mat("silo")
	l.cyl(Vector3(-14, 1.6, -16), 1.6, 3.2, silo, "metal")
	l.cyl(Vector3(-9.6, 1.6, -19.2), 1.6, 3.2, silo, "metal")
	l.decor(Vector3(-11.8, 2.6, -17.6), Vector3(0.2, 0.2, 5.0), Tex.mat("rust_plain"), Vector3(0, 54, 0))
	# 發電機（就在隔間牆中央門洞的後面）
	_machine(l, -3.2, -13.0)
	# 靠北牆的貨架
	l.box(Vector3(-4.0, 1.2, -20.6), Vector3(6.0, 2.4, 0.8), Tex.mat("wood_dark"), "wood")
	# 控制台平台 x 8~19.7、z -21.7~-15，西邊有斜坡
	l.platform(8, 19.7, -21.7, -15, "brick")
	l.ramp(5.0, -18.4, "e")
	var y := 1.62
	l.box(Vector3(16.2, y + 0.55, -21.1), Vector3(3.0, 1.1, 0.7), Tex.mat("metal_dark"), "metal")
	l.decor(Vector3(16.2, y + 1.25, -21.2), Vector3(2.6, 0.5, 0.1), Tex.mat("glass"), Vector3(-20, 0, 0), null, false)
	l.wall_x(8, 19.7, -15.1, 0.9, Tex.mat("metal_dark"), [], 0.12, y)
	l.crate(9.4, -20.8, 1.1, y)
	l.crate(12.0, -11.2, 1.3)
	l.crate(13.4, -11.4, 1.0, 0.0, 16.0)
	l.barrel(18.6, -11.0)
	l.barrel(-18.6, -10.6, "barrel_blue")


# ================================================================ 南邊：卸貨場

static func _yard(l: Level) -> void:
	l.truck(Vector3(6.0, 0, 10.0), -12.0)
	l.container(14.0, 16.0, true, "red")
	l.container(-16.0, 15.0, false, "blue")
	l.container(-16.0, 15.0, false, "green", 2.6)
	LevelTown._car(l, -22.0, 9.0, 80.0, "car_c")
	l.sandbags(-4.5, 19.5, 3.2)
	l.sandbags(5.0, 18.0, 3.2)
	l.crate(5.0, 23.5, 1.3)
	l.crate(6.3, 23.8, 1.0, 0.0, 14.0)
	l.barrel(-7.0, 24.2, "barrel_blue")
	l.barrel(-7.7, 24.7)
	l.crate(-3.6, 8.0, 1.3)
	l.crate(-3.7, 9.4, 1.0, 0.0, 22.0)
	l.crate(-3.6, 8.0, 0.9, 1.3, 10.0)
	# 油槽
	var tank := Tex.mat("silo")
	l.cyl(Vector3(25, 2.0, 9.5), 1.8, 4.0, tank, "metal")
	l.cyl(Vector3(25, 4.2, 9.5), 1.3, 0.4, Tex.mat("metal_dark"), "metal", false)
	l.decor(Vector3(22.4, 0.5, 9.5), Vector3(3.4, 0.24, 0.24), Tex.mat("rust_plain"))
	l.crate(20.5, 24.0, 1.2, 0.0, 10.0)
	l.crate(-21.5, 25.5, 1.3)


# ================================================================ 三條窄巷

static func _alleys(l: Level) -> void:
	# 西巷
	l.box(Vector3(-28.2, 0.65, -5.0), Vector3(2.2, 1.3, 1.2), Tex.mat("container_green"), "metal")   # 垃圾箱
	l.crate(-21.4, -19.0, 1.2)
	l.barrel(-28.8, 1.6)
	l.sandbags(-22.5, 0.6, 2.6)
	# 東巷
	l.crate(21.4, -5.0, 1.3)
	l.crate(21.4, -6.4, 1.0, 0.0, 12.0)
	l.barrel(28.6, -2.0, "barrel_blue")
	l.sandbags(24.0, -16.6, 2.6)
	# 北巷
	LevelPort._forklift(l, Vector3(12.0, 0, -26.6), 100.0)
	l.crate(-2.0, -28.4, 1.3)
	l.crate(-0.6, -28.6, 1.0, 0.0, 14.0)
	l.cyl(Vector3(24.5, 9.0, -26.5), 1.8, 18.0, Tex.mat("brick"), "stone")                          # 廠內的煙囪
	l.cyl(Vector3(24.5, 18.2, -26.5), 2.1, 0.6, Tex.mat("concrete"), "stone", false)
	l.watchtower(Vector3(-26, 0, -26))
