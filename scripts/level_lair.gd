class_name LevelLair
extends RefCounted
## 荒野軍團的巢穴「荒野廢棄大廈」：荒郊野外的一棟爛尾大樓，軍團把它當成據點。可活動範圍 ±46。
##
##   外圈（34.5 ~ 46）  荒地：岩石、枯樹。玩家從正南方的岩石屏障後面出發。
##   環形道路（26.5 ~ 33.5）  繞著據點一整圈的柏油路，裝甲車沿著它順時針巡邏（路線登記在 l.car_routes）。
##                            路面上不能放任何東西，出生點和巡邏點也都要避開它。
##   內圈（±26 以內）
##       正中央        廢棄大廈：一樓可以進入（大廳、柱子、後門），二樓以上是打不進去的殘樓
##       大廈南邊      前庭：沙包、報廢車、軍團的帳篷；一條泥土路從正門通到南邊的馬路
##       西南          瞭望台（掛梯在東側）
##       東邊          修車棚（可進入）
##       西北          油料場：高台（要走斜坡上去）、油桶、貨櫃
##       東北          廢車場
##
## 出生點的順序很重要：守軍 8 人時取前 8 個，所以前面的要平均分布在整張地圖上。
## 想調整道路：改 ROAD（道路中線離中心的距離）與 ROAD_W（路寬），路線會跟著變。

const ROAD := 30.0
const ROAD_W := 7.0
## 轉角切掉多少（讓車子轉彎比較順）
const CORNER := 5.0
## 轉角內側多鋪的一塊柏油（邊長）：車子轉彎時內側輪會切進來
const CORNER_PAD := 4.0

static var _keep: Array[Rect2] = []


static func build(l: Level) -> void:
	_keep.clear()
	l.ground("grass_dry", "sand")
	l.border("rock", 5.0, 9.5)
	_road(l)
	_tower(l)
	_forecourt(l)
	_garage(l)
	_fuel_yard(l)
	_scrapyard(l)
	_outer(l)
	l.watchtower(Vector3(-19, 0, 15), "e")
	l.far_hills("rock", 20, 66.0, 84.0, 10.0, 20.0)
	_lights(l)

	l.player_spawn = Vector3(0, 0.1, 41.5)
	# ---- 前 8 個：平均分布 ----
	l.add_spawn("rifle", Vector3(-4, 0.1, 9), [Vector3(5, 0.1, 13)])
	l.add_spawn("rifle", Vector3(0, 0.1, -6), [Vector3(-5, 0.1, -10), Vector3(5, 0.1, -3)])
	l.add_spawn("shotgun", Vector3(17, 0.1, 12), [Vector3(21, 0.1, 9)])
	l.add_spawn("sniper", Vector3(-19, 4.4, 15), [], true, 180.0)
	l.add_spawn("rifle", Vector3(-19, 1.75, -20), [Vector3(-15.5, 1.75, -19.5), Vector3(-20, 1.75, -22)])
	l.add_spawn("rifle", Vector3(18, 0.1, -17), [Vector3(12, 0.1, -21)])
	l.add_spawn("shotgun", Vector3(-14, 0.1, 3), [Vector3(-20, 0.1, 6)])
	l.add_spawn("rifle", Vector3(13, 0.1, 21), [Vector3(5, 0.1, 22)])
	# ---- 之後的：守軍更多時才會用到 ----
	l.add_spawn("shotgun", Vector3(5, 0.1, -11), [Vector3(-6, 0.1, -3)])
	l.add_spawn("rifle", Vector3(-12, 0.1, 21), [Vector3(-6, 0.1, 18)])
	l.add_spawn("rifle", Vector3(0, 0.1, -22), [Vector3(-8, 0.1, -20)])
	l.add_spawn("rifle", Vector3(22, 0.1, -3), [Vector3(15, 0.1, -6)])
	l.add_spawn("shotgun", Vector3(-22, 0.1, -7), [Vector3(-15, 0.1, -9)])
	l.add_spawn("rifle", Vector3(-40, 0.1, -12), [Vector3(-40, 0.1, 6)])
	l.add_spawn("rifle", Vector3(40, 0.1, 8), [Vector3(40, 0.1, -10)])
	l.add_spawn("shotgun", Vector3(6, 0.1, -40), [Vector3(-8, 0.1, -40)])

	# 枯樹要避開出生點、巡邏點、道路和玩家的出發點，所以最後才種
	for s in l.spawns:
		var p: Vector3 = s["pos"]
		_keep.append(Rect2(p.x - 1.8, p.z - 1.8, 3.6, 3.6))
		var path: Array = s["path"]
		for q in path:
			var w: Vector3 = q
			_keep.append(Rect2(w.x - 1.8, w.z - 1.8, 3.6, 3.6))
	_plant(l)


