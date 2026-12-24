extends Node
## 公用影廳連線（autoload「Hall」）：同一廳的人看得到誰坐在哪裡（座位顯示簡稱）、一起在文字聊天室聊天。
##   * 沒有真人化身、沒有語音；每個人各自播放自己選的電影，別人聽不到也看不到您在看什麼。
##   * 只有戴 Meta Quest 頭盔的人可以入座；電腦版與線上版是「參觀」：看座位、看聊天。
##   * 傳輸：公用 MQTT 轉送服務（加密連線）。這是公開聊天室，任何人都可能看到 → 不要貼私人資料。
## 座位規則：先坐先贏（比入座時間）；20 秒沒有心跳就空出座位。

signal changed
signal chat(msg: Dictionary)

const ROOMS := [["A 廳", "wss://broker.emqx.io:8084/mqtt"], ["B 廳", "wss://broker.hivemq.com:8884/mqtt"]]
const BASE := "zmscinema/hall1/"
const SEATS := 60
const GONE := 20.0
const BAD_WORDS := ["幹你", "操你", "肏", "雞掰", "機掰", "婊子", "賤人", "去死", "fuck", "shit", "bitch", "nigger", "三小", "靠北", "王八蛋", "智障", "他媽的", "你媽的"]

var mq: Mqtt
var room := -1
var me := ""                           # 這次連線的代號（隨機，不含任何個資）
var seat := -1
var since := 0.0
var people := {}                       # id -> {n 簡稱, s 座位, t 入座時間, at 最後收到, q 是否頭盔}
var log: Array = []                    # 聊天 [{id,n,s,m,at,mine,sys}]
var note := ""
var _beat := 0.0
var _sent := []                        # 發言時間（限制頻率）
var _rate := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	me = str(randi()).sha256_text().left(12)
	mq = Mqtt.new()
	add_child(mq)
	mq.opened.connect(func():
		note = ""
		_send("p", {"hi": 1})
		_beat = 0.0
		changed.emit())
	mq.closed.connect(func(why): note = "%s（%s）" % [why, "連不上時可以換另一廳"]; changed.emit())
	mq.message.connect(_on_msg)


func can_sit() -> bool:
	return App.xr or App.args.has("fake-quest")


func enter(r: int) -> void:
	if room == r:
		return
	leave()
	room = clampi(r, 0, ROOMS.size() - 1)
	App.settings.room = room
	people = {}
	log = []
	note = "正在連線…"
	mq.start(ROOMS[room][1], [BASE + "ab"[room] + "/p", BASE + "ab"[room] + "/c"])
	_sys("歡迎來到公用影廳 %s。電影院內請保持安靜：這裡沒有語音，請用文字聊天。這是公開聊天室，請不要貼電話、地址等私人資料。" % ROOMS[room][0])
	changed.emit()


func leave() -> void:
	if room < 0:
		return
	if mq.online:
		_send("p", {"bye": 1})
	mq.stop()
	room = -1
	seat = -1
	people = {}
	changed.emit()


func online() -> bool:
	return room >= 0 and mq.online


func status_text() -> String:
	if room < 0:
		return "還沒有進入公用影廳"
	if not mq.online:
		return "%s：%s" % [ROOMS[room][0], note if note != "" else "正在連線…"]
	return "%s　入座 %d 人・參觀 %d 人" % [ROOMS[room][0], taken().size(), people.values().filter(func(p): return int(p.s) < 0).size() + (1 if seat < 0 else 0)]


## 座位 → {id, n}（含自己）
func taken() -> Dictionary:
	var out := {}
	for id in people:
		var p: Dictionary = people[id]
		var s := int(p.s)
		if s >= 0 and (not out.has(s) or _earlier(p.t, id, out[s].t, out[s].id)):
			out[s] = {"id": id, "n": p.n, "t": p.t}
	if seat >= 0 and (not out.has(seat) or _earlier(since, me, out[seat].t, out[seat].id)):
		out[seat] = {"id": me, "n": App.nick(), "t": since, "mine": true}
	return out


static func _earlier(t1: float, id1: String, t2: float, id2: String) -> bool:
	return t1 < t2 or (t1 == t2 and id1 < id2)


static func seat_name(i: int) -> String:
	return "%s 排 %d 號" % ["ABCDEF"[i / 10], i % 10 + 1]


## 選位；回傳錯誤訊息，成功回傳 ""
func sit(i: int) -> String:
	if not can_sit():
		return "公用影廳只開放戴 Meta Quest 頭盔的會員入座；電腦版與線上版可以參觀座位與聊天室。"
	if not App.can("IMAX"):
		return "管理員沒有開放公用影廳給這個帳號。"
	if not online():
		return "還沒有連上影廳，請稍候。"
	var t := taken()
	if t.has(i) and str(t[i].id) != me:
		return "%s 已經有人（%s），請選別的座位。" % [seat_name(i), t[i].n]
	seat = i
	since = floorf(Time.get_unix_time_from_system() * 10.0) / 10.0
	_beat = 0.0
	changed.emit()
	return ""


