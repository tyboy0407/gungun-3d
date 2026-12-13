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
##   治療、手電筒、消音管的價格      → HEAL_PRICE / LIGHT_PRICE / SILENCER_PRICE
##   投擲物的價格與攜帶上限          → GRENADE_PRICES / GRENADE_MAX（威力在 grenade.gd 的 KINDS）
##   直升機突襲的機率與人數          → RAID_CHANCE / RAID_MIN / RAID_MAX
##   荒野軍團的巢穴、仇恨值與突襲    → LAIRS / HATRED_* / LEGION_*（裝甲車本身在 armored_car.gd）
##   槍枝型號的價格與數值            → WeaponData.MODELS / WeaponData.apply_model()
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
## 生命值會帶到下一場戰鬥，不會自動回滿。補給站治療每回復 1 點生命的價格（金幣）。
const MAX_HP := 100
const HEAL_PRICE := 1.2
## 手電筒：每把槍各買一個，裝上後在戰場按 F 開關
const LIGHT_PRICE := 80
## 消音管：只有 SILENCER_GUNS 裡的槍能裝，每把各買一支，戰場上按 X 裝卸。
## 裝上後槍聲傳不遠（倍率在 WeaponSystem.SILENCED_NOISE），傷害不變。
const SILENCER_PRICE := 140
const SILENCER_GUNS: Array[String] = ["pistol", "rifle"]
## 投擲物：三種加起來最多帶 GRENADE_MAX 個，在補給站補充。退回可以拿回一半的錢。
const GRENADE_MAX := 3
const GRENADE_PRICES := {"frag": 35, "flash": 25, "smoke": 20}
## 突襲事件：每場戰鬥有這個機率，打到一半會有直升機垂降 RAID_MIN ~ RAID_MAX 名敵人
const RAID_CHANCE := 0.1
const RAID_MIN := 5
const RAID_MAX := 10
## ---- 荒野軍團：不是邦國的武裝集團，占著荒郊野外的廢棄大廈當巢穴，開著裝甲車到處跑 ----
## 討伐巢穴一次（不論輸贏）增加的仇恨值、攻下巢穴再增加的仇恨值、仇恨值上限
const HATRED_ATTACK := 2
const HATRED_WIN := 1
const HATRED_MAX := 9
## 攻打其他邦國時被裝甲車突襲的機率：每 1 點仇恨值加這麼多，最高到 LEGION_RAID_MAX。
## 仇恨值是 0（從沒惹過他們）就不會來；三個巢穴全部摧毀後軍團瓦解，也不會再來。
const LEGION_RAID_PER_HATRED := 0.1
const LEGION_RAID_MAX := 0.8
## 仇恨值到這個數字，突襲會一次來兩輛裝甲車
const LEGION_TWO_CARS := 6
## 攻下巢穴時，有這個機率找到一把還沒有的新型號槍枝；全部型號都有了就改拿這麼多金幣
const LAIR_GUN_CHANCE := 0.6
const LAIR_GUN_GOLD := 200
## 夜晚時，各種白天天候對應的夜間天候
const NIGHT_SKY := {"day": "night", "dusk": "night", "dust": "night_fog", "overcast": "night_fog"}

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
	"id": "home", "name": "灰穗邦", "title": "你的雇主", "pos": Vector2(0.5, 0.94),
	"desc": "瀕臨亡國的小邦。這裡有願意賒帳給你的軍械庫，和一座快要見底的補給站。每一次出征都從這裡出發。",
}