static func _reserve(x0: float, x1: float, z0: float, z1: float) -> void:
	_keep.append(Rect2(x0, z0, x1 - x0, z1 - z0))


# ================================================================ 環形道路

static func _road(l: Level) -> void:
	var a := ROAD - ROAD_W * 0.5
	var b := ROAD + ROAD_W * 0.5
	l.patch(-b, b, -b, -a, "asphalt")
	l.patch(-b, b, a, b, "asphalt")
	l.patch(-b, -a, -a, a, "asphalt")
	l.patch(a, b, -a, a, "asphalt")
	# 褪色的中線（一段一段的）
	var line := Tex.mat("yellow_paint")
	var t := -ROAD + 4.0
	while t < ROAD - 4.0:
		l.decor(Vector3(t, 0.03, -ROAD), Vector3(2.2, 0.02, 0.16), line, Vector3.ZERO, null, false)
		l.decor(Vector3(t, 0.03, ROAD), Vector3(2.2, 0.02, 0.16), line, Vector3.ZERO, null, false)
		l.decor(Vector3(-ROAD, 0.03, t), Vector3(0.16, 0.02, 2.2), line, Vector3.ZERO, null, false)
		l.decor(Vector3(ROAD, 0.03, t), Vector3(0.16, 0.02, 2.2), line, Vector3.ZERO, null, false)
		t += 6.5
	# 從南邊的出發點通往大廈前庭的泥土路
	l.patch(-2.4, 2.4, 2.5, a, "dirt", "sand")
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			l.patch(minf(cx * a, cx * (a - CORNER_PAD)), maxf(cx * a, cx * (a - CORNER_PAD)),
				minf(cz * a, cz * (a - CORNER_PAD)), maxf(cz * a, cz * (a - CORNER_PAD)), "asphalt")
	_reserve(-b - 0.8, b + 0.8, -b - 0.8, -a + 0.8)
	_reserve(-b - 0.8, b + 0.8, a - 0.8, b + 0.8)
	_reserve(-b - 0.8, -a + 0.8, -a, a)
	_reserve(a - 0.8, b + 0.8, -a, a)
	_reserve(-3.4, 3.4, 2.0, 40.0)
	# 四個轉角的內側：車子轉彎會切進來一點
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_reserve(minf(sx * 21.0, sx * a), maxf(sx * 21.0, sx * a), minf(sz * 21.0, sz * a), maxf(sz * 21.0, sz * a))
	# 裝甲車的巡邏路線：順時針（從上面看），從西北角出發往東。高度是路面
	var c := ROAD - CORNER
	var y := 0.02
	var route: Array = [
		Vector3(-c, y, -ROAD), Vector3(c, y, -ROAD), Vector3(ROAD, y, -c), Vector3(ROAD, y, c),
		Vector3(c, y, ROAD), Vector3(-c, y, ROAD), Vector3(-ROAD, y, c), Vector3(-ROAD, y, -c),
	]
	l.car_routes.append(route)


# ================================================================ 中央：廢棄大廈

