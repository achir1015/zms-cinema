class_name StreamCache
extends RefCounted
## 緩衝下載器（Quest／Android）：網路影片先由幾條連線同時分段下載到暫存，再從本機 127.0.0.1 交給系統播放器。
## 遠方片源單一連線太慢或中途斷線時，會自動重試、續傳；看過的段落留在暫存，倒轉或重看不用再下載。
## 只處理支援分段下載（Range）的一般影片檔；不支援時由播放器直接開原網址。

const CHUNK := 1 << 20
const WORKERS := 6
const AHEAD := 90                       # 最多先抓 90 MB
const LIMIT := 3 << 30                  # 暫存上限 3 GB
const ROOT := "user://vcache"

var total := 0
var err := ""
var bytes_in := 0                       # 這次實際下載量
var _url := ""
var _dir := ""
var _type := "video/mp4"
var _srv := TCPServer.new()
var _ths: Array[Thread] = []
var _conns: Array[Thread] = []
var _mx := Mutex.new()
var _stop := false
var _have := {}                         # 已經有的段落
var _busy := {}
var _want := 0                          # 播放器目前要的段落
var _token := ""
var _bad := 0
var _need := {}                         # 開播前一定要有的段落：開頭、影片索引、起播位置後的幾秒
var _part := {}                         # 下載中的段落目前收到幾個位元組
var _best := 0.0
var _lead := 4                          # 起播前要先備妥幾 MB
var _rate := 0.0
var _rate_t := 0
var _rate_b := 0
var _urls: Array = []                   # 同一個檔案的所有來源（鏡像站）
var _spd := {}                          # 來源 → 每秒位元組（單一連線）
var _bps := 0.0                         # 影片每秒需要幾位元組
var _t_start := 0
var _tuned := false
var _b0 := 0.0
var _g0 := -1.0


static func fits(u: String) -> bool:
	var h := u.get_slice("://", 1).get_slice("/", 0).get_slice(":", 0)
	if h == "localhost" or h.begins_with("127.") or h.begins_with("192.168.") or h.begins_with("10.") or h.begins_with("172."):
		return false                        # 區域網路的電腦夠快，直接播
	if not u.begins_with("http") or u.get_slice("?", 0).to_lower().ends_with(".m3u8"):
		return false
	return true


## 回傳本機網址；空字串＝這個網站不支援，請直接播放
func start(u: String, node: Node, at := 0.0, dur := 0.0, alts: Array = []) -> String:
	var th := Thread.new()
	th.start(func():
		for x in [u] + alts:
			if _head(x):
				return true
		return false)
	while th.is_alive():
		await node.get_tree().process_frame
	if not th.wait_to_finish() or _stop:
		return ""
	_urls = [_url]
	for x in alts:
		if not x in _urls:
			_urls.append(x)
	_dir = ROOT.path_join((u.get_slice("?", 0) + str(total)).md5_text())          # 用原網址當名字：換鏡像站也認得同一部
	DirAccess.make_dir_recursive_absolute(_dir)
	_trim()
	for f in DirAccess.get_files_at(_dir):
		if f.is_valid_int():
			_have[int(f)] = true
		else:
			DirAccess.remove_absolute(_dir.path_join(f))      # 上次沒寫完的段落
	var mark := FileAccess.open(_dir.path_join("used.tmp"), FileAccess.WRITE)      # 更新資料夾時間，清理時先刪最久沒看的
	if mark:
		mark.close()
		DirAccess.remove_absolute(_dir.path_join("used.tmp"))
	var last := ceili(float(total) / CHUNK) - 1
	_bps = float(total) / dur if dur > 1.0 else 0.0
	_t_start = Time.get_ticks_msec()
	if dur > 1.0:                                                # 約 6 秒的內容
		_lead = clampi(ceili(float(total) / dur * 6.0 / CHUNK), 2, 12)
	_want = clampi(int(at / dur * total / CHUNK), 0, last) if dur > 1.0 else 0
	_need[0] = true
	for i in range(_want, mini(last + 1, _want + _lead)):
		_need[i] = true
	if _have.has(0):
		_index()
	_token = "%08x%08x" % [randi(), randi()]
	if _srv.listen(0, "127.0.0.1") != OK:
		return ""
	for i in WORKERS:
		var w := Thread.new()
		w.start(_worker.bind(i))
		_ths.append(w)
	var a := Thread.new()
	a.start(_accept)
	_ths.append(a)
	return "http://127.0.0.1:%d/%s/video" % [_srv.get_local_port(), _token]


func stop() -> void:
	_stop = true
	for t in _ths:
		t.wait_to_finish()
	_ths.clear()
	for t in _conns:
		t.wait_to_finish()
	_conns.clear()
	_srv.stop()


