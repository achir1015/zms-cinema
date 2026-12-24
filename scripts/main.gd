extends Node3D
## 主場景：影廳舞台、空間主畫面、App 視窗管理（開、關、搬移、縮放）、觀影控制列、語音動態教學、電腦版介面、自動測試。
## 測試參數（-- 之後）：--test --hall=vip|imax --open=<app> --press=<app>:<按鈕文字>;... --shot=<png> --wait=<秒> --tutor --tutor-fast
##   --play=<網址或檔案> --fmt=<格式> --pc-gaze=sim --user=<帳號> --no-server --server=<網址>

const SIZES := {        # App 視窗：[像素寬, 像素高, 公尺寬]
	"calib": [1600, 1000, 1.9], "report": [1300, 1000, 1.2], "account": [1200, 1200, 1.05],
	"settings": [1300, 1150, 1.15], "about": [1100, 1000, 0.95], "tutor": [1100, 900, 0.95],
	"theater": [1500, 1180, 1.35], "library": [1500, 1080, 1.35], "search": [1500, 1080, 1.35], "remote": [1300, 1080, 1.1],
	"seat": [1400, 1000, 1.2], "chat": [1000, 1100, 0.85], "cast": [1300, 1080, 1.15], "sync": [1000, 1000, 0.9], "ambience": [1100, 900, 0.95],
}

var env: Node3D
var user: Node3D
var stage: Stage
var launcher: Node3D
var keys: Panel3D                 # 虛擬鍵盤（輸入時才出現）
var bar: Panel3D                  # 觀影控制列（凝視光條叫出）
var windows: Array = []           # 開著的 Panel3D（最新在後）
var hud: CanvasLayer
var _sub: PanelContainer
var _sub_lbl: Label
var _status: Label
var _sub3d: Label3D
var _spot: Node3D                 # 教學聚光圈
var _drag := {}
var tutor_on := false
var _tutor_skip := false


func _ask_permissions() -> void:
	if not OS.has_feature("quest") and not str(OS.get_model_name()).contains("Quest"):
		return
	for p in ["com.oculus.permission.EYE_TRACKING", "com.oculus.permission.FACE_TRACKING", "horizonos.permission.EYE_TRACKING", "horizonos.permission.FACE_TRACKING"]:
		if not p in OS.get_granted_permissions():
			OS.request_permission(p)
			await get_tree().on_request_permissions_result


func _ready() -> void:
	get_tree().auto_accept_quit = OS.get_name() != "Windows"      # 關視窗時先走 bye()
	App.main = self
	if OS.get_name() == "Android":
		_ask_permissions()                # Quest Pro：眼動追蹤、臉部追蹤權限（第一次會詢問）；麥克風等按「說話」時才問
	var xri := XRServer.find_interface("OpenXR")
	App.xr = xri != null and xri.is_initialized() and not App.args.has("no-xr")
	if App.xr:
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		if App.is_mobile():
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED   # Quest：MSAA＋注視點渲染會讓顯示晶片逾時
	App.phone = not App.xr and App.is_mobile()
	if App.phone:
		get_window().content_scale_factor = 1.2        # 手機螢幕小：畫面上的按鈕、字幕放大
		App.settings.pc_gaze = "mouse"                 # 手機沒有滑鼠／眼動儀：手指就是眼睛
	env = preload("res://scripts/env.gd").new()
	env.name = "Env"
	add_child(env)
	user = preload("res://scripts/user.gd").new()
	user.name = "User"
	add_child(user)
	user.setup(App.xr)
	user.home_requested.connect(func(): if tutor_on: stop_tutorial() else: go_home())
	stage = Stage.new()
	stage.name = "Stage"
	add_child(stage)
	env.apply(str(App.settings.env))
	if App.args.has("scene"):
		App.settings["scene_" + App.arg("hall", "vip")] = App.arg("scene")
	stage.load_hall(App.arg("hall", str(App.settings.hall)))
	launcher = preload("res://scripts/launcher.gd").new()
	launcher.name = "Launcher"
	add_child(launcher)
	launcher.build()
	_build_pause_btn()
	_build_spot()
	if App.xr:
		_build_xr_subtitles()
	else:
		_build_hud()
	App.user_changed.connect(_on_user_changed)
	Snd.line_started.connect(func(_id, text): _show_sub(text))
	Snd.line_finished.connect(func(_id): _show_sub(""))
	_on_user_changed()
	_recenter.call_deferred()
	Hall.chat.connect(_on_chat)
	if stage.hall == "imax" and not App.test_mode and App.can("IMAX"):
		Hall.enter(int(App.settings.room))
	var xri2 := XRServer.find_interface("OpenXR")
	if App.xr and xri2 and xri2.has_signal("pose_recentered"):
		xri2.connect("pose_recentered", func(): recenter_view())
	if not App.test_mode:
		Updater.check.call_deferred()
		if not App.settings.tutorial_done:
			_first_run.call_deferred()
	_run_test.call_deferred()


func _recenter() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if App.xr:                                 # 等頭盔追蹤穩定，再把人放到座位上
		for i in 90:
			if user.xr_cam.transform.origin.length() > 0.05:
				break
			await get_tree().process_frame
		for i in 12:
			await get_tree().process_frame
	user.replace()
	launcher.recenter(user.head_pos(), user.head_yaw())


func _on_user_changed() -> void:
	launcher.apply_perms()
	env.apply(str(App.settings.env))
	_refresh_pause()
	refresh_pt_btn()
	for w in windows:
		_apply_lock(w)
		if w.ui.has_method("refresh_perms"):        # 權限變了：開著的設定頁立刻更新
			w.ui.refresh_perms()


func _apply_lock(w: Panel3D) -> void:
	var f := _func_of(w.app_id)
	if f != "" and App.level(f) < 1:
		w.set_lock("「%s」需要「%s」權限。\n目前使用者：%s（%s）" % [w.title, App.FUNC_NAMES.get(f, f), App.user_name(), App.role_name()])
	else:
		w.set_lock("")


func _func_of(id: String) -> String:
	for a in launcher.APPS:
		if a.id == id:
			return str(a.func)
	return ""


func _name_of(id: String) -> String:
	for a in launcher.APPS:
		if a.id == id:
			return str(a.name)
	return id


# ================= 視窗 =================

