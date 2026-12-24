class_name Stage
extends Node3D
## 舞台：影廳場景＋銀幕＋燈光＋座位＋環境音＋桌上的服務（呼叫鈴、機械臂送飲料、虛擬手機）。
## 銀幕的顏色會即時照在牆面、地板、座椅與桌面上；放映時燈光漸暗，暫停時微亮，結束後恢復。

signal hall_changed

const BELL := Vector3(0.44, 0.75, -0.80)
const COASTER := Vector3(0.92, 0.724, -0.72)
const HALLS := {"vip": "私人 VIP 包廂", "imax": "公用 IMAX 影廳"}

var hall := ""
var scene: HallScene
var screen: StereoScreen
var eye := Vector3(0, 1.17, 0.38)
var seat := -1                      # IMAX：目前的視角座位
var wake: Node3D                    # 銀幕下方的喚醒光條
var _wake_mat: StandardMaterial3D
var _wake_t := 0.0
var _wake_cool := 0.0
var _house := 1.0
var _sk := 0.0
var _amb := {}
var _labels := {}                   # 座位 → Label3D
var _seat_areas: Array = []
var _hover_ring: MeshInstance3D
var arm: ServiceArm
var phone: Panel3D
var busy := false
var _bar: MeshInstance3D
var _bar_mat: ShaderMaterial
var _bar_p := 0.0
var _pct: Label3D
var _msg: Label3D                   # 銀幕上的「載入中」與錯誤訊息


func _ready() -> void:
	screen = StereoScreen.new()
	screen.name = "Screen"
	add_child(screen)
	Player.screen = screen
	Player.state_changed.connect(_state)
	Hall.changed.connect(_refresh_seats)
	App.user_changed.connect(_refresh_seats)
	_msg = Label3D.new()
	_msg.font = load("res://assets/fonts/ui_font.tres")
	_msg.font_size = 64
	_msg.outline_size = 0
	_msg.width = 1500
	_msg.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_msg.modulate = Color(0.75, 0.82, 0.9, 0.9)
	_msg.outline_size = 16
	_msg.outline_modulate = Color(0, 0, 0, 0.8)
	add_child(_msg)
	_pct = Label3D.new()                    # 大大的百分比
	_pct.font = _msg.font
	_pct.font_size = 200
	_pct.outline_size = 24
	_pct.outline_modulate = Color(0, 0, 0, 0.8)
	_pct.modulate = Color(0.92, 0.97, 1.0)
	add_child(_pct)
	_bar = MeshInstance3D.new()             # 載入進度條
	_bar.mesh = QuadMesh.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, shadows_disabled;\nuniform float p = 0.0;\nconst vec2 S = vec2(28.0, 1.0);\nfloat cap(vec2 q, float a, float b, float r){ q.x -= clamp(q.x, a + r, max(a + r, b - r)); return length(q) - r; }\nvoid fragment(){ vec2 q = vec2(UV.x, UV.y - 0.5) * S; float e = 0.06; float d = cap(q, 0.0, S.x, 0.5); float f = cap(q, 0.14, max(0.86, S.x * p - 0.14), 0.36); float t = clamp(0.5 - f / e, 0.0, 1.0) * step(0.0, p); float run = p < 0.0 ? smoothstep(0.12, 0.0, abs(fract(TIME * 0.5) - UV.x)) : 0.0; vec3 fill = mix(vec3(0.10, 0.55, 0.62), vec3(0.35, 0.95, 0.88), UV.x) * mix(1.25, 0.75, UV.y); fill += smoothstep(0.05, 0.0, abs(fract(TIME * 0.45) * p - UV.x)) * 0.35; ALBEDO = mix(vec3(0.05, 0.065, 0.09), fill, max(t, run)); ALPHA = clamp(0.5 - d / e, 0.0, 1.0) * 0.95; }"
	_bar_mat = ShaderMaterial.new()
	_bar_mat.shader = sh
	_bar.material_override = _bar_mat
	_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar.visible = false
	add_child(_bar)
	_build_wake()
	_build_sound()


# ================= 換影廳 =================
## 目前影廳選的場景
static func scene_of(h: String) -> String:
	var id := str(App.settings.get("scene_" + h, h))
	return id if HallScene.SCENES[h].any(func(x): return x[0] == id) else h


