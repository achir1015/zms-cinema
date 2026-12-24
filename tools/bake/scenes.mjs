// 另外八種影廳場景。私人：海景別墅、雪山木屋、太空艙、古典書房；公用：歌劇院、星空露天、太空站、天空之鏡
import { Scene, V, curved, furnish, seating, tiers, TIER, IMAX_SC, lcg } from './geo.mjs';
const k3 = (c, k) => c.map((x) => x * k), WARM = [1, .82, .62], FIRE = [1, .58, .30], TAU = Math.PI * 2;
const vipInfo = (S, sc, room, o = {}) => (S.info = { screen: sc, eye: [0, 1.17, .38], seats: [[0, 1.17, .38]], room, desk: .7205, house: 1.0, ...o }, S);
const imaxInfo = (S, seats, room, o = {}) => { for (const q of curved(...IMAX_SC.c, IMAX_SC.w, IMAX_SC.h, IMAX_SC.R, 10)) S.screenQuad(...q); S.info = { screen: IMAX_SC, eye: seats[34], seats, room, rows: 6, cols: 10, aisles: TIER.aisles, rise: TIER.rise, pitch: TIER.pitch, front: TIER.front, ...o }; return S; };
const HB = 'z-';
// 垂墜布簾：從 a 走到 b（x,z），y0..y1，波浪摺
function drape(S, mat, a, b, y0, y1, amp = .07, folds = 9, seg = 0) {
  const d = V.sub([b[0], 0, b[1]], [a[0], 0, a[1]]), L = V.len(d), t = V.norm(d), n = [-t[2], 0, t[0]];
  S.surf(mat, seg || folds * 10, 14, (s, v) => { const w = Math.sin(s * folds * TAU) * amp * (.65 + .35 * (1 - v)) + Math.sin(s * folds * 2.7 * TAU + 1) * amp * .22, p = V.add([a[0], 0, a[1]], V.mul(t, s * L)); return [p[0] + n[0] * w, y0 + (y1 - y0) * v, p[2] + n[2] * w]; }, { uv: [L * 1.6, y1 - y0] });
  S.surf(mat, seg || folds * 10, 14, (s, v) => { const w = Math.sin(s * folds * TAU) * amp * (.65 + .35 * (1 - v)) + Math.sin(s * folds * 2.7 * TAU + 1) * amp * .22 - .006, p = V.add([a[0], 0, a[1]], V.mul(t, s * L)); return [p[0] + n[0] * w, y0 + (y1 - y0) * v, p[2] + n[2] * w]; }, { uv: [L * 1.6, y1 - y0], flip: true });
}
// 四面都會照亮的小燈泡（六個小面）
function bulb(S, c, r, e, hide = false) { const [x, y, z] = c; for (const [u, v] of [[[1, 0, 0], [0, 1, 0]], [[0, 1, 0], [1, 0, 0]], [[0, 0, 1], [0, 1, 0]], [[0, 1, 0], [0, 0, 1]], [[1, 0, 0], [0, 0, 1]], [[0, 0, 1], [1, 0, 0]]]) { const n = V.norm(V.cross(u, v)); S.light(V.add(V.add(c, V.mul(n, r)), V.add(V.mul(u, -r), V.mul(v, -r))), V.mul(u, 2 * r), V.mul(v, 2 * r), e, hide); } }
const ball = (S, mat, c, r, seg = 20) => S.lathe(mat, c, Array.from({ length: 13 }, (_, i) => { const a = -Math.PI / 2 + Math.PI * i / 12; return [Math.max(0, Math.cos(a) * r), Math.sin(a) * r]; }), seg);
// 一排書
function books(S, x0, x1, y, zb, depth, axis, rng, hm = .29) {
  const M = ['book_a', 'book_b', 'book_c', 'book_d', 'mahogany'];
  for (let t = x0; t < x1 - .02;) {
    if (rng() < .05) { t += .06 + rng() * .12; continue; }
    const w = .018 + rng() * .034, h = hm * (.70 + rng() * .28), d = depth * (.72 + rng() * .2), m = M[Math.floor(rng() * 5)]; if (t + w > x1) break;
    axis(m, t, t + w - .0015, y, y + h, d); t += w;
  }
}

// ---------------------------------------------------------------- 私人二：海景落日別墅
export function villa() {
  const S = new Scene('villa', 34), W = 4.6, H = 3.35, Z0 = -5.6, Z1 = 4.6;
  S.quad('oak', [-W, 0, Z1], [2 * W, 0, 0], [0, 0, Z0 - Z1]); S.box('linen', [-2.6, 0, -2.4], [2.6, .018, 2.5], ['y-'], { d: 30 });
  S.quad('plaster_w', [-W, H, Z0], [2 * W, 0, 0], [0, 0, Z1 - Z0]);
  for (let i = 0; i < 8; i++) { const z = Z0 + .55 + i * 1.3; S.box('oak', [-W, H - .24, z], [W, H, z + .15], ['x-', 'x+', 'y+'], { d: 16 }); S.light([-W + .4, H - .012, z + .20], [2 * W - .8, 0, 0], [0, 0, .035], k3(WARM, i % 2 ? 5 : 0.0001), !(i % 2)); }
  // 前牆：米白灰泥＋銀幕兩側橡木立板
  S.quad('plaster_w', [-W, 0, Z0], [2 * W, 0, 0], [0, H, 0]);
  for (const s of [-1, 1]) for (let i = 0; i < 12; i++) { const x = s * (2.62 + i * .155); S.mbox('oak', [x - .045, .1, Z0], [x + .045, H - .24, Z0 + .06], ['z-', 'y-']); }
  S.box('oak', [-3.4, .16, Z0], [3.4, .42, Z0 + .44], ['z-']); S.light([-3.3, .15, Z0 + .38], [0, 0, -.05], [6.6, 0, 0], k3(WARM, 5));
  // 左牆：灰泥＋三個圓拱壁龕（層架與陶器）
  S.quad('plaster_w', [-W, 0, Z1], [0, 0, Z0 - Z1], [0, H, 0]);
  const rng = lcg(5);
  for (let k = 0; k < 3; k++) {
    const z = -3.4 + k * 3.0; S.box('oak', [-W, .5, z - .75], [-W + .32, .54, z + .75], ['x-']); S.box('oak', [-W, 2.55, z - .75], [-W + .32, 2.59, z + .75], ['x-']);
    for (const e of [-.77, .75]) S.box('oak', [-W, .5, z + e], [-W + .32, 2.59, z + e + .03], ['x-']);
    for (const y of [1.18, 1.86]) S.box('oak', [-W, y, z - .74], [-W + .30, y + .03, z + .74], ['x-']);
    for (const y of [2.545, 1.855, 1.175]) S.light([-W + .28, y, z - .7], [-.03, 0, 0], [0, 0, 1.4].map((x) => -x), k3(WARM, 11));
    for (const y of [.54, 1.21, 1.89]) for (let q = -.5; q < .6; q += .3 + rng() * .16) { const r = .05 + rng() * .06, h = .14 + rng() * .24; S.lathe(rng() < .5 ? 'plaster_w' : rng() < .6 ? 'stone' : 'book_d', [-W + .16, y, z + q], [[0, 0], [r * .55, 0], [r * .8, h * .18], [r, h * .42], [r * .82, h * .68], [r * .38, h * .84], [r * .34, h * .92], [r * .5, h], [r * .42, h], [r * .28, h * .9]], 24); }
  }
  // 右牆：整面落地窗＋亞麻窗簾；夕陽從窗外斜照
  const z0 = -5.0, z1 = 4.1, wt = 3.0;
  S.quad('plaster_w', [W, 0, Z0], [0, 0, z0 - Z0], [0, H, 0]); S.quad('plaster_w', [W, 0, z1], [0, 0, Z1 - z1], [0, H, 0]); S.quad('plaster_w', [W, wt, z0], [0, 0, z1 - z0], [0, H - wt, 0]);
  S.mbox('metal', [W - .02, 0, z0], [W + .1, .05, z1]); for (let i = 0; i <= 3; i++) { const z = z0 + (z1 - z0) * i / 3; S.mbox('metal', [W - .02, 0, z - .025], [W + .07, wt, z + .025]); }
  S.light([W + .4, .05, z0], [0, 0, z1 - z0], [0, wt, 0], [.85, .55, .48], true);
  S.light([W + 9, .6, -7.2], [-1.2, 0, 1.6].map((x) => x), [0, 1.9, 0], k3([1, .62, .36], 80), true);
  drape(S, 'linen', [W - .16, z0 - .05], [W - .16, z0 + .75], .02, H - .26, .06, 6); drape(S, 'linen', [W - .16, z1 - .75], [W - .16, z1 + .05], .02, H - .26, .06, 6);
  // 後牆：石牆＋長沙發＋吊燈
  S.quad('stone', [W, 0, Z1], [-2 * W, 0, 0], [0, H, 0]);
  S.cushion('leather_w', [0, .26, Z1 - .62], [3.6, .30, .95], .06, .01, 12); for (const x of [-1.15, 0, 1.15]) { S.cushion('leather_w', [x, .50, Z1 - .70], [1.12, .20, .80], .08, .03, 10); S.cushion('leather_w', [x, .80, Z1 - .28], [1.10, .52, .24], .09, .04, 10); }
  for (const s of [-1, 1]) S.cushion('leather_w', [s * 1.88, .44, Z1 - .62], [.22, .62, .95], .08, .01, 8);
  for (const x of [-3.2, 3.2]) { S.lathe('metal', [x, 2.02, 3.2], [[.004, 0], [.004, H - 2.26]], 8); ball(S, 'globe', [x, 1.9, 3.2], .14, 28); bulb(S, [x, 1.9, 3.2], .15, k3(WARM, 6), true); }
  return vipInfo(S, furnish(S, { leather: 'leather_w', wood: 'oak' }), [[-W, 0, Z0], [W, H, Z1]], { sky: ['sea', 0, 1.0], sound: 'waves', bulbs: [[-3.2, 1.9, 3.2, .145], [3.2, 1.9, 3.2, .145]] });
}

