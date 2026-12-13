class_name WeaponSystem
extends Node3D
## 武器系統（掛在玩家攝影機底下）：切槍、射擊、換彈、後座力、開鏡與第一人稱槍模動畫。

signal weapon_changed(index: int)
signal fired
signal hit_confirmed(headshot: bool, killed: bool)

enum St { READY, SWITCH_OUT, SWITCH_IN, RELOAD }

## 槍模縮小後貼近鏡頭擺放，視覺大小不變，但不會穿進牆裡
const VM_SCALE := 0.25
## 裝了消音管後，槍聲能被聽見的距離剩下幾成（步槍 34 公尺 → 約 7.5 公尺）
const SILENCED_NOISE := 0.22

var player: Player
var data: Array[WeaponData] = []
var mags: Array[int] = []
var reserves: Array[int] = []
## 這場戰鬥能不能用這把槍（戰役中要先在軍械庫買）
var owned: Array[bool] = []
var current := 1
## 小刀在 data 裡的位置
var knife_index := -1
var state: St = St.SWITCH_IN
var scoped := false
var active := true
## 手電筒：lights[i] 代表第 i 把槍有沒有裝；light_on 是玩家想不想開燈
var lights: Array[bool] = []
var light_on := false
## 消音管：silencers[i] 代表第 i 把槍有沒有（軍械庫購買）；silenced[i] 是現在有沒有裝在槍口上
var silencers: Array[bool] = []
var silenced: Array[bool] = []
var shots_total := 0
var hits_total := 0

var _models: Array[Node3D] = []
var _vm: Node3D
var _flash: MeshInstance3D
var _light: OmniLight3D
var _torch: SpotLight3D
var _lenses: Array[MeshInstance3D] = []
var _torch_was := false
var _timer := 0.0
var _reload_total := 1.0
var _reload_stage := 0
var _cooldown := 0.0
var _fire_lock := 0.0
var _buffer := 0.0
var _pending := -1
var _spray := 0.0
var _since_shot := 99.0
var _bloom := 0.0
var _want_rescope := false
var _lower := 1.0
var _kick_z := 0.0
var _kick_r := 0.0
var _sway := Vector2.ZERO
var _bob_t := 0.0
var _cycle_t := -1.0
var _cycle_snd := false
var _flash_t := 0.0
var _grab: Node3D
var _bandage_vm: Node3D
## 小刀揮擊動畫的時間；-1 代表沒有在揮
var _stab_t := -1.0
## 處決動畫
var _exec_t := -1.0
var _exec_total := 1.0
var _exec_prev := 0
## 換彈動作：開始換彈時彈匣是不是空的（空的才需要拉槍機）、動作做到哪裡為止、途中要播的聲音
var _reload_empty := false
var _reload_cut := 1.0
var _reload_events: Array = []
## 換彈動作目前的姿勢（每一幀往 ReloadAnim 給的目標值靠近，動作才會圓滑）
var _ra_pos := Vector3.ZERO
var _ra_rot := Vector3.ZERO
var _ra_hand := Vector3.ZERO
var _ra_mag := Vector3.ZERO
var _ra_bolt := 0.0
var _ra_reach := 0.0
var _ra_slide := 0.0
## 開槍時滑套／拉柄後退再復位
var _action_kick := 0.0
## 丟投擲物時槍暫時壓低的動畫時間；-1 代表沒有在丟
var _throw_t := -1.0
## 裝卸消音管的動作時間；-1 代表沒有在裝卸。動作做到一半才真的裝上／卸下。
var _sil_t := -1.0
var _sil_done := false