func open_app(id: String) -> Panel3D:
	for w in windows:
		if w.app_id == id:
			_place_front(w)
			windows.erase(w)
			windows.append(w)
			return w
	if not ResourceLoader.exists("res://scripts/apps/%s.gd" % id):
		return null
	var ui: Control = load("res://scripts/apps/%s.gd" % id).new()
	var sz: Array = SIZES.get(id, [1200, 900, 1.1])
	var w := Panel3D.make(self, ui, Vector2i(sz[0], sz[1]), sz[2], Vector3.ZERO, 0.0, _name_of(id), true)
	w.app_id = id
	if _windows_hidden:
		set_windows_hidden(false)
	_place_front(w)
	windows.append(w)
	while windows.size() > 3:
		close_window(windows[0])
	_apply_lock(w)
	launcher.set_shown(false)
	hide_bar()
	Snd.play("chime", 0.5)
	if ui.has_method("on_open") and _func_ok(id):
		ui.on_open()
	_keep_above_floor(w)
	if App.phone:                                   # 手機：視窗拉近一點，鏡頭自動轉去看它（手機視角較窄）
		w.global_position = user.head_pos().lerp(w.global_position, 0.75)
		face_head(w)
		user.look_at_point(w.global_position + w.global_transform.basis.y * w.meters.y * 0.2)
	# 每個 App 第一次開啟：真人語音簡介
	if not tutor_on and not App.test_mode and not App.settings.app_intro.get(id, false) and Snd.text_of("a_" + id) != "":
		App.settings.app_intro[id] = true
		App.save()
		Snd.say("a_" + id)
	print("OPEN ", id)
	return w


func _func_ok(id: String) -> bool:
	var f := _func_of(id)
	return f == "" or App.level(f) >= 1


func _place_front(w: Panel3D) -> void:
	var hp: Vector3 = user.head_pos()
	var yaw: float = user.head_yaw()
	var n := windows.size()
	if not windows.has(w) and n > 0:
		yaw += deg_to_rad(-28.0 * ((n + 1) / 2) * (1 if n % 2 == 1 else -1))
	var dist := 1.45 + w.meters.x * 0.15
	if not App.xr:
		dist = maxf(w.meters.y * 1.22, w.meters.x * 0.72)       # 電腦版：視窗占畫面高度約八成，字才夠大
	var p := hp + Vector3(-sin(yaw), 0, -cos(yaw)) * dist
	p.y = hp.y - (0.08 if App.xr else 0.05)
	if not App.xr:                                    # 電腦版：正對鏡頭（IMAX 座位抬頭看銀幕，視窗跟著抬高）
		var d: Vector3 = user.look_dir()
		p = hp + Vector3(-sin(yaw) * Vector2(d.x, d.z).length(), d.y - 0.03, -cos(yaw) * Vector2(d.x, d.z).length()).normalized() * dist
	w.global_position = p
	w.look_at(hp + (p - hp) * 2.0, Vector3.UP)


## 視窗不可埋進地板（坐著時頭比較低，往下移的控制面板會穿過虛擬客廳的地板）
func _keep_above_floor(w: Panel3D) -> void:
	var b := w.global_transform.basis
	var half_h: float = absf((b * Vector3(0, w.meters.y * 0.5, 0)).y)
	var low := w.global_position.y - half_h
	var floor_y := 0.25
	if low < floor_y:
		w.global_position.y += floor_y - low
		face_head(w)


## 視窗正對眼睛（含上下角度，但不歪斜）
func face_head(w: Node3D) -> void:
	var hp: Vector3 = user.head_pos()
	var p := w.global_position
	if p.distance_to(hp) > 0.05:
		w.look_at(p + (p - hp), Vector3.UP)


## 打開虛擬鍵盤；按「送出」時呼叫 cb(文字)。像真的鍵盤一樣斜躺，看著捏、停留或用食指戳都可以
func ask_text(prompt: String, init: String, cb: Callable, mode := "") -> void:
	close_keys()
	var k := EyeKeys.new()
	keys = Panel3D.make(self, k, Vector2i(1500, 760), 0.62 if App.xr else 0.76, Vector3.ZERO, 0.0, "鍵盤")
	keys.app_id = "keys"
	k.open(prompt, init, mode if mode != "" else str(App.settings.kb_mode))
	k.submitted.connect(func(t): close_keys(); cb.call(t))
	var y: float = user.head_yaw()
	var hp: Vector3 = user.head_pos()
	# 頭盔：放在伸手可及的桌面上方，食指直接戳；電腦版：畫面下方
	keys.global_position = hp + Vector3(-sin(y), 0, -cos(y)) * (0.50 if App.xr else 0.86) + Vector3(0, -0.33 if App.xr else -0.235, 0)
	face_head(keys)
	if _typebar:
		_typebar.visible = true
		_type.text = init
		_type.placeholder_text = prompt + "（可直接用鍵盤打字，Enter 送出）"
		_type.grab_focus()


## 遠端鍵盤：打的字直接送到投放中的電腦視窗
func remote_keys(id: String, t: String) -> void:
	if not Cast.control:
		Cast.send_input(id, {"t": "key", "k": "esc"})      # 只會顯示「禁止」的說明，不會送出
		return
	close_keys()
	var k := EyeKeys.new()
	k.remote = Cast.send_input.bind()
	k.remote_id = id
	keys = Panel3D.make(self, k, Vector2i(1500, 1010), 0.62 if App.xr else 0.55, Vector3.ZERO, 0.0, "鍵盤")
	keys.app_id = "keys"
	k.open("正在操作：" + t.left(30), "", str(App.settings.kb_mode))
	var y: float = user.head_yaw()
	keys.global_position = user.head_pos() + Vector3(-sin(y), 0, -cos(y)) * (0.50 if App.xr else 0.86) + Vector3(0, -0.36 if App.xr else -0.25, 0)
	face_head(keys)


func close_keys() -> void:
	if keys and is_instance_valid(keys):
		keys.queue_free()
	keys = null
	if _typebar:
		_typebar.visible = false
		_type.release_focus()


func typing() -> bool:
	return _type != null and _type.has_focus()


var _typebar: PanelContainer
var _type: LineEdit


## 重新開啟（內容要更新時）
func reopen_app(id: String) -> void:
	for w in windows.duplicate():
		if w.app_id == id:
			windows.erase(w)
			w.queue_free()
	open_app(id)


func close_window(w: Panel3D) -> void:
	if not is_instance_valid(w):
		return
	if w.app_id == "cast" and not w in windows:       # 銀幕兩側的投放視窗
		Cast.close_panel(w)
		return
	if w.ui.has_method("on_close"):
		w.ui.on_close()
	windows.erase(w)
	w.queue_free()
	if windows.is_empty():
		if Player.state in ["playing", "paused", "loading"]:
			watch_mode()                          # 正在看片：收起就回到影片，不要跳出主畫面
		else:
			go_home()


