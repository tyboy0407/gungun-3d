extends Node
## 戰役系統（autoload：Campaign）。
## 世界觀與各邦國資料、玩家的戰役進度（金幣、飽食度、槍枝、彈藥、升級、已佔領的邦國）、
## 商店邏輯與存檔都在這裡。世界地圖場景與戰鬥場景都只透過這個節點讀寫進度。
##
## 想調整平衡：
##   邦國的敵人數量、獎勵、行軍糧食 → NATIONS
##   各難度的敵人強度                → TIERS
##   槍枝與彈藥價格                  → SHOP
##   升級效果與價格                  → UPGRADES / UPGRADE_COST
##   食物                            → FOODS
##   繃帶、敵人掉落機率              → BANDAGE_* / DROP_*
##   飢餓的懲罰                      → hunger_info()

signal changed

const SAVE_PATH := "user://campaign.cfg"
const MAP_SCENE := "res://scenes/world_map.tscn"
const BATTLE_SCENE := "res://scenes/main.tscn"

const START_GOLD := 60
const START_SATIETY := 70
const KILL_GOLD := 8
const HEADSHOT_GOLD := 6
## 戰場上撿到一份糧食增加的飽食度
const FOOD_PICKUP := 5
## 敵人死亡時掉落彈藥、糧食的機率（其餘什麼都不掉；不會掉治療包）
const DROP_AMMO := 0.35
const DROP_FOOD := 0.3
## 繃帶：開局數量、最多攜帶數量、價格。效果（回復量與包紮時間）在 Player 裡。
const START_BANDAGES := 1
const BANDAGE_MAX := 3
const BANDAGE_PRICE := 45

# ---------------------------------------------------------------- 世界觀

const GAME_TITLE := "餘糧戰記"
const ERA := "凋零紀元 47 年"
const INTRO := [
	"一種吞噬穀物的黑穗病，在三個收成季內席捲了整個世界。糧倉見底，大國在饑荒與內戰中崩解，文明碎裂成數以百計、為了一口糧食互相攻伐的小邦。人們把那之後的日子稱為「凋零紀元」。",
	"灰穗邦是其中最弱小的一個。最後一座糧倉只剩兩成存糧，正規軍在上個冬天潰散，周圍的邦國都在等它斷氣。",
	"議會把僅存的金幣押在你身上——一名收錢辦事的傭兵。合約很簡單：一個接一個攻下周邊的邦國，奪取他們的水井、農田與糧倉。",
	"你活著，灰穗邦就還有明天。你倒下，一切歸零。",
]

const HOME := {
	"id": "home", "name": "灰穗邦", "title": "你的雇主", "pos": Vector2(0.5, 0.86),
	"desc": "瀕臨亡國的小邦。這裡有願意賒帳給你的軍械庫，和一座快要見底的補給站。每一次出征都從這裡出發。",
}

## pos：世界地圖上的位置（0~1）。adj：相鄰的邦國，只能進攻與己方領土相鄰的邦國。
## march：出征消耗的飽食度。loot：攻下後繳獲的糧食（飽食度）。count：守軍人數。
const NATIONS: Array[Dictionary] = [
	{
		"id": "sandwell", "name": "砂井寨", "title": "水井軍閥", "pos": Vector2(0.27, 0.66),
		"adj": ["home", "blackrye", "saltridge"],
		"map": "desert", "sky": "day", "tier": 1, "count": 6, "reward": 150, "march": 20, "loot": 10,
		"desc": "占據沙漠裡唯一一口深水井的軍閥據點。守軍不多，但他們靠賣水養了一批槍手。",
	},
	{
		"id": "rusttown", "name": "鏽鎮", "title": "拾荒幫派", "pos": Vector2(0.73, 0.64),
		"adj": ["home", "blackrye", "ironrail"],
		"map": "town", "sky": "dust", "tier": 1, "count": 7, "reward": 160, "march": 20, "loot": 10,
		"desc": "在舊時代城鎮廢墟裡拾荒維生的幫派。巷弄狹窄，轉角就是槍口。",
	},
	{
		"id": "blackrye", "name": "黑麥莊", "title": "抗病農莊", "pos": Vector2(0.5, 0.47),
		"adj": ["sandwell", "rusttown", "saltridge", "ironrail"],
		"map": "farm", "sky": "day", "tier": 2, "count": 9, "reward": 260, "march": 22, "loot": 30,
		"desc": "少數還種得出抗病黑麥的農莊。攻下它，灰穗邦這個冬天就不會餓死人。",
	},
	{
		"id": "saltridge", "name": "鹽脊堡", "title": "鹽路要塞", "pos": Vector2(0.2, 0.33),
		"adj": ["sandwell", "blackrye", "granary"],
		"map": "desert", "sky": "dusk", "tier": 2, "count": 10, "reward": 280, "march": 24, "loot": 12,
		"desc": "控制鹽礦商路的沙漠要塞。工事與砂井寨相仿，但守軍更多，瞭望塔上還有狙擊手。",
	},
	{
		"id": "ironrail", "name": "鐵軌市", "title": "鐵路城邦", "pos": Vector2(0.8, 0.34),
		"adj": ["rusttown", "blackrye", "granary"],
		"map": "town", "sky": "overcast", "tier": 3, "count": 12, "reward": 380, "march": 26, "loot": 12,
		"desc": "圍繞舊鐵路調車場建起的城邦，擁有這一帶最精良的武裝，屋頂和街口都有人盯著。",
	},
	{
		"id": "granary", "name": "穀倉王都", "title": "穀王的首都", "pos": Vector2(0.5, 0.14),
		"adj": ["saltridge", "ironrail"],
		"map": "farm", "sky": "dusk", "tier": 4, "count": 14, "reward": 600, "march": 28, "loot": 40,
		"desc": "凋零之後唯一仍有滿倉存糧的地方，由自封的「穀王」統治。攻下這裡，戰爭就結束了。",
	},
]

