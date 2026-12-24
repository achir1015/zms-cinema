extends Node
## 影片播放（autoload「Player」）：網址或檔案 → 銀幕。
##   Windows／macOS：隨附 FFmpeg 解碼（支援 MP4、MKV、WebM、HLS…），聲音為主時脈。
##   Meta Quest／Android：系統 MediaPlayer 硬體解碼 → 外部貼圖（4K 也順）。
##   線上版：瀏覽器 <video>，直接把畫面上傳到顯示卡。
## 自動判斷 3D 格式：片單設定 → 檔名關鍵字 → 長寬比 → 畫面內容比對。

signal state_changed
signal failed(msg: String)
signal finished

var state := "idle"                    # idle、loading、playing、paused、ended、error
var url := ""
var title := ""
var meta := {}                         # 片單資料
var duration := 0.0
var vsize := Vector2i.ZERO
var layout := "flat"
var layout_from := ""                  # 格式是怎麼判斷出來的
var error := ""
var screen: StereoScreen
var _b: RefCounted                     # 後端
var _probe_t := 0.0
var _probe_n := 0
var _votes := {}
var _fmt_fixed := false
var _tex_mode := false                 # 銀幕目前是投放畫面（不是影片）
var _gen := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func active() -> bool:
	return state in ["loading", "playing", "paused"]


var _cache: StreamCache
var _still := 0.0                      # 播放位置停住多久
var _lp := -1.0


## 等待畫面：{"p": 0～1（-1＝還不知道）, "text": …}；不用等就是空的
func waiting() -> Dictionary:
	if state == "loading":
		if _b is WebBackend:
			return {"p": _b.progress(), "text": "載入中"}
		if _cache == null:
			return {"p": -1.0, "text": "正在連線"}
		if _cache.total == 0:
			return {"p": 0.0, "text": "正在連線"}
		return {"p": _cache.progress(), "text": _cache.err if _cache.err != "" else "載入中", "mb": _cache.speed()}
	if state == "playing" and _still > 1.0 and _b and not _b.done:
		if _b is WebBackend:
			return {"p": _b.progress(), "text": "緩衝中"}
		if _cache:
			return {"p": minf(_cache.refill(), 0.99), "text": _cache.err if _cache.err != "" else "緩衝中", "mb": _cache.speed()}
		return {"p": -1.0, "text": "緩衝中"}
	return {}


func _drop_cache() -> void:
	if _cache:
		_cache.stop()
		_cache = null


func position() -> float:
	return _b.position() if _b else 0.0


## 播放。item：{title, url, fmt, …}
func play(item: Dictionary, at := 0.0, paused := false) -> void:
	stop(false)
	_gen += 1
	var g := _gen
	meta = item
	url = str(item.get("url", ""))
	title = str(item.get("title", url.get_file().uri_decode()))
	error = ""
	layout_from = ""                     # 不能留著上一部片的「手動」，否則會存到這部片
	_state("loading")
	var u: Dictionary = await Catalog.resolve(url)
	if g != _gen:
		return
	if u.error != "":
		_fail(u.error)
		return
	if title == "" or title == url:
		title = str(u.get("title", ""))
	if title == "":
		title = url.get_slice("?", 0).get_file().uri_decode()
	if OS.has_feature("web"):
		_b = WebBackend.new()
	elif OS.get_name() == "Android":
		_b = AndroidBackend.new()
	else:
		_b = FfBackend.new()
	var fmt := str(item.get("fmt", ""))
	if fmt == "" or fmt == "auto":
		fmt = guess_name(str(u.url) + " " + url + " " + title)
		layout_from = "檔名" if fmt != "" else ""
	else:
		layout_from = "片單"
	var src := str(u.url)
	if not OS.has_feature("web") and StreamCache.fits(src):
		var c := StreamCache.new()
		_cache = c
		var lu: String = await c.start(src, self, at, float(item.get("dur", 0.0)), u.get("alts", []))
		if g != _gen:
			c.stop()
			return
		if lu != "":
			src = lu
			var t0 := Time.get_ticks_msec()
			while not c.ready() and Time.get_ticks_msec() - t0 < 90000:
				await get_tree().process_frame
				if g != _gen:
					return
			print("BUFFER ", snappedf((Time.get_ticks_msec() - t0) / 1000.0, 0.1), "s ", c.bytes_in / 1048576, "MB lead=", c._lead, " need=", snappedf(c._bps / 1048576.0, 0.01), "MB/s got=", snappedf(c.speed(), 0.01))
		else:
			_drop_cache()
	var e: String = await _b.open(src, at, self)
	if g != _gen:
		return
	if e != "":
		_fail(e)
		return
	vsize = _b.size
	duration = _b.duration
	if fmt == "":
		fmt = guess_ratio(vsize)
		layout_from = "長寬比" if fmt != "" else ""
	elif fmt == "sbs":
		fmt = "sbs_full" if float(vsize.x) / vsize.y > 2.7 else "sbs_half"
	elif fmt == "ou":
		fmt = "ou_full" if float(vsize.x) / vsize.y < 1.25 else "ou_half"
	_fmt_fixed = fmt != ""
	_votes = {}
	_probe_n = 0
	_probe_t = 1.0
	set_layout(fmt if fmt != "" else "flat", layout_from)
	_tex_mode = false
	_state("playing")
	if paused:
		pause()
	print("PLAY ", title, " ", vsize, " ", snappedf(duration, 0.1), "s layout=", layout, " (", layout_from, ")")