## 免手模式切換：用字幕告訴使用者怎麼不用手也能點選
func hands_free_changed(on: bool) -> void:
	if tutor_on:
		return
	if on:
		_show_sub("沒有偵測到手：已改用「注視停留」——看著按鈕約 %.1f 秒就會點選（會出現進度圈）。也可以刻意閉眼約半秒再張開來點選。" % user.dwell_time())
	else:
		_show_sub("偵測到手了：捏一下手指就能點選。")
	_sub_expire(7.0)


func tab_click(key: String) -> void:
	match key:
		"apps": go_home()
		"pass": toggle_passthrough()
		"user": open_app("account")
		"tutor": start_tutorial()


var _windows_hidden := false
var _panel_btn: Button


func set_windows_hidden(h: bool) -> void:
	_windows_hidden = h
	for w in windows:
		w.visible = not h
		for a in w.find_children("*", "Area3D", true, false):
			if h:
				if not a.has_meta("layer0"):
					a.set_meta("layer0", a.collision_layer)
				a.collision_layer = 0
			elif a.has_meta("layer0"):
				a.collision_layer = a.get_meta("layer0")
				a.remove_meta("layer0")
	if _panel_btn:
		_panel_btn.visible = App.phone and not windows.is_empty()
		_panel_btn.text = "顯示面板" if h else "收起面板"


## 回正：把目前面對的方向當成正前方，坐回座位的正確位置與高度
func recenter_view() -> void:
	user.replace()
	launcher.recenter(user.head_pos(), user.head_yaw())


## 關閉程式。Windows 上引擎最後釋放顯示驅動（Intel Vulkan）時偶爾會當掉（堆積損毀 c0000374），
## 所以自己先存檔、停影片與投放，再直接結束，不走引擎的收尾。伺服器會發現本程式不在了而自行正常關閉。
var _leaving := false


func bye() -> void:
	if _leaving:
		return
	_leaving = true
	Eye.stop_tobii()
	stage.stop_movie()
	Cast.close_all()
	Player.stop(false)
	App.save()
	if OS.get_name() != "Windows":
		get_tree().quit()
		return
	await get_tree().create_timer(0.25).timeout          # 讓離線通知送出去
	OS.kill(OS.get_process_id())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and OS.get_name() == "Windows":
		bye()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_home()                                    # 手機返回鍵／返回手勢＝回主畫面


func go_home() -> void:
	if App.phone:
		user.level_view()
		if _windows_hidden:
			set_windows_hidden(false)
	if not tutor_on:
		Snd.stop_voice()
	hide_bar()
	launcher.recenter(user.head_pos(), user.head_yaw())
	launcher.set_shown(true)
	for w in windows.duplicate():
		if w.ui.has_method("on_close"):
			w.ui.on_close()
		w.queue_free()
	windows.clear()
	close_keys()


## 換座位／換影廳後，主畫面移到面前；開著的視窗關掉
func relayout() -> void:
	for w in windows:
		_place_front(w)
	if launcher and launcher.shown:
		launcher.recenter(user.head_pos(), user.head_yaw())
	if bar:
		_place_bar()


## 專心看電影：收起主畫面與所有視窗
func watch_mode() -> void:
	launcher.set_shown(false)
	for w in windows.duplicate():
		if w.ui.has_method("on_close"):
			w.ui.on_close()
		w.queue_free()
	windows.clear()
	close_keys()
	hide_bar()


func ui_open() -> bool:
	return launcher.shown or not windows.is_empty() or bar != null or is_instance_valid(keys) or tutor_on


# ================= 觀影控制列 =================
func show_bar() -> void:
	if bar:
		return
	bar = Panel3D.make(self, QuickBar.new(), Vector2i(1700, 320), 1.3, Vector3.ZERO, 0.0, "控制列")
	bar.app_id = "bar"
	_place_bar()


func _place_bar() -> void:
	var hp: Vector3 = user.head_pos()
	var d: Vector3 = (stage.wake.global_position - hp)
	var pitch := clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.45, 0.2) - 0.02
	var yaw: float = atan2(-d.x, -d.z)
	bar.global_position = hp + Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * 1.45
	face_head(bar)


func hide_bar() -> void:
	if bar:
		bar.queue_free()
		bar = null


## 手把搖桿左右：主畫面換頁；觀影時快轉／倒轉
var _stick_t := 0.0


func stick(x: float, dt: float) -> void:
	if launcher.shown:
		wheel(-x * 0.08)
		return
	_stick_t -= dt
	if _stick_t <= 0.0 and Player.active():
		_stick_t = 0.6
		Player.seek(Player.position() + signf(x) * 10.0)
		_note(Player.hms(Player.position() + signf(x) * 10.0), 1.5)


func _on_chat(m: Dictionary) -> void:
	if m.get("mine", false) or window("chat") or window("seat") or not bool(App.settings.chat_popup) or tutor_on or Snd.speaking():
		return
	_note("［%s］%s" % [m.n, m.m], 4.0)


func window(id: String) -> Panel3D:
	if id == "keys":
		return keys
	for w in windows:
		if w.app_id == id:
			return w
	return null


func show_cursor() -> bool:
	return App.xr or Eye.source != "mouse"


# ================= 拖曳（移動視窗、縮放、翻頁） =================

func start_drag(w, kind: String) -> void:
	var ray: Array = user.drag_ray()
	_drag_done_moved = false
	_drag = {"kind": kind, "w": w, "ray0": ray, "hand0": user.pinch_pos(), "moved": 0.0, "yaw_prev": _ray_yaw(ray)}
	if w:
		_drag.pos0 = (w as Panel3D).global_position
		_drag.width0 = (w as Panel3D).width_m()


func on_press_begin(_hit) -> bool:
	return false


func on_press_end() -> void:
	if _drag.get("kind", "") == "phone" and is_instance_valid(_drag.w):
		(_drag.w as Panel3D).ui.drop()
	if _drag.get("kind", "") == "carousel":
		launcher.snap_page()
	_drag_done_moved = float(_drag.get("moved", 0.0)) > 0.04
	_drag = {}


var _drag_done_moved := false


func drag_moved() -> bool:
	return _drag_done_moved or float(_drag.get("moved", 0.0)) > 0.04


func _ray_yaw(ray: Array) -> float:
	var d: Vector3 = ray[1]
	return atan2(-d.x, -d.z)