const MAP_NAMES := {"desert": "沙漠據點", "town": "廢墟城鎮", "farm": "農莊糧倉"}
const SKY_NAMES := {"day": "晴朗", "dusk": "黃昏", "dust": "沙塵", "overcast": "陰天"}

## 各難度的敵人強度：hp 血量倍率、dmg 傷害倍率、sigma 瞄準誤差倍率（越小越準）、
## bandage 每個敵人帶著繃帶的機率
const TIERS := {
	1: {"label": "低", "hp": 0.8, "dmg": 0.8, "sigma": 1.25, "bandage": 0.3},
	2: {"label": "中", "hp": 1.0, "dmg": 1.0, "sigma": 1.0, "bandage": 0.4},
	3: {"label": "高", "hp": 1.1, "dmg": 1.12, "sigma": 0.9, "bandage": 0.5},
	4: {"label": "極高", "hp": 1.2, "dmg": 1.25, "sigma": 0.82, "bandage": 0.6},
}

## 槍枝：price 槍價、ammo 買槍附贈的子彈（手槍是開局就有的子彈）、mag_price 補一個彈匣的價格
const SHOP := {
	"pistol": {"price": 0, "ammo": 48, "mag_price": 12},
	"rifle": {"price": 300, "ammo": 90, "mag_price": 28},
	"shotgun": {"price": 220, "ammo": 21, "mag_price": 22},
	"sniper": {"price": 420, "ammo": 15, "mag_price": 30},
}

const UPGRADES: Array[Dictionary] = [
	{"id": "dmg", "name": "火力", "desc": "傷害 +12%"},
	{"id": "ctrl", "name": "穩定", "desc": "後座力 -14%、散佈 -10%"},
	{"id": "mag", "name": "彈匣", "desc": "彈匣容量 +20%、換彈 -8%"},
]
const UPGRADE_MAX := 3
const UPGRADE_COST := [150, 260, 400]

const FOODS: Array[Dictionary] = [
	{"id": "ration", "name": "乾糧", "sat": 20, "price": 40},
	{"id": "can", "name": "肉罐頭", "sat": 45, "price": 80},
]

# ---------------------------------------------------------------- 進度

## 是否有進行中的戰役
var active := false
## 是否已經統一所有邦國（戰役勝利）
var won := false
var gold := 0
var satiety := 0
var conquered: Array[String] = []
var owned: Dictionary = {}
var ammo: Dictionary = {}
var upgrades: Dictionary = {}
var bandages := 0
var food_bought := 0
var kills_total := 0
## 跨戰役保留的紀錄
var deaths := 0
var best_conquered := 0

## 目前這場戰鬥的設定；不在戰鬥中時是空的
var battle: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_save()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--campaign-test="):
			var t := CampaignTest.new()
			t.name = "CampaignTest"
			t.out_dir = a.substr(16)
			add_child(t)