## 佔地 x -9~9、z -14~2。一樓（高 3.6）可以進入，樓上是實心的殘樓。
static func _tower(l: Level) -> void:
	_reserve(-11.5, 11.5, -16.5, 4.5)
	var x0 := -9.0
	var x1 := 9.0
	var z0 := -14.0
	var z1 := 2.0
	var h := 3.6
	var wall := Tex.mat("ruin_a")
	var dark := Tex.mat("ruin_b")
	var slab := Tex.mat("concrete")
	l.patch(x0, x1, z0, z1, "concrete")
	# 一樓外牆：南面正門、北面後門、西面被炸開一個大洞、東面兩扇窗
	l.wall_x(x0, x1, z1, h, wall, [[-7.0, -4.6, 1.0, 2.5], [-2.0, 2.0, 0.0, 3.0], [4.6, 7.0, 1.0, 2.5]], 0.5)
	l.wall_x(x0, x1, z0, h, wall, [[-6.5, -4.5, 1.0, 2.5], [3.0, 5.0, 0.0, 2.6]], 0.5)
	l.wall_z(x0, z0, z1, h, wall, [[-10.5, -5.5, 0.0, 3.6], [-2.5, -0.5, 1.0, 2.5]], 0.5)
	l.wall_z(x1, z0, z1, h, wall, [[-11.0, -9.0, 1.0, 2.5], [-4.0, -2.0, 1.0, 2.5]], 0.5)
	# 柱子（大廳裡的掩體）
	for px in [-4.5, 4.5]:
		for pz in [-10.0, -6.0, -2.0]:
			l.box(Vector3(px, h * 0.5, pz), Vector3(0.9, h, 0.9), slab)
	# 大廳裡的東西：服務台、倒下的櫃子、木箱
	l.box(Vector3(0, 0.55, -9.0), Vector3(5.0, 1.1, 0.9), dark)
	l.box(Vector3(-6.8, 0.5, -3.6), Vector3(2.2, 1.0, 0.8), Tex.mat("metal_dark"), "metal", Vector3(0, 20, 0))
	l.crate(6.6, -12.2)
	l.crate(7.0, -5.8, 1.0)
	l.crate(-1.6, -12.6, 1.0, 0.0, 18.0)
	# 西牆被炸開的地方：瓦礫滿地
	LevelCity._rubble(l, -10.6, -9.2, 0.8)
	LevelCity._rubble(l, -7.0, -7.2, 0.6)
	# 二樓的樓板
	l.box(Vector3(0, h + 0.15, (z0 + z1) * 0.5), Vector3(x1 - x0 + 0.5, 0.3, z1 - z0 + 0.5), slab)
	# 樓上：北半邊還有六層，南半邊只剩三層，樓頂參差不齊
	var base := h + 0.3
	var hi := 19.5
	var lo := 9.8
	l.box(Vector3(0, base + hi * 0.5, -9.0), Vector3(18.0, hi, 10.0), wall)
	l.box(Vector3(-2.0, base + lo * 0.5, -1.0), Vector3(14.0, lo, 6.0), dark)
	l.decor(Vector3(6.2, base + 2.4, -1.0), Vector3(5.6, 4.8, 6.0), wall)
	l.decor(Vector3(7.0, base + 5.0, 0.4), Vector3(3.2, 0.3, 4.4), slab, Vector3(0, 0, -14))
	l.decor(Vector3(-5.0, base + lo + 1.4, -0.2), Vector3(5.0, 2.8, 3.6), dark)
	l.decor(Vector3(-5.5, base + hi + 1.5, -11.0), Vector3(6.0, 3.0, 5.0), wall)
	l.decor(Vector3(5.0, base + hi + 0.7, -7.5), Vector3(5.0, 1.4, 6.0), dark)
	l.decor(Vector3(0, base + hi + 0.1, -9.0), Vector3(17.0, 0.2, 9.4), slab)
	# 露出來的鋼筋
	var bar := Tex.mat("rust_plain")
	for i in 6:
		l.decor(Vector3(-8.0 + i * 3.1, base + hi + 1.6, -4.6 - (i % 2) * 7.8), Vector3(0.08, 3.2, 0.08), bar,
			Vector3(l.rng.randf_range(-9, 9), 0, l.rng.randf_range(-9, 9)), null, false)
	# 每層樓一圈黑洞洞的窗戶
	var win := Tex.mat("window")
	for f in 6:
		var wy := base + 1.6 + f * 3.2
		l.decor(Vector3(0, wy, z0 - 0.03), Vector3(15.6, 1.3, 0.08), win, Vector3.ZERO, null, false)
		l.decor(Vector3(x0 - 0.03, wy, -9.0), Vector3(0.08, 1.3, 8.0), win, Vector3.ZERO, null, false)
		l.decor(Vector3(x1 + 0.03, wy, -9.0), Vector3(0.08, 1.3, 8.0), win, Vector3.ZERO, null, false)
		if f < 3:
			l.decor(Vector3(-2.0, wy, z1 + 0.03), Vector3(11.6, 1.3, 0.08), win, Vector3.ZERO, null, false)
		else:
			l.decor(Vector3(0, wy, -4.0 + 0.03), Vector3(15.6, 1.3, 0.08), win, Vector3.ZERO, null, false)
	# 軍團掛在正門上面的旗子（紫色）
	_banner(l, Vector3(-3.4, 5.6, z1 + 0.28), true)
	_banner(l, Vector3(3.4, 5.6, z1 + 0.28), true)


