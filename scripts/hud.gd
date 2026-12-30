class_name Hud
extends Control
## 抬頭顯示：準星（隨散佈開合）、命中標記、血量、彈藥、武器列、雷達、擊殺訊息、
## 受擊方向、狙擊鏡遮罩，以及開始／暫停／結算選單。

const C_MAIN := Color(0.93, 0.9, 0.78)
const C_DIM := Color(0.93, 0.9, 0.78, 0.45)
const C_ACCENT := Color(1.0, 0.72, 0.2)
const C_RED := Color(1.0, 0.25, 0.2)
const C_CROSS := Color(0.35, 1.0, 0.45, 0.95)

var game: Game
var player: Player
var touch_mode := false

var _hp: Label
var _ammo: Label
var _reserve: Label
var _wname: Label
var _enemies: Label
var _time: Label
var _notice: Label
var _bandage: Label
var _torch: Label
var _sil: Label
var _nade: Label
var _prompt: Label
var _slots: Array[Label] = []
var _feed: VBoxContainer

var _menu: Control
var _menu_title: Label
var _menu_body: Label
var _menu_buttons: VBoxContainer
var _rotate: ColorRect

var _hit_t := 0.0
var _hit_kill := false
var _hit_head := false
var _flash := 0.0
var _dmg: Array[Dictionary] = []
var _notice_t := 0.0
var _scope_tex: ImageTexture
## 被閃光彈閃到後畫面全白的剩餘時間
var _white := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_hp = _label(46, C_MAIN)
	_ammo = _label(50, C_MAIN, HORIZONTAL_ALIGNMENT_RIGHT)
	_reserve = _label(26, C_DIM)
	_wname = _label(19, C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	_enemies = _label(24, C_MAIN, HORIZONTAL_ALIGNMENT_CENTER)
	_time = _label(17, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_notice = _label(20, C_ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	_bandage = _label(19, C_MAIN)
	_torch = _label(17, C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	_sil = _label(17, C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	_nade = _label(17, C_MAIN)
	_prompt =_label(24, C_ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	for i in player.weapons.data.size():
		_slots.append(_label(19, C_DIM, HORIZONTAL_ALIGNMENT_RIGHT))
	_feed = VBoxContainer.new()
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.add_theme_constant_override("separation", 2)
	add_child(_feed)

	_scope_tex = _make_scope_texture()
	resized.connect(_layout)
	_layout()

	player.damaged.connect(_on_damaged)
	player.blinded.connect(_on_blinded)
	player.weapons.hit_confirmed.connect(_on_hit)


func _label(font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 5)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func set_touch_mode(on: bool) -> void:
	touch_mode = on
	_layout()


func _layout() -> void:
	var w := size.x
	var h := size.y
	if touch_mode:
		# 觸控時下方留給搖桿與按鈕，資訊移到上方
		_hp.position = Vector2(236, 14)
		_ammo.position = Vector2(w - 430, 8)
		_reserve.position = Vector2(w - 252, 30)
		_wname.position = Vector2(w - 480, 66)
		_feed.position = Vector2(w - 380, 110)
	else:
		_hp.position = Vector2(70, h - 82)
		_ammo.position = Vector2(w - 340, h - 90)
		_reserve.position = Vector2(w - 162, h - 66)
		_wname.position = Vector2(w - 390, h - 118)
		_feed.position = Vector2(w - 380, 18)
	_hp.size = Vector2(160, 60)
	_ammo.size = Vector2(170, 64)
	_reserve.size = Vector2(140, 40)
	_wname.size = Vector2(360, 28)
	_feed.size = Vector2(360, 150)
	_enemies.position = Vector2((w - 320) * 0.5, 10)
	_enemies.size = Vector2(320, 34)
	_time.position = Vector2((w - 320) * 0.5, 42)
	_time.size = Vector2(320, 24)
	_notice.position = Vector2((w - 600) * 0.5, h * 0.5 + 96)
	_notice.size = Vector2(600, 30)
	_prompt.position = Vector2((w - 600) * 0.5, h * 0.5 + 44)
	_prompt.size = Vector2(600, 36)
	# 繃帶數量：放在生命值旁邊（觸控時由「繃帶」按鈕顯示）
	_bandage.visible = not touch_mode
	_bandage.position = _hp.position + Vector2(132, 22)
	_bandage.size = Vector2(220, 30)
	# 投擲物：放在繃帶上面一行（觸控時由「投擲」按鈕顯示）
	_nade.visible = not touch_mode
	_nade.position = _hp.position + Vector2(132, -6)
	_nade.size = Vector2(560, 26)
	# 手電筒狀態：放在武器名稱上方（觸控時由「燈」按鈕顯示）
	_torch.position = _wname.position + Vector2(0, -26)
	_torch.size = Vector2(360, 24)
	_sil.size = Vector2(360, 24)
	for i in _slots.size():
		_slots[i].visible = not touch_mode
		_slots[i].position = Vector2(w - 210, h * 0.5 - 86 + i * 32)
		_slots[i].size = Vector2(190, 30)


func _process(delta: float) -> void:
	if player == null:
		return
	var ws := player.weapons
	var d := ws.current_data()
	_hp.text = str(player.hp)
	_hp.add_theme_color_override("font_color", C_RED if player.hp <= 30 else C_MAIN)
	if d.melee:
		# 小刀不用子彈
		_ammo.text = "—"
		_ammo.add_theme_color_override("font_color", C_MAIN)
		_reserve.text = ""
	else:
		_ammo.text = str(ws.mags[ws.current])
		_ammo.add_theme_color_override("font_color",
			C_RED if ws.mags[ws.current] <= d.mag_size / 5 else C_MAIN)
		_reserve.text = "/ %d" % ws.reserves[ws.current]
	_wname.text = d.display_name
	_bandage.text = "繃帶 ×%d　[Q]" % player.bandages
	_bandage.add_theme_color_override("font_color", C_MAIN if player.bandages > 0 else C_DIM)
	var nade_text := ""
	for k in Grenade.ORDER:
		var item := "%s %d" % [Grenade.KINDS[k]["name"], player.grenade_count(k)]
		nade_text += ("【%s】" % item if k == player.grenade_sel else item) + "　"
	_nade.text = "投擲 [G]　%s[T] 切換" % nade_text
	_nade.visible = not touch_mode and player.grenade_total() > 0
	_torch.visible = not touch_mode and ws.has_torch()
	_torch.text = "手電筒　%s　[F]" % ("開" if ws.light_on else "關")
	_torch.add_theme_color_override("font_color", C_ACCENT if ws.light_on else C_DIM)
	# 消音管狀態：排在手電筒上面（這把槍沒有手電筒就補上它的位置）
	_sil.visible = not touch_mode and ws.has_silencer()
	_sil.text = "消音管　%s　[X]" % ("裝上" if ws.is_silenced() else "卸下")
	_sil.add_theme_color_override("font_color", C_ACCENT if ws.is_silenced() else C_DIM)
	_sil.position = _wname.position + Vector2(0, -52 if _torch.visible else -26)
	# 武器列只列出已擁有的武器；子彈打光的槍變暗
	var row := 0
	for i in _slots.size():
		_slots[i].visible = not touch_mode and ws.owned[i]
		if not ws.owned[i]:
			continue
		var wd := ws.data[i]
		_slots[i].text = "%s  [%d]" % [wd.display_name, i + 1]
		var slot_col := C_DIM
		if i == ws.current:
			slot_col = C_ACCENT
		elif not wd.melee and not ws.has_ammo(i):
			slot_col = Color(1.0, 0.35, 0.3, 0.5)
		_slots[i].add_theme_color_override("font_color", slot_col)
		_slots[i].position.y = size.y * 0.5 - 86 + row * 32
		row += 1
	_enemies.text = "剩餘敵人  %d / %d" % [game.enemies_alive, game.enemies_total]
	var secs := int(game.elapsed)
	_time.text = "%02d:%02d" % [secs / 60, secs % 60]
	# 飢餓造成懲罰時，在計時器旁提醒
	if player.max_hp < 100:
		_time.text += "　·　飢餓：生命上限 %d" % player.max_hp
		_time.add_theme_color_override("font_color", C_ACCENT)
	if player.night:
		# 夜裡提示玩家現在是藏在暗處還是已經被照亮
		_time.text += "　·　夜晚：%s" % ("暴露在光裡" if player.lit() else "藏在暗處")

	_hit_t = maxf(_hit_t - delta, 0.0)
	_flash = maxf(_flash - delta * 1.8, 0.0)
	_white = maxf(_white - delta, 0.0)
	for e in _dmg:
		e["t"] = float(e["t"]) - delta
	_dmg = _dmg.filter(func(e: Dictionary) -> bool: return float(e["t"]) > 0.0)

	# 處決提示：站在還沒發現你的敵人背後時出現
	var can_exec := game.state == Game.GS.PLAYING and player.execute_target() != null
	var can_climb := game.state == Game.GS.PLAYING and not can_exec and player.ladder_hint()
	_prompt.visible = (can_exec and not touch_mode) or can_climb
	_prompt.text = "按 E 處決" if can_exec else ("往前推搖桿爬上梯子" if touch_mode else "按住 W 爬上梯子")

	if player.bandaging:
		_notice.text = "包紮中…"
		_notice.modulate.a = 1.0
	elif _notice_t > 0.0:
		_notice_t -= delta
		_notice.modulate.a = clampf(_notice_t * 2.0, 0.0, 1.0)
	elif ws.reload_progress() >= 0.0:
		_notice.text = "換彈中…"
		_notice.modulate.a = 1.0
	elif game.state == Game.GS.PLAYING and not touch_mode \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# 瀏覽器按 Esc 會放開滑鼠，提示玩家點一下重新鎖定
		_notice.text = "點一下畫面以鎖定滑鼠"
		_notice.modulate.a = 1.0
	else:
		_notice.modulate.a = 0.0
	if _rotate != null:
		_rotate.visible = size.y > size.x * 1.1
	queue_redraw()


# ---------------------------------------------------------------- 訊息

func notify(text: String, t := 1.6) -> void:
	_notice.text = text
	_notice_t = t


## 右上角擊殺訊息
func add_feed(text: String, color := C_MAIN) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.add_child(l)
	if _feed.get_child_count() > 5:
		_feed.get_child(0).queue_free()
	var tw := l.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


func _on_hit(headshot: bool, killed: bool) -> void:
	_hit_t = 0.22
	_hit_head = headshot
	_hit_kill = killed


func _on_damaged(from_pos: Vector3) -> void:
	_flash = 1.0
	_dmg.append({"pos": from_pos, "t": 1.4})


## 被閃光彈閃到：越近、越正對著看，白得越久（最久約 3 秒）
func _on_blinded(strength: float) -> void:
	_white = maxf(_white, 0.6 + strength * 2.4)


## 目前畫面被閃白的程度（0~1）
func white_out() -> float:
	return clampf(_white / 0.9, 0.0, 1.0)


# ---------------------------------------------------------------- 繪製

func _draw() -> void:
	if player == null:
		return
	var w := size.x
	var h := size.y
	var c := Vector2(w, h) * 0.5
	var ws := player.weapons
	var d := ws.current_data()
	var playing := game.state == Game.GS.PLAYING

	# 受傷紅暈 / 低血量警示
	var red := _flash * 0.22
	if player.hp <= 30 and player.alive:
		red = maxf(red, 0.07 + 0.04 * sin(Time.get_ticks_msec() * 0.006))
	if red > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.7, 0.0, 0.0, red))

	# 狙擊鏡
	if ws.scoped:
		var side := h * 1.02
		var r := Rect2(c - Vector2(side, side) * 0.5, Vector2(side, side))
		draw_texture_rect(_scope_tex, r, false)
		if r.position.x > 0.0:
			draw_rect(Rect2(0, 0, r.position.x + 1.0, h), Color.BLACK)
			draw_rect(Rect2(r.end.x - 1.0, 0, w - r.end.x + 1.0, h), Color.BLACK)
		var rad := side * 0.47
		draw_line(c - Vector2(rad, 0), c + Vector2(rad, 0), Color(0, 0, 0, 0.85), 1.5)
		draw_line(c - Vector2(0, rad), c + Vector2(0, rad), Color(0, 0, 0, 0.85), 1.5)
		draw_line(c - Vector2(rad, 0), c - Vector2(rad * 0.25, 0), Color.BLACK, 5.0)
		draw_line(c + Vector2(rad * 0.25, 0), c + Vector2(rad, 0), Color.BLACK, 5.0)
		draw_line(c + Vector2(0, rad * 0.25), c + Vector2(0, rad), Color.BLACK, 5.0)
	elif playing and player.alive and player.busy():
		pass
	elif playing and player.alive and d.scope_fov <= 0.0:
		# 動態準星：間距 = 目前散佈角度換算成的螢幕像素
		var gap := tan(deg_to_rad(ws.current_spread())) / tan(deg_to_rad(player.cam.fov * 0.5)) * h * 0.5 + 3.0
		var length := 9.0
		for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var v: Vector2 = dir
			var a := c + v * gap
			var b := c + v * (gap + length)
			draw_line(a - v, b + v, Color(0, 0, 0, 0.7), 4.0)
			draw_line(a, b, C_CROSS, 2.0)
		draw_rect(Rect2(c - Vector2(1, 1), Vector2(2, 2)), C_CROSS)
	elif playing and player.alive:
		# 狙擊槍未開鏡：只給一個小點
		draw_circle(c, 2.0, Color(1, 1, 1, 0.5))

	# 命中標記
	if _hit_t > 0.0:
		var col := Color(1, 1, 1, _hit_t / 0.22)
		if _hit_kill:
			col = Color(1.0, 0.2, 0.15, _hit_t / 0.22)
		elif _hit_head:
			col = Color(1.0, 0.8, 0.2, _hit_t / 0.22)
		var grow := (0.22 - _hit_t) * 20.0
		for dir in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var v2: Vector2 = dir
			draw_line(c + v2 * (7.0 + grow), c + v2 * (15.0 + grow), col, 2.5 if _hit_kill else 2.0)

	# 受擊方向指示
	for e in _dmg:
		var src: Vector3 = e["pos"]
		var local := Basis(Vector3.UP, player.yaw).inverse() * (src - player.global_position)
		var ang := atan2(local.x, -local.z) - PI * 0.5
		var alpha := clampf(float(e["t"]), 0.0, 1.0) * 0.85
		draw_arc(c, 120.0, ang - 0.32, ang + 0.32, 14, Color(1.0, 0.15, 0.1, alpha), 7.0)

	# 換彈／包紮進度條
	var prog := ws.reload_progress()
	if player.bandaging:
		prog = player.bandage_progress()
	if prog >= 0.0 and playing:
		var bw := 150.0
		var bp := Vector2(c.x - bw * 0.5, c.y + 78.0)
		draw_rect(Rect2(bp, Vector2(bw, 6)), Color(0, 0, 0, 0.55))
		draw_rect(Rect2(bp, Vector2(bw * prog, 6)), C_ACCENT)

	# 血量十字
	var hp_col := C_RED if player.hp <= 30 else C_MAIN
	var hp_pos := _hp.position + Vector2(-34, 22)
	# 深色底邊，在淺色的沙地上才看得清楚
	draw_rect(Rect2(hp_pos + Vector2(6, -2), Vector2(12, 28)), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(hp_pos + Vector2(-2, 6), Vector2(28, 12)), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(hp_pos + Vector2(8, 0), Vector2(8, 24)), hp_col)
	draw_rect(Rect2(hp_pos + Vector2(0, 8), Vector2(24, 8)), hp_col)

	_draw_grenade_warnings(c)
	_draw_radar()

	# 閃光彈：整個畫面閃白，慢慢恢復
	if _white > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, white_out()))


## 附近有還沒爆的手榴彈：在它的方向畫一個閃爍的警告標記，越近越大
func _draw_grenade_warnings(c: Vector2) -> void:
	if not player.alive:
		return
	var font := get_theme_default_font()
	var inv := Basis(Vector3.UP, player.yaw).inverse()
	var danger := false
	for g in Grenade.live:
		if not is_instance_valid(g) or g.kind != "frag":
			continue
		var d := g.global_position.distance_to(player.global_position)
		if d > 13.0:
			continue
		danger = danger or d < float(Grenade.KINDS["frag"]["radius"])
		var local := inv * (g.global_position - player.global_position)
		var dir := Vector2(local.x, local.z)
		dir = dir.normalized() if dir.length() > 0.3 else Vector2.UP
		var p := c + dir * 150.0
		var blink := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.02)
		var r := lerpf(20.0, 11.0, clampf(d / 13.0, 0.0, 1.0))
		draw_circle(p, r + 3.0, Color(0, 0, 0, 0.55))
		draw_circle(p, r, Color(1.0, 0.3, 0.1, blink))
		draw_string(font, p + Vector2(-r, r * 0.42), "!", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 1.3), Color.WHITE)
	if danger:
		var text := "手榴彈！快離開"
		var pos := Vector2(c.x - 200.0, c.y - 96.0)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 400.0, 26, 6, Color(0, 0, 0, 0.85))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 400.0, 26, C_RED)