// ---------------------------------------------------------------- 私人三：極光雪山木屋
export function cabin() {
  const S = new Scene('cabin', 30), W = 4.6, H = 2.75, Z0 = -5.6, Z1 = 4.6, top = 4.5;
  S.quad('walnut', [-W, 0, Z1], [2 * W, 0, 0], [0, 0, Z0 - Z1]); S.box('linen', [-2.4, 0, -2.2], [2.4, .018, 2.2], ['y-'], { d: 30 });
  // 斜屋頂（脊線沿 z）＋木樑
  S.quad('oak', [-W, H, Z0], [W, top - H, 0], [0, 0, Z1 - Z0]); S.quad('oak', [0, top, Z0], [W, H - top, 0], [0, 0, Z1 - Z0]);
  const beam = (a, b, r) => { const n = 14; S.tube('log', Array.from({ length: n + 1 }, (_, i) => V.add(a, V.mul(V.sub(b, a), i / n))), r, 14); };
  beam([0, top - .16, Z0], [0, top - .16, Z1], .15);
  for (let i = 0; i < 5; i++) { const z = Z0 + .5 + i * 2.35; if (i) beam([-W, H + .04, z], [W, H + .04, z], .115); beam([-W, H - .02, z], [0, top - .14, z], .085); beam([W, H - .02, z], [0, top - .14, z], .085); if (i) beam([0, H + .04, z], [0, top - .2, z], .08); }
  // 原木牆：一根一根堆疊的圓木（右牆留大窗）
  const r = .145, n = Math.ceil(H / (r * 1.86)); const wz0 = -4.3, wz1 = 3.3, wt = 2.45, wb = .30;
  for (let i = 0; i < n; i++) {
    const y = r * .9 + i * r * 1.86, ph = i * 1.7, line = (a, b, m) => S.tube('log', Array.from({ length: m + 1 }, (_, q) => { const p = V.add(a, V.mul(V.sub(b, a), q / m)); return [p[0], p[1] + Math.sin(q * .9 + ph) * .004, p[2]]; }), r * (1 + Math.sin(ph) * .03), 16);
    line([-W, y, Z0], [-W, y, Z1], 26); line([-W, y, Z1], [W, y, Z1], 24); line([-W, y, Z0], [W, y, Z0], 24);
    if (y + r * .4 < wb || y - r * .4 > wt) line([W, y, Z0], [W, y, Z1], 26); else { line([W, y, Z0], [W, y, wz0], 5); line([W, y, wz1], [W, y, Z1], 5); }
  }
  for (const s of [Z0, Z1]) S.surf('oak', 36, 8, (a, t) => { const x = -W + 2 * W * a, h = top - (top - H) * Math.abs(x) / W; return [x, H - .1 + (h - H + .1) * t, s - Math.sign(s) * .02]; }, { flip: s > 0, uv: [9, 1.8] });
  // 窗框
  for (const y of [wb, 1.45, wt]) S.mbox('oak', [W - .1, y - .045, wz0], [W + .08, y + .045, wz1]); for (let i = 0; i <= 4; i++) { const z = wz0 + (wz1 - wz0) * i / 4; S.mbox('oak', [W - .1, wb, z - .045], [W + .08, wt, z + .045]); }
  S.mbox('oak', [W - .26, wb - .06, wz0 - .1], [W, wb, wz1 + .1]);
  S.light([W + .5, wb, wz0], [0, 0, wz1 - wz0], [0, wt - wb, 0], [.24, .42, .44], true);
  // 石砌壁爐（左牆）
  const fz = -1.9; const st = (a, b, sk) => S.box('stone', a, b, sk, { d: 34 });
  st([-W, 0, fz - 1.05], [-W + .85, 2.0, fz - .52], ['x-', 'y-']); st([-W, 0, fz + .52], [-W + .85, 2.0, fz + 1.05], ['x-', 'y-']); st([-W, 1.02, fz - .52], [-W + .85, 2.0, fz + .52], ['x-', 'z-', 'z+']); st([-W, 2.0, fz - .7], [-W + .66, 4.0, fz + .7], ['x-']); st([-W, 0, fz - 1.25], [-W + 1.25, .12, fz + 1.25], ['x-', 'y-']);
  S.box('log', [-W, 1.42, fz - 1.15], [-W + 1.0, 1.56, fz + 1.15], ['x-'], { d: 24 }); S.quad('soot', [-W + .2, .12, fz + .52], [0, 0, -1.04], [0, .9, 0]);
  for (const [y, z, a] of [[.20, -.16, .1], [.20, .16, -.1], [.33, 0, .3]]) S.tube('mahogany', [0, .25, .5, .75, 1].map((t) => [-W + .50 + (t - .5) * a, y, fz + z * .6 + (t - .5) * .62]), .062, 12);
  S.light([-W + .62, .22, fz + .36], [0, 0, -.72], [0, .55, 0], k3(FIRE, 27), true); S.light([-W + .5, .85, fz + .3], [0, 0, -.6], [.2, 0, 0], k3(FIRE, 12), true);
  // 提燈、鹿角架旁的柴堆與長凳
  const lant = [[-W + .5, 1.60, fz - .85], [3.7, .02, -4.7], [-3.7, .02, -4.7], [3.5, .02, 3.9]];
  for (const [x, y, z] of lant) { S.lathe('metal', [x, y, z], [[0, 0], [.09, 0], [.09, .03], [.07, .04], [.07, .045]], 20); S.lathe('metal', [x, y + .24, z], [[.075, 0], [.095, .005], [.05, .07], [.02, .10], [0, .10]], 20); for (let i = 0; i < 4; i++) S.tube('metal', [[x + Math.cos(i * TAU / 4) * .07, y + .04, z + Math.sin(i * TAU / 4) * .07], [x + Math.cos(i * TAU / 4) * .07, y + .25, z + Math.sin(i * TAU / 4) * .07]], .005, 6); bulb(S, [x, y + .13, z], .035, k3([1, .72, .45], 75)); }
  const rng = lcg(9); for (let i = 0; i < 26; i++) { const a = i % 7, b = Math.floor(i / 7); S.tube('log', [[-W + .22, .09 + b * .155, fz + 1.5 + a * .17 + (b % 2) * .08], [-W + .68, .09 + b * .155, fz + 1.5 + a * .17 + (b % 2) * .08]], .07 + rng() * .012, 12); }
  S.box('oak', [-2.9, .18, Z0 + .14], [2.9, .40, Z0 + .52], ['z-']); S.light([-2.8, .42, Z0 + .2], [5.6, 0, 0], [0, 0, -.03], k3(WARM, 5));
  return vipInfo(S, furnish(S, { wood: 'oak' }), [[-W, 0, Z0], [W, top, Z1]], { sky: ['snow', 0, 1.0], fire: [-W + .52, .16, fz, .78, .62], sound: 'fire' });
}

