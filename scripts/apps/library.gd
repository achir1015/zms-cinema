extends AppPage
## 片單：內建與線上的免費合法 3D／360° 影片、管理伺服器的片單與「我的影片」、收藏、最近看過。

var box: VBoxContainer
var _tab := "3D"
var _tabs: HBoxContainer


func _ready() -> void:
	title("片單", "都是創用 CC 或公眾領域的免費影片；也可以放自己的 3D 影片。")
	_tabs = Ui.hbox(body, 10)
	box = Ui.vbox(Ui.scroll(body), 10)
	Net.films_changed.connect(_show)
	if Net.is_online():
		Net.load_films()
	if not App.settings.recent.is_empty():
		_tab = "recent"
	_show()


func _show() -> void:
	Ui.clear(_tabs)
	for t in [["recent", "最近看過"], ["3D", "立體 3D"], ["360", "360° 全景"], ["lib", "我的影片"], ["fav", "收藏"]]:
		Ui.button(_tabs, t[1], func(): _tab = t[0]; _show(), 28, Ui.BLUE if _tab == t[0] else Color(-1, 0, 0))
	Ui.button(_tabs, "線上查片…", func(): App.main.open_app("search"), 28, Ui.WARM)
	if OS.get_name() in ["Windows", "macOS", "Linux"] and not App.xr:
		Ui.button(_tabs, "開啟檔案…", _file, 28)
	Ui.clear(box)
	var l: Array = []
	var empty := ""
	match _tab:
		"recent":
			l = App.settings.recent
			empty = "還沒有看過影片。"
		"fav":
			l = App.settings.favs
			empty = "按影片右邊的「收藏」，就會出現在這裡。"
		"lib":
			for f in Net.library:
				l.append({"title": str(f.name).get_basename(), "url": "lib:" + str(f.name), "fmt": "", "src": "我的影片　%.0f MB" % (float(f.size) / 1e6)})
			empty = "把自己的 3D 影片放進電腦的「我的影片」資料夾（管理網頁「片單」可以打開），頭盔就能直接看。" if Net.is_online() else "先到「帳號」連上管理伺服器，就能看電腦「我的影片」資料夾裡的影片。"
		_:
			l = Catalog.all().filter(func(f): return str(f.get("cat", "3D")) == _tab)
			empty = "沒有影片。"
	if l.is_empty():
		Ui.label(box, empty, 28, Ui.MUTED, true)
	for it in l:
		FilmRow.add(box, it, func(): if _tab == "fav": _show.call_deferred())


func _file() -> void:
	DisplayServer.file_dialog_show("選擇影片", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, ["*.mp4,*.mkv,*.webm,*.mov,*.m4v,*.avi,*.ts;影片檔"], func(ok, paths, _i):
		if ok and paths.size() > 0:
			FilmRow.play({"title": str(paths[0]).get_file().get_basename(), "url": paths[0], "fmt": "", "src": "電腦裡的檔案"}))
