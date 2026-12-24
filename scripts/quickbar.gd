class_name QuickBar
extends PanelContainer
## 觀影控制列：凝視銀幕下方的光條 0.8 秒叫出；視線離開 3 秒自動收起。

var _title: Label
var _time: Label
var _seek: HSlider
var _play: Button
var _drag := false
var _idle := 0.0


func _init() -> void:
	add_theme_stylebox_override("panel", Ui.page_style(26))


func _ready() -> void:
	var v := Ui.vbox(self, 12)
	var h := Ui.hbox(v, 14)
	_title = Ui.label(h, "", 32)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	_time = Ui.label(h, "", 28, Ui.MUTED)
	var x := Ui.button(h, "× 收起", func(): App.main.hide_bar(), 34, Color(0.10, 0.50, 0.58))
	x.custom_minimum_size = Vector2(230, 76)
	_seek = HSlider.new()
	_seek.max_value = 1.0
	_seek.step = 0.001
	_seek.custom_minimum_size = Vector2(0, 54)
	v.add_child(_seek)
	_seek.drag_started.connect(func(): _drag = true)
	_seek.drag_ended.connect(func(_c):
		_drag = false
		Player.seek(_seek.value * Player.duration))
	var b := Ui.hbox(v, 10)
	Ui.button(b, "－10 秒", func(): Player.seek(Player.position() - 10.0), 28)
	_play = Ui.button(b, "暫停", func(): Player.toggle(), 32, Ui.BLUE)
	_play.custom_minimum_size = Vector2(170, 0)
	Ui.button(b, "＋10 秒", func(): Player.seek(Player.position() + 10.0), 28)
	Ui.button(b, "音量－", _vol.bind(-0.1), 28)
	Ui.button(b, "音量＋", _vol.bind(0.1), 28)
	Ui.button(b, "3D 格式", func(): App.main.open_app("remote"), 28)
	Ui.button(b, "查片", func(): App.main.open_app("search"), 28)
	Ui.button(b, "片單", func(): App.main.open_app("library"), 28)
	if App.main.stage.hall == "imax":
		Ui.button(b, "聊天室", func(): App.main.open_app("chat"), 28)
	else:
		Ui.button(b, "投放", func(): App.main.open_app("cast"), 28)
	Ui.button(b, "主畫面", func(): App.main.go_home(), 28)


func _vol(d: float) -> void:
	App.settings.movie_volume = clampf(float(App.settings.movie_volume) + d, 0.0, 1.0)
	App.save()


func _process(dt: float) -> void:
	_title.text = Player.title if Player.title != "" else "還沒有播放影片：按「片單」或「查片」選一部"
	if Player.state == "loading":
		_title.text = "載入中… " + Player.title
	elif Player.state == "error":
		_title.text = Player.error
	_play.text = "暫停" if Player.state == "playing" else "播放"
	_time.text = "%s ／ %s　音量 %d%%" % [Player.hms(Player.position()), Player.hms(Player.duration), int(round(float(App.settings.movie_volume) * 100))]
	if not _drag and Player.duration > 0.0:
		_seek.set_value_no_signal(Player.position() / Player.duration)
	_seek.editable = Player.duration > 0.0
	var p := get_viewport().get_parent() as Panel3D
	_idle = 0.0 if p and p.cursor.x > -50 else _idle + dt
	if _idle > 3.0 and not App.main.tutor_on and not App.args.has("keep-bar"):
		App.main.hide_bar()