## 換場景（同一間影廳：座位、座號、播放都不變）
func set_scene(h: String, id: String) -> void:
	if busy:
		return
	App.settings["scene_" + h] = id
	App.save()
	if h == hall:
		var keep := seat
		hall = ""
		load_hall(h)
		if h == "imax" and keep >= 0:
			go_seat(keep)


func load_hall(h: String) -> void:
	if h == hall or busy:
		return
	busy = true
	hall = h
	App.settings.hall = h
	App.save()
	if scene:
		scene.queue_free()
		scene = null
	for a in _seat_areas:
		a.queue_free()
	_seat_areas = []
	for k in _labels:
		_labels[k].queue_free()
	_labels = {}
	if arm:
		arm.queue_free()
		arm = null
	if phone:
		phone.queue_free()
		phone = null
	scene = HallScene.new()
	add_child(scene)
	scene.build(scene_of(h))
	screen.setup(scene.info.screen)
	screen.scale_k = float(App.settings.screen_scale)
	screen._reshape()
	scene.set_glow(screen.glow_vp.get_texture())
	scene.set_rain(clampf(float(App.settings.rain) * 1.6, 0.0, 1.0))
	seat = -1
	if h == "vip":
		var e: Array = scene.info.eye
		eye = Vector3(e[0], e[1], e[2])
		arm = ServiceArm.new()
		add_child(arm)
		_bell()
		phone = PhoneUi.make_phone(self)
		Hall.leave()
	else:
		_seats()
		go_seat(Hall.seat if Hall.seat >= 0 else 34)
	_place_wake()
	passthrough_changed()
	apply_params()
	if App.main and App.main.user:
		App.main.user.place(eye, yaw_to_screen())
	busy = false
	hall_changed.emit()
	print("HALL ", h, " scene=", scene_of(h))


func yaw_to_screen() -> float:
	var d := screen.position - eye
	return atan2(-d.x, -d.z)


func passthrough_changed() -> void:
	if scene:
		scene.shell.visible = not App.passthrough
		scene.desk.visible = true
	_dome_mode(_dome)
	_place_wake()


## 180°／360° 影片：把影廳、桌椅與座位標示收起來，整個人在影片裡；停止或換片就恢復
var _dome := false


func _dome_mode(on: bool) -> void:
	_dome = on
	for n in [scene, arm, phone] + _labels.values():
		if n:
			n.visible = not on
	if not on:
		_refresh_seats()
	for a in find_children("*", "Area3D", true, false):       # 看不到的東西也不能點到
		if not a.has_meta("layer0"):
			a.set_meta("layer0", a.collision_layer)
		a.collision_layer = 0 if on else int(a.get_meta("layer0"))


func apply_params() -> void:
	screen.param("anaglyph", bool(App.settings.anaglyph) and not App.xr)


# ================= 每格：燈光、喚醒光條、環境音 =================
func _process(dt: float) -> void:
	if scene == null:
		return
	var wt := Player.waiting()
	_msg.offset.y = 0.0 if wt.is_empty() else -190.0
	_msg.visible = (Player.state == "error" or not wt.is_empty()) and not ui_front()
	_bar.visible = _msg.visible and not wt.is_empty()
	_pct.visible = _bar.visible
	if _msg.visible:
		if wt.is_empty():
			_msg.text = Player.error
		else:
			var p: float = wt.p
			_pct.text = "%d%%" % int(p * 100.0) if p >= 0.0 else "…"
			_msg.text = "%s%s\n%s" % [wt.text, "　每秒 %.1f MB" % wt.mb if wt.get("mb", 0.0) > 0.05 else "", Player.title]
			_bar_p = lerpf(_bar_p, p, clampf(dt * 8.0, 0.0, 1.0)) if p >= _bar_p else p
			_bar_mat.set_shader_parameter("p", _bar_p)
	var show := screen.playing()
	var dome := show and screen.is_dome()
	if dome != _dome:
		_dome_mode(dome)
		_place_wake()
	var th := 1.0
	if show and Player.state in ["playing", "loading"]:
		th = float(App.settings.dim)
	elif show:
		th = maxf(0.4, float(App.settings.dim))
	var ts := float(App.settings.glow) * 1.05 if show else 0.0
	if absf(_house - th) > 0.001 or absf(_sk - ts) > 0.001:
		_house = lerpf(_house, th, clampf(dt * 1.6, 0.0, 1.0))
		_sk = lerpf(_sk, ts, clampf(dt * 3.0, 0.0, 1.0))
		scene.set_light(_house, _sk)
		App.main.env.sun.light_energy = 0.1 + 0.5 * _house
		App.main.env.env.ambient_light_energy = 0.12 + 0.45 * _house
	_wake(dt)
	_ambience(dt)


