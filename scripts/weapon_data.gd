class_name WeaponData
extends RefCounted
## 槍枝數值表。想調整手感（傷害、射速、後座力、散佈）改這裡就好。

var id := ""
var display_name := ""
var short_name := ""
## 全自動（按住連射）或半自動（一按一發）
var auto := false
## 兩發之間的間隔（秒）
var fire_interval := 0.15
var damage := 30.0
## 一次射出的彈丸數（散彈槍 > 1）
var pellets := 1
var head_mult := 4.0
## 打中腿或手臂的傷害倍率
var leg_mult := 0.75
var mag_size := 12
## 備彈量，-1 代表不用子彈（小刀）
var reserve := -1
var reserve_max := -1
var reload_time := 2.0
## 散彈槍式逐發裝填
var shell_reload := false
var shell_time := 0.5

## --- 後座力（鏡頭上跳）---
## 噴射軌跡：第 N 發造成的 (上跳角度, 水平角度)，單位為度。超過陣列長度則沿用最後一筆。
var pattern: Array[Vector2] = []
## 每發額外的隨機抖動 (垂直, 水平)
var recoil_jitter := Vector2(0.15, 0.2)
## 停火後鏡頭回正的速度
var recoil_recover := 9.0
## 停火多久後才開始回正（秒）
var recoil_delay := 0.2
## 停火多久後噴射軌跡開始歸零（秒）
var spray_reset := 0.4

## --- 散佈（準星擴張）單位為度 ---
var spread_base := 0.4
var spread_move := 2.5
var spread_air := 6.0
var spread_shot := 0.5
var spread_max := 3.0
var spread_recover := 5.0
## 散彈槍彈丸的固定散佈
var pellet_spread := 0.0

## --- 狙擊鏡 ---
## 開鏡後的視野角度，0 代表沒有鏡
var scope_fov := 0.0
var scope_spread := 0.0

## --- 第一人稱槍模的後座動畫 ---
var kick_z := 0.03
var kick_rot := 4.0
var view_pos := Vector3(0.15, -0.17, -0.38)

## --- 距離衰減 ---
var falloff_start := 20.0
var falloff_end := 60.0
var falloff_min := 0.6

var sound := "pistol"
var volume := 0.0
## 槍聲能被多遠的敵人聽見（公尺）。裝了消音管會再乘上 WeaponSystem.SILENCED_NOISE。
var noise_radius := 22.0
## 射擊後的拉栓／上膛動畫："" / "pump" / "bolt"
var cycle := ""
var draw_time := 0.35
var tracer_width := 0.012
## 撿到敵人掉落的彈藥時補充的發數（少量）
var pickup_ammo := 0

## --- 近戰（小刀）---
## 近戰武器不耗子彈、沒有聲音，攻擊距離為 melee_range 公尺
var melee := false
var melee_range := 2.2
## 從背後砍，或敵人還沒發現玩家時的傷害倍率
var backstab_mult := 4.0