func _draw_radar() -> void:
	var r := 74.0
	var c := Vector2(20 + r, 20 + r)
	draw_circle(c, r, Color(0.05, 0.07, 0.05, 0.5))
	draw_arc(c, r, 0.0, TAU, 40, Color(0.75, 0.8, 0.65, 0.55), 2.0)
	draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(1, 1, 1, 0.08), 1.0)
	draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(1, 1, 1, 0.08), 1.0)
	var inv := Basis(Vector3.UP, player.yaw).inverse()
	var scale_px := r / 38.0
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or not e.radar_visible():
			continue
		var local := inv * (e.global_position - player.global_position)
		var p := Vector2(local.x, local.z) * scale_px
		if p.length() > r - 5.0:
			p = p.normalized() * (r - 5.0)
		draw_circle(c + p, 4.0, C_RED)
	# 裝甲車：紫色方塊（一直顯示，車上的人都死了或下車了才消失）
	for n3 in get_tree().get_nodes_in_group("vehicles"):
		var car := n3 as ArmoredCar
		if car == null or not car.is_threat():
			continue
		var cl := inv * (car.global_position - player.global_position)
		var cp := Vector2(cl.x, cl.z) * scale_px
		if cp.length() > r - 7.0:
			cp = cp.normalized() * (r - 7.0)
		draw_rect(Rect2(c + cp - Vector2(5.5, 5.5), Vector2(11, 11)), Color(0.78, 0.45, 0.95))
	# 突襲的直升機：黃色菱形
	for n2 in get_tree().get_nodes_in_group("heli"):
		var heli := n2 as Node3D
		var hl := inv * (heli.global_position - player.global_position)
		var hp := Vector2(hl.x, hl.z) * scale_px
		if hp.length() > r - 6.0:
			hp = hp.normalized() * (r - 6.0)
		var q := c + hp
		draw_colored_polygon(PackedVector2Array([q + Vector2(0, -7), q + Vector2(6, 0), q + Vector2(0, 7), q + Vector2(-6, 0)]),
			C_ACCENT)
	# 玩家箭頭
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(6, 6), c + Vector2(-6, 6)]), C_MAIN)


