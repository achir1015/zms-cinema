class_name HallScene
extends Node3D
## 影廳場景：讀 tools/bake 產生的網格與烘焙光照（assets/halls/<名稱>.json/.bin/_lm.png），套上寫實材質。

const MATS := {   # 材質：[貼圖, 每公尺重複, 顏色, 法線強度, 反射率, 粗糙度]
	"marble": ["marble", 0.5, Color(0.80, 0.78, 0.74), 0.0, 0.05, 0.12],
	"carpet_vip": ["carpet", 1.6, Color(0.44, 0.42, 0.43), 1.0, 0.0, 1.0],
	"carpet": ["carpet", 1.2, Color(0.33, 0.29, 0.36), 1.0, 0.0, 1.0],
	"ceiling": ["ceiling", 0.5, Color(0.84, 0.83, 0.81), 0.0, 0.0, 1.0],
	"ceiling_dark": ["ceiling", 0.4, Color(0.25, 0.25, 0.27), 0.0, 0.0, 1.0],
	"fabric": ["fabric", 4.0, Color(0.46, 0.44, 0.45), 0.7, 0.0, 1.0],
	"fabric_dark": ["fabric", 2.0, Color(0.20, 0.20, 0.21), 0.6, 0.0, 1.0],
	"fabric_blue": ["fabric", 3.0, Color(0.30, 0.35, 0.46), 0.7, 0.0, 1.0],
	"walnut": ["wood", 0.9, Color(0.52, 0.53, 0.54), 0.5, 0.045, 0.38],
	"leather": ["leather", 1.7, Color(0.40, 0.40, 0.41), 0.9, 0.045, 0.40],
	"metal": ["metal", 2.0, Color(0.60, 0.60, 0.62), 0.3, 0.42, 0.34],
	"mesh_metal": ["fabric", 30.0, Color(0.66, 0.66, 0.68), 1.0, 0.35, 0.4],
	"brass": ["metal", 3.0, Color(0.86, 0.64, 0.30), 0.2, 0.50, 0.18],
	"plastic": ["ceiling", 1.0, Color(0.20, 0.20, 0.21), 0.0, 0.04, 0.5],
	"leather_blk": ["leather", 1.7, Color(0.16, 0.18, 0.20), 0.9, 0.045, 0.40],
	"oak": ["oak", 0.7, Color(1.0, 0.98, 0.94), 0.4, 0.035, 0.5],
	"plaster_w": ["ceiling", 0.6, Color(0.92, 0.90, 0.87), 0.0, 0.0, 1.0],
	"log": ["log", 0.6, Color(1.0, 0.96, 0.90), 1.0, 0.03, 0.55],
	"stone": ["stone", 0.42, Color(0.92, 0.95, 1.0), 1.0, 0.0, 1.0],
	"pavers": ["pavers", 0.5, Color(0.80, 0.78, 0.76), 1.0, 0.02, 0.8],
	"velvet": ["fabric", 3.0, Color(0.56, 0.20, 0.20), 0.5, 0.0, 1.0],
	"carpet_red": ["carpet", 1.4, Color(0.60, 0.27, 0.25), 1.0, 0.0, 1.0],
	"carpet_g": ["carpet", 1.4, Color(0.34, 0.38, 0.44), 1.0, 0.0, 1.0],
	"gold": ["metal", 1.6, Color(0.96, 0.72, 0.34), 0.25, 0.48, 0.30],
	"panel": ["ceiling", 0.5, Color(0.86, 0.88, 0.90), 0.0, 0.045, 0.35],
	"panel_d": ["ceiling", 0.7, Color(0.40, 0.42, 0.45), 0.0, 0.06, 0.32],
	"leather_w": ["leather_l", 1.7, Color(1.0, 1.0, 1.0), 0.7, 0.04, 0.45],
	"leather_red": ["leather_l", 1.7, Color(0.56, 0.17, 0.15), 0.8, 0.045, 0.40],
	"linen": ["fabric", 5.0, Color(0.96, 0.92, 0.85), 0.6, 0.0, 1.0],
	"book_a": ["leather", 6.0, Color(0.55, 0.20, 0.15), 0.4, 0.04, 0.5],
	"book_b": ["leather", 6.0, Color(0.20, 0.36, 0.26), 0.4, 0.04, 0.5],
	"book_c": ["leather", 6.0, Color(0.20, 0.27, 0.46), 0.4, 0.04, 0.5],
	"book_d": ["leather", 6.0, Color(0.72, 0.52, 0.28), 0.4, 0.04, 0.5],
	"paper": ["ceiling", 2.0, Color(0.92, 0.86, 0.72), 0.0, 0.0, 1.0],
	"deck": ["oak", 0.6, Color(0.72, 0.70, 0.68), 0.6, 0.04, 0.5],
	"mahogany": ["oak", 0.6, Color(0.66, 0.50, 0.42), 0.4, 0.05, 0.28],
	"painting": ["painting", 1.0, Color(1.0, 1.0, 1.0), 0.0, 0.02, 0.6],
	"soot": ["concrete", 1.0, Color(0.20, 0.18, 0.17), 1.0, 0.0, 1.0],
	"globe": ["ceiling", 1.0, Color(1.0, 0.95, 0.85), 0.0, 0.05, 0.2],
	"crystal": ["ceiling", 1.0, Color(0.85, 0.88, 0.92), 0.0, 0.40, 0.05],
	"mirror": ["ceiling", 1.0, Color(0.10, 0.11, 0.12), 0.0, 0.85, 0.02],
	"glass_dark": ["ceiling", 1.0, Color(0.26, 0.15, 0.08), 0.0, 0.09, 0.08],
}

