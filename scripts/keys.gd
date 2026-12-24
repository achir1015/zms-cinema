class_name EyeKeys
extends PanelContainer
## 虛擬鍵盤：用食指戳、看著按鍵捏一下、或注視停留都能輸入。注音（免聲調）、倉頡、拼音、英文、數字，含聯想詞。
## 電腦版可直接用實體鍵盤（畫面下方輸入列），線上版可用瀏覽器的輸入視窗打中文。

signal submitted(text: String)
signal changed(text: String)

const ZH := ["ㄅㄆㄇㄈㄉㄊㄋㄌㄍㄎㄏ", "ㄐㄑㄒㄓㄔㄕㄖㄗㄘㄙ", "ㄧㄨㄩㄚㄛㄜㄝㄞㄟㄠㄡ", "ㄢㄣㄤㄥㄦ"]
const EN := ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]
const NUM := ["1234567890", "-_.,:;/?&=", "@#%+()!~，。！？"]
const MODES := [["zh", "注音"], ["cj", "倉頡"], ["py", "拼音"], ["en", "英文"], ["num", "符號"]]

var mode := "zh"
var text := ""
var buf := ""
var prompt := ""
var upper := false
var remote := Callable()            # 遠端鍵盤：字直接送到電腦視窗；這裡的 text 只是剛打過的字
var remote_id := ""
var _line: Label
var _hint: Label
var _cand: HBoxContainer
var _rows: VBoxContainer
var _page := 0
var _list: Array = []


func _init() -> void:
	add_theme_stylebox_override("panel", Ui.page_style(22))


func _ready() -> void:
	var v := Ui.vbox(self, 10)
	var top := Ui.hbox(v, 12)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Ui.card(Color(0, 0, 0, 0.45), 18, 12))
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(box)
	_line = Ui.label(box, "", 40)
	_line.clip_text = true
	_btn(top, "刪字", _back, 40, 110)
	_btn(top, "清除", func(): set_text(""), 30, 130)
	_btn(top, "Enter" if remote.is_valid() else "送出", _submit, 34, 210, Ui.OK)
	_btn(top, "×", func(): App.main.close_keys(), 32, 90)
	_hint = Ui.label(v, "", 22, Ui.MUTED)
	_cand = Ui.hbox(v, 8)
	_cand.custom_minimum_size = Vector2(0, 84)
	_rows = Ui.vbox(v, 10)
	_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build()
	_refresh()


func _btn(p: Node, t: String, cb: Callable, size := 40, w := 0, color := Color(-1, 0, 0)) -> Button:
	var b := Ui.button(p, t, cb, size, color)
	b.custom_minimum_size = Vector2(w, 84)
	Ui.cap_button(b, Color(color.r, color.g, color.b) * 0.82 if color.r >= 0.0 else Ui.CAP)
	if w == 0:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = 1.0
		b.clip_text = true
	return b


func _build() -> void:
	Ui.clear(_rows)
	var rows: Array = {"zh": ZH, "en": EN, "cj": EN, "py": EN, "num": NUM}[mode]
	for i in rows.size():
		var h := Ui.hbox(_rows, 8)
		h.size_flags_vertical = Control.SIZE_EXPAND_FILL
		for ch in str(rows[i]):
			var c := ch if mode in ["zh", "num"] or upper and mode == "en" else ch.to_lower()
			var b := _btn(h, (str(Ime.CJ.get(c, "＊")) if mode == "cj" else c), _key.bind(c))
			if mode == "cj":
				b.tooltip_text = c
	_modes(Ui.hbox(_rows, 8))
	if remote.is_valid():
		for r in [[["Esc", "esc"], ["Tab", "tab"], ["←", "left"], ["↑", "up"], ["↓", "down"], ["→", "right"], ["Delete", "delete"]],
				[["全選", "ctrl+a"], ["複製", "ctrl+c"], ["剪下", "ctrl+x"], ["貼上", "ctrl+v"], ["復原", "ctrl+z"], ["存檔", "ctrl+s"], ["尋找", "ctrl+f"]]]:
			var x := Ui.hbox(_rows, 8)
			x.size_flags_vertical = Control.SIZE_EXPAND_FILL
			for k in r:
				_btn(x, k[0], _rkey.bind(k[1]), 28)


func _modes(h: HBoxContainer) -> void:
	if mode == "en":
		_btn(h, "⇧", func(): upper = not upper; _build(), 34, 100, Ui.BLUE if upper else Color(-1, 0, 0))
	_btn(h, "空白", _key.bind(" "), 28, 150)
	if mode in ["en", "num"]:
		for t in ["https://", ".com", ".mp4"] if not remote.is_valid() else [".com"]:
			_btn(h, t, func(): set_text(text + t); _rtext(t), 26, 100)
	for m in MODES:
		_btn(h, m[1], set_mode.bind(m[0]), 30, 110, Ui.BLUE if m[0] == mode else Color(-1, 0, 0))
	_btn(h, "說話", _speak, 30, 110, Ui.WARM)
	if OS.has_feature("web"):
		_btn(h, "用鍵盤打字", web_prompt, 28, 200, Ui.WARM)