func _make_scope_texture() -> ImageTexture:
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var dx := (x + 0.5) / n - 0.5
			var dy := (y + 0.5) / n - 0.5
			var r := sqrt(dx * dx + dy * dy)
			var a := clampf((r - 0.455) / 0.012, 0.0, 1.0)
			# 鏡內邊緣的暗角
			var vig := clampf((r - 0.3) / 0.16, 0.0, 1.0) * 0.45
			img.set_pixel(x, y, Color(0, 0, 0, maxf(a, vig)))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- 選單

func build_menu(parent: Control) -> void:
	_menu = Control.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(_menu)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.05, 0.74)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(center)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 18)
	center.add_child(col)

	_menu_title = Label.new()
	_menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_title.add_theme_font_size_override("font_size", 58)
	_menu_title.add_theme_color_override("font_color", C_ACCENT)
	col.add_child(_menu_title)
	_menu_body = Label.new()
	_menu_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_body.add_theme_font_size_override("font_size", 20)
	_menu_body.add_theme_color_override("font_color", C_MAIN)
	col.add_child(_menu_body)
	_menu_buttons = VBoxContainer.new()
	_menu_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu_buttons.add_theme_constant_override("separation", 12)
	col.add_child(_menu_buttons)
	_menu.visible = false

	# 手機直拿時蓋住畫面，提示玩家橫放
	_rotate = ColorRect.new()
	_rotate.color = Color(0.03, 0.04, 0.05, 0.94)
	_rotate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rotate.mouse_filter = Control.MOUSE_FILTER_STOP
	_rotate.visible = false
	parent.add_child(_rotate)
	var hint := Label.new()
	hint.text = "請將手機橫放遊玩"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 64)
	hint.add_theme_color_override("font_color", C_ACCENT)
	hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rotate.add_child(hint)