func _ready() -> void:
	data = Campaign.weapon_list(Campaign.in_battle())
	_vm = Node3D.new()
	_vm.name = "ViewModel"
	_vm.scale = Vector3.ONE * VM_SCALE
	add_child(_vm)
	for d in data:
		# 小刀隨身攜帶，不需要買
		var has := d.melee or Campaign.battle_owns(d.id)
		owned.append(has)
		if d.melee:
			knife_index = owned.size() - 1
		var total := Campaign.ammo_for(d)
		if total < 0:
			mags.append(d.mag_size)
			reserves.append(-1)
		elif has:
			var loaded := mini(d.mag_size, total)
			mags.append(loaded)
			reserves.append(total - loaded)
		else:
			mags.append(0)
			reserves.append(0)
		var m := GunBuilder.build(d.id, true, d.model)
		m.visible = false
		_vm.add_child(m)
		_models.append(m)
		# 手電筒是每把槍各自加裝的（軍械庫購買）
		var lit := has and not d.melee and Campaign.has_light(d.id)
		lights.append(lit)
		_lenses.append(GunBuilder.add_torch(m, d.id, true) if lit else null)
		# 消音管也是每把槍各自加裝；戰役裡買了就預設裝著（靶場測試預設卸下）
		var sil := has and not d.melee and Campaign.has_silencer(d.id)
		silencers.append(sil)
		silenced.append(sil and Campaign.in_battle())
		if sil:
			GunBuilder.add_silencer(m, d.id, true)
			GunBuilder.set_silencer(m, silenced[silenced.size() - 1])

	_flash = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.34, 0.34)
	_flash.mesh = q
	_flash.material_override = Fx.flash_material()
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	_vm.add_child(_flash)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.78, 0.45)
	_light.omni_range = 7.0
	_light.light_energy = 0.0
	_light.position = Vector3(0.1, -0.05, -0.6)
	add_child(_light)

	# 手電筒的光束：跟著視角走，從槍的位置（右下方）照出去，所以看得到影子
	_torch = SpotLight3D.new()
	_torch.light_color = Color(1.0, 0.96, 0.84)
	_torch.light_energy = 3.2
	_torch.spot_range = 34.0
	_torch.spot_angle = 25.0
	_torch.spot_angle_attenuation = 0.7
	_torch.spot_attenuation = 0.8
	# 手機上不算手電筒的影子，省一點效能
	_torch.shadow_enabled = not (OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"))
	_torch.position = Vector3(0.14, -0.13, -0.25)
	_torch.visible = false
	add_child(_torch)

	# 處決時壓制敵人的左手、包紮時的雙手（平常隱藏）
	_grab = GunBuilder.build("grab", true)
	_grab.visible = false
	_vm.add_child(_grab)
	_bandage_vm = GunBuilder.build("bandage", true)
	_bandage_vm.visible = false
	_vm.add_child(_bandage_vm)

	current = _first_usable()
	_begin_draw()


func current_data() -> WeaponData:
	return data[current]


func has_ammo(i: int) -> bool:
	return owned[i] and not data[i].melee and mags[i] + maxi(reserves[i], 0) > 0


## 開場與子彈打光時要拿哪一把：步槍優先，其次是其他還有子彈的槍，全都沒子彈就只剩小刀
func _first_usable(skip := -1) -> int:
	if skip != 1 and data.size() > 1 and has_ammo(1):
		return 1
	for i in data.size():
		if i != skip and has_ammo(i):
			return i
	return knife_index if knife_index >= 0 else 0


## 目前拿的槍有沒有裝手電筒
func has_torch() -> bool:
	return lights[current]


## 手電筒現在是不是亮著（包紮、處決時會暫時熄掉）
func torch_on() -> bool:
	return light_on and lights[current] and active and player.alive \
		and _exec_t < 0.0 and not player.bandaging


func toggle_light() -> void:
	if not lights[current]:
		return
	light_on = not light_on
	Sfx.play("click", -9.0, 1.5 if light_on else 1.2)


## 目前拿的槍有沒有消音管可以裝
func has_silencer() -> bool:
	return silencers[current]


## 目前拿的槍是不是裝著消音管
func is_silenced() -> bool:
	return silencers[current] and silenced[current]


## 裝上或卸下消音管：槍壓低轉一下，期間不能開槍
func toggle_silencer() -> void:
	if not silencers[current] or state != St.READY or _sil_t >= 0.0 or not _can_input():
		return
	_sil_t = 0.0
	_sil_done = false
	lock_fire(0.7)
	Sfx.play("click", -8.0, 0.8)


func _update_silencer(delta: float) -> void:
	if _sil_t < 0.0:
		return
	_sil_t += delta
	if not _sil_done and _sil_t >= 0.32:
		_sil_done = true
		silenced[current] = not silenced[current]
		GunBuilder.set_silencer(_models[current], silenced[current])
		Sfx.play("mag_in", -7.0, 1.5 if silenced[current] else 1.25)
	if _sil_t >= 0.65:
		_sil_t = -1.0


func _update_torch() -> void:
	var on := torch_on()
	_torch.visible = on
	if on != _torch_was or on:
		for i in _lenses.size():
			GunBuilder.set_torch_lens(_lenses[i], on and i == current)
	_torch_was = on


func set_active(on: bool) -> void:
	active = on
	if not on:
		_set_scope(false)
		_want_rescope = false
		_vm.visible = false


func lock_fire(t: float) -> void:
	_fire_lock = maxf(_fire_lock, t)


## 丟投擲物：槍往下壓一下、暫時不能開槍，換彈和開鏡會被打斷
func throw_anim() -> void:
	_set_scope(false)
	_want_rescope = false
	if state == St.RELOAD:
		state = St.READY
	_throw_t = 0.0
	lock_fire(0.55)


func _can_input() -> bool:
	return active and player.input_enabled and player.alive and not player.busy()


## 開始包紮或處決前：中斷換彈、切槍與開鏡
func interrupt() -> void:
	_set_scope(false)
	_want_rescope = false
	_buffer = 0.0
	_sil_t = -1.0
	if state == St.SWITCH_OUT:
		current = _pending
		for m in _models:
			m.visible = false
		_models[current].visible = true
	state = St.READY


## 處決動畫：暫時換成小刀，左手壓制、右手刺出，結束後換回原本的武器
func begin_execution(total: float) -> void:
	interrupt()
	_exec_prev = current
	_exec_t = 0.0
	_exec_total = total
	for m in _models:
		m.visible = false
	if knife_index >= 0:
		_models[knife_index].visible = true
	_grab.visible = true
	_lower = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not _can_input():
		return
	for i in data.size():
		if event.is_action_pressed("weapon_%d" % (i + 1)):
			switch_to(i)
			return
	if event.is_action_pressed("flashlight"):
		toggle_light()
	elif event.is_action_pressed("silencer"):
		toggle_silencer()
	elif event.is_action_pressed("weapon_next"):
		_cycle(1)
	elif event.is_action_pressed("weapon_prev"):
		_cycle(-1)


## 滾輪切槍：跳過還沒買的槍
func _cycle(step: int) -> void:
	var i := _target_index()
	for _k in data.size():
		i = (i + step + data.size()) % data.size()
		if owned[i]:
			switch_to(i)
			return


func _target_index() -> int:
	return _pending if state == St.SWITCH_OUT else current


func switch_to(i: int) -> void:
	if i < 0 or i >= data.size() or not owned[i]:
		return
	if i == _target_index():
		return
	_set_scope(false)
	_want_rescope = false
	_pending = i
	if state != St.SWITCH_OUT:
		state = St.SWITCH_OUT
		_timer = 0.12


func _begin_draw() -> void:
	for m in _models:
		m.visible = false
	_models[current].visible = true
	state = St.SWITCH_IN
	_timer = data[current].draw_time
	_lower = 1.0
	_cycle_t = -1.0
	_spray = 0.0
	_bloom = 0.0
	_buffer = 0.0
	_ra_pos = Vector3.ZERO
	_ra_rot = Vector3.ZERO
	_ra_hand = Vector3.ZERO
	_ra_mag = Vector3.ZERO
	_ra_bolt = 0.0
	_ra_reach = 0.0
	_ra_slide = 0.0
	_action_kick = 0.0
	_sil_t = -1.0
	Sfx.play("draw", -8.0)
	weapon_changed.emit(current)


## 目前的散佈角度（度）。準星的開合就是依這個數值畫的。
func current_spread() -> float:
	var d := data[current]
	var s := d.spread_base
	if d.scope_fov > 0.0 and scoped:
		s = d.scope_spread
	s += d.spread_move * clampf((player.speed_ratio() - 0.3) / 0.7, 0.0, 1.0)
	if not player.is_on_floor():
		s += d.spread_air
	s += _bloom
	if player.crouching:
		s *= 0.7
	return s


## 換彈進度 0~1；沒有在換彈時回傳 -1
func reload_progress() -> float:
	if state != St.RELOAD:
		return -1.0
	var d := data[current]
	if d.shell_reload:
		return float(mags[current]) / float(d.mag_size)
	return clampf(1.0 - _timer / _reload_total, 0.0, 1.0)


func start_reload() -> void:
	var d := data[current]
	if state != St.READY or mags[current] >= d.mag_size or reserves[current] == 0:
		return
	_set_scope(false)
	_want_rescope = false
	state = St.RELOAD
	_reload_stage = 0
	_reload_empty = mags[current] == 0
	if d.shell_reload:
		_timer = d.shell_time + 0.2
	else:
		# 彈匣裡還有子彈：膛內有彈，不用拉槍機，換得比較快
		_reload_cut = 1.0
		var total := d.reload_time
		if not _reload_empty and ReloadAnim.TACTICAL_CUT.has(d.id):
			_reload_cut = float(ReloadAnim.TACTICAL_CUT[d.id])
			total *= ReloadAnim.TACTICAL_TIME
		_timer = total
		_reload_total = total
		_reload_events = ReloadAnim.events(d.id)


## 換彈動作目前做到哪裡（0~1，對應 ReloadAnim 的軌道）
func _reload_p() -> float:
	return clampf(1.0 - _timer / _reload_total, 0.0, 1.0) * _reload_cut


## 撿到敵人掉的彈藥：每把持有的槍補少量子彈
func add_ammo() -> bool:
	var any := false
	for i in data.size():
		var d := data[i]
		if d.reserve < 0 or not owned[i]:
			continue
		if reserves[i] < d.reserve_max:
			reserves[i] = mini(reserves[i] + d.pickup_ammo, d.reserve_max)
			any = true
	return any


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_fire_lock = maxf(_fire_lock - delta, 0.0)
	_buffer = maxf(_buffer - delta, 0.0)
	_since_shot += delta
	var d := data[current]

	# 停火後，噴射軌跡與散佈逐漸恢復
	if _since_shot > d.spray_reset:
		_spray = maxf(_spray - 14.0 * delta, 0.0)
	_bloom = maxf(_bloom - d.spread_recover * delta, 0.0)

	if _can_input():
		_handle_input(d)
	_update_state(delta, d)
	_update_silencer(delta)
	_update_scope(delta, d)
	_update_viewmodel(delta, d)
	_update_torch()


func _handle_input(d: WeaponData) -> void:
	if Input.is_action_just_pressed("reload"):
		start_reload()

	if d.scope_fov > 0.0 and Input.is_action_just_pressed("aim") and state == St.READY:
		if scoped or _want_rescope:
			_set_scope(false)
			_want_rescope = false
		elif _cooldown <= 0.0:
			_set_scope(true)
		else:
			_want_rescope = true

	var trigger := false
	if d.auto:
		trigger = Input.is_action_pressed("fire")
	else:
		if Input.is_action_just_pressed("fire"):
			_buffer = 0.14
		trigger = _buffer > 0.0
	if not trigger or _fire_lock > 0.0:
		return
	# 散彈槍裝填途中可以直接開槍中斷
	if state == St.RELOAD and d.shell_reload and mags[current] > 0:
		state = St.READY
	if state == St.READY and _cooldown <= 0.0:
		_buffer = 0.0
		_fire(d)


func _update_state(delta: float, d: WeaponData) -> void:
	match state:
		St.SWITCH_OUT:
			_timer -= delta
			if _timer <= 0.0:
				current = _pending
				_begin_draw()
		St.SWITCH_IN:
			_timer -= delta
			if _timer <= 0.0:
				state = St.READY
		St.RELOAD:
			_timer -= delta
			if d.shell_reload:
				if _timer <= 0.0:
					mags[current] += 1
					if reserves[current] > 0:
						reserves[current] -= 1
					Sfx.play("shell", -3.0, randf_range(0.95, 1.05))
					if mags[current] < d.mag_size and reserves[current] != 0:
						_timer = d.shell_time
					else:
						# 裝完：拉一下護木上膛
						state = St.READY
						_cooldown = maxf(_cooldown, 0.55)
						_cycle_t = 0.14
						_cycle_snd = false
			else:
				var prog := _reload_p()
				while _reload_stage < _reload_events.size():
					var ev: Array = _reload_events[_reload_stage]
					if prog < float(ev[0]):
						break
					_reload_stage += 1
					Sfx.play(str(ev[1]), float(ev[2]), float(ev[3]))
				if _timer <= 0.0:
					var need := d.mag_size - mags[current]
					if reserves[current] < 0:
						mags[current] = d.mag_size
					else:
						var take := mini(need, reserves[current])
						mags[current] += take
						reserves[current] -= take
					state = St.READY
		St.READY:
			# 打空自動換彈
			if mags[current] == 0 and reserves[current] != 0 and _cooldown <= 0.0 \
					and _since_shot > 0.2 and _can_input():
				start_reload()


# ---------------------------------------------------------------- 射擊

func _fire(d: WeaponData) -> void:
	if d.melee:
		_melee(d)
		return
	if mags[current] <= 0:
		Sfx.play("click", -2.0)
		_cooldown = 0.25
		if reserves[current] == 0:
			# 這把槍完全沒子彈了：換成還有子彈的槍，全都打光就只能拔刀
			switch_to(_first_usable(current))
		else:
			start_reload()
		return
	mags[current] -= 1
	shots_total += 1
	_cooldown = d.fire_interval
	_since_shot = 0.0

	var spread := current_spread()
	var origin := player.cam.global_position
	var aim := player.cam.global_basis
	var muzzle := _muzzle_pos(aim, origin)
	var hit_any := false
	var head_any := false
	var kill_any := false
	for i in d.pellets:
		var dir := _spread_dir(aim, spread + d.pellet_spread)
		var res := _cast(origin, dir, d, muzzle)
		if res & 1:
			hit_any = true
		if res & 2:
			head_any = true
		if res & 4:
			kill_any = true
	if hit_any:
		hits_total += 1
		hit_confirmed.emit(head_any, kill_any)
		if kill_any:
			Sfx.play("headshot" if head_any else "kill", -5.0)
		else:
			Sfx.play("hit", -6.0)

	# 後座力：依噴射軌跡讓鏡頭上跳（蹲下時減少 25%）
	var idx := mini(int(_spray), d.pattern.size() - 1)
	var r := d.pattern[idx]
	var mult := 0.75 if player.crouching else 1.0
	player.apply_recoil(
		(r.x + randf_range(-d.recoil_jitter.x, d.recoil_jitter.x)) * mult,
		(r.y + randf_range(-d.recoil_jitter.y, d.recoil_jitter.y)) * mult,
		d.recoil_recover, d.recoil_delay)
	_spray += 1.0
	_bloom = minf(_bloom + d.spread_shot, d.spread_max)

	# 槍模後座、火光、聲音
	_kick_z += d.kick_z
	_kick_r += d.kick_rot
	_action_kick = 1.0
	# 消音管：槍聲變小、幾乎沒有火光，遠處的敵人聽不到
	var quiet := is_silenced()
	_show_flash(quiet)
	if quiet:
		Sfx.play(d.sound + "_sil", d.volume - 3.0, randf_range(0.95, 1.05))
	else:
		Sfx.play(d.sound, d.volume - 2.0, randf_range(0.96, 1.04))
	if d.cycle != "":
		_cycle_t = 0.0
		_cycle_snd = false
	if scoped and d.cycle == "bolt":
		# 栓動式狙擊槍開槍後暫時退鏡，拉栓完成再自動開鏡（半自動的不用）
		_set_scope(false)
		_want_rescope = mags[current] > 0
	fired.emit()
	# 槍口的火光在夜裡會暴露位置（裝了消音管就看不到火光）
	if not quiet:
		player.reveal(1.2)
	get_tree().call_group("enemies", "hear_noise", player.global_position,
		d.noise_radius * (SILENCED_NOISE if quiet else 1.0))


## 小刀揮擊：沒有聲音、不會驚動敵人。從背後或趁敵人還沒發現時一刀斃命。
func _melee(d: WeaponData) -> void:
	_cooldown = d.fire_interval
	_since_shot = 0.0
	_stab_t = 0.0
	Sfx.play(d.sound, -7.0, randf_range(0.94, 1.08))
	var origin := player.cam.global_position
	var aim := player.cam.global_basis
	var space := get_world_3d().direct_space_state
	# 用一小束射線判定，貼身時不用瞄得很準
	var offsets: Array[Vector2] = [Vector2.ZERO, Vector2(0.1, 0), Vector2(-0.1, 0), Vector2(0, 0.1),
		Vector2(0, -0.14), Vector2(0.2, -0.05), Vector2(-0.2, -0.05)]
	var wall: Dictionary = {}
	for o in offsets:
		var dir := (-aim.z + aim.x * o.x + aim.y * o.y).normalized()
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * d.melee_range, 1 | 8)
		q.collide_with_areas = true
		q.collide_with_bodies = true
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var collider: Object = hit["collider"]
		if not (collider is Area3D and collider.has_meta("enemy")):
			if o == Vector2.ZERO:
				wall = hit
			continue
		var enemy: Enemy = collider.get_meta("enemy")
		var part: String = collider.get_meta("part")
		var dmg := d.damage
		if part == "head":
			dmg *= d.head_mult
		elif part == "legs" or part == "arms":
			dmg *= d.leg_mult
		if enemy.is_unaware() or enemy.is_behind(player.global_position):
			dmg *= d.backstab_mult
		var pos: Vector3 = hit["position"]
		Fx.blood(pos, -dir)
		Sfx.play("stab", -5.0, randf_range(0.95, 1.1))
		var killed := enemy.take_hit(dmg, part, dir, player.global_position, "knife")
		hit_confirmed.emit(false, killed)
		if killed:
			Sfx.play("kill", -5.0)
		return
	if not wall.is_empty():
		var normal: Vector3 = wall["normal"]
		var body: Object = wall["collider"]
		var surf := "sand"
		if body.has_meta("surf"):
			surf = body.get_meta("surf")
		Fx.impact(wall["position"], normal, surf)


