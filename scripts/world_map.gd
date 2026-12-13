class_name WorldMap
extends Control
## 世界地圖（兩場戰鬥之間的畫面）：標題、開場故事、勢力地圖、邦國情報、軍械庫與補給站。
## 所有進度都存在 Campaign；這裡只負責顯示與呼叫 Campaign 的函式。

const PANEL_W := 410.0
const COL_OWN := Color(0.3, 0.62, 0.5)
const COL_HOSTILE := Color(0.86, 0.36, 0.24)
const COL_LOCKED := Color(0.5, 0.47, 0.42)
const COL_DAY := Color(1.0, 0.86, 0.5)
const COL_NIGHT := Color(0.62, 0.72, 1.0)
## 荒野軍團的巢穴（還在）與已摧毀的巢穴
const COL_LEGION := Color(0.74, 0.4, 0.86)
const COL_LEGION_DEAD := Color(0.42, 0.4, 0.44)

## 程式啟動後第一次進入世界地圖時顯示標題畫面；從戰鬥回來則直接顯示地圖
static var _booted := false

var selected := "home"

var _canvas: Control
var _bg_tex: ImageTexture
var _gold: Label
var _sat: Label
var _sat_bar: ProgressBar
var _land: Label
var _clock: Label
var _hp: Label
var _info: VBoxContainer
var _bottom: HBoxContainer
var _modal: Control
var _modal_kind := ""
var _rotate: ColorRect
var _t := 0.0


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	theme = UiKit.make_theme()
	_bg_tex = _make_background()
	_build()
	Campaign.changed.connect(_refresh)

	var first := not _booted
	_booted = true
	if not Campaign.active:
		show_title()
	elif Campaign.won:
		_pick_default()
		show_victory()
	elif first:
		_pick_default()
		show_title()
	else:
		_pick_default()
	_refresh()


func _process(delta: float) -> void:
	_t += delta
	_canvas.queue_redraw()
	_rotate.visible = UiKit.portrait(size)


# ================================================================ 版面

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.055, 0.05, 0.043)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# 上方狀態列
	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 24
	top.offset_right = -24
	top.offset_top = 14
	top.offset_bottom = 70
	top.add_theme_constant_override("separation", 18)
	add_child(top)
	top.add_child(UiKit.label(Campaign.GAME_TITLE, 34, UiKit.C_ACCENT))
	var era := UiKit.label(Campaign.ERA, 17, UiKit.C_DIM)
	era.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(era)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_clock = UiKit.label("", 22)
	top.add_child(_clock)
	_land = UiKit.label("", 22)
	top.add_child(_land)
	_hp = UiKit.label("", 22)
	top.add_child(_hp)
	_gold = UiKit.label("", 22, UiKit.C_ACCENT)
	top.add_child(_gold)
	_sat = UiKit.label("", 22)
	top.add_child(_sat)
	_sat_bar = ProgressBar.new()
	_sat_bar.custom_minimum_size = Vector2(110, 18)
	_sat_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sat_bar.max_value = 100
	_sat_bar.show_percentage = false
	top.add_child(_sat_bar)

	# 勢力地圖
	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.offset_left = 24
	_canvas.offset_top = 82
	_canvas.offset_right = -(PANEL_W + 40)
	_canvas.offset_bottom = -92
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_map)
	_canvas.gui_input.connect(_on_map_input)
	add_child(_canvas)

	# 右側情報欄
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -(PANEL_W + 24)
	panel.offset_right = -24
	panel.offset_top = 82
	panel.offset_bottom = -24
	add_child(panel)
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 10)
	panel.add_child(_info)

	# 下方功能列
	_bottom = HBoxContainer.new()
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_bottom.offset_left = 24
	_bottom.offset_top = -78
	_bottom.offset_bottom = -24
	_bottom.add_theme_constant_override("separation", 12)
	add_child(_bottom)
	_bottom.add_child(UiKit.button("軍械庫", show_armory, Vector2(170, 54)))
	_bottom.add_child(UiKit.button("補給站", show_supply, Vector2(170, 54)))
	_bottom.add_child(UiKit.button("背景故事", show_intro.bind(false), Vector2(150, 54), 19))
	_bottom.add_child(UiKit.button("回標題", show_title, Vector2(130, 54), 19))

	_modal = Control.new()
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal.visible = false
	add_child(_modal)

	_rotate = UiKit.rotate_overlay(self)


## 荒原底圖：用雜訊算一張偏褐色的地形圖
func _make_background() -> ImageTexture:
	var w := 256
	var h := 144
	var noise := FastNoiseLite.new()
	noise.seed = 47
	noise.frequency = 0.018
	noise.fractal_octaves = 4
	var fine := FastNoiseLite.new()
	fine.seed = 9
	fine.frequency = 0.12
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var low := Color(0.13, 0.11, 0.085)
	var high := Color(0.34, 0.28, 0.19)
	for y in h:
		for x in w:
			var v := noise.get_noise_2d(x, y) * 0.5 + 0.5
			v = clampf(v + fine.get_noise_2d(x, y) * 0.08, 0.0, 1.0)
			# 等高線般的紋理
			if absf(fposmod(v * 9.0, 1.0) - 0.5) < 0.035:
				v *= 0.82
			img.set_pixel(x, y, low.lerp(high, v))
	return ImageTexture.create_from_image(img)