func _clear_buttons() -> void:
	for ch in _menu_buttons.get_children():
		_menu_buttons.remove_child(ch)
		ch.queue_free()


func _button(text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 58)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(cb)
	var holder := CenterContainer.new()
	holder.add_child(b)
	_menu_buttons.add_child(holder)


func hide_menu() -> void:
	_menu.visible = false


func show_start() -> void:
	var cfg := game.cfg
	var debug: bool = cfg["debug"]
	_menu_title.text = str(cfg["name"]) if debug else "進攻　%s" % cfg["name"]
	_menu_title.add_theme_color_override("font_color", C_ACCENT)
	var lines := "%s\n" % cfg["desc"]
	if debug:
		lines += "\n"
	else:
		lines += "目標：殲滅全部 %d 名守軍。戰死的話，整個戰役會從頭開始。\n" % game.enemies_total
		lines += "你的狀態　%s\n\n" % cfg["hunger"]
	if touch_mode:
		lines += "左側搖桿：移動（輕推＝靜步，推到底＝跑步）　　右側滑動：瞄準\n"
		lines += "射擊鍵有兩顆：右下那顆可按住拖曳壓槍，搖桿上方那顆給左手開槍\n"
		lines += "下方按鈕：切換武器　　狙擊槍請按「開鏡」再射擊　　「燈」開關手電筒\n"
		lines += "「繃帶」包紮回復生命　　摸到敵人背後會出現「處決」按鈕\n"
		lines += "「投擲」朝準星方向丟出投擲物　　「換」切換手榴彈／閃光彈／煙霧彈\n"
		if _any_silencer():
			lines += "「消音」裝卸消音管：裝上後槍聲傳不遠，不容易被發現\n"
	else:
		lines += "WASD 移動　　滑鼠 瞄準　　左鍵 射擊　　右鍵 狙擊鏡　　R 換彈\n"
		lines += "1–5／滾輪 切換武器（5 小刀）　　空白鍵 跳躍　　Ctrl 蹲下　　Shift 靜步\n"
		lines += "Q 繃帶（包紮 2.5 秒，生命 +%d）　　E 從背後處決　　F 手電筒　　Esc 暫停\n" % Player.BANDAGE_HEAL
		lines += "G 丟投擲物　　T 切換手榴彈／閃光彈／煙霧彈（這一場帶了 %d 個）\n" % player.grenade_total()
		if _any_silencer():
			lines += "X 裝卸消音管（步槍、手槍）：裝上後槍聲傳不遠，不容易被發現\n"
	lines += "\n跑步聲和槍聲會引來敵人；靜步或蹲著走才不會被聽見。\n"
	lines += "趁敵人還沒發現，摸到他背後就能處決。子彈打光只剩小刀。\n"
	lines += "打傷手臂會讓敵人掉槍、打傷腿會讓他倒地不起，要等他用繃帶包紮才會恢復。\n"
	lines += "屍體會留在原地：巡邏的守軍看到會過來搜索。"
	if player.night:
		lines += "\n\n【夜戰】黑暗中敵人看不遠，但開手電筒、開槍或站在燈下都會暴露你的位置。\n"
		lines += "有些守軍打著手電筒巡邏：被光束掃到就等於被看見。"
		if not _any_torch():
			lines += "\n你的槍沒有裝手電筒（軍械庫可以加裝）。"
	if bool(cfg.get("big", false)):
		lines += "\n\n【大國】這張地圖比一般邦國大得多，守軍也多。少數守軍會丟手榴彈逼你離開掩體。"
	if int(cfg.get("cars", 0)) > 0:
		lines += "\n\n【裝甲車】%d 輛裝甲車繞著大廈巡邏，車頂的機槍手看到你就會掃射；車身打不穿。\n" % int(cfg["cars"])
		lines += "打爆 %d 個輪胎，或從擋風窗擊斃駕駛，車才會停——車一停，裡面的人就會下車。機槍手要打頭（防盾擋住了身體）。" % ArmoredCar.TIRES_TO_STOP
	if int(cfg.get("hp", 100)) < int(cfg.get("max_hp", 100)):
		lines += "\n\n你帶著傷上場：生命 %d / %d。" % [player.hp, player.max_hp]
	_menu_body.text = lines
	_clear_buttons()
	_button("開始戰鬥", game.start_game)
	_menu.visible = true


