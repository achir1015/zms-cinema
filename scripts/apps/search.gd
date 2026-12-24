extends AppPage
## 查片：用說的、用虛擬鍵盤或貼網址。結果來自 Internet Archive、維基共享資源、NASA（只列授權清楚的影片）。

var box: VBoxContainer
var _q := ""
var _kind := "3d"
var _qb: Button
var _st: Label
var _kinds: HBoxContainer
var _n := 0


func _ready() -> void:
	title("查片", "看著麥克風說片名、用鍵盤輸入，或直接輸入影片網址。授權由各網站的上傳者標示。")
	var h := Ui.hbox(body, 12)
	_qb = Ui.button(h, "片名、關鍵字或網址…", _ask, 32)
	_qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_qb.custom_minimum_size = Vector2(0, 92)
	_qb.clip_text = true
	var m := Ui.button(h, "說話", _speak, 32, Ui.WARM)
	m.custom_minimum_size = Vector2(160, 92)
	Mic.state_changed.connect(func(s): m.text = {"off": "說話", "rec": "聆聽中", "work": "辨識中"}[s])
	_kinds = Ui.hbox(body, 10)
	_kindbar()
	_st = Ui.label(body, "", 25, Ui.TEAL, true)
	box = Ui.vbox(Ui.scroll(body), 10)
	var s := Ui.hbox(box, 10)
	Ui.label(s, "試試看：", 26, Ui.MUTED)
	for k in ["space", "ocean", "roller coaster", "moon", "animals"]:
		Ui.button(s, k, run.bind(k), 26)


func _kindbar() -> void:
	Ui.clear(_kinds)
	for k in [["3d", "立體 3D"], ["360", "360° 全景"], ["all", "全部影片"]]:
		Ui.button(_kinds, k[1], func():
			_kind = k[0]
			_kindbar()
			if _q != "" and not Catalog.is_url(_q):
				run(_q), 27, Ui.BLUE if _kind == k[0] else Color(-1, 0, 0))


func _ask() -> void:
	App.main.ask_text("輸入片名、關鍵字或網址（英文關鍵字找得比較多）", _q, run)


func _speak() -> void:
	var e: String = await Mic.listen(run)
	if e != "" and is_inside_tree():
		_st.text = e
	elif is_inside_tree() and Mic.state == "rec":
		_st.text = "請說出想看的影片…"


func run(q: String) -> void:
	_q = q.strip_edges()
	if _q == "" or not is_inside_tree():
		return
	_qb.text = _q
	if Catalog.is_url(_q):
		_st.text = "檢查網址…"
		var r: Dictionary = await Catalog.resolve(_q)
		if not is_inside_tree():
			return
		if r.error != "":
			_st.text = r.error
			return
		FilmRow.play({"title": r.title, "url": _q, "fmt": ""})
		return
	_n += 1
	var n := _n
	Ui.clear(box)
	_st.text = "搜尋「%s」…" % _q
	var mine := Catalog.all().filter(func(f): return str(f.title).to_lower().contains(_q.to_lower()))
	for f in Net.library:
		if str(f.name).to_lower().contains(_q.to_lower()):
			mine.append({"title": str(f.name).get_basename(), "url": "lib:" + str(f.name), "fmt": "", "src": "我的影片"})
	for it in mine:
		FilmRow.add(box, it)
	var l: Array = await Catalog.search(_q, _kind)
	if n != _n or not is_inside_tree():
		return
	for it in l:
		FilmRow.add(box, it)
	var tot := l.size() + mine.size()
	_st.text = "「%s」找到 %d 部" % [_q, tot] if tot > 0 else "找不到「%s」。換英文關鍵字，或改選「全部影片」試試。" % _q


func sync_text() -> String:
	return "查片：" + _q if _q != "" else "查片"
