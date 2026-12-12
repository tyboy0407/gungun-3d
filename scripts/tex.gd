@tool
class_name Tex
extends RefCounted
## 程式化貼圖與材質工廠：灰泥牆、磚牆、水泥、沙地、木箱、貨櫃……全部用雜訊算出來，
## 色調刻意壓低飽和度，營造寫實軍事風格。之後想換成正式貼圖，只要改 mat() 回傳的材質即可。

const S := 256

static var _mats: Dictionary = {}
static var _texs: Dictionary = {}
static var _noise: Dictionary = {}


static func _n(key: String, noise_seed: int, freq: float) -> PackedByteArray:
	if _noise.has(key):
		return _noise[key]
	var n := FastNoiseLite.new()
	n.seed = noise_seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 3
	var img: Image = n.get_seamless_image(S, S)
	img.convert(Image.FORMAT_L8)
	var d := img.get_data()
	_noise[key] = d
	return d


static func _make(fn: Callable) -> ImageTexture:
	var data := PackedByteArray()
	data.resize(S * S * 3)
	var i := 0
	for y in S:
		for x in S:
			var c: Color = fn.call(x, y)
			data[i] = clampi(int(c.r * 255.0), 0, 255)
			data[i + 1] = clampi(int(c.g * 255.0), 0, 255)
			data[i + 2] = clampi(int(c.b * 255.0), 0, 255)
			i += 3
	var img := Image.create_from_data(S, S, false, Image.FORMAT_RGB8, data)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _texture(kind: String, base: Color) -> ImageTexture:
	var key := "%s_%s" % [kind, base.to_html(false)]
	if _texs.has(key):
		return _texs[key]
	var a := _n("a", 11, 0.012)
	var b := _n("b", 23, 0.045)
	var c := _n("c", 37, 0.16)
	var fn: Callable
	match kind:
		"plaster":
			fn = func(x: int, y: int) -> Color:
				var i := y * S + x
				var v := 0.78 + 0.26 * (a[i] / 255.0) + 0.14 * (b[i] / 255.0) + 0.08 * (c[i] / 255.0 - 0.5)
				return Color(base.r * v, base.g * v, base.b * v)
		"brick":
			fn = func(x: int, y: int) -> Color:
				var i := y * S + x
				var row := y >> 5
				var ox := (x + (row & 1) * 32) & 255
				var lx := ox & 63
				var ly := y & 31
				var n := c[i] / 255.0
				if lx < 3 or ly < 3:
					var mv := 0.9 + 0.16 * n
					return Color(0.62 * mv, 0.57 * mv, 0.48 * mv)
				var bx := ox >> 6
				var h := float((bx * 97 + row * 57 + bx * row * 31) % 13) / 12.0
				var v := 0.74 + 0.24 * h + 0.14 * (b[i] / 255.0) + 0.1 * (n - 0.5)
				return Color(base.r * v, base.g * v, base.b * v)
		"concrete":
			fn = func(x: int, y: int) -> Color:
				var i := y * S + x
				var v := 0.8 + 0.22 * (a[i] / 255.0) + 0.1 * (b[i] / 255.0) + 0.1 * (c[i] / 255.0 - 0.5)
				if (x & 127) < 2 or (y & 127) < 2:
					v *= 0.7
				return Color(base.r * v, base.g * v, base.b * v)
		"paving":
			fn = func(x: int, y: int) -> Color:
				var i := y * S + x
				var lx := x & 63
				var ly := y & 63
				if lx < 2 or ly < 2:
					return Color(base.r * 0.5, base.g * 0.5, base.b * 0.5)
				var tx := x >> 6
				var ty := y >> 6
				var h := float((tx * 53 + ty * 91 + tx * ty * 17) % 7) / 6.0
				var v := 0.8 + 0.16 * h + 0.14 * (b[i] / 255.0) + 0.08 * (c[i] / 255.0 - 0.5)
				return Color(base.r * v, base.g * v, base.b * v)
		"sand":
			fn = func(x: int, y: int) -> Color:
				var i := y * S + x
				var grain := c[i] / 255.0
				var v := 0.8 + 0.22 * (a[i] / 255.0) + 0.12 * (b[i] / 255.0)
				if grain > 0.74:
					v *= 0.88
				return Color(base.r * v, base.g * v, base.b * v)
		"crate":
			fn = func(x: int, y: int) -> Color:
				var grain := b[(y >> 2) * S + ((x * 3) & 255)] / 255.0
				var edge := mini(mini(x, 255 - x), mini(y, 255 - y))
				var v := 0.8 + 0.26 * grain
				if edge < 26 or absi(x - y) < 15:
					var fv := v * (0.9 if edge >= 3 else 0.55)
					if edge >= 24 and edge < 26:
						fv *= 0.6
					return Color(0.47 * fv, 0.34 * fv, 0.19 * fv)
				var px := x - 26
				if px % 34 < 2:
					return Color(0.2, 0.14, 0.08)
				var plank := int(px / 34.0)
				v *= 0.9 + 0.07 * float((plank * 5) % 3)
				return Color(base.r * v, base.g * v, base.b * v)
		"corrug":
			fn = func(x: int, y: int) -> Color:
				var i := y * S + x
				var ridge := 0.8 + 0.2 * sin(float(x & 31) / 32.0 * TAU)
				var v := ridge * (0.88 + 0.16 * (b[i] / 255.0))
				var rust := clampf((a[i] / 255.0 - 0.6) * 5.0, 0.0, 1.0) * (0.45 + 0.55 * (c[i] / 255.0))
				var col := Color(base.r * v, base.g * v, base.b * v)
				return col.lerp(Color(0.36 * ridge, 0.21 * ridge, 0.13 * ridge), rust * 0.8)
		"sandbag":
			fn = func(x: int, y: int) -> Color:
				var i := y * S + x
				var row := y >> 5
				var ox := (x + (row & 1) * 32) & 255
				var u := (float(ox & 63) - 31.5) / 31.5
				var w := (float(y & 31) - 15.5) / 15.5
				var shade := 1.0 - 0.5 * pow(maxf(absf(u), absf(w)), 3.0)
				var v := shade * (0.84 + 0.2 * (c[i] / 255.0))
				return Color(base.r * v, base.g * v, base.b * v)
		_:
			# "planks"：橫向木板
			fn = func(x: int, y: int) -> Color:
				var ly := y & 31
				if ly < 2:
					return Color(base.r * 0.4, base.g * 0.4, base.b * 0.4)
				var board := y >> 5
				var grain := b[((y * 3) & 255) * S + (x >> 2)] / 255.0
				var v := 0.78 + 0.26 * grain + 0.08 * float((board * 7) % 3)
				return Color(base.r * v, base.g * v, base.b * v)
	var t := _make(fn)
	_texs[key] = t
	return t


