class_name StereoScreen
extends Node3D
## 立體銀幕：平面／左右並排（SBS）／上下（OU）／180°／360°。左眼只看左畫面、右眼只看右畫面（VIEW_INDEX）。
## 影像來源：yuv（FFmpeg 解碼的 Y、U、V 三張）、rgb（一般貼圖）、ext（Quest 硬體解碼的外部貼圖）。
## 另外畫一張 16×9 的小圖（glow），給影廳材質當作「銀幕目前的顏色」，做出即時光影與反射。

const LAYOUTS := ["flat", "sbs_half", "sbs_full", "ou_half", "ou_full", "sbs180", "ou180", "mono180", "ou360", "sbs360", "mono360"]
const NAMES := {"flat": "平面 2D", "sbs_half": "左右 3D（半寬 Half-SBS）", "sbs_full": "左右 3D（全寬 Full-SBS）", "ou_half": "上下 3D（半高 Half-OU）",
	"ou_full": "上下 3D（全高 Full-OU）", "sbs180": "180° 立體（左右）", "ou180": "180° 立體（上下）", "mono180": "180° 平面", "ou360": "360° 立體（上下）", "sbs360": "360° 立體（左右）", "mono360": "360° 平面"}

const SRC := {
	"rgb": "uniform sampler2D tex : filter_linear, repeat_disable;\nvec3 pick(vec2 uv){ return texture(tex, uv).rgb; }\n",
	"yuv": "uniform sampler2D ty : filter_linear, repeat_disable;\nuniform sampler2D tu : filter_linear, repeat_disable;\nuniform sampler2D tv : filter_linear, repeat_disable;\nvec3 pick(vec2 uv){ float y = 1.1643 * (texture(ty, uv).r - 0.0627); float u = texture(tu, uv).r - 0.5; float v = texture(tv, uv).r - 0.5; return clamp(vec3(y + 1.7927 * v, y - 0.2132 * u - 0.5329 * v, y + 2.1124 * u), 0.0, 1.0); }\n",
	"ext": "uniform samplerExternalOES tex : filter_linear, repeat_disable;\nvec3 pick(vec2 uv){ return texture(tex, uv).rgb; }\n",
}
const LIN := "vec3 lin(vec3 c){ return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }\n"
const BODY := "vec3 shade(vec2 uv, int eye){ if (anaglyph && layout > 0) { return vec3(dot(pick(eye_uv(uv, 0)), vec3(0.35, 0.55, 0.10)), pick(eye_uv(uv, 1)).gb); } return pick(eye_uv(uv, force_eye >= 0 ? force_eye : eye)); }\n"

var layout := "flat"
var kind := ""
var size := Vector2(4.43, 2.49)        # 這個影廳的銀幕最大寬高
var radius := 6.5
var video := Vector2i(16, 9)
var scale_k := 1.0
var mesh: MeshInstance3D
var ball: MeshInstance3D               # 180／360 用的球面
var idle: MeshInstance3D               # 沒有影片時的銀幕布
var mat: ShaderMaterial
var bmat: ShaderMaterial
var glow_vp: SubViewport
var glow_mat: ShaderMaterial
var probe_vp: SubViewport              # 辨識 3D 格式用的 64×36 原始畫面
var probe_mat: ShaderMaterial
var params := {}


func setup(sc: Dictionary) -> void:
	position = Vector3(sc.c[0], sc.c[1], sc.c[2])
	size = Vector2(sc.w, sc.h)
	radius = sc.R
	_reshape()


func _ready() -> void:
	idle = MeshInstance3D.new()
	var im := StandardMaterial3D.new()
	im.albedo_color = Color(0.010, 0.010, 0.012)
	im.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	idle.material_override = im
	add_child(idle)
	mesh = MeshInstance3D.new()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visible = false
	add_child(mesh)
	ball = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 40.0
	sm.height = 80.0
	sm.radial_segments = 64
	sm.rings = 32
	ball.mesh = sm
	ball.top_level = true
	ball.visible = false
	ball.extra_cull_margin = 1000.0
	add_child(ball)
	glow_vp = _mini(Vector2i(16, 9))
	probe_vp = _mini(Vector2i(64, 36))
	probe_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _mini(px: Vector2i) -> SubViewport:
	var v := SubViewport.new()
	v.size = px
	v.disable_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(v)
	var r := ColorRect.new()
	r.color = Color.BLACK
	r.size = px
	v.add_child(r)
	return v