func _update_drag() -> void:
	if _drag.is_empty():
		return
	var ray: Array = user.drag_ray()
	var hp: Vector3 = user.head_pos()
	var hand = user.pinch_pos()
	var hand0 = _drag.hand0
	match str(_drag.kind):
		"phone":
			(_drag.w as Panel3D).ui.drag_to(hand, ray)
		"carousel":
			var dy: float
			if hand != null and hand0 != null:
				var local: Vector3 = ((hand as Vector3) - (hand0 as Vector3)).rotated(Vector3.UP, -launcher.rotation.y)
				dy = local.x * 120.0 - float(_drag.get("acc", 0.0))
				_drag.acc = local.x * 120.0
			else:
				var y := _ray_yaw(ray)
				dy = -rad_to_deg(wrapf(y - float(_drag.yaw_prev), -PI, PI)) * 1.6
				_drag.yaw_prev = y
			launcher.scroll_by(dy)
			_drag.moved = float(_drag.moved) + absf(dy) * 0.01
		"move":
			var w: Panel3D = _drag.w
			if not is_instance_valid(w):
				return
			var dist := maxf(0.6, (_drag.pos0 as Vector3).distance_to(hp))
			var target: Vector3
			if hand != null and hand0 != null:
				target = _drag.pos0 + (hand - hand0) * 3.0
				target = hp + (target - hp).normalized() * dist
			else:
				target = ray[0] + (ray[1] as Vector3) * dist + Vector3(0, w.meters.y * w.scale.y / 2 + 0.05, 0)
			_drag.moved = (target - w.global_position).length() + float(_drag.moved)
			w.global_position = w.global_position.lerp(target, 0.5)
			w.look_at(hp + (w.global_position - hp) * 2.0, Vector3.UP)
		"resize":
			var w: Panel3D = _drag.w
			if not is_instance_valid(w):
				return
			var k := 1.0
			if hand != null and hand0 != null:
				var local: Vector3 = w.global_transform.basis.inverse() * ((hand as Vector3) - (hand0 as Vector3))
				k = 1.0 + (local.x - local.y) * 2.0
			else:
				var plane := Plane(w.global_transform.basis.z, w.global_position)
				var p0 = plane.intersects_ray(_drag.ray0[0], _drag.ray0[1])
				var p1 = plane.intersects_ray(ray[0], ray[1])
				if p0 != null and p1 != null:
					var c := w.global_position
					k = maxf(0.2, (p1 - c).length() / maxf(0.05, (p0 - c).length()))
			w.set_width(float(_drag.width0) * k)
			_drag.moved = 1.0


func wheel(amount: float) -> void:
	if launcher.shown:
		launcher.scroll_by(-amount * 25.0)
		_wheel_snap_t = 0.35
	elif Player.active() and not ui_open():
		App.settings.movie_volume = clampf(float(App.settings.movie_volume) + amount * 0.05, 0.0, 1.0)
		_note("音量 %d%%" % int(round(float(App.settings.movie_volume) * 100)), 1.2)


var _wheel_snap_t := 0.0


var _dwell_ring: MeshInstance3D
var pause_btn: Node3D
var pause_area: Area3D
var _pause_lbl: Label3D
var _pause_disc: MeshInstance3D


## 「暫停／繼續 注視點選」按鈕：免手時眼睛想休息、只是瀏覽，就看著它暫停，避免誤點
func _build_pause_btn() -> void:
	pause_btn = Node3D.new()
	pause_btn.top_level = true
	pause_btn.visible = false
	add_child(pause_btn)
	_pause_disc = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.095
	cm.bottom_radius = 0.095
	cm.height = 0.01
	_pause_disc.mesh = cm
	_pause_disc.rotation.x = PI / 2
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.14, 0.18, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = true
	m.render_priority = 5
	_pause_disc.material_override = m
	pause_btn.add_child(_pause_disc)
	_pause_lbl = Label3D.new()
	_pause_lbl.font = load("res://assets/fonts/ui_font.tres")
	_pause_lbl.font_size = 34
	_pause_lbl.pixel_size = 0.00075
	_pause_lbl.position.z = 0.01
	_pause_lbl.no_depth_test = true
	_pause_lbl.render_priority = 6
	_pause_lbl.outline_size = 10
	pause_btn.add_child(_pause_lbl)
	pause_area = Area3D.new()
	pause_area.collision_layer = 4
	pause_area.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.2, 0.2, 0.03)
	cs.shape = bs
	pause_area.add_child(cs)
	pause_btn.add_child(pause_area)
	pause_area.set_meta("on_click", func():
		if App.level("HAND") < 1:
			_note("管理員沒有開放「偵測雙手」給這個帳號，目前用注視停留、眨眼或手把操作。")
			return
		App.settings.hands_on = not App.settings.hands_on
		App.save()
		Snd.play("chime", 0.6)
		hands_note()
		_refresh_pause())
	pause_area.set_meta("on_hover", func(on: bool): _pause_disc.scale = Vector3.ONE * (1.15 if on else 1.0))
	_refresh_pause()
	_build_pt_btn()


func _note(t: String, secs := 6.0) -> void:
	if tutor_on:                              # 教學中：不要蓋掉教學字幕
		return
	_show_sub(t)
	_sub_expire(secs)


func hands_note() -> void:
	_note("偵測雙手：使用。手在鏡頭前時用捏合點選；雙手放下 3 秒會自動改用注視停留。" if App.settings.hands_on else "偵測雙手：禁止。手放在哪裡都沒關係，看著目標約 %.1f 秒就會點選。" % user.dwell_time())


var _pt_btn: Node3D
var _pt_lbl: Label3D
var _pt_area: Area3D


## 「通透模式 開／關」按鈕（只在頭盔上顯示，跟「暫停偵測雙手」並排在右邊）
func _build_pt_btn() -> void:
	_pt_btn = Node3D.new()
	pause_btn.add_child(_pt_btn)
	_pt_btn.position = Vector3(-0.23, 0, 0)
	var disc := MeshInstance3D.new()
	disc.mesh = _pause_disc.mesh
	disc.rotation.x = PI / 2
	disc.material_override = _pause_disc.material_override
	_pt_btn.add_child(disc)
	_pt_lbl = Label3D.new()
	_pt_lbl.font = load("res://assets/fonts/ui_font.tres")
	_pt_lbl.font_size = 34
	_pt_lbl.pixel_size = 0.00075
	_pt_lbl.position.z = 0.01
	_pt_lbl.no_depth_test = true
	_pt_lbl.render_priority = 6
	_pt_lbl.outline_size = 10
	_pt_btn.add_child(_pt_lbl)
	_pt_area = Area3D.new()
	_pt_area.collision_layer = 4
	_pt_area.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.2, 0.2, 0.03)
	cs.shape = bs
	_pt_area.add_child(cs)
	_pt_btn.add_child(_pt_area)
	_pt_area.set_meta("on_click", func():
		toggle_passthrough())
	_pt_area.set_meta("on_hover", func(on: bool): disc.scale = Vector3.ONE * (1.15 if on else 1.0))
	refresh_pt_btn()


