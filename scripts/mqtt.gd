class_name Mqtt
extends Node
## 最小的 MQTT 3.1.1 用戶端（WebSocket 加密連線、QoS 0）。公用影廳的座位與聊天室使用。

signal opened
signal closed(why: String)
signal message(topic: String, payload: PackedByteArray)

var url := ""
var topics: Array = []
var online := false
var _ws: WebSocketPeer
var _rx := PackedByteArray()
var _hello := false
var _wait := 0.0
var _ping := 0.0
var _retry := -1.0
var _want := false
var _fails := 0


func start(u: String, t: Array) -> void:
	stop()
	url = u
	topics = t
	_want = true
	_fails = 0
	_open()


func stop() -> void:
	_want = false
	online = false
	if _ws:
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_packet(0xE0, PackedByteArray())
			_ws.poll()
		_ws.close()
		_ws = null


func publish(topic: String, payload: PackedByteArray) -> bool:
	if not online or _ws == null:
		return false
	_packet(0x30, _str(topic) + payload)
	return true


func _open() -> void:
	_rx = PackedByteArray()
	_hello = false
	_wait = 0.0
	_ping = 0.0
	online = false
	_ws = WebSocketPeer.new()
	_ws.supported_protocols = PackedStringArray(["mqtt"])
	_ws.inbound_buffer_size = 262144
	if _ws.connect_to_url(url) != OK:
		_lost("無法連線")


func _lost(why: String) -> void:
	var was := online
	online = false
	if _ws:
		_ws.close()
		_ws = null
	_fails += 1
	_retry = minf(2.0 * _fails, 15.0)
	if was or _fails == 1 or _fails % 4 == 0:
		closed.emit(why)


static func _str(s: String) -> PackedByteArray:
	var b := s.to_utf8_buffer()
	return PackedByteArray([b.size() >> 8, b.size() & 255]) + b


func _packet(head: int, body: PackedByteArray) -> void:
	var p := PackedByteArray([head])
	var n := body.size()
	while true:
		var b := n % 128
		n /= 128
		p.append(b | (128 if n > 0 else 0))
		if n == 0:
			break
	_ws.send(p + body, WebSocketPeer.WRITE_MODE_BINARY)


func _process(dt: float) -> void:
	if not _want:
		return
	if _ws == null:
		_retry -= dt
		if _retry <= 0.0:
			_open()
		return
	_ws.poll()
	_wait += dt
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _hello:
				_hello = true
				_packet(0x10, _str("MQTT") + PackedByteArray([4, 2, 0, 60]) + _str("zc" + str(randi()).md5_text().left(18)))
			while _ws and _ws.get_available_packet_count() > 0:
				_rx += _ws.get_packet()
			_parse()
			_ping += dt
			if _ping > 25.0 and _ws:
				_ping = 0.0
				_packet(0xC0, PackedByteArray())
		WebSocketPeer.STATE_CLOSED:
			_lost("連線中斷")
			return
	if _ws and not online and _wait > 9.0:
		_lost("服務沒有回應")


func _parse() -> void:
	while _rx.size() >= 2:
		var n := 0
		var mul := 1
		var i := 1
		while true:
			if i >= _rx.size():
				return
			var b := _rx[i]
			n += (b & 127) * mul
			mul *= 128
			i += 1
			if b & 128 == 0:
				break
		if _rx.size() < i + n:
			return
		var kind := _rx[0] >> 4
		var body := _rx.slice(i, i + n)
		_rx = _rx.slice(i + n)
		if kind == 2:
			if body.size() > 1 and body[1] == 0:
				var sub := PackedByteArray([0, 1])
				for t in topics:
					sub += _str(t) + PackedByteArray([0])
				_packet(0x82, sub)
			else:
				_lost("服務拒絕連線")
				return
		elif kind == 9:
			online = true
			_fails = 0
			opened.emit()
		elif kind == 3 and body.size() > 2:
			var tl := body[0] * 256 + body[1]
			message.emit(body.slice(2, 2 + tl).get_string_from_utf8(), body.slice(2 + tl))