## 軍團的紫色旗幟（純裝飾）
static func _banner(l: Level, pos: Vector3, along_x: bool) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.17, 0.62)
	m.roughness = 0.95
	var size := Vector3(1.5, 3.0, 0.06) if along_x else Vector3(0.06, 3.0, 1.5)
	l.decor(pos, size, m, Vector3.ZERO, null, false)
	var bar := Vector3(1.8, 0.08, 0.08) if along_x else Vector3(0.08, 0.08, 1.8)
	l.decor(pos + Vector3(0, 1.54, 0), bar, Tex.mat("metal_dark"), Vector3.ZERO, null, false)


# ================================================================ 大廈南邊：前庭

static func _forecourt(l: Level) -> void:
	_reserve(-10, 10, 4.5, 14.0)
	# 正門前的沙包陣地
	l.sandbags(-4.6, 6.4, 4.0)
	l.sandbags(4.6, 6.4, 4.0)
	l.sandbags(-7.2, 12.0, 3.2, false)
	l.sandbags(7.6, 15.5, 3.6)
	# 報廢車
	_wreck(l, -8.5, 18.5, 24.0, "car_a")
	_wreck(l, 9.5, 9.2, -70.0, "soot")
	_wreck(l, 16.5, 22.5, 8.0, "car_c")
	# 軍團的帳篷與補給
	LevelForest._tent(l, -13.5, 9.0, 12.0)
	LevelForest._tent(l, -10.5, 23.0, -80.0)
	_reserve(-16.5, -10.5, 6.5, 11.5)
	_reserve(-13.5, -7.5, 21.0, 25.5)
	l.crate(-4.2, 15.5)
	l.crate(-3.0, 15.7, 1.0, 0.0, 14.0)
	l.crate(3.6, 20.5, 1.2, 0.0, 30.0)
	l.barrel(4.9, 20.2, "barrel_blue")
	l.barrel(-16.0, 20.5)
	LevelCity._rubble(l, 12.5, 3.0, 0.8)
	LevelCity._rubble(l, -15.5, -3.5, 0.9)
	_reserve(10.5, 14.5, 1.0, 5.0)
	_reserve(-18.0, -13.0, -6.0, -1.0)


## 報廢的小客車（掩體）
static func _wreck(l: Level, x: float, z: float, rot_y: float, mat_name: String) -> void:
	l.box(Vector3(x, 0.62, z), Vector3(1.85, 0.75, 4.3), Tex.mat(mat_name), "metal", Vector3(0, rot_y, 0))
	var n := Node3D.new()
	n.position = Vector3(x, 0, z)
	n.rotation_degrees = Vector3(0, rot_y, 0)
	l.nav_region.add_child(n)
	l.box(Vector3(0, 1.3, 0.25), Vector3(1.7, 0.62, 2.1), Tex.mat(mat_name), "metal", Vector3.ZERO, n)
	l.decor(Vector3(0, 1.3, -0.82), Vector3(1.5, 0.45, 0.05), Tex.mat("window"), Vector3.ZERO, n, false)
	for wx in [-0.95, 0.95]:
		for wz in [-1.35, 1.4]:
			l.decor(Vector3(wx, 0.3, wz), Vector3(0.22, 0.6, 0.6), Tex.mat("rubber"), Vector3.ZERO, n, false)
	_reserve(x - 2.8, x + 2.8, z - 2.8, z + 2.8)


# ================================================================ 東邊：修車棚