func _state() -> void:
	if Player.state in ["ended", "idle", "paused", "error"]:
		_save_pos()
	if Player.state == "ended":
		_log_watch()
		if Player.url != "":                          # 播完：停 3 秒，收起影片、燈光亮起
			var u: String = Player.url
			get_tree().create_timer(3.0).timeout.connect(func():
				if Player.state == "ended" and Player.url == u and Sync.role != "view":
					Player.stop()
					App.main._note("影片播完了。", 4.0))
	if Player.state == "playing" and Player.url != "":
		_watch_t0 = Time.get_ticks_msec() if _watch_t0 == 0 else _watch_t0


var _watch_t0 := 0


func _save_pos() -> void:
	if Player.url != "" and Player.meta.has("url") and Player.state != "loading":
		var it: Dictionary = Player.meta.duplicate()
		it.title = Player.title
		if Player.layout_from == "手動":
			it.fmt = Player.layout
		App.remember(it, Player.position() if Player.state != "ended" else 0.0, Player.duration)


## 觀影紀錄：看多久／片長（分鐘以上才記）
func _log_watch() -> void:
	if _watch_t0 == 0:
		return
	var secs := int((Time.get_ticks_msec() - _watch_t0) / 1000.0)
	_watch_t0 = 0
	if secs >= 20 and Player.title != "":
		App.record("watch", Player.title.left(100), mini(secs, int(maxf(Player.duration, secs))), int(maxf(Player.duration, secs)))


## 開始播放（所有入口都走這裡）
func play(item: Dictionary, at := -1.0) -> void:
	_save_pos()
	_log_watch()
	var known := Catalog.film(str(item.get("url", "")))
	if not known.is_empty():             # 片單裡的影片：格式與規格以片單為準，不沿用以前手動按錯的
		item = item.merged(known, true)
	if at < 0.0:
		at = App.seen_pos(str(item.get("url", "")))
	if at > 0.0:
		App.main._note("從上次看到的 %s 繼續播放" % Player.hms(at), 4.0)
	Player.play(item, at)


func stop_movie() -> void:
	_save_pos()
	_log_watch()
	Player.stop()


func ui_front() -> bool:
	return App.main.launcher.shown or not App.main.windows.is_empty()


