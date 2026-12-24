extends AppPage
## 公用影廳座位圖：有簡稱的座位已經有人，不能選。

var _st: Label
var _grid: VBoxContainer
var _nick: Button
var _rooms: HBoxContainer


func _ready() -> void:
	title("公用影廳座位", "座位上的簡稱是目前在場的會員，不能選；空位捏一下就入座。每個人各看各的電影。" if Hall.can_sit() else "只有戴 Meta Quest 頭盔的會員可以入座；電腦版與線上版可以點座位換角度參觀。")
	if not App.can("IMAX"):
		Ui.label(body, "管理員沒有開放公用影廳給這個帳號。", 30, Ui.BAD, true)
		return
	_rooms = Ui.hbox(body, 10)
	_st = Ui.label(body, "", 27, Ui.TEAL, true)
	var sc := Ui.label(body, "銀　　幕", 26, Ui.MUTED)
	sc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sc.add_theme_stylebox_override("normal", Ui.card(Color(0.5, 0.75, 1.0, 0.25), 12, 8))
	_grid = Ui.vbox(body, 8)
	var h := Ui.hbox(body, 10)
	_nick = Ui.button(h, "", _ask, 27)
	Ui.button(h, "離座", func(): Hall.stand(); App.main.stage._refresh_seats(), 27)
	Ui.button(h, "聊天室", func(): App.main.open_app("chat"), 27, Ui.BLUE)
	Ui.button(h, "離開影廳", _leave, 27, Ui.BAD)
	Hall.changed.connect(_refresh)
	if App.main.stage.hall != "imax":
		App.main.stage.load_hall("imax")
	Hall.enter(int(App.settings.room))
	_refresh()


func _ask() -> void:
	App.main.ask_text("座位上顯示的簡稱（最多 4 個字，請不要用真實全名）", App.nick(), func(t):
		App.settings.nick = Hall.clean(t).left(4)
		App.save()
		Hall._beat = 0.0
		if is_inside_tree():
			_refresh())


func _leave() -> void:
	App.main.stage.load_hall("vip")
	App.main.go_home()


func _refresh() -> void:
	if not is_inside_tree():
		return
	Ui.clear(_rooms)
	for i in Hall.ROOMS.size():
		Ui.button(_rooms, Hall.ROOMS[i][0], func(): Hall.enter(i), 27, Ui.BLUE if Hall.room == i else Color(-1, 0, 0))
	_st.text = Hall.status_text()
	_nick.text = "我的簡稱：" + App.nick()
	Ui.clear(_grid)
	var t := Hall.taken()
	for r in range(6):
		var h := Ui.hbox(_grid, 8)
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		Ui.label(h, "ABCDEF"[r], 27, Ui.MUTED).custom_minimum_size = Vector2(40, 0)
		for c in 10:
			var i := r * 10 + c
			if c == 3 or c == 7:
				var g := Control.new()
				g.custom_minimum_size = Vector2(36, 0)
				h.add_child(g)
			var mine: bool = t.has(i) and t[i].get("mine", false)
			var b := Ui.button(h, str(t[i].n) if t.has(i) else str(c + 1), func(): App.main.stage.pick_seat(i), 24, Ui.OK if mine else (Ui.WARM if t.has(i) else Color(-1, 0, 0)))
			b.custom_minimum_size = Vector2(108, 74)
			b.disabled = t.has(i) and not mine
			b.clip_text = true
			if not Hall.can_sit() and i == App.main.stage.seat:
				b.modulate = Color(0.6, 0.9, 1.0)
