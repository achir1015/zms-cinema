class_name FilmRow
## 影片清單的一列：標題、格式、授權、來源、最愛、播放（片單與查片共用）


static func add(box: Node, it: Dictionary, on_change := Callable()) -> void:
	var c := Ui.boxed(box, Ui.CARD, 14)
	var h := Ui.hbox(c, 12)
	var v := Ui.vbox(h, 2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.label(v, str(it.get("title", "")), 29, Ui.INK, true)
	var f := str(it.get("fmt", ""))
	var bits := []
	bits.append(StereoScreen.NAMES.get(f, {"sbs": "左右 3D", "ou": "上下 3D"}.get(f, "格式自動偵測")))
	if float(it.get("dur", 0)) > 0:
		bits.append(Player.hms(float(it.dur)))
	if int(it.get("h", 0)) > 0:
		bits.append("%d×%d" % [int(it.w), int(it.h)])
	if str(it.get("lic", "")) != "":
		bits.append("授權：" + str(it.lic))
	if str(it.get("src", "")) != "":
		bits.append(str(it.src))
	if float(it.get("pos", 0)) > 20.0:
		bits.append("看到 " + Player.hms(float(it.pos)))
	Ui.label(v, "　".join(PackedStringArray(bits)), 21, Ui.MUTED, true)
	var u := str(it.url)
	var fb := Ui.button(h, "已收藏" if App.is_fav(u) else "收藏", func(): pass, 24)
	fb.custom_minimum_size = Vector2(130, 76)
	fb.pressed.connect(func():
		App.toggle_fav(it)
		fb.text = "已收藏" if App.is_fav(u) else "收藏"
		if on_change.is_valid():
			on_change.call())
	var pb := Ui.button(h, "播放", play.bind(it), 30, Ui.BLUE)
	pb.custom_minimum_size = Vector2(150, 76)


static func play(it: Dictionary) -> void:
	if not App.can("PLAY"):
		App.main._note("管理員沒有開放播放影片給這個帳號。")
		return
	App.main.watch_mode()
	App.main.stage.play(it)
