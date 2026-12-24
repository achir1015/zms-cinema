extends Node
## 投放（autoload「Cast」）：把電腦的視窗放到銀幕左右兩側（或主銀幕），把手機傳來的網址／照片／影片放到桌上的虛擬手機。
##   Windows：管理伺服器逐一擷取視窗；macOS：桌機版把整個螢幕分享出來。都要輸入電腦上顯示的 6 位配對碼。
##   只在同一個區域網路內直接傳送，不經過網際網路，也不存檔。

signal changed
signal phone_changed

const HOST_PORT := 48083
const SLOTS := ["左側", "右側"]

var hosts: Array = []                  # [{name, url}]
var windows_: Array = []               # 目前電腦的視窗 [{id,title,w,h}]
var streams := {}                      # 視窗 id → Stream
var err := ""
var finding := false
var phone_item := {}
var phone_items: Array = []
var _phone_after := 0
var _poll_t := 0.0
var _polling := false
var host: CastHost                     # macOS 桌機版：自己當投放來源


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if (OS.get_name() == "macOS" and not App.test_mode) or App.args.has("cast-host"):
		host = CastHost.new()
		add_child(host)


func url() -> String:
	var u := str(App.settings.cast_host)
	return u if u != "" else (Net.server_url if Net.is_online() else "")


func code() -> String:
	return str(App.settings.cast_code)


## 在區網找可以投放的電腦
func find() -> void:
	if finding or OS.has_feature("web"):
		return
	finding = true
	hosts = []
	changed.emit()
	var u := PacketPeerUDP.new()
	u.set_broadcast_enabled(true)
	u.bind(0)
	for i in 2:
		for h in ["255.255.255.255", "127.0.0.1"]:
			u.set_dest_address(h, Net.DISCOVERY_PORT)
			u.put_packet("ZMSCINEMA?".to_utf8_buffer())
		var t := 0.0
		while t < 1.0:
			await get_tree().process_frame
			t += get_process_delta_time()
			while u.get_available_packet_count() > 0:
				var d = JSON.parse_string(u.get_packet().get_string_from_utf8())
				var ip := u.get_packet_ip()
				if typeof(d) == TYPE_DICTIONARY and d.has("cast"):
					var link := "http://%s:%d" % [ip, int(d.port)]
					var nm := str(d.get("host", ip))
					if not hosts.any(func(x): return x.name == nm):
						hosts.append({"name": nm, "url": link})
	u.close()
	if hosts.is_empty() and Net.is_online():
		hosts.append({"name": Net.company if Net.company != "" else "管理伺服器", "url": Net.server_url})
	if hosts.size() == 1:
		App.settings.cast_host = hosts[0].url
	finding = false
	changed.emit()


func pick_host(u: String) -> void:
	App.settings.cast_host = u
	App.save()
	windows_ = []
	changed.emit()


func set_code(c: String) -> void:
	App.settings.cast_code = c.strip_edges()
	App.save()
	await refresh()


func refresh() -> void:
	err = ""
	if url() == "":
		err = "還沒有選電腦"
		changed.emit()
		return
	var r: Dictionary = await Net.call_api("GET", url() + "/api/cast/windows?code=" + code().uri_encode(), null, false)
	windows_ = r.data.get("windows", []) if r.ok else []
	control = r.ok and bool(r.data.get("control", false))
	if not r.ok:
		err = r.error
	elif windows_.is_empty():
		err = "電腦上沒有可以投放的視窗"
	changed.emit()


## 把視窗放到 slot（0 左、1 右、2 巨幕、3 正前方操作）
func open_window(w: Dictionary, slot: int, fmt := "flat") -> void:
	var id := str(w.id)
	if not streams.has(id):
		var s := CastStream.new()
		s.id = id
		s.title = str(w.title)
		add_child(s)
		s.start(url(), code())
		s.ended.connect(func(why): close_window(id); App.main._note("投放「%s」已停止：%s" % [s.title, why]))
		streams[id] = s
	var st: CastStream = streams[id]
	if slot == 2:
		_drop_panel(st)
		st.on_screen = true
		st.fmt = fmt
		if st.tex:
			_show(st)
	else:
		if st.on_screen:
			st.on_screen = false
			Player.clear_texture()
		_side_panel(st, slot)
	changed.emit()


func _show(st: CastStream) -> void:
	for k in streams:
		if streams[k] != st and streams[k].on_screen:
			streams[k].on_screen = false
	App.main.stage.stop_movie()
	Player.show_texture(st.tex, "投放：" + st.title, st.fmt)


