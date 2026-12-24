shader_type canvas_item;
// 投放畫面：圓角、玻璃邊緣反光、極淡的斜向反射
uniform vec2 size = vec2(1600.0, 900.0);
uniform float radius = 26.0;
float rr(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
void fragment() {
	vec2 p = (UV - 0.5) * size;
	float d = rr(p, size * 0.5, radius);
	vec4 c = texture(TEXTURE, UV);
	float rim = clamp(1.0 - abs(d + 1.8) / 1.8, 0.0, 1.0) * mix(0.55, 0.12, UV.y);
	float sheen = smoothstep(0.16, 0.0, abs(UV.x * 0.8 + UV.y * 0.5 - 0.22)) * 0.035;
	COLOR = vec4(mix(c.rgb, vec3(1.0), rim) + sheen, clamp(0.5 - d, 0.0, 1.0));
}