func toggle_passthrough() -> void:
	if not App.pass_allowed():
		_note("管理員沒有開放「通透模式」給這個帳號。")
		return
	var on: bool = not bool(env.call("is_passthrough"))
	env.call("set_passthrough", on)
	Snd.play("chime", 0.6)
	_note(("通透模式：使用。看得到真實房間，銀幕浮在您的房間裡。" if App.passthrough else "這台裝置沒有通透鏡頭，要戴上 Quest 頭盔才看得到真實房間。") if on else "通透模式：禁止。回到虛擬影廳。", 5.0)
	refresh_pt_btn()


func refresh_pt_btn() -> void:
	if _pt_lbl == null:
		return
	var on: bool = bool(env.call("is_passthrough"))
	_pt_lbl.text = "通透模式\n使用中" if on else "通透模式\n禁止"
	_pt_lbl.modulate = Color(0.45, 1.0, 0.75) if on else Color(1, 1, 1)
	_pt_btn.visible = App.xr
	_pt_area.collision_layer = 4 if App.xr else 0


func _refresh_pause() -> void:
	if _pause_lbl == null:
		return
	var on: bool = App.hands_allowed()
	_pause_lbl.text = "偵測雙手\n使用中" if on else "偵測雙手\n禁止"
	_pause_lbl.modulate = Color(0.45, 1.0, 0.75) if on else Color(1.0, 0.8, 0.35)


func _update_pause_btn(dt: float) -> void:
	if pause_btn == null:
		return
	var show: bool = App.xr and (ui_open() or not Player.active())      # 專心看電影時藏起來；叫出控制列就會出現
	pause_btn.visible = show
	pause_area.collision_layer = 4 if show else 0
	if _pt_area:
		_pt_area.collision_layer = 4 if show and App.xr else 0
	if not show:
		return
	# 跟著頭慢慢移動，停在正前方偏下（低頭就看得到，平常不擋視線）
	var hp: Vector3 = user.head_pos()
	var yaw: float = user.head_yaw()
	yaw += deg_to_rad(37.0)                              # 放左下角，不擋銀幕與鍵盤
	var want := hp + Vector3(-sin(yaw), 0, -cos(yaw)) * 0.9 + Vector3(0, -0.46, 0)
	if pause_btn.global_position.distance_to(want) > 0.35 or not pause_btn.has_meta("placed"):
		pause_btn.set_meta("placed", true)
		pause_btn.set_meta("target", want)
	var tgt: Vector3 = pause_btn.get_meta("target", want)
	pause_btn.global_position = pause_btn.global_position.lerp(tgt, clampf(dt * 2.5, 0, 1)) if pause_btn.global_position != Vector3.ZERO else tgt
	pause_btn.look_at(hp, Vector3.UP)
	pause_btn.rotate_object_local(Vector3.UP, PI)
var _dwell_seen := 0


## 注視停留進度（3D 圖示）：光圈從大縮小，縮到圖示大小就點下去
func show_dwell(obj: Area3D, k: float) -> void:
	if _dwell_ring == null:
		_dwell_ring = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.105
		tm.outer_radius = 0.118
		tm.rings = 48
		_dwell_ring.mesh = tm
		var m := Kit.emit(Ui.TEAL, 2.0)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.no_depth_test = true
		_dwell_ring.material_override = m
		_dwell_ring.top_level = true
		add_child(_dwell_ring)
	if obj == null or k <= 0.0:
		_dwell_ring.visible = false
		return
	_dwell_seen = Engine.get_process_frames()
	var p: Node3D = obj.get_parent() as Node3D
	_dwell_ring.visible = true
	_dwell_ring.global_position = p.global_position + p.global_transform.basis.z * 0.02
	_dwell_ring.global_basis = p.global_basis.scaled(Vector3.ONE * lerpf(1.6, 1.0, k)) * Basis(Vector3.RIGHT, PI / 2)
	(_dwell_ring.material_override as StandardMaterial3D).albedo_color.a = lerpf(0.3, 1.0, k)


# ================= 每格 =================

func _process(dt: float) -> void:
	if _panel_btn:
		_panel_btn.visible = not windows.is_empty()
	_update_pause_btn(dt)
	if _dwell_ring and _dwell_ring.visible and Engine.get_process_frames() - _dwell_seen > 2:
		_dwell_ring.visible = false
	_update_drag()
	if _wheel_snap_t > 0.0:
		_wheel_snap_t -= dt
		if _wheel_snap_t <= 0.0:
			launcher.snap_page()
	if _status:
		_status.text = "使用者：%s（%s）　眼睛：%s　%s%s" % [App.user_name(), App.role_name(), Eye.source_text(),
			"已連線伺服器" if Net.is_online() else "單機模式", "　有新版本！" if Updater.has_update else ""]
	if _sub3d and _sub3d.visible:
		var hp: Vector3 = user.head_pos()
		# 鎖在頭上：跟著頭的方向（含歪頭）一起轉，字幕永遠在視野下方、對眼睛來說是水平的
		var hb: Basis = user.head.global_transform.basis.orthonormalized()
		var want := hp + hb * Vector3(0, -0.50, -1.15)
		_sub3d.global_position = _sub3d.global_position.lerp(want, clampf(dt * 12.0, 0, 1))
		_sub3d.global_basis = _sub3d.global_basis.orthonormalized().slerp(hb, clampf(dt * 12.0, 0, 1))
	if _spot.visible:
		_spot.scale = Vector3.ONE * float(_spot.get_meta("s", 1.0)) * (1.0 + 0.06 * sin(Time.get_ticks_msec() / 150.0))


# ================= 電腦版介面 =================