# ---------------------------------------------------------------- 查詢

func nation(id: String) -> Dictionary:
	if id == "home":
		return HOME
	for n in NATIONS:
		if n["id"] == id:
			return n
	return {}


func is_conquered(id: String) -> bool:
	return id == "home" or conquered.has(id)


## 只能進攻與己方領土（本國或已佔領的邦國）相鄰的邦國
func can_attack(id: String) -> bool:
	if id == "home" or conquered.has(id):
		return false
	var adj: Array = nation(id).get("adj", [])
	for other in adj:
		if is_conquered(other):
			return true
	return false


## 飽食度對戰鬥的影響。回傳 label 狀態名稱、hp 生命上限、speed 移動速度倍率、color 顯示顏色。
static func hunger_info(sat: int) -> Dictionary:
	if sat >= 50:
		return {"label": "溫飽", "hp": 100, "speed": 1.0, "color": Color(0.55, 0.8, 0.45)}
	if sat >= 25:
		return {"label": "飢餓", "hp": 85, "speed": 0.92, "color": Color(1.0, 0.72, 0.2)}
	if sat >= 1:
		return {"label": "極度飢餓", "hp": 65, "speed": 0.82, "color": Color(1.0, 0.45, 0.2)}
	return {"label": "瀕臨餓死", "hp": 45, "speed": 0.72, "color": Color(1.0, 0.25, 0.2)}


static func hunger_text(info: Dictionary) -> String:
	var hp: int = info["hp"]
	var speed: float = info["speed"]
	if hp >= 100:
		return "%s：狀態正常" % info["label"]
	return "%s：生命上限 %d、移動速度 -%d%%" % [info["label"], hp, int(round((1.0 - speed) * 100.0))]


func upgrade_level(weapon_id: String, track: String) -> int:
	var u: Dictionary = upgrades.get(weapon_id, {})
	return int(u.get(track, 0))


func upgrade_price(weapon_id: String, track: String) -> int:
	var lv := upgrade_level(weapon_id, track)
	if lv >= UPGRADE_MAX:
		return -1
	var p: int = UPGRADE_COST[lv]
	# 手槍比較便宜
	return int(p * 0.6) if weapon_id == "pistol" else p


func food_price(index: int) -> int:
	var base: int = FOODS[index]["price"]
	# 糧食越買越貴：每買一次漲 8%
	return int(round(base * (1.0 + 0.08 * food_bought)))


## 把升級套用到一把槍的數值上
func apply_upgrades(d: WeaponData) -> void:
	var dl := upgrade_level(d.id, "dmg")
	var cl := upgrade_level(d.id, "ctrl")
	var ml := upgrade_level(d.id, "mag")
	d.damage *= 1.0 + 0.12 * dl
	var k := 1.0 - 0.14 * cl
	for i in d.pattern.size():
		d.pattern[i] = d.pattern[i] * k
	d.recoil_jitter *= k
	var s := 1.0 - 0.1 * cl
	d.spread_base *= s
	d.spread_shot *= s
	d.spread_move *= s
	d.pellet_spread *= 1.0 - 0.06 * cl
	d.mag_size = int(round(d.mag_size * (1.0 + 0.2 * ml)))
	d.reload_time *= 1.0 - 0.08 * ml
	d.shell_time *= 1.0 - 0.08 * ml


## 套用升級後的武器（順序固定：手槍、步槍、狙擊槍、散彈槍、小刀）
func weapon_list(with_upgrades := true) -> Array[WeaponData]:
	var list := WeaponData.all()
	if active and with_upgrades:
		for d in list:
			apply_upgrades(d)
	return list


func ammo_cap(d: WeaponData) -> int:
	return d.mag_size + d.reserve_max


func owns(weapon_id: String) -> bool:
	return bool(owned.get(weapon_id, false))


## 戰鬥中能不能用這把槍（測試用的靶場關卡全部都能用）
func battle_owns(weapon_id: String) -> bool:
	return owns(weapon_id) if in_battle() else true


## 進入戰鬥時每把槍帶的子彈總數；-1 代表不用子彈（小刀）
func ammo_for(d: WeaponData) -> int:
	if d.reserve < 0:
		return -1
	if not in_battle():
		return d.mag_size + d.reserve
	return int(ammo.get(d.id, 0))


# ---------------------------------------------------------------- 戰役流程