// ---------------------------------------------------------------- 私人四：軌道太空艙
export function capsule() {
  const S = new Scene('capsule', 34), W = 4.0, H = 3.3, Z0 = -5.6, Z1 = 4.4, c = .85;
  S.quad('panel_d', [-W + c, 0, Z1], [2 * (W - c), 0, 0], [0, 0, Z0 - Z1]); S.box('carpet_g', [-2.3, 0, -2.3], [2.3, .018, 2.3], ['y-'], { d: 30 });
  S.quad('panel', [-W + c, H, Z0], [2 * (W - c), 0, 0], [0, 0, Z1 - Z0]);
  const L = Z1 - Z0;
  S.quad('panel', [-W, c, Z1], [0, 0, -L], [0, H - 2 * c, 0]);                                    // 左直牆
  S.quad('panel_d', [-W, c, Z0], [0, 0, L], [c, -c, 0]); S.quad('panel_d', [W, c, Z1], [0, 0, -L], [-c, -c, 0]);   // 下斜牆
  S.quad('panel', [-W, H - c, Z1], [0, 0, -L], [c, c, 0]); S.quad('panel', [W, H - c, Z0], [0, 0, L], [-c, c, 0]);
  // 環形骨架與接縫
  const oct = [[-W + c, 0], [-W, c], [-W, H - c], [-W + c, H], [W - c, H], [W, H - c], [W, c], [W - c, 0]];
  for (let i = 0; i <= 5; i++) { const z = Z0 + L * i / 5, w = .11; for (let q = 0; q < 7; q++) { const a = oct[q], b = oct[q + 1], d = [b[0] - a[0], b[1] - a[1]], l = Math.hypot(...d), nx = d[1] / l, ny = -d[0] / l, th = .10; S.surf('panel', 6, 5, (s, t) => { const x = a[0] + d[0] * s, y = a[1] + d[1] * s, e = [[0, -w], [th, -w * .8], [th, -w * .3], [th, w * .3], [th, w * .8], [0, w]][Math.round(t * 5)]; return [x + nx * e[0], y + ny * e[0], Math.min(Z1, Math.max(Z0, z + e[1]))]; }, { uv: [l, .3] }); } }
  // 側牆設備面板、扶手、螢幕燈
  const rng = lcg(21);
  for (let i = 0; i < 5; i++) for (let q = 0; q < 3; q++) { const z = Z0 + L * i / 5 + .22 + q * .56, y = c + .06; for (let y1 = y; y1 < H - c - .1;) { const h = [.28, .42, .56][Math.floor(rng() * 3)], yy = Math.min(H - c - .05, y1 + h); if (yy - y1 > .12) S.cushion(rng() < .72 ? 'panel' : 'panel_d', [-W + .025, (y1 + yy) / 2, z + .25], [.06, yy - y1 - .02, .52], .012, 0, 4); if (rng() < .3) S.light([-W + .06, yy - .07, z + .44], [0, 0, -.10], [0, .012, 0], rng() < .5 ? [2, 5, 9] : [3, 9, 5]); y1 = yy; } }
  for (const y of [1.0, 2.36]) S.tube('metal', Array.from({ length: 21 }, (_, i) => [-W + .16, y, Z0 + .4 + (L - .8) * i / 20]), .016, 10);
  // 燈條：天花板兩道冷白、地板邊緣淡藍
  for (const s of [-1, 1]) { S.light([s * 1.75 - .07, H - .004, Z0 + .3], [.14, 0, 0], [0, 0, L - .6], [8, 7.8, 7.4]); S.light(s < 0 ? [-W + c - .10, .11, Z1 - .2] : [W - c + .13, .14, Z0 + .2], s < 0 ? [0, 0, -L + .4] : [0, 0, L - .4], s < 0 ? [-.03, .03, 0] : [-.03, -.03, 0].map((x) => -x), [1.6, 2.6, 3.8]); }
  // 右牆：三扇大觀景窗
  const wy0 = c + .05, wy1 = H - c + .02; const win = [0, 1, 2, 3, 4].map((i) => [Z0 + .25 + i * 2, Z0 + 1.75 + i * 2]);
  let pz = Z0; for (const [a, b] of [...win, [Z1, Z1]]) { S.quad('panel', [W, c, pz], [0, 0, a - pz], [0, H - 2 * c, 0]); pz = b; }
  for (const [a, b] of win) { S.quad('panel', [W, c, a], [0, 0, b - a], [0, .05, 0]); const m = 10, fr = []; for (let i = 0; i < 4 * m; i++) { const t = i / (4 * m) * TAU, e = 5, cx = Math.sign(Math.cos(t)) * Math.abs(Math.cos(t)) ** (2 / e), cy = Math.sign(Math.sin(t)) * Math.abs(Math.sin(t)) ** (2 / e); fr.push([W - .02, (wy0 + wy1) / 2 + cy * (wy1 - wy0) / 2, (a + b) / 2 + cx * (b - a) / 2]); } fr.push(fr[0]); S.tube('panel_d', fr, .06, 12); S.light([W + .35, wy0, a], [0, 0, b - a], [0, wy1 - wy0, 0], [.55, .66, .82], true); }
  // 前艙壁與後艙門
  const wall = (z, n, m) => S.quad(m, n > 0 ? [-W, 0, z] : [W, 0, z], [2 * W * n, 0, 0], [0, H, 0]);
  wall(Z0, 1, 'fabric_dark'); wall(Z1, -1, 'panel'); S.box('panel_d', [-2.8, .1, Z0], [2.8, .38, Z0 + .4], ['z-']); S.light([-2.7, .40, Z0 + .2], [5.4, 0, 0], [0, 0, -.03], [1.6, 2.8, 4.2]);
  const door = Array.from({ length: 49 }, (_, i) => [Math.cos(i / 48 * TAU) * 1.02, 1.42 + Math.sin(i / 48 * TAU) * 1.02, Z1 - .05]); S.tube('metal', door, .085, 14); S.surf('panel_d', 48, 6, (s, t) => [Math.cos(s * TAU) * t * 1.0, 1.42 + Math.sin(s * TAU) * t * 1.0, Z1 - .04 - .10 * (1 - t * t)], { wrapU: true, uv: [3, 1] }); S.tube('metal', Array.from({ length: 33 }, (_, i) => [Math.cos(i / 32 * TAU) * .26, 1.42 + Math.sin(i / 32 * TAU) * .26, Z1 - .24]), .022, 10); for (let i = 0; i < 3; i++) S.tube('metal', [[0, 1.42, Z1 - .2], [Math.cos(i * TAU / 3) * .26, 1.42 + Math.sin(i * TAU / 3) * .26, Z1 - .24]], .016, 8);
  return vipInfo(S, furnish(S, { leather: 'leather_w', wood: 'panel', metal: 'metal' }), [[-W, 0, Z0], [W, H, Z1]], { sky: ['earth', 0, 1.0], sound: 'hum' });
}