func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Ui.theme()
	hud.add_child(root)
	var tl := PanelContainer.new()
	tl.add_theme_stylebox_override("panel", Ui.card(Color(0.1, 0.11, 0.12, 0.7), 18, 12))
	tl.position = Vector2(12, 12)
	root.add_child(tl)
	var tv := Ui.vbox(tl, 2)
	var th := Ui.hbox(tv, 8)
	var ic := TextureRect.new()
	ic.texture = load("res://icon.png")
	ic.custom_minimum_size = Vector2(34, 34)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	th.add_child(ic)
	Ui.label(th, App.APP_NAME + ("（手機陪伴版）" if App.phone else ""), 22, Color.WHITE)
	_status = Ui.label(tv, "", 15, Ui.MUTED)
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 8)
	root.add_child(tr)
	Ui.button(tr, "主畫面", go_home, 18)
	if App.phone:
		_panel_btn = Ui.button(tr, "收起面板", func(): set_windows_hidden(not _windows_hidden), 18)
		_panel_btn.visible = false
		Ui.button(tr, "◎ 回正", recenter_view, 18)
	Ui.button(tr, "語音教學", start_tutorial, 18, Ui.WARM)
	Ui.button(tr, "設定", func(): open_app("settings"), 18)
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_typebar = PanelContainer.new()
	_typebar.add_theme_stylebox_override("panel", Ui.card(Color(0.05, 0.06, 0.08, 0.9), 16, 10))
	_typebar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_typebar.position = Vector2(-330, 84)
	_typebar.visible = false
	root.add_child(_typebar)
	_type = LineEdit.new()
	_type.custom_minimum_size = Vector2(640, 40)
	_type.add_theme_font_size_override("font_size", 22)
	_typebar.add_child(_type)
	_type.text_changed.connect(func(t):
		if keys:
			(keys.ui as EyeKeys).set_text(t))
	_type.text_submitted.connect(func(t):
		if keys and t.strip_edges() != "":
			(keys.ui as EyeKeys).set_text(t)
			(keys.ui as EyeKeys)._submit())
	var help_t := "滑鼠＝眼睛（看哪裡）　左鍵＝捏一下（點選）　右鍵拖曳＝轉頭　滾輪＝音量　看銀幕下方光條＝控制列　P＝暫停　Esc＝主畫面"
	if App.phone:
		help_t = "手指點哪裡＝看哪裡＋點選　按住拖曳＝翻頁／搬移　轉動手機或兩指拖曳＝轉頭　放開手指＝用中央準心看"
	var help := Ui.label(root, help_t, 15, Color.WHITE)
	help.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	help.add_theme_constant_override("outline_size", 5)
	help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help.position = Vector2(14, -30)
	_sub = PanelContainer.new()
	_sub.add_theme_stylebox_override("panel", Ui.card(Color(0.05, 0.06, 0.08, 0.85), 22, 18))
	_sub.custom_minimum_size = Vector2(900, 0)
	if App.phone:                                   # 手機：字幕放上方，不擋住視窗
		_sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_sub.position = Vector2(-450, 70)
	else:
		_sub.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_sub.position = Vector2(-450, -175)
	_sub.visible = false
	root.add_child(_sub)
	var sv := Ui.vbox(_sub, 8)
	_sub_lbl = Ui.label(sv, "", 24, Color.WHITE, true)
	_sub_lbl.custom_minimum_size.x = 850.0        # 先給寬度，自動換行才算得出正確高度
	var skip := Ui.button(sv, "跳過教學", stop_tutorial, 18)
	skip.size_flags_horizontal = Control.SIZE_SHRINK_END
	skip.name = "Skip"


var _sub_bg: MeshInstance3D


func _build_xr_subtitles() -> void:
	_sub3d = Label3D.new()
	_sub3d.font = load("res://assets/fonts/ui_font.tres")
	_sub3d.font_size = 40
	_sub3d.pixel_size = 0.0014
	_sub3d.width = 860
	_sub3d.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_sub3d.outline_size = 14
	_sub3d.outline_modulate = Color(0, 0, 0, 0.85)
	_sub3d.no_depth_test = true
	_sub3d.render_priority = 10
	_sub3d.visible = false
	add_child(_sub3d)
	# 字幕底板：圓角深色玻璃，後面有圖示或控制列時也看得清楚
	_sub_bg = MeshInstance3D.new()
	_sub_bg.mesh = QuadMesh.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, depth_test_disabled, shadows_disabled, blend_mix;\nuniform vec2 size = vec2(1.0, 0.2);\nvoid fragment(){ vec2 p = (UV - 0.5) * size; vec2 q = abs(p) - size * 0.5 + 0.035; float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.035; float a = clamp(0.5 - d / 0.0015, 0.0, 1.0); float rim = clamp(1.0 - abs(d + 0.0016) / 0.0016, 0.0, 1.0) * mix(0.5, 0.1, UV.y); ALBEDO = mix(vec3(0.012, 0.016, 0.026), vec3(0.8), rim); ALPHA = a * 0.86; }"
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.render_priority = 8
	_sub_bg.material_override = sm
	_sub_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sub_bg.position.z = -0.004
	_sub3d.add_child(_sub_bg)


## 時間到就收掉目前這句提示（期間換成別句就不動它；剛好在講話也照收）
func _sub_expire(secs: float) -> void:
	var n := _sub_n
	get_tree().create_timer(secs).timeout.connect(func():
		if _sub_n == n and not tutor_on:
			_show_sub(""))


var _sub_n := 0


func _show_sub(text: String) -> void:
	_sub_n += 1
	var on := text != "" and bool(App.settings.subtitles)
	if _sub:
		_sub.visible = on
		_sub_lbl.text = text
		if not App.phone:                    # 虛擬鍵盤開著時，字幕移到上方，不蓋住鍵盤
			var top := is_instance_valid(keys)
			var vp := get_viewport().get_visible_rect().size
			_sub.set_anchors_preset(Control.PRESET_TOP_LEFT)
			_sub.size = Vector2(900, 0)
			_sub.position = Vector2((vp.x - 900.0) / 2.0, 150.0 if top else vp.y - 175.0)
			(func():                             # 文字換行後才知道高度：貼齊下緣
				_sub.size = Vector2(900, 0)
				if not is_instance_valid(keys):
					_sub.position.y = vp.y - _sub.size.y - 22.0).call_deferred()
		(_sub.find_child("Skip", true, false) as Control).visible = tutor_on
	if _sub3d:
		_sub3d.visible = on
		_sub3d.text = text
		var f: Font = _sub3d.font
		var ts := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, _sub3d.width, _sub3d.font_size, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_GRAPHEME_BOUND)
		var bs := (ts + Vector2(64, 40)) * _sub3d.pixel_size
		(_sub_bg.mesh as QuadMesh).size = bs
		(_sub_bg.material_override as ShaderMaterial).set_shader_parameter("size", bs)


# ================= 語音動態教學 =================
## 每一步：念一句真人語音，聚光圈移到要看的地方，模擬眼動（虛擬示範）的視線點也會移過去，必要時自動示範操作。

const TUTOR := [
	{"id": "t01", "at": "home"},
	{"id": "t02", "at": "win:theater", "do": "open:theater"},
	{"id": "t03", "at": "win:library", "do": "open:library"},
	{"id": "t04", "at": "win:search", "do": "open:search"},
	{"id": "t05", "at": "keys", "do": "keys"},
	{"id": "t06", "at": "screen", "do": "demo"},
	{"id": "t07", "at": "wake", "do": "none"},
	{"id": "t08", "at": "bar", "do": "bar"},
	{"id": "t09", "at": "icon:cast", "do": "home", "hover": "cast"},
	{"id": "t10", "at": "phone", "do": "watch"},
	{"id": "t11", "at": "bell", "do": "bell"},
	{"id": "t12", "at": "screen", "do": "imax"},
	{"id": "t13", "at": "win:chat", "do": "open:chat"},
	{"id": "t14", "at": "icon:sync", "do": "vip", "hover": "sync"},
	{"id": "t15", "at": "home"},
]


