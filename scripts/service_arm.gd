class_name ServiceArm
extends Node3D
## 桌邊的機械臂：平常收在桌子旁邊的立柱裡；按呼叫鈴後升起，把一杯冰飲放到杯墊上，再收回去。
## 兩節手臂用反向運動學計算關節角度；杯子、冰塊用程式產生的真實比例模型。

const BASE := Vector3(1.32, 0.0, -0.78)
const L1 := 0.36
const L2 := 0.34

var column: Node3D
var upper: Node3D
var fore: Node3D
var hand: Node3D
var glass: Node3D
var cubes: Array = []
var busy := false
var _tip := Vector3.ZERO
var _lift := 0.0
var _swirl := 0.0


func _ready() -> void:
	var white := Kit.col(Color(0.82, 0.82, 0.80), 0.32, 0.0, "arm_w")
	white.clearcoat_enabled = true
	var dark := Kit.col(Color(0.07, 0.07, 0.08), 0.38, 0.3, "arm_d")
	var steel := Kit.col(Color(0.62, 0.62, 0.64), 0.24, 1.0, "arm_s")
	column = Node3D.new()
	add_child(column)
	Kit.cyl(column, 0.055, 0.74, Vector3(0, -0.74, 0), dark, false, 0.055, 32)
	Kit.cyl(column, 0.062, 0.05, Vector3(0, -0.05, 0), steel, false, 0.058, 32)
	upper = _link(L1, 0.036, white, dark, steel)
	fore = _link(L2, 0.029, white, dark, steel)
	hand = Node3D.new()
	add_child(hand)
	Kit.cyl(hand, 0.026, 0.05, Vector3(0, 0.0, 0), dark, false, 0.026, 24)
	for s in [-1.0, 1.0]:
		var f := Kit.box(hand, Vector3(0.012, 0.075, 0.022), Vector3(s * 0.042, -0.045, 0), steel, false)
		f.rotation.z = s * 0.1
	Kit.box(hand, Vector3(0.1, 0.014, 0.03), Vector3(0, -0.006, 0), dark, false)
	glass = _drink()
	add_child(glass)
	glass.visible = false
	visible = false


func _link(l: float, r: float, white: Material, dark: Material, steel: Material) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var m := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = l + r
	c.radial_segments = 32
	m.mesh = c
	m.material_override = white
	m.position.y = l * 0.5
	n.add_child(m)
	for y in [0.0, l]:                                  # 關節
		var j := Kit.cyl(n, r * 1.25, r * 2.7, Vector3.ZERO, dark, false, r * 1.25, 32)
		j.rotation.x = PI / 2
		j.position = Vector3(0, y, 0)
		for s in [-1.0, 1.0]:
			var k := Kit.cyl(n, r * 0.9, 0.004, Vector3.ZERO, steel, false, r * 0.9, 32)
			k.rotation.x = PI / 2
			k.position = Vector3(0, y, s * r * 1.37)
	return n


## 威士忌杯＋冰塊＋冰茶
func _drink() -> Node3D:
	var g := Node3D.new()
	var prof := [[0.0, 0.0], [0.034, 0.0], [0.036, 0.003], [0.038, 0.05], [0.040, 0.095], [0.0385, 0.0955], [0.0365, 0.05], [0.0345, 0.012], [0.0, 0.010]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 40
	for i in prof.size() - 1:
		for k in n:
			var a := TAU * k / n
			var b := TAU * (k + 1) / n
			var p := func(q: Array, t: float) -> Vector3: return Vector3(cos(t) * q[0], q[1], sin(t) * q[0])
			var v := [p.call(prof[i], a), p.call(prof[i + 1], a), p.call(prof[i + 1], b), p.call(prof[i], b)]
			for x in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(v[x])
	st.index()
	st.generate_normals()
	var gm := MeshInstance3D.new()
	gm.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.93, 0.96, 0.16)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.03
	mat.metallic_specular = 1.0
	mat.rim_enabled = true
	mat.rim = 0.7
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 2
	gm.material_override = mat
	g.add_child(gm)
	var tea := StandardMaterial3D.new()
	tea.albedo_color = Color(0.55, 0.22, 0.05, 0.78)
	tea.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tea.roughness = 0.05
	tea.emission_enabled = true
	tea.emission = Color(0.16, 0.05, 0.01)
	Kit.cyl(g, 0.0342, 0.058, Vector3(0, 0.012, 0), tea, false, 0.0364, 40)
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color(0.86, 0.94, 1.0, 0.5)
	ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ice.roughness = 0.12
	ice.rim_enabled = true
	ice.rim = 0.9
	ice.render_priority = 1
	for d in [[0.012, 0.066, 0.008, 0.4], [-0.013, 0.069, -0.004, 1.2], [0.001, 0.060, -0.015, 2.2]]:
		var c := Kit.box(g, Vector3(0.021, 0.02, 0.021), Vector3(d[0], d[1], d[2]), ice, false, d[3])
		c.rotation.x = d[3] * 0.4
		cubes.append(c)
	return g


