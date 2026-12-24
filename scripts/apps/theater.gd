extends AppPage
## 影廳：選私人 VIP 包廂或公用 IMAX 影廳，調整銀幕大小、燈光、銀幕光。


func _ready() -> void:
	title("影廳", "選一間影廳。私人包廂只有您自己；公用影廳可以和其他戴 Quest 的會員一起入座、用文字聊天。")
	var h := Ui.hbox(body, 18)
	_card(h, "vip", "私人 VIP 包廂", "200 吋曲面銀幕・五種場景可選・桌上虛擬手機・呼叫鈴送冰飲・可用通透模式", "VIP")
	_card(h, "imax", "公用 IMAX 影廳", "20 公尺寬巨幕・五種場景可選・60 個階梯座位顯示會員簡稱・公共文字聊天室・各看各的電影", "IMAX")
	_scenes(App.main.stage.hall)
	_slider("銀幕大小", "screen_scale", 0.6, 1.0, func(v):
		App.main.stage.screen.scale_k = v
		App.main.stage.screen._reshape()
		App.main.stage._place_wake())
	_slider("放映時的燈光", "dim", 0.0, 0.6, func(_v): pass)
	_slider("銀幕光照亮影廳", "glow", 0.0, 1.0, func(_v): pass)
	var b := Ui.hbox(body, 12)
	Ui.button(b, "開始看電影", func(): App.main.open_app("library"), 32, Ui.BLUE)
	Ui.button(b, "環境聲音", func(): App.main.open_app("ambience"), 28)
	if App.main.stage.hall == "imax":
		Ui.button(b, "選座位", func(): App.main.open_app("seat"), 28, Ui.OK)
		Ui.button(b, "聊天室", func(): App.main.open_app("chat"), 28)


func _card(p: Node, id: String, t: String, d: String, perm: String) -> void:
	var now: bool = App.main.stage.hall == id
	var c := Ui.boxed(p, Color(0.35, 0.62, 1.0, 0.22) if now else Ui.CARD, 22)
	(c.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.label(c, t, 36)
	var l := Ui.label(c, d, 25, Ui.MUTED, true)
	l.custom_minimum_size = Vector2(0, 100)
	var ok: bool = App.can(perm)
	var b := Ui.button(c, "目前在這裡" if now else ("進場" if ok else "管理員沒有開放"), _go.bind(id), 32, Ui.OK if not now else Color(-1, 0, 0))
	b.disabled = now or not ok
	b.custom_minimum_size = Vector2(0, 84)


## 目前這間影廳的五種 3D 場景（每個人各選各的，座位編號相同）
func _scenes(h: String) -> void:
	var c := Ui.boxed(body, Ui.CARD, 16)
	Ui.label(c, "%s的 3D 場景（五選一，座位與播放都不變）" % ("公用影廳" if h == "imax" else "私人包廂"), 28)
	var row := Ui.hbox(c, 12)
	var cur := Stage.scene_of(h)
	for x in HallScene.SCENES[h]:
		var v := Ui.vbox(row, 4)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var t := TextureRect.new()
		var pic := "res://assets/scenes/%s.jpg" % x[0]
		if ResourceLoader.exists(pic):
			t.texture = load(pic)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.custom_minimum_size = Vector2(0, 130)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(t)
		var b := Ui.button(v, x[1], _pick.bind(h, x[0]), 25, Ui.OK if x[0] == cur else Color(-1, 0, 0))
		b.custom_minimum_size = Vector2(0, 72)
		b.tooltip_text = x[2]
		b.text = ("✓ " if x[0] == cur else "") + x[1]
		var d := Ui.label(v, x[2], 19, Ui.MUTED, true)
		d.custom_minimum_size = Vector2(0, 52)


func _pick(h: String, id: String) -> void:
	App.main.stage.set_scene(h, id)
	App.main.reopen_app.call_deferred("theater")


func _go(id: String) -> void:
	App.main.stage.load_hall(id)
	if id == "imax":
		Hall.enter(int(App.settings.room))
		App.main.open_app("seat")
	else:
		App.main.go_home()


func _slider(t: String, key: String, lo: float, hi: float, cb: Callable) -> void:
	var h := Ui.hbox(body, 14)
	Ui.label(h, t, 27).custom_minimum_size = Vector2(330, 0)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = float(App.settings[key])
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0, 50)
	h.add_child(s)
	var l := Ui.label(h, "%d%%" % int(round(s.value * 100)), 27)
	l.custom_minimum_size = Vector2(100, 0)
	s.value_changed.connect(func(v):
		App.settings[key] = v
		l.text = "%d%%" % int(round(v * 100))
		cb.call(v)
		App.save())
