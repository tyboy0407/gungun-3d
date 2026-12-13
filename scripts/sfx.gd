extends Node
## 全域音效（Autoload：Sfx）。所有聲音都在啟動時以程式合成，不需要任何音檔。

const RATE := 22050

var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _next := 0
var _next3d := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 4242
	_streams["pistol"] = _shot(0.26, 24.0, 190.0, 0.55, 0.9)
	_streams["rifle"] = _shot(0.3, 19.0, 150.0, 0.42, 1.0)
	_streams["sniper"] = _shot(0.8, 6.5, 95.0, 0.2, 1.0)
	_streams["shotgun"] = _shot(0.6, 9.0, 75.0, 0.28, 0.8)
	# 裝了消音管的槍聲
	_streams["pistol_sil"] = _suppressed(0.16, 34.0, 0.2, 150.0)
	_streams["rifle_sil"] = _suppressed(0.2, 27.0, 0.16, 120.0)
	_streams["click"] = _click(0.045, 2600.0, 0.5)
	_streams["mag_out"] = _click(0.09, 900.0, 0.8)
	_streams["mag_in"] = _click(0.11, 1300.0, 1.0)
	_streams["bolt"] = _click(0.14, 1700.0, 0.9)
	_streams["pump"] = _pump()
	_streams["shell"] = _click(0.07, 1100.0, 0.7)
	_streams["draw"] = _click(0.12, 500.0, 0.5)
	_streams["step"] = _thump(0.09, 140.0, 0.35, 0.5)
	_streams["land"] = _thump(0.16, 90.0, 0.6, 0.6)
	_streams["hurt"] = _thump(0.22, 110.0, 0.9, 0.35)
	_streams["hit"] = _tone([1150.0], 0.05, 55.0, 0.5)
	_streams["headshot"] = _tone([1750.0, 2620.0], 0.2, 16.0, 0.55)
	_streams["kill"] = _tone([620.0, 930.0], 0.16, 20.0, 0.55)
	_streams["pickup"] = _tone([660.0, 990.0], 0.14, 18.0, 0.45)
	_streams["flesh"] = _thump(0.07, 220.0, 0.5, 0.8)
	_streams["swing"] = _whoosh(0.2, 0.35, 0.55)
	_streams["stab"] = _thump(0.16, 160.0, 0.95, 0.7)
	_streams["bandage"] = _whoosh(0.55, 0.12, 0.4)
	# 投擲物與直升機
	_streams["explosion"] = _shot(1.5, 3.0, 70.0, 0.1, 1.0)
	_streams["flashbang"] = _shot(0.5, 11.0, 260.0, 0.7, 1.0)
	_streams["ring"] = _tone([4300.0], 2.6, 1.3, 0.22)
	_streams["hiss"] = _whoosh(1.8, 0.55, 0.3)
	_streams["pin"] = _click(0.06, 3100.0, 0.55)
	_streams["bounce"] = _click(0.06, 620.0, 0.6)
	_streams["beep"] = _tone([2100.0], 0.07, 22.0, 0.4)
	_streams["heli"] = _rotor()
	_streams["engine"] = _engine()

	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for i in 10:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 14.0
		p3.max_distance = 110.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_pool3d.append(p3)


## 播放一般（非定位）音效
func play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if not _streams.has(sound):
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _streams[sound]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


## 在 3D 空間某個位置播放音效（例如敵人的槍聲）
func play_at(sound: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	if not _streams.has(sound):
		return
	var p := _pool3d[_next3d]
	_next3d = (_next3d + 1) % _pool3d.size()
	p.stream = _streams[sound]
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


## 取得合成好的音效（給需要自己控制播放器的東西用，例如直升機的引擎聲）
func stream(sound: String) -> AudioStream:
	return _streams.get(sound)


# ---------------------------------------------------------------- 合成

## 直升機旋翼：每秒 12 下的低頻拍擊聲加上引擎的嘶嘶聲，可以無縫循環
func _rotor() -> AudioStreamWAV:
	var dur := 1.0
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lpv := 0.0
	var hiss := 0.0
	for i in n:
		var t := float(i) / RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		var beat := fposmod(t * 12.0, 1.0)
		var env := exp(-beat * 7.0)
		lpv += (noise - lpv) * 0.08
		hiss += (noise - hiss) * 0.5
		var s := lpv * env * 4.0 + sin(TAU * 58.0 * t) * env * 0.5 + hiss * 0.1 + sin(TAU * 230.0 * t) * 0.05
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 26000.0))
	var w := _wav(data)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w