## pos：世界地圖上的位置（0~1）。adj：相鄰的邦國，只能進攻與己方領土相鄰的邦國。
## march：出征消耗的飽食度。loot：攻下後繳獲的糧食（飽食度）。count：守軍人數。
const NATIONS: Array[Dictionary] = [
	{
		"id": "sandwell", "name": "砂井寨", "title": "水井軍閥", "pos": Vector2(0.27, 0.81),
		"adj": ["home", "blackrye", "saltridge", "mistport"],
		"map": "desert", "sky": "day", "tier": 1, "count": 6, "reward": 150, "march": 20, "loot": 10,
		"desc": "占據沙漠裡唯一一口深水井的軍閥據點。守軍不多，但他們靠賣水養了一批槍手。",
	},
	{
		"id": "rusttown", "name": "鏽鎮", "title": "拾荒幫派", "pos": Vector2(0.73, 0.81),
		"adj": ["home", "blackrye", "ironrail", "deadwood"],
		"map": "town", "sky": "dust", "tier": 1, "count": 7, "reward": 160, "march": 20, "loot": 10,
		"desc": "在舊時代城鎮廢墟裡拾荒維生的幫派。巷弄狹窄，轉角就是槍口。",
	},
	{
		"id": "blackrye", "name": "黑麥莊", "title": "抗病農莊", "pos": Vector2(0.5, 0.68),
		"adj": ["sandwell", "rusttown", "saltridge", "ironrail", "stackcity"],
		"map": "farm", "sky": "day", "tier": 2, "count": 9, "reward": 260, "march": 22, "loot": 30,
		"desc": "少數還種得出抗病黑麥的農莊。攻下它，灰穗邦這個冬天就不會餓死人。",
	},
	{
		"id": "saltridge", "name": "鹽脊堡", "title": "鹽路要塞", "pos": Vector2(0.28, 0.52),
		"adj": ["sandwell", "blackrye", "mistport", "stonegorge", "stackcity"],
		"map": "desert", "sky": "dusk", "tier": 2, "count": 10, "reward": 280, "march": 24, "loot": 12,
		"desc": "控制鹽礦商路的沙漠要塞。工事與砂井寨相仿，但守軍更多，瞭望塔上還有狙擊手。",
	},
	{
		"id": "ironrail", "name": "鐵軌市", "title": "鐵路城邦", "pos": Vector2(0.72, 0.52),
		"adj": ["rusttown", "blackrye", "deadwood", "ironveil", "stackcity"],
		"map": "town", "sky": "overcast", "tier": 3, "count": 12, "reward": 380, "march": 26, "loot": 12,
		"desc": "圍繞舊鐵路調車場建起的城邦，擁有這一帶最精良的武裝，屋頂和街口都有人盯著。",
	},
	{
		"id": "granary", "name": "穀倉王都", "title": "穀王的首都", "pos": Vector2(0.5, 0.05),
		"adj": ["ashfall", "eyrie"],
		"map": "farm", "sky": "dusk", "tier": 4, "count": 14, "reward": 600, "march": 28, "loot": 40,
		"desc": "凋零之後唯一仍有滿倉存糧的地方，由自封的「穀王」統治。通往王都的路只有兩條，各由一個大國把守，得先打穿其中一個。",
	},
	{
		"id": "mistport", "name": "霧港", "title": "走私港口", "pos": Vector2(0.07, 0.64),
		"adj": ["sandwell", "saltridge", "stonegorge"],
		"map": "port", "sky": "overcast", "tier": 2, "count": 9, "reward": 270, "march": 22, "loot": 14,
		"desc": "停著一艘再也開不走的貨輪的舊碼頭。走私客把貨櫃疊成迷宮，轉個彎就看不到天。",
	},
	{
		"id": "deadwood", "name": "枯木營", "title": "伐木匪幫", "pos": Vector2(0.93, 0.64),
		"adj": ["rusttown", "ironrail", "ironveil"],
		"map": "forest", "sky": "dusk", "tier": 2, "count": 10, "reward": 290, "march": 24, "loot": 16,
		"desc": "黑穗病連樹林都沒放過。匪幫在枯死的林子裡紮營，靠賣柴火和打劫過路的人過活。",
	},
	{
		"id": "stonegorge", "name": "石喉礦場", "title": "礦工公社", "pos": Vector2(0.08, 0.37),
		"adj": ["mistport", "saltridge", "ashfall"],
		"map": "quarry", "sky": "dust", "tier": 3, "count": 12, "reward": 400, "march": 26, "loot": 12,
		"desc": "替穀王開採石料的露天礦場。礦工們占著高處的岩台，底下的人一抬頭就是槍口。",
	},
	{
		"id": "stackcity", "name": "煙囪城", "title": "工廠城邦", "pos": Vector2(0.5, 0.39),
		"adj": ["blackrye", "saltridge", "ironrail", "ashfall", "eyrie"],
		"map": "factory", "sky": "overcast", "tier": 3, "count": 13, "reward": 430, "march": 26, "loot": 14,
		"desc": "還在冒煙的最後一座工廠，替穀王造槍造彈。廠房裡到處是機器和死角，適合打近戰。",
	},
	{
		"id": "ironveil", "name": "鐵幕營", "title": "舊軍殘部", "pos": Vector2(0.92, 0.37),
		"adj": ["deadwood", "ironrail", "eyrie"],
		"map": "base", "sky": "day", "tier": 4, "count": 14, "reward": 520, "march": 28, "loot": 18,
		"desc": "舊時代正規軍的殘部，守著一座還算完整的軍事基地：機堡、碉堡、哨塔一應俱全。",
	},
	# ---- 兩個大國：地圖比其他邦國大得多，守軍 25~40 人，擋在穀倉王都前面 ----
	{
		"id": "ashfall", "name": "灰燼都", "title": "焦土大國", "pos": Vector2(0.3, 0.2), "big": true,
		"adj": ["stonegorge", "stackcity", "eyrie", "granary"],
		"map": "city", "sky": "overcast", "tier": 3, "count": 30, "reward": 900, "march": 30, "loot": 24,
		"desc": "舊時代的大都會，被戰火燒成一片廢墟。穀王的主力軍團駐紮在這裡：大街、廣場、每一棟殘樓的窗口和屋頂都有人。地圖很大，帶足子彈和投擲物再來。",
	},
	{
		"id": "eyrie", "name": "鷹巢堡", "title": "山城大國", "pos": Vector2(0.7, 0.2), "big": true,
		"adj": ["stackcity", "ironveil", "ashfall", "granary"],
		"map": "fortress", "sky": "day", "tier": 3, "count": 36, "reward": 1050, "march": 30, "loot": 26,
		"desc": "依山而建的層層要塞，是整片荒原上最難攻下的地方。城牆一層比一層高，守軍居高臨下；只能沿著坡道一層一層打上去，直到最頂端的主堡。",
	},
]