var info := {}
var mats: Array[ShaderMaterial] = []
var lamp_mats: Array[ShaderMaterial] = []
var desk: Node3D                       # 通透模式時仍保留的桌子
var shell: Node3D
var house := 1.0
var city: MeshInstance3D
var glass: MeshInstance3D
static var _black: ImageTexture


## 每間影廳各五種場景：[代號, 名稱, 說明]
const SCENES := {
	"vip": [["vip", "城市夜景", "高樓落地窗・雨夜城市・胡桃木"], ["villa", "海景別墅", "夕陽海面・橡木與亞麻"], ["cabin", "雪山木屋", "極光雪山・原木與石砌壁爐"], ["capsule", "太空艙", "窗外就是地球・環形艙壁"], ["study", "古典書房", "滿牆藏書・大理石壁爐與燭光"]],
	"imax": [["imax", "IMAX 巨幕廳", "挑高 15 公尺・吸音摺板牆"], ["opera", "皇家歌劇院", "大理石柱・包廂・水晶吊燈"], ["starry", "銀河露天劇場", "岩壁石階・火盆・滿天銀河"], ["orbit", "太空站劇院", "兩側整面觀景窗看地球"], ["mirror", "天空之鏡", "浮在湖面的木平台・晚霞與串燈"]],
}

var sky: MeshInstance3D


var _raw: PackedByteArray             # 解壓後的幾何資料（建好就放掉）


func build(hname: String) -> void:
	name = "Hall_" + hname
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/halls/%s.json" % hname))
	info = j.info
	_raw = FileAccess.get_file_as_bytes("res://assets/halls/%s.bin" % hname).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	var lm: Texture2D = load("res://assets/halls/%s_lm.png" % hname)
	shell = Node3D.new()
	add_child(shell)
	desk = Node3D.new()
	add_child(desk)
	var sh: Shader = load("res://shaders/baked.gdshader")
	for p in j.parts:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _v3(_floats(p.p))
		arr[Mesh.ARRAY_NORMAL] = _v3(_floats(p.n))
		arr[Mesh.ARRAY_TEX_UV] = _v2(_floats(p.uv))
		if p.has("uv2"):
			arr[Mesh.ARRAY_TEX_UV2] = _v2(_floats(p.uv2))
		if p.has("c"):
			arr[Mesh.ARRAY_COLOR] = _col(_floats(p.c))
		arr[Mesh.ARRAY_INDEX] = _raw.slice(int(p.i[0]), int(p.i[0]) + int(p.i[1])).to_int32_array()
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var d: Array = MATS[p.mat]
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("albedo_tex", load("res://assets/tex/%s_diff.jpg" % d[0]))
		var np := "res://assets/tex/%s_nor.jpg" % d[0]
		if d[3] > 0.0 and ResourceLoader.exists(np):
			m.set_shader_parameter("normal_tex", load(np))
			m.set_shader_parameter("nor", d[3])
		m.set_shader_parameter("uv_scale", d[1])
		m.set_shader_parameter("tint", d[2])
		m.set_shader_parameter("spec", d[4])
		m.set_shader_parameter("rough", d[5])
		m.set_shader_parameter("use_lm", p.kind == "lm")
		m.set_shader_parameter("lightmap", lm)
		m.set_shader_parameter("enc", j.enc)
		m.set_shader_parameter("glow_tex", black())
		var sc: Dictionary = info.screen
		m.set_shader_parameter("sc_pos", Vector3(sc.c[0], sc.c[1], sc.c[2]))
		m.set_shader_parameter("sc_half", Vector2(sc.w, sc.h) * 0.5)
		mats.append(m)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(desk if str(p.get("group", "")) == "desk" else shell).add_child(mi)
	_raw = PackedByteArray()
	_lamps(j.lights)
	if info.has("window"):
		_window(info.window)
	if info.has("sky"):
		_sky(info.sky)
	var fl: Array = info.get("fires", [])
	if info.has("fire"):
		fl = [info.fire]
	for x in fl:
		_flame(Vector3(x[0], x[1], x[2]), float(x[3]), float(x[4]), 5)
	for x in info.get("candles", []):
		_flame(Vector3(x[0], x[1], x[2]), 0.022, 0.055, 1)
	if info.has("bulbs"):
		_bulbs(info.bulbs)