## 從目前位置起，已經連續備妥幾 MB
func ahead_mb() -> int:
	_mx.lock()
	var i := _want
	while _have.has(i):
		i += 1
	var n := i - _want
	_mx.unlock()
	return n


## 開播需要的資料已經下載幾成（0～1）
func progress() -> float:
	_mx.lock()
	var got := 0.0
	var all := 0.0
	for i in _need:
		var n := float(mini(CHUNK, total - i * CHUNK))
		all += n
		got += n if _have.has(i) else float(_part.get(i, 0))
	_mx.unlock()
	if _g0 >= 0.0:                                              # 中途加了需要的量：從目前的百分比繼續往上走
		_best = maxf(_best, _b0 + (1.0 - _b0) * (got - _g0) / maxf(all - _g0, 1.0))
		return _best
	_best = maxf(_best, got / maxf(all, 1.0))
	return _best


func ready() -> bool:
	if not _tuned and _bps > 0.0 and bytes_in >= CHUNK:          # 片源比影片流量慢：多備一些再開播，免得一直停
		_tuned = true
		var r := bytes_in / maxf((Time.get_ticks_msec() - _t_start) / 1000.0, 0.2)
		if r < _bps * 1.3:
			var left := total / _bps * (1.0 - clampf(r / _bps, 0.0, 0.95)) * _bps
			_lead = clampi(int(minf(left, r * 10.0) / CHUNK), _lead, 30)       # 最多多等大約 10 秒
			progress()
			var got := 0.0
			_mx.lock()
			for i in _need:
				got += float(mini(CHUNK, total - i * CHUNK)) if _have.has(i) else float(_part.get(i, 0))
			_mx.unlock()
			_b0 = _best
			_g0 = got
			_add_need(_want * CHUNK, mini(total, (_want + _lead) * CHUNK))
	_mx.lock()
	var ok := not _need.is_empty() and _have.has_all(_need.keys())
	_mx.unlock()
	return ok


## 播放中等網路時：目前位置往後需要的資料備妥幾成
func refill() -> float:
	_mx.lock()
	var got := 0.0
	for i in range(_want, _want + _lead):
		got += CHUNK if _have.has(i) or i * CHUNK >= total else int(_part.get(i, 0))
	_mx.unlock()
	return got / (_lead * CHUNK)


## 目前下載速度（MB／秒）
func speed() -> float:
	var now := Time.get_ticks_msec()
	if now - _rate_t > 700:
		_mx.lock()
		var b := bytes_in
		for i in _part:
			b += _part[i]
		_mx.unlock()
		if _rate_t > 0:
			_rate = maxf(0.0, float(b - _rate_b) / 1048576.0 / ((now - _rate_t) / 1000.0))
		_rate_t = now
		_rate_b = b
	return _rate


## 從檔頭找出 MP4 索引（moov）的位置：有些影片放在檔尾，先抓它才能開播
func _index() -> void:
	var f := FileAccess.open(_dir.path_join("0"), FileAccess.READ)
	if f == null:
		return
	f.big_endian = true
	var off := 0
	for k in 12:
		if off + 16 > f.get_length():
			break
		f.seek(off)
		var n := int(f.get_32())
		var ty := f.get_buffer(4).get_string_from_ascii()
		if n == 1:
			n = int(f.get_64())
		if n < 8 or (k == 0 and ty != "ftyp"):
			return
		if ty == "moov":
			_add_need(off, off + n)
			return
		off += n
	if off < total:                                              # 索引在檔尾
		_add_need(off, mini(total, off + 12 * CHUNK))


func _add_need(a: int, b: int) -> void:
	_mx.lock()
	for i in range(a / CHUNK, (b - 1) / CHUNK + 1):
		_need[i] = true
	_mx.unlock()


# ---------------------------------------------------------- 下載
static func _split(u: String) -> Array:
	var r := u.trim_prefix("https://").trim_prefix("http://")
	var host := r.get_slice("/", 0)
	return [host.get_slice(":", 0), int(host.get_slice(":", 1)) if host.contains(":") else (443 if u.begins_with("https") else 80), r.substr(host.length()) if r.length() > host.length() else "/"]


## 送出一次請求並等到標頭。回傳 HTTP 狀態碼，連不上回 0
func _request(c: HTTPClient, u: String, range_: String) -> int:
	var p := _split(u)
	if c.get_status() != HTTPClient.STATUS_CONNECTED:
		c.close()
		c.read_chunk_size = 262144
		if c.connect_to_host(p[0], p[1], TLSOptions.client() if u.begins_with("https") else null) != OK:
			return 0
	var t0 := Time.get_ticks_msec()
	while c.get_status() in [HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING]:
		c.poll()
		OS.delay_msec(5)
		if _stop or Time.get_ticks_msec() - t0 > 12000:
			return 0
	if c.get_status() != HTTPClient.STATUS_CONNECTED:
		return 0
	if c.request(HTTPClient.METHOD_GET, p[2], ["User-Agent: ZMSCinema/" + App.APP_VERSION, "Accept: */*", "Range: bytes=" + range_]) != OK:
		return 0
	t0 = Time.get_ticks_msec()
	while c.get_status() == HTTPClient.STATUS_REQUESTING:
		c.poll()
		OS.delay_msec(5)
		if _stop or Time.get_ticks_msec() - t0 > 12000:
			return 0
	return c.get_response_code() if c.has_response() else 0