## 荒野軍團的巢穴：不算在統一全境的條件裡，也不受「只能打相鄰邦國」的限制，隨時可以討伐。
## cars：在巢穴裡巡邏的裝甲車數量（每輛車有駕駛、機槍手與車內的乘員，不算在 count 裡）。
const LEGION_NAME := "荒野軍團"
const LAIRS: Array[Dictionary] = [
	{
		"id": "lair_rust", "name": "鏽塔", "title": "荒野軍團的巢穴", "pos": Vector2(0.1, 0.9), "lair": true,
		"map": "lair", "sky": "dust", "tier": 2, "count": 8, "cars": 1, "reward": 520, "march": 22, "loot": 8,
		"desc": "蓋到一半就被遺棄的大廈。軍團的一支分隊占著它，一輛裝甲車繞著大樓巡邏。",
	},
	{
		"id": "lair_bone", "name": "骸骨大廈", "title": "荒野軍團的巢穴", "pos": Vector2(0.9, 0.9), "lair": true,
		"map": "lair", "sky": "overcast", "tier": 3, "count": 11, "cars": 2, "reward": 780, "march": 24, "loot": 10,
		"desc": "只剩鋼筋骨架的舊辦公大樓，軍團拿它當軍械庫。兩輛裝甲車輪流繞行。",
	},
	{
		"id": "lair_crown", "name": "斷冠塔", "title": "荒野軍團的本營", "pos": Vector2(0.91, 0.07), "lair": true,
		"map": "lair", "sky": "dusk", "tier": 4, "count": 14, "cars": 2, "reward": 1150, "march": 26, "loot": 12,
		"desc": "軍團頭目的本營：頂樓被炸斷的高塔。守軍是軍團裡最老練的一批人。",
	},
]

