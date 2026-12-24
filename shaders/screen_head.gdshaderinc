// 立體銀幕共用：依左右眼取影片的對應半邊。layout：0 平面、1 左右並排 SBS、2 上下 OU；swap 左右眼對調
uniform int layout = 0;
uniform bool swap_eyes = false;
uniform int force_eye = -1;        // 電腦版沒有左右眼：-1 依頭盔、0 左眼、1 右眼
uniform bool anaglyph = false;     // 電腦版紅藍眼鏡
uniform float gain = 1.0;
uniform float depth = 0.0;         // 立體深度微調（往左右平移畫面，單位：畫面寬）
uniform vec2 aspect_fit = vec2(1.0);
vec2 eye_uv(vec2 uv, int eye) {
	uv.x += depth * (eye == 0 ? 0.5 : -0.5);
	int e = swap_eyes ? 1 - eye : eye;
	if (layout == 1) uv.x = clamp(uv.x, 0.001, 0.999) * 0.5 + float(e) * 0.5;
	else if (layout == 2) uv.y = clamp(uv.y, 0.001, 0.999) * 0.5 + float(e) * 0.5;
	return uv;
}
