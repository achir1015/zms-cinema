extends Node
## 片單與網址（autoload「Catalog」）：內建授權清楚的 3D／360° 影片、線上查片（Internet Archive、維基共享資源、NASA）、把頁面網址轉成可播放的檔案網址。
## 不破解、不下載任何串流平台：YouTube 等平台的服務條款禁止抽取影片，請用「投放」把電腦上正在看的視窗放到巨幕。

var films: Array = []


func _ready() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/films.json"))
	if typeof(d) == TYPE_ARRAY:
		films = d


## 內建片單裡的這部片（沒有就是空的）
func film(u: String) -> Dictionary:
	for f in films:
		if str(f.url) == u:
			return f
	return {}


## 內建＋管理伺服器的片單
func all() -> Array:
	return films + Net.films


func _json(url: String) -> Variant:
	var req := HTTPRequest.new()
	req.timeout = 15.0
	add_child(req)
	var h := PackedStringArray() if OS.has_feature("web") else PackedStringArray([App.UA])
	if req.request(url, h) != OK:
		req.queue_free()
		return null
	var r: Array = await req.request_completed
	req.queue_free()
	if r[0] != OK or r[1] != 200:
		return null
	return JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())


static func is_url(t: String) -> bool:
	t = t.strip_edges().to_lower()
	return t.begins_with("http://") or t.begins_with("https://") or (t.contains(".") and t.contains("/") and not t.contains(" "))


## 網址 → {url, title, error}
func resolve(u: String) -> Dictionary:
	u = u.strip_edges()
	var out := {"url": u, "title": "", "error": ""}
	if u.begins_with("res://"):
		out.url = _bundled(u)
		return out
	if u.begins_with("lib:"):                          # 管理伺服器「我的影片」
		if not Net.is_online():
			out.error = "要先連上管理伺服器，才能播放「我的影片」"
		else:
			out.url = "%s/media/%s?t=%s" % [Net.server_url, u.substr(4).uri_encode(), str(App.settings.token)]
		return out
	if not u.begins_with("http"):
		if FileAccess.file_exists(u):
			return out
		if not is_url(u):
			out.error = "這不是網址。要找影片請用「查片」。"
			return out
		u = "https://" + u
		out.url = u
	var low := u.to_lower()
	for k in ["youtube.com", "youtu.be", "netflix.com", "disneyplus.com", "bilibili.com", "vimeo.com/"]:
		if low.contains(k):
			out.error = "這是串流平台的網頁，平台不允許其他程式直接取出影片。請在電腦瀏覽器打開它，再用「投放」把視窗放到巨幕（左右 3D 影片選「左右 3D」格式即可看到立體）。"
			return out
	if low.contains("archive.org/details/") or low.contains("archive.org/embed/"):
		var id := u.get_slice("archive.org/", 1).get_slice("/", 1).get_slice("?", 0)
		var d = await _json("https://archive.org/metadata/" + id)
		if typeof(d) != TYPE_DICTIONARY or not d.has("files"):
			out.error = "Internet Archive 找不到這部影片"
			return out
		var best := _best_ia(d.files)
		if best == "":
			out.error = "這個頁面沒有可以播放的影片檔"
			return out
		out.url = "https://archive.org/download/%s/%s" % [id, best.uri_encode().replace("%2F", "/")]
		# 同一部片放在好幾台鏡像站，快慢可以差幾百倍：全部交給緩衝下載器去挑最快的
		var hosts := []
		for h in [d.get("d1", ""), d.get("d2", ""), d.get("server", "")] + (d.get("workable_servers", []) if d.get("workable_servers") is Array else []):
			if str(h).ends_with(".archive.org") and not h in hosts:
				hosts.append(h)
		out.alts = hosts.map(func(h): return "https://%s%s/%s" % [h, str(d.get("dir", "")), best.uri_encode().replace("%2F", "/")])
		out.title = str(d.get("metadata", {}).get("title", id))
	elif low.contains("commons.wikimedia.org/wiki/file:"):
		var t := u.get_slice("/wiki/", 1).get_slice("?", 0)
		var d = await _json("https://commons.wikimedia.org/w/api.php?action=query&format=json&origin=*&prop=imageinfo&iiprop=url|size&titles=" + t)
		if typeof(d) == TYPE_DICTIONARY:
			for p in d.get("query", {}).get("pages", {}).values():
				for i in p.get("imageinfo", []):
					out.url = str(i.url).get_slice("?", 0)
		out.title = t.uri_decode().replace("File:", "").replace("_", " ").get_basename()
	return out