func _any_silencer() -> bool:
	for has in player.weapons.silencers:
		if has:
			return true
	return false


func _any_torch() -> bool:
	for has in player.weapons.lights:
		if has:
			return true
	return false


func show_pause() -> void:
	_menu_title.text = "暫停"
	_menu_title.add_theme_color_override("font_color", C_ACCENT)
	_clear_buttons()
	_button("繼續", game.toggle_pause)
	if bool(game.cfg["debug"]):
		_menu_body.text = ""
		_button("重新開始", game.restart)
	else:
		_menu_body.text = "撤退會回到世界地圖：沒有獎勵，已消耗的糧食與子彈不會退還。"
		_button("撤退", game.retreat)
	# 靈敏度滑桿
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var lab := Label.new()
	lab.add_theme_font_size_override("font_size", 20)
	lab.text = "靈敏度 %.2f" % game.sensitivity
	lab.custom_minimum_size = Vector2(130, 0)
	row.add_child(lab)
	var sl := HSlider.new()
	sl.min_value = 0.3
	sl.max_value = 3.0
	sl.step = 0.05
	sl.value = game.sensitivity
	sl.custom_minimum_size = Vector2(260, 36)
	sl.focus_mode = Control.FOCUS_NONE
	sl.value_changed.connect(func(v: float) -> void:
		game.set_sensitivity(v)
		lab.text = "靈敏度 %.2f" % v)
	row.add_child(sl)
	_menu_buttons.add_child(row)
	_menu.visible = true