## slot 0 左、1 右：掛在銀幕旁邊；3：放在正前方，拿來點選與打字
func _side_panel(st: CastStream, slot: int) -> void:
	_drop_panel(st)
	var front := slot == 3
	var fs := 32 if front else 26
	var v := PanelContainer.new()
	var gl := Ui.page_style(22, Color(0.055, 0.07, 0.10, 0.93))
	gl.content_margin_top = 14
	gl.content_margin_bottom = 16
	gl.border_width_bottom = 1
	gl.border_width_left = 1
	gl.border_width_right = 1
	v.add_theme_stylebox_override("panel", gl)
	var col := Ui.vbox(v, 12)
	# 標題列：連線燈號、視窗名稱、可不可以操作
	var tm := MarginContainer.new()
	tm.add_theme_constant_override("margin_left", 20)
	tm.add_theme_constant_override("margin_right", 20)
	tm.add_theme_constant_override("margin_top", 4)
	col.add_child(tm)
	var tb := Ui.hbox(tm, 14)
	var dot := Panel.new()
	var ds := StyleBoxFlat.new()
	ds.bg_color = Ui.OK
	ds.set_corner_radius_all(9)
	ds.shadow_color = Color(Ui.OK, 0.45)
	ds.shadow_size = 7
	dot.add_theme_stylebox_override("panel", ds)
	dot.custom_minimum_size = Vector2(16, 16)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tb.add_child(dot)
	var tl := Ui.label(tb, st.title, fs - 2)
	tl.clip_text = true
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.label(tb, "可以操作" if control else "只能觀看", fs - 6, Ui.TEAL if control else Ui.MUTED)
	# 畫面：圓角玻璃
	var fr := AspectRatioContainer.new()
	fr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fr.ratio = st.tex.get_size().aspect() if st.tex else 16.0 / 9.0
	col.add_child(fr)
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.texture = st.tex
	var sm := ShaderMaterial.new()
	sm.shader = load("res://assets/shaders/cast_glass.gdshader")
	r.material = sm
	r.resized.connect(func(): sm.set_shader_parameter("size", r.size))
	fr.add_child(r)
	st.frame = fr
	st.wait = Ui.label(fr, "正在接收電腦畫面…", fs + 4, Ui.MUTED)
	st.wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	st.wait.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	st.wait.visible = st.tex == null
	var sf := CastSurface.new()
	sf.stream = st
	sf.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.add_child(sf)
	# 按鈕列
	var h := Ui.hbox(col, 14)
	var mk := func(t: String, cb: Callable, c := Ui.CAP) -> Button:
		var b: Button = Ui.cap_button(Ui.button(h, t, cb, fs), c, 22.0)
		b.custom_minimum_size = Vector2(150 if front else 116, 76 if front else 62)
		return b
	mk.call("鍵盤", func(): App.main.remote_keys(st.id, st.title), Color(0.20, 0.44, 0.86))
	var rb: Button = mk.call("右鍵", func(): pass)
	rb.pressed.connect(func(): sf.right = not sf.right; rb.text = "右鍵：請點位置" if sf.right else "右鍵")
	sf.used.connect(func(): rb.text = "右鍵")
	if not front:
		mk.call("移到正前方", func(): _side_panel.call_deferred(st, 3))
	st.note = Ui.label(h, "" if control else "要點選或打字，請在電腦管理網頁「投放」開放遠端操作", fs - 6, Ui.MUTED)
	st.note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st.note.clip_text = true
	var big: bool = App.main.stage.hall == "imax"
	var sc: StereoScreen = App.main.stage.screen
	var w := 6.4 if big else 1.55
	if slot == 3:
		w = 1.5 if App.xr else 1.3
	var p := Panel3D.make(App.main.stage, v, Vector2i(1840, 1230) if slot == 3 else Vector2i(1280, 880), w, Vector3.ZERO, 0.0, st.title, true)
	p.app_id = "cast"
	if slot == 3:
		var hp: Vector3 = App.main.user.head_pos()
		var y: float = App.main.user.head_yaw()
		p.global_position = hp + Vector3(-sin(y), 0, -cos(y)) * 1.35 + Vector3(0, 0.17 if App.xr else 0.32, 0)
		App.main.face_head(p)
	else:
		var side := -1.0 if slot == 0 else 1.0
		p.position = sc.position + Vector3(side * (sc.size.x * 0.5 + w * 0.42), 0, 1.5 if not big else 3.5)
		var e: Vector3 = App.main.stage.eye
		p.look_at(p.global_position + (p.global_position - e), Vector3.UP)
	st.panel = p
	st.rect = r