func _clear(node: Node) -> void:
	for ch in node.get_children():
		node.remove_child(ch)
		ch.queue_free()


func _pick_default() -> void:
	selected = "home"
	for n in Campaign.NATIONS:
		if Campaign.can_attack(n["id"]):
			selected = n["id"]
			return


# ================================================================ 重新整理

func _refresh() -> void:
	var hunger := Campaign.hunger_info(Campaign.satiety)
	_land.text = "領土 %d / %d" % [Campaign.conquered.size(), Campaign.NATIONS.size()]
	_clock.text = Campaign.time_name()
	_clock.add_theme_color_override("font_color", COL_NIGHT if Campaign.is_night() else COL_DAY)
	_hp.text = "生命 %d" % Campaign.hp
	_hp.add_theme_color_override("font_color", _hp_color())
	_gold.text = "金幣 %d　繃帶 %d　投擲物 %d" % [Campaign.gold, Campaign.bandages, Campaign.grenade_total()]
	_sat.text ="飽食度 %d（%s）" % [Campaign.satiety, hunger["label"]]
	_sat.add_theme_color_override("font_color", hunger["color"])
	_sat_bar.value = Campaign.satiety
	var fill := StyleBoxFlat.new()
	fill.bg_color = hunger["color"]
	_sat_bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.55)
	_sat_bar.add_theme_stylebox_override("background", back)
	_refresh_info()
	match _modal_kind:
		"armory":
			show_armory()
		"supply":
			show_supply()


func _hp_color() -> Color:
	if Campaign.hp <= 35:
		return UiKit.C_RED
	return UiKit.C_ACCENT if Campaign.hp < 70 else UiKit.C_GREEN


func _row(key: String, value: String, color := UiKit.C_MAIN) -> HBoxContainer:
	var row := HBoxContainer.new()
	var k := UiKit.label(key, 17, UiKit.C_DIM)
	k.custom_minimum_size = Vector2(104, 0)
	row.add_child(k)
	var v := UiKit.label(value, 17, color, true)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(v)
	return row


