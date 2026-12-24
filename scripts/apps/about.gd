extends AppPage
## 關於與更新：版本、檢查更新（Windows 自動下載安裝；Quest／Mac 開下載頁）、署名、隱私說明。

var st: Label
var bar: ProgressBar
var upd: Button


func _ready() -> void:
	var h := Ui.hbox(body, 20)
	var ic := TextureRect.new()
	ic.texture = load("res://icon.png")
	ic.custom_minimum_size = Vector2(150, 150)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	h.add_child(ic)
	var v := Ui.vbox(h, 6)
	Ui.label(v, App.APP_NAME, 44)
	Ui.label(v, "版本 %s（%s）" % [Updater.current_version(), Updater.platform_name() if not App.xr else "Meta Quest"], 26, Ui.MUTED)
	Ui.label(v, "開發：吳玉柱 先生 與 Claude AI Opus 5.6", 26, Ui.TEAL)
	Ui.label(body, "私人 VIP 包廂與公用 IMAX 影廳，看左右、上下、180°、360° 立體電影；銀幕的光會即時照亮影廳。用眼睛看、用手戳、用說的查片，把電腦視窗與手機內容放到巨幕，並同步給電腦版與線上版。", 24, Ui.INK, true)
	Ui.label(body, "隱私：眼動資料只存在本機；登入您自己單位的管理伺服器時才上傳到那台電腦。查片文字只送到 Internet Archive、維基共享資源與 NASA。公用影廳是公開聊天室，只傳您的簡稱、座位與文字，不傳語音，也不傳您在看什麼。語音輸入只在您自己的電腦辨識。", 21, Ui.MUTED, true)
	Ui.label(body, "影片授權標示在片單每一部影片下方。倉頡字碼：rime-cangjie（LGPL-3.0）。影片解碼：FFmpeg（GPL）。引擎：Godot Engine（MIT）。", 19, Ui.MUTED, true)
	Ui.spacer(body)
	st = Ui.label(body, "", 26, Ui.INK, true)
	bar = ProgressBar.new()
	bar.visible = false
	bar.custom_minimum_size = Vector2(0, 20)
	body.add_child(bar)
	var h2 := Ui.hbox(body, 12)
	if Updater.by_store():
		st.text = "更新由 Meta Horizon 商店自動安裝。"
		return
	Ui.button(h2, "檢查更新", func(): st.text = "檢查中…"; Updater.check(), 28, Ui.BLUE)
	upd = Ui.button(h2, "下載並更新", func(): Updater.apply_update(), 28, Ui.OK)
	upd.visible = false
	Ui.button(h2, "官方網站", func(): OS.shell_open(Updater.SITE), 26)
	Updater.checked.connect(_on_checked)
	Updater.progress.connect(func(r, t): bar.visible = true; bar.value = r * 100; st.text = t)
	Updater.failed.connect(func(m): st.text = "更新失敗：" + m)


func _on_checked(has: bool, latest: String, notes: String) -> void:
	if has:
		st.text = "有新版本 %s！\n%s" % [latest, notes]
		upd.visible = true
	else:
		st.text = "已經是最新版（%s）。" % Updater.current_version()