## 內建示範片：匯出後影片在 pck 裡，系統播放器讀不到 → 先複製到 user://
func _bundled(p: String) -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("new URL('media/%s', location.href).href" % p.get_file(), true))
	var dst := "user://media/" + p.get_file()
	if not FileAccess.file_exists(dst) or FileAccess.get_size(dst) != FileAccess.get_size(p):
		DirAccess.make_dir_recursive_absolute("user://media")
		var f := FileAccess.open(dst, FileAccess.WRITE)
		f.store_buffer(FileAccess.get_file_as_bytes(p))
		f.close()
	return ProjectSettings.globalize_path(dst)


## 挑最適合串流的檔案：mp4 優先、解析度高但不超過 4K
static func _best_ia(files: Array) -> String:
	var best := ""
	var bs := -1.0
	for f in files:
		var n := str(f.get("name", ""))
		var ext := n.get_extension().to_lower()
		if not ext in ["mp4", "webm", "mkv", "m4v", "ogv"]:
			continue
		var h := float(str(f.get("height", "0")))
		var s: float = (h if h <= 2160.0 else 500.0) + {"mp4": 400.0, "m4v": 300.0, "webm": 200.0, "mkv": 100.0}.get(ext, 0.0)
		if float(str(f.get("size", "0"))) > 6e9:
			s -= 1500.0
		if s > bs:
			bs = s
			best = n
	return best


# ---------------------------------------------------------- 線上查片
## 成人內容過濾：關鍵字與片名都檢查；Internet Archive 另外用主題標籤排除
const ADULT := "(?i)(\\b(sex|sexy|sexual|porn\\w*|xxx|erotic\\w*|nude|nudes|nudity|nudist\\w*|naked|nsfw|hentai|fetish|striptease|stripper|orgasm|blowjob|masturbat\\w*|milf|onlyfans|playboy|bdsm|softcore|hardcore sex|adult (film|movie|video)s?|stag film|sexploitation|exploitation film)\\b|色情|情色|成人片|成人影片|做愛|性愛|裸體|裸女|全裸|裸露|自慰|無碼|a片|エロ|アダルト|セックス)"
static var _adult: RegEx


static func family_safe(t: String) -> bool:
	if _adult == null:
		_adult = RegEx.create_from_string(ADULT)
	return _adult.search(t) == null


## 回傳 [{title,url,fmt,lic,src,dur,w,h}]；kind：all 全部、3d 左右／上下立體、360
func search(q: String, kind := "all") -> Array:
	if not family_safe(q):
		return []
	var box := {"n": 0, "out": []}
	var jobs := [_commons.bind(q, kind), _archive.bind(q, kind)]
	if kind != "3d":
		jobs.append(_nasa.bind(q, kind))
	for j in jobs:
		_run(j, box)
	var t := 0.0
	while box.n < jobs.size() and t < 16.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	var out: Array = box.out.filter(func(x): return family_safe(str(x.title)))
	out.sort_custom(func(a, b): return int(a.get("rank", 0)) > int(b.get("rank", 0)))
	return out


func _run(j: Callable, box: Dictionary) -> void:
	var r = await j.call()
	box.out.append_array(r)
	box.n += 1


