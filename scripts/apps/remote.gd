extends AppPage
## 播放控制與 3D 格式：自動偵測不準時手動改；左右眼對調、立體深度。

var _st: Label
var _grid: GridContainer
var _btns := {}


func _ready() -> void:
	title("播放與 3D 格式", "格式會依片單、檔名、長寬比與畫面內容自動判斷；看起來怪怪的時候在這裡改。")
	_st = Ui.label(body, "", 28, Ui.TEAL, true)
	var h := Ui.hbox(body, 10)
	for b in [["－60 秒", -60.0], ["－10 秒", -10.0]]:
		Ui.button(h, b[0], func(): Player.seek(Player.position() + b[1]), 28)
	Ui.button(h, "播放／暫停", func(): Player.toggle(), 30, Ui.BLUE)
	for b in [["＋10 秒", 10.0], ["＋60 秒", 60.0]]:
		Ui.button(h, b[0], func(): Player.seek(Player.position() + b[1]), 28)
	Ui.button(h, "停止", func(): App.main.stage.stop_movie(), 28, Ui.BAD)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	body.add_child(_grid)
	for l in StereoScreen.LAYOUTS:
		var b := Ui.button(_grid, StereoScreen.NAMES[l], func(): Player.set_layout(l), 25)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 74)
		_btns[l] = b
	var au := Ui.button(_grid, "自動（建議）", func(): Player.auto_layout(), 25, Ui.OK)
	au.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	au.custom_minimum_size = Vector2(0, 74)
	_grid.move_child(au, 0)
	var h2 := Ui.hbox(body, 10)
	Ui.toggle(h2, "左右眼對調", false, func(on): App.main.stage.screen.param("swap_eyes", on), 27)
	if not App.xr:
		Ui.toggle(h2, "紅藍眼鏡模式", bool(App.settings.anaglyph), func(on):
			App.settings.anaglyph = on
			App.save()
			App.main.stage.apply_params(), 27)
	_sl("立體深度", -0.02, 0.02, 0.001, 0.0, func(v): App.main.stage.screen.param("depth", v))
	_sl("畫面亮度", 0.5, 1.6, 0.05, 1.0, func(v): App.main.stage.screen.param("gain", v))
	_sl("音量", 0.0, 1.0, 0.05, float(App.settings.movie_volume), func(v): App.settings.movie_volume = v; App.save())


func _sl(t: String, lo: float, hi: float, st: float, v0: float, cb: Callable) -> void:
	var h := Ui.hbox(body, 14)
	Ui.label(h, t, 27).custom_minimum_size = Vector2(200, 0)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = st
	s.value = v0
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0, 48)
	s.value_changed.connect(cb)
	h.add_child(s)


var _idle := 0.0


## 看片時調整完，視線離開視窗 5 秒就自動收起，回到影片
func _auto_hide(dt: float) -> void:
	var p := get_viewport().get_parent() as Panel3D
	if p == null or Player.state != "playing" or App.main.tutor_on or App.args.has("keep-bar"):
		_idle = 0.0
		return
	var looking: bool = p.cursor.x > -50 or App.main.user.on_chrome(p)
	_idle = 0.0 if looking else _idle + dt
	if _idle > 5.0:
		App.main.close_window(p)


func _process(dt: float) -> void:
	_auto_hide(dt)
	var t := Player.title if Player.title != "" else "目前沒有播放影片"
	if Player.state == "error":
		t = Player.error
	elif Player.active():
		t += "　%s／%s　%d×%d　%s（依%s判斷）" % [Player.hms(Player.position()), Player.hms(Player.duration), Player.vsize.x, Player.vsize.y, StereoScreen.NAMES[Player.layout], Player.layout_from if Player.layout_from != "" else "預設"]
	_st.text = t
	for l in _btns:
		_btns[l].modulate = Color(0.6, 0.9, 1.0) if l == Player.layout else Color(1, 1, 1, 0.72)