func _spread_dir(aim: Basis, spread_deg: float) -> Vector3:
	var ang := randf() * TAU
	var r := randf() * tan(deg_to_rad(spread_deg))
	return (-aim.z + aim.x * cos(ang) * r + aim.y * sin(ang) * r).normalized()


## 射線判定。回傳位元旗標：1 = 打中敵人、2 = 爆頭、4 = 擊殺
func _cast(origin: Vector3, dir: Vector3, d: WeaponData, muzzle: Vector3) -> int:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 250.0, 1 | 8)
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var hit := space.intersect_ray(q)
	var end := origin + dir * 120.0
	var flags := 0
	if not hit.is_empty():
		end = hit["position"]
		var collider: Object = hit["collider"]
		var normal: Vector3 = hit["normal"]
		if collider is Area3D and collider.has_meta("enemy"):
			var enemy: Enemy = collider.get_meta("enemy")
			var part: String = collider.get_meta("part")
			var dist := origin.distance_to(end)
			var fall := clampf((dist - d.falloff_start) / maxf(d.falloff_end - d.falloff_start, 0.01), 0.0, 1.0)
			var dmg := d.damage * lerpf(1.0, d.falloff_min, fall)
			if part == "head":
				dmg *= d.head_mult
				flags |= 2
			elif part == "legs" or part == "arms":
				dmg *= d.leg_mult
			flags |= 1
			Fx.blood(end, -dir)
			if enemy.take_hit(dmg, part, dir, player.global_position):
				flags |= 4
		elif collider is Area3D and collider.has_meta("vehicle"):
			# 裝甲車的輪胎、駕駛或機槍手（車身本身是一般的碰撞體，走下面那一段）
			var car: ArmoredCar = collider.get_meta("vehicle")
			var vdist := origin.distance_to(end)
			var vfall := clampf((vdist - d.falloff_start) / maxf(d.falloff_end - d.falloff_start, 0.01), 0.0, 1.0)
			flags |= car.hit(str(collider.get_meta("part")), d.damage * lerpf(1.0, d.falloff_min, vfall), end, dir)
		else:
			var surf := "sand"
			if collider.has_meta("surf"):
				surf = collider.get_meta("surf")
			Fx.impact(end, normal, surf)
	var start := muzzle
	if start.distance_to(end) > 4.0:
		start = muzzle + (end - muzzle).normalized() * 1.2
	Fx.tracer(start, end, d.tracer_width)
	return flags


