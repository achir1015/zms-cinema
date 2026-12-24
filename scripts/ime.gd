class_name Ime
## 選字：注音（不用打聲調、可只打每個字的第一個注音）、漢語拼音（自動切音節、可只打聲母）、倉頡五代（末碼可用 ＊ 萬用）、英文自動完成、聯想詞。

const CJ := {"a": "日", "b": "月", "c": "金", "d": "木", "e": "水", "f": "火", "g": "土", "h": "竹", "i": "戈", "j": "十", "k": "大", "l": "中", "m": "一",
	"n": "弓", "o": "人", "p": "心", "q": "手", "r": "口", "s": "尸", "t": "廿", "u": "山", "v": "女", "w": "田", "x": "難", "y": "卜"}
const EN_WORDS := ["3D", "3D movie", "360 video", "animals", "animation", "Apollo", "aurora", "Big Buck Bunny", "black hole", "city", "coral reef", "dance", "dinosaur", "documentary", "Earth", "eclipse", "flight", "Hubble", "James Webb", "Jupiter", "Mars", "Moon", "mountain", "music", "NASA", "nature", "ocean", "planet", "roller coaster", "Saturn", "side by side", "skiing", "solar system", "space", "space shuttle", "space station", "stereoscopic", "Taiwan", "volcano", "VR180", "whale"]

static var _syl := {}
static var _ph: Array = []            # [詞, [音節…], 優先度]
static var _first := {}               # 詞的第一個注音 → _ph 索引（加速）
static var _cj := {}
static var _cjk: Array = []
static var _py := {}
static var _next := {}                # 聯想：字 → [後面的詞尾…]


static func _json(p: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % p))


static func _load() -> void:
	if not _syl.is_empty():
		return
	var d = _json("ime")
	_syl = d.syl
	for p in d.ph:
		var w := str(p[0])
		var s := Array(str(p[1]).split(" "))
		if s.is_empty() or str(s[0]) == "":
			continue
		var k := str(s[0])[0]
		if not _first.has(k):
			_first[k] = []
		_first[k].append(_ph.size())
		_ph.append([w, s, float(p[2])])
		if float(p[2]) > 20.0 and w.length() >= 2:
			var h := w[0]
			if not _next.has(h):
				_next[h] = []
			if _next[h].size() < 12:
				_next[h].append(w.substr(1))
	_py = _json("pinyin")


## 注音 → 候選 [[文字, 用掉幾個注音], …]
static func zh(buf: String, limit := 40) -> Array:
	_load()
	var out := []
	if buf == "":
		return out
	var ph := []
	for i in _first.get(buf[0], []):
		var p: Array = _ph[i]
		var used := _fit(buf, 0, p[1], 0)
		if used < 0 or used > 2:
			continue
		var full: int = _full(p[1])
		ph.append([float(p[2]) + (150.0 if buf.length() == full else 0.0) - used * 40.0, p[0]])
	ph.sort_custom(func(a, b): return a[0] > b[0])
	# 單字：從開頭取最長、可以成為音節的一段
	var one := []
	var whole := false
	for n in range(mini(4, buf.length()), 0, -1):
		var s := buf.substr(0, n)
		if _syl.has(s):
			whole = n == buf.length()
			var chars: String = _syl[s]
			for i in mini(limit, chars.length()):
				one.append([chars[i], n])
			break
	var words := []
	for p in ph.slice(0, 14):
		words.append([p[1], buf.length()])
	out = one.slice(0, 5) + words + one.slice(5) if whole else words + one      # 整串剛好是一個音節：單字優先
	return out.slice(0, limit)


static func _full(s: Array) -> int:
	var n := 0
	for x in s:
		n += str(x).length()
	return n


## buf 從 i 起能不能對上音節 k 之後的詞；回傳還沒打到的音節數，-1＝對不上
static func _fit(buf: String, i: int, s: Array, k: int) -> int:
	if i >= buf.length():
		return s.size() - k
	if k >= s.size():
		return -1
	var y: String = s[k]
	var n := 0
	while n < y.length() and i + n < buf.length() and y[n] == buf[i + n]:
		n += 1
	var best := -1
	for m in range(n, 0, -1):
		var r := _fit(buf, i + m, s, k + 1)
		if r >= 0 and (best < 0 or r < best):
			best = r
	return best


## 拼音切音節 → [[注音, 拼音長度], …]；最後一段可以只打聲母
static func split_py(b: String) -> Array:
	_load()
	const INI := {"b": "ㄅ", "p": "ㄆ", "m": "ㄇ", "f": "ㄈ", "d": "ㄉ", "t": "ㄊ", "n": "ㄋ", "l": "ㄌ", "g": "ㄍ", "k": "ㄎ", "h": "ㄏ", "j": "ㄐ", "q": "ㄑ", "x": "ㄒ", "zh": "ㄓ", "ch": "ㄔ", "sh": "ㄕ", "r": "ㄖ", "z": "ㄗ", "c": "ㄘ", "s": "ㄙ", "y": "ㄧ", "w": "ㄨ"}
	var memo := {}
	var out = _seg(b, 0, INI, memo)
	return out if out != null else []


static func _seg(b: String, i: int, ini: Dictionary, memo: Dictionary) -> Variant:
	if i >= b.length():
		return []
	if memo.has(i):
		return memo[i]
	var best = null
	for n in range(mini(6, b.length() - i), 0, -1):
		var s := b.substr(i, n)
		var z := ""
		if _py.has(s):
			z = _py[s]
		elif ini.has(s):
			z = ini[s]
		if z == "":
			continue
		var r = _seg(b, i + n, ini, memo)
		if r != null and (best == null or r.size() + 1 < best.size()):
			best = [[z, n]] + r
	memo[i] = best
	return best


## 拼音 → 候選 [[文字, 用掉幾個字母], …]
static func pinyin(buf: String) -> Array:
	var seg := split_py(buf.to_lower())
	if seg.is_empty():
		return []
	var z := ""
	for s in seg:
		z += str(s[0])
	var out := []
	for c in zh(z):
		var used := int(c[1])
		var letters := 0
		var k := 0
		for s in seg:                                   # 注音長度換回拼音長度
			if k >= used:
				break
			k += str(s[0]).length()
			letters += int(s[1])
		out.append([c[0], letters])
	return out


## 倉頡 → 候選
static func cangjie(buf: String) -> Array:
	if _cj.is_empty():
		_cj = _json("cangjie")
		_cjk = _cj.keys()
		_cjk.sort()
	var out := []
	var seen := {}
	for ch in str(_cj.get(buf, "")):
		out.append([ch, buf.length()])
		seen[ch] = 1
	var i := _cjk.bsearch(buf)
	while i < _cjk.size() and out.size() < 30 and str(_cjk[i]).begins_with(buf):      # 還沒打完的字也列出來
		for ch in str(_cj[_cjk[i]]):
			if not seen.has(ch):
				seen[ch] = 1
				out.append([ch, buf.length()])
		i += 1
	return out


static func roots(buf: String) -> String:
	var o := ""
	for c in buf:
		o += str(CJ.get(c, c))
	return o


## 聯想詞：依最後一個字
static func assoc(text: String) -> Array:
	_load()
	if text == "":
		return []
	return Array(_next.get(text[text.length() - 1], [])).map(func(x): return [x, 0])


static func en(text: String, limit := 8) -> Array:
	var k := text.to_lower()
	var out := []
	if k.length() < 2:
		return out
	for e in EN_WORDS:
		if str(e).to_lower().begins_with(k) and str(e).to_lower() != k:
			out.append([e, -1])
			if out.size() >= limit:
				break
	return out