func _first_run() -> void:
	await get_tree().create_timer(1.5).timeout
	start_tutorial()


func start_tutorial() -> void:
	if tutor_on:
		return
	var hall0 := stage.hall
	stage.load_hall("vip")
	go_home()
	launcher.go_page(0)
	tutor_on = true
	_tutor_skip = false
	_skip_btn()
	user.frozen = not App.xr
	var fast := App.args.has("tutor-fast")
	var prev_sim = App.settings.pc_gaze
	if not App.xr:
		App.settings.pc_gaze = "sim"          # 電腦版：用模擬眼動示範「視線移到哪裡」
	for st in TUTOR:
		if _tutor_skip:
			break
		var target := _do_step(st)
		_spot_at(target)
		if target != Vector3.INF and not App.xr:
			Eye.demo_target = user.screen_point(target)
		Snd.say(st.id)
		if fast:
			await get_tree().create_timer(0.7).timeout
			if App.args.has("shot-tutor"):
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(App.arg("shot-tutor") + "_%s.png" % st.id)
			Snd.stop_voice()
		else:
			await Snd.line_finished
			await get_tree().create_timer(0.5).timeout
	Eye.demo_target = null
	App.settings.pc_gaze = prev_sim
	_spot.visible = false
	for a in launcher.icons:
		(launcher.icons[a] as Node3D).set_meta("hover", false)
	_show_sub("")
	tutor_on = false
	if is_instance_valid(_skip3d):
		_skip3d.queue_free()
	user.frozen = false
	Player.stop()
	stage.load_hall(hall0)
	go_home()
	App.settings.tutorial_done = true
	App.save()
	print("TUTOR_DONE spoken=", Snd.spoken_log.size())


var _skip3d: Node3D


## 頭盔裡的「跳過教學」：固定在右前方（手把 B／Y、捏合、注視停留都能按）
func _skip_btn() -> void:
	if not App.xr and not App.args.has("skip3d"):
		return
	_skip3d = Node3D.new()
	add_child(_skip3d)
	var yaw: float = user.head_yaw() - deg_to_rad(43.0)
	_skip3d.position = user.head_pos() + Basis(Vector3.UP, yaw) * Vector3(0, -0.12, -1.25)
	_skip3d.rotation.y = yaw
	var disc := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.36, 0.11)
	disc.mesh = q
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, depth_test_disabled, shadows_disabled, blend_mix;\nuniform float hot = 0.0;\nvoid fragment(){ vec2 p = (UV - 0.5) * vec2(0.36, 0.11); float d = length(vec2(max(abs(p.x) - 0.125, 0.0), p.y)) - 0.054; ALBEDO = mix(vec3(0.05, 0.22, 0.27), vec3(0.08, 0.42, 0.48), hot); ALPHA = clamp(0.5 - d / 0.0015, 0.0, 1.0) * 0.95; }"
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = 5
	disc.material_override = m
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skip3d.add_child(disc)
	var l := Label3D.new()
	l.font = load("res://assets/fonts/ui_font.tres")
	l.text = "跳過教學"
	l.font_size = 44
	l.pixel_size = 0.001
	l.position.z = 0.004
	l.no_depth_test = true
	l.render_priority = 6
	_skip3d.add_child(l)
	var a := Area3D.new()
	a.collision_layer = 4
	a.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.38, 0.13, 0.03)
	cs.shape = bs
	a.add_child(cs)
	_skip3d.add_child(a)
	a.set_meta("on_click", stop_tutorial)
	a.set_meta("on_hover", func(on: bool): m.set_shader_parameter("hot", 1.0 if on else 0.0))


func stop_tutorial() -> void:
	_tutor_skip = true
	Snd.stop_voice()


func _do_step(st: Dictionary) -> Vector3:
	for a in launcher.icons:
		(launcher.icons[a] as Node3D).set_meta("hover", false)
	var d := str(st.get("do", ""))
	if d.begins_with("open:") or d == "keys":              # 一次只留一個視窗，畫面才清楚
		watch_mode()
	if d.begins_with("open:"):
		open_app(d.substr(5))
	elif d == "home":
		go_home()
	elif d == "keys":
		open_app("search")
		ask_text("輸入片名、關鍵字或網址", "", func(_t): pass)
	elif d == "demo":
		watch_mode()
		if not Catalog.films.is_empty():
			Player.play(Catalog.films[0])
	elif d == "bar":
		show_bar()
	elif d == "watch":
		stage.stop_movie()
		watch_mode()
	elif d == "bell":
		stage.ring_bell()
	elif d == "imax":
		watch_mode()
		stage.load_hall("imax")
	elif d == "vip":
		stage.load_hall("vip")
		go_home()
	if st.has("hover"):
		(launcher.icons[st.hover] as Node3D).set_meta("hover", true)
	var at := str(st.at)
	if at == "home":
		return Vector3.INF
	if at.begins_with("icon:"):
		var id := at.substr(5)
		launcher.go_page(launcher.page_of(id))
		return launcher.icon_pos(id)
	if at == "screen":
		return stage.screen.global_position
	if at == "wake":
		return stage.wake.global_position
	if at == "bar":
		return bar.global_position if bar else Vector3.INF
	if at == "phone":
		return stage.phone.global_position if stage.phone else Vector3.INF
	if at == "bell":
		return Stage.BELL
	if at == "keys":
		return keys.global_position if keys else Vector3.INF
	if at == "tabs":
		return launcher.tabs.global_position
	if at.begins_with("tab:"):
		return launcher.tab_area(at.substr(4)).global_position
	var w := window(at.get_slice(":", 1))
	if w:
		if at.begins_with("bar:"):
			return w.bar.global_position
		if at.begins_with("grip:"):
			return w.grip.global_position
		return w.global_position
	return Vector3.INF


func _build_spot() -> void:
	_spot = Node3D.new()
	add_child(_spot)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.12
	tm.outer_radius = 0.135
	ring.mesh = tm
	ring.rotation_degrees.x = 90
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.78, 0.25)
	m.no_depth_test = true
	m.render_priority = 5
	ring.material_override = m
	_spot.add_child(ring)
	_spot.visible = false


func _spot_at(p: Vector3) -> void:
	if p == Vector3.INF:
		_spot.visible = false
		return
	_spot.visible = true
	var hp: Vector3 = user.head_pos()
	_spot.global_position = p + (hp - p).normalized() * 0.03
	_spot.look_at(hp, Vector3.UP)
	_spot.set_meta("s", clampf(p.distance_to(hp) * 0.4, 0.3, 3.0) if p.distance_to(launcher.tabs.global_position) >= 0.3 else 0.55)
	# p.distance_to(launcher.tabs.global_position) < 0.3 else 1.0)