## 依名稱取得（並快取）場景材質
static func mat(name: String) -> StandardMaterial3D:
	if _mats.has(name):
		return _mats[name]
	var m := StandardMaterial3D.new()
	m.roughness = 0.93
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var tri := 0.25
	match name:
		"plaster_a":
			m.albedo_texture = _texture("plaster", Color(0.70, 0.58, 0.40))
			tri = 0.22
		"plaster_b":
			m.albedo_texture = _texture("plaster", Color(0.74, 0.68, 0.56))
			tri = 0.22
		"plaster_c":
			m.albedo_texture = _texture("plaster", Color(0.64, 0.46, 0.34))
			tri = 0.22
		"brick":
			m.albedo_texture = _texture("brick", Color(0.60, 0.45, 0.32))
			tri = 0.5
		"concrete":
			m.albedo_texture = _texture("concrete", Color(0.52, 0.51, 0.48))
			tri = 0.25
		"paving":
			m.albedo_texture = _texture("paving", Color(0.54, 0.50, 0.43))
			tri = 0.5
		"sand":
			m.albedo_texture = _texture("sand", Color(0.66, 0.56, 0.39))
			tri = 0.18
		"container_blue":
			m.albedo_texture = _texture("corrug", Color(0.2, 0.33, 0.46))
			tri = 0.5
			m.roughness = 0.65
			m.metallic = 0.25
		"container_red":
			m.albedo_texture = _texture("corrug", Color(0.5, 0.21, 0.16))
			tri = 0.5
			m.roughness = 0.65
			m.metallic = 0.25
		"container_green":
			m.albedo_texture = _texture("corrug", Color(0.25, 0.36, 0.27))
			tri = 0.5
			m.roughness = 0.65
			m.metallic = 0.25
		"roof":
			m.albedo_texture = _texture("corrug", Color(0.42, 0.38, 0.35))
			tri = 1.0
			m.roughness = 0.7
		"sandbag":
			m.albedo_texture = _texture("sandbag", Color(0.66, 0.58, 0.42))
			tri = 0.9
		"wood_dark":
			m.albedo_texture = _texture("planks", Color(0.4, 0.29, 0.18))
			tri = 0.5
		"metal_dark":
			m.albedo_color = Color(0.17, 0.18, 0.19)
			m.metallic = 0.6
			m.roughness = 0.5
		"barrel_red":
			m.albedo_color = Color(0.5, 0.16, 0.12)
			m.metallic = 0.3
			m.roughness = 0.6
		"barrel_blue":
			m.albedo_color = Color(0.16, 0.27, 0.4)
			m.metallic = 0.3
			m.roughness = 0.6
		"olive":
			m.albedo_color = Color(0.29, 0.32, 0.22)
			m.roughness = 0.8
		"canvas":
			m.albedo_color = Color(0.36, 0.37, 0.28)
			m.roughness = 1.0
		"rubber":
			m.albedo_color = Color(0.07, 0.07, 0.07)
			m.roughness = 0.95
		"glass":
			m.albedo_color = Color(0.1, 0.14, 0.17)
			m.metallic = 0.5
			m.roughness = 0.15
		"window":
			m.albedo_color = Color(0.09, 0.09, 0.1)
			m.roughness = 0.4
		"cloth_red":
			m.albedo_color = Color(0.55, 0.2, 0.15)
			m.roughness = 1.0
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"cloth_blue":
			m.albedo_color = Color(0.22, 0.33, 0.46)
			m.roughness = 1.0
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"water":
			m.albedo_color = Color(0.12, 0.22, 0.24)
			m.roughness = 0.08
			m.metallic = 0.4
		# ---- 廢墟城鎮 / 農莊用 ----
		"asphalt":
			m.albedo_texture = _texture("sand", Color(0.25, 0.25, 0.26))
			tri = 0.3
		"plaster_d":
			m.albedo_texture = _texture("plaster", Color(0.56, 0.55, 0.52))
			tri = 0.22
		"plaster_e":
			m.albedo_texture = _texture("plaster", Color(0.5, 0.42, 0.36))
			tri = 0.22
		"grass_dry":
			m.albedo_texture = _texture("sand", Color(0.52, 0.47, 0.27))
			tri = 0.18
		"dirt":
			m.albedo_texture = _texture("sand", Color(0.45, 0.35, 0.24))
			tri = 0.2
		"wheat":
			m.albedo_texture = _texture("plaster", Color(0.74, 0.6, 0.26))
			tri = 0.6
			m.roughness = 1.0
		"hay":
			m.albedo_texture = _texture("plaster", Color(0.78, 0.63, 0.3))
			tri = 0.7
			m.roughness = 1.0
		"sack":
			m.albedo_texture = _texture("sandbag", Color(0.74, 0.69, 0.55))
			tri = 0.9
		"barn_red":
			m.albedo_texture = _texture("planks", Color(0.52, 0.2, 0.15))
			tri = 0.4
		"rust":
			m.albedo_texture = _texture("corrug", Color(0.44, 0.28, 0.18))
			tri = 0.5
			m.roughness = 0.8
		"silo":
			m.albedo_texture = _texture("corrug", Color(0.6, 0.62, 0.62))
			tri = 0.6
			m.roughness = 0.55
			m.metallic = 0.3
		"car_a":
			m.albedo_color = Color(0.42, 0.2, 0.15)
			m.metallic = 0.35
			m.roughness = 0.6
		"car_b":
			m.albedo_color = Color(0.24, 0.31, 0.36)
			m.metallic = 0.35
			m.roughness = 0.6
		"car_c":
			m.albedo_color = Color(0.5, 0.47, 0.4)
			m.metallic = 0.35
			m.roughness = 0.6
		"tree_dead":
			m.albedo_color = Color(0.2, 0.16, 0.12)
			m.roughness = 1.0
		# ---- 港口 / 枯林 / 礦場 / 工廠 / 軍事基地用 ----
		"rock":
			m.albedo_texture = _texture("plaster", Color(0.47, 0.44, 0.4))
			tri = 0.12
			m.roughness = 1.0
		"gravel":
			m.albedo_texture = _texture("sand", Color(0.5, 0.48, 0.44))
			tri = 0.22
		"forest_floor":
			m.albedo_texture = _texture("sand", Color(0.33, 0.29, 0.2))
			tri = 0.18
		"wood_light":
			m.albedo_texture = _texture("planks", Color(0.62, 0.48, 0.3))
			tri = 0.5
		"log":
			m.albedo_texture = _texture("planks", Color(0.36, 0.27, 0.18))
			tri = 0.8
		"sheet":
			m.albedo_texture = _texture("corrug", Color(0.5, 0.52, 0.5))
			tri = 0.5
			m.roughness = 0.7
		"hull":
			m.albedo_texture = _texture("concrete", Color(0.2, 0.23, 0.27))
			tri = 0.12
			m.roughness = 0.6
			m.metallic = 0.3
		"hull_red":
			m.albedo_color = Color(0.42, 0.14, 0.11)
			m.roughness = 0.7
		"white_paint":
			m.albedo_texture = _texture("plaster", Color(0.8, 0.8, 0.77))
			tri = 0.2
		"yellow_paint":
			m.albedo_color = Color(0.72, 0.56, 0.12)
			m.metallic = 0.3
			m.roughness = 0.6
		"machine":
			m.albedo_texture = _texture("concrete", Color(0.27, 0.36, 0.33))
			tri = 0.35
			m.metallic = 0.4
			m.roughness = 0.55
		"camo":
			m.albedo_texture = _texture("plaster", Color(0.3, 0.33, 0.22))
			tri = 0.5
			m.roughness = 1.0
		"rust_plain":
			m.albedo_color = Color(0.3, 0.2, 0.14)
			m.metallic = 0.3
			m.roughness = 0.8
		# ---- 大型地圖（廢墟都市 / 山城要塞）用 ----
		"ruin_a":
			m.albedo_texture = _texture("plaster", Color(0.46, 0.45, 0.43))
			tri = 0.2
		"ruin_b":
			m.albedo_texture = _texture("brick", Color(0.4, 0.33, 0.29))
			tri = 0.45
		"soot":
			m.albedo_texture = _texture("plaster", Color(0.24, 0.23, 0.22))
			tri = 0.2
			m.roughness = 1.0
		"ash":
			m.albedo_texture = _texture("sand", Color(0.33, 0.32, 0.31))
			tri = 0.2
		"castle":
			m.albedo_texture = _texture("brick", Color(0.55, 0.53, 0.49))
			tri = 0.3
			m.roughness = 1.0
		"castle_dark":
			m.albedo_texture = _texture("brick", Color(0.4, 0.39, 0.37))
			tri = 0.3
			m.roughness = 1.0
		"banner":
			m.albedo_color = Color(0.5, 0.12, 0.1)
			m.roughness = 1.0
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"glow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.92, 0.7)
		"fire":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.55, 0.15)
		_:
			m.albedo_color = Color(0.6, 0.6, 0.6)
	if m.albedo_texture != null:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(tri, tri, tri)
	_mats[name] = m
	return m


## 木箱材質：每個面都完整貼一張木箱貼圖（依箱子邊長換算）
static func crate_mat(size: float) -> StandardMaterial3D:
	var key := "crate_%.2f" % size
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.roughness = 0.85
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.albedo_texture = _texture("crate", Color(0.62, 0.47, 0.29))
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	var s := 1.0 / size
	m.uv1_scale = Vector3(s, s, s)
	m.uv1_offset = Vector3(0.5, 0.5, 0.5)
	_mats[key] = m
	return m
