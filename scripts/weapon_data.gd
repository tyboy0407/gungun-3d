class_name WeaponData
extends RefCounted
## 槍枝數值表。想調整手感（傷害、射速、後座力、散佈）改這裡就好。

## 槍種：pistol / rifle / sniper / shotgun / knife。彈藥、升級、手電筒、消音管都是跟著槍種走的。
var id := ""
## 目前用的型號（MODELS 的 key）；空字串代表基本款
var model := ""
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


## 同一個槍種底下的其他型號。cat 槍種、price 軍械庫的價格、mag_price 補一個彈匣的價格。
## 數值在 apply_model() 裡；外觀在 GunBuilder._variant() 裡。想加新型號：這裡加一筆，那兩處各加一段。
const MODELS := {
	"pistol_heavy": {
		"cat": "pistol", "name": "重型手槍「鐵砧」", "short": "重手槍", "price": 340, "mag_price": 16,
		"desc": "大口徑、七發彈匣。兩槍就能放倒一個人，但後座力大、射速慢。",
	},
	"rifle_battle": {
		"cat": "rifle", "name": "戰鬥步槍「長釘」", "short": "戰鬥步槍", "price": 620, "mag_price": 30,
		"desc": "全威力彈、二十發彈匣。單發傷害高、打得遠，連射很難壓住。",
	},
	"rifle_smg": {
		"cat": "rifle", "name": "衝鋒槍「黃蜂」", "short": "衝鋒槍", "price": 480, "mag_price": 24,
		"desc": "射速極快、邊跑邊打也準，槍聲比較小。距離一拉開傷害就掉得很快。",
	},
	"sniper_semi": {
		"cat": "sniper", "name": "半自動狙擊槍「獵隼」", "short": "半自動狙擊", "price": 760, "mag_price": 38,
		"desc": "十發彈匣、不用拉栓，開鏡可以連續射擊。單發威力比栓動式低，打身體要兩槍。",
	},
	"shotgun_auto": {
		"cat": "shotgun", "name": "連發散彈槍「拆門者」", "short": "連發散彈", "price": 560, "mag_price": 24,
		"desc": "半自動、不用拉護木，近距離可以連續轟擊。散佈比較大、彈倉少一發。",
	},
}


## 某個槍種有哪些型號（不含基本款）
static func models_for(cat: String) -> Array[String]:
	var list: Array[String] = []
	for m in MODELS:
		if str(MODELS[m]["cat"]) == cat:
			list.append(str(m))
	return list


## 把一把基本款的數值換成指定型號的數值。型號不存在或槍種不對就什麼都不做。
static func apply_model(d: WeaponData, model_id: String) -> void:
	if not MODELS.has(model_id) or str(MODELS[model_id]["cat"]) != d.id:
		return
	var info: Dictionary = MODELS[model_id]
	d.model = model_id
	d.display_name = info["name"]
	d.short_name = info["short"]
	match model_id:
		"pistol_heavy":
			d.fire_interval = 0.3
			d.damage = 58.0
			d.head_mult = 3.0
			d.mag_size = 7
			d.reserve = 28
			d.reserve_max = 35
			d.pickup_ammo = 4
			d.reload_time = 1.9
			d.pattern = [Vector2(3.4, 0.0)]
			d.recoil_jitter = Vector2(0.45, 0.85)
			d.recoil_recover = 8.0
			d.spread_shot = 1.1
			d.spread_max = 3.8
			d.kick_z = 0.06
			d.kick_rot = 12.0
			d.falloff_start = 20.0
			d.falloff_end = 60.0
			d.falloff_min = 0.65
			d.volume = 1.0
			d.noise_radius = 32.0
		"rifle_battle":
			d.fire_interval = 0.15
			d.damage = 48.0
			d.mag_size = 20
			d.reserve = 80
			d.reserve_max = 100
			d.pickup_ammo = 7
			d.reload_time = 2.5
			for i in d.pattern.size():
				d.pattern[i] = Vector2(d.pattern[i].x * 1.5, d.pattern[i].y * 1.25)
			d.recoil_jitter = Vector2(0.2, 0.26)
			d.spread_shot = 0.16
			d.spread_max = 1.7
			d.kick_z = 0.032
			d.kick_rot = 3.4
			d.falloff_start = 38.0
			d.falloff_end = 110.0
			d.falloff_min = 0.8
			d.volume = 1.0
			d.noise_radius = 39.0
		"rifle_smg":
			d.fire_interval = 0.07
			d.damage = 21.0
			d.mag_size = 35
			d.reserve = 140
			d.reserve_max = 175
			d.pickup_ammo = 12
			d.reload_time = 1.9
			for i in d.pattern.size():
				d.pattern[i] = d.pattern[i] * 0.6
			d.spread_base = 0.32
			d.spread_move = 1.5
			d.spread_air = 5.0
			d.kick_z = 0.014
			d.kick_rot = 1.5
			d.falloff_start = 12.0
			d.falloff_end = 40.0
			d.falloff_min = 0.5
			d.volume = -2.0
			d.noise_radius = 27.0
			d.draw_time = 0.3
		"sniper_semi":
			d.fire_interval = 0.4
			d.damage = 80.0
			d.head_mult = 2.5
			d.mag_size = 10
			d.reserve = 30
			d.reserve_max = 40
			d.pickup_ammo = 3
			d.reload_time = 2.8
			d.pattern = [Vector2(3.4, 0.0)]
			d.recoil_jitter = Vector2(0.4, 0.8)
			d.recoil_recover = 6.5
			d.scope_fov = 22.0
			d.scope_spread = 0.05
			d.kick_z = 0.06
			d.kick_rot = 6.0
			d.cycle = ""
			d.volume = 1.0
			d.noise_radius = 42.0
		"shotgun_auto":
			d.fire_interval = 0.36
			d.damage = 13.0
			d.pellets = 8
			d.mag_size = 6
			d.reserve = 24
			d.reserve_max = 30
			d.shell_time = 0.42
			d.pattern = [Vector2(3.6, 0.0)]
			d.pellet_spread = 4.0
			d.kick_z = 0.06
			d.cycle = ""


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