## x 13~24、z 5~17：鐵皮屋，西面一個大開口（車子進出），南、北各一扇門
static func _garage(l: Level) -> void:
	_reserve(11.5, 25.5, 3.5, 18.5)
	LevelCity._house(l, 13.0, 24.0, 5.0, 17.0, 3.4, "corrug",
		[[17.0, 18.6, 0.0, 2.4]], [[19.0, 20.6, 0.0, 2.4]], [[8.0, 14.0, 0.0, 3.0]], [[9.5, 11.5, 1.1, 2.4]])
	l.patch(13.0, 24.0, 5.0, 17.0, "concrete")
	# 架在千斤頂上、拆到一半的裝甲車（掩體）
	l.box(Vector3(19.5, 1.15, 11.0), Vector3(4.6, 1.1, 2.2), Tex.mat("machine"), "metal")
	l.box(Vector3(20.2, 2.0, 11.0), Vector3(2.8, 0.6, 1.9), Tex.mat("metal_dark"), "metal")
	for jx in [17.8, 21.2]:
		for jz in [10.2, 11.8]:
			l.decor(Vector3(jx, 0.3, jz), Vector3(0.3, 0.6, 0.3), Tex.mat("rust_plain"))
	# 工作台、輪胎堆、油桶
	l.box(Vector3(22.9, 0.5, 6.3), Vector3(1.6, 1.0, 0.8), Tex.mat("wood_dark"), "wood")
	for i in 3:
		l.cyl(Vector3(14.2, 0.17 + i * 0.34, 15.8), 0.5, 0.34, Tex.mat("rubber"), "wood")
	l.cyl(Vector3(15.5, 0.17, 16.0), 0.5, 0.34, Tex.mat("rubber"), "wood")
	l.barrel(23.2, 16.0)
	l.barrel(22.5, 16.2, "barrel_blue")


# ================================================================ 西北：油料場

## 高台 x -24~-14、z -24~-17（頂面 1.62），從南邊的斜坡上去
static func _fuel_yard(l: Level) -> void:
	_reserve(-25.5, -11.5, -25.5, -8.0)
	l.platform(-24.0, -14.0, -24.0, -17.0, "concrete")
	l.ramp(-20.5, -14.0, "n")
	# 台上的油槽與沙包（沙包只擋東半邊，斜坡頂端要留空）
	l.cyl(Vector3(-22.2, 1.62 + 1.2, -22.6), 1.1, 2.4, Tex.mat("silo"), "metal")
	l.sandbags(-16.0, -17.4, 4.0, true, 1.62)
	l.barrel(-15.0, -23.2, "barrel_red", 1.62)
	l.barrel(-15.7, -23.4, "barrel_red", 1.62)
	# 台下：貨櫃與油桶
	l.container(-12.6, -20.5, false, "red")
	_reserve(-14.5, -10.5, -24.0, -17.0)
	l.barrel(-17.4, -15.6)
	l.barrel(-16.7, -15.0, "barrel_blue")
	l.barrel(-17.5, -14.6)
	l.crate(-15.2, -12.6)


# ================================================================ 東北：廢車場

static func _scrapyard(l: Level) -> void:
	_reserve(9.5, 25.5, -25.5, -8.0)
	# 疊起來的廢車殼
	l.box(Vector3(21.0, 0.7, -21.5), Vector3(4.4, 1.4, 2.0), Tex.mat("rust_plain"), "metal", Vector3(0, 8, 0))
	l.box(Vector3(21.2, 2.0, -21.4), Vector3(4.2, 1.2, 1.9), Tex.mat("car_b"), "metal", Vector3(0, -6, 0))
	l.box(Vector3(14.5, 0.7, -12.5), Vector3(2.0, 1.4, 4.4), Tex.mat("soot"), "metal", Vector3(0, 12, 0))
	l.box(Vector3(22.5, 0.7, -11.0), Vector3(2.0, 1.4, 4.2), Tex.mat("car_a"), "metal", Vector3(0, -20, 0))
	l.container(15.0, -23.6, true, "blue")
	# 輪胎堆
	for i in 4:
		l.cyl(Vector3(10.8, 0.17 + i * 0.34, -17.5), 0.5, 0.34, Tex.mat("rubber"), "wood")
	for i2 in 2:
		l.cyl(Vector3(11.9, 0.17 + i2 * 0.34, -17.0), 0.5, 0.34, Tex.mat("rubber"), "wood")
	l.crate(18.2, -13.6)
	l.crate(18.4, -12.3, 1.0)