// ---------------------------------------------------------------- 私人五：古典爐火書房
export function study() {
  const S = new Scene('study', 32), W = 4.6, H = 3.7, Z0 = -5.6, Z1 = 4.6, rng = lcg(33);
  S.quad('walnut', [-W, 0, Z1], [2 * W, 0, 0], [0, 0, Z0 - Z1]); S.box('carpet_red', [-2.9, 0, -2.7], [2.9, .018, 2.9], ['y-'], { d: 30 }); S.box('gold', [-2.7, .0, -2.5], [2.7, .0195, -2.44], ['y-', 'x-', 'x+', 'z-', 'z+']); S.box('gold', [-2.7, .0, 2.64], [2.7, .0195, 2.70], ['y-', 'x-', 'x+', 'z-', 'z+']); for (const s of [-1, 1]) S.box('gold', [s * 2.67 - .03, 0, -2.5], [s * 2.67 + .03, .0195, 2.7], ['y-', 'x-', 'x+', 'z-', 'z+']);
  // 藻井天花
  S.quad('plaster_w', [-W, H, Z0], [2 * W, 0, 0], [0, 0, Z1 - Z0]);
  for (let i = 0; i <= 6; i++) { const x = -W + i * 2 * W / 6; S.box('mahogany', [Math.max(-W, x - .09), H - .20, Z0], [Math.min(W, x + .09), H, Z1], ['y+', 'z-', 'z+'], { d: 14 }); } for (let i = 0; i <= 7; i++) { const z = Z0 + i * (Z1 - Z0) / 7; S.box('mahogany', [-W, H - .19, Math.max(Z0, z - .08)], [W, H, Math.min(Z1, z + .08)], ['y+', 'x-', 'x+'], { d: 14 }); }
  // 前牆：桃花心木護牆板＋酒紅布面
  S.quad('velvet', [-W, 0, Z0], [2 * W, 0, 0], [0, H, 0]); S.box('mahogany', [-3.3, 0, Z0], [3.3, .42, Z0 + .45], ['z-', 'y-']);
  for (const s of [-1, 1]) { S.lathe('mahogany', [s * 3.0, .42, Z0 + .22], [[.17, 0], [.17, .08], [.13, .10], [.12, .16], [.115, 2.5], [.13, 2.56], [.17, 2.6], [.18, 2.72], [0, 2.72]], 28); S.light([s * 3.0 - .05, 3.16, Z0 + .3], [.1, 0, 0], [0, 0, -.1], k3(WARM, 60)); }
  // 書牆（左右各兩面＋後牆）
  const gapZ = [[-5.2, -2.95], [1.05, 4.3]];
  for (const s of [-1, 1]) {
    S.quad('mahogany', s < 0 ? [-W, 0, Z1] : [W, 0, Z0], [0, 0, s < 0 ? Z0 - Z1 : Z1 - Z0], [0, H, 0]);
    for (const [a, b] of s < 0 ? [[-5.2, 4.3]] : gapZ) {
      const m = Math.round((b - a) / 1.08), w = (b - a) / m, X = (d) => s * (W - d), bx = (mat, d0, d1, y0, y1, z0, z1) => S.mbox(mat, [Math.min(X(d0), X(d1)), y0, z0], [Math.max(X(d0), X(d1)), y1, z1], [s < 0 ? 'x-' : 'x+']);
      for (let i = 0; i <= m; i++) bx('mahogany', 0, .36, 0, 3.32, a + i * w - .03, a + i * w + .03);
      bx('mahogany', 0, .44, 0, .72, a, b); bx('mahogany', 0, .46, .72, .76, a - .04, b + .04); bx('mahogany', 0, .44, 3.32, 3.5, a - .05, b + .05); for (let i = 0; i < m; i++) { S.cushion('mahogany', [X(.445), .37, a + (i + .5) * w], [.025, .52, w - .16], .01, .004, 4); ball(S, 'brass', [X(.475), .40, a + (i + .5) * w + w * .36], .014, 10); }
      for (const y of [1.18, 1.61, 2.04, 2.47, 2.90]) bx('mahogany', 0, .34, y, y + .028, a, b);
      for (const y of [.76, 1.208, 1.638, 2.068, 2.498, 2.928]) for (let i = 0; i < m; i++) { const z0 = a + i * w + .035, z1 = a + (i + 1) * w - .035; if (rng() < .08) { S.lathe('brass', [X(.18), y, (z0 + z1) / 2], [[0, 0], [.06, 0], [.05, .02], [.02, .05], [.05, .11], [.06, .16], [.03, .22], [.04, .25], [0, .25]], 20); continue; } books(S, z0, z1, y, 0, .26, (mt, p, q, y0, y1, d) => bx(mt, .03, .03 + d, y0, y1, p, q), rng, .36); }
      S.light(s < 0 ? [X(.40), 3.315, b - .1] : [X(.40), 3.315, a + .1], [0, 0, s < 0 ? a - b + .2 : b - a - .2], [s < 0 ? -.03 : .03, 0, 0], k3(WARM, 8));
    }
  }
  // 右牆中央：大理石壁爐
  const fz = -.95; S.box('marble', [W - .42, 0, fz - 1.15], [W, 1.18, fz - .60], ['x+', 'y-']); S.box('marble', [W - .42, 0, fz + .60], [W, 1.18, fz + 1.15], ['x+', 'y-']); S.box('marble', [W - .42, .92, fz - .60], [W, 1.18, fz + .60], ['x+', 'z-', 'z+']); S.box('marble', [W - .56, 1.18, fz - 1.3], [W, 1.25, fz + 1.3], ['x+']); S.box('pavers', [W - 1.15, 0, fz - 1.3], [W, .05, fz + 1.3], ['x+', 'y-']); S.quad('soot', [W - .06, .05, fz - .6], [0, 0, 1.2], [0, .87, 0]);
  for (const s of [-1, 1]) S.lathe('marble', [W - .47, .06, fz + s * .87], [[.10, 0], [.10, .05], [.07, .07], [.062, .98], [.09, 1.02], [.10, 1.10], [0, 1.10]], 28);
  for (const [y, z, a] of [[.13, -.13, .1], [.13, .13, -.1], [.25, 0, .25]]) S.tube('log', [0, .25, .5, .75, 1].map((t) => [W - .26 + (t - .5) * a * .5, y, fz + z * .5 + (t - .5) * .6]), .058, 12);
  S.light([W - .40, .14, fz - .4], [0, 0, .8], [0, .55, 0], k3(FIRE, 24), true); S.light([W - .5, .12, fz - .4], [0, 0, .8], [.2, 0, 0], k3(FIRE, 8), true);
  // 壁爐上：金框鏡、燭台
  { const y0 = 1.52, y1 = 2.80, z0 = fz - .96, z1 = fz + .96; S.surf('painting', 24, 16, (a, t) => [W - .05, y1 - (y1 - y0) * t, z0 + (z1 - z0) * a], { flip: true });
    for (const [d, t] of [[.10, .09], [.045, .13]]) { S.mbox('gold', [W - t, y0 - d, z0 - d], [W, y0 - d + .055, z1 + d], ['x+']); S.mbox('gold', [W - t, y1 + d - .055, z0 - d], [W, y1 + d, z1 + d], ['x+']); S.mbox('gold', [W - t, y0 - d, z0 - d], [W, y1 + d, z0 - d + .055], ['x+']); S.mbox('gold', [W - t, y0 - d, z1 + d - .055], [W, y1 + d, z1 + d], ['x+']); } }
  S.light([-W + 1, 2.6, Z1 - 1], [0, 0, -7.6], [7.2, 0, 0], k3(WARM, .30), true);
  const cand = []; for (const z of [-.95, -.7, .7, .95]) { S.lathe('brass', [W - .30, 1.25, fz + z], [[0, 0], [.055, 0], [.05, .012], [.014, .03], [.012, .15], [.026, .17], [.026, .18], [0, .18]], 20); S.lathe('paper', [W - .30, 1.43, fz + z], [[.0115, 0], [.0115, .15], [0, .152]], 12); bulb(S, [W - .30, 1.61, fz + z], .012, k3([1, .72, .45], 190), true); cand.push([W - .30, 1.585, fz + z]); }
  // 後牆：書架式護牆＋水晶吊燈
  S.quad('mahogany', [W, 0, Z1], [-2 * W, 0, 0], [0, H, 0]); for (let i = 0; i < 7; i++) S.cushion('mahogany', [-3.9 + i * 1.3, 1.95, Z1 - .02], [1.08, 2.6, .05], .02, .006, 6);
  S.lathe('gold', [0, 2.78, 1.9], [[0, 0], [.05, .02], [.03, .08], [.075, .16], [.03, .26], [.02, .74], [.05, .92]], 24); const bl = [];
  for (let i = 0; i < 8; i++) { const a = i * TAU / 8, c = Math.cos(a), s = Math.sin(a); S.tube('gold', Array.from({ length: 12 }, (_, q) => { const t = q / 11; return [c * (.05 + t * .42), 2.92 - Math.sin(t * Math.PI) * .13 + t * .04, 1.9 + s * (.05 + t * .42)]; }), .011, 8); S.lathe('paper', [c * .47, 2.97, 1.9 + s * .47], [[.013, 0], [.013, .10], [0, .10]], 10); bulb(S, [c * .47, 3.11, 1.9 + s * .47], .02, k3(WARM, 32), true); bl.push([c * .47, 3.11, 1.9 + s * .47, .028]); }
  return vipInfo(S, furnish(S, { wood: 'mahogany', metal: 'brass' }), [[-W, 0, Z0], [W, H, Z1]], { fire: [W - .26, .08, fz, .72, .60], candles: cand, bulbs: bl, sound: 'fire' });
}