func set_layout(l: String, from := "手動") -> void:
	layout = l
	layout_from = from
	if from == "手動":
		_fmt_fixed = true
	if screen:
		screen.set_layout(l)
	state_changed.emit()


## 不要手動選的格式，回到片單標示或自動判斷
func auto_layout() -> void:
	var f := str(Catalog.film(url).get("fmt", ""))
	meta = meta.duplicate()
	meta.erase("fmt")
	if f == "":
		f = guess_name(url + " " + title)
		if f == "sbs" or f == "ou":
			f += "_half"
	_fmt_fixed = f != ""
	_votes = {}
	_probe_n = 0
	set_layout(f if f != "" else guess_ratio(vsize) if guess_ratio(vsize) != "" else "flat", "片單" if f != "" else "")


func _state(s: String) -> void:
	state = s
	state_changed.emit()


func _fail(m: String) -> void:
	error = m
	if _b:
		_b.close()
		_b = null
	_drop_cache()
	_state("error")
	failed.emit(m)
	print("PLAY_FAIL ", m)


func pause() -> void:
	if _b and state == "playing":
		_b.pause(true)
		_state("paused")


func resume() -> void:
	if _b and state == "paused":
		_b.pause(false)
		_state("playing")
	elif state in ["ended", "error"] and url != "":
		play(meta)


func toggle() -> void:
	if state == "playing":
		pause()
	else:
		resume()


func seek(t: float) -> void:
	if _b and active():
		_b.seek(clampf(t, 0.0, maxf(duration - 0.5, 0.0) if duration > 0.0 else t))
		state_changed.emit()


func stop(clear := true) -> void:
	_gen += 1
	if _b:
		_b.close()
		_b = null
	_drop_cache()
	_still = 0.0
	if clear:
		url = ""
		title = ""
		if screen and not _tex_mode:
			screen.clear()
		_state("idle")


## 把一張貼圖（電腦視窗、手機照片）放上巨幕
func show_texture(t: Texture2D, name_: String, l := "flat") -> void:
	stop()
	_tex_mode = true
	title = name_
	screen.set_source("rgb", {"tex": t}, Vector2i(t.get_size()))
	set_layout(l, "投放")


func clear_texture() -> void:
	if _tex_mode:
		_tex_mode = false
		title = ""
		screen.clear()
		state_changed.emit()


func showing_texture() -> bool:
	return _tex_mode


func volume_changed() -> void:
	if _b:
		_b.set_volume(vol())


func vol() -> float:
	return clampf(float(App.settings.movie_volume), 0.0, 1.0) * (0.25 if Snd.speaking() else 1.0)


var _lastv := -1.0