# ================================================================ 外圈荒地

static func _outer(l: Level) -> void:
	# 玩家出發點前面的岩石屏障：一整排擋住道路上的機槍（機槍手的眼睛離地 3 公尺，所以岩石要夠高），
	# 從兩頭繞出去；再過去各有一塊矮一點的岩石可以躲
	l.rock(-8.6, 36.7, Vector3(9.2, 3.6, 2.4), 4.0)
	l.rock(0.0, 36.2, Vector3(9.4, 3.9, 2.6), -2.0)
	l.rock(8.6, 36.7, Vector3(9.2, 3.5, 2.4), -5.0)
	l.rock(-18.5, 37.6, Vector3(5.0, 2.8, 2.2), 20.0)
	l.rock(18.5, 37.6, Vector3(5.0, 2.9, 2.2), -18.0)
	_reserve(-22, 22, 34.0, 46.0)
	# 其他三邊：零星的岩石（從路的另一邊打裝甲車時的掩體）
	l.rock(-38.5, 20.0, Vector3(3.0, 2.2, 4.4), 12.0)
	l.rock(-39.5, -22.0, Vector3(3.4, 2.4, 4.0), -15.0)
	l.rock(-38.0, -1.0, Vector3(2.6, 1.6, 3.0), 30.0)
	l.rock(38.5, 22.0, Vector3(3.0, 2.3, 4.2), -10.0)
	l.rock(39.5, -20.0, Vector3(3.2, 2.0, 4.6), 18.0)
	l.rock(-20.0, -39.0, Vector3(4.6, 2.2, 3.0), 8.0)
	l.rock(18.0, -39.5, Vector3(4.4, 2.5, 3.0), -12.0)
	l.rock(-1.0, -38.0, Vector3(3.0, 1.5, 2.4), 40.0)
	_reserve(-41, -36, 17, 23)
	_reserve(-42, -37, -25, -19)
	_reserve(-40, -36, -3, 1)
	_reserve(36, 41, 19, 25)
	_reserve(37, 42, -23, -17)
	_reserve(-23, -17, -41, -37)
	_reserve(15, 21, -42, -37)
	_reserve(-3, 1, -40, -36)
	# 內圈靠路邊的矮掩體
	l.rock(-22.5, 23.0, Vector3(3.0, 1.3, 2.0), 25.0)
	l.rock(23.0, -1.5, Vector3(2.0, 1.2, 3.0), -20.0)
	l.rock(2.5, -23.5, Vector3(3.2, 1.3, 2.0), 10.0)
	_reserve(-25, -20, 21, 25)
	_reserve(21, 25, -4, 1)
	_reserve(0, 5, -25.5, -21.5)


## 隨機種枯樹：位置由固定的亂數種子決定，所以每次都一樣
static func _plant(l: Level) -> void:
	var planted := 0
	var tries := 0
	while planted < 46 and tries < 900:
		tries += 1
		var x := l.rng.randf_range(-44.0, 44.0)
		var z := l.rng.randf_range(-44.0, 44.0)
		var here := Vector2(x, z)
		var ok := true
		for r in _keep:
			if r.has_point(here):
				ok = false
				break
		if not ok:
			continue
		LevelForest._tree(l, x, z, l.rng.randf_range(4.0, 7.0))
		_keep.append(Rect2(x - 2.2, z - 2.2, 4.4, 4.4))
		planted += 1


# ================================================================ 夜晚的燈火

static func _lights(l: Level) -> void:
	l.fire_barrel(-2.9, 4.2)
	l.fire_barrel(2.9, 4.2)
	l.fire_barrel(-14.5, 12.5)
	l.fire_barrel(12.2, 19.5)
	l.fire_barrel(-17.0, -11.5)
	l.fire_barrel(13.0, -19.5)
	l.street_lamp(-21.8, -21.8)
	l.street_lamp(21.8, -21.8)
	l.street_lamp(21.8, 21.8)
	l.street_lamp(-21.8, 21.8)
	if l.is_night():
		l.night_light(Vector3(0, 2.9, -6.0), 1.8, 11.0)
		l.night_light(Vector3(18.5, 2.9, 11.0), 1.6, 9.0)
