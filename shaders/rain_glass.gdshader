shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
// 落地窗玻璃：雨滴往下流（亮邊），室內燈的淡淡反光
uniform float rain = 0.0;
uniform float house = 1.0;
varying vec2 p;
void vertex() { p = VERTEX.zy; }
float h1(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
vec2 drops(vec2 q, float t) {
	vec2 g = q * vec2(9.0, 2.2);
	g.y += t * 0.35 + h1(vec2(floor(g.x), 3.0)) * 9.0;
	vec2 id = floor(g), f = fract(g) - 0.5;
	float n = h1(id);
	float y = (fract(n * 13.7 + t * (0.12 + n * 0.2)) - 0.5) * -0.8;
	vec2 d = (f - vec2((n - 0.5) * 0.6, y)) / vec2(9.0, 2.2);
	float dr = smoothstep(0.011, 0.007, length(d));
	float tr = smoothstep(0.004, 0.0, abs(d.x)) * smoothstep(0.0, 0.1, d.y) * smoothstep(0.35, 0.05, d.y) * 0.35;
	float hl = smoothstep(0.005, 0.0, length(d - vec2(-0.003, 0.004)));
	return vec2(dr + tr, hl) * step(0.35, n);
}
void fragment() {
	vec2 a = drops(p, TIME) + drops(p * 1.7 + 4.3, TIME * 1.2);
	vec2 s = p * 60.0; vec2 i = floor(s);
	float dot_ = smoothstep(0.32, 0.15, length(fract(s) - 0.5 + (h1(i) - 0.5) * 0.5)) * step(0.72, h1(i + 7.0));
	float w = clamp(a.x + dot_ * 0.35, 0.0, 1.0) * rain;
	vec3 c = mix(vec3(0.10, 0.12, 0.16), vec3(0.55, 0.6, 0.7), clamp(a.y, 0.0, 1.0));
	ALBEDO = c;
	ALPHA = max(w * 0.42, 0.05);
}