func _process(dt: float) -> void:
	if _b == null or screen == null:
		return
	_b.tick(dt)
	if _b == null:
		return
	var ps: float = _b.position()
	_still = 0.0 if state != "playing" or absf(ps - _lp) > 0.001 else _still + dt
	_lp = ps
	var src: Dictionary = _b.source()
	if not src.is_empty():
		screen.set_source(src.kind, src.tex, vsize)
	if absf(vol() - _lastv) > 0.01:
		_lastv = vol()
		_b.set_volume(_lastv)
	if _b.err != "":
		_fail(_b.err)
		return
	if _b.done and state == "playing":
		_state("ended")
		finished.emit()
	if state == "playing" and not _fmt_fixed and _probe_n < 8:
		_probe_t -= dt
		if _probe_t <= 0.0:
			_probe_t = 1.5
			_probe_n += 1
			_vote()


## 看畫面內容投票：連續看到 3 次一樣的結果才切換
func _vote() -> void:
	var g := _gen
	var r: String = await screen.probe()
	if g != _gen or r == "?":
		return
	_votes[r] = int(_votes.get(r, 0)) + 1
	if int(_votes[r]) >= 3:
		_fmt_fixed = true
		if r != "":
			set_layout(r + "_half", "畫面內容")
			print("LAYOUT ", layout, " by content")


static func guess_name(s: String) -> String:
	s = s.to_lower().uri_decode()
	for ch in ["_", "-", ".", "/", "(", ")", "[", "]", "?", "=", "&", "+"]:
		s = s.replace(ch, " ")
	var w := s.split(" ", false)
	var has := func(a: Array) -> bool:
		for x in a:
			if x in w:
				return true
		return false
	var sbs: bool = has.call(["sbs", "hsbs", "fsbs", "halfsbs", "fullsbs", "3dh", "lr", "sidebyside", "180x180"]) or s.contains("side by side") or s.contains("左右")
	var ou: bool = has.call(["ou", "hou", "tab", "htab", "tb", "3dv", "overunder", "topbottom", "360x360"]) or s.contains("top bottom") or s.contains("top and bottom") or s.contains("over under") or s.contains("上下")
	if has.call(["180", "vr180", "180x180"]) or s.contains("180°"):
		return "ou180" if ou else "sbs180"
	if has.call(["360", "vr360", "360x360"]) or s.contains("360°"):
		return "sbs360" if sbs else ("ou360" if ou else "mono360")
	if has.call(["hsbs", "halfsbs"]) or (sbs and has.call(["half"])):
		return "sbs_half"
	if has.call(["fsbs", "fullsbs"]) or (sbs and has.call(["full"])):
		return "sbs_full"
	if sbs:
		return "sbs"
	if ou:
		return "ou"
	return ""


static func guess_ratio(v: Vector2i) -> String:
	var a := float(v.x) / maxf(v.y, 1)
	if a > 2.95:
		return "sbs_full"
	if a > 0.8 and a < 0.96 and v.y >= 1080:
		return "ou_full"
	return ""


static func hms(t: float) -> String:
	var s := int(maxf(t, 0.0))
	return "%d:%02d:%02d" % [s / 3600, s / 60 % 60, s % 60] if s >= 3600 else "%d:%02d" % [s / 60, s % 60]


func _exit_tree() -> void:
	stop(false)
	var th: Thread = get_meta("probe") if has_meta("probe") else null
	if th and th.is_started():
		th.wait_to_finish()