func _muzzle_pos(aim: Basis, origin: Vector3) -> Vector3:
	if scoped:
		return origin - aim.y * 0.12 - aim.z * 0.5
	var mk: Node3D = _models[current].get_node("Muzzle")
	return mk.global_position


func _show_flash(quiet := false) -> void:
	_light.light_energy = 0.3 if quiet else 2.2
	if scoped:
		return
	var mk: Node3D = _models[current].get_node("Muzzle")
	_flash.position = mk.position + Vector3(0, 0, -0.1)
	_flash.rotation.z = randf() * TAU
	var s := randf_range(0.75, 1.2)
	if data[current].pellets > 1 or data[current].scope_fov > 0.0:
		s *= 1.5
	if quiet:
		s *= 0.3
	_flash.scale = Vector3(s, s, s)
	_flash.visible = true
	_flash_t = 0.045


# ---------------------------------------------------------------- 開鏡

func _set_scope(on: bool) -> void:
	if scoped == on:
		return
	scoped = on
	player.sens_scale = (data[current].scope_fov / Player.BASE_FOV) if on else 1.0


func _update_scope(delta: float, d: WeaponData) -> void:
	if _want_rescope and state == St.READY and _cooldown <= 0.12 and _can_input():
		_want_rescope = false
		if mags[current] > 0:
			_set_scope(true)
	var target_fov := Player.BASE_FOV
	if scoped and d.scope_fov > 0.0:
		target_fov = d.scope_fov
	player.cam.fov = lerpf(player.cam.fov, target_fov, 1.0 - exp(-24.0 * delta))


