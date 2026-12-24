extends AppPage
## 公用影廳文字聊天室：沒有語音。可以封鎖不想看到的人（只影響自己）。

var box: VBoxContainer
var _sc: ScrollContainer
var _st: Label


func _ready() -> void:
	title("影廳聊天室", "電影院內請保持安靜，這裡只用文字。這是公開聊天室，請不要貼電話、地址等私人資料。禁止騷擾、仇恨、色情與廣告；看到請按「檢舉」。")
	_st = Ui.label(body, "", 25, Ui.TEAL, true)
	if not App.can("CHAT"):
		_st.text = "管理員沒有開放聊天室給這個帳號。"
		return
	_sc = Ui.scroll(body)
	box = Ui.vbox(_sc, 8)
	var h := Ui.hbox(body, 10)
	for q in ["大家好", "這部好看", "請安靜", "謝謝"]:
		Ui.button(h, q, _say.bind(q), 26)
	var h2 := Ui.hbox(body, 10)
	var b := Ui.button(h2, "打字…", func(): App.main.ask_text("在 %s 說（最多 80 字）" % (Hall.ROOMS[Hall.room][0] if Hall.room >= 0 else "影廳"), "", _say), 32, Ui.BLUE)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 84)
	Ui.button(h2, "座位", func(): App.main.open_app("seat"), 28)
	Ui.toggle(body, "看電影時在畫面上顯示新訊息", bool(App.settings.chat_popup), func(on): App.settings.chat_popup = on; App.save(), 26)
	Hall.chat.connect(func(_m): _refresh())
	Hall.changed.connect(func(): if is_inside_tree(): _st.text = Hall.status_text())
	if Hall.room < 0 and App.main.stage.hall == "imax":
		Hall.enter(int(App.settings.room))
	_refresh()


func _say(t: String) -> void:
	var e: String = Hall.say(t)
	if e != "":
		App.main._note(e)


func _refresh() -> void:
	if not is_inside_tree():
		return
	_st.text = Hall.status_text() if Hall.room >= 0 else "先到「影廳」進入公用 IMAX 影廳，就能和大家聊天。"
	Ui.clear(box)
	for m in Hall.log.slice(-60):
		var h := Ui.hbox(box, 10)
		var sys: bool = m.get("sys", false)
		var who: String = m.n if sys or int(m.s) < 0 else "%s %s" % ["ABCDEF"[int(m.s) / 10] + str(int(m.s) % 10 + 1), m.n]
		var l := Ui.label(h, "%s　%s：%s" % [m.at, who, m.m], 27, Ui.WARM if sys else (Ui.TEAL if m.get("mine", false) else Ui.INK), true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not sys and not m.get("mine", false):
			Ui.button(h, "封鎖", func(): Hall.block(str(m.id)); _refresh.call_deferred(), 21)
			Ui.button(h, "檢舉", func(): Hall.report(str(m.id), who); _refresh.call_deferred(), 21)
	await get_tree().process_frame
	if is_instance_valid(_sc):
		_sc.scroll_vertical = 999999