static func shader_code(k: String, target: String) -> String:
	var head: String = "#include \"res://shaders/screen_head.gdshaderinc\"\n" + SRC[k]
	match target:
		"flat":
			return "shader_type spatial;\nrender_mode unshaded, cull_back, shadows_disabled;\n" + head + LIN + BODY + \
				"void fragment(){ ALBEDO = lin(shade(UV, int(VIEW_INDEX))) * gain; }\n"
		"ball":
			return "shader_type spatial;\nrender_mode unshaded, cull_front, shadows_disabled;\n" + head + LIN + BODY + \
				"uniform bool half_dome = true;\nvarying vec3 dir;\nvoid vertex(){ dir = VERTEX; }\n" + \
				"void fragment(){ vec3 d = normalize(dir); float yaw = atan(d.x, -d.z); float v = acos(clamp(d.y, -1.0, 1.0)) / PI; float u = yaw / (half_dome ? PI : TAU) + 0.5;\n" + \
				"vec3 c = vec3(0.0); if (u >= 0.0 && u <= 1.0) { c = lin(shade(vec2(u, v), int(VIEW_INDEX))) * gain; if (half_dome) { c *= smoothstep(0.0, 0.03, u) * smoothstep(1.0, 0.97, u); } } ALBEDO = c; }\n"
	return "shader_type canvas_item;\nrender_mode unshaded;\n" + head + \
		"uniform bool raw = false;\nvoid fragment(){ vec3 s = vec3(0.0); if (raw) { s = pick(UV); } else { for (int i = 0; i < 9; i++) { vec2 o = (vec2(float(i % 3), float(i / 3)) - 1.0) * vec2(0.02, 0.036); s += pick(eye_uv(clamp(UV + o, 0.0, 1.0), 0)); } s /= 9.0; } COLOR = vec4(s, 1.0); }\n"


static var _shaders := {}


static func _shader(k: String, target: String) -> Shader:
	var key := k + target
	if not _shaders.has(key):
		var s := Shader.new()
		s.code = shader_code(k, target)
		_shaders[key] = s
	return _shaders[key]


## 換影像來源。tex：{"tex": …} 或 {"ty","tu","tv"}
func set_source(k: String, tex: Dictionary, vsize: Vector2i) -> void:
	if k != kind:
		kind = k
		mat = ShaderMaterial.new()
		mat.shader = _shader(k, "flat")
		mesh.material_override = mat
		bmat = ShaderMaterial.new()
		bmat.shader = _shader(k, "ball")
		ball.material_override = bmat
		glow_mat = ShaderMaterial.new()
		glow_mat.shader = _shader(k, "glow")
		(glow_vp.get_child(0) as ColorRect).material = glow_mat
		probe_mat = ShaderMaterial.new()
		probe_mat.shader = _shader(k, "glow")
		probe_mat.set_shader_parameter("raw", true)
		(probe_vp.get_child(0) as ColorRect).material = probe_mat
	for key in tex:
		for m in [mat, bmat, glow_mat, probe_mat]:
			m.set_shader_parameter(key, tex[key])
	if vsize.x > 0 and vsize != video:
		video = vsize
		_reshape()
	_apply()


func clear() -> void:
	kind = ""
	mesh.visible = false
	ball.visible = false
	idle.visible = true
	(glow_vp.get_child(0) as ColorRect).material = null


func playing() -> bool:
	return kind != ""


func is_dome() -> bool:
	return layout.ends_with("180") or layout.ends_with("360")


func set_layout(l: String) -> void:
	layout = l if l in LAYOUTS else "flat"
	_reshape()
	_apply()


func param(k: String, v: Variant) -> void:
	params[k] = v
	_apply()


