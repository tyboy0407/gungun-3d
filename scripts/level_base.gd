@tool
class_name LevelBase
extends RefCounted
## 地圖「軍事基地」：舊軍殘部的營區。開闊的停機坪四周是機堡、營房、油料庫與指揮碉堡，
## 碉堡屋頂和東北角的哨塔各有一名狙擊手，開闊地很危險。
##
##   南端 (z 19~30)        ：營區大門外（出發點），隔著一道矮牆，有三個入口
##   中央 (x -8~8)         ：停機坪與一架墜毀的直升機
##   西北 (x -28~-12)      ：機堡（東面整個敞開）      西南：油料庫
##   東側 (x 14~28)        ：兩棟營房（可進入）        東南：停車場
##   北側中央 (x -6~8)     ：指揮碉堡（可進入，屋頂有狙擊手）   東北角：哨塔

static func build(l: Level) -> void:
	l.ground("gravel", "sand")
	l.patch(-8, 8, -6, 10, "asphalt")
	l.patch(-2.5, 2.5, 10, 30, "asphalt")
	LevelFarm._perimeter(l)
	_gate(l)
	_helipad(l)
	_hangar(l)
	_barracks(l)
	_bunker(l)
	_depot(l)
	_motor_pool(l)
	l.watchtower(Vector3(26, 0, -25))
	l.far_hills("grass_dry", 16, 60.0, 76.0, 9.0, 16.0)
	# 無線電塔
	var steel := Tex.mat("metal_dark")
	l.box(Vector3(10.0, 9.0, -24.0), Vector3(0.3, 18.0, 0.3), steel, "metal")
	for i in 4:
		l.decor(Vector3(10.0, 5.0 + i * 3.6, -24.0), Vector3(1.6 - i * 0.3, 0.1, 1.6 - i * 0.3), steel, Vector3.ZERO, null, false)
	# 夜晚的燈
	l.street_lamp(-5.6, 17.0)
	l.street_lamp(5.6, 17.0)
	l.street_lamp(11.5, 2.0)
	l.fire_barrel(-12.6, 9.4)

	l.player_spawn = Vector3(0, 0.1, 27)
	l.add_spawn("rifle", Vector3(-3, 0.1, 8), [Vector3(4, 0.1, -3)])
	l.add_spawn("rifle", Vector3(8, 0.1, 13), [Vector3(-6, 0.1, 14)])
	l.add_spawn("shotgun", Vector3(-20, 0.1, -16), [Vector3(-15, 0.1, -12)])
	l.add_spawn("rifle", Vector3(-24, 0.1, -11), [Vector3(-18, 0.1, -21.5)])
	l.add_spawn("rifle", Vector3(20, 0.1, 7), [Vector3(26, 0.1, 7)])
	l.add_spawn("shotgun", Vector3(18, 0.1, -3), [Vector3(25, 0.1, -3)])
	l.add_spawn("rifle", Vector3(1, 0.1, -21.5), [Vector3(-3, 0.1, -24)])
	l.add_spawn("sniper", Vector3(1, 3.9, -21.5), [], true, 180.0)
	l.add_spawn("sniper", Vector3(26, 4.4, -25), [], true, 135.0)
	l.add_spawn("rifle", Vector3(-21, 0.1, 8), [Vector3(-15, 0.1, 12.5)])
	l.add_spawn("rifle", Vector3(11, 0.1, -12), [Vector3(11, 0.1, -2)])
	l.add_spawn("shotgun", Vector3(-11, 0.1, -5), [Vector3(-9, 0.1, 5)])
	l.add_spawn("rifle", Vector3(22, 0.1, 15), [Vector3(13, 0.1, 16.5)])
	l.add_spawn("rifle", Vector3(-27, 0.1, -4), [Vector3(-27, 0.1, 1)])
	l.add_spawn("shotgun", Vector3(12, 0.1, -26), [Vector3(19, 0.1, -22)])
	l.add_spawn("rifle", Vector3(-9, 0.1, -27), [Vector3(-9, 0.1, -21)])