func _refresh_info() -> void:
	_clear(_info)
	var n := Campaign.nation(selected)
	if n.is_empty():
		return
	_info.add_child(UiKit.label(n["name"], 32, UiKit.C_ACCENT))
	_info.add_child(UiKit.label(n["title"], 17, UiKit.C_DIM))
	_info.add_child(HSeparator.new())
	_info.add_child(UiKit.label(n["desc"], 17, UiKit.C_MAIN, true))

	if selected == "home":
		_info.add_child(HSeparator.new())
		var hunger := Campaign.hunger_info(Campaign.satiety)
		_info.add_child(_row("時間", "%s（每出征一次，日夜輪替）" % Campaign.time_name(),
			COL_NIGHT if Campaign.is_night() else COL_DAY))
		_info.add_child(_row("生命", "%d / %d（不會自己回復）" % [Campaign.hp, Campaign.MAX_HP], _hp_color()))
		_info.add_child(_row("金幣", str(Campaign.gold), UiKit.C_ACCENT))
		_info.add_child(_row("飽食度", "%d　%s" % [Campaign.satiety, Campaign.hunger_text(hunger)], hunger["color"]))
		for d in Campaign.weapon_list():
			if not Campaign.owns(d.id):
				continue
			var ammo := "子彈無限" if d.reserve < 0 else "子彈 %d" % int(Campaign.ammo.get(d.id, 0))
			if bool(Campaign.lights.get(d.id, false)):
				ammo += "　·　手電筒"
			if bool(Campaign.silencers.get(d.id, false)):
				ammo += "　·　消音管"
			_info.add_child(_row(d.short_name if d.model != "" else d.display_name, ammo))
		var nades := ""
		for k in Grenade.ORDER:
			if Campaign.grenade_count(k) > 0:
				nades += "%s ×%d　" % [Grenade.KINDS[k]["name"], Campaign.grenade_count(k)]
		_info.add_child(_row("投擲物", nades.strip_edges() if nades != "" else "沒有（補給站可以買）",
			UiKit.C_MAIN if nades != "" else UiKit.C_DIM))
		_info.add_child(_row("累計擊殺", str(Campaign.kills_total)))
		_info.add_child(_row(Campaign.LEGION_NAME, _legion_text(), _legion_color()))
		var tip := UiKit.label("點選地圖上的邦國查看情報。只能進攻與己方領土相鄰的邦國；紫色的軍團巢穴隨時可以討伐。",
			16, UiKit.C_DIM, true)
		_info.add_child(tip)
		return

	_info.add_child(HSeparator.new())
	var tier: Dictionary = Campaign.TIERS[int(n["tier"])]
	var done := Campaign.is_conquered(selected)
	var night := Campaign.is_night() and not done
	var sky: String = n["sky"] if done else Campaign.battle_sky(selected)
	_info.add_child(_row("地形", "%s　·　%s" % [Campaign.MAP_NAMES[n["map"]], Campaign.SKY_NAMES[sky]],
		COL_NIGHT if night else UiKit.C_MAIN))
	if night:
		_info.add_child(_row("夜戰", "敵人看不遠，部分守軍打著手電筒巡邏", COL_NIGHT))
	var lair := Campaign.is_lair(selected)
	if lair:
		# 巢穴的情報比較多：每一項都壓在一行以內，出征按鈕才不會被擠出畫面
		_info.add_child(_row("守軍", "%d 人（%s）＋ 裝甲車 %d 輛" % [n["count"], tier["label"], int(n["cars"])]))
		_info.add_child(_row("討伐獎勵", "金幣 %d ＋ 擊殺獎金" % n["reward"], UiKit.C_ACCENT))
		_info.add_child(_row("軍械庫", "%d%% 機率找到新型號的槍" % int(round(Campaign.LAIR_GUN_CHANCE * 100.0)),
			UiKit.C_ACCENT))
		_info.add_child(_row("飽食度", "行軍 -%d　繳獲 +%d" % [n["march"], n["loot"]]))
		if not done:
			var after_h := mini(Campaign.hatred + Campaign.HATRED_ATTACK, Campaign.HATRED_MAX)
			_info.add_child(_row("仇恨值", "出征 %d → %d，攻下再 +%d" % [Campaign.hatred, after_h, Campaign.HATRED_WIN], COL_LEGION))
	else:
		_info.add_child(_row("守軍", "%d 人　·　強度 %s" % [n["count"], tier["label"]]))
		if bool(n.get("big", false)):
			_info.add_child(_row("大國", "地圖特別大、守軍特別多，建議帶滿子彈、繃帶與投擲物", UiKit.C_ACCENT))
		_info.add_child(_row("佔領獎勵", "金幣 %d ＋ 擊殺獎金" % n["reward"], UiKit.C_ACCENT))
		_info.add_child(_row("繳獲糧食", "飽食度 +%d" % n["loot"], UiKit.C_GREEN))
		_info.add_child(_row("行軍消耗", "飽食度 -%d" % n["march"]))
		if not done and Campaign.legion_raid_chance() > 0.0:
			_info.add_child(_row("軍團突襲", "約 %d%% 機率有裝甲車闖進這場戰鬥" % int(round(Campaign.legion_raid_chance() * 100.0)),
				COL_LEGION))

	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info.add_child(gap)

	if Campaign.is_conquered(selected):
		_info.add_child(UiKit.label("已摧毀" if lair else "已佔領", 22, UiKit.C_GREEN))
	elif Campaign.can_attack(selected):
		var after := maxi(Campaign.satiety - int(n["march"]), 0)
		var info := Campaign.hunger_info(after)
		if Campaign.hp < Campaign.MAX_HP:
			_info.add_child(UiKit.label("帶傷出征：生命 %d / %d（補給站可以治療）" % [Campaign.hp, Campaign.MAX_HP],
				17, _hp_color(), true))
		var warn := UiKit.label("抵達時飽食度 %d　%s" % [after, Campaign.hunger_text(info)], 17, info["color"], true)
		_info.add_child(warn)
		var go := UiKit.button("討伐" if lair else "出征", _on_sortie, Vector2(0, 64), 28)
		_info.add_child(go)
	else:
		_info.add_child(UiKit.label("尚未接壤：先攻下與它相鄰的邦國。", 18, UiKit.C_DIM, true))


## 荒野軍團目前的態度與突襲機率
func _legion_text() -> String:
	if not Campaign.legion_alive():
		return "已瓦解：三個巢穴都摧毀了，不會再有突襲"
	var left := Campaign.LAIRS.size() - Campaign.lairs_cleared.size()
	if Campaign.hatred <= 0:
		return "%s：%d 個巢穴。不去惹他們，他們就不會來" % [Campaign.hatred_label(), left]
	return "%s（仇恨 %d / %d），還剩 %d 個巢穴。攻打邦國時 %d%% 會被裝甲車突襲" % [
		Campaign.hatred_label(), Campaign.hatred, Campaign.HATRED_MAX, left,
		int(round(Campaign.legion_raid_chance() * 100.0))]


func _legion_color() -> Color:
	if not Campaign.legion_alive():
		return UiKit.C_GREEN
	return COL_LEGION if Campaign.hatred > 0 else UiKit.C_DIM


func _on_sortie() -> void:
	if not Campaign.begin_battle(selected):
		return
	get_tree().change_scene_to_file(Campaign.BATTLE_SCENE)


# ================================================================ 勢力地圖

func _node_pos(n: Dictionary) -> Vector2:
	var p: Vector2 = n["pos"]
	var sz := _canvas.size
	return Vector2(40.0 + p.x * (sz.x - 80.0), 30.0 + p.y * (sz.y - 60.0))


func _node_radius(id: String) -> float:
	var base := minf(_canvas.size.x, _canvas.size.y) * 0.085
	if Campaign.is_lair(id):
		return base * 0.74
	var big := id == "home" or id == "granary" or bool(Campaign.nation(id).get("big", false))
	return base * (1.18 if big else 1.0)


func _status_color(id: String) -> Color:
	if Campaign.is_lair(id):
		return COL_LEGION_DEAD if Campaign.is_conquered(id) else COL_LEGION
	if Campaign.is_conquered(id):
		return COL_OWN
	if Campaign.can_attack(id):
		return COL_HOSTILE
	return COL_LOCKED


