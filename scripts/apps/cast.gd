extends AppPage
## 投放：電腦視窗 → 銀幕左側、右側或巨幕；手機 → 桌上的虛擬手機。

var box: VBoxContainer
var _st: Label


func _ready() -> void:
	title("投放", "把電腦上的視窗放到銀幕旁邊或巨幕；手機的網址、照片、影片傳到桌上的虛擬手機。")
	if not App.can("CAST"):
		Ui.label(body, "管理員沒有開放投放給這個帳號。", 30, Ui.BAD, true)
		return
	_st = Ui.label(body, "", 26, Ui.TEAL, true)
	box = Ui.vbox(Ui.scroll(body), 12)
	Cast.changed.connect(_refresh)
	_refresh()
	if OS.has_feature("web"):
		return
	if Cast.url() == "":
		Cast.find()
	elif Cast.code() != "":
		Cast.refresh()


func _refresh() -> void:
	if not is_inside_tree():
		return
	Ui.clear(box)
	if OS.has_feature("web"):
		_st.text = "線上版不能投放電腦視窗，請用頭盔版或桌機版。"
		return
	_st.text = Cast.err
	if Cast.host:
		var c0 := Ui.boxed(box)
		Ui.label(c0, "把這台 Mac 的螢幕給頭盔看", 28, Ui.TEAL)
		Ui.label(c0, "在頭盔的「投放」選這台 Mac，輸入配對碼：　%s" % Cast.host.code, 34)
		Ui.label(c0, "目前 %d 位在看。第一次使用時，macOS 會詢問「螢幕錄製」權限。" % Cast.host.viewers(), 23, Ui.MUTED, true)
	var c := Ui.boxed(box)
	Ui.label(c, "1. 選電腦", 28, Ui.TEAL)
	var h := Ui.hbox(c, 10)
	for x in Cast.hosts:
		Ui.button(h, x.name, Cast.pick_host.bind(x.url), 26, Ui.BLUE if Cast.url() == x.url else Color(-1, 0, 0))
	Ui.button(h, "搜尋中…" if Cast.finding else "搜尋電腦", Cast.find, 26)
	if Cast.hosts.is_empty() and Cast.url() != "":
		Ui.label(h, Cast.url(), 24, Ui.MUTED)
	var c2 := Ui.boxed(box)
	Ui.label(c2, "2. 輸入配對碼（電腦「管理伺服器」網頁的「投放」頁有 6 個數字）", 28, Ui.TEAL, true)
	var h2 := Ui.hbox(c2, 10)
	Ui.button(h2, "配對碼：" + (Cast.code() if Cast.code() != "" else "還沒輸入"), func(): App.main.ask_text("輸入 6 位配對碼", "", Cast.set_code, "num"), 28)
	Ui.button(h2, "重新整理視窗", Cast.refresh, 26, Ui.BLUE)
	if not Cast.streams.is_empty():
		Ui.button(h2, "全部關閉", Cast.close_all, 26, Ui.BAD)
	var c3 := Ui.boxed(box)
	Ui.label(c3, "3. 選視窗", 28, Ui.TEAL)
	if not Cast.windows_.is_empty():
		Ui.label(c3, "遠端操作：使用。選「正前方操作」，就能點選視窗並用虛擬鍵盤打字。" if Cast.control else "遠端操作：禁止（只能看）。要打字或點選，請在電腦管理網頁「投放」改成使用，再按「重新整理視窗」。", 23, Ui.OK if Cast.control else Ui.MUTED, true)
	if Cast.windows_.is_empty():
		Ui.label(c3, "還沒有視窗。YouTube 或線上影音平台的影片，在電腦瀏覽器播放後投放過來即可。", 24, Ui.MUTED, true)
	for w in Cast.windows_:
		var v := Ui.vbox(c3, 4)
		Ui.label(v, str(w.title), 26, Ui.INK, true)
		var r := Ui.hbox(v, 8)
		Ui.button(r, "正前方操作", _work.bind(w), 24, Ui.OK)
		Ui.button(r, "左側", Cast.open_window.bind(w, 0), 24)
		Ui.button(r, "右側", Cast.open_window.bind(w, 1), 24)
		Ui.button(r, "巨幕", _big.bind(w, "flat"), 24, Ui.BLUE)
		Ui.button(r, "巨幕（左右 3D）", _big.bind(w, "sbs_half"), 24)
		Ui.button(r, "巨幕（上下 3D）", _big.bind(w, "ou_half"), 24)
		if Cast.streams.has(str(w.id)):
			Ui.button(r, "關閉", Cast.close_window.bind(str(w.id)), 24, Ui.BAD)
	var c4 := Ui.boxed(box)
	Ui.label(c4, "手機 → 桌上的虛擬手機", 28, Ui.TEAL)
	Ui.label(c4, "手機連同一個 Wi-Fi，用相機掃電腦「投放」頁的 QR Code，就能傳網址、照片、影片，也能當遙控器。看著桌上的手機捏住往上一甩，就放到巨幕。", 24, Ui.MUTED, true)
	if not Cast.phone_item.is_empty():
		Ui.button(c4, "把「%s」放上巨幕" % str(Cast.phone_item.title).left(24), Cast.phone_to_screen, 26, Ui.BLUE)


func _work(w: Dictionary) -> void:
	Cast.open_window(w, 3)
	App.main.watch_mode()
	if Cast.control:
		App.main.remote_keys(str(w.id), str(w.title))


func _big(w: Dictionary, fmt: String) -> void:
	Cast.open_window(w, 2, fmt)
	App.main.watch_mode()