const MAP_NAMES := {
	"desert": "沙漠據點", "town": "廢墟城鎮", "farm": "農莊糧倉", "port": "貨櫃港口",
	"forest": "枯林營地", "quarry": "採石礦場", "factory": "廢棄工廠", "base": "軍事基地",
	"city": "廢墟都市（大型）", "fortress": "山城要塞（大型）", "lair": "荒野廢棄大廈",
}
const SKY_NAMES := {
	"day": "晴朗", "dusk": "黃昏", "dust": "沙塵", "overcast": "陰天", "night": "夜晚", "night_fog": "霧夜",
}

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
## 目前的生命值：會帶進下一場戰鬥，要靠繃帶或補給站治療才會回復
var hp := MAX_HP
## 已經出征的次數。每出征一次時間就往前走：偶數是白天，奇數是夜晚。
var clock := 0
## 裝了手電筒的槍：{槍的 id: true}
var lights: Dictionary = {}
## 裝了消音管的槍：{槍的 id: true}
var silencers: Dictionary = {}
## 身上的投擲物 {"frag": 數量, "flash": 數量, "smoke": 數量}，加起來最多 GRENADE_MAX
var grenades: Dictionary = {}
## 各槍種目前裝備的型號 {槍種: 型號 id}（沒有就是基本款）、已經擁有的型號 {型號 id: true}
var models: Dictionary = {}
var models_owned: Dictionary = {}
## 已經摧毀的荒野軍團巢穴、軍團對玩家的仇恨值（只升不降）
var lairs_cleared: Array[String] = []
var hatred := 0
var food_bought := 0
var kills_total := 0
## 跨戰役保留的紀錄
var deaths := 0
var best_conquered := 0

## 目前這場戰鬥的設定；不在戰鬥中時是空的
var battle: Dictionary = {}
## 直接執行戰鬥場景（靶場測試）時用的地圖與天候，可用 -- --map=port --sky=night 指定
var debug_map := "desert"
var debug_sky := "day"
## 測試用：強制每場戰鬥都發生（true）或都不發生（false）突襲；null 代表照機率。-- --raid / --no-raid
var force_raid: Variant = null
## 測試用：靶場關卡的守軍人數。-- --count=30
var debug_count := 10
## 測試用：強制每場戰鬥都發生（true）或都不發生（false）裝甲車突襲。-- --legion / --no-legion
var force_legion: Variant = null
## 測試用：靶場關卡裡巡邏的裝甲車數量（-1 = 巢穴地圖 1 輛、其他地圖 0 輛）。-- --cars=2
var debug_cars := -1
## 測試用：靶場關卡用的槍枝型號 {槍種: 型號 id}。-- --models=rifle_battle,pistol_heavy
var debug_models: Dictionary = {}
## 測試用：攻下巢穴一定（true）或一定不會（false）找到新槍；null 代表照機率
var force_lair_gun: Variant = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_save()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			debug_map = a.substr(6)
		elif a.begins_with("--sky="):
			debug_sky = a.substr(6)
		elif a.begins_with("--count="):
			debug_count = maxi(int(a.substr(8)), 1)
		elif a == "--raid":
			force_raid = true
		elif a == "--no-raid":
			force_raid = false
		elif a == "--legion":
			force_legion = true
		elif a == "--no-legion":
			force_legion = false
		elif a.begins_with("--cars="):
			debug_cars = maxi(int(a.substr(7)), 0)
		elif a.begins_with("--models="):
			for m in a.substr(9).split(",", false):
				if WeaponData.MODELS.has(m):
					debug_models[str(WeaponData.MODELS[m]["cat"])] = m
		if a.begins_with("--campaign-test="):
			var t: CampaignTest = LegionTest.new() if _legion_test() else CampaignTest.new()
			t.name = "CampaignTest"
			t.out_dir = a.substr(16)
			add_child(t)


## 命令列有沒有指定「掛梯／槍枝型號／荒野軍團」這一組測試（見 legion_test.gd）
func _legion_test() -> bool:
	for a in OS.get_cmdline_user_args():
		if a in ["--ctest-ladder", "--ctest-models", "--ctest-car", "--ctest-gunner", "--ctest-lair", "--ctest-lairmap", "--ctest-mapshot", "--ctest-legion"]:
			return true
	return false


# ---------------------------------------------------------------- 查詢

## 邦國或巢穴的資料
func nation(id: String) -> Dictionary:
	if id == "home":
		return HOME
	for n in NATIONS:
		if n["id"] == id:
			return n
	for l in LAIRS:
		if l["id"] == id:
			return l
	return {}