func _all_nodes() -> Array[Dictionary]:
	var list: Array[Dictionary] = [Campaign.HOME]
	list.append_array(Campaign.NATIONS)
	list.append_array(Campaign.LAIRS)
	return list


func _on_map_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	for n in _all_nodes():
		if _node_pos(n).distance_to(mb.position) <= _node_radius(n["id"]) * 1.1:
			selected = n["id"]
			Sfx.play("click", -10.0)
			_refresh_info()
			return


func _draw_map() -> void:
	var c := _canvas
	var sz := c.size
	var font := get_theme_default_font()
	c.draw_texture_rect(_bg_tex, Rect2(Vector2.ZERO, sz), false)
	c.draw_rect(Rect2(Vector2.ZERO, sz), UiKit.C_PANEL_LINE, false, 2.0)

	# 邦國之間的道路
	for n in Campaign.NATIONS:
		var adj: Array = n["adj"]
		for other in adj:
			var o := Campaign.nation(other)
			if other != "home" and str(other) < str(n["id"]):
				continue
			var a := _node_pos(n)
			var b := _node_pos(o)
			var front := Campaign.is_conquered(other) != Campaign.is_conquered(n["id"])
			var col := Color(1.0, 0.72, 0.2, 0.75) if front else Color(0.8, 0.75, 0.62, 0.3)
			c.draw_dashed_line(a, b, col, 3.0 if front else 2.0, 10.0)

	# 各邦國的領地
	for n in _all_nodes():
		var id: String = n["id"]
		var p := _node_pos(n)
		var r := _node_radius(id)
		var col := _status_color(id)
		var pts := PackedVector2Array()
		var seed_v := float(id.hash() % 100)
		for i in 18:
			var ang := float(i) / 18.0 * TAU
			var k := 0.86 + 0.16 * sin(ang * 3.0 + seed_v) + 0.07 * sin(ang * 7.0 + seed_v * 1.7)
			if Campaign.is_lair(id):
				# 巢穴畫成帶刺的形狀，一眼就和邦國分得出來
				k = 1.02 if i % 2 == 0 else 0.7
			pts.append(p + Vector2(cos(ang), sin(ang) * 0.86) * r * k)
		c.draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.42))
		pts.append(pts[0])
		c.draw_polyline(pts, Color(col.r, col.g, col.b, 0.95), 2.5)
		if id == selected:
			var pulse := 0.6 + 0.4 * sin(_t * 4.0)
			c.draw_arc(p, r * 1.12, 0.0, TAU, 48, Color(1.0, 0.8, 0.3, pulse), 3.0)

		# 標記：己方畫旗子，敵方畫難度菱形
		var mark := p + Vector2(0, -r * 0.46)
		if Campaign.is_lair(id) and Campaign.is_conquered(id):
			# 已摧毀的巢穴：打個叉
			c.draw_line(mark + Vector2(-8, -8), mark + Vector2(8, 8), Color(0.9, 0.88, 0.85), 3.0)
			c.draw_line(mark + Vector2(-8, 8), mark + Vector2(8, -8), Color(0.9, 0.88, 0.85), 3.0)
		elif Campaign.is_conquered(id):
			c.draw_line(mark + Vector2(-7, 12), mark + Vector2(-7, -12), Color(0.95, 0.95, 0.85), 2.5)
			c.draw_colored_polygon(PackedVector2Array([
				mark + Vector2(-6, -12), mark + Vector2(12, -6), mark + Vector2(-6, 0)]), Color(0.6, 0.95, 0.75))
		else:
			var tier := int(n["tier"])
			for i in tier:
				var q := mark + Vector2((i - (tier - 1) * 0.5) * 13.0, 0)
				c.draw_colored_polygon(PackedVector2Array([
					q + Vector2(0, -6), q + Vector2(5, 0), q + Vector2(0, 6), q + Vector2(-5, 0)]),
					Color(col.r, col.g, col.b, 1.0).lightened(0.25))

		var name_size := 17 if Campaign.is_lair(id) else 20
		var tw := r * 2.6
		c.draw_string_outline(font, p + Vector2(-tw * 0.5, 9), n["name"], HORIZONTAL_ALIGNMENT_CENTER, tw, name_size, 5,
			Color(0, 0, 0, 0.85))
		c.draw_string(font, p + Vector2(-tw * 0.5, 9), n["name"], HORIZONTAL_ALIGNMENT_CENTER, tw, name_size, UiKit.C_MAIN)
		var sub := "本國"
		if Campaign.is_lair(id):
			sub = "已摧毀" if Campaign.is_conquered(id) else "軍團巢穴"
		elif id != "home":
			sub = "已佔領" if Campaign.is_conquered(id) else "守軍 %d" % n["count"]
		c.draw_string_outline(font, p + Vector2(-tw * 0.5, 27), sub, HORIZONTAL_ALIGNMENT_CENTER, tw, 14, 4, Color(0, 0, 0, 0.8))
		c.draw_string(font, p + Vector2(-tw * 0.5, 27), sub, HORIZONTAL_ALIGNMENT_CENTER, tw, 14, Color(1, 1, 1, 0.75))

	# 圖例
	var legend := [[COL_OWN, "己方領土"], [COL_HOSTILE, "可進攻"], [COL_LOCKED, "尚未接壤"], [COL_LEGION, "軍團巢穴"]]
	var lx := 14.0
	for item in legend:
		var lc: Color = item[0]
		var text: String = item[1]
		c.draw_rect(Rect2(lx, sz.y - 26.0, 14, 14), lc)
		c.draw_string(font, Vector2(lx + 20.0, sz.y - 13.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.75))
		lx += 30.0 + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 14.0