static func _hdr(c: HTTPClient, k: String) -> String:
	for h in c.get_response_headers():
		if h.to_lower().begins_with(k + ":"):
			return h.substr(k.length() + 1).strip_edges()
	return ""


func _head(u: String) -> bool:
	for hop in 8:
		var c := HTTPClient.new()
		var code := 0
		for k in 3:
			code = _request(c, u, "0-1")
			if code != 0 or _stop:
				break
			c.close()
		if code in [301, 302, 303, 307, 308]:
			var l := _hdr(c, "location")
			c.close()
			if l.begins_with("//"):
				l = "https:" + l
			elif l.begins_with("/"):
				l = u.get_slice("://", 0) + "://" + u.get_slice("://", 1).get_slice("/", 0) + l
			if not l.begins_with("http"):
				return false
			u = l
			continue
		var cr := _hdr(c, "content-range")
		var ty := _hdr(c, "content-type")
		c.close()
		if code != 206 or not cr.contains("/"):
			return false
		total = int(cr.get_slice("/", 1))
		if ty.begins_with("video/"):
			_type = ty
		_url = u
		return total > CHUNK * 4
	return false


func _pick() -> int:
	var n := ceili(float(total) / CHUNK)
	_mx.lock()
	var r := -1
	for i in _need:                                              # 開播要用的先抓
		if not _have.has(i) and not _busy.has(i):
			r = i
			break
	for i in range(_want, mini(n, _want + AHEAD)):
		if r >= 0:
			break
		if not _have.has(i) and not _busy.has(i):
			r = i
	if r >= 0:
		_busy[r] = true
	_mx.unlock()
	return r


## 這條連線要用哪個來源：先每個都試，之後用最快的；偶爾再試別的（鏡像站的快慢會變）
func _source(id: int, n: int) -> String:
	_mx.lock()
	var pick: String = _urls[(id + n) % _urls.size()]
	if _spd.size() >= _urls.size() or n > 0:
		if not (id == 0 and n % 12 == 11):
			for x in _spd:
				if _spd[x] > float(_spd.get(pick, 0.0)):
					pick = x
	_mx.unlock()
	return pick


func _worker(id: int) -> void:
	var c := HTTPClient.new()
	var cur := ""
	var turn := 0
	var fails := 0
	while not _stop:
		var i := -1 if id > 0 and _bad > 12 else _pick()       # 對方嫌連線太多：只留一條
		if i < 0:
			OS.delay_msec(60)
			continue
		var a := i * CHUNK
		var size := mini(CHUNK, total - a)
		var data := PackedByteArray()
		var su := _source(id, turn)
		turn += 1
		if su != cur:
			c.close()
			c = HTTPClient.new()
			cur = su
		var t1 := Time.get_ticks_msec()
		var slow := false
		var code := _request(c, su, "%d-%d" % [a, a + size - 1])
		if code == 206:
			var last := Time.get_ticks_msec()
			while c.get_status() == HTTPClient.STATUS_BODY and not _stop:
				c.poll()
				var b := c.read_response_body_chunk()
				if b.is_empty():
					OS.delay_msec(4)
					if Time.get_ticks_msec() - last > 8000:       # 8 秒沒資料：換一條連線重抓
						break
				else:
					data.append_array(b)
					_mx.lock()
					_part[i] = data.size()
					_mx.unlock()
					last = Time.get_ticks_msec()
				var el := Time.get_ticks_msec() - t1
				if el > 1500 and _urls.size() > 1:                    # 別的鏡像站快很多：放棄這條
					var me := data.size() / (el / 1000.0)
					_mx.lock()
					for x in _spd:
						slow = slow or (x != su and _spd[x] > me * 3.0)
					_mx.unlock()
					if slow:
						break
		var ok := data.size() == size
		var v := data.size() / maxf((Time.get_ticks_msec() - t1) / 1000.0, 0.05)
		_mx.lock()
		_spd[su] = v if not _spd.has(su) or not ok else lerpf(_spd[su], v, 0.4)
		_mx.unlock()
		if ok:
			var p := _dir.path_join(str(i))
			var f := FileAccess.open(p + ".part", FileAccess.WRITE)
			ok = f != null and f.store_buffer(data)
			if f:
				f.close()
			ok = ok and DirAccess.rename_absolute(p + ".part", p) == OK
		if ok and i == 0:
			_index()
		_mx.lock()
		_busy.erase(i)
		_part.erase(i)
		if ok:
			_have[i] = true
			bytes_in += size
			err = ""
			_bad = 0
		elif not _stop and not slow:
			_bad += 1
			if _bad > 30:
				err = "片源網站沒有回應，正在重試"
		_mx.unlock()
		if slow:
			c.close()
			c = HTTPClient.new()
		elif ok:
			fails = 0
		else:
			fails += 1
			c.close()
			c = HTTPClient.new()
			var until := Time.get_ticks_msec() + mini(4000, 250 * fails)
			while not _stop and Time.get_ticks_msec() < until:
				OS.delay_msec(20)
	c.close()