func is_lair(id: String) -> bool:
	return bool(nation(id).get("lair", false))


## 已佔領的邦國，或已摧毀的巢穴
func is_conquered(id: String) -> bool:
	return id == "home" or conquered.has(id) or lairs_cleared.has(id)


## 荒野軍團還在不在（三個巢穴還沒全部摧毀）
func legion_alive() -> bool:
	return lairs_cleared.size() < LAIRS.size()


## 攻打一般邦國時被裝甲車突襲的機率（0~1）
func legion_raid_chance() -> float:
	if hatred <= 0 or not legion_alive():
		return 0.0
	return minf(hatred * LEGION_RAID_PER_HATRED, LEGION_RAID_MAX)


## 仇恨值的說法（世界地圖顯示用）
func hatred_label() -> String:
	if not legion_alive():
		return "已瓦解"
	if hatred <= 0:
		return "互不侵犯"
	if hatred < 4:
		return "記仇"
	if hatred < LEGION_TWO_CARS:
		return "敵視"
	return "不共戴天"


## 這一場會不會被荒野軍團突襲，來幾輛裝甲車（0 = 不會）
func _roll_legion() -> int:
	var hit := randf() < legion_raid_chance()
	if force_legion != null:
		hit = bool(force_legion) and legion_alive()
	if not hit:
		return 0
	return 2 if hatred >= LEGION_TWO_CARS else 1


## 只能進攻與己方領土（本國或已佔領的邦國）相鄰的邦國；巢穴不受這個限制
func can_attack(id: String) -> bool:
	if id == "home" or is_conquered(id):
		return false
	if is_lair(id):
		return true
	var adj: Array = nation(id).get("adj", [])
	for other in adj:
		if is_conquered(other):
			return true
	return false


## 現在是不是夜晚（下一次出征會是夜戰）
func is_night() -> bool:
	return clock % 2 == 1


func time_name() -> String:
	return "夜晚" if is_night() else "白天"


## 現在出征這個邦國會遇到的天候：白天用邦國本身的天候，夜晚換成對應的夜間天候
func battle_sky(id: String) -> String:
	var sky: String = nation(id).get("sky", "day")
	return str(NIGHT_SKY.get(sky, "night")) if is_night() else sky


## 這把槍有沒有裝手電筒（測試用的靶場關卡全部都有）
func has_light(weapon_id: String) -> bool:
	if not in_battle():
		return true
	return bool(lights.get(weapon_id, false))


## 這把槍能不能裝消音管
func can_silence(weapon_id: String) -> bool:
	return SILENCER_GUNS.has(weapon_id)


## 這把槍有沒有消音管（測試用的靶場關卡，能裝的槍都有）
func has_silencer(weapon_id: String) -> bool:
	if not can_silence(weapon_id):
		return false
	if not in_battle():
		return true
	return bool(silencers.get(weapon_id, false))


func grenade_count(kind: String) -> int:
	return int(grenades.get(kind, 0))


func grenade_total() -> int:
	var total := 0
	for k in Grenade.ORDER:
		total += grenade_count(k)
	return total


## 退回一個投擲物能拿回的金幣（半價）
func grenade_refund(kind: String) -> int:
	return int(GRENADE_PRICES.get(kind, 0)) / 2


## 這一場會不會發生突襲，以及垂降的人數（0 = 不會）
func _roll_raid() -> int:
	var hit := randf() < RAID_CHANCE
	if force_raid != null:
		hit = bool(force_raid)
	return randi_range(RAID_MIN, RAID_MAX) if hit else 0


## 補給站治療：金幣不夠補滿時，能補多少算多少。回傳 {"hp": 回復量, "cost": 花費}
func heal_offer() -> Dictionary:
	var missing := MAX_HP - hp
	var amount := mini(missing, int(floor(gold / HEAL_PRICE)))
	return {"hp": amount, "cost": mini(gold, int(ceil(amount * HEAL_PRICE - 0.001)))}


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