func new_run() -> void:
	active = true
	won = false
	gold = START_GOLD
	satiety = START_SATIETY
	conquered = []
	owned = {"pistol": true}
	# 手槍開局 12 發上膛 + 36 發備彈，打完要花金幣補
	ammo = {"pistol": int(SHOP["pistol"]["ammo"])}
	upgrades = {}
	bandages = START_BANDAGES
	food_bought = 0
	kills_total = 0
	battle = {}
	save()
	changed.emit()


## 出征：扣除行軍糧食並建立這場戰鬥的設定。回傳 false 代表不能進攻。
func begin_battle(id: String) -> bool:
	if not active or not can_attack(id):
		return false
	var n := nation(id)
	satiety = maxi(satiety - int(n["march"]), 0)
	var tier: Dictionary = TIERS[int(n["tier"])]
	var hunger := hunger_info(satiety)
	battle = {
		"debug": false, "nation": id, "name": n["name"], "title": n["title"], "desc": n["desc"],
		"map": n["map"], "sky": n["sky"], "count": n["count"],
		"hp_mult": tier["hp"], "dmg_mult": tier["dmg"], "sigma_mult": tier["sigma"],
		"bandage_chance": tier["bandage"], "bandages": bandages,
		"max_hp": hunger["hp"], "speed": hunger["speed"], "hunger": hunger_text(hunger),
	}
	save()
	changed.emit()
	return true


## 戰鬥場景用的設定。沒有經過世界地圖直接執行戰鬥場景時（測試用），回傳全武裝的沙漠關卡。
func battle_config() -> Dictionary:
	if not battle.is_empty():
		return battle
	return {
		"debug": true, "nation": "", "name": "靶場測試", "title": "", "desc": "殲滅據點內的所有敵人",
		"map": "desert", "sky": "day", "count": 10,
		"hp_mult": 1.0, "dmg_mult": 1.0, "sigma_mult": 1.0,
		"bandage_chance": 0.4, "bandages": 2,
		"max_hp": 100, "speed": 1.0, "hunger": "",
	}


func in_battle() -> bool:
	return active and not battle.is_empty()


## 把戰鬥結束時剩下的子彈與繃帶存回戰役
func store_ammo(ws: WeaponSystem) -> void:
	if not in_battle():
		return
	bandages = clampi(ws.player.bandages, 0, BANDAGE_MAX)
	for i in ws.data.size():
		var d := ws.data[i]
		if d.reserve < 0 or not ws.owned[i]:
			continue
		ammo[d.id] = ws.mags[i] + maxi(ws.reserves[i], 0)


func add_food(amount: int) -> void:
	if in_battle():
		satiety = mini(satiety + amount, 100)


## 戰鬥勝利：結算獎勵並佔領該邦國。回傳結算明細。
func win_battle(kills: int, headshots: int, ws: WeaponSystem) -> Dictionary:
	if not in_battle():
		return {}
	var n := nation(battle["nation"])
	store_ammo(ws)
	var base: int = n["reward"]
	var kill_bonus := kills * KILL_GOLD
	var head_bonus := headshots * HEADSHOT_GOLD
	var total := base + kill_bonus + head_bonus
	var loot: int = n["loot"]
	gold += total
	satiety = mini(satiety + loot, 100)
	kills_total += kills
	if not conquered.has(n["id"]):
		conquered.append(n["id"])
	best_conquered = maxi(best_conquered, conquered.size())
	won = conquered.size() >= NATIONS.size()
	battle = {}
	save()
	changed.emit()
	return {
		"name": n["name"], "base": base, "kill_bonus": kill_bonus, "head_bonus": head_bonus,
		"total": total, "loot": loot, "gold": gold, "satiety": satiety, "victory": won,
		"conquered": conquered.size(),
	}


## 撤退：沒有獎勵，已消耗的糧食與子彈不會退還
func retreat(ws: WeaponSystem) -> void:
	if not in_battle():
		return
	store_ammo(ws)
	battle = {}
	save()
	changed.emit()


## 戰死：整個戰役歸零，只留下跨戰役的紀錄。回傳這次戰役的總結。
func die() -> Dictionary:
	var summary := {
		"name": battle.get("name", ""), "conquered": conquered.size(), "kills": kills_total,
	}
	if not active:
		return summary
	deaths += 1
	best_conquered = maxi(best_conquered, conquered.size())
	active = false
	won = false
	battle = {}
	conquered = []
	owned = {}
	ammo = {}
	upgrades = {}
	bandages = 0
	gold = 0
	satiety = 0
	save()
	changed.emit()
	return summary