func _commons(q: String, kind: String) -> Array:
	var s: String = "filetype:video " + q + {"all": "", "3d": " stereo 3D", "360": " 360"}[kind]
	var d = await _json("https://commons.wikimedia.org/w/api.php?action=query&format=json&origin=*&generator=search&gsrnamespace=6&gsrlimit=20&prop=imageinfo&iiprop=url|size|extmetadata&iiextmetadatafilter=LicenseShortName&gsrsearch=" + s.uri_encode())
	var out := []
	if typeof(d) != TYPE_DICTIONARY:
		return out
	for p in d.get("query", {}).get("pages", {}).values():
		for i in p.get("imageinfo", []):
			var t := str(p.title).trim_prefix("File:").get_basename()
			out.append(_item(t, str(i.url).get_slice("?", 0), str(i.get("extmetadata", {}).get("LicenseShortName", {}).get("value", "")), "維基共享資源", float(i.get("duration", 0)), int(i.width), int(i.height)))
	return out


func _archive(q: String, kind: String) -> Array:
	# 只列出有標示創用 CC 或公眾領域授權的影片
	var s := "(%s) AND mediatype:movies AND (licenseurl:*creativecommons* OR licenseurl:*publicdomain*)" % q
	s += " AND NOT subject:(porn OR pornography OR xxx OR erotic OR erotica OR nude OR nudity OR nudist OR sex OR sexploitation OR \"adult film\" OR \"stag film\" OR striptease OR hentai OR nsfw OR fetish) AND NOT title:(porn OR xxx OR erotic OR nude OR nudist OR sex OR striptease OR hentai)"
	if kind == "3d":
		s += " AND (title:(sbs OR hsbs OR stereoscopic OR \"side by side\" OR \"stereo 3d\" OR \"real 3d\" OR 3dtv) OR subject:(stereoscopic OR sbs OR hsbs OR \"side by side 3d\" OR 3dtv)) AND NOT title:anaglyph"
	elif kind == "360":
		s += " AND (title:(360 OR VR180 OR VR) OR subject:(360 OR VR))"
	var d = await _json("https://archive.org/advancedsearch.php?rows=15&output=json&fl%5B%5D=identifier&fl%5B%5D=title&fl%5B%5D=licenseurl&sort%5B%5D=downloads+desc&q=" + s.uri_encode())
	var out := []
	if typeof(d) != TYPE_DICTIONARY:
		return out
	for x in d.get("response", {}).get("docs", []):
		out.append(_item(str(x.get("title", x.identifier)), "https://archive.org/details/" + str(x.identifier), _lic(str(x.get("licenseurl", ""))), "Internet Archive", 0.0, 0, 0))
	return out


func _nasa(q: String, kind: String) -> Array:
	var d = await _json("https://images-api.nasa.gov/search?media_type=video&page_size=12&q=" + (q + (" 360" if kind == "360" else "")).uri_encode())
	var out := []
	if typeof(d) != TYPE_DICTIONARY:
		return out
	for x in d.get("collection", {}).get("items", []).slice(0, 10):
		var m: Dictionary = x.data[0]
		var id := str(m.nasa_id)
		out.append(_item(str(m.title), "https://images-assets.nasa.gov/video/%s/%s~medium.mp4" % [id.uri_encode(), id.uri_encode()], "NASA（公眾領域）", "NASA", 0.0, 0, 0))
	return out


static func _lic(u: String) -> String:
	if u.contains("publicdomain"):
		return "公眾領域"
	var m := RegEx.create_from_string("licenses/([a-z-]+)/([0-9.]+)").search(u)
	return "CC " + m.get_string(1).to_upper() + " " + m.get_string(2) if m else "見來源頁"


func _item(t: String, u: String, lic: String, src: String, dur: float, w: int, h: int) -> Dictionary:
	var f := Player.guess_name(t)
	return {"title": t, "url": u, "fmt": f, "lic": lic, "src": src, "dur": dur, "w": w, "h": h, "rank": 2 if f != "" else 0}