## 這個槍種目前用的型號（"" = 基本款）。靶場測試用 --models 指定的。
func model_of(cat: String) -> String:
	if not active:
		return str(debug_models.get(cat, ""))
	var m := str(models.get(cat, ""))
	return m if owns_model(m) else ""


func owns_model(model_id: String) -> bool:
	return model_id != "" and bool(models_owned.get(model_id, false))


## 還沒有的型號
func models_missing() -> Array[String]:
	var list: Array[String] = []
	for m in WeaponData.MODELS:
		if not owns_model(str(m)):
			list.append(str(m))
	return list


## 補一個彈匣的價格（型號不同，價格也不同）
func mag_price(weapon_id: String) -> int:
	var m := model_of(weapon_id)
	if m != "":
		return int(WeaponData.MODELS[m]["mag_price"])
	return int(SHOP[weapon_id]["mag_price"])


## 套用型號與升級後的武器（順序固定：手槍、步槍、狙擊槍、散彈槍、小刀）
func weapon_list(with_upgrades := true) -> Array[WeaponData]:
	var list := WeaponData.all()
	for d in list:
		var m := model_of(d.id)
		if m != "":
			WeaponData.apply_model(d, m)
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
	hp = MAX_HP
	clock = 0
	lights = {}
	silencers = {}
	grenades = {}
	models = {}
	models_owned = {}
	lairs_cleared = []
	hatred = 0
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
	var night := is_night()
	var lair := is_lair(id)
	# 討伐巢穴：不管打不打得下來，軍團都會記仇
	if lair:
		hatred = mini(hatred + HATRED_ATTACK, HATRED_MAX)
	# 一場戰鬥最多一種突襲：軍團的裝甲車來了，直升機就不會來
	var legion := 0 if lair else _roll_legion()
	battle = {
		"debug": false, "nation": id, "name": n["name"], "title": n["title"], "desc": n["desc"],
		"map": n["map"], "sky": battle_sky(id), "night": night, "count": n["count"],
		"hp_mult": tier["hp"], "dmg_mult": tier["dmg"], "sigma_mult": tier["sigma"],
		"bandage_chance": tier["bandage"], "bandages": bandages,
		"grenades": grenades.duplicate(), "raid": 0 if (lair or legion > 0) else _roll_raid(),
		"big": bool(n.get("big", false)),
		"lair": lair, "cars": int(n.get("cars", 0)), "legion": legion,
		# 生命值從上一場帶過來，不會回滿；飢餓時還會被生命上限壓低
		"max_hp": hunger["hp"], "hp": clampi(hp, 1, int(hunger["hp"])),
		"speed": hunger["speed"], "hunger": hunger_text(hunger),
	}
	# 每出征一次，時間往前走：白天與夜晚輪流
	clock += 1
	save()
	changed.emit()
	return true


## 戰鬥場景用的設定。沒有經過世界地圖直接執行戰鬥場景時（測試用），回傳全武裝的沙漠關卡。
func battle_config() -> Dictionary:
	if not battle.is_empty():
		return battle
	return {
		"debug": true, "nation": "", "name": "靶場測試", "title": "", "desc": "殲滅據點內的所有敵人",
		"map": debug_map, "sky": debug_sky, "night": debug_sky.begins_with("night"), "count": debug_count,
		"hp_mult": 1.0, "dmg_mult": 1.0, "sigma_mult": 1.0,
		"bandage_chance": 0.4, "bandages": 2,
		"grenades": {"frag": 1, "flash": 1, "smoke": 1}, "raid": _debug_raid(),
		"big": debug_map == "city" or debug_map == "fortress",
		"lair": debug_map == "lair",
		"cars": debug_cars if debug_cars >= 0 else (1 if debug_map == "lair" else 0),
		"legion": 1 if force_legion != null and bool(force_legion) else 0,
		"max_hp": 100, "hp": 100, "speed": 1.0, "hunger": "",
	}


## 靶場測試：只有加了 --raid 才會有突襲（人數固定，方便測試）
func _debug_raid() -> int:
	return 6 if force_raid != null and bool(force_raid) else 0


func in_battle() -> bool:
	return active and not battle.is_empty()