func _rkey(k: String) -> void:
	remote.call(remote_id, {"t": "key", "k": k})
	text = ""
	buf = ""
	_refresh()


## 遠端模式：字送到電腦；這裡只留最後 24 個字當提示與聯想
func _rtext(t: String) -> void:
	if remote.is_valid() and t != "":
		remote.call(remote_id, {"t": "text", "s": t})
		text = text.right(24)


func _speak() -> void:
	_hint.text = "請說話…（說完停一下就會辨識）"
	var e: String = await Mic.listen(func(t): set_text(text + t); _rtext(t))
	if e != "":
		_hint.text = e


func set_mode(m: String) -> void:
	mode = m
	buf = ""
	if m != "num" and App.settings.kb_mode != m:
		App.settings.kb_mode = m
		App.save()
	if _rows:
		_build()
		_refresh()


func open(p_prompt: String, init: String, m: String) -> void:
	prompt = p_prompt
	text = init
	buf = ""
	set_mode(m)


func set_text(t: String) -> void:
	text = t
	buf = ""
	_refresh()
	changed.emit(text)


func _key(c: String) -> void:
	if mode in ["zh", "cj", "py"] and c != " ":
		buf += c
	elif mode in ["zh", "cj", "py"] and buf != "":
		if not _list.is_empty():
			_take(0)
		return
	else:
		text += c
		_rtext(c)
		changed.emit(text)
	_page = 0
	_refresh()


func _back() -> void:
	if buf != "":
		buf = buf.left(-1)
	elif remote.is_valid():
		text = text.left(-1)
		remote.call(remote_id, {"t": "key", "k": "backspace"})
	elif text != "":
		text = text.left(-1)
		changed.emit(text)
	_page = 0
	_refresh()


func _take(i: int) -> void:
	if i >= _list.size():
		return
	var it: Array = _list[i]
	if int(it[1]) < 0 and remote.is_valid():      # 英文補字：只送還沒打的部分
		var wd := text.get_slice(" ", text.get_slice_count(" ") - 1)
		var rest := str(it[0]).substr(wd.length())
		text += rest
		_rtext(rest)
	elif int(it[1]) < 0:
		text = it[0]
	else:
		text += str(it[0])
		_rtext(str(it[0]))
		buf = buf.substr(int(it[1]))
	_page = 0
	_refresh()
	changed.emit(text)


func _submit() -> void:
	while buf != "" and not _list.is_empty():
		_take(0)
	if remote.is_valid():
		_rkey("enter")
		return
	if text.strip_edges() != "":
		submitted.emit(text.strip_edges())


func web_prompt() -> void:
	var r = JavaScriptBridge.eval("prompt(%s, %s)" % [JSON.stringify(prompt), JSON.stringify(text)], true)
	if r != null and str(r).strip_edges() != "":
		set_text(str(r))
		_submit()


func _refresh() -> void:
	if _line == null:
		return
	_line.text = text + (("［" + (Ime.roots(buf) if mode == "cj" else buf) + "］") if buf != "" else "") + "▏"
	_hint.text = prompt + str({"zh": "　・注音不用打聲調，也可以只打每個字的第一個音", "cj": "　・倉頡五代；打前幾碼就會列出字", "py": "　・拼音不用打聲調，例如 dianying → 電影"}.get(mode, ""))
	Ui.clear(_cand)
	match mode:
		"zh": _list = Ime.zh(buf)
		"cj": _list = Ime.cangjie(buf) if buf != "" else []
		"py": _list = Ime.pinyin(buf) if buf != "" else []
		"en": _list = Ime.en(text.get_slice(" ", text.get_slice_count(" ") - 1) if remote.is_valid() else text)
		_: _list = []
	if _list.is_empty() and buf == "" and mode in ["zh", "cj", "py"]:
		_list = Ime.assoc(text)
	if _list.is_empty():
		return
	# 依文字長度決定這一頁放幾個
	var i := _page
	var w := 0
	if _page > 0:
		_btn(_cand, "◀", func(): _page = maxi(0, _page - 8); _refresh(), 30, 90)
	while i < _list.size():
		var t := str(_list[i][0])
		var cw := 70 + (t.length() * (40 if mode != "en" else 22))
		if w + cw > 1180:
			break
		var b := _btn(_cand, t, _take.bind(i), 38 if mode != "en" else 30, cw, Ui.TEAL if i == 0 and buf != "" else Color(-1, 0, 0))
		b.add_theme_color_override("font_color", Color(0.02, 0.08, 0.1) if i == 0 and buf != "" else Color.WHITE)
		w += cw + 8
		i += 1
	if i < _list.size():
		var n := i
		_btn(_cand, "▶", func(): _page = n; _refresh(), 30, 90)