# ================================================================ Windows／macOS：FFmpeg
class FfBackend:
	extends RefCounted
	var size := Vector2i.ZERO
	var duration := 0.0
	var done := false
	var err := ""
	var fps := 24.0
	var has_audio := false
	var _url := ""
	var _t0 := 0.0
	var _paused := false
	var _run: Dictionary = {}              # 這一次解碼（換位置就換一組）
	var _tex := {}
	var _node: Node
	var _au: AudioStreamPlayer
	var _pb: AudioStreamGeneratorPlayback
	var _clock := 0.0
	var _pushed := 0
	var _shown := -1
	var _started := false
	const RATE := 48000

	static func exe() -> String:
		var d := OS.get_executable_path().get_base_dir()
		var n := "ffmpeg.exe" if OS.get_name() == "Windows" else "ffmpeg"
		for p in [d.path_join("tools").path_join(n), d.path_join("../Resources").path_join(n), ProjectSettings.globalize_path("res://").path_join("vendor").path_join(n)]:
			if FileAccess.file_exists(p):
				return p
		return n

	func net_args() -> PackedStringArray:
		if _url.begins_with("http"):
			return PackedStringArray(["-user_agent", "ZMSCinema/" + App.APP_VERSION, "-reconnect", "1", "-reconnect_streamed", "1", "-reconnect_delay_max", "5"])
		return PackedStringArray()

	func open(u: String, at: float, node: Node) -> String:
		_url = u
		_node = node
		var known: Dictionary = node.meta if node.meta.has("fps") and int(node.meta.get("w", 0)) > 0 else {}
		if not known.is_empty():                # 片單已經有規格：不用再探測，開播快一倍
			size = Vector2i(int(known.w), int(known.h))
			duration = float(known.dur)
			fps = clampf(float(known.fps), 8.0, 60.0)
			has_audio = bool(known.audio)
		else:
			var e: String = await _probe_info(u, node)
			if e != "":
				return e
		# 筆電內顯：寬度最多 2560（左右全寬 3D 可到 3840）
		var mx := 3840 if float(size.x) / size.y > 2.7 else 2560
		if size.x > mx:
			size = Vector2i(mx, int(round(float(size.y) * mx / size.x / 2.0)) * 2)
		size = Vector2i(size.x / 2 * 2, size.y / 2 * 2)
		_au = AudioStreamPlayer.new()
		var g := AudioStreamGenerator.new()
		g.mix_rate = RATE
		g.buffer_length = 0.35
		_au.stream = g
		node.add_child(_au)
		_begin(at)
		return ""

	func _probe_info(u: String, node: Node) -> String:
		var th := Thread.new()
		node.set_meta("probe", th)
		var a := PackedStringArray(["-hide_banner"]) + (PackedStringArray(["-rw_timeout", "15000000"]) if u.begins_with("http") else PackedStringArray()) + net_args() + PackedStringArray(["-i", u])
		th.start(func():
			var o := []
			OS.execute(exe(), a, o, true)
			return "" if o.is_empty() else str(o[0]))
		while th.is_alive():
			await node.get_tree().process_frame
		var info: String = th.wait_to_finish()
		var re := RegEx.create_from_string("Video: .*?[ ,](\\d{2,5})x(\\d{2,5})")
		var m := re.search(info)
		if m == null:
			var why := "這個網址不是可以播放的影片"
			for k in [["401", "「我的影片」要先登入會員才能看（主畫面「帳號」）"], ["404", "找不到影片（404）"], ["403", "網站不允許播放（403）"], ["Failed to resolve", "找不到這個網站，請確認網路與網址"], ["timed out", "連線逾時"], ["No such file", "找不到檔案"]]:
				if info.contains(k[0]):
					why = k[1]
			return why
		size = Vector2i(int(m.get_string(1)), int(m.get_string(2)))
		m = RegEx.create_from_string("Duration: (\\d+):(\\d+):([\\d.]+)").search(info)
		if m:
			duration = int(m.get_string(1)) * 3600.0 + int(m.get_string(2)) * 60.0 + float(m.get_string(3))
		m = RegEx.create_from_string("([\\d.]+) fps").search(info)
		fps = clampf(float(m.get_string(1)) if m else 24.0, 8.0, 60.0)
		has_audio = info.contains("Audio:")
		return ""

	func _begin(at: float) -> void:
		_kill()
		_t0 = at
		_clock = 0.0
		_pushed = 0
		_shown = -1
		_started = false
		done = false
		var ss := PackedStringArray(["-ss", "%.2f" % at]) if at > 0.05 else PackedStringArray()
		var base := PackedStringArray(["-hide_banner", "-loglevel", "error", "-nostdin"])
		var va := base + PackedStringArray(["-hwaccel", "auto"]) + net_args() + ss + PackedStringArray(["-i", _url, "-map", "0:v:0", "-an", "-sn", "-vf",
			"fps=%s,scale=%d:%d:flags=bilinear,format=yuv420p" % [str(snappedf(fps, 0.001)), size.x, size.y], "-f", "rawvideo"])
		var aa := base + net_args() + ss + PackedStringArray(["-i", _url, "-map", "0:a:0", "-vn", "-sn", "-ac", "2", "-ar", str(RATE), "-f", "f32le"])
		var r := {"stop": false, "q": [], "aq": [], "mx": Mutex.new(), "veof": false, "aeof": not has_audio}
		r.v = _spawn(va)
		if r.v.is_empty():
			err = "找不到播放元件（FFmpeg），請重新安裝"
			return
		if has_audio:
			r.a = _spawn(aa)
		_run = r
		r.vt = Thread.new()
		r.vt.start(FfBackend._read_video.bind(r, size))
		if has_audio:
			r.at = Thread.new()
			r.at.start(FfBackend._read_audio.bind(r))
		_au.stop()
		_au.play()
		_pb = _au.get_stream_playback()

	## 解碼程式把資料送到本機 127.0.0.1 的臨時連接埠（Windows 的管線太慢，每秒只有約 2 MB）
	static func _spawn(a: PackedStringArray) -> Dictionary:
		var srv := TCPServer.new()
		if srv.listen(0, "127.0.0.1") != OK:
			return {}
		var pid := OS.create_process(exe(), a + PackedStringArray(["tcp://127.0.0.1:%d" % srv.get_local_port()]))
		return {} if pid <= 0 else {"pid": pid, "srv": srv}

	static func _accept(c: Dictionary, r: Dictionary) -> StreamPeerTCP:
		while not r.stop:
			if c.srv.is_connection_available():
				var p: StreamPeerTCP = c.srv.take_connection()
				c.srv.stop()
				return p
			if not OS.is_process_running(c.pid):
				return null
			OS.delay_msec(3)
		return null

	static func _full(p: StreamPeerTCP, n: int, r: Dictionary) -> PackedByteArray:
		if p == null or r.stop:
			return PackedByteArray()
		var d: Array = p.get_data(n)                   # 等到整塊收齊；程式結束（連線關閉）就回傳錯誤
		return d[1] if d[0] == OK else PackedByteArray()

	static func _read_video(r: Dictionary, s: Vector2i) -> void:
		var f := _accept(r.v, r)
		var ny := s.x * s.y
		var nc := ny / 4
		var i := 0
		while not r.stop:
			r.mx.lock()
			var n: int = r.q.size()
			r.mx.unlock()
			if n >= 8:
				OS.delay_msec(4)
				continue
			var b := _full(f, ny + nc * 2, r)
			if b.size() < ny + nc * 2:
				break
			var im := [Image.create_from_data(s.x, s.y, false, Image.FORMAT_R8, b.slice(0, ny)),
				Image.create_from_data(s.x / 2, s.y / 2, false, Image.FORMAT_R8, b.slice(ny, ny + nc)),
				Image.create_from_data(s.x / 2, s.y / 2, false, Image.FORMAT_R8, b.slice(ny + nc))]
			r.mx.lock()
			r.q.append([i, im])
			r.mx.unlock()
			i += 1
		r.veof = true

	static func _read_audio(r: Dictionary) -> void:
		var f := _accept(r.a, r)
		while not r.stop:
			r.mx.lock()
			var n: int = r.aq.size()
			r.mx.unlock()
			if n >= 60:
				OS.delay_msec(8)
				continue
			var b := _full(f, 2048 * 8, r)
			if b.size() >= 8:
				r.mx.lock()
				r.aq.append(b.slice(0, b.size() / 8 * 8).to_vector2_array())
				r.mx.unlock()
			if b.size() < 2048 * 8:
				break
		r.aeof = true

	func position() -> float:
		return _t0 + _clock

	func tick(dt: float) -> void:
		if _run.is_empty() or _paused:
			return
		var r := _run
		r.mx.lock()
		var ready: bool = r.q.size() > 2 or r.veof
		r.mx.unlock()
		if not _started:
			if not ready or (has_audio and r.aq.is_empty() and not r.aeof):
				return
			_started = true
			if r.veof and r.q.is_empty() and _shown < 0:
				err = "影片無法解碼" if _t0 < 0.1 else ""
				done = true
				return
		# 聲音送進播放緩衝
		var fed := false
		while has_audio and _pb and _pb.get_frames_available() >= 2048:
			r.mx.lock()
			var c = r.aq.pop_front() if not r.aq.is_empty() else null
			r.mx.unlock()
			if c == null:
				break
			_pb.push_buffer(c)
			_pushed += (c as PackedVector2Array).size()
			fed = true
		if has_audio and not (r.aeof and r.aq.is_empty()):
			# 主時脈＝已經播出去的聲音；平滑推進
			var total := int(RATE * 0.35)
			var heard := maxf(0.0, float(_pushed - (total - _pb.get_frames_available())) / RATE)
			var nx := _clock + dt
			_clock = nx if absf(heard - nx) < 0.05 else (nx + (heard - nx) * 0.12 if absf(heard - nx) < 0.6 else heard)
		else:
			_clock += dt
		# 挑出該顯示的一格
		var want := int(_clock * fps)
		var show = null
		r.mx.lock()
		while not r.q.is_empty() and int(r.q[0][0]) <= want:
			show = r.q.pop_front()
		if r.q.is_empty() and show == null and not r.veof and want > _shown + int(fps * 0.4):
			_clock = float(_shown + 1) / fps         # 網路太慢：等畫面
		var empty: bool = r.q.is_empty() and r.veof
		r.mx.unlock()
		if show != null:
			_shown = show[0]
			_upload(show[1])
		if empty and (r.aeof and r.aq.is_empty() or not has_audio):
			done = true

	func _upload(im: Array) -> void:
		var k := ["ty", "tu", "tv"]
		for i in 3:
			if _tex.has(k[i]):
				(_tex[k[i]] as ImageTexture).update(im[i])
			else:
				_tex[k[i]] = ImageTexture.create_from_image(im[i])

	func source() -> Dictionary:
		return {} if _tex.is_empty() else {"kind": "yuv", "tex": _tex}

	func pause(on: bool) -> void:
		_paused = on
		if _au:
			_au.stream_paused = on

	func seek(t: float) -> void:
		_begin(t)

	func set_volume(v: float) -> void:
		if _au:
			_au.volume_db = linear_to_db(maxf(v, 0.0001))

	func _kill() -> void:
		if _run.is_empty():
			return
		var r := _run
		_run = {}
		r.stop = true
		for k in ["v", "a"]:
			if r.has(k) and not r[k].is_empty():
				OS.kill(int(r[k].pid))
		for k in ["vt", "at"]:
			if r.has(k):
				(r[k] as Thread).wait_to_finish()

	func close() -> void:
		_kill()
		if _au:
			_au.queue_free()
			_au = null


