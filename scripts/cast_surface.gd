class_name CastSurface
extends BaseButton
## 投放畫面上的操作面：看著位置捏一下＝點一下；捏住移動＝拖曳；搖桿／滾輪＝捲動。位置換算成畫面比例 0～1 送回電腦。

var stream                          # Cast.CastStream
var right := false                  # 下一次點選當成滑鼠右鍵
signal used
var _p0 := Vector2.ZERO
var _pressing := false
var _last := Vector2(-1, -1)
var _last_t := 0


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	set_meta("surface", true)       # 注視停留：點目前看的位置，不是正中央


## 畫面在操作面裡的實際範圍（等比例置中）
func _norm(p: Vector2) -> Vector2:
	if stream == null or stream.tex == null:
		return Vector2(-1, -1)
	var t: Vector2 = stream.tex.get_size()
	var k := minf(size.x / t.x, size.y / t.y)
	return (p - (size - t * k) * 0.5) / (t * k)


static func _in(n: Vector2) -> bool:
	return n.x >= 0.0 and n.y >= 0.0 and n.x <= 1.0 and n.y <= 1.0


func _gui_input(ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton) or not is_instance_valid(stream):
		return
	var e := ev as InputEventMouseButton
	var n := _norm(e.position)
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if e.pressed and _in(n):
			Cast.send_input(stream.id, {"t": "wheel", "x": n.x, "y": n.y, "d": (1.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0) * maxf(e.factor, 0.1)})
	elif e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_pressing = _in(n)
			_p0 = e.position
		elif _pressing:
			_pressing = false
			var a := _norm(_p0)
			if e.position.distance_to(_p0) < 22.0 or right:
				var now := Time.get_ticks_msec()
				if now - _last_t < 600 and _p0.distance_to(_last) < 45.0:
					a = _norm(_last)          # 連點兩下：用同一個位置，電腦才會當成雙擊
				else:
					_last = _p0
				_last_t = now
				Cast.send_input(stream.id, {"t": "click", "x": a.x, "y": a.y, "b": "right" if right else "left"})
				right = false
				used.emit()
			elif _in(n):
				Cast.send_input(stream.id, {"t": "drag", "x": a.x, "y": a.y, "x2": n.x, "y2": n.y})
	accept_event()
