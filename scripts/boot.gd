extends Node3D
## 頭盔版開機畫面：先在眼前顯示「載入中」（Meta 商店規定 4 秒內要有跟著頭動的畫面），
## 背景讀好影廳的貼圖與著色器，再換成主場景。電腦版與線上版直接進主場景（project.godot 的 run/main_scene）。

const MAIN := "res://scenes/main.tscn"

var _cam: XRCamera3D
var _box: Node3D
var _lbl: Label3D
var _bar: MeshInstance3D
var _placed := false
var _list: Array[String] = []
var _t0 := 0


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	var xri := XRServer.find_interface("OpenXR")
	if xri == null or not xri.is_initialized():
		_go.call_deferred()
		return
	get_viewport().use_xr = true
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.012, 0.016, 0.026)
	add_child(we)
	var o := XROrigin3D.new()
	add_child(o)
	_cam = XRCamera3D.new()
	o.add_child(_cam)
	_box = Node3D.new()
	add_child(_box)
	_text("資料助秘雙影廳3D電影院", 64, 0.16, Color(0.92, 0.97, 1.0))
	_lbl = _text("載入中…", 40, -0.02, Color(0.55, 0.85, 0.88))
	_quad(Color(0.08, 0.10, 0.14), 0.0)
	_bar = _quad(Color(0.35, 0.95, 0.88), 0.001)
	_progress(0.0)
	_run()


func _text(s: String, size: int, y: float, c: Color) -> Label3D:
	var l := Label3D.new()
	l.font = load("res://assets/fonts/ui_font.tres")
	l.font_size = size
	l.pixel_size = 0.0014
	l.modulate = c
	l.text = s
	l.position.y = y
	_box.add_child(l)
	return l


func _quad(c: Color, z: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 0.018)
	m.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = c
	m.material_override = mat
	m.position = Vector3(0, -0.14, z)
	_box.add_child(m)
	return m


func _progress(p: float) -> void:
	p = clampf(p, 0.01, 1.0)
	_bar.scale.x = p
	_bar.position.x = (p - 1.0) * 0.5
	_lbl.text = "載入中… %d%%" % int(p * 100.0)


## 字幕板一開始就在頭的正前方，之後固定在空間裡（轉頭時看得出畫面有跟著頭動）
func _process(_dt: float) -> void:
	if _cam == null or _placed:
		return
	var tr := _cam.global_transform
	var f := -tr.basis.z
	f.y = 0.0
	if f.length() < 0.1:
		f = Vector3.FORWARD
	f = f.normalized()
	_box.global_position = tr.origin + f * 2.0
	_box.global_basis = Basis.looking_at(f)
	_placed = tr.origin.length() > 0.05


func _run() -> void:
	for i in 3:
		await get_tree().process_frame
	print("BOOT_FRAME ms=", Time.get_ticks_msec())
	var hall := str(App.settings.hall)
	var id: String = Stage.scene_of(hall if Stage.HALLS.has(hall) else "vip")
	_list = ["res://assets/halls/%s_lm.png" % id, "res://shaders/baked.gdshader"]
	var j = JSON.parse_string(FileAccess.get_file_as_string("res://assets/halls/%s.json" % id))
	if j is Dictionary:
		for p in j.parts:
			if HallScene.MATS.has(p.mat):
				for x in ["diff", "nor"]:
					_add("res://assets/tex/%s_%s.jpg" % [HallScene.MATS[p.mat][0], x])
		if j.info.has("sky"):
			_add("res://assets/sky/%s.jpg" % j.info.sky[0])
	_add(MAIN)
	var held := []                         # 先抓著，換場景時才不用重讀
	for k in _list.size():
		var path := _list[k]
		if ResourceLoader.load_threaded_request(path) == OK:
			while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await get_tree().process_frame
			held.append(ResourceLoader.load_threaded_get(path))
		_progress(0.9 * (k + 1) / _list.size())
		await get_tree().process_frame
	_lbl.text = "正在佈置影廳…"
	for i in 3:
		await get_tree().process_frame
	print("BOOT_LOADED ms=", Time.get_ticks_msec())
	_go()
	held.clear()


func _add(p: String) -> void:
	if not p in _list and ResourceLoader.exists(p):
		_list.append(p)


func _go() -> void:
	var m: Node = (load(MAIN) as PackedScene).instantiate()
	var tree := get_tree()
	tree.root.remove_child(self)
	tree.root.add_child(m)
	tree.current_scene = m
	print("BOOT_MAIN ms=", Time.get_ticks_msec())
	queue_free()