# ---------------------------------------------------------- 交給播放器
func _accept() -> void:
	while not _stop:
		if _srv.is_connection_available():
			var s := _srv.take_connection()
			var t := Thread.new()
			_conns.append(t)
			t.start(_serve.bind(s))
		for t in _conns.duplicate():
			if t.is_started() and not t.is_alive():
				t.wait_to_finish()
				_conns.erase(t)
		OS.delay_msec(4)


func _serve(s: StreamPeerTCP) -> void:
	s.set_no_delay(true)
	var h := PackedByteArray()
	var t0 := Time.get_ticks_msec()
	while not h.get_string_from_ascii().contains("\r\n\r\n"):
		s.poll()
		if _stop or s.get_status() != StreamPeerTCP.STATUS_CONNECTED or Time.get_ticks_msec() - t0 > 5000 or h.size() > 16384:
			return
		var n := s.get_available_bytes()
		if n > 0:
			h.append_array(s.get_data(n)[1])
		else:
			OS.delay_msec(2)
	var req := h.get_string_from_ascii()
	if not req.contains(" /%s/video " % _token):
		s.put_data("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".to_ascii_buffer())
		return
	var a := 0
	var b := total - 1
	for l in req.split("\r\n"):
		if l.to_lower().begins_with("range: bytes="):
			var r := l.substr(13)
			a = int(r.get_slice("-", 0))
			if r.get_slice("-", 1).is_valid_int():
				b = mini(b, int(r.get_slice("-", 1)))
	if a > b:
		s.put_data(("HTTP/1.1 416 Range Not Satisfiable\r\nContent-Range: bytes */%d\r\nContent-Length: 0\r\nConnection: close\r\n\r\n" % total).to_ascii_buffer())
		return
	s.put_data(("HTTP/1.1 206 Partial Content\r\nContent-Type: %s\r\nAccept-Ranges: bytes\r\nContent-Range: bytes %d-%d/%d\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [_type, a, b, total, b - a + 1]).to_ascii_buffer())
	if req.begins_with("HEAD"):
		return
	while a <= b and not _stop:
		var i := a / CHUNK
		_mx.lock()
		_want = i
		var have := _have.has(i)
		_mx.unlock()
		if not have:
			s.poll()
			if s.get_status() != StreamPeerTCP.STATUS_CONNECTED:
				return
			OS.delay_msec(8)
			continue
		var f := FileAccess.open(_dir.path_join(str(i)), FileAccess.READ)
		if f == null:
			_mx.lock()
			_have.erase(i)
			_mx.unlock()
			continue
		f.seek(a - i * CHUNK)
		var d := f.get_buffer(mini(b + 1, (i + 1) * CHUNK) - a)
		f.close()
		var o := 0
		while o < d.size() and not _stop:                  # 播放器收得慢時分批送，隨時可以停
			var r := s.put_partial_data(d.slice(o, mini(o + 131072, d.size())))
			if r[0] != OK:
				return
			o += r[1]
			if r[1] == 0:
				OS.delay_msec(4)
				s.poll()
				if s.get_status() != StreamPeerTCP.STATUS_CONNECTED:
					return
		a += d.size()
		if d.is_empty():
			return


# ---------------------------------------------------------- 暫存清理：只刪本程式自己的 vcache
static func used() -> int:
	var n := 0
	for d in DirAccess.get_directories_at(ROOT):
		n += DirAccess.get_files_at(ROOT.path_join(d)).size() * CHUNK
	return n


func _trim() -> void:
	var ds := []
	for d in DirAccess.get_directories_at(ROOT):
		var p := ROOT.path_join(d)
		if p != _dir:
			ds.append([FileAccess.get_modified_time(p), p, DirAccess.get_files_at(p).size() * CHUNK])
	ds.sort_custom(func(x, y): return x[0] < y[0])
	var n := used()
	var lim := LIMIT - mini(total, LIMIT / 2)
	for x in ds:
		if n <= lim:
			break
		for f in DirAccess.get_files_at(x[1]):
			DirAccess.remove_absolute(str(x[1]).path_join(f))
		DirAccess.remove_absolute(x[1])
		n -= x[2]