# ---------------------------------------------------------- 遠端操作：依序送出，前一批送完才送下一批
var control := false                # 電腦端有沒有開放
var _out: Array = []                # [[視窗, 事件], …]
var _sending := false


func send_input(id: String, ev: Dictionary) -> void:
	if not control:
		App.main._note("這台電腦的遠端操作是「禁止」。請在電腦管理網頁「投放」改成使用，再按「重新整理視窗」。")
		return
	if ev.t == "wheel" and not _out.is_empty() and _out[-1][0] == id and _out[-1][1].t == "wheel":
		_out[-1][1].d += ev.d
	elif ev.t == "text" and not _out.is_empty() and _out[-1][0] == id and _out[-1][1].t == "text":
		_out[-1][1].s += ev.s
	else:
		_out.append([id, ev])
	if not _sending:
		_flush()


func _flush() -> void:
	_sending = true
	while not _out.is_empty():
		var id: String = _out[0][0]
		var evs := []
		while not _out.is_empty() and _out[0][0] == id and evs.size() < 40:
			evs.append(_out.pop_front()[1])
		var r: Dictionary = await Net.call_api("POST", url() + "/api/cast/input?code=" + code().uri_encode(), {"id": id, "ev": evs}, false)
		var st = streams.get(id)
		if not r.ok:
			_out.clear()                        # 出錯就停：不要把後面的字打到別的地方
			Snd.play("fail", 0.5)
			App.main._note(str(r.error))
		if st and is_instance_valid(st.note):
			st.note.text = "" if r.ok else str(r.error)
	_sending = false


func _drop_panel(st: CastStream) -> void:
	if is_instance_valid(st.panel):
		st.panel.queue_free()
	st.panel = null
	st.rect = null
	st.note = null
	st.wait = null
	st.frame = null


func close_window(id: String) -> void:
	if not streams.has(id):
		return
	var st: CastStream = streams[id]
	streams.erase(id)
	_drop_panel(st)
	if st.on_screen:
		Player.clear_texture()
	st.stop()
	st.queue_free()
	changed.emit()


func close_panel(p: Panel3D) -> void:
	for id in streams.keys():
		if streams[id].panel == p:
			close_window(id)


func close_all() -> void:
	for id in streams.keys():
		close_window(id)


# ---------------------------------------------------------- 手機
func _process(dt: float) -> void:
	if OS.has_feature("web") or App.test_mode and not App.args.has("phone"):
		return
	_poll_t -= dt
	if _poll_t <= 0.0 and not _polling and url() != "" and code() != "":
		_poll_t = 1.2
		_poll()


func _poll() -> void:
	_polling = true
	var r: Dictionary = await Net.call_api("GET", url() + "/api/phone/poll?after=%d&code=%s" % [_phone_after, code().uri_encode()], null, false)
	_polling = false
	if not r.ok:
		_poll_t = 6.0
		return
	var first := _phone_after == 0
	for it in r.data.get("items", []):
		_phone_after = maxi(_phone_after, int(it.id))
		if first and float(it.get("age", 0)) > 60.0:
			continue                                     # 剛開程式：不要執行很久以前的
		_on_phone(it)


func _on_phone(it: Dictionary) -> void:
	match str(it.type):
		"cmd":
			if not App.can("PLAY"):
				return
			match str(it.text):
				"toggle": Player.toggle()
				"back": Player.seek(Player.position() - 10.0)
				"fwd": Player.seek(Player.position() + 10.0)
				"volup": App.settings.movie_volume = minf(1.0, float(App.settings.movie_volume) + 0.1)
				"voldown": App.settings.movie_volume = maxf(0.0, float(App.settings.movie_volume) - 0.1)
				"throw": phone_to_screen()
			return
		"text":
			App.main._note("手機傳來：%s" % it.text)
			if is_instance_valid(App.main.keys):
				(App.main.keys.ui as EyeKeys).set_text(str(it.text))
			elif App.can("PLAY"):
				var w = App.main.window("search")
				if w == null:
					w = App.main.open_app("search")
				w.ui.run(str(it.text))
			return
	phone_item = {"title": str(it.get("title", it.get("text", ""))), "type": it.type, "url": str(it.get("url", ""))}
	if phone_item.url.begins_with("/"):
		phone_item.url = url() + phone_item.url + "?code=" + code()
	if it.type == "image":
		var img := await fetch_image(phone_item.url)
		if img:
			phone_item.tex = ImageTexture.create_from_image(img)
	phone_items.push_front(phone_item)
	Snd.play("chime", 0.6)
	phone_changed.emit()
	App.main._note("手機傳來「%s」。看著桌上的手機往上甩，就會放到巨幕。" % str(phone_item.title).left(30))


