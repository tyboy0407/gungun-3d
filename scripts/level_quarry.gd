@tool
class_name LevelQuarry
extends RefCounted
## 地圖「採石礦場」：四周是岩壁的露天礦坑，東西兩側各有一層岩台，守軍占著高處往下打。
## 坑底的掩體是切好的石塊、礦車和輸送帶；想清掉岩台上的人，得從斜坡繞上去。
##
##   南端 (z 19~30)        ：出發點（工地辦公室、沙包）
##   坑底 (x -16~16)       ：石塊、礦車軌道、輸送帶、挖土機
##   西岩台 (x -30~-16)    ：高 1.6，南邊與東邊各有斜坡；上面有工具棚
##   東岩台 (x 16~30)      ：高 1.6，南邊與西邊各有斜坡；東北角還有更高的第二層（狙擊手）
##   北側中央 (z -27~-17)  ：碎石廠房（可進入）

static func build(l: Level) -> void:
	l.ground("gravel", "sand")
	l.border("rock", 8.0, 13.0)
	_west(l)
	_east(l)
	_pit(l)
	_crusher(l)
	_south(l)
	l.far_hills("rock", 16, 58.0, 72.0, 14.0, 24.0)
	# 礦坑入口（裝飾）
	l.decor(Vector3(-12, 2.2, -29.95), Vector3(4.0, 4.4, 0.12), Tex.mat("window"), Vector3.ZERO, null, false)
	l.decor(Vector3(-12, 4.5, -29.8), Vector3(4.8, 0.4, 0.4), Tex.mat("wood_dark"), Vector3.ZERO, null, false)
	for sx in [-2.2, 2.2]:
		l.decor(Vector3(-12 + sx, 2.2, -29.8), Vector3(0.4, 4.4, 0.4), Tex.mat("wood_dark"), Vector3.ZERO, null, false)
	# 夜晚的燈
	l.night_light(Vector3(0, 4.3, -16.3), 2.2, 12.0)
	l.street_lamp(-18.2, -1.0, 4.6, 1.62)
	l.street_lamp(17.2, -9.5, 4.6, 1.62)
	l.fire_barrel(6.5, 13.8)

	l.player_spawn = Vector3(0, 0.1, 26)
	l.add_spawn("rifle", Vector3(-3, 0.1, 9), [Vector3(3, 0.1, 13)])
	l.add_spawn("rifle", Vector3(2.5, 0.1, -2), [Vector3(-4, 0.1, -7)])
	l.add_spawn("shotgun", Vector3(-12, 0.1, 1), [Vector3(-13, 0.1, 7)])
	l.add_spawn("rifle", Vector3(-22, 1.75, 4), [Vector3(-20, 1.75, -6), Vector3(-26, 1.75, -2)])
	l.add_spawn("shotgun", Vector3(-25, 1.75, -9), [Vector3(-21, 1.75, -15)])
	l.add_spawn("rifle", Vector3(-6, 0.1, -20), [Vector3(-1, 0.1, -14.5)])
	l.add_spawn("rifle", Vector3(5, 0.1, -21), [Vector3(11, 0.1, -22)])
	l.add_spawn("rifle", Vector3(20, 1.75, -4), [Vector3(26, 1.75, -6), Vector3(19, 1.75, -18)])
	l.add_spawn("sniper", Vector3(27, 3.35, -21), [], true, 135.0)
	l.add_spawn("shotgun", Vector3(12, 0.1, 4), [Vector3(8, 0.1, -3)])
	l.add_spawn("rifle", Vector3(-27, 0.1, 15), [Vector3(-18, 0.1, 14)])
	l.add_spawn("rifle", Vector3(22, 0.1, 12), [Vector3(17, 0.1, 8)])
	l.add_spawn("shotgun", Vector3(3, 0.1, -15.5), [Vector3(8.5, 0.1, -5)])
	l.add_spawn("rifle", Vector3(-10, 0.1, -22), [Vector3(-13, 0.1, -13)])
	l.add_spawn("sniper", Vector3(-28, 1.75, 8), [], true, 237.0)
	l.add_spawn("rifle", Vector3(27, 0.1, 10), [Vector3(27, 0.1, 18)])


## 切好的石塊（掩體）
static func _block(l: Level, x: float, z: float, rot_y := 0.0, y := 0.0) -> void:
	l.box(Vector3(x, y + 0.65, z), Vector3(2.0, 1.3, 1.4), Tex.mat("plaster_d"), "stone", Vector3(0, rot_y, 0))


