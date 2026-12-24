extends AppPage
## 我的紀錄：觀影紀錄、眼動校正歷史（誤差趨勢）；登入伺服器時館長可看全體報表。

var box: VBoxContainer
var tab := "rec"


func _ready() -> void:
	title("我的紀錄", "%s 的觀影與眼動校正紀錄" % App.user_name())
	var h := Ui.hbox(body, 10)
	Ui.button(h, "觀影紀錄", func(): _show("rec"), 26)
	Ui.button(h, "校正趨勢", func(): _show("calib"), 26)
	if App.can("REPT", 2):
		Ui.button(h, "全體報表（伺服器）", func(): _show("all"), 26)
	var sc := Ui.scroll(body)
	box = Ui.vbox(sc, 8)
	_show("rec")


const KIND := {"watch": "觀影", "calib": "校正"}


func _show(t: String) -> void:
	tab = t
	Ui.clear(box)
	var uid := str(App.settings.user)
	match t:
		"rec":
			var rs := App.my_records()
			var pend := Net.pending_count()
			Ui.label(box, "共 %d 筆%s" % [rs.size(), "，%d 筆等待上傳伺服器" % pend if pend > 0 else ""], 24, Ui.TEAL)
			if rs.is_empty():
				Ui.label(box, "還沒有紀錄。看一部電影就會記在這裡。", 26, Ui.MUTED, true)
			var lst := rs.duplicate()
			lst.reverse()
			for r in lst.slice(0, 40):
				Ui.label(box, "%s　[%s]　%s　看了 %s／%s" % [str(r.at).substr(5, 11), KIND.get(r.kind, r.kind), r.item, Player.hms(r.score), Player.hms(r.total)], 23, Ui.INK, true)
		"calib":
			var cs := App.calibs.filter(func(c): return c.user == uid)
			if cs.is_empty():
				Ui.label(box, "還沒有校正紀錄。", 26, Ui.MUTED)
				return
			var ch := _Chart.new()
			ch.vals = cs.map(func(c): return float(c.err_deg))
			ch.custom_minimum_size = Vector2(0, 300)
			box.add_child(ch)
			for c in cs.slice(maxi(0, cs.size() - 15)):
				Ui.label(box, "%s　平均 %.2f°　最大 %.2f°　%s" % [str(c.at).substr(5, 11), c.err_deg, c.max_deg, c.source], 23)
		"all":
			if not (Net.is_online() and App.server_user()):
				Ui.label(box, "請先在「帳號」連線管理伺服器並用館長帳號登入。也可以在電腦的管理網頁看完整報表。", 26, Ui.MUTED, true)
				return
			Ui.label(box, "讀取中…", 24, Ui.MUTED)
			var r: Dictionary = await Net.fetch_report()
			Ui.clear(box)
			if not r.ok:
				Ui.label(box, "讀取失敗：" + str(r.error), 24, Ui.BAD)
				return
			for row in r.data.get("rows", []):
				Ui.label(box, "%s　%s　觀影 %s 部　共 %s" % [row.get("name", ""), row.get("dept", ""), row.get("n", 0), Player.hms(float(row.get("secs", 0)))], 23)


class _Chart:
	extends Control
	var vals: Array = []

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.25))
		var mx := 4.0
		for v in vals:
			mx = maxf(mx, v)
		var f := get_theme_default_font()
		for d in range(0, int(mx) + 1):
			var y := size.y - 30 - d / mx * (size.y - 50)
			draw_line(Vector2(50, y), Vector2(size.x - 10, y), Color(1, 1, 1, 0.08))
			draw_string(f, Vector2(8, y + 8), "%d°" % d, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Ui.MUTED)
		var pts := PackedVector2Array()
		for i in vals.size():
			var x := 60 + (size.x - 90) * (i / maxf(vals.size() - 1, 1))
			pts.append(Vector2(x, size.y - 30 - vals[i] / mx * (size.y - 50)))
		if pts.size() > 1:
			draw_polyline(pts, Ui.TEAL, 4, true)
		for p in pts:
			draw_circle(p, 7, Ui.TEAL)
		draw_string(f, Vector2(60, 24), "平均誤差（越低越準）", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