## 把戰鬥結束時剩下的子彈、繃帶與生命存回戰役
func store_ammo(ws: WeaponSystem) -> void:
	if not in_battle():
		return
	bandages = clampi(ws.player.bandages, 0, BANDAGE_MAX)
	grenades = {}
	for k in Grenade.ORDER:
		grenades[k] = maxi(ws.player.grenade_count(k), 0)
	# 生命：這一場受的傷（或包紮補回來的）會帶回去。飢餓造成的生命上限只是暫時的，不會永久扣血。
	hp = clampi(hp + ws.player.hp - int(battle.get("hp", ws.player.hp)), 1, MAX_HP)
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
	var lair := is_lair(n["id"])
	var gun := ""
	var gun_gold := 0
	if lair:
		# 巢穴：不算領土。軍團更恨你了；翻他們的軍械庫有機會找到新槍
		if not lairs_cleared.has(n["id"]):
			lairs_cleared.append(n["id"])
		hatred = mini(hatred + HATRED_WIN, HATRED_MAX)
		var found := randf() < LAIR_GUN_CHANCE
		if force_lair_gun != null:
			found = bool(force_lair_gun)
		if found:
			var missing := models_missing()
			if missing.is_empty():
				gun_gold = LAIR_GUN_GOLD
				gold += gun_gold
			else:
				gun = missing[randi() % missing.size()]
				grant_model(gun)
	elif not conquered.has(n["id"]):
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
		"lair": lair, "gun": gun, "gun_gold": gun_gold, "hatred": hatred, "legion_alive": legion_alive(),
		"lairs_left": LAIRS.size() - lairs_cleared.size(),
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
	lights = {}
	silencers = {}
	grenades = {}
	models = {}
	models_owned = {}
	lairs_cleared = []
	hatred = 0
	bandages = 0
	hp = MAX_HP
	clock = 0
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
	var price := mag_price(weapon_id)
	if have >= cap or gold < price:
		return false
	gold -= price
	ammo[weapon_id] = mini(have + d.mag_size, cap)
	_after_purchase()
	return true


## 買一把新型號的槍：買了就直接換上。還沒有這個槍種的話，等於連槍種一起買（附贈子彈）。
func buy_model(model_id: String) -> bool:
	if not WeaponData.MODELS.has(model_id) or owns_model(model_id):
		return false
	var price := int(WeaponData.MODELS[model_id]["price"])
	if gold < price:
		return false
	gold -= price
	grant_model(model_id, false)
	_after_purchase()
	return true


## 取得一把新型號（購買，或攻下巢穴的戰利品）並換上
func grant_model(model_id: String, do_save := true) -> void:
	if not WeaponData.MODELS.has(model_id):
		return
	var cat := str(WeaponData.MODELS[model_id]["cat"])
	models_owned[model_id] = true
	models[cat] = model_id
	if not owns(cat):
		owned[cat] = true
		ammo[cat] = int(SHOP[cat]["ammo"])
	if do_save:
		save()
		changed.emit()


## 換用某個槍種的另一個型號（model_id 給 "" 就是換回基本款）。子彈、升級與配件都跟著槍種，不用重買。
func equip_model(cat: String, model_id: String) -> bool:
	if not owns(cat) or str(models.get(cat, "")) == model_id:
		return false
	if model_id != "" and (not owns_model(model_id) or str(WeaponData.MODELS[model_id]["cat"]) != cat):
		return false
	models[cat] = model_id
	Sfx.play("draw", -6.0)
	save()
	changed.emit()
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


## 買一個投擲物：三種加起來最多 GRENADE_MAX 個
func buy_grenade(kind: String) -> bool:
	if not GRENADE_PRICES.has(kind) or grenade_total() >= GRENADE_MAX:
		return false
	var price: int = GRENADE_PRICES[kind]
	if gold < price:
		return false
	gold -= price
	grenades[kind] = grenade_count(kind) + 1
	_after_purchase()
	return true


## 退回一個投擲物（想換別種時用），拿回一半的錢
func sell_grenade(kind: String) -> bool:
	if grenade_count(kind) <= 0:
		return false
	grenades[kind] = grenade_count(kind) - 1
	gold += grenade_refund(kind)
	_after_purchase()
	return true