func fetch_image(u: String) -> Image:
	var req := HTTPRequest.new()
	req.timeout = 30.0
	add_child(req)
	if req.request(u) != OK:
		req.queue_free()
		return null
	var r: Array = await req.request_completed
	req.queue_free()
	if r[0] != OK or r[1] != 200:
		return null
	return decode(r[3])


static func decode(b: PackedByteArray) -> Image:
	var im := Image.new()
	if b.size() < 12:
		return null
	var e := FAILED
	if b[0] == 0xFF and b[1] == 0xD8:
		e = im.load_jpg_from_buffer(b)
	elif b[0] == 0x89:
		e = im.load_png_from_buffer(b)
	elif b[8] == 0x57 and b[9] == 0x45:
		e = im.load_webp_from_buffer(b)
	if e != OK:
		return null
	if maxi(im.get_width(), im.get_height()) > 4096:
		var k := 4096.0 / maxi(im.get_width(), im.get_height())
		im.resize(int(im.get_width() * k), int(im.get_height() * k))
	return im


func phone_to_screen() -> void:
	if phone_item.is_empty():
		return
	if phone_item.has("tex"):
		App.main.stage.stop_movie()
		Player.show_texture(phone_item.tex, "手機照片：" + phone_item.title)
	elif str(phone_item.url) != "":
		App.main.stage.play({"title": phone_item.title, "url": phone_item.url, "fmt": ""}, 0.0)


# ================================================================ 接收一個視窗的影像串流
class CastStream:
	extends Node
	signal ended(why: String)
	var id := ""
	var title := ""
	var tex: ImageTexture
	var panel: Panel3D
	var rect: TextureRect
	var note: Label
	var wait: Label
	var frame: AspectRatioContainer
	var on_screen := false
	var fmt := "flat"
	var fps := 0.0
	var _tcp: StreamPeerTCP
	var _th: Thread
	var _stop := false
	var _mx := Mutex.new()
	var _img: Image
	var _why := ""
	var _n := 0

	func start(base: String, code: String) -> void:
		_th = Thread.new()
		_th.start(_run.bind(base, code))

	func _run(base: String, code: String) -> void:
		var hp := base.trim_prefix("http://").split(":")
		_tcp = StreamPeerTCP.new()
		_tcp.connect_to_host(hp[0], int(hp[1]) if hp.size() > 1 else 80)
		var t0 := Time.get_ticks_msec()
		while _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING and not _stop:
			_tcp.poll()
			OS.delay_msec(5)
			if Time.get_ticks_msec() - t0 > 6000:
				break
		if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_why = "連不上電腦"
			return
		_tcp.set_no_delay(true)
		_tcp.put_data(("GET /cast/stream?id=%s&code=%s HTTP/1.1\r\nHost: %s\r\nConnection: close\r\n\r\n" % [id.uri_encode(), code.uri_encode(), hp[0]]).to_utf8_buffer())
		var buf := PackedByteArray()
		var head := false
		var last := Time.get_ticks_msec()
		while not _stop:
			_tcp.poll()
			var n := _tcp.get_available_bytes()
			if n <= 0:
				if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
					_why = "視窗已關閉" if head else "電腦拒絕連線"
					return
				if Time.get_ticks_msec() - last > 12000:
					_why = "沒有畫面"
					return
				OS.delay_msec(3)
				continue
			last = Time.get_ticks_msec()
			buf.append_array(_tcp.get_data(n)[1])
			if not head:
				var s := buf.slice(0, mini(buf.size(), 2000)).get_string_from_ascii()
				var e := s.find("\r\n\r\n")
				if e < 0:
					continue
				if not s.contains(" 200 "):
					_why = "配對碼不正確或視窗已關閉"
					return
				buf = buf.slice(e + 4)
				head = true
			while buf.size() >= 4:
				var len_ := (buf[0] << 24) | (buf[1] << 16) | (buf[2] << 8) | buf[3]
				if len_ <= 0 or len_ > 8000000:
					_why = "資料錯誤"
					return
				if buf.size() < 4 + len_:
					break
				var j := buf.slice(4, 4 + len_)
				buf = buf.slice(4 + len_)
				if buf.size() > 400000:              # 來不及看：跳過舊畫面
					continue
				var im := Image.new()
				if im.load_jpg_from_buffer(j) == OK:
					im.convert(Image.FORMAT_RGB8)
					_mx.lock()
					_img = im
					_mx.unlock()

	func _process(dt: float) -> void:
		_mx.lock()
		var im := _img
		_img = null
		_mx.unlock()
		fps = lerpf(fps, (1.0 if im else 0.0) / maxf(dt, 0.001), 0.03)
		if im:
			_n += 1
			if tex == null or Vector2i(tex.get_size()) != im.get_size():
				tex = ImageTexture.create_from_image(im)
				if is_instance_valid(rect):
					rect.texture = tex
					frame.ratio = tex.get_size().aspect()
					wait.visible = false
				if on_screen:
					Cast._show(self)
			else:
				tex.update(im)
		if _th and not _th.is_alive():
			_th.wait_to_finish()
			_th = null
			if not _stop:
				ended.emit(_why)

	func stop() -> void:
		_stop = true
		if _th:
			_th.wait_to_finish()
			_th = null
		if _tcp:
			_tcp.disconnect_from_host()

	func _exit_tree() -> void:
		stop()