# ---------------------------------------------------------------- 商店

func buy_weapon(weapon_id: String) -> bool:
	if not SHOP.has(weapon_id) or owns(weapon_id):
		return false
	var item: Dictionary = SHOP[weapon_id]
	var price: int = item["price"]
	if gold < price:
		return false
	gold -= price
	owned[weapon_id] = true
	ammo[weapon_id] = int(item["ammo"])
	_after_purchase()
	return true


## 補一個彈匣的子彈
func buy_ammo(weapon_id: String) -> bool:
	if not SHOP.has(weapon_id) or not owns(weapon_id):
		return false
	var d := _weapon(weapon_id)
	var cap := ammo_cap(d)
	var have := int(ammo.get(weapon_id, 0))
	var price: int = SHOP[weapon_id]["mag_price"]
	if have >= cap or gold < price:
		return false
	gold -= price
	ammo[weapon_id] = mini(have + d.mag_size, cap)
	_after_purchase()
	return true


func buy_upgrade(weapon_id: String, track: String) -> bool:
	if not owns(weapon_id):
		return false
	var price := upgrade_price(weapon_id, track)
	if price < 0 or gold < price:
		return false
	gold -= price
	var u: Dictionary = upgrades.get(weapon_id, {})
	u[track] = int(u.get(track, 0)) + 1
	upgrades[weapon_id] = u
	_after_purchase()
	return true


func buy_food(index: int) -> bool:
	if index < 0 or index >= FOODS.size() or satiety >= 100:
		return false
	var price := food_price(index)
	if gold < price:
		return false
	gold -= price
	satiety = mini(satiety + int(FOODS[index]["sat"]), 100)
	food_bought += 1
	_after_purchase()
	return true


func buy_bandage() -> bool:
	if bandages >= BANDAGE_MAX or gold < BANDAGE_PRICE:
		return false
	gold -= BANDAGE_PRICE
	bandages += 1
	_after_purchase()
	return true


func _weapon(weapon_id: String) -> WeaponData:
	for d in weapon_list():
		if d.id == weapon_id:
			return d
	return null


func _after_purchase() -> void:
	Sfx.play("pickup", -6.0)
	save()
	changed.emit()


# ---------------------------------------------------------------- 存檔

func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "deaths", deaths)
	cfg.set_value("meta", "best_conquered", best_conquered)
	cfg.set_value("run", "active", active)
	cfg.set_value("run", "won", won)
	cfg.set_value("run", "gold", gold)
	cfg.set_value("run", "satiety", satiety)
	cfg.set_value("run", "conquered", conquered)
	cfg.set_value("run", "owned", owned)
	cfg.set_value("run", "ammo", ammo)
	cfg.set_value("run", "upgrades", upgrades)
	cfg.set_value("run", "bandages", bandages)
	cfg.set_value("run", "food_bought", food_bought)
	cfg.set_value("run", "kills_total", kills_total)
	cfg.save(SAVE_PATH)


func load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	deaths = int(cfg.get_value("meta", "deaths", 0))
	best_conquered = int(cfg.get_value("meta", "best_conquered", 0))
	active = bool(cfg.get_value("run", "active", false))
	won = bool(cfg.get_value("run", "won", false))
	gold = int(cfg.get_value("run", "gold", 0))
	satiety = int(cfg.get_value("run", "satiety", 0))
	conquered = []
	var list: Array = cfg.get_value("run", "conquered", [])
	for id in list:
		if not nation(str(id)).is_empty():
			conquered.append(str(id))
	var o: Variant = cfg.get_value("run", "owned", {})
	owned = o if o is Dictionary else {}
	var a: Variant = cfg.get_value("run", "ammo", {})
	ammo = a if a is Dictionary else {}
	var u: Variant = cfg.get_value("run", "upgrades", {})
	upgrades = u if u is Dictionary else {}
	bandages = clampi(int(cfg.get_value("run", "bandages", START_BANDAGES)), 0, BANDAGE_MAX)
	# 舊存檔的手槍是無限子彈，沒有記錄數量：補上開局的份量
	if active and not ammo.has("pistol"):
		ammo["pistol"] = int(SHOP["pistol"]["ammo"])
	food_bought = int(cfg.get_value("run", "food_bought", 0))
	kills_total = int(cfg.get_value("run", "kills_total", 0))
