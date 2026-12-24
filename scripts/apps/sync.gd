extends AppPage
## 同步觀看：把這裡的影廳、影片、進度與視線，同步給電腦版（Windows／Mac）與線上版。

var _st: Label
var _box: VBoxContainer


func _ready() -> void:
	title("同步觀看", "讓電腦版、線上版看到同一間影廳、同一部電影、同樣的進度。內容用同步碼加密。")
	_st = Ui.label(body, "", 27, Ui.TEAL, true)
	_box = Ui.vbox(body, 16)
	Sync.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	if not is_inside_tree():
		return
	Ui.clear(_box)
	if not App.can("SYNC"):
		Ui.label(_box, "管理員沒有開放同步觀看給這個帳號。", 28, Ui.BAD, true)
		return
	if Sync.role == "host":
		Ui.label(_box, "請觀看的人輸入同步碼：", 30)
		Ui.label(_box, Sync.code.left(4) + " " + Sync.code.right(4), 90, Ui.WARM)
	elif Sync.role == "view":
		Ui.label(_box, "正在看同步碼 %s 的畫面" % Sync.code, 32)
		Ui.label(_box, Sync.peer_text, 26, Ui.MUTED, true)
	if Sync.role != "":
		Ui.button(_box, "停止同步", Sync.stop, 32, Ui.BAD)
		return
	Ui.button(_box, "分享我的畫面", Sync.start_host, 36, Ui.BLUE).custom_minimum_size = Vector2(0, 100)
	Ui.button(_box, "輸入同步碼，看別人的畫面", func():
		App.main.ask_text("輸入 8 位同步碼", str(App.settings.sync_code), func(t):
			var e: String = Sync.start_view(t)
			if e != "":
				App.main._note(e), "num"), 34).custom_minimum_size = Vector2(0, 100)
	Ui.label(_box, "只傳影片網址、時間、格式與視線方向；不傳鏡頭影像、聲音或您的房間。電腦裡的檔案無法讓別人看到，請用網址或「我的影片」。", 24, Ui.MUTED, true)


func _process(_dt: float) -> void:
	_st.text = Sync.status_text()