# ================================================================ 彈出畫面

## 開一個置中的彈出面板，回傳用來放內容的容器
func _open_modal(kind: String, width: float, dim_alpha := 0.78) -> VBoxContainer:
	_clear(_modal)
	_modal_kind = kind
	_modal.visible = true
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.02, dim_alpha)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(width, 0)
	panel.add_theme_stylebox_override("panel", UiKit.panel_box(26))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	return col


func close_modal() -> void:
	_modal_kind = ""
	_modal.visible = false
	_clear(_modal)


func _centered(node: Control) -> CenterContainer:
	var c := CenterContainer.new()
	c.add_child(node)
	return c


func _header(col: VBoxContainer, title: String, right_text := "") -> void:
	var row := HBoxContainer.new()
	row.add_child(UiKit.label(title, 32, UiKit.C_ACCENT))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	if right_text != "":
		var r := UiKit.label(right_text, 24, UiKit.C_ACCENT)
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(r)
	col.add_child(row)
	col.add_child(HSeparator.new())


# ---------------------------------------------------------------- 標題

func show_title() -> void:
	var col := _open_modal("title", 720.0, 0.93)
	var title := UiKit.label(Campaign.GAME_TITLE, 76, UiKit.C_ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var sub := UiKit.label("後末日傭兵戰役　·　%s" % Campaign.ERA, 20, UiKit.C_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	var pitch := UiKit.label("替瀕臨亡國的灰穗邦出征，一個接一個攻下周邊的邦國。\n用賞金買槍、升級、填飽肚子——戰死一次，一切重來。",
		19, UiKit.C_MAIN)
	pitch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(pitch)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	col.add_child(gap)
	if Campaign.active and not Campaign.won:
		var text := "繼續戰役（領土 %d / %d）" % [Campaign.conquered.size(), Campaign.NATIONS.size()]
		col.add_child(_centered(UiKit.button(text, close_modal, Vector2(360, 62), 24)))
		col.add_child(_centered(UiKit.button("放棄並開始新戰役", _confirm_new_run, Vector2(360, 54), 20)))
	else:
		col.add_child(_centered(UiKit.button("開始新戰役", _start_new_run, Vector2(360, 62), 24)))
	if Campaign.deaths > 0 or Campaign.best_conquered > 0:
		var rec := UiKit.label("陣亡 %d 次　·　最佳紀錄：佔領 %d 個邦國" % [Campaign.deaths, Campaign.best_conquered],
			17, UiKit.C_DIM)
		rec.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(rec)


func _confirm_new_run() -> void:
	var col := _open_modal("confirm", 560.0, 0.93)
	_header(col, "放棄目前的戰役？")
	col.add_child(UiKit.label("目前的金幣、槍枝、升級與已佔領的領土都會消失，無法復原。", 19, UiKit.C_MAIN, true))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	row.add_child(UiKit.button("取消", show_title, Vector2(180, 54)))
	row.add_child(UiKit.button("放棄並重新開始", _start_new_run, Vector2(240, 54)))
	col.add_child(row)


func _start_new_run() -> void:
	Campaign.new_run()
	_pick_default()
	_refresh()
	show_intro(true)


# ---------------------------------------------------------------- 開場故事

func show_intro(first: bool) -> void:
	var col := _open_modal("intro", 820.0, 0.93)
	_header(col, Campaign.ERA)
	for para in Campaign.INTRO:
		var text: String = para
		var l := UiKit.label(text, 20, UiKit.C_MAIN, true)
		l.custom_minimum_size = Vector2(760, 0)
		col.add_child(l)
	var rules := UiKit.label(
		"規則：每次出征都會消耗飽食度，越餓生命上限與移動速度越低。打贏可得金幣與糧食；" \
		+ "金幣能在軍械庫買槍、補子彈、升級，或在補給站買食物、繃帶與投擲物（手榴彈、閃光彈、煙霧彈，一場最多帶 3 個）。" \
		+ "子彈（包含手槍）用完要花錢補，打光就只剩小刀。生命值不會自己回復，受的傷會帶到下一場，" \
		+ "要用繃帶或在補給站花錢治療。每出征一次，白天與夜晚就輪替一次；夜戰建議先替槍加裝手電筒。" \
		+ "步槍與手槍可以加裝消音管，槍聲傳不遠；但倒下的屍體會留在原地，被巡邏的守軍看到一樣會引來搜索。" \
		+ "地圖角落的紫色巢穴是荒野軍團的地盤：不用接壤就能討伐，獎金豐厚、還可能找到新型號的槍，" \
		+ "但每討伐一次，他們就更恨你，之後攻打其他邦國時可能有裝甲車闖進戰場——打爆輪胎或擊斃駕駛才能讓它停下。" \
		+ "戰死則整個戰役從頭開始。",
		17, UiKit.C_DIM, true)
	rules.custom_minimum_size = Vector2(760, 0)
	col.add_child(rules)
	col.add_child(_centered(UiKit.button("接下合約" if first else "返回", _close_intro, Vector2(280, 58), 24)))


func _close_intro() -> void:
	close_modal()
	# 手機瀏覽器：趁玩家這次點擊進入全螢幕
	if DisplayServer.is_touchscreen_available():
		UiKit.enter_mobile_fullscreen()


# ---------------------------------------------------------------- 軍械庫

func show_armory() -> void:
	var col := _open_modal("armory", 1236.0)
	col.add_theme_constant_override("separation", 9)
	_header(col, "軍械庫", "金幣 %d" % Campaign.gold)
	# 每把槍多了一行型號，四把槍加說明一頁放不下：整個清單放進可以捲動的區域，說明在最下面
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1184, 498)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	for d in Campaign.weapon_list():
		# 小刀隨身攜帶，不用買也不能升級
		if not d.melee:
			list.add_child(_weapon_card(d))
	var legend := ""
	for u in Campaign.UPGRADES:
		legend += "%s：%s　　" % [u["name"], u["desc"]]
	list.add_child(UiKit.label(
		"型號：同一個槍種可以換用不同的型號，子彈、升級與配件都跟著槍種，換型號不用重買。新型號可以直接買，攻下荒野軍團的巢穴也有機會找到。",
		15, UiKit.C_DIM, true))
	list.add_child(UiKit.label("升級（每項最多 %d 級）　%s" % [Campaign.UPGRADE_MAX, legend.strip_edges()], 15, UiKit.C_DIM))
	list.add_child(UiKit.label(
		"手電筒：每把槍各自加裝，戰場上按 F 開關。夜戰時照亮前方，但開著燈也更容易被敵人發現。", 15, UiKit.C_DIM))
	list.add_child(UiKit.label(
		"消音管：步槍與手槍可以加裝，戰場上按 X 裝卸。裝上後槍聲只傳得到幾公尺外，夜裡也看不到槍口火光；傷害不變。",
		15, UiKit.C_DIM, true))
	list.add_child(UiKit.label("小刀隨身攜帶、不用子彈：子彈打光時的最後手段，從背後偷襲一刀斃命。", 15, UiKit.C_DIM))
	col.add_child(_centered(UiKit.button("返回", close_modal, Vector2(220, 46))))


func _weapon_card(d: WeaponData) -> PanelContainer:
	var card := PanelContainer.new()
	var box := UiKit.panel_box(8)
	box.bg_color = Color(0.13, 0.115, 0.09, 0.9)
	card.add_theme_stylebox_override("panel", box)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	card.add_child(stack)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	stack.add_child(row)
	var has := Campaign.owns(d.id)

	# 名稱與數值
	var info := VBoxContainer.new()
	info.custom_minimum_size = Vector2(196, 0)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_child(UiKit.label(d.display_name, 21 if d.model != "" else 25, UiKit.C_MAIN if has else UiKit.C_DIM))
	var dmg := "%d×%d" % [int(round(d.damage)), d.pellets] if d.pellets > 1 else "%d" % int(round(d.damage))
	info.add_child(UiKit.label("傷害 %s　彈匣 %d" % [dmg, d.mag_size], 16, UiKit.C_DIM))
	row.add_child(info)

	if not has:
		var item: Dictionary = Campaign.SHOP[d.id]
		var price: int = item["price"]
		var buy := UiKit.button("購買　金幣 %d" % price, Campaign.buy_weapon.bind(d.id), Vector2(240, 46), 20)
		buy.disabled = Campaign.gold < price
		buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(buy)
		var note := UiKit.label("附贈 %d 發子彈。買下後才能補彈與升級。" % item["ammo"], 16, UiKit.C_DIM)
		note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(note)
		stack.add_child(_model_row(d, false))
		return card

	# 子彈
	var ammo := VBoxContainer.new()
	ammo.custom_minimum_size = Vector2(204, 0)
	ammo.alignment = BoxContainer.ALIGNMENT_CENTER
	ammo.add_theme_constant_override("separation", 2)
	if d.reserve < 0:
		ammo.add_child(UiKit.label("不用子彈", 18, UiKit.C_GREEN))
	else:
		var have := int(Campaign.ammo.get(d.id, 0))
		var cap := Campaign.ammo_cap(d)
		ammo.add_child(UiKit.label("子彈 %d / %d" % [have, cap], 17, UiKit.C_RED if have == 0 else UiKit.C_MAIN))
		var mag_price := Campaign.mag_price(d.id)
		var b := UiKit.button("補 %d 發　金幣 %d" % [d.mag_size, mag_price], Campaign.buy_ammo.bind(d.id),
			Vector2(204, 34), 16)
		b.disabled = have >= cap or Campaign.gold < mag_price
		ammo.add_child(b)
	row.add_child(ammo)

	# 手電筒
	var lit := bool(Campaign.lights.get(d.id, false))
	var lb := UiKit.button("手電筒　已加裝" if lit else "手電筒　金幣 %d" % Campaign.LIGHT_PRICE,
		Campaign.buy_light.bind(d.id), Vector2(156, 46), 16)
	lb.disabled = lit or Campaign.gold < Campaign.LIGHT_PRICE
	if Campaign.can_silence(d.id):
		# 能裝消音管的槍：兩顆按鈕上下疊在同一欄
		var mods := VBoxContainer.new()
		mods.alignment = BoxContainer.ALIGNMENT_CENTER
		mods.add_theme_constant_override("separation", 3)
		lb.custom_minimum_size = Vector2(156, 30)
		mods.add_child(lb)
		var quiet := bool(Campaign.silencers.get(d.id, false))
		var sb := UiKit.button("消音管　已加裝" if quiet else "消音管　金幣 %d" % Campaign.SILENCER_PRICE,
			Campaign.buy_silencer.bind(d.id), Vector2(156, 30), 16)
		sb.disabled = quiet or Campaign.gold < Campaign.SILENCER_PRICE
		mods.add_child(sb)
		row.add_child(mods)
	else:
		lb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(lb)

	# 升級：每個項目一顆按鈕，顯示目前等級與下一級的價格
	var ups := HBoxContainer.new()
	ups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ups.alignment = BoxContainer.ALIGNMENT_END
	ups.add_theme_constant_override("separation", 8)
	for u in Campaign.UPGRADES:
		var track: String = u["id"]
		var lv := Campaign.upgrade_level(d.id, track)
		var pips := "●".repeat(lv) + "○".repeat(Campaign.UPGRADE_MAX - lv)
		var price := Campaign.upgrade_price(d.id, track)
		var tail := "已滿" if price < 0 else "金幣 %d" % price
		var ub := UiKit.button("%s %s　%s" % [u["name"], pips, tail],
			Campaign.buy_upgrade.bind(d.id, track), Vector2(182, 46), 15)
		ub.disabled = price < 0 or Campaign.gold < price
		ub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ups.add_child(ub)
	row.add_child(ups)
	stack.add_child(_model_row(d, true))
	return card


## 型號列：基本款與這個槍種的其他型號。已經有的可以換用，還沒有的可以買（買了直接換上）。
func _model_row(d: WeaponData, has: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var head := UiKit.label("型號", 15, UiKit.C_DIM)
	head.custom_minimum_size = Vector2(40, 0)
	row.add_child(head)
	var using := Campaign.model_of(d.id)
	if has:
		var base := UiKit.button("● 基本款" if using == "" else "換回基本款", Campaign.equip_model.bind(d.id, ""),
			Vector2(120, 30), 15)
		base.disabled = using == ""
		row.add_child(base)
	var desc := ""
	for m in WeaponData.models_for(d.id):
		var mi: Dictionary = WeaponData.MODELS[m]
		var b: Button
		if Campaign.owns_model(m):
			b = UiKit.button(("● %s" if using == m else "換用 %s") % mi["name"], Campaign.equip_model.bind(d.id, m),
				Vector2(232, 30), 15)
			b.disabled = using == m
			if using == m:
				desc = mi["desc"]
		else:
			b = UiKit.button("%s　金幣 %d" % [mi["name"], mi["price"]], Campaign.buy_model.bind(m), Vector2(264, 30), 15)
			b.disabled = Campaign.gold < int(mi["price"])
			b.tooltip_text = mi["desc"]
		row.add_child(b)
	var note := UiKit.label(desc, 14, UiKit.C_DIM, true)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(note)
	return row


# ---------------------------------------------------------------- 補給站

func show_supply() -> void:
	var col := _open_modal("supply", 1000.0)
	col.add_theme_constant_override("separation", 12)
	_header(col, "補給站", "金幣 %d" % Campaign.gold)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
	col.add_child(cols)
	var bw := Vector2(450, 52)

	# 左欄：糧食
	var food := VBoxContainer.new()
	food.custom_minimum_size = Vector2(450, 0)
	food.add_theme_constant_override("separation", 10)
	cols.add_child(food)
	var hunger := Campaign.hunger_info(Campaign.satiety)
	food.add_child(UiKit.label("飽食度 %d / 100　　%s" % [Campaign.satiety, hunger["label"]], 22, hunger["color"]))
	food.add_child(UiKit.label(
		"每次出征都會消耗飽食度，抵達戰場時的飽食度決定那一場的生命上限與移動速度。糧食越買越貴。",
		15, UiKit.C_DIM, true))
	for i in Campaign.FOODS.size():
		var f: Dictionary = Campaign.FOODS[i]
		var price := Campaign.food_price(i)
		var b := UiKit.button("%s　飽食度 +%d　　金幣 %d" % [f["name"], f["sat"], price], Campaign.buy_food.bind(i), bw, 20)
		b.disabled = Campaign.gold < price or Campaign.satiety >= 100
		food.add_child(b)
	for line in ["50 以上　溫飽：狀態正常", "25–49　飢餓：生命上限 85、移動速度 -8%",
			"1–24　極度飢餓：生命上限 65、移動速度 -18%", "0　瀕臨餓死：生命上限 45、移動速度 -28%"]:
		var text: String = line
		food.add_child(UiKit.label(text, 15, UiKit.C_DIM))

	# 右欄：治療與繃帶
	var med := VBoxContainer.new()
	med.custom_minimum_size = Vector2(450, 0)
	med.add_theme_constant_override("separation", 10)
	cols.add_child(med)
	med.add_child(UiKit.label("生命 %d / %d" % [Campaign.hp, Campaign.MAX_HP], 22, _hp_color()))
	med.add_child(UiKit.label(
		"生命值不會自己回復：上一場受的傷會帶到下一場。可以在這裡花錢治療，或直接用掉身上的繃帶。",
		15, UiKit.C_DIM, true))
	var offer := Campaign.heal_offer()
	var missing := Campaign.MAX_HP - Campaign.hp
	var heal_text := "治療　生命已滿"
	if missing > 0:
		heal_text = "治療　生命 +%d　　金幣 %d" % [offer["hp"], offer["cost"]]
		if int(offer["hp"]) <= 0:
			heal_text = "治療　金幣不足"
		elif int(offer["hp"]) < missing:
			heal_text += "（錢只夠治一部分）"
	var hb := UiKit.button(heal_text, Campaign.buy_heal, bw, 20)
	hb.disabled = int(offer["hp"]) <= 0
	med.add_child(hb)
	var ub := UiKit.button("使用繃帶　生命 +%d　　持有 %d" % [Player.BANDAGE_HEAL, Campaign.bandages],
		Campaign.use_bandage, bw, 20)
	ub.disabled = Campaign.bandages <= 0 or missing <= 0
	med.add_child(ub)
	var bb := UiKit.button("購買繃帶　持有 %d / %d　　金幣 %d" % [Campaign.bandages, Campaign.BANDAGE_MAX, Campaign.BANDAGE_PRICE],
		Campaign.buy_bandage, bw, 20)
	bb.disabled = Campaign.gold < Campaign.BANDAGE_PRICE or Campaign.bandages >= Campaign.BANDAGE_MAX
	med.add_child(bb)
	med.add_child(UiKit.label(
		"繃帶：戰場上按 Q 包紮 %.1f 秒，回復 %d 生命。包紮時不能開槍、走得慢，先躲好再用。敵人不會掉治療包。" % [
			Player.BANDAGE_TIME, Player.BANDAGE_HEAL], 15, UiKit.C_DIM, true))
	# 下方：投擲物（三種加起來最多帶 GRENADE_MAX 個）
	col.add_child(HSeparator.new())
	var total := Campaign.grenade_total()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	head.add_child(UiKit.label("投擲物　攜帶 %d / %d" % [total, Campaign.GRENADE_MAX], 22,
		UiKit.C_ACCENT if total >= Campaign.GRENADE_MAX else UiKit.C_MAIN))
	var tip := UiKit.label("三種可以任意搭配。戰場上按 G 丟出、T 切換種類；沒用掉的會留到下一場。退回可拿回一半的錢。",
		15, UiKit.C_DIM)
	tip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tip)
	col.add_child(head)
	var nades := HBoxContainer.new()
	nades.add_theme_constant_override("separation", 14)
	col.add_child(nades)
	var notes := {
		"frag": "爆炸殺傷半徑 %d 公尺，離太近自己也會受傷" % int(Grenade.KINDS["frag"]["radius"]),
		"flash": "閃瞎附近的敵人幾秒，正對著看自己也會白屏",
		"smoke": "放出一團煙 %d 秒，敵人看不穿" % int(Grenade.KINDS["smoke"]["life"]),
	}
	for k in Grenade.ORDER:
		var kind: String = k
		var have := Campaign.grenade_count(kind)
		var price: int = Campaign.GRENADE_PRICES[kind]
		var box := VBoxContainer.new()
		box.custom_minimum_size = Vector2(318, 0)
		box.add_theme_constant_override("separation", 6)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		var buy := UiKit.button("%s ×%d　　金幣 %d" % [Grenade.KINDS[kind]["name"], have, price],
			Campaign.buy_grenade.bind(kind), Vector2(228, 48), 18)
		buy.disabled = total >= Campaign.GRENADE_MAX or Campaign.gold < price
		line.add_child(buy)
		var back := UiKit.button("退回 +%d" % Campaign.grenade_refund(kind), Campaign.sell_grenade.bind(kind),
			Vector2(84, 48), 15)
		back.disabled = have <= 0
		line.add_child(back)
		box.add_child(line)
		box.add_child(UiKit.label(str(notes[kind]), 14, UiKit.C_DIM))
		nades.add_child(box)
	col.add_child(HSeparator.new())
	col.add_child(_centered(UiKit.button("返回", close_modal, Vector2(220, 50))))


# ---------------------------------------------------------------- 戰役勝利

func show_victory() -> void:
	var col := _open_modal("victory", 780.0, 0.93)
	var title := UiKit.label("荒原歸於一統", 64, UiKit.C_ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var body := UiKit.label(
		"穀倉王都的大門打開了。整片荒原的水井、農田與糧倉，如今都插著灰穗邦的旗子。\n" \
		+ "議會付清了尾款。這個冬天，沒有人會餓死——至少在灰穗邦的旗子底下不會。",
		20, UiKit.C_MAIN, true)
	body.custom_minimum_size = Vector2(720, 0)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(body)
	var stats := UiKit.label("累計擊殺 %d　·　剩餘金幣 %d　·　歷來陣亡 %d 次" % [
		Campaign.kills_total, Campaign.gold, Campaign.deaths], 18, UiKit.C_DIM)
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(stats)
	col.add_child(_centered(UiKit.button("開始新戰役", _start_new_run, Vector2(320, 60), 24)))