// ================================================================ 公用二：皇家歌劇院
export function opera() {
  const S = new Scene('opera', 9), W = 13.5, H = 15.5, Z0 = -17.4, Z1 = 9.6;
  S.quad('carpet_red', [-W, 0, TIER.front - .8], [2 * W, 0, 0], [0, 0, Z0 - TIER.front + .8]); tiers(S, { W, Z1, mat: 'carpet_red', edge: 'brass' });
  S.quad('plaster_w', [-W, H, Z0], [2 * W, 0, 0], [0, 0, Z1 - Z0]); S.quad('velvet', [-W, 0, Z0], [2 * W, 0, 0], [0, H, 0]); S.quad('plaster_w', [W, 0, Z1], [-2 * W, 0, 0], [0, H, 0]);
  for (let i = 0; i < 7; i++) for (const [y0, y1] of [[6.3, 9.4], [9.8, 13.6]]) { const x = -11.4 + i * 3.8, w = 1.55, z = Z1 - .03, q = [[x - w, y0], [x + w, y0], [x + w, y1], [x - w, y1]]; for (let k = 0; k < 4; k++) { const a = q[k], b = q[(k + 1) % 4]; S.tube('gold', [0, .5, 1].map((t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, z]), .05, 8); } S.cushion('velvet', [x, (y0 + y1) / 2, z], [w * 1.8, y1 - y0 - .3, .06], .02, .01, 6); }
  S.light([-11, 10.5, Z1 - 1.5], [0, 0, -24], [22, 0, 0], k3(WARM, .10), true);
  // 天花：金色同心圓飾、肋條
  for (const [r, w] of [[8.8, .28], [6.2, .2], [3.2, .24]]) S.tube('gold', Array.from({ length: 73 }, (_, i) => [Math.cos(i / 72 * TAU) * r, H - .06, -3.4 + Math.sin(i / 72 * TAU) * r]), w, 10); for (let i = 0; i < 24; i++) { const a = i / 24 * TAU; S.tube('gold', [3.3, 4.7, 6.1].map((r) => [Math.cos(a) * r, H - .04, -3.4 + Math.sin(a) * r]), .06, 6); }
  for (const z of [Z0, Z1]) S.box('gold', [-W, H - .7, z === Z0 ? z : z - .6], [W, H - .25, z === Z0 ? z + .6 : z], ['x-', 'x+']);
  // 鏡框式舞台：金色拱框＋酒紅布幕
  for (const s of [-1, 1]) { S.lathe('marble', [s * 11.5, 0, Z0 + 2.1], [[.62, 0], [.62, .5], [.5, .6], [.46, 1.0], [.40, 10.9], [.46, 11.0]], 36); S.lathe('gold', [s * 11.5, 11.0, Z0 + 2.1], [[.42, 0], [.5, .1], [.46, .2], [.62, .7], [.80, .95], [.80, 1.25], [0, 1.25]], 36); S.lathe('gold', [s * 11.5, .5, Z0 + 2.1], [[.55, 0], [.62, .06], [.62, .18], [.50, .26]], 36); drape(S, 'velvet', [s * 10.35 - (s < 0 ? 1.25 : 0), Z0 + 1.6], [s * 10.35 + (s > 0 ? 1.25 : 0), Z0 + 1.6], .9, 13.3, .16, 6); }
  S.box('gold', [-12.4, 12.25, Z0 + 1.3], [12.4, 12.75, Z0 + 2.9], ['z-']); S.box('plaster_w', [-W, 12.75, Z0 + 1.5], [W, H, Z0 + 2.6], ['z-', 'y+']); S.box('gold', [-12.6, 13.0, Z0 + 2.55], [12.6, 13.12, Z0 + 2.75], ['z-']); drape(S, 'velvet', [-10.9, Z0 + 1.75], [10.9, Z0 + 1.75], 12.85, 13.6, .12, 40, 400); S.box('mahogany', [-12, 0, Z0], [12, .9, Z0 + 3.2], ['y-', 'z-']); S.light([-11, .93, Z0 + 1.9], [22, 0, 0], [0, 0, -.06], k3(WARM, 12), true);
  // 側牆：兩層包廂＋大理石柱
  const bl = [];
  for (const s of [-1, 1]) {
    S.quad('plaster_w', s < 0 ? [-W, 0, Z1] : [W, 0, Z0], [0, 0, s < 0 ? Z0 - Z1 : Z1 - Z0], [0, H, 0]); const n = 6, dz = 3.6, zs = -13.2;
    for (let i = 0; i <= n; i++) { const z = zs + i * dz, x = s * (W - .5); S.lathe('marble', [x, 0, z], [[.42, 0], [.42, .5], [.33, .6], [.30, 12.0]], 26); S.lathe('gold', [x, 12.0, z], [[.31, 0], [.36, .08], [.33, .16], [.5, .55], [.62, .7], [.62, .9], [0, .9]], 26); }
    S.box('gold', s < 0 ? [-W, 12.9, Z0] : [W - 1.15, 12.9, Z0], s < 0 ? [-W + 1.15, 13.3, Z1] : [W, 13.3, Z1], [s < 0 ? 'x-' : 'x+']); S.light(s < 0 ? [-W + 1.0, 13.33, Z0 + .3] : [W - 1.05, 13.33, Z1 - .3], [0, 0, s < 0 ? Z1 - Z0 - .6 : Z0 - Z1 + .6], [s < 0 ? .06 : -.06, 0, 0], k3(WARM, 13));
    for (let i = 0; i < n; i++) for (const y of [4.7, 8.5]) {
      const zc = zs + (i + .5) * dz, hw = dz / 2 - .36, bow = (t) => .95 + .75 * Math.sin(t * Math.PI), X = (d) => s * (W - d), fl = s > 0;
      S.surf('mahogany', 14, 1, (a, t) => [X(bow(a) * t), y, zc - hw + 2 * hw * a], { flip: !fl, uv: [3, 1] }); S.surf('plaster_w', 14, 1, (a, t) => [X(bow(a) * t), y - .22, zc - hw + 2 * hw * a], { flip: fl, uv: [3, 1] });
      S.surf('plaster_w', 24, 4, (a, t) => [X(bow(a) + Math.sin(t * Math.PI) * .07), y - .22 + t * 1.12, zc - hw + 2 * hw * a], { flip: !fl, uv: [3, 1] }); for (const q of [-.2, .05, .72, .92]) S.tube('gold', Array.from({ length: 19 }, (_, k) => [X(bow(k / 18) + (q > .8 ? .02 : .075)), y + q, zc - hw + 2 * hw * k / 18]), q > .8 ? .05 : .032, 10);
      for (let k = 1; k < 6; k++) S.cushion('gold', [X(bow(k / 6) + .09), y + .39, zc - hw + 2 * hw * k / 6], [.05, .34, .22], .02, .02, 4);
      drape(S, 'velvet', s < 0 ? [X(.35), zc - hw + .5] : [X(.35), zc - hw], s < 0 ? [X(.35), zc - hw] : [X(.35), zc - hw + .5], y, y + 3.0, .06, 4); drape(S, 'velvet', s < 0 ? [X(.35), zc + hw] : [X(.35), zc + hw - .5], s < 0 ? [X(.35), zc + hw - .5] : [X(.35), zc + hw], y, y + 3.0, .06, 4);
      S.light([X(.3) - .1, y + 2.9, zc - .1], [.2, 0, 0], [0, 0, .2], k3(WARM, 34)); if (i > 0) { const p = [X(1.95), y + .25, zc]; S.tube('gold', [[X(1.70), y + .1, zc], [X(1.9), y + .05, zc], [X(1.95), y + .17, zc]], .02, 8); bulb(S, p, .085, k3(WARM, 26), true); bl.push([...p, .10]); }
    }
    S.box('mahogany', s < 0 ? [-W, 0, Z0] : [W - .15, 0, Z0], s < 0 ? [-W + .15, 3.4 * .4, Z1] : [W, 3.4 * .4, Z1], ['y-', s < 0 ? 'x-' : 'x+']);
  }
  // 水晶大吊燈
  const cx = 0, cy = 11.9, cz = -3.4; S.lathe('gold', [cx, cy, cz], [[0, -.5], [.10, -.45], [.05, -.3], [.22, -.05], [.08, .2], [.05, 1.4], [.16, 1.6], [.03, 1.8], [.03, 3.5]], 24);
  for (const [r, y, n] of [[1.75, 0, 18], [1.15, .75, 12], [.6, 1.4, 8]]) { S.tube('gold', Array.from({ length: 49 }, (_, i) => [cx + Math.cos(i / 48 * TAU) * r, cy + y, cz + Math.sin(i / 48 * TAU) * r]), .045, 8); for (let i = 0; i < n; i++) { const a = i / n * TAU, p = [cx + Math.cos(a) * r, cy + y + .2, cz + Math.sin(a) * r]; S.lathe('paper', [p[0], cy + y + .03, p[2]], [[.028, 0], [.028, .11], [0, .11]], 8); bulb(S, p, .055, k3(WARM, 75), true); bl.push([...p, .062]); for (const d of [.10, .19, .28]) S.lathe('crystal', [p[0], cy + y - d, p[2]], [[0, -.045], [.024, 0], [0, .035]], 6); } }
  for (const s of [-1, 1]) S.box('mahogany', [s * 10.6 - .8, 5 * TIER.rise, Z1 - .1], [s * 10.6 + .8, 5 * TIER.rise + 2.3, Z1], ['z+', 'y-']);
  return imaxInfo(S, seating(S, { leather: 'leather_red' }), [[-W, 0, Z0], [W, H, Z1]], { bulbs: bl, exits: [[-10.6, 5 * TIER.rise + 2.55, Z1 - .12], [10.6, 5 * TIER.rise + 2.55, Z1 - .12]] });
}