# ================================================================ macOS 桌機版：把這台電腦的螢幕分享給頭盔
class CastHost:
	extends Node
	var code := ""
	var _srv := TCPServer.new()
	var _udp := UDPServer.new()
	var _clients: Array = []
	var _t := 0.0
	var _fail := []

	func _ready() -> void:
		code = "%06d" % (randi() % 1000000)
		_srv.listen(HOST_PORT)
		_udp.listen(Net.DISCOVERY_PORT)

	func viewers() -> int:
		return _clients.filter(func(c): return c.has("on")).size()

	func _process(dt: float) -> void:
		_udp.poll()
		while _udp.is_connection_available():
			var p := _udp.take_connection()
			if p.get_packet().get_string_from_utf8().begins_with("ZMSCINEMA?"):
				p.put_packet(JSON.stringify({"port": HOST_PORT, "cast": 1, "host": "%s（Mac）" % OS.get_environment("USER")}).to_utf8_buffer())
		while _srv.is_connection_available():
			_clients.append({"c": _srv.take_connection(), "b": PackedByteArray(), "t": 0.0})
		for c in _clients.duplicate():
			var s: StreamPeerTCP = c.c
			s.poll()
			if s.get_status() != StreamPeerTCP.STATUS_CONNECTED:
				_clients.erase(c)
				continue
			if not c.has("on"):
				var n := s.get_available_bytes()
				if n > 0:
					c.b.append_array(s.get_data(n)[1])
				var h: String = (c.b as PackedByteArray).get_string_from_ascii()
				if h.contains("\r\n\r\n"):
					_request(c, h)
				elif c.b.size() > 8000:
					_clients.erase(c)
		_t -= dt
		if _t <= 0.0 and viewers() > 0:
			_t = 0.1
			var im := DisplayServer.screen_get_image(DisplayServer.window_get_current_screen())
			if im:
				if im.get_width() > 1600:
					im.resize(1600, int(im.get_height() * 1600.0 / im.get_width()), Image.INTERPOLATE_BILINEAR)
				im.convert(Image.FORMAT_RGB8)
				var j := im.save_jpg_to_buffer(0.72)
				var l := j.size()
				var pk := PackedByteArray([l >> 24, (l >> 16) & 255, (l >> 8) & 255, l & 255]) + j
				for c in _clients:
					if c.has("on"):
						c.c.put_data(pk)

	func _request(c: Dictionary, h: String) -> void:
		var path := h.get_slice(" ", 1)
		var now := Time.get_ticks_msec() / 1000.0
		_fail = _fail.filter(func(x): return now - x < 300.0)
		var ok: bool = _fail.size() < 10 and path.get_slice("code=", 1).get_slice("&", 0) == code
		if path.contains("code=") and not ok:
			_fail.append(now)
		if path.begins_with("/api/cast/windows") and ok:
			_reply(c, 200, JSON.stringify({"windows": [{"id": "screen", "title": "Mac 整個螢幕", "w": 1600, "h": 1000}]}))
		elif path.begins_with("/cast/stream") and ok:
			c.c.put_data("HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nConnection: close\r\n\r\n".to_utf8_buffer())
			c.on = true
		elif path.begins_with("/api/hello"):
			_reply(c, 200, JSON.stringify({"server": "zms-cinema-cast"}))
		else:
			_reply(c, 400, JSON.stringify({"error": "配對碼不正確" if _fail.size() < 10 else "輸入錯誤太多次，請 5 分鐘後再試"}))

	func _reply(c: Dictionary, st: int, body: String) -> void:
		var b := body.to_utf8_buffer()
		c.c.put_data(("HTTP/1.1 %d OK\r\nContent-Type: application/json; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [st, b.size()]).to_utf8_buffer() + b)
		c.b = PackedByteArray()