# ================= 測試 =================

func _run_test() -> void:
	if not App.test_mode:
		return
	if App.args.has("play"):
		watch_mode()
		Player.play({"title": "", "url": App.arg("play"), "fmt": App.arg("fmt")}, float(App.arg("at", "0")))
	await get_tree().create_timer(float(App.arg("wait", "1.5"))).timeout
	if App.args.has("open"):
		for id in App.arg("open").split(","):
			open_app(id)
			await get_tree().create_timer(0.6).timeout
	if App.args.has("press"):
		for item in App.arg("press").split(";"):
			var kv := item.split(":", true, 1)
			if kv[0] == "app":
				if kv[1].begins_with("connect="):
					Net.connect_to(kv[1].substr(8))
				elif kv[1] == "home":
					go_home()
				elif kv[1].begins_with("hall="):
					stage.load_hall(kv[1].substr(5))
				elif kv[1] == "watch":
					watch_mode()
				elif kv[1] == "bar":
					show_bar()
				elif kv[1] == "bell":
					stage.ring_bell()
				elif kv[1] == "stop":
					stage.stop_movie()
				elif kv[1].begins_with("seek="):
					Player.seek(float(kv[1].substr(5)))
				elif kv[1].begins_with("layout="):
					Player.set_layout(kv[1].substr(7))
				elif kv[1].begins_with("room="):             # app:room=0（公用影廳連線）
					Hall.enter(int(kv[1].substr(5)))
				elif kv[1].begins_with("sit="):
					print("SIT ", stage.pick_seat(int(kv[1].substr(4))))
				elif kv[1].begins_with("say="):
					print("SAY ", Hall.say(kv[1].substr(4)))
				elif kv[1] == "hallinfo":
					print("HALLINFO ", Hall.status_text(), " taken=", Hall.taken(), " log=", Hall.log.slice(-4))
				elif kv[1].begins_with("find="):             # app:find=關鍵字
					var found: Array = await Catalog.search(kv[1].substr(5))
					print("FIND ", found.size(), " ", found.slice(0, 4))
				elif kv[1].begins_with("play="):
					stage.play({"title": "", "url": kv[1].substr(5), "fmt": ""})
				elif kv[1].begins_with("set="):              # app:set=dim,0.3
					var g := kv[1].substr(4).split(",")
					App.settings[g[0]] = JSON.parse_string(g[1])
					stage.apply_params()
				elif kv[1].begins_with("host="):             # app:host=同步碼
					Sync._begin("host", kv[1].substr(5))
				elif kv[1].begins_with("view="):
					print("VIEW ", Sync.start_view(kv[1].substr(5)))
				elif kv[1].begins_with("query="):
					Sync.send_query(kv[1].substr(6))
				elif kv[1].begins_with("login="):            # 虛擬測試帳號（app:login=帳號,PIN）
					var g := kv[1].substr(6).split(",")
					print("LOGIN ", g[0], " err=", await Net.login_pin(g[0], g[1]))
				elif kv[1].begins_with("deny="):             # 模擬管理員把某些權限改成 0
					for f in kv[1].substr(5).split(","):
						App.user().perms[f] = 0
					App.perms_changed()
				elif kv[1] == "status":
					print("SYNC ", Sync.status_text(), " | ", Sync.peer_text.replace("\n", " / "), " | ", stage.state())
				elif kv[1].begins_with("eval="):             # 測試用運算式（只有 --test 會執行）
					var ex := Expression.new()
					var names := {"Eye": Eye, "Cast": Cast, "Player": Player, "Sync": Sync, "Net": Net, "Hall": Hall, "App": App, "Mic": Mic, "Ime": Ime, "Snd": Snd}
					print("EVAL ", kv[1].substr(5), " -> ", ex.execute(names.values(), self) if ex.parse(kv[1].substr(5), PackedStringArray(names.keys())) == OK else ex.get_error_text())
				elif kv[1].begins_with("wait="):
					await get_tree().create_timer(float(kv[1].substr(5))).timeout
				elif kv[1].begins_with("shot="):
					await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_png(kv[1].substr(5))
				elif kv[1].begins_with("look="):             # app:look=偏航度,俯仰度
					var g := kv[1].substr(5).split(",")
					user.follow_look(deg_to_rad(float(g[0])), deg_to_rad(float(g[1])), 1.0)
				elif kv[1].begins_with("call="):         # app:call=calib.demo_run（呼叫 App 的測試函式）
					var mm := kv[1].substr(5).split(".")
					var w := window(mm[0])
					var tgt: Object = launcher if mm[0] == "launcher" else (w.ui if w else null)
					print("CALL ", kv[1], " -> ", await tgt.call(mm[1]) if tgt and tgt.has_method(mm[1]) else "none")
				print("APP ", kv[1], " net=", Net.status)
				await get_tree().create_timer(1.5).timeout
				continue
			var w := window(kv[0])
			print("PRESS ", item, " -> ", w.press_text(kv[1]) if w else "no window")
			await get_tree().create_timer(float(App.arg("step", "0.8"))).timeout
	if App.args.has("tutor"):
		await start_tutorial()
	await get_tree().create_timer(float(App.arg("after", "0.8"))).timeout
	if App.args.has("shot"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(App.arg("shot"))
		print("SHOT ", App.arg("shot"))
	if App.args.has("shot-hd"):                 # 商店截圖：離螢幕 2560×1440，只拍 3D 空間（不含電腦版上方狀態列）
		var cam0 := get_viewport().get_camera_3d()
		var sv := SubViewport.new()
		sv.size = Vector2i(2560, 1440)
		sv.world_3d = get_viewport().world_3d
		sv.msaa_3d = Viewport.MSAA_4X
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var cam := Camera3D.new()
		cam.fov = float(App.arg("fov", str(cam0.fov)))
		cam.near = cam0.near
		cam.far = cam0.far
		cam.environment = cam0.environment
		sv.add_child(cam)
		add_child(sv)
		cam.global_transform = cam0.global_transform
		cam.current = true
		for i in 4:
			await RenderingServer.frame_post_draw
		sv.get_texture().get_image().save_png(App.arg("shot-hd"))
		print("SHOT_HD ", App.arg("shot-hd"))
	print("TEST_OK xr=", App.xr, " windows=", windows.size(), " env=", env.mode, " records=", App.records.size(),
		" calibs=", App.calibs.size(), " play=", Player.state, " pos=", snappedf(Player.position(), 0.1), " net=", Net.status, " user=", App.settings.user)
	if not App.args.has("stay"):
		bye()