// 露天銀幕的桁架與背板
function truss(S, y0) {
  const z = IMAX_SC.c[2] - .55, tb = (a, b, r = .055) => S.tube('metal', [0, .25, .5, .75, 1].map((t) => V.add(a, V.mul(V.sub(b, a), t))), r, 8);
  for (const s of [-1, 1]) { const x = s * 11.2, c = [[x - .35, z], [x + .35, z], [x + .35, z - .7], [x - .35, z - .7]]; for (const [a, b] of c) tb([a, y0, b], [a, 13.7, b], .06); for (let i = 0; i < 13; i++) { const y = y0 + (13.7 - y0) * i / 13, y1 = y0 + (13.7 - y0) * (i + 1) / 13; for (let q = 0; q < 4; q++) { const a = c[q], b = c[(q + 1) % 4]; tb([a[0], i % 2 ? y : y1, a[1]], [b[0], i % 2 ? y1 : y, b[1]], .025); } } S.box('panel_d', [x - .8, y0, z - 1.1], [x + .8, y0 + .5, z + .4], ['y-']); }
  for (const y of [13.15, 13.7]) for (const zz of [z, z - .7]) tb([-11.5, y, zz], [11.5, y, zz], .06); for (let i = 0; i < 26; i++) { const x = -11.5 + i * .885; tb([x, i % 2 ? 13.15 : 13.7, z], [x + .885, i % 2 ? 13.7 : 13.15, z], .025); }
  S.quad('fabric_dark', [11, 1.6, z - .1], [-22, 0, 0], [0, 11.6, 0]); S.quad('fabric_dark', [-11, 1.6, z - .06], [22, 0, 0], [0, 11.6, 0]);
}