# ================================================================ 西岩台

static func _west(l: Level) -> void:
	l.platform(-30, -16, -20, 10, "rock", "gravel", 0.0, "sand")
	l.ramp(-23.0, 13.0, "n", "rock")
	l.ramp(-13.0, -8.0, "w", "rock")
	var y := 1.62
	# 工具棚 x -29.6~-24、z -19~-12
	var w := Tex.mat("sheet")
	l.wall_z(-24, -19, -12, 2.8, w, [[-16.5, -14.5, 0.0, 2.2]], 0.3, y)
	l.wall_x(-29.6, -24, -12, 2.8, w, [], 0.3, y)
	l.wall_x(-29.6, -24, -19, 2.8, w, [], 0.3, y)
	l.box(Vector3(-26.8, y + 2.95, -15.5), Vector3(6.2, 0.25, 7.6), Tex.mat("roof"), "metal")
	l.crate(-28.4, -17.6, 1.2, y)
	l.box(Vector3(-28.6, y + 0.45, -13.4), Vector3(1.6, 0.9, 0.9), Tex.mat("wood_dark"), "wood")
	_block(l, -19.0, 7.5, 0.0, y)
	_block(l, -22.5, -10.6, 90.0, y)
	l.rock(-17.0, 2.0, Vector3(1.4, 1.0, 3.0), 0.0, y)
	l.rock(-17.0, -14.0, Vector3(1.4, 1.1, 2.6), 0.0, y)
	l.barrel(-28.6, 2.0, "barrel_blue", y)
	l.barrel(-28.0, 2.7, "barrel_red", y)
	l.crate(-26.0, 6.2, 1.2, y, 14.0)


# ================================================================ 東岩台

static func _east(l: Level) -> void:
	l.platform(16, 30, -24, 2, "rock", "gravel", 0.0, "sand")
	l.ramp(23.0, 5.0, "n", "rock")
	l.ramp(13.0, -14.0, "e", "rock")
	# 第二層：x 22~30、z -24~-14，從第一層再往上 1.6 公尺
	l.platform(22, 30, -24, -14, "rock", "gravel", 1.6, "sand")
	l.ramp(26.0, -11.0, "n", "rock", 1.6)
	var y := 1.62
	l.rock(20.5, -0.5, Vector3(2.4, 1.1, 1.2), 0.0, y)
	l.rock(17.0, -20.0, Vector3(1.2, 1.2, 2.4), 0.0, y)
	_block(l, 28.0, -2.5, 90.0, y)
	l.crate(17.4, -5.6, 1.2, y)
	l.crate(17.5, -6.9, 1.0, y, 18.0)
	l.barrel(29.0, -9.0, "barrel_red", y)
	l.rock(23.2, -17.0, Vector3(1.2, 1.0, 2.6), 0.0, 3.22)
	l.crate(29.0, -15.2, 1.1, 3.22)


# ================================================================ 坑底

static func _pit(l: Level) -> void:
	_block(l, -8.0, 8.0)
	_block(l, -3.0, 3.0)
	_block(l, 4.0, 8.0)
	_block(l, 9.0, 2.0)
	_block(l, -10.0, -3.0)
	_block(l, 11.0, -6.0)
	_block(l, -5.0, -12.0)
	_block(l, 2.5, -12.0, 90.0)
	l.box(Vector3(4.0, 1.95, 8.0), Vector3(1.6, 1.3, 1.2), Tex.mat("plaster_d"), "stone")
	# 礦車軌道與礦車
	var rail := Tex.mat("metal_dark")
	for sx in [-0.7, 0.7]:
		l.decor(Vector3(sx, 0.06, -2.5), Vector3(0.1, 0.1, 29.0), rail, Vector3.ZERO, null, false)
	for i in 15:
		l.decor(Vector3(0, 0.03, -16.0 + i * 2.0), Vector3(1.9, 0.06, 0.24), Tex.mat("wood_dark"), Vector3.ZERO, null, false)
	for cz in [2.5, -9.5]:
		l.box(Vector3(0, 0.75, cz), Vector3(1.4, 1.0, 2.0), Tex.mat("rust_plain"), "metal")
		l.decor(Vector3(0, 1.3, cz), Vector3(1.1, 0.25, 1.6), Tex.mat("rock"), Vector3.ZERO, null, false)
	# 輸送帶：一道長長的矮牆
	l.box(Vector3(6.0, 0.75, -11.5), Vector3(1.2, 1.5, 9.0), Tex.mat("machine"), "metal")
	l.decor(Vector3(6.0, 1.56, -11.5), Vector3(0.9, 0.12, 9.0), Tex.mat("rubber"), Vector3.ZERO, null, false)
	# 碎石堆
	l.rock(-13.0, 18.0, Vector3(3.0, 1.6, 2.6), 30.0)
	l.rock(14.0, 10.0, Vector3(2.6, 1.5, 2.2), -20.0)
	l.rock(13.0, -2.0, Vector3(2.2, 1.4, 2.0), 15.0)
	l.rock(-13.5, -24.0, Vector3(2.4, 1.6, 2.2), -25.0)
	_excavator(l, Vector3(-8.0, 0, 15.0), 0.0)


