extends Node
## 語音輸入（autoload「Mic」）：看著桌上的麥克風捏一下 → 說話 → 變成文字查片。
##   頭盔與桌機版：錄音只送到您自己的管理伺服器，用本機的 Whisper 模型辨識（要先在管理網頁下載模型）。
##   線上版：使用瀏覽器內建的語音辨識。

signal state_changed(s: String)

var state := "off"                     # off、rec、work
var level := 0.0
var _p: AudioStreamPlayer
var _cap: AudioEffectCapture
var _buf := PackedFloat32Array()
var _t := 0.0
var _quiet := 0.0
var _heard := false
var _cb: Callable
var _js: JavaScriptObject


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _st(s: String) -> void:
	state = s
	state_changed.emit(s)


## 回傳錯誤訊息；成功開始錄音回傳 ""
func listen(cb: Callable) -> String:
	if state != "off":
		stop()
		return ""
	_cb = cb
	if OS.has_feature("web"):
		return _web()
	if not Net.is_online():
		return "語音輸入要先連上管理伺服器（電腦上的程式）。也可以改用虛擬鍵盤。"
	var r: Dictionary = await Net.call_api("GET", "/api/stt", null, false)
	if not r.ok or not r.data.get("ready", false):
		return "管理伺服器還沒有語音辨識模型。請在電腦的管理網頁「系統設定」按「下載語音辨識模型」。"
	if OS.get_name() == "Android" and not "android.permission.RECORD_AUDIO" in OS.get_granted_permissions():
		OS.request_permission("android.permission.RECORD_AUDIO")
		return "請允許使用麥克風，再試一次。"
	if _p == null:
		var bus := AudioServer.bus_count
		AudioServer.add_bus(bus)
		AudioServer.set_bus_name(bus, "Mic")
		AudioServer.set_bus_mute(bus, true)            # 不要從喇叭播出自己的聲音
		_cap = AudioEffectCapture.new()
		_cap.buffer_length = 0.5
		AudioServer.add_bus_effect(bus, _cap)
		_p = AudioStreamPlayer.new()
		_p.stream = AudioStreamMicrophone.new()
		_p.bus = "Mic"
		add_child(_p)
	_buf = PackedFloat32Array()
	_t = 0.0
	_quiet = 0.0
	_heard = false
	_cap.clear_buffer()
	_p.play()
	if Player.state == "playing":
		Player.pause()
	Snd.play("pop", 0.8)
	_st("rec")
	return ""


func stop() -> void:
	if state == "rec" and _p:
		_finish()


func _process(dt: float) -> void:
	if state != "rec" or _cap == null:
		return
	_t += dt
	var n := _cap.get_frames_available()
	if n > 0:
		var f := _cap.get_buffer(n)
		var e := 0.0
		for v in f:
			_buf.append(v.x)
			e += v.x * v.x
		level = lerpf(level, sqrt(e / n), 0.4)
	if level > 0.02:
		_heard = true
		_quiet = 0.0
	else:
		_quiet += dt
	if _t > 12.0 or (_heard and _quiet > 1.3) or (not _heard and _t > 6.0):
		_finish()


func _finish() -> void:
	_p.stop()
	Snd.play("chime", 0.5)
	if not _heard:
		_st("off")
		App.main._note("沒有聽到聲音，請靠近一點再說一次。")
		return
	_st("work")
	# 轉成 16 kHz 單聲道 WAV
	var sr := AudioServer.get_mix_rate()
	var m := int(_buf.size() * 16000.0 / sr)
	var d := PackedByteArray()
	d.resize(m * 2)
	for i in m:
		d.encode_s16(i * 2, int(clampf(_buf[mini(int(i * sr / 16000.0), _buf.size() - 1)], -1, 1) * 32000))
	var r: Dictionary = await Net.call_api("POST", "/api/stt", {"pcm": Marshalls.raw_to_base64(d)}, true, 40.0)
	_st("off")
	if not r.ok:
		App.main._note("語音辨識失敗：" + str(r.error))
		return
	var t := str(r.data.get("text", "")).strip_edges()
	if t == "":
		App.main._note("聽不清楚，請再說一次。")
	else:
		_cb.call(t)


func _web() -> String:
	if not JavaScriptBridge.eval("!!(window.SpeechRecognition||window.webkitSpeechRecognition)", true):
		return "這個瀏覽器沒有語音辨識，請用鍵盤輸入。"
	_js = JavaScriptBridge.create_callback(func(a):
		_st("off")
		var t := str(a[0]).strip_edges()
		if t != "":
			_cb.call(t))
	JavaScriptBridge.get_interface("window").zmsStt = _js
	JavaScriptBridge.eval("(function(){var R=window.SpeechRecognition||window.webkitSpeechRecognition,r=new R();r.lang='zh-TW';var o='';r.onresult=function(e){o=e.results[0][0].transcript};r.onend=function(){window.zmsStt(o)};r.start()})()", true)
	_st("rec")
	return ""