// ---------------------------------------------------------------- 公用三：銀河露天劇場（岩壁間的石階）
export function starry() {
  const S = new Scene('starry', 7), W = 11, Z1 = 9.4, rng = lcg(77);
  S.quad('pavers', [-15, 0, TIER.front - .8], [30, 0, 0], [0, 0, -19]); S.quad('stone', [-30, -.03, 30], [60, 0, 0], [0, 0, -60], { d: 2 }); tiers(S, { W, Z1, mat: 'pavers', edge: 'stone', riser: 'stone' });
  for (const s of [-1, 1]) for (let r = 0; r < 6; r++) { const z0 = TIER.front - .8 + r * TIER.pitch, z1 = r === 5 ? Z1 : z0 + TIER.pitch, y = r * TIER.rise; S.box('stone', s < 0 ? [-W - .7, 0, z0] : [W, 0, z0], s < 0 ? [-W, y + .62, z1] : [W + .7, y + .62, z1], ['y-']); }
  S.box('stone', [-W - .7, 0, Z1], [W + .7, 5 * TIER.rise + 1.0, Z1 + .7], ['y-']);
  // 岩壁：左右與後方環抱的山岩
  const ns = (x, y, z) => { let v = 0, a = 1, f = .35; for (let i = 0; i < 6; i++) { v += a * (1 - 2 * Math.abs(Math.sin(x * f + 1.7 * i + Math.sin(z * f * 1.3 + i)) * Math.cos(z * f * .9 + y * f * 1.1 + i * 2.1))); a *= .52; f *= 2.05; } return v; };
  const rock = (f, nu, nv) => S.surf('stone', nu, nv, f, { uv: [90, 18], flip: true });
  rock((s, t) => { const a = Math.PI * (.80 - 1.60 * s) + Math.PI / 2, h = 3.5 + 3.8 * Math.abs(Math.sin(a * 1.7 + 1)) + 1.8 * Math.sin(a * 5), y = h * Math.sin(t * Math.PI / 2) ** .8, R = 16.2 + (1 - Math.cos(t * Math.PI / 2)) * 8, k = 1 + (t ? .55 : .3); const n = ns(Math.cos(a) * R, y * 1.4, Math.sin(a) * R) * k; return [Math.cos(a) * (R + n), y + (t ? n * .5 : -.2), 1.0 + Math.sin(a) * (R + n)]; }, 190, 26);
  // 火盆與地燈
  const fires = []; for (const s of [-1, 1]) for (const z of [-7.5, -3.2]) { const x = s * 12.3; S.lathe('stone', [x, 0, z], [[.42, 0], [.42, .12], [.22, .2], [.17, .75], [.26, .86]], 24); S.lathe('metal', [x, .84, z], [[.10, 0], [.34, .08], [.44, .24], [.40, .24], [.30, .12], [0, .10]], 28); bulb(S, [x, 1.32, z], .16, k3(FIRE, 95), true); fires.push([x, 1.0, z, .62, .75]); }
  const bl = []; for (const s of [-1, 1]) for (let r = 0; r < 6; r += 1) { const z = TIER.front + r * TIER.pitch, p = [s * (W + .35), r * TIER.rise + .85, z]; S.lathe('metal', [p[0], p[1] - .23, z], [[.09, 0], [.09, .03], [.03, .05], [.03, .12], [.10, .14]], 16); bulb(S, p, .075, k3(WARM, 26), true); bl.push([...p, .085]); }
  S.light([-24, 30, 24], [48, 0, 0], [0, 0, -48].map((x) => x), [0, 0, 0], true); S.light([-24, 30, -24], [48, 0, 0], [0, 0, 48], k3([.55, .7, 1], .10), true);   // 星光
  truss(S, 0); return imaxInfo(S, seating(S, {}), [[-20, 0, -20], [20, 30, 16]], { sky: ['galaxy', 0, 1.0], fires, bulbs: bl, open: 1, sound: 'crickets' });
}