## 水泥護欄（矮掩體）
static func _barrier(l: Level, x: float, z: float, rot_y := 0.0) -> void:
	l.box(Vector3(x, 0.45, z), Vector3(2.4, 0.9, 0.6), Tex.mat("concrete"), "stone", Vector3(0, rot_y, 0))


## 一排裝滿土石的防爆箱
static func _hesco(l: Level, x: float, z: float, count: int, along_x := true) -> void:
	for i in count:
		var p := Vector3(x + i * 1.25, 0.6, z) if along_x else Vector3(x, 0.6, z + i * 1.25)
		l.box(p, Vector3(1.2, 1.2, 1.2), Tex.mat("sack"), "sand")


# ================================================================ 南端：大門

static func _gate(l: Level) -> void:
	l.wall_x(-30, 30, 19, 2.6, Tex.mat("concrete"),
		[[-22.0, -19.0, 0.0, 2.6], [-3.5, 3.5, 0.0, 2.6], [19.0, 22.0, 0.0, 2.6]], 0.5)
	l.decor(Vector3(-16.75, 2.75, 19), Vector3(26.5, 0.3, 0.1), Tex.mat("rust"))
	l.decor(Vector3(16.75, 2.75, 19), Vector3(26.5, 0.3, 0.1), Tex.mat("rust"))
	_barrier(l, -2.0, 16.8)
	_barrier(l, 2.0, 15.2)
	# 崗哨
	l.box(Vector3(6.0, 1.3, 21.4), Vector3(2.2, 2.6, 2.2), Tex.mat("plaster_d"))
	l.decor(Vector3(6.0, 2.7, 21.4), Vector3(2.8, 0.16, 2.8), Tex.mat("roof"))
	l.decor(Vector3(6.0, 1.7, 22.52), Vector3(1.2, 0.8, 0.06), Tex.mat("window"), Vector3.ZERO, null, false)
	# 出發點的掩體
	_barrier(l, -5.5, 23.0, 20.0)
	l.sandbags(0.0, 22.4, 3.2)
	l.truck(Vector3(-13.0, 0, 25.5), 80.0)
	l.crate(12.0, 26.0, 1.3)
	l.crate(13.3, 26.3, 1.0, 0.0, 16.0)
	l.barrel(-22.0, 27.5, "barrel_blue")
	l.barrel(22.5, 22.5)


# ================================================================ 中央：停機坪

static func _helipad(l: Level) -> void:
	var paint := Tex.mat("white_paint")
	for a in 12:
		var ang := float(a) / 12.0 * TAU
		l.decor(Vector3(cos(ang) * 5.6, 0.03, 2.0 + sin(ang) * 5.6), Vector3(2.6, 0.01, 0.3), paint,
			Vector3(0, -rad_to_deg(ang) + 90.0, 0), null, false)
	# 墜毀的直升機：機身朝北
	var olive := Tex.mat("olive")
	l.box(Vector3(0, 1.15, 1.0), Vector3(2.2, 2.1, 5.0), olive, "metal", Vector3(0, 8, 0))
	l.box(Vector3(0.5, 1.5, 6.0), Vector3(0.5, 0.5, 5.2), olive, "metal", Vector3(0, 8, 0))
	l.decor(Vector3(0.9, 2.3, 8.4), Vector3(0.14, 1.6, 0.6), olive, Vector3(0, 8, 0))
	l.decor(Vector3(-0.3, 1.7, -1.52), Vector3(1.8, 0.9, 0.06), Tex.mat("glass"), Vector3(0, 8, 0), null, false)
	l.decor(Vector3(0, 2.5, 1.0), Vector3(0.4, 0.6, 0.4), Tex.mat("metal_dark"))
	l.decor(Vector3(0, 2.85, 1.0), Vector3(11.0, 0.08, 0.36), Tex.mat("metal_dark"), Vector3(0, 35, -4))
	l.decor(Vector3(0, 2.85, 1.0), Vector3(11.0, 0.08, 0.36), Tex.mat("metal_dark"), Vector3(0, 125, 3))
	l.crate(5.6, 6.6, 1.2, 0.0, 12.0)
	l.barrel(-6.4, -3.0, "barrel_red")
	l.barrel(-6.9, -3.7, "barrel_blue")
	_hesco(l, -11.0, 11.0, 3, false)
	_hesco(l, 5.5, -9.4, 3)
	l.sandbags(-3.5, -14.4, 3.2)
	l.sandbags(5.0, -14.4, 3.2)
	# 軍用帳篷
	LevelForest._tent(l, -13.2, 2.2, 90.0)


