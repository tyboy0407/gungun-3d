class_name UiKit
extends RefCounted
## 介面共用工具：字型主題、配色，以及世界地圖／戰鬥選單共用的面板與按鈕樣式。

const WEB_FONT_PATH := "res://fonts/ui_font.otf"

const C_MAIN := Color(0.93, 0.9, 0.78)
const C_DIM := Color(0.93, 0.9, 0.78, 0.55)
const C_ACCENT := Color(1.0, 0.72, 0.2)
const C_RED := Color(1.0, 0.32, 0.25)
const C_GREEN := Color(0.55, 0.8, 0.45)
const C_PANEL := Color(0.085, 0.078, 0.066, 0.94)
const C_PANEL_LINE := Color(0.5, 0.42, 0.28, 0.7)


## 介面字型。
## 網頁版讀不到系統字型，所以部署流程會放一個裁切過的中文字型到 res://fonts/ui_font.otf；
## 沒有那個檔案時（例如在本機直接執行）就用系統內建的中文字型。
static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	var font: Font = null
	if ResourceLoader.exists(WEB_FONT_PATH):
		font = load(WEB_FONT_PATH) as Font
	if font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray([
			"Microsoft JhengHei UI", "Microsoft JhengHei", "PingFang TC", "Noto Sans CJK TC",
			"Noto Sans TC", "Heiti TC", "sans-serif"])
		f.font_weight = 600
		font = f
	t.default_font = font

	# 按鈕
	t.set_stylebox("normal", "Button", _box(Color(0.2, 0.17, 0.12, 0.95), Color(0.62, 0.5, 0.3, 0.9)))
	t.set_stylebox("hover", "Button", _box(Color(0.3, 0.24, 0.14, 0.98), Color(1.0, 0.72, 0.2, 1.0)))
	t.set_stylebox("pressed", "Button", _box(Color(0.42, 0.31, 0.12, 1.0), Color(1.0, 0.8, 0.35, 1.0)))
	t.set_stylebox("disabled", "Button", _box(Color(0.13, 0.125, 0.115, 0.8), Color(0.3, 0.29, 0.26, 0.7)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", C_MAIN)
	t.set_color("font_hover_color", "Button", Color(1, 0.95, 0.8))
	t.set_color("font_pressed_color", "Button", Color(1, 1, 1))
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.53, 0.48, 0.8))
	t.set_color("font_color", "Label", C_MAIN)
	t.set_stylebox("panel", "PanelContainer", panel_box())
	return t


static func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(3)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func panel_box(margin := 18) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = C_PANEL
	s.border_color = C_PANEL_LINE
	s.set_border_width_all(2)
	s.set_corner_radius_all(4)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin
	s.content_margin_bottom = margin
	return s


static func label(text: String, font_size := 20, color := C_MAIN, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(text: String, cb: Callable, min_size := Vector2(220, 52), font_size := 22) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_size)
	b.pressed.connect(cb)
	return b


## 手機直拿時蓋住畫面的提示。回傳的節點要自己每幀更新 visible（見 portrait()）。
static func rotate_overlay(parent: Control) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0.03, 0.04, 0.05, 0.96)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	r.visible = false
	parent.add_child(r)
	var hint := Label.new()
	hint.text = "請將手機橫放遊玩"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 64)
	hint.add_theme_color_override("font_color", C_ACCENT)
	hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(hint)
	return r


static func portrait(size: Vector2) -> bool:
	return size.y > size.x * 1.1


## 手機瀏覽器：進入全螢幕並鎖定橫向（瀏覽器不支援時會被忽略，例如 iPhone 的 Safari）
static func enter_mobile_fullscreen() -> void:
	if not OS.has_feature("web"):
		return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	JavaScriptBridge.eval("""
		setTimeout(function () {
			try {
				if (screen.orientation && screen.orientation.lock) {
					screen.orientation.lock('landscape').catch(function () {});
				}
			} catch (e) {}
		}, 400);
	""", true)