// ---------------------------------------------------------------- 公用四：太空站劇院（兩側整面觀景窗）
export function orbit() {
  const S = new Scene('orbit', 9), W = 13, H = 14.5, Z0 = -17, Z1 = 9.4, L = Z1 - Z0;
  S.quad('panel_d', [-W, 0, TIER.front - .8], [2 * W, 0, 0], [0, 0, Z0 - TIER.front + .8]); tiers(S, { W, Z1, mat: 'carpet_g', riser: 'panel_d', lamp: [.35, .7, 1.2] });
  S.quad('fabric_dark', [-W, 0, Z0], [2 * W, 0, 0], [0, H, 0]); S.quad('panel_d', [W, 0, Z1], [-2 * W, 0, 0], [0, H, 0]); for (let i = 0; i < 12; i++) for (let k = 0; k < 6; k++) { const x = -11.9 + i * 2.164, y = 6.1 + k * 1.4; if (y < 9.2 + 5.3 * Math.sqrt(Math.max(0, 1 - (x / W) ** 2)) - 1.0) S.cushion((i * 7 + k * 3) % 5 ? 'panel' : 'panel_d', [x, y, Z1 - .04], [2.06, 1.30, .10], .03, 0, 4); }
  // 拱形天花（分段）
  const arc = (t) => { const a = Math.PI * t; return [Math.cos(a) * W, 9.2 + Math.sin(a) * 5.3]; }, N = 14;
  for (let i = 0; i < N; i++) { const [x0, y0] = arc(i / N), [x1, y1] = arc((i + 1) / N); S.quad(i % 7 === 3 ? 'panel_d' : 'panel', [x0, y0, Z1], [x1 - x0, y1 - y0, 0], [0, 0, -L], { d: 6 }); }
  // 肋骨：每 3.3 公尺一道大拱
  for (let i = 0; i <= 8; i++) { const z = Z0 + L * i / 8, P = []; for (let y = 0; y < 9.2; y += .92) P.push([W, y]); for (let k = 0; k <= 28; k++) P.push(arc(k / 28)); for (let y = 8.28; y > -.1; y -= .92) P.push([-W, Math.max(0, y)]); const n = P.length - 1, prof = [[0, -.34], [.5, -.26], [.62, -.10], [.62, .10], [.5, .26], [0, .34]]; S.surf('panel', n, 5, (s, t) => { const k = Math.round(s * n), a = P[Math.max(0, k - 1)], b = P[Math.min(n, k + 1)], d = [b[0] - a[0], b[1] - a[1]], l = Math.hypot(...d), e = prof[Math.round(t * 5)]; return [P[k][0] - d[1] / l * e[0], P[k][1] + d[0] / l * e[0], Math.min(Z1, Math.max(Z0, z + e[1]))]; }, { flip: true, uv: [30, 1] }); if (i > 0 && i < 8) for (const s of [-1, 1]) { S.light(s < 0 ? [-W + .66, 6.6, z + .06] : [W - .66, 6.6, z - .06], [0, 0, s < 0 ? -.12 : .12], [0, 2.4, 0], [7.4, 7.4, 7.6]); S.light(s < 0 ? [-W + .66, 1.0, z + .04] : [W - .66, 1.0, z - .04], [0, 0, s < 0 ? -.08 : .08], [0, 1.2, 0], [1.8, 2.8, 4.0]); } }
  // 側牆：窗台以下實牆，以上觀景窗（骨架間）
  for (const s of [-1, 1]) { const q = (y0, y1, m) => S.quad(m, s < 0 ? [-W, y0, Z1] : [W, y0, Z0], [0, 0, s < 0 ? -L : L], [0, y1 - y0, 0]); q(0, 1.2, 'panel_d'); q(8.9, 9.2, 'panel'); for (const y of [1.2, 5.0, 8.9]) S.tube('panel_d', Array.from({ length: 41 }, (_, i) => [s * W, y, Z0 + L * i / 40]), y === 5 ? .07 : .13, 10); S.light(s < 0 ? [-W - .6, 1.2, Z1] : [W + .6, 1.2, Z0], [0, 0, s < 0 ? -L : L], [0, 7.7, 0], s < 0 ? [.10, .14, .22] : [.55, .66, .84], true); S.tube('metal', Array.from({ length: 41 }, (_, i) => [s * (W - .85), 1.1, Z0 + 3 + (L - 3) * i / 40]), .035, 10); }
  for (const x of [-4.4, 0, 4.4]) S.light([x - .12, 9.2 + 5.3 * Math.sin(Math.acos(x / W)) - .06, Z0 + 5], [.24, 0, 0], [0, 0, L - 7], [5, 4.9, 4.7]);
  S.box('panel_d', [-11.8, 0, Z0], [11.8, .8, Z0 + 2.4], ['y-', 'z-']); S.light([-11.6, .74, Z0 + 2.43], [0, -.05, 0], [23.2, 0, 0], [1.8, 3, 4.4]);
  for (const s of [-1, 1]) S.box('panel_d', [s * 10.4 - .8, 5 * TIER.rise, Z1 - .1], [s * 10.4 + .8, 5 * TIER.rise + 2.3, Z1], ['z+', 'y-']);
  return imaxInfo(S, seating(S, { leather: 'leather_w' }), [[-W, 0, Z0], [W, H, Z1]], { sky: ['earth', 0, 1.0], sound: 'hum', exits: [[-10.4, 5 * TIER.rise + 2.55, Z1 - .12], [10.4, 5 * TIER.rise + 2.55, Z1 - .12]] });
}

// ---------------------------------------------------------------- 公用五：天空之鏡湖上劇場（浮在湖面的木平台）
export function mirror() {
  const S = new Scene('mirror', 8), W = 9.6, Z1 = 9.2, Zf = -8.5;
  S.quad('deck', [-W, 0, TIER.front - .8], [2 * W, 0, 0], [0, 0, Zf - TIER.front + .8]); tiers(S, { W, Z1, mat: 'deck', edge: 'brass' }); const g = (y) => -1.6 + y;
  S.quad('deck', [-W, -.35, Zf], [2 * W, 0, 0], [0, .35, 0].map((x) => x)); S.quad('deck', [W, -.35, Zf], [-2 * W, 0, 0], [0, .35, 0]);
  for (const s of [-1, 1]) { const f = (z0, z1, y0, y1) => S.quad('deck', s < 0 ? [-W, y0, z0] : [W, y0, z1], [0, 0, s < 0 ? z1 - z0 : z0 - z1], [0, y1 - y0, 0]); f(Zf, TIER.front - .8, -.35, 0); for (let r = 0; r < 6; r++) { const z0 = TIER.front - .8 + r * TIER.pitch; f(z0, r === 5 ? Z1 : z0 + TIER.pitch, -.35, r * TIER.rise); } }
  S.quad('deck', [W, -.35, Z1], [-2 * W, 0, 0].map((x) => x), [0, 5 * TIER.rise + .35, 0]); S.quad('deck', [-W, -.35, Z1 + .02], [2 * W, 0, 0], [0, 5 * TIER.rise + .35, 0]);
  // 欄杆：木柱＋黃銅扶手＋串燈
  const bl = [], pts = []; for (const s of [-1, 1]) { const zs = []; for (let z = Zf + .15; z < Z1; z += 1.55) zs.push(z); const yy = (z) => Math.max(0, Math.min(5, Math.floor((z - TIER.front + .8) / TIER.pitch))) * TIER.rise; const rail = [];
    for (const z of zs) { const y = yy(z), x = s * (W - .12); S.cushion('deck', [x, y + .52, z], [.10, 1.06, .10], .015, 0, 4); S.lathe('brass', [x, y + 1.05, z], [[.055, 0], [.055, .03], [.03, .05], [0, .06]], 12); rail.push([x, y + .98, z]); } S.tube('brass', rail, .022, 8); S.tube('metal', rail.map((p) => [p[0], p[1] - .45, p[2]]), .01, 6); S.tube('metal', rail.map((p) => [p[0], p[1] - .7, p[2]]), .01, 6);
    // 高柱串燈
    const poles = [-8.3, -3.9, .5, 4.9, 9.05]; for (const z of poles) { const y = yy(z); S.tube('deck', [0, 1, 2, 3, 4].map((i) => [s * (W - .12), y + i * (8.2 - y) / 4, z]), .06, 10); pts.push([s * (W - .12), 8.2, z]); }
  }
  const wire = (a, b, sag, n) => { const P = Array.from({ length: n + 1 }, (_, i) => { const t = i / n; return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t - Math.sin(t * Math.PI) * sag, a[2] + (b[2] - a[2]) * t]; }); S.tube('metal', P, .007, 5); P.slice(1, -1).forEach((p, i) => { const q = [p[0], p[1] - .09, p[2]]; S.lathe('metal', [q[0], q[1] + .03, q[2]], [[.018, 0], [.018, .05], [0, .06]], 8); bulb(S, q, .035, k3(WARM, 42), true); bl.push([...q, .042]); }); };
  for (const o of [0, 5]) for (let i = 0; i < 4; i++) wire(pts[o + i], pts[o + i + 1], .75, 9); wire(pts[4], pts[9], 1.0, 20); wire(pts[3], pts[8], 1.0, 20);
  S.light([-30, 32, -30], [60, 0, 0], [0, 0, 60], [.20, .20, .42], true); S.light([-30, -1, -46], [60, 0, 0], [0, 16, 0], [.62, .30, .30], true);
  const y0 = -.9; for (const s of [-1, 1]) S.box('deck', [s * 11.2 - 1.5, y0, -18.6], [s * 11.2 + 1.5, -.2, -15.4], ['y-']); truss(S, -.2);
  return imaxInfo(S, seating(S, { leather: 'leather_w' }), [[-W, 0, -18], [W, 30, Z1]], { sky: ['lake', 0, 1.0], bulbs: bl, open: 1, sound: 'waves' });
}