## 結算畫面。result 是戰役系統回傳的結算明細（靶場測試時是空的）。
func show_end(win: bool, result: Dictionary = {}) -> void:
	_menu_title.add_theme_color_override("font_color", C_ACCENT if win else C_RED)
	var ws := player.weapons
	var acc := 0.0
	if ws.shots_total > 0:
		acc = 100.0 * ws.hits_total / ws.shots_total
	var secs := int(game.elapsed)
	var body := "擊殺 %d / %d　　爆頭擊殺 %d\n" % [game.kills, game.enemies_total, game.headshot_kills]
	body += "命中率 %.0f%%　　用時 %02d:%02d　　剩餘生命 %d" % [acc, secs / 60, secs % 60, player.hp]
	_clear_buttons()
	if result.is_empty():
		_menu_title.text = "任務完成" if win else "任務失敗"
		_button("再玩一次", game.restart)
	elif win:
		var lair := bool(result.get("lair", false))
		_menu_title.text = ("已摧毀巢穴　%s" if lair else "已佔領　%s") % result["name"]
		body += "\n\n%s %d　＋　擊殺 %d　＋　爆頭 %d　＝　金幣 +%d" % ["討伐獎勵" if lair else "佔領獎勵",
			result["base"], result["kill_bonus"], result["head_bonus"], result["total"]]
		body += "\n繳獲糧食：飽食度 +%d（目前 %d）　　持有金幣 %d" % [
			result["loot"], result["satiety"], result["gold"]]
		if lair:
			var gun := str(result.get("gun", ""))
			if gun != "":
				body += "\n\n在軍團的軍械庫裡找到一把新槍：%s（已經換上，可以在軍械庫換回來）" % WeaponData.MODELS[gun]["name"]
			elif int(result.get("gun_gold", 0)) > 0:
				body += "\n\n軍械庫裡的槍你都有了，把它們賣掉換了金幣 +%d" % int(result["gun_gold"])
			else:
				body += "\n\n軍械庫裡沒找到用得上的槍。"
			if bool(result.get("legion_alive", true)):
				body += "\n荒野軍團的仇恨值升到 %d / %d，還剩 %d 個巢穴——之後攻打其他邦國時，更容易被裝甲車突襲。" % [
					int(result["hatred"]), Campaign.HATRED_MAX, int(result["lairs_left"])]
			else:
				body += "\n三個巢穴全數摧毀，荒野軍團就此瓦解，再也不會有裝甲車突襲。"
		if bool(result["victory"]):
			body += "\n\n最後一座糧倉也落入灰穗邦手中。"
		_button("返回世界地圖", game.to_map)
	else:
		_menu_title.text = "你戰死了"
		body += "\n\n你倒在 %s。這次戰役佔領了 %d 個邦國、擊殺 %d 人。" % [
			result["name"], result["conquered"], int(result["kills"]) + game.kills]
		body += "\n灰穗邦失去了最後的傭兵——金幣、槍枝與領土全部歸零。"
		_button("重新開始戰役", game.to_map)
	_menu_body.text = body
	_menu.visible = true