## 360° 全景天空（tools/make_sky.py 算繪）
func _sky(a: Array) -> void:
	sky = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 150.0
	sm.height = 300.0
	sm.radial_segments = 64
	sm.rings = 32
	sky.mesh = sm
	sky.extra_cull_margin = 1000.0
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never;
uniform sampler2D pano : source_color, filter_linear, repeat_enable;
uniform float rot = 0.0;
uniform float house = 1.0;
varying vec3 d;
void vertex(){ d = VERTEX; }
void fragment(){ vec3 n = normalize(d); vec2 uv = vec2(atan(n.x, -n.z) / TAU + 0.5 + rot, acos(clamp(n.y, -1.0, 1.0)) / PI); ALBEDO = textureLod(pano, uv, 0.0).rgb * mix(0.45, 1.0, house); }"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("pano", load("res://assets/sky/%s.jpg" % a[0]))
	m.set_shader_parameter("rot", float(a[1]))
	sky.material_override = m
	sky.position = Vector3(0, 1.5, 0)
	lamp_mats.append(m)
	shell.add_child(sky)


static var _fire_sh: Shader


## 火焰：幾片交錯、永遠面向鏡頭的面，雜訊往上捲動（黑體輻射色）
func _flame(at: Vector3, w: float, h: float, n: int) -> void:
	if _fire_sh == null:
		_fire_sh = Shader.new()
		_fire_sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform float seed = 0.0;