## 在世界地圖上用掉一個繃帶回血
func use_bandage() -> bool:
	if bandages <= 0 or hp >= MAX_HP:
		return false
	bandages -= 1
	hp = mini(hp + Player.BANDAGE_HEAL, MAX_HP)
	Sfx.play("bandage", -4.0)
	save()
	changed.emit()
	return true


## 補給站治療：花金幣把生命補滿（錢不夠就補到付得起的量）
func buy_heal() -> bool:
	var offer := heal_offer()
	var amount: int = offer["hp"]
	if amount <= 0:
		return false
	gold -= int(offer["cost"])
	hp = mini(hp + amount, MAX_HP)
	_after_purchase()
	return true


## 替一把已經擁有的槍裝上手電筒
func buy_light(weapon_id: String) -> bool:
	if not owns(weapon_id) or bool(lights.get(weapon_id, false)) or gold < LIGHT_PRICE:
		return false
	gold -= LIGHT_PRICE
	lights[weapon_id] = true
	_after_purchase()
	return true


## 替一把已經擁有的槍（步槍或手槍）裝上消音管
func buy_silencer(weapon_id: String) -> bool:
	if not can_silence(weapon_id) or not owns(weapon_id) or bool(silencers.get(weapon_id, false)) \
			or gold < SILENCER_PRICE:
		return false
	gold -= SILENCER_PRICE
	silencers[weapon_id] = true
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
	cfg.set_value("run", "hp", hp)
	cfg.set_value("run", "clock", clock)
	cfg.set_value("run", "lights", lights)
	cfg.set_value("run", "silencers", silencers)
	cfg.set_value("run", "grenades", grenades)
	cfg.set_value("run", "models", models)
	cfg.set_value("run", "models_owned", models_owned)
	cfg.set_value("run", "lairs_cleared", lairs_cleared)
	cfg.set_value("run", "hatred", hatred)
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
	hp = clampi(int(cfg.get_value("run", "hp", MAX_HP)), 1, MAX_HP)
	clock = maxi(int(cfg.get_value("run", "clock", 0)), 0)
	var l: Variant = cfg.get_value("run", "lights", {})
	lights = l if l is Dictionary else {}
	var sl: Variant = cfg.get_value("run", "silencers", {})
	silencers = sl if sl is Dictionary else {}
	# 投擲物：只認得的種類才留下，總數不超過上限
	grenades = {}
	var g: Variant = cfg.get_value("run", "grenades", {})
	if g is Dictionary:
		var gd: Dictionary = g
		for k in Grenade.ORDER:
			var room := GRENADE_MAX - grenade_total()
			grenades[k] = clampi(int(gd.get(k, 0)), 0, room)
	# 槍枝型號：只留下現在還存在的型號
	models_owned = {}
	var mo: Variant = cfg.get_value("run", "models_owned", {})
	if mo is Dictionary:
		var mod: Dictionary = mo
		for k in mod:
			if WeaponData.MODELS.has(str(k)) and bool(mod[k]):
				models_owned[str(k)] = true
	models = {}
	var me: Variant = cfg.get_value("run", "models", {})
	if me is Dictionary:
		var med: Dictionary = me
		for k in med:
			if owns_model(str(med[k])) and str(WeaponData.MODELS[str(med[k])]["cat"]) == str(k):
				models[str(k)] = str(med[k])
	# 荒野軍團
	lairs_cleared = []
	var lc: Array = cfg.get_value("run", "lairs_cleared", [])
	for id in lc:
		if is_lair(str(id)) and not lairs_cleared.has(str(id)):
			lairs_cleared.append(str(id))
	hatred = clampi(int(cfg.get_value("run", "hatred", 0)), 0, HATRED_MAX)
	# 舊存檔只有六個邦國：邦國變多之後，要全部攻下才算勝利
	won = won and conquered.size() >= NATIONS.size()
	# 舊存檔的手槍是無限子彈，沒有記錄數量：補上開局的份量
	if active and not ammo.has("pistol"):
		ammo["pistol"] = int(SHOP["pistol"]["ammo"])
	food_bought = int(cfg.get_value("run", "food_bought", 0))
	kills_total = int(cfg.get_value("run", "kills_total", 0))