# ---------------------------------------------------------------- 槍模動畫

func _update_viewmodel(delta: float, d: WeaponData) -> void:
	_vm.visible = active and not scoped

	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash.visible = false
	_light.light_energy = lerpf(_light.light_energy, 0.0, 1.0 - exp(-40.0 * delta))

	if _exec_t >= 0.0:
		_update_execution(delta)
		return

	# 包紮：收起武器，畫面下方出現纏繃帶的雙手
	var wrapping := player.bandaging
	if wrapping != _bandage_vm.visible:
		_bandage_vm.visible = wrapping
		_models[current].visible = not wrapping
		if not wrapping:
			_lower = 1.0
	if wrapping:
		var t := player.bandage_progress() * Player.BANDAGE_TIME
		_vm.position = Vector3(sin(t * 4.5) * 0.02, -0.17 + sin(t * 9.0) * 0.012, -0.5) * VM_SCALE
		_vm.rotation = Vector3(-0.3, 0.0, sin(t * 9.0) * 0.14)
		player.take_look_delta()
		return

	# 收槍 / 舉槍時把槍壓低
	var lower_target := 1.0 if state == St.SWITCH_OUT else 0.0
	if _throw_t >= 0.0:
		_throw_t += delta
		lower_target = maxf(lower_target, 0.75 if _throw_t < 0.32 else 0.0)
		if _throw_t > 0.5:
			_throw_t = -1.0
	if _sil_t >= 0.0 and _sil_t < 0.45:
		lower_target = maxf(lower_target, 0.7)
	_lower = lerpf(_lower, lower_target, 1.0 - exp(-13.0 * delta))

	# 換彈動作：依進度取出這一刻的目標姿勢（槍身、左手、彈匣、槍栓、滑套）
	var t_pos := Vector3.ZERO
	var t_rot := Vector3.ZERO
	var t_hand := Vector3.ZERO
	var t_mag := Vector3.ZERO
	var t_bolt := 0.0
	var t_reach := 0.0
	var t_slide := 0.0
	var shell_on := false
	if state == St.RELOAD:
		if d.shell_reload:
			var ph := clampf(1.0 - _timer / d.shell_time, 0.0, 1.0)
			t_pos = ReloadAnim.SHELL_POS
			t_rot = ReloadAnim.SHELL_ROT
			t_hand = ReloadAnim.value(d.id, "hand_l", ph, Vector3.ZERO)
			shell_on = ph > 0.25 and ph < 0.9
		else:
			var p := _reload_p()
			t_pos = ReloadAnim.value(d.id, "pos", p, Vector3.ZERO)
			t_rot = ReloadAnim.value(d.id, "rot", p, Vector3.ZERO)
			t_hand = ReloadAnim.value(d.id, "hand_l", p, Vector3.ZERO)
			t_mag = ReloadAnim.value(d.id, "mag", p, Vector3.ZERO)
			t_bolt = ReloadAnim.value(d.id, "bolt", p, 0.0)
			t_reach = ReloadAnim.value(d.id, "reach", p, 0.0)
			if _reload_empty:
				t_slide = ReloadAnim.value(d.id, "slide", p, 0.0)
	elif d.id == "pistol" and mags[current] == 0:
		# 手槍打到空倉：滑套停在後面
		t_slide = 0.032

	# 後座：槍往後頂、槍口上揚，再彈回
	_kick_z = lerpf(_kick_z, 0.0, 1.0 - exp(-15.0 * delta))
	_kick_r = lerpf(_kick_r, 0.0, 1.0 - exp(-12.0 * delta))

	# 視角轉動時槍會稍微落後
	var ld := player.take_look_delta()
	var sway_target := Vector2(clampf(-ld.x * 1.4, -0.035, 0.035), clampf(ld.y * 1.4, -0.035, 0.035))
	_sway = _sway.lerp(sway_target, 1.0 - exp(-9.0 * delta))

	# 走路晃動
	var ratio := clampf(player.speed_ratio(), 0.0, 1.2)
	if player.is_on_floor():
		_bob_t += delta * (4.0 + ratio * 7.5)
	var bob := Vector2(cos(_bob_t * 0.5), -absf(sin(_bob_t * 0.5))) * 0.007 * ratio

	var pos := d.view_pos
	var rot := Vector3(0.0, deg_to_rad(2.5), 0.0)
	pos.y -= _lower * 0.24
	rot.x -= _lower * 0.85
	pos.z += _kick_z
	pos.y += _kick_z * 0.12
	rot.x += deg_to_rad(_kick_r)
	pos.x += _sway.x + bob.x
	pos.y += _sway.y + bob.y
	rot.y += _sway.x * 1.2
	rot.x -= _sway.y * 1.2

	# 小刀：刀尖朝上、刀面斜向畫面中央，才看得到刀身
	if d.melee:
		rot.x += 0.5
		rot.y += 0.45
		rot.z += 0.25

	# 小刀揮擊：往前刺出再收回
	if _stab_t >= 0.0:
		_stab_t += delta
		var sk := sin(clampf(_stab_t / 0.32, 0.0, 1.0) * PI)
		pos.z -= sk * 0.36
		pos.x -= sk * 0.12
		pos.y += sk * 0.06
		rot.y += sk * 0.2
		rot.x -= sk * 0.45
		if _stab_t > 0.32:
			_stab_t = -1.0

	# 拉栓 / 上膛動畫
	if _cycle_t >= 0.0:
		_cycle_t += delta
		if d.cycle == "pump":
			var k := clampf((_cycle_t - 0.2) / 0.42, 0.0, 1.0)
			var pump: Node3D = _models[current].get_node("Pump")
			pump.position.z = sin(k * PI) * 0.085
			if not _cycle_snd and _cycle_t > 0.22:
				_cycle_snd = true
				Sfx.play("pump", -4.0)
			if _cycle_t > 0.7:
				_cycle_t = -1.0
		elif d.cycle == "bolt":
			var k2 := clampf((_cycle_t - 0.28) / 0.8, 0.0, 1.0)
			var a := sin(k2 * PI)
			rot.z -= a * 0.28
			pos.y -= a * 0.03
			pos.x -= a * 0.02
			# 右手離開握把去拉槍栓：扳起、往後拉、推回、壓下
			if state != St.RELOAD:
				t_reach = smoothstep(0.0, 0.16, k2) * (1.0 - smoothstep(0.84, 1.0, k2))
				t_bolt = clampf(1.0 - absf(k2 - 0.5) / 0.34, 0.0, 1.0)
			if not _cycle_snd and _cycle_t > 0.4:
				_cycle_snd = true
				Sfx.play("bolt", -3.0, 0.85)
			if _cycle_t > 1.15:
				_cycle_t = -1.0
		else:
			_cycle_t = -1.0

	# 讓各零件圓滑地跟上目標姿勢
	var k_body := 1.0 - exp(-15.0 * delta)
	var k_part := 1.0 - exp(-24.0 * delta)
	_ra_pos = _ra_pos.lerp(t_pos, k_body)
	_ra_rot = _ra_rot.lerp(t_rot, k_body)
	_ra_hand = _ra_hand.lerp(t_hand, k_part)
	_ra_mag = _ra_mag.lerp(t_mag, k_part)
	_ra_bolt = lerpf(_ra_bolt, t_bolt, k_part)
	_ra_reach = lerpf(_ra_reach, t_reach, k_part)
	_ra_slide = lerpf(_ra_slide, t_slide, 1.0 - exp(-40.0 * delta))
	_action_kick = move_toward(_action_kick, 0.0, delta * 11.0)
	pos += _ra_pos
	rot += _ra_rot
	_pose_parts(shell_on)

	_vm.position = pos * VM_SCALE
	_vm.rotation = rot


