class_name PhoneUi
extends PanelContainer
## 桌上的虛擬手機（1:1）：手機用瀏覽器掃 QR 連到管理伺服器後，傳來的網址、照片、影片會出現在這裡。
## 看著它會浮起來放大；捏住往上一甩（或按「放上巨幕」）＝送到 200 吋銀幕。

const SIZE := Vector2(0.0755, 0.1615)
const HOME := Vector3(0.70, 0.815, -0.51)

var panel: Panel3D
var frame: Node3D
var _img: TextureRect
var _name: Label
var _hint: Label
var _btn: Button
var _k := 0.0
var _hist: Array = []
var _off := Vector3.ZERO
var _held := false


static func make_phone(parent: Node3D) -> Panel3D:
	var ui := PhoneUi.new()
	var p := Panel3D.make(parent, ui, Vector2i(560, 1180), SIZE.x * 0.94, HOME, 0.0, "手機")
	p.app_id = "phone"
	p.rotation_degrees.x = -22.0
	ui.panel = p
	var body := MeshInstance3D.new()                    # 機身：鋁框＋玻璃
	var bm := BoxMesh.new()
	bm.size = Vector3(SIZE.x, SIZE.y, 0.0078)
	body.mesh = bm
	body.material_override = Kit.col(Color(0.05, 0.05, 0.055), 0.12, 0.6, "phone_b")
	body.position.z = -0.0048
	p.add_child(body)
	var rim := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(SIZE.x + 0.0016, SIZE.y + 0.0016, 0.0062)
	rim.mesh = rm
	rim.material_override = Kit.col(Color(0.55, 0.55, 0.57), 0.25, 1.0, "phone_r")
	rim.position.z = -0.0052
	p.add_child(rim)
	ui.frame = body
	return p


func _init() -> void:
	add_theme_stylebox_override("panel", Ui.card(Color(0.03, 0.03, 0.04, 1), 40, 24))


func _ready() -> void:
	var v := Ui.vbox(self, 16)
	Ui.label(v, "我的手機", 44).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_img = TextureRect.new()
	_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_img.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_img)
	_name = Ui.label(v, "", 34, Color.WHITE, true)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint = Ui.label(v, "", 28, Ui.MUTED, true)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_btn = Ui.button(v, "⬆ 放上巨幕", throw_up, 40, Ui.BLUE)
	_btn.custom_minimum_size = Vector2(0, 120)
	Cast.phone_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var it: Dictionary = Cast.phone_item
	_btn.visible = not it.is_empty()
	_img.texture = it.get("tex", null)
	_name.text = str(it.get("title", "")) if not it.is_empty() else "還沒有手機內容"
	_hint.text = "捏住往上甩，就會放到巨幕" if not it.is_empty() else "用手機掃電腦「投放」頁的 QR Code，就能傳網址、照片、影片過來"


func throw_up() -> void:
	if Cast.phone_item.is_empty():
		return
	Snd.play("whoosh", 1.0)
	var p := panel
	var from := p.global_position
	var to: Vector3 = App.main.stage.screen.global_position
	var t := create_tween()
	t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_method(func(k: float):
		p.global_position = from.lerp(to, k) + Vector3(0, sin(k * PI) * 0.4, 0)
		p.scale = Vector3.ONE * lerpf(1.0, 9.0, k), 0.0, 1.0, 0.45)
	t.tween_callback(func():
		Cast.phone_to_screen()
		p.position = HOME
		p.scale = Vector3.ONE)


func drag_to(hand, ray: Array) -> void:
	var pos: Vector3
	if hand != null:
		if not _held:
			_off = panel.global_position - (hand as Vector3)
		pos = (hand as Vector3) + _off
	else:
		pos = ray[0] + (ray[1] as Vector3) * (HOME - (ray[0] as Vector3)).length()
	_held = true
	_hist.append([Time.get_ticks_msec(), pos])
	if _hist.size() > 12:
		_hist.pop_front()
	panel.global_position = pos


## 放開：0.2 秒內往上超過 6 公分＝甩出去
func drop() -> void:
	_held = false
	var now := Time.get_ticks_msec()
	var up := 0.0
	for h in _hist:
		if now - int(h[0]) < 260:
			up = maxf(up, panel.global_position.y - (h[1] as Vector3).y)
	_hist = []
	if up > 0.06 and not Cast.phone_item.is_empty():
		throw_up()


func _process(dt: float) -> void:
	if panel == null or _held or App.main.stage.phone != panel:
		return
	if panel.scale.x > 3.0:
		return
	# 看著手機：浮起來、放大、面向眼睛，字才看得清楚
	var look: bool = panel.cursor.x > -50
	_k = move_toward(_k, 1.0 if look else 0.0, dt * (3.0 if look else 1.6))
	var e := smoothstep(0.0, 1.0, _k)
	var hp: Vector3 = App.main.user.head_pos()
	var near := HOME.lerp(hp + (HOME - hp).normalized() * 0.55, 0.6)
	panel.global_position = HOME.lerp(near, e)
	panel.scale = Vector3.ONE * lerpf(1.0, 2.1, e)
	var q0 := Quaternion(Basis.from_euler(Vector3(deg_to_rad(-22), 0, 0)))
	var q1 := Quaternion(Basis.looking_at(panel.global_position - hp, Vector3.UP))
	panel.basis = Basis(q0.slerp(q1, e)).scaled(panel.scale)