# ================================================================ Quest／Android：MediaPlayer 硬體解碼
class AndroidBackend:
	extends RefCounted
	var size := Vector2i.ZERO
	var duration := 0.0
	var done := false
	var err := ""
	var _mp
	var _st
	var _surf
	var _ext: ExternalTexture
	var _ok := false
	var _pos := 0.0
	var _pt := 0.0
	var _paused := false
	var _end_t := 0.0
	var _closed := false
	var _run_ok := true
	var _real := -1.0
	var _preparing := false

	func open(u: String, at: float, node: Node) -> String:
		_ext = ExternalTexture.new()
		_ext.size = Vector2(16, 9)
		var id := _ext.get_external_texture_id()
		_st = JavaClassWrapper.wrap("android.graphics.SurfaceTexture").SurfaceTexture(id)
		if _st == null:
			return "頭盔無法建立影片貼圖"
		_surf = JavaClassWrapper.wrap("android.view.Surface").Surface(_st)
		_mp = JavaClassWrapper.wrap("android.media.MediaPlayer").MediaPlayer()
		_mp.setSurface(_surf)
		_preparing = true
		var th := Thread.new()
		th.start(func():
			_mp.setDataSource(u)
			var e = JavaClassWrapper.get_exception()
			if e:
				return "無法開啟影片：" + str(e.toString())
			_mp.prepare()
			e = JavaClassWrapper.get_exception()
			return "這個影片無法播放（網址失效、格式不支援或網路不通）" if e else "")
		while th.is_alive():
			await node.get_tree().process_frame
		var r: String = th.wait_to_finish()
		_preparing = false
		if _closed:
			_release()
			return "已取消"
		if r != "":
			close()
			return r
		size = Vector2i(_mp.getVideoWidth(), _mp.getVideoHeight())
		if size.x == 0:
			close()
			return "這個檔案沒有畫面"
		duration = maxf(0.0, _mp.getDuration() / 1000.0)
		_ext.size = Vector2(size)
		_ok = true
		if at > 0.5:
			_mp.seekTo(int(at * 1000.0))
		_mp.start()
		return ""

	func position() -> float:
		return _pos

	func tick(dt: float) -> void:
		if not _ok:
			return
		RenderingServer.call_on_render_thread(_update)
		if not _paused and _run_ok:
			_pos += dt
		_pt -= dt
		if _pt <= 0.0:
			_pt = 0.5
			var np: float = _mp.getCurrentPosition() / 1000.0
			_run_ok = absf(np - _real) > 0.02     # 等網路時位置不動：不要自己往前估
			_real = np
			_pos = np
			if not _paused and not _mp.isPlaying():
				_end_t += 0.5
				if _end_t > 1.0 and duration > 0.0 and _pos > duration - 2.0:
					done = true
			else:
				_end_t = 0.0

	func _update() -> void:
		if _st:
			_st.updateTexImage()

	func source() -> Dictionary:
		return {"kind": "ext", "tex": {"tex": _ext}} if _ok else {}

	func pause(on: bool) -> void:
		_paused = on
		if _ok:
			if on:
				_mp.pause()
			else:
				_mp.start()

	func seek(t: float) -> void:
		_mp.seekTo(int(t * 1000.0))
		_pos = t
		_pt = 0.7
		done = false

	func set_volume(v: float) -> void:
		if _mp:
			_mp.setVolume(v, v)

	func close() -> void:
		_ok = false
		_closed = true
		if not _preparing:                        # 還在開檔的執行緒會用到播放器：等它結束再釋放
			_release()

	func _release() -> void:
		if _mp:
			_mp.release()
			_mp = null
		if _surf:
			_surf.release()
			_surf = null
		if _st:
			_st.release()
			_st = null