## 把換彈動作的姿勢套到目前這把槍的零件上
func _pose_parts(shell_on: bool) -> void:
	var m := _models[current]
	var hand_l := Vector3.ZERO
	var arm_l: Node3D = m.get_node_or_null("ArmL")
	if arm_l != null:
		var off := _ra_hand
		# 散彈槍的左手平常跟著護木前後滑動
		var pump: Node3D = m.get_node_or_null("Pump")
		if pump != null:
			off.z += pump.position.z * clampf(1.0 - _ra_hand.length() / 0.08, 0.0, 1.0)
		var rest: Vector3 = arm_l.get_meta("hand")
		var elbow: Vector3 = arm_l.get_meta("elbow")
		hand_l = rest + off
		GunBuilder.pose_arm(arm_l, hand_l, elbow + off * 0.3)
	var arm_r: Node3D = m.get_node_or_null("ArmR")
	if arm_r != null:
		var off_r := ReloadAnim.bolt_hand(_ra_bolt) * _ra_reach
		var rest_r: Vector3 = arm_r.get_meta("hand")
		var elbow_r: Vector3 = arm_r.get_meta("elbow")
		GunBuilder.pose_arm(arm_r, rest_r + off_r, elbow_r + off_r * 0.3)
	var mag: Node3D = m.get_node_or_null("Mag")
	if mag != null:
		var mag_rest: Vector3 = mag.get_meta("rest")
		mag.position = mag_rest + _ra_mag
		mag.visible = _ra_mag.y > -0.44
	var bolt: Node3D = m.get_node_or_null("Bolt")
	if bolt != null:
		var bolt_rest: Vector3 = bolt.get_meta("rest")
		if data[current].cycle == "bolt":
			# 栓動式：先把栓柄往上扳，再整支往後拉
			bolt.rotation.z = clampf(_ra_bolt / 0.4, 0.0, 1.0) * 0.95
			bolt.position = bolt_rest + Vector3(0, 0, clampf((_ra_bolt - 0.4) / 0.6, 0.0, 1.0) * 0.075)
		else:
			bolt.position = bolt_rest + Vector3(0, 0, _ra_bolt * 0.065 + _action_kick * 0.05)
	var slide: Node3D = m.get_node_or_null("Slide")
	if slide != null:
		slide.position.z = maxf(_ra_slide, _action_kick * 0.032)
	var shell: Node3D = m.get_node_or_null("Shell")
	if shell != null:
		shell.visible = shell_on
		shell.position = hand_l + Vector3(0.0, 0.04, -0.03)