func stand() -> void:
	seat = -1
	_beat = 0.0
	changed.emit()


func _send(ch: String, d: Dictionary) -> void:
	d.i = me
	mq.publish(BASE + "ab"[room] + "/" + ch, JSON.stringify(d).to_utf8_buffer())


func _sys(t: String) -> void:
	_add({"id": "", "n": "影廳廣播", "s": -1, "m": t, "sys": true})


func _add(m: Dictionary) -> void:
	m.at = Time.get_time_string_from_system().left(5)
	log.append(m)
	if log.size() > 200:
		log = log.slice(log.size() - 200)
	chat.emit(m)


static func clean(t: String) -> String:
	var out := ""
	for ch in t:
		if ch.unicode_at(0) >= 32:
			out += ch
	out = out.strip_edges().left(80)
	for w in BAD_WORDS:
		var k := out.findn(w)
		while k >= 0:
			out = out.left(k) + "＊".repeat(w.length()) + out.substr(k + w.length())
			k = out.findn(w)
	return out


## 送出一句；回傳錯誤訊息
func say(t: String) -> String:
	if not App.can("CHAT"):
		return "管理員沒有開放聊天室給這個帳號。"
	if not online():
		return "還沒有連上影廳。"
	if seat < 0:
		return "請先選座位入座，才能在聊天室發言。"
	t = clean(t)
	if t == "":
		return ""
	var now := Time.get_ticks_msec() / 1000.0
	_sent = _sent.filter(func(x): return now - x < 20.0)
	if _sent.size() >= 5 or (not _sent.is_empty() and now - _sent[-1] < 1.5):
		return "講得有點快，休息一下再送出。"
	_sent.append(now)
	_send("c", {"n": App.nick(), "s": seat, "m": t})
	_add({"id": me, "n": App.nick(), "s": seat, "m": t, "mine": true})
	return ""


func block(id: String) -> void:
	if id != "" and id != me and not id in App.settings.blocked:
		App.settings.blocked.append(id)
		App.settings.blocked = App.settings.blocked.slice(-200)
		App.save()
		log = log.filter(func(m): return str(m.id) != id)
		changed.emit()


## 檢舉：立刻看不到那個人，並記在本機；正式檢舉走頭盔的「Meta 鍵→檢舉」（Meta 會連同影片證據轉交開發者）
func report(id: String, who: String) -> void:
	block(id)
	_sys("已檢舉並封鎖「%s」，您不會再看到他的訊息。%s" % [who, "若要送交 Meta 與開發者處理：按手把的 Meta 鍵（或手勢叫出系統選單）→「檢舉」。" if App.xr else "若要送交開發者處理：請到官方網站的「問題回報」。"])


func _on_msg(topic: String, b: PackedByteArray) -> void:
	if b.size() > 800:
		return
	var d = JSON.parse_string(b.get_string_from_utf8())
	if typeof(d) != TYPE_DICTIONARY:
		return
	var id := str(d.get("i", "")).left(16)
	if id == "" or id == me:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if topic.ends_with("/p"):
		if d.has("bye"):
			people.erase(id)
			changed.emit()
			return
		if d.has("hi"):
			_beat = minf(_beat, randf_range(0.2, 1.5))         # 有新人：大家很快回報一次座位
			return
		if people.size() > 300 and not people.has(id):
			return
		var s := int(d.get("s", -1))
		var ut := Time.get_unix_time_from_system()
		var t := float(d.get("t", ut))
		people[id] = {"n": clean(str(d.get("n", ""))).left(4), "s": s if s >= 0 and s < SEATS else -1, "t": clampf(t, ut - 86400.0, ut + 60.0), "at": now}
		if seat >= 0 and s == seat and _earlier(float(people[id].t), id, since, me):
			var old := seat
			seat = -1
			_sys("%s 剛好被 %s 先坐走了，請再選一個座位。" % [seat_name(old), people[id].n])
		changed.emit()
	elif topic.ends_with("/c"):
		if id in App.settings.blocked:
			return
		var r: Array = _rate.get(id, []).filter(func(x): return now - x < 20.0)
		if r.size() >= 8:
			return
		r.append(now)
		_rate[id] = r
		# 只收有入座的人說的話，簡稱以座位資料為準
		var p: Dictionary = people.get(id, {})
		if p.is_empty() or int(p.s) < 0:
			return
		var m := clean(str(d.get("m", "")))
		if m != "":
			_add({"id": id, "n": p.n, "s": p.s, "m": m})


func _process(dt: float) -> void:
	if room < 0 or not mq.online:
		return
	_beat -= dt
	if _beat <= 0.0:
		_beat = randf_range(5.0, 7.0)
		_send("p", {"n": App.nick(), "s": seat, "t": since})
		var now := Time.get_ticks_msec() / 1000.0
		for id in people.keys():
			if now - float(people[id].at) > GONE:
				people.erase(id)
				changed.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		leave()
