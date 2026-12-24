shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// 影廳材質：烘焙光照（室內燈＋銀幕光）× 即時影片顏色；光滑表面另外反射銀幕畫面。
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D lightmap : filter_linear, repeat_disable;
uniform sampler2D glow_tex : filter_linear, repeat_disable;   // 影片縮圖（16×9，sRGB 數值），由 screen.gd 每格更新
uniform vec3 tint : source_color = vec3(1.0);
uniform float uv_scale = 1.0;
uniform float nor = 0.0;           // 法線貼圖強度
uniform float spec = 0.0;          // 正看的反射率
uniform float rough = 0.5;
uniform bool use_lm = true;
uniform float house = 1.0;         // 室內燈亮度
uniform float screen_k = 1.0;      // 銀幕亮度
uniform vec3 sc_pos;               // 銀幕中心、半寬高
uniform vec2 sc_half = vec2(1.0);
uniform float enc = 4.0;
varying vec3 wpos;
varying vec3 wnor;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnor = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
vec3 glow(vec2 uv, float r) {
	vec2 a = vec2(r * 0.5, r * 0.5);
	vec3 g = (textureLod(glow_tex, uv + a * vec2(-1.0, -0.6), 0.0).rgb + textureLod(glow_tex, uv + a * vec2(0.6, -1.0), 0.0).rgb
		+ textureLod(glow_tex, uv + a * vec2(1.0, 0.6), 0.0).rgb + textureLod(glow_tex, uv + a * vec2(-0.6, 1.0), 0.0).rgb) * 0.25;
	return g * g * (g * 0.3 + 0.7);
}
void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 base = texture(albedo_tex, uv).rgb * tint;
	vec3 n = normalize(wnor);
	vec3 dp1 = dFdx(wpos), dp2 = dFdy(wpos);
	float bump = 0.0;
	if (nor > 0.0) {
		// 不用切線：由螢幕微分建立切線空間
		vec2 du1 = dFdx(uv), du2 = dFdy(uv);
		vec3 p2 = cross(dp2, n), p1 = cross(n, dp1);
		vec3 T = p2 * du1.x + p1 * du2.x, B = p2 * du1.y + p1 * du2.y;
		float im = inversesqrt(max(max(dot(T, T), dot(B, B)), 1e-12));
		vec3 m = texture(normal_tex, uv).xyz * 2.0 - 1.0;
		m.xy *= nor;
		n = normalize(T * im * m.x + B * im * m.y + n * max(m.z, 0.2));
	}
	vec4 L;
	if (use_lm) {
		vec2 u2 = vec2(UV2.x, UV2.y * 0.5);
		L.rgb = texture(lightmap, u2).rgb;
		L.a = texture(lightmap, u2 + vec2(0.0, 0.5)).r;
	} else {
		L = COLOR;
	}
	L = L * L * enc;
	// 凹凸：依法線偏向光源（上方燈光、前方銀幕）調整明暗
	vec3 g0 = normalize(wnor);
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 ts = normalize(sc_pos - wpos);
	float kh = clamp(1.0 + (dot(n, normalize(up + g0)) - dot(g0, normalize(up + g0))) * 1.2, 0.35, 1.7);
	float ks = clamp(1.0 + (dot(n, ts) - dot(g0, ts)) * 1.3, 0.25, 2.0);
	vec2 near = clamp((wpos.xy - sc_pos.xy) / sc_half * 0.5 * vec2(1.0, -1.0) + 0.5, 0.18, 0.82);
	float far = clamp(abs(wpos.z - sc_pos.z) / (sc_half.x * 2.0), 0.35, 1.0);
	vec3 sc = glow(mix(near, vec2(0.5), far), far * 0.9) * screen_k;
	vec3 c = base * (L.rgb * house * kh + L.a * sc * ks);
	if (spec > 0.0) {
		vec3 v = normalize(wpos - CAMERA_POSITION_WORLD);
		vec3 r = reflect(v, n);
		float fr = spec + (1.0 - spec) * pow(1.0 - clamp(-dot(v, n), 0.0, 1.0), 5.0) * (1.0 - rough * 0.8);
		// 反射線打到銀幕平面的位置 → 直接取影片顏色（粗糙度越大越模糊）
		float t = (sc_pos.z - wpos.z) / min(r.z, -1e-3);
		vec2 h = (wpos + r * t - sc_pos).xy / sc_half;
		float soft = 0.06 + rough * 0.9;
		vec2 e = smoothstep(vec2(1.0 + soft), vec2(1.0 - soft), abs(h));
		float on = r.z < 0.0 ? e.x * e.y : 0.0;
		vec3 rc = glow(clamp(h * vec2(0.5, -0.5) + 0.5, 0.02, 0.98), 0.05 + rough * 0.7) * screen_k;
		float occ = clamp(L.a * 6.0, 0.0, 1.0);
		c += fr * rc * on * occ * (1.0 - rough * 0.45);
		// 室內燈的柔和高光
		c += fr * L.rgb * house * (0.25 + 0.9 * pow(max(dot(r, up), 0.0), mix(24.0, 3.0, rough))) * (1.0 - rough * 0.5);
	}
	ALBEDO = c / (1.0 + max(max(c.r, c.g), c.b) * 0.18);
}