# ================================================================ 線上版：瀏覽器 <video>
class WebBackend:
	extends RefCounted
	var size := Vector2i.ZERO
	var duration := 0.0
	var done := false
	var err := ""
	var _tex: ImageTexture
	var _paused := false
	static var _js := false

	## 做法：先請 Godot 建一張特殊大小的貼圖，攔截 WebGL 呼叫記住那張貼圖，之後每格由瀏覽器直接把影片畫面上傳上去（不經過 CPU）
	const JS := """
window.zmsV = window.zmsV || (function(){
 var o = {gl:null, tex:null, v:null, w:0, h:0, want:0};
 var P = WebGL2RenderingContext.prototype;
 ['texImage2D','texStorage2D'].forEach(function(fn){ var f = P[fn]; P[fn] = function(){
   if (o.want && arguments[3] === o.want && arguments[4] === 2) { o.gl = this; o.tex = this.getParameter(this.TEXTURE_BINDING_2D); o.want = 0; }
   return f.apply(this, arguments); }; });
 o.open = function(u, at){ o.close(); var v = document.createElement('video'); v.crossOrigin = 'anonymous'; v.playsInline = true; v.preload = 'auto'; o.err = ''; o.v = v;
   v.onerror = function(){ o.err = '瀏覽器無法播放這個影片（網站可能不允許跨站播放）'; };
   v.src = u; if (at > 0.5) v.currentTime = at; var p = v.play(); if (p) p.catch(function(e){ if (e.name === 'NotAllowedError') { v.muted = true; v.play(); var un = function(){ v.muted = false; removeEventListener('pointerdown', un, true); }; addEventListener('pointerdown', un, true); } }); };
 o.close = function(){ if (o.v) { o.v.pause(); o.v.removeAttribute('src'); o.v.load(); o.v = null; } };
 o.draw = function(){ var v = o.v, g = o.gl; if (!v || !g || !o.tex || v.readyState < 2) return 0;
   var au = g.getParameter(g.ACTIVE_TEXTURE), b = g.getParameter(g.TEXTURE_BINDING_2D), fy = g.getParameter(g.UNPACK_FLIP_Y_WEBGL), pm = g.getParameter(g.UNPACK_PREMULTIPLY_ALPHA_WEBGL), pb = g.getParameter(g.PIXEL_UNPACK_BUFFER_BINDING), ra = g.getParameter(g.UNPACK_ALIGNMENT);
   g.bindBuffer(g.PIXEL_UNPACK_BUFFER, null); g.bindTexture(g.TEXTURE_2D, o.tex); g.pixelStorei(g.UNPACK_FLIP_Y_WEBGL, false); g.pixelStorei(g.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false); g.pixelStorei(g.UNPACK_ALIGNMENT, 1);
   try { g.texImage2D(g.TEXTURE_2D, 0, g.RGBA, g.RGBA, g.UNSIGNED_BYTE, v); g.texParameteri(g.TEXTURE_2D, g.TEXTURE_MAX_LEVEL, 0); } catch (e) { o.err = '這個網站不允許跨站顯示影片畫面'; }
   g.bindTexture(g.TEXTURE_2D, b); g.bindBuffer(g.PIXEL_UNPACK_BUFFER, pb); g.pixelStorei(g.UNPACK_FLIP_Y_WEBGL, fy); g.pixelStorei(g.UNPACK_PREMULTIPLY_ALPHA_WEBGL, pm); g.pixelStorei(g.UNPACK_ALIGNMENT, ra); g.activeTexture(au); return 1; };
 o.info = function(){ var v = o.v; return v ? [v.videoWidth, v.videoHeight, isFinite(v.duration) ? v.duration : 0, v.currentTime, v.ended ? 1 : 0, o.err || '', o.pct()].join('|') : '0|0|0|0|0||0'; };
 o.pct = function(){ var v = o.v; if (!v || v.readyState < 1) return 0; if (v.readyState >= 4) return 1; var t = v.currentTime, a = 0; for (var i = 0; i < v.buffered.length; i++) if (v.buffered.start(i) <= t + 0.3 && v.buffered.end(i) > t) a = v.buffered.end(i) - t; return Math.min(0.99, a / 4); };
 return o; })();
"""

	static func boot() -> void:
		if not _js:
			_js = true
			JavaScriptBridge.eval(JS, true)

	func _info() -> PackedStringArray:
		return str(JavaScriptBridge.eval("zmsV.info()", true)).split("|")

	func open(u: String, at: float, node: Node) -> String:
		boot()
		JavaScriptBridge.eval("zmsV.want = 1921", true)
		_tex = ImageTexture.create_from_image(Image.create(1921, 2, false, Image.FORMAT_RGBA8))
		JavaScriptBridge.eval("zmsV.open(%s, %f)" % [JSON.stringify(u), at], true)
		var t := 0.0
		while t < 25.0:
			await node.get_tree().process_frame
			t += node.get_process_delta_time()
			var i := _info()
			if i[5] != "":
				return i[5]
			if int(i[0]) > 0 and (float(i[6]) >= 0.5 or t > 20.0):
				size = Vector2i(int(i[0]), int(i[1]))
				duration = float(i[2])
				return ""
		return "影片載入逾時"

	func progress() -> float:
		return float(_info()[6])

	func position() -> float:
		return float(_info()[3])

	func tick(_dt: float) -> void:
		RenderingServer.call_on_render_thread(func(): JavaScriptBridge.eval("zmsV.draw()", true))
		var i := _info()
		err = i[5]
		done = i[4] == "1"

	func source() -> Dictionary:
		return {"kind": "rgb", "tex": {"tex": _tex}} if _tex else {}

	func pause(on: bool) -> void:
		JavaScriptBridge.eval("zmsV.v && zmsV.v.%s()" % ("pause" if on else "play"), true)

	func seek(t: float) -> void:
		JavaScriptBridge.eval("zmsV.v && (zmsV.v.currentTime = %f)" % t, true)

	func set_volume(v: float) -> void:
		JavaScriptBridge.eval("zmsV.v && (zmsV.v.volume = %f)" % v, true)

	func close() -> void:
		JavaScriptBridge.eval("zmsV.close()", true)