func _apply() -> void:
	if mat == null:
		return
	var n := 1 if layout.begins_with("sbs") else (2 if layout.begins_with("ou") else 0)
	for m in [mat, bmat, glow_mat]:
		m.set_shader_parameter("layout", n)
		for k in params:
			m.set_shader_parameter(k, params[k])
		m.set_shader_parameter("force_eye", -1 if App.xr else int(params.get("force_eye", 0)))
	bmat.set_shader_parameter("half_dome", layout.ends_with("180"))
	mesh.visible = kind != "" and not is_dome()
	ball.visible = kind != "" and is_dome()
	idle.visible = not ball.visible


## 每隻眼睛看到的畫面比例
func frame_aspect() -> float:
	var a := float(video.x) / maxf(video.y, 1)
	match layout:
		"sbs_full": return a * 0.5
		"ou_full": return a * 2.0
	return a


func _reshape() -> void:
	if mesh == null:
		return
	var a := clampf(frame_aspect(), 0.4, 3.0)
	var w := minf(size.x, size.y * a) * scale_k
	var h := w / a
	mesh.mesh = _curve(w, h, 0.012)
	idle.mesh = _curve(size.x, size.y, 0.0)


func _curve(w: float, h: float, fwd: float) -> ArrayMesh:
	var n := 40
	var P := PackedVector3Array()
	var U := PackedVector2Array()
	var I := PackedInt32Array()
	for i in n + 1:
		var t := float(i) / n
		var g := (t - 0.5) * w / radius
		var x := sin(g) * radius
		var z := radius - cos(g) * radius + fwd
		P.append(Vector3(x, h * 0.5, z))
		P.append(Vector3(x, -h * 0.5, z))
		U.append(Vector2(t, 0))
		U.append(Vector2(t, 1))
		if i < n:
			var b := i * 2
			I.append_array([b, b + 2, b + 1, b + 1, b + 2, b + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = P
	arr[Mesh.ARRAY_TEX_UV] = U
	arr[Mesh.ARRAY_INDEX] = I
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _process(_dt: float) -> void:
	if ball.visible and App.main:
		ball.global_position = App.main.user.head_pos()


## 用畫面內容判斷是不是左右／上下 3D：兩半非常像、但不是完全一樣的重複圖案。回傳 "sbs"、"ou"、""
func probe() -> String:
	probe_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var im := probe_vp.get_texture().get_image()
	if im == null or im.is_empty():
		return ""
	im.convert(Image.FORMAT_L8)
	return classify(im.get_data(), 64, 36)


static func classify(d: PackedByteArray, w: int, h: int) -> String:
	var lr := _corr(d, w, h, true)
	var tb := _corr(d, w, h, false)
	if lr.y < 60.0:                          # 畫面太暗或太單調，看不出來
		return "?"
	if lr.x > 0.86 and lr.x > tb.x + 0.12:
		return "sbs"
	if tb.x > 0.86 and tb.x > lr.x + 0.12:
		return "ou"
	return ""


## 兩半的相關係數（允許左右視差位移 -2～2 格）；y＝變異數
static func _corr(d: PackedByteArray, w: int, h: int, horizontal: bool) -> Vector2:
	var best := -1.0
	var vr := 0.0
	var hw := w / 2 if horizontal else w
	var hh := h if horizontal else h / 2
	for s in range(-2, 3):
		var sa := 0.0
		var sb := 0.0
		var saa := 0.0
		var sbb := 0.0
		var sab := 0.0
		var n := 0
		for y in hh:
			for x in range(2, hw - 2):
				var a := float(d[y * w + x])
				var b := float(d[y * w + x + s + hw] if horizontal else d[(y + hh) * w + x + s])
				sa += a
				sb += b
				saa += a * a
				sbb += b * b
				sab += a * b
				n += 1
		var va := saa / n - (sa / n) * (sa / n)
		var vb := sbb / n - (sb / n) * (sb / n)
		vr = va
		best = maxf(best, (sab / n - sa / n * sb / n) / sqrt(maxf(va * vb, 1.0)))
	return Vector2(best, vr)