uniform float small = 0.0;
float h2(vec2 p){ p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y); }
float fb(vec2 p){ return vn(p) * 0.5 + vn(p * 2.1 + 3.1) * 0.28 + vn(p * 4.3 + 7.7) * 0.15 + vn(p * 8.7) * 0.07; }
void vertex(){ vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz; vec3 t = CAMERA_POSITION_WORLD - c; t.y = 0.0; t = normalize(t); vec3 r = vec3(t.z, 0.0, -t.x); vec3 wp = c + r * VERTEX.x + vec3(0.0, VERTEX.y, 0.0); POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0); }
void fragment(){ vec2 u = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y); float t = TIME * mix(1.9, 1.1, small) + seed * 13.0;
	float sway = (fb(vec2(seed * 5.0, u.y * 1.6 - t)) - 0.5) * u.y * mix(1.1, 0.35, small); float x = u.x + sway;
	float body = mix(0.72 * pow(1.0 - u.y, 0.62) * smoothstep(-0.02, 0.14, u.y + 0.06), 0.62 * sqrt(max(0.0, u.y + 0.05)) * pow(1.0 - u.y, 0.8) * 1.5, small);
	float nz = fb(vec2(x * 3.2 + seed * 9.0, u.y * 2.4 - t * 1.5)); float f = body - abs(x) + (nz - 0.52) * mix(0.95, 0.12, small) * (0.35 + u.y);
	float k = smoothstep(0.0, 0.42, f) * smoothstep(1.0, 0.75, u.y); vec3 c = vec3(1.0, 0.24, 0.035) * k + vec3(0.9, 0.55, 0.12) * k * k + vec3(0.5, 0.5, 0.3) * pow(k, 5.0); ALBEDO = c * mix(0.55, 1.4, small); }"""
	for i in n:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		var k := 1.0 - 0.16 * i
		q.size = Vector2(w * (0.62 if n > 1 else 1.0) * k, h * (1.0 - 0.13 * ((i * 2) % 5)))
		q.center_offset = Vector3(0, q.size.y * 0.5, 0)
		mi.mesh = q
		mi.position = at + (Vector3(sin(i * 2.4) * w * 0.10, 0, cos(i * 2.4) * w * 0.24) if n > 1 else Vector3.ZERO)
		var m := ShaderMaterial.new()
		m.shader = _fire_sh
		m.set_shader_parameter("seed", i * 0.37 + at.z * 0.13 + at.x * 0.07)
		m.set_shader_parameter("small", 1.0 if n == 1 else 0.0)
		mi.material_override = m
		mi.extra_cull_margin = 1.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.add_child(mi)


## 會發光的燈泡（一次畫完）
func _bulbs(a: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 14
	sm.rings = 7
	mm.mesh = sm
	mm.instance_count = a.size()
	for i in a.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * float(a[i][3])), Vector3(a[i][0], a[i][1], a[i][2])))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, shadows_disabled;\nuniform float house = 1.0;\nvoid fragment(){ float f = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0); ALBEDO = mix(vec3(1.0, 0.62, 0.28), vec3(1.0, 0.93, 0.78), f) * (0.10 + 0.90 * house); }"
	var m := ShaderMaterial.new()
	m.shader = sh
	mi.material_override = m
	lamp_mats.append(m)
	shell.add_child(mi)


## 看得到的燈：烘焙用的發光面直接畫出來（一個網格）
func _lamps(lights: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for l in lights:
		var o := Vector3(l.o[0], l.o[1], l.o[2])
		var u := Vector3(l.u[0], l.u[1], l.u[2])
		var v := Vector3(l.v[0], l.v[1], l.v[2])
		var c := Color(l.e[0], l.e[1], l.e[2])
		var mx := maxf(c.r, maxf(c.g, c.b))
		if mx < 1.0 or l.has("h"):
			continue
		c = Color(1, 1, 1).lerp(c / mx, 0.6)
		for q in [o, o + u, o + u + v, o, o + u + v, o + v]:
			st.set_color(c)
			st.add_vertex(q)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled;\nuniform float house = 1.0;\nvoid fragment(){ ALBEDO = COLOR.rgb * (0.05 + house * 0.95); }"
	var m := ShaderMaterial.new()
	m.shader = sh
	mi.material_override = m
	lamp_mats.append(m)
	shell.add_child(mi)


## 落地窗外的城市夜景：放在遠處的弧形布景（有視差、像真的在高樓），玻璃上再疊一層會流動的雨滴與室內反光
func _window(w: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 32
	var rr := 160.0
	for i in n:
		var q := []
		for k in [0, 1]:
			var t := float(i + k) / n
			var a := lerpf(-1.75, 1.75, t)
			q.append([Vector3(cos(a) * rr, 0, sin(a) * rr), t * 1.4])
		for v in [[0, 1.0], [0, -1.0], [1, -1.0], [0, 1.0], [1, -1.0], [1, 1.0]]:
			st.set_uv(Vector2(q[v[0]][1], 0.5 - v[1] * 0.5))
			st.add_vertex(q[v[0]][0] + Vector3(0, v[1] * 75.0 - 6.0, 0))
	city = MeshInstance3D.new()
	city.mesh = st.commit()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D city : source_color, filter_linear_mipmap, repeat_enable;
uniform float k = 1.0;
void fragment(){ vec3 c = texture(city, UV).rgb; float tw = 0.85 + 0.15 * sin(TIME * 2.0 + floor(UV.x * 900.0) * 12.9 + floor(UV.y * 260.0) * 7.7); ALBEDO = c * k * mix(1.0, tw, step(0.25, c.r)); }"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("city", load("res://assets/tex/city_night.jpg"))
	city.material_override = m
	city.position = Vector3(0, 0, 0)
	shell.add_child(city)
	glass = MeshInstance3D.new()
	var gm := QuadMesh.new()
	gm.size = Vector2(float(w[3]) - float(w[2]), float(w[4]))
	gm.orientation = PlaneMesh.FACE_X
	gm.flip_faces = true
	glass.mesh = gm
	glass.position = Vector3(w[0], float(w[1]) + float(w[4]) * 0.5, (float(w[2]) + float(w[3])) * 0.5)
	var gs := Shader.new()
	gs.code = load("res://shaders/rain_glass.gdshader").code
	var g := ShaderMaterial.new()
	g.shader = gs
	glass.material_override = g
	shell.add_child(glass)


func set_rain(v: float) -> void:
	if glass:
		(glass.material_override as ShaderMaterial).set_shader_parameter("rain", v)


func set_glow(tex: Texture2D) -> void:
	for m in mats:
		m.set_shader_parameter("glow_tex", tex)


func set_light(h: float, screen_k: float) -> void:
	house = h
	for m in mats:
		m.set_shader_parameter("house", h)
		m.set_shader_parameter("screen_k", screen_k)
	for m in lamp_mats:
		m.set_shader_parameter("house", h)


static func black() -> ImageTexture:
	if _black == null:
		var im := Image.create(4, 4, false, Image.FORMAT_RGB8)
		_black = ImageTexture.create_from_image(im)
	return _black


func _floats(r: Array) -> PackedFloat32Array:
	return _raw.slice(int(r[0]), int(r[0]) + int(r[1])).to_float32_array()


func _v3(a: PackedFloat32Array) -> PackedVector3Array:
	return a.to_byte_array().to_vector3_array()


func _v2(a: PackedFloat32Array) -> PackedVector2Array:
	return a.to_byte_array().to_vector2_array()


func _col(a: PackedFloat32Array) -> PackedColorArray:
	return a.to_byte_array().to_color_array()