# ================================================================ 西北：機堡

static func _hangar(l: Level) -> void:
	var w := Tex.mat("sheet")
	# 範圍 x -28~-12、z -24~-8，牆高 6；東面整個敞開
	l.wall_z(-28, -24, -8, 6.0, w, [], 0.4)
	l.wall_x(-28, -12, -24, 6.0, w, [], 0.4)
	l.wall_x(-28, -12, -8, 6.0, w, [[-22.0, -20.0, 0.0, 2.6]], 0.4)
	l.wall_z(-12, -24, -8, 6.0, w, [[-22.0, -10.0, 0.0, 4.8]], 0.4)
	l.box(Vector3(-20, 6.15, -16), Vector3(16.8, 0.3, 16.8), Tex.mat("roof"), "metal")
	LevelTown._car(l, -23.0, -20.0, 80.0, "car_b")
	l.crate(-26.5, -10.0, 1.3)
	l.crate(-26.6, -11.4, 1.0, 0.0, 12.0)
	l.box(Vector3(-27.3, 0.45, -15.5), Vector3(1.0, 0.9, 3.0), Tex.mat("wood_dark"), "wood")     # 工作台
	l.barrel(-13.6, -22.9)
	l.barrel(-14.3, -23.2, "barrel_blue")
	l.crate(-16.0, -17.0, 1.2, 0.0, 30.0)
	l.lamp(Vector3(-20, 5.2, -16), 1.5, 14.0)


# ================================================================ 東側：營房

static func _barracks(l: Level) -> void:
	var p := Tex.mat("plaster_e")
	var roof := Tex.mat("roof")
	var bed := Tex.mat("canvas")
	# 營房 A：x 14~28、z 4~10
	l.wall_x(14, 28, 4, 3.2, p, [[17.0, 18.5, 1.0, 2.2], [23.0, 24.5, 1.0, 2.2]], 0.3)
	l.wall_x(14, 28, 10, 3.2, p, [[20.0, 22.0, 0.0, 2.4]], 0.3)
	l.wall_z(14, 4, 10, 3.2, p, [[6.0, 8.0, 0.0, 2.4]], 0.3)
	l.wall_z(28, 4, 10, 3.2, p, [], 0.3)
	l.box(Vector3(21, 3.35, 7), Vector3(14.6, 0.3, 6.6), roof, "metal")
	l.box(Vector3(16.5, 0.4, 9.1), Vector3(2.0, 0.8, 1.0), bed, "wood")
	l.box(Vector3(25.0, 0.4, 9.1), Vector3(2.0, 0.8, 1.0), bed, "wood")
	l.box(Vector3(20.5, 0.4, 4.9), Vector3(2.0, 0.8, 1.0), bed, "wood")
	l.box(Vector3(26.2, 0.4, 4.9), Vector3(2.0, 0.8, 1.0), bed, "wood")
	l.lamp(Vector3(21, 2.8, 7), 1.1, 9.0)
	# 營房 B：x 14~28、z -6~0
	l.wall_x(14, 28, 0, 3.2, p, [[17.0, 18.5, 1.0, 2.2], [23.0, 24.5, 1.0, 2.2]], 0.3)
	l.wall_x(14, 28, -6, 3.2, p, [[20.0, 22.0, 0.0, 2.4]], 0.3)
	l.wall_z(14, -6, 0, 3.2, p, [[-4.0, -2.0, 0.0, 2.4]], 0.3)
	l.wall_z(28, -6, 0, 3.2, p, [], 0.3)
	l.box(Vector3(21, 3.35, -3), Vector3(14.6, 0.3, 6.6), roof, "metal")
	l.box(Vector3(16.5, 0.4, -5.1), Vector3(2.0, 0.8, 1.0), bed, "wood")
	l.box(Vector3(25.0, 0.4, -5.1), Vector3(2.0, 0.8, 1.0), bed, "wood")
	l.box(Vector3(20.5, 0.4, -0.9), Vector3(2.0, 0.8, 1.0), bed, "wood")
	l.box(Vector3(26.2, 0.4, -0.9), Vector3(2.0, 0.8, 1.0), bed, "wood")
	l.lamp(Vector3(21, 2.8, -3), 1.1, 9.0)
	# 營房北邊
	l.crate(16.0, -10.0, 1.3)
	l.crate(17.4, -10.2, 1.0, 0.0, 14.0)
	_hesco(l, 21.0, -13.0, 3)