# ================= 喚醒光條 =================
func _build_wake() -> void:
	wake = Node3D.new()
	add_child(wake)
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	m.mesh = q
	_wake_mat = StandardMaterial3D.new()
	_wake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wake_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var img := Image.create(256, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 256:
			var u := absf(x - 127.5) / 128.0
			var v := absf(y - 7.5) / 8.0
			var a := pow(clampf(1.0 - u, 0.0, 1.0), 0.7) * exp(-v * v * 9.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_wake_mat.albedo_texture = ImageTexture.create_from_image(img)
	_wake_mat.albedo_color = Color(0.5, 0.85, 1.0, 0.1)
	m.material_override = _wake_mat
	wake.add_child(m)


func _place_wake() -> void:
	if scene == null:
		return
	var s: float = screen.size.x
	_msg.position = screen.position + Vector3(0, 0, s * 0.03 + 0.3)
	_msg.pixel_size = s * 0.0005
	(_bar.mesh as QuadMesh).size = Vector2(s * 0.56, s * 0.02)
	_bar.position = _msg.position + Vector3(0, -s * 0.03, 0.002)
	_pct.position = _msg.position + Vector3(0, s * 0.065, 0.002)
	_pct.pixel_size = _msg.pixel_size
	if _dome:
		(wake.get_child(0) as Node3D).scale = Vector3(2.6 * 0.34, 2.6 * 0.02, 1)
		return
	wake.rotation = Vector3.ZERO
	wake.position = screen.position + Vector3(0, -screen.size.y * 0.5 - s * 0.022, s * 0.06)
	(wake.get_child(0) as Node3D).scale = Vector3(s * 0.34, s * 0.02, 1)


var _wake_yaw := 0.0


## 凝視光條 0.8 秒 → 叫出控制列
func _wake(dt: float) -> void:
	_wake_cool -= dt
	var on: bool = bool(App.settings.wake_bar) and not App.main.ui_open()
	wake.visible = on
	if not on:
		_wake_t = 0.0
		return
	var s: float = screen.size.x
	if _dome:                                         # 影片包住四周：光條跟著臉的方向，放在正前方偏下
		s = 2.6
		var cam := get_viewport().get_camera_3d()
		if cam and _wake_t <= 0.0:
			var f := -cam.global_basis.z
			_wake_yaw = lerp_angle(_wake_yaw, atan2(-f.x, -f.z), clampf(dt * 4.0, 0.0, 1.0))
		wake.rotation.y = _wake_yaw
		wake.global_position = Eye.origin + Vector3(0, -0.95, 0) - Basis(Vector3.UP, _wake_yaw).z * 2.0
	var to := (wake.global_position - Eye.origin).normalized()
	var w := s * 0.17 / maxf(wake.global_position.distance_to(Eye.origin), 0.1)
	var rt := Vector3.UP.cross(to).normalized()
	var up := to.cross(rt)
	var hit := absf(Eye.dir.dot(rt)) < maxf(w, 0.07) and absf(Eye.dir.dot(up)) < 0.036 and Eye.dir.dot(to) > 0.5
	_wake_t = minf(_wake_t + dt, 0.8) if hit and _wake_cool <= 0.0 else maxf(_wake_t - dt * 2.0, 0.0)
	var k := _wake_t / 0.8
	_wake_mat.albedo_color = Color(0.5, 0.85, 1.0, lerpf(0.10 if Player.state == "playing" else 0.3, 1.0, k))
	(wake.get_child(0) as Node3D).scale.y = s * lerpf(0.02, 0.045, k)
	if _wake_t >= 0.8:
		_wake_t = 0.0
		_wake_cool = 1.0
		Snd.play("chime", 0.5)
		App.main.show_bar()


# ================= IMAX 座位 =================
func _seats() -> void:
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.62, 0.8, 0.6)
	for i in scene.info.seats.size():
		var p := seat_pos(i)
		var a := Area3D.new()
		a.collision_layer = 4
		a.collision_mask = 0
		a.monitoring = false
		var cs := CollisionShape3D.new()
		cs.shape = sh
		a.add_child(cs)
		add_child(a)
		a.position = p + Vector3(0, -0.55, 0.05)
		a.set_meta("on_click", func():
			if App.main.ui_open():
				return
			pick_seat(i))
		a.set_meta("on_hover", func(on: bool): _hover_seat(i, on))
		_seat_areas.append(a)
	_refresh_seats()


## 坐下時眼睛的位置
func seat_pos(i: int) -> Vector3:
	var s: Array = scene.info.seats[i]
	return Vector3(s[0], s[1], s[2])


func _hover_seat(i: int, on: bool) -> void:
	if on and i != seat and not App.main.ui_open():
		var t := Hall.taken()
		App.main._note("%s　%s" % [Hall.seat_name(i), "已有人入座：" + str(t[i].n) if t.has(i) else ("空位，捏一下就坐這裡" if Hall.can_sit() else "空位（點一下可從這裡參觀）")], 3.0)


## 選位：頭盔＝入座並顯示簡稱；電腦版／線上版＝只換參觀角度
func pick_seat(i: int) -> String:
	if Hall.can_sit():
		var e: String = Hall.sit(i)
		if e != "":
			App.main._note(e)
			Snd.play("fail", 0.6)
			return e
		App.main._note("您坐在 %s，座位上會顯示「%s」。" % [Hall.seat_name(i), App.nick()], 5.0)
	go_seat(i)
	Snd.play("success", 0.5)
	return ""


func go_seat(i: int) -> void:
	seat = i
	eye = seat_pos(i)
	if App.main and App.main.user:
		App.main.user.place(eye, yaw_to_screen())
		App.main.relayout()
	_refresh_seats()


func _refresh_seats() -> void:
	if hall != "imax" or scene == null:
		return
	var t := Hall.taken()
	for k in _labels.keys():
		if not t.has(k):
			_labels[k].queue_free()
			_labels.erase(k)
	for k in t:
		if int(k) >= scene.info.seats.size():
			continue
		if not _labels.has(k):
			var l := Label3D.new()
			l.font = load("res://assets/fonts/ui_font.tres")
			l.font_size = 72
			l.pixel_size = 0.0022
			l.outline_size = 18
			l.outline_modulate = Color(0, 0, 0, 0.8)
			l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			add_child(l)
			l.position = seat_pos(k) + Vector3(0, 0.24, 0.12)
			_labels[k] = l
		var lb: Label3D = _labels[k]
		lb.text = str(t[k].n)
		lb.modulate = Color(0.45, 1.0, 0.8, 0.95) if t[k].get("mine", false) else Color(1.0, 0.86, 0.6, 0.85)
		lb.visible = int(k) != seat and not _dome               # 自己坐的位子不擋視線


# ================= 服務：呼叫鈴、機械臂 =================
func _bell() -> void:
	var a := Area3D.new()
	a.collision_layer = 4
	a.collision_mask = 0
	a.monitoring = false
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.07
	cs.shape = sh
	a.add_child(cs)
	add_child(a)
	a.position = BELL
	a.add_to_group("touch")
	a.set_meta("on_click", ring_bell)
	a.set_meta("on_hover", func(on: bool): if on: App.main._note("呼叫鈴：按一下，機械臂會送上冰飲。", 3.0))
	_seat_areas.append(a)


func ring_bell() -> void:
	Snd.play("bell", 1.0)
	if arm:
		arm.serve(COASTER)


# ================= 環境音（程式合成，連續循環） =================
const LOOPS := ["rain", "projector", "aircon", "waves", "fire", "hum", "crickets"]      # 後四種是各場景自己的環境聲


var _snd_th: Thread
var _quit := false


func _exit_tree() -> void:                         # 還在合成聲音就關程式：等執行緒結束，否則會當掉
	_quit = true
	if _snd_th and _snd_th.is_started():
		_snd_th.wait_to_finish()


func _build_sound() -> void:
	for k in LOOPS:
		var p := AudioStreamPlayer.new()
		p.volume_db = -80.0
		add_child(p)
		_amb[k] = p
	_snd_th = Thread.new()
	_snd_th.start(func():
		var o := {}
		for k in LOOPS:
			if _quit:
				break
			o[k] = _loop(k)
		return o)
	while _snd_th.is_alive():
		await get_tree().process_frame
	var r: Dictionary = _snd_th.wait_to_finish()
	for k in r:
		_amb[k].stream = r[k]
		_amb[k].play()


static func _loop(kind: String) -> AudioStreamWAV:
	var rate := 22050
	var n := rate * (9 if kind == "waves" else 5 if kind in ["fire", "crickets"] else 4)
	var fade := 2205
	var rng := RandomNumberGenerator.new()
	rng.seed = kind.hash()
	var a := PackedFloat32Array()
	a.resize(n + fade)
	var lp := 0.0
	var lp2 := 0.0
	var hp := 0.0
	var drop := 0.0
	for i in n + fade:
		var w := rng.randf_range(-1.0, 1.0)
		var t := float(i) / rate
		match kind:
			"rain":
				lp += (w - lp) * 0.42
				lp2 += (lp - lp2) * 0.03
				if rng.randf() < 0.0011:
					drop = rng.randf_range(0.2, 0.7)
				drop *= 0.985
				a[i] = (lp - lp2) * 0.42 + sin(t * 9000.0) * drop * 0.12
			"projector":
				lp += (w - lp) * 0.12
				hp = sin(TAU * 60.0 * t) * 0.25 + sin(TAU * 120.0 * t) * 0.18
				var tick := exp(-fmod(t * 24.0, 1.0) * 14.0)       # 每秒 24 格的機械聲
				a[i] = lp * 0.28 + hp * 0.35 + w * tick * 0.22
			"aircon":
				lp += (w - lp) * 0.035
				lp2 += (lp - lp2) * 0.2
				a[i] = lp2 * 1.6
			"waves":                                       # 兩道錯開的浪，拍上來再退去
				var e1 := pow(0.5 - 0.5 * cos(TAU * t / 4.5), 2.2)
				var e2 := pow(0.5 - 0.5 * cos(TAU * t / 9.0 + 1.9), 3.0)
				lp += (w - lp) * (0.05 + 0.20 * e1)
				lp2 += (lp - lp2) * 0.004
				a[i] = (lp - lp2) * (0.22 + 0.75 * e1 + 0.45 * e2)
			"fire":                                        # 低沉火聲＋木柴爆裂
				lp += (w - lp) * 0.03
				if rng.randf() < 0.0007:
					drop = rng.randf_range(0.15, 1.0)
				drop *= 0.955
				hp = w - hp * 0.6
				a[i] = lp * 1.1 + hp * drop * 0.42
			"hum":                                         # 太空艙：循環風扇與低頻
				lp += (w - lp) * 0.02
				a[i] = lp * 0.9 + sin(TAU * 55.0 * t) * 0.10 + sin(TAU * 110.0 * t) * 0.05 * (1.0 + 0.4 * sin(TAU * 0.5 * t)) + sin(TAU * 220.0 * t) * 0.012
			"crickets":                                    # 夜裡的蟲鳴＋微風
				lp += (w - lp) * 0.02
				var c1 := maxf(0.0, sin(TAU * 21.0 * t)) * float(fmod(t, 1.25) < 0.55)
				var c2 := maxf(0.0, sin(TAU * 26.0 * t + 1.0)) * float(fmod(t + 0.5, 1.0) < 0.32)
				a[i] = lp * 0.5 + sin(TAU * 4200.0 * t) * c1 * 0.09 + sin(TAU * 4750.0 * t) * c2 * 0.05
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := a[i]
		if i < fade:                                   # 頭尾交叉淡化，循環時沒有接縫
			var k := float(i) / fade
			v = a[i] * k + a[n + i] * (1.0 - k)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = data
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = n
	return s


func _ambience(dt: float) -> void:
	var duck := 0.4 if Player.state == "playing" or Snd.speaking() else 1.0
	for k in _amb:
		var p: AudioStreamPlayer = _amb[k]
		var own: bool = k in ["waves", "fire", "hum", "crickets"]
		var v := float(App.settings["scene_sound" if own else k]) * duck
		if k == "rain" and not (scene and scene.info.has("window")):
			v = 0.0
		if own and (scene == null or str(scene.info.get("sound", "")) != k or App.passthrough):
			v = 0.0
		if k == "projector" and not screen.playing():
			v = 0.0
		p.volume_linear = lerpf(p.volume_linear, v * 0.7, clampf(dt * 2.0, 0.0, 1.0))


# ================= 同步觀看 =================
func state() -> Dictionary:
	var u: Node3D = App.main.user
	return {"h": hall, "sc": scene_of(hall), "s": seat, "u": Player.url, "ti": Player.title, "t": snappedf(Player.position(), 0.5) if Player.state != "playing" else snappedf(Player.position(), 2.0),
		"tt": snappedf(Player.position(), 0.1), "p": Player.state, "l": Player.layout, "y": snappedf(u.head_yaw(), 0.02), "x": snappedf(asin(clampf(u.look_dir().y, -1, 1)), 0.02),
		"cast": Player.showing_texture()}


var _sync_wait := 0.0


var _local_note := ""


func apply_state(d: Dictionary) -> void:
	var h := str(d.get("h", hall))
	if HALLS.has(h) and h != hall:
		load_hall(h)
	var sc := str(d.get("sc", ""))
	if sc != "" and sc != scene_of(hall) and HallScene.SCENES[hall].any(func(x): return x[0] == sc):
		set_scene(hall, sc)
	if h == "imax" and int(d.get("s", -1)) >= 0 and int(d.s) != seat and int(d.s) < scene.info.seats.size():
		go_seat(int(d.s))
	if not App.xr:
		App.main.user.follow_look(float(d.get("y", 0.0)), float(d.get("x", 0.0)), 0.35)
	var u := str(d.get("u", ""))
	var st := str(d.get("p", "idle"))
	if u != "" and u != Player.url and st in ["playing", "paused", "loading"]:
		if u.begins_with("http") or u.begins_with("res://") or u.begins_with("lib:"):
			Player.play({"title": str(d.get("ti", "")), "url": u, "fmt": str(d.get("l", ""))}, float(d.get("tt", 0.0)))
		elif _local_note != u:
			_local_note = u
			App.main._note("對方正在看自己裝置裡的「%s」，這裡無法播放。放進管理伺服器「我的影片」就能一起看。" % str(d.get("ti", "")).left(40), 8.0)
		return
	if u == "" and Player.active():
		Player.stop()
		return
	if Player.state in ["playing", "paused"]:
		if str(d.get("l", "")) != Player.layout and d.has("l"):
			Player.set_layout(str(d.l), "同步")
		if st == "paused" and Player.state == "playing":
			Player.pause()
		elif st == "playing" and Player.state == "paused":
			Player.resume()
		var off := absf(Player.position() - float(d.get("tt", 0.0)))
		var now := Time.get_ticks_msec() / 1000.0
		if off > 2.5 and now > _sync_wait:
			_sync_wait = now + 5.0
			Player.seek(float(d.tt) + (0.6 if st == "playing" else 0.0))