static func _excavator(l: Level, pos: Vector3, rot_y: float) -> void:
	var t := Node3D.new()
	t.position = pos
	t.rotation_degrees = Vector3(0, rot_y, 0)
	l.nav_region.add_child(t)
	var paint := Tex.mat("yellow_paint")
	var dark := Tex.mat("metal_dark")
	l.box(Vector3(0, 0.45, 0), Vector3(3.0, 0.9, 4.4), dark, "metal", Vector3.ZERO, t)       # 履帶
	l.box(Vector3(0, 1.75, 0.4), Vector3(2.4, 1.7, 2.8), paint, "metal", Vector3.ZERO, t)    # 車身
	l.decor(Vector3(0.5, 2.2, -1.02), Vector3(1.0, 0.7, 0.05), Tex.mat("glass"), Vector3.ZERO, t, false)
	l.decor(Vector3(-0.6, 3.3, -2.6), Vector3(0.5, 0.5, 5.0), paint, Vector3(38, 0, 0), t)   # 大臂
	l.decor(Vector3(-0.6, 3.5, -5.6), Vector3(0.4, 0.4, 3.4), paint, Vector3(-62, 0, 0), t)  # 小臂
	l.decor(Vector3(-0.6, 1.5, -6.5), Vector3(1.1, 0.9, 1.0), dark, Vector3(20, 0, 0), t)    # 挖斗


# ================================================================ 北側：碎石廠房

static func _crusher(l: Level) -> void:
	var w := Tex.mat("sheet")
	# 範圍 x -8~8、z -27~-17，牆高 5
	l.wall_x(-8, 8, -17, 5.0, w, [[-3.0, 3.0, 0.0, 3.6]], 0.4)                    # 南牆：大門
	l.wall_z(-8, -27, -17, 5.0, w, [[-23.0, -21.0, 0.0, 2.6]], 0.4)               # 西牆：門
	l.wall_z(8, -27, -17, 5.0, w, [[-23.0, -21.0, 0.0, 2.6]], 0.4)                # 東牆：門
	l.wall_x(-8, 8, -27, 5.0, w, [], 0.4)
	l.box(Vector3(0, 5.15, -22), Vector3(16.8, 0.3, 10.8), Tex.mat("roof"), "metal")
	l.box(Vector3(0, 1.5, -24.4), Vector3(4.0, 3.0, 2.4), Tex.mat("machine"), "metal")       # 碎石機
	l.decor(Vector3(0, 3.6, -24.4), Vector3(2.6, 1.2, 1.8), Tex.mat("rust_plain"))
	l.crate(-6.4, -25.4, 1.3)
	l.crate(6.2, -18.6, 1.2, 0.0, 10.0)
	l.barrel(6.6, -25.6, "barrel_red")
	l.lamp(Vector3(0, 4.2, -21), 1.4, 12.0)


# ================================================================ 南端：出發點

static func _south(l: Level) -> void:
	l.container(-14.0, 25.0, true, "blue")
	l.sandbags(0.0, 21.5, 3.4)
	l.truck(Vector3(10.0, 0, 20.5), -70.0)
	l.crate(-5.5, 24.0, 1.3)
	l.crate(-4.2, 24.3, 1.0, 0.0, 16.0)
	l.barrel(5.5, 27.6, "barrel_blue")
	l.barrel(6.2, 28.2)
	l.crate(21.0, 25.5, 1.2, 0.0, 10.0)
	l.rock(-24.0, 23.5, Vector3(2.4, 1.5, 2.0), 20.0)