static func all() -> Array[WeaponData]:
	var list: Array[WeaponData] = []

	# ---------- 1. 手槍 ----------
	var p := WeaponData.new()
	p.id = "pistol"
	p.display_name = "手槍"
	p.short_name = "手槍"
	p.auto = false
	p.fire_interval = 0.13
	p.damage = 30.0
	p.head_mult = 4.0
	p.mag_size = 12
	p.reserve = 36
	p.reserve_max = 48
	p.pickup_ammo = 6
	p.reload_time = 1.6
	p.pattern = [Vector2(1.5, 0.0)]
	p.recoil_jitter = Vector2(0.3, 0.55)
	p.recoil_recover = 11.0
	p.recoil_delay = 0.16
	p.spread_base = 0.35
	p.spread_move = 1.8
	p.spread_air = 5.0
	p.spread_shot = 0.75
	p.spread_max = 3.4
	p.spread_recover = 5.5
	p.kick_z = 0.035
	p.kick_rot = 7.0
	p.view_pos = Vector3(0.18, -0.18, -0.66)
	p.falloff_start = 14.0
	p.falloff_end = 45.0
	p.falloff_min = 0.55
	p.sound = "pistol"
	p.noise_radius = 26.0
	p.draw_time = 0.25
	list.append(p)

	# ---------- 2. 步槍 ----------
	var r := WeaponData.new()
	r.id = "rifle"
	r.display_name = "突擊步槍"
	r.short_name = "步槍"
	r.auto = true
	r.fire_interval = 0.1
	r.damage = 33.0
	r.head_mult = 4.0
	r.mag_size = 30
	r.reserve = 120
	r.reserve_max = 150
	r.pickup_ammo = 10
	r.reload_time = 2.3
	r.pattern = _rifle_pattern()
	r.recoil_jitter = Vector2(0.12, 0.16)
	r.recoil_recover = 7.5
	r.recoil_delay = 0.22
	r.spray_reset = 0.35
	r.spread_base = 0.22
	r.spread_move = 3.2
	r.spread_air = 7.0
	r.spread_shot = 0.1
	r.spread_max = 1.3
	r.spread_recover = 4.0
	r.kick_z = 0.022
	r.kick_rot = 2.2
	r.view_pos = Vector3(0.22, -0.215, -0.6)
	r.falloff_start = 25.0
	r.falloff_end = 80.0
	r.falloff_min = 0.7
	r.sound = "rifle"
	r.noise_radius = 34.0
	r.draw_time = 0.4
	list.append(r)

	# ---------- 3. 狙擊槍 ----------
	var s := WeaponData.new()
	s.id = "sniper"
	s.display_name = "狙擊槍"
	s.short_name = "狙擊"
	s.auto = false
	s.fire_interval = 1.35
	s.damage = 125.0
	s.head_mult = 2.0
	s.leg_mult = 0.7
	s.mag_size = 5
	s.reserve = 20
	s.reserve_max = 30
	s.pickup_ammo = 2
	s.reload_time = 3.0
	s.pattern = [Vector2(5.5, 0.0)]
	s.recoil_jitter = Vector2(0.5, 1.1)
	s.recoil_recover = 4.5
	s.recoil_delay = 0.3
	s.spread_base = 3.6
	s.spread_move = 5.0
	s.spread_air = 10.0
	s.spread_shot = 0.0
	s.spread_max = 0.0
	s.scope_fov = 18.0
	s.scope_spread = 0.02
	s.kick_z = 0.09
	s.kick_rot = 9.0
	s.view_pos = Vector3(0.21, -0.235, -0.58)
	s.falloff_start = 200.0
	s.falloff_end = 300.0
	s.falloff_min = 1.0
	s.sound = "sniper"
	s.volume = 2.0
	s.noise_radius = 45.0
	s.cycle = "bolt"
	s.draw_time = 0.55
	s.tracer_width = 0.02
	list.append(s)

	# ---------- 4. 散彈槍 ----------
	var g := WeaponData.new()
	g.id = "shotgun"
	g.display_name = "散彈槍"
	g.short_name = "散彈"
	g.auto = false
	g.fire_interval = 0.85
	g.damage = 15.0
	g.pellets = 9
	g.head_mult = 1.5
	g.mag_size = 7
	g.reserve = 28
	g.reserve_max = 35
	g.pickup_ammo = 3
	g.shell_reload = true
	g.shell_time = 0.45
	g.pattern = [Vector2(4.6, 0.0)]
	g.recoil_jitter = Vector2(0.5, 1.3)
	g.recoil_recover = 6.0
	g.recoil_delay = 0.25
	g.spread_base = 0.4
	g.spread_move = 1.0
	g.spread_air = 3.0
	g.spread_shot = 0.0
	g.spread_max = 0.0
	g.pellet_spread = 3.3
	g.kick_z = 0.075
	g.kick_rot = 8.0
	g.view_pos = Vector3(0.22, -0.215, -0.6)
	g.falloff_start = 7.0
	g.falloff_end = 24.0
	g.falloff_min = 0.22
	g.sound = "shotgun"
	g.volume = 1.0
	g.noise_radius = 38.0
	g.cycle = "pump"
	g.draw_time = 0.45
	g.tracer_width = 0.008
	list.append(g)

	# ---------- 5. 小刀 ----------
	# 隨身攜帶、不用子彈、沒有聲音。正面要砍好幾刀，從背後或趁敵人沒發現時一刀斃命。
	var k := WeaponData.new()
	k.id = "knife"
	k.display_name = "小刀"
	k.short_name = "小刀"
	k.melee = true
	k.auto = true
	k.fire_interval = 0.55
	k.damage = 45.0
	k.head_mult = 1.5
	k.leg_mult = 0.75
	k.mag_size = 0
	k.reserve = -1
	k.pattern = [Vector2.ZERO]
	k.recoil_jitter = Vector2.ZERO
	k.spread_base = 0.5
	k.spread_move = 0.0
	k.spread_air = 0.0
	k.spread_shot = 0.0
	k.spread_max = 0.0
	k.kick_z = 0.0
	k.kick_rot = 0.0
	k.view_pos = Vector3(0.19, -0.19, -0.43)
	k.sound = "swing"
	k.noise_radius = 0.0
	k.draw_time = 0.22
	list.append(k)

	return list


## 步槍的噴射軌跡：前幾發幾乎只往上，之後開始左右擺盪（需要「壓槍」）。
static func _rifle_pattern() -> Array[Vector2]:
	var result: Array[Vector2] = []
	var climb: Array[float] = [0.42, 0.68, 0.86, 0.94, 0.94, 0.84, 0.72, 0.56, 0.38, 0.26]
	for i in 30:
		var up := 0.14
		if i < climb.size():
			up = climb[i]
		var side := 0.0
		if i >= 4:
			var k := i - 4
			if k < 5:
				side = -0.42
			elif k < 13:
				side = 0.46
			elif k < 20:
				side = -0.5
			else:
				side = 0.4
		elif i >= 1:
			side = 0.1 if i % 2 == 0 else -0.1
		result.append(Vector2(up, side))
	return result