## 處決動畫（第一人稱）：左手伸出壓制 → 右手持刀刺入 → 收手，結束後換回原本的武器
func _update_execution(delta: float) -> void:
	_exec_t += delta
	var t := _exec_t
	var k_in := smoothstep(0.0, 0.28, t)
	var k_stab := smoothstep(0.34, 0.5, t)
	var k_out := smoothstep(_exec_total - 0.35, _exec_total, t)
	_vm.position = Vector3.ZERO
	_vm.rotation = Vector3.ZERO
	var down := Vector3(0.0, -0.45, 0.25)
	_grab.position = Vector3(-0.2, -0.06, -0.66) + down * (1.0 - k_in) + down * k_out
	_grab.rotation = Vector3(0.0, -0.25, 0.0)
	if knife_index >= 0:
		var knife := _models[knife_index]
		var ready_pos := Vector3(0.36, -0.1, -0.34)
		var stab_pos := Vector3(0.1, -0.1, -0.74)
		knife.position = ready_pos.lerp(stab_pos, k_stab) + down * (1.0 - k_in) + down * k_out
		knife.rotation = Vector3(0.2 * (1.0 - k_stab), 0.55 - 0.3 * k_stab, -0.5 * (1.0 - k_stab))
	player.take_look_delta()
	if t >= _exec_total:
		_exec_t = -1.0
		_grab.visible = false
		if knife_index >= 0:
			_models[knife_index].position = Vector3.ZERO
			_models[knife_index].rotation = Vector3.ZERO
		current = _exec_prev
		_begin_draw()