## 手臂擺到讓夾爪在 tip 的姿勢
func _pose(tip: Vector3, lift: float) -> void:
	_tip = tip
	_lift = lift
	var b := BASE + Vector3(0, lift, 0)
	column.position = b
	var d := tip + Vector3(0, 0.05, 0) - b
	var l := clampf(d.length(), 0.08, L1 + L2 - 0.004)
	var dir := d.normalized()
	var side := dir.cross(Vector3.UP).normalized()
	if side.length() < 0.5:
		side = Vector3(0, 0, 1)
	var bend := side.cross(dir).normalized()
	var ca := clampf((L1 * L1 + l * l - L2 * L2) / (2.0 * L1 * l), -1.0, 1.0)
	var el := b + dir * L1 * ca + bend * L1 * sqrt(maxf(0.0, 1.0 - ca * ca))
	_aim(upper, b, el, side)
	_aim(fore, el, b + dir * l, side)
	hand.position = b + dir * l - Vector3(0, 0.03, 0)


func _aim(n: Node3D, a: Vector3, b: Vector3, side: Vector3) -> void:
	var y := (b - a).normalized()
	var z := side
	var x := y.cross(z).normalized()
	n.transform = Transform3D(Basis(x, y, x.cross(y)), a)


func serve(at: Vector3) -> void:
	if busy:
		return
	busy = true
	visible = true
	glass.visible = true
	var rest := BASE + Vector3(0.0, 0.62, 0.02)
	var hold := Vector3(0, -0.052, 0)
	_pose(rest + Vector3(0, -0.72, 0), -0.02)
	Snd.play("servo", 0.7)
	var t := create_tween()
	t.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	t.tween_method(func(k: float):
		_pose(rest + Vector3(0, lerpf(-0.72, 0.68 - 0.62 + 0.0, k), 0) + Vector3(0, 0.62 * k, 0) * 0.35, lerpf(-0.02, 0.70, k))
		glass.position = hand.position + hold + Vector3(0, -0.06, 0), 0.0, 1.0, 1.5)
	await t.finished
	var p0 := _tip
	var above := at + Vector3(0, 0.20, 0)
	var down := at + Vector3(0, 0.115, 0)
	Snd.play("servo", 0.7)
	t = create_tween()
	t.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_method(func(k: float): _carry(p0.lerp(above, k) + Vector3(0, sin(k * PI) * 0.06, 0)), 0.0, 1.0, 1.5)
	t.tween_method(func(k: float): _carry(above.lerp(down, k)), 0.0, 1.0, 0.8)
	await t.finished
	glass.position = at
	_swirl = 1.0
	Snd.play("ice", 1.0)
	App.main._note("請享用您的冰飲。", 3.0)
	t = create_tween()
	t.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_method(func(k: float): _pose(down.lerp(above + Vector3(0.1, 0.05, 0), k), 0.70), 0.0, 1.0, 0.8)
	t.tween_method(func(k: float): _pose((above + Vector3(0.1, 0.05, 0)).lerp(BASE + Vector3(0, 1.05, 0.02), k), 0.70), 0.0, 1.0, 1.0)
	t.tween_method(func(k: float): _pose(BASE + Vector3(0, lerpf(1.05, 0.0, k), 0.02), lerpf(0.70, -0.02, k)), 0.0, 1.0, 1.3)
	await t.finished
	for n in [column, upper, fore, hand]:
		n.visible = false
	busy = false


func _carry(tip: Vector3) -> void:
	_pose(tip, 0.70)
	glass.position = hand.position + Vector3(0, -0.112, 0)


func _process(dt: float) -> void:
	if busy:
		for n in [column, upper, fore, hand]:
			n.visible = true
	if _swirl > 0.0:                                    # 冰塊晃動
		_swirl = maxf(0.0, _swirl - dt * 0.5)
		for i in cubes.size():
			(cubes[i] as Node3D).rotation.y += dt * _swirl * (2.0 + i)
			(cubes[i] as Node3D).position.y = 0.064 + sin(Time.get_ticks_msec() / 130.0 + i * 2.0) * 0.003 * _swirl