## 裝甲車的柴油引擎：每秒 22 下的低沉爆震加上一點機械雜音，可以無縫循環（音高會隨車速改變）
func _engine() -> AudioStreamWAV:
	var dur := 1.0
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lpv := 0.0
	for i in n:
		var t := float(i) / RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		var beat := fposmod(t * 22.0, 1.0)
		var env := exp(-beat * 4.5)
		lpv += (noise - lpv) * 0.05
		var s := sin(TAU * 44.0 * t) * 0.42 + sin(TAU * 88.0 * t) * 0.2 * env + lpv * env * 3.2 + sin(TAU * 132.0 * t) * 0.06
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 24000.0))
	var w := _wav(data)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w


func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


## 槍聲：低通雜訊的爆裂 + 開頭的尖銳「啪」 + 下滑的低頻「咚」
func _shot(dur: float, decay: float, thump: float, lp: float, crack: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lpv := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		lpv += (noise - lpv) * lp
		var s := lpv * exp(-t * decay) * 2.2
		s += noise * exp(-t * decay * 5.0) * crack * 0.7
		var f := thump * exp(-t * 14.0) + 35.0
		phase += TAU * f / RATE
		s += sin(phase) * exp(-t * decay * 0.9) * 0.9
		s = tanh(s * 1.4)
		data.encode_s16(i * 2, int(s * 30000.0))
	return _wav(data)


## 裝了消音管的槍聲：悶悶的「噗」一聲，加上槍機作動的金屬聲
func _suppressed(dur: float, decay: float, lp: float, thump: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp1 := 0.0
	var lp2 := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		# 兩段低通，把尖銳的爆音濾掉
		lp1 += (noise - lp1) * lp
		lp2 += (lp1 - lp2) * lp
		var s := lp2 * exp(-t * decay) * 6.0
		phase += TAU * (thump * exp(-t * 20.0) + 40.0) / RATE
		s += sin(phase) * exp(-t * decay * 1.2) * 0.45
		if t > 0.014:
			var tm := t - 0.014
			s += (noise * 0.3 + sin(TAU * 2300.0 * tm) * 0.25) * exp(-tm * 85.0) * 0.45
		s = tanh(s * 1.2)
		data.encode_s16(i * 2, int(s * 19000.0))
	return _wav(data)


## 金屬喀擦聲
func _click(dur: float, freq: float, gain: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lpv := 0.0
	for i in n:
		var t := float(i) / RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		lpv += (noise - lpv) * 0.6
		var env := exp(-t * 60.0)
		var s := (lpv * 0.8 + sin(TAU * freq * t) * 0.5) * env * gain
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 26000.0))
	return _wav(data)


## 散彈槍上膛：兩段式「喀—嚓」
func _pump() -> AudioStreamWAV:
	var dur := 0.34
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lpv := 0.0
	for i in n:
		var t := float(i) / RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		lpv += (noise - lpv) * 0.45
		var e1 := exp(-t * 38.0)
		var t2 := maxf(t - 0.17, 0.0)
		var e2 := exp(-t2 * 34.0) if t >= 0.17 else 0.0
		var s := lpv * (e1 + e2) * 1.1 + sin(TAU * 420.0 * t) * (e1 + e2) * 0.25
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 26000.0))
	return _wav(data)


## 咻一聲的氣流／布料摩擦聲（揮刀、包紮）
func _whoosh(dur: float, lp: float, gain: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lpv := 0.0
	for i in n:
		var k := float(i) / n
		var noise := _rng.randf_range(-1.0, 1.0)
		lpv += (noise - lpv) * lp * (0.5 + k)
		var env := sin(k * PI)
		var s := lpv * env * env * gain * 2.4
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 26000.0))
	return _wav(data)


## 悶響（腳步、受傷、落地）
func _thump(dur: float, freq: float, gain: float, noise_mix: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lpv := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		lpv += (noise - lpv) * 0.12
		phase += TAU * (freq * exp(-t * 9.0) + 30.0) / RATE
		var env := exp(-t * (4.5 / dur))
		var s := (sin(phase) * (1.0 - noise_mix) + lpv * 3.0 * noise_mix) * env * gain
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 28000.0))
	return _wav(data)


## 短促提示音（命中、爆頭、撿拾）
func _tone(freqs: Array, dur: float, decay: float, gain: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var count := freqs.size()
	for i in n:
		var t := float(i) / RATE
		var seg := mini(int(t / dur * count), count - 1)
		var f: float = freqs[seg]
		var local_t := t - float(seg) * dur / count
		var s := sin(TAU * f * t) * exp(-local_t * decay) * gain
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 26000.0))
	return _wav(data)