# ================================================================ 北側：指揮碉堡

static func _bunker(l: Level) -> void:
	var c := Tex.mat("concrete")
	# 範圍 x -6~8、z -27~-18，牆厚 0.8、高 3.4
	l.wall_x(-6, 8, -18, 3.4, c, [[-4.5, -2.5, 1.1, 1.7], [-0.5, 1.5, 0.0, 2.4], [4.5, 6.5, 1.1, 1.7]], 0.8)
	l.wall_x(-6, 8, -27, 3.4, c, [], 0.8)
	l.wall_z(-6, -27, -18, 3.4, c, [[-24.0, -22.0, 0.0, 2.4]], 0.8)
	l.wall_z(8, -27, -18, 3.4, c, [], 0.8)
	l.box(Vector3(1, 3.6, -22.5), Vector3(15.0, 0.4, 10.0), c)
	l.box(Vector3(4.5, 0.45, -24.6), Vector3(2.4, 0.9, 1.2), Tex.mat("wood_dark"), "wood")       # 地圖桌
	l.box(Vector3(7.0, 0.9, -20.6), Vector3(0.8, 1.8, 1.6), Tex.mat("metal_dark"), "metal")      # 無線電
	l.lamp(Vector3(1, 2.8, -22.5), 1.0, 8.0, Color(1.0, 0.75, 0.6))
	# 屋頂上的沙包（狙擊手的掩體）
	l.sandbags(1.0, -18.4, 4.0, true, 3.8, 0.7)
	l.sandbags(-4.5, -22.0, 3.0, false, 3.8, 0.7)


# ================================================================ 西南：油料庫

static func _depot(l: Level) -> void:
	var tank := Tex.mat("silo")
	for p in [Vector3(-24, 0, 5), Vector3(-24, 0, 11), Vector3(-17, 0, 5)]:
		var pos: Vector3 = p
		l.cyl(pos + Vector3(0, 2.0, 0), 2.0, 4.0, tank, "metal")
		l.cyl(pos + Vector3(0, 4.15, 0), 1.4, 0.3, Tex.mat("metal_dark"), "metal", false)
	l.decor(Vector3(-24, 0.6, 8), Vector3(0.24, 0.24, 2.2), Tex.mat("rust_plain"))
	l.barrel(-19.6, 13.6)
	l.barrel(-18.9, 14.1, "barrel_red")
	l.barrel(-19.4, 14.6, "barrel_blue")
	l.crate(-27.6, 16.2, 1.2)


# ================================================================ 東南：停車場

static func _motor_pool(l: Level) -> void:
	l.truck(Vector3(17.0, 0, 14.5), 90.0)
	l.truck(Vector3(26.5, 0, 14.5), 0.0)
	l.barrel(11.0, 12.0, "barrel_blue")
	l.crate(21.0, 17.6, 1.2, 0.0, 8.0)
