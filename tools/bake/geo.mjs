// 影廳建模（公尺；Y 向上、-Z 是銀幕方向）。大面積用「光照貼圖」四邊形，家具用細分網格（逐頂點光照）。
export const V = {
  add: (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]], sub: (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]],
  mul: (a, s) => [a[0] * s, a[1] * s, a[2] * s], dot: (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2],
  cross: (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]],
  len: (a) => Math.hypot(...a), norm: (a) => { const l = Math.hypot(...a) || 1; return [a[0] / l, a[1] / l, a[2] / l]; },
};

export class Scene {
  constructor(name, density) { this.name = name; this.density = density; this.quads = []; this.meshes = {}; this.lights = []; this.screen = []; this.info = {}; this.g = ''; }

  // 四邊形：o 角點、u/v 兩邊；法線＝u×v。mat 材質名稱
  quad(mat, o, u, v, opt = {}) {
    this.quads.push({ mat, o, u, v, n: V.norm(V.cross(u, v)), lu: V.len(u), lv: V.len(v), d: opt.d || this.density, uv0: opt.uv0 || null });
  }
  // 大方塊（光照貼圖）。skip：不需要的面 'x-','x+','y-','y+','z-','z+'
  box(mat, a, b, skip = [], opt = {}) {
    const [x0, y0, z0] = a, [x1, y1, z1] = b, X = x1 - x0, Y = y1 - y0, Z = z1 - z0;
    const f = {
      'z+': [[x0, y0, z1], [X, 0, 0], [0, Y, 0]], 'z-': [[x1, y0, z0], [-X, 0, 0], [0, Y, 0]],
      'x+': [[x1, y0, z1], [0, 0, -Z], [0, Y, 0]], 'x-': [[x0, y0, z0], [0, 0, Z], [0, Y, 0]],
      'y+': [[x0, y1, z1], [X, 0, 0], [0, 0, -Z]], 'y-': [[x0, y0, z0], [X, 0, 0], [0, 0, Z]],
    };
    for (const k in f) if (!skip.includes(k)) this.quad(opt[k] || mat, ...f[k], opt);
  }
  // 發光面（只用來照明；看得到的燈面由程式另外畫）。e＝亮度 [r,g,b]
  light(o, u, v, e, hide = false) { this.lights.push({ o, u, v, e, hide, n: V.norm(V.cross(u, v)), area: V.len(V.cross(u, v)) }); }
  screenQuad(o, u, v) { this.screen.push({ o, u, v, e: [1, 1, 1], n: V.norm(V.cross(u, v)), area: V.len(V.cross(u, v)) }); }

  // 小方塊（逐頂點光照）：書、木條、窗框；不佔光照貼圖
  mbox(mat, a, b, skip = []) {
    const m = this.mesh(mat), [x0, y0, z0] = a, [x1, y1, z1] = b, X = x1 - x0, Y = y1 - y0, Z = z1 - z0;
    const f = { 'z+': [[x0, y0, z1], [X, 0, 0], [0, Y, 0]], 'z-': [[x1, y0, z0], [-X, 0, 0], [0, Y, 0]], 'x+': [[x1, y0, z1], [0, 0, -Z], [0, Y, 0]], 'x-': [[x0, y0, z0], [0, 0, Z], [0, Y, 0]], 'y+': [[x0, y1, z1], [X, 0, 0], [0, 0, -Z]], 'y-': [[x0, y0, z0], [X, 0, 0], [0, 0, Z]] };
    for (const k in f) if (!skip.includes(k)) {
      const [o, u, v] = f[k], n = V.norm(V.cross(u, v)), lu = V.len(u), lv = V.len(v), nu = Math.min(40, Math.max(1, Math.ceil(lu / .35))), nv = Math.min(40, Math.max(1, Math.ceil(lv / .35))), base = m.p.length / 3;
      for (let j = 0; j <= nv; j++) for (let i = 0; i <= nu; i++) { const p = V.add(o, V.add(V.mul(u, i / nu), V.mul(v, j / nv))); m.p.push(...p); m.n.push(...n); m.uv.push((lv > lu ? i / nu * lu : j / nv * lv) + a[0], (lv > lu ? j / nv * lv : i / nu * lu) + a[2] * .7); }
      for (let j = 0; j < nv; j++) for (let i = 0; i < nu; i++) { const q = base + j * (nu + 1) + i; m.i.push(q, q + 1, q + nu + 1, q + 1, q + nu + 2, q + nu + 1); }
    }
  }
  mesh(mat) { if (this.g) mat = this.g + ':' + mat; return this.meshes[mat] || (this.meshes[mat] = { p: [], n: [], uv: [], i: [] }); }
  // 加入參數曲面 f(s,t)->[x,y,z]，(nu×nv) 格；自動算法線（可封口）。uvs：貼圖公尺比例
  surf(mat, nu, nv, f, opt = {}) {
    const m = this.mesh(mat), base = m.p.length / 3, P = [];
    for (let j = 0; j <= nv; j++) for (let i = 0; i <= nu; i++) P.push(f(i / nu, j / nv));
    const N = P.map(() => [0, 0, 0]), W = nu + 1, tri = [];
    for (let j = 0; j < nv; j++) for (let i = 0; i < nu; i++) {
      const a = j * W + i, b = a + 1, c = a + W, d = c + 1;
      for (const t of opt.flip ? [[a, c, b], [b, c, d]] : [[a, b, c], [b, d, c]]) {
        const n = V.cross(V.sub(P[t[1]], P[t[0]]), V.sub(P[t[2]], P[t[0]]));
        if (V.len(n) < 1e-12) continue;
        for (const k of t) N[k] = V.add(N[k], n);
        tri.push(t);
      }
    }
    if (opt.wrapU) for (let j = 0; j <= nv; j++) { const a = j * W, b = a + nu, s = V.add(N[a], N[b]); N[a] = s; N[b] = s; }
    const [us, vs] = opt.uv || [1, 1], [ou, ov] = opt.uo || [0, 0];
    for (let j = 0; j <= nv; j++) for (let i = 0; i <= nu; i++) {
      const k = j * W + i, n = V.norm(N[k]);
      m.p.push(...P[k]); m.n.push(...n); m.uv.push(i / nu * us + ou, j / nv * vs + ov);
    }
    for (const t of tri) m.i.push(base + t[0], base + t[1], base + t[2]);
  }
  // 圓角軟墊：中心 c、尺寸 s、圓角 r、鼓起 bulge、分格 n；seams：[軸, 位置(-1..1)] 縫線凹槽；xf 變形函式
  cushion(mat, c, s, r, bulge = 0, n = 8, opt = {}) {
    const h = [s[0] / 2, s[1] / 2, s[2] / 2], m = this.mesh(mat), base = m.p.length / 3;
    r = Math.min(r, ...h.map((x) => x * 0.999));
    const P = [], key = new Map(), tri = [], uvs = [];
    const faces = [[0, 1], [0, -1], [1, 1], [1, -1], [2, 1], [2, -1]];
    const sm = (x) => { // 讓格點往邊緣集中，圓角才圓
      const k = 0.55; return x * (1 - k) + Math.sin(x * Math.PI / 2) * k;
    };
    for (const [ax, sg] of faces) {
      const u = (ax + 1) % 3, v = (ax + 2) % 3, id = [];
      const nu = Math.max(3, Math.round(n * Math.min(2.2, Math.max(.6, s[u] / Math.max(s[0], s[1], s[2]) * 1.6))));
      const nv = Math.max(3, Math.round(n * Math.min(2.2, Math.max(.6, s[v] / Math.max(s[0], s[1], s[2]) * 1.6))));
      for (let j = 0; j <= nv; j++) for (let i = 0; i <= nu; i++) {
        const a = sm(i / nu * 2 - 1), b = sm(j / nv * 2 - 1), q = [0, 0, 0];
        q[ax] = sg * h[ax]; q[u] = a * h[u]; q[v] = b * h[v];
        const inner = q.map((x, k) => Math.max(-(h[k] - r), Math.min(h[k] - r, x)));
        const nn = V.norm(V.sub(q, inner)); let p = V.add(inner, V.mul(nn, r));
        let g = bulge * (1 - a * a) * (1 - b * b);
        for (const [sa, pos, w = .05, dep = .012] of opt.seams || []) {
          const x = sa === u ? a : sa === v ? b : null;
          if (x !== null) g -= dep * Math.exp(-(((x - pos) * h[sa]) ** 2) / (2 * (w * .25) ** 2));
        }
        p[ax] += sg * g;
        id.push(P.length); P.push(p);
        uvs.push([p[u], p[v]]);
      }
      const W = nu + 1;
      for (let j = 0; j < nv; j++) for (let i = 0; i < nu; i++) {
        const a = id[j * W + i], b = id[j * W + i + 1], c2 = id[(j + 1) * W + i], d = id[(j + 1) * W + i + 1];
        if (sg > 0) tri.push([a, b, c2], [b, d, c2]); else tri.push([a, c2, b], [b, c2, d]);
      }
    }
    const xf = opt.xf || ((p) => p), Q = P.map((p) => xf(V.add(p, c)));
    const kk = (p) => p.map((x) => Math.round(x * 5000)).join(), N = new Map();
    for (const t of tri) {
      const nn = V.cross(V.sub(Q[t[1]], Q[t[0]]), V.sub(Q[t[2]], Q[t[0]]));
      for (const k of t) { const q = kk(Q[k]); N.set(q, V.add(N.get(q) || [0, 0, 0], nn)); }
    }
    Q.forEach((p, i) => { m.p.push(...p); m.n.push(...V.norm(N.get(kk(p)) || [0, 1, 0])); m.uv.push(...uvs[i]); });
    for (const t of tri) m.i.push(base + t[0], base + t[1], base + t[2]);
  }
  // 旋轉體：輪廓 [[半徑, 高度]…]
  lathe(mat, c, prof, seg = 24, xf = (p) => p) {
    const n = prof.length - 1;
    this.surf(mat, seg, n * 1, (s, t) => {
      const k = Math.min(n, Math.round(t * n)), [r, y] = prof[k], a = -s * Math.PI * 2;
      return xf([c[0] + Math.cos(a) * r, c[1] + y, c[2] + Math.sin(a) * r]);
    }, { wrapU: true, uv: [1, 1], flip: false });
  }
  // 沿路徑的圓管
  tube(mat, pts, r, seg = 10) {
    const n = pts.length - 1;
    this.surf(mat, seg, n, (s, t) => {
      const k = Math.round(t * n), p = pts[k], d = V.norm(V.sub(pts[Math.min(n, k + 1)], pts[Math.max(0, k - 1)]));
      const a = V.norm(V.cross(Math.abs(d[1]) > .9 ? [1, 0, 0] : [0, 1, 0], d)), b = V.cross(d, a), g = s * Math.PI * 2;
      return V.add(p, V.add(V.mul(a, Math.cos(g) * r), V.mul(b, Math.sin(g) * r)));
    }, ['log', 'mahogany', 'oak', 'deck'].includes(mat) ? { wrapU: true, uv: [6.283 * r, pts.reduce((s, p, i) => s + (i ? V.len(V.sub(p, pts[i - 1])) : 0), 0)], uo: [(pts[0][1] * 7.31 + pts[0][2] * 3.17) % 1, (pts[0][1] * 5.77 + pts[0][0] * 1.93 + pts[0][2] * 2.41) % 3] } : { wrapU: true, uv: [.2, 1] });
  }
}

const rotX = (p, c, a) => { const y = p[1] - c[1], z = p[2] - c[2]; return [p[0], c[1] + y * Math.cos(a) - z * Math.sin(a), c[2] + y * Math.sin(a) + z * Math.cos(a)]; };

// 弧形銀幕的一段段四邊形（給烘焙當光源）；回傳寬高與半徑
export function curved(cx, cy, cz, w, h, R, n) {
  const out = [], half = w / 2 / R;
  for (let i = 0; i < n; i++) {
    const a = -half + 2 * half * i / n, b = -half + 2 * half * (i + 1) / n;
    const p = (t) => [cx + Math.sin(t) * R, cy - h / 2, cz + R - Math.cos(t) * R];
    out.push([p(a), V.sub(p(b), p(a)), [0, h, 0]]);
  }
  return out;
}

// 真皮座椅（面向 -Z）。big：VIP 電動躺椅
export function seat(S, x, y, z, o = {}) {
  const L = o.leather || 'leather', w = o.w || .56, big = !!o.big, n = o.n || 6, d = big ? .60 : .52, base = y + (big ? .30 : .32);
  const T = [[2, 0, .06, .01]];
  S.cushion(L, [x, base + .08, z - .02], [w, .17, d], .055, .022, n + 2, { seams: big ? [[2, -.15, .06, .012]] : [] });
  const lean = big ? .30 : .24, piv = [x, base + .12, z + d / 2 - .06];
  const xf = (p) => rotX(p, piv, lean);
  const hb = big ? .66 : .62;
  S.cushion(L, [x, base + .12 + hb * .36, z + d / 2 - .02], [w - .01, hb * .70, .15], .055, .02, n + 2, { xf, seams: [[1, -.33, .05, .013], [1, .33, .05, .013]] });
  S.cushion(L, [x, base + .12 + hb * .86, z + d / 2 - .035], [w - .07, hb * .30, .15], .06, .018, n, { xf });
  S.cushion('plastic', [x, base + .12 + hb * .45, z + d / 2 + .075], [w - .03, hb * .92, .035], .015, 0, 3, { xf });
  for (const s of [-1, 1]) {
    if (s < 0 && o.noLeftArm) continue;
    const ax = x + s * (w / 2 + .055);
    S.cushion(L, [ax, base + .26, z + .0], [.105, .075, d * .98], .034, .006, n);
    S.cushion('plastic', [ax, (y + base + .22) / 2, z + .02], [.07, base + .22 - y, d * .8], .012, 0, 3);
    if (!big) S.lathe('metal', [ax, base + .272, z - d / 2 + .075], [[.047, 0], [.047, .026], [.041, .028], [.038, .022], [.038, -.02], [0, -.02]], 16);
  }
  S.cushion('plastic', [x, y + (base - y) / 2, z + .03], [w - .06, base - y + .02, d - .12], .02, 0, 3);
  if (big) S.cushion(L, [x, base - .06, z - d / 2 - .13], [w - .04, .34, .11], .045, .012, n, { xf: (p) => rotX(p, [x, base + .05, z - d / 2 - .06], .55), seams: [[1, 0, .05, .01]] });
}

// 私人包廂共用：三張躺椅、桌子與桌上物品、200 吋銀幕（每種場景的位置都相同）
export function furnish(S, { leather = 'leather', wood = 'walnut', metal = 'metal', floor = .018 }) {
  // 兩張電動躺椅（使用者坐左邊這張：x=0）
  seat(S, 0, floor, .42, { leather, big: true, w: .66, n: 11 });
  seat(S, 1.35, floor, .42, { leather, big: true, w: .66, n: 9 });
  seat(S, -1.35, floor, .42, { leather, big: true, w: .66, n: 9 });
  S.g = 'desk';
  // 辦公吧台桌：胡桃木桌面、鋁合金邊、金屬桌腳（桌面高 0.72）
  S.cushion(wood, [0, .70, -.62], [2.0, .035, .72], .012, 0, 14);
  S.cushion(metal, [0, .677, -.62], [1.96, .014, .68], .006, 0, 6);
  for (const s of [-1, 1]) {
    S.cushion(metal, [s * .86, .345, -.62], [.05, .66, .56], .012, 0, 5);
    S.cushion(metal, [s * .86, .03, -.62], [.09, .022, .66], .009, 0, 4);
  }
  // 桌墊
  S.cushion('leather', [0, .7205, -.50], [.86, .006, .34], .003, 0, 8);
  // 桌上電容式麥克風
  S.lathe('metal', [-.72, .718, -.62], [[0, 0], [.062, 0], [.062, .012], [.05, .018], [.012, .022], [.009, .03], [.009, .17], [0, .17]], 28);
  S.lathe('metal', [-.72, .888, -.62], [[.0, 0], [.024, .002], [.029, .012], [.029, .062], [.024, .066], [.0, .067]], 24);
  S.lathe('mesh_metal', [-.72, .95, -.62], [[.028, 0], [.030, .012], [.030, .062], [.026, .082], [.014, .095], [0, .098]], 24);
  // 手機支架底座
  S.cushion(metal, [.70, .724, -.50], [.09, .012, .09], .005, 0, 5);
  // 呼叫鈴
  S.lathe('brass', [.44, .718, -.80], [[0, 0], [.046, 0], [.048, .006], [.044, .012], [.043, .016], [.040, .030], [.030, .043], [.014, .050], [.006, .051], [.006, .058], [.009, .060], [.009, .064], [0, .066]], 32);
  // 杯墊
  S.lathe('leather', [.92, .718, -.72], [[0, 0], [.05, 0], [.05, .005], [0, .005]], 24);
  S.g = '';
  // 銀幕：200 吋、半徑 6.5 公尺弧面、微孔透聲
  const sc = { c: [0, 1.72, -5.12], w: 4.43, h: 2.49, R: 6.5 };
  for (const q of curved(...sc.c, sc.w, sc.h, sc.R, 10)) S.screenQuad(...q);
  return sc;
}

// ---------------------------------------------------------------- 私人 VIP 包廂
export function vip() {
  const S = new Scene('vip', 36), W = 4.6, H = 3.3, Z0 = -5.6, Z1 = 4.6;
  S.quad('marble', [-W, 0, Z1], [2 * W, 0, 0], [0, 0, Z0 - Z1]);
  // 地毯
  S.box('carpet_vip', [-2.5, 0, -2.3], [2.5, .018, 2.4], ['y-'], { d: 30 });
  // 天花板：四周降板、中央內凹間接燈槽
  const c0 = [-3.4, -4.3], c1 = [3.4, 3.4], hi = H + .28;
  S.quad('ceiling', [-W, H, Z0], [2 * W, 0, 0], [0, 0, c0[1] - Z0]);
  S.quad('ceiling', [-W, H, c1[1]], [2 * W, 0, 0], [0, 0, Z1 - c1[1]]);
  S.quad('ceiling', [-W, H, c0[1]], [c0[0] + W, 0, 0], [0, 0, c1[1] - c0[1]]);
  S.quad('ceiling', [c1[0], H, c0[1]], [W - c1[0], 0, 0], [0, 0, c1[1] - c0[1]]);
  S.quad('ceiling', [c0[0], hi, c0[1]], [c1[0] - c0[0], 0, 0], [0, 0, c1[1] - c0[1]]);
  S.quad('ceiling', [c0[0], H, c1[1]], [0, 0, c0[1] - c1[1]], [0, hi - H, 0]);
  S.quad('ceiling', [c1[0], H, c0[1]], [0, 0, c1[1] - c0[1]], [0, hi - H, 0]);
  S.quad('ceiling', [c0[0], H, c0[1]], [c1[0] - c0[0], 0, 0], [0, hi - H, 0]);
  S.quad('ceiling', [c1[0], H, c1[1]], [c0[0] - c1[0], 0, 0], [0, hi - H, 0]);
  const warm = [1, .72, .44], cz = c0[1] + .06;
  const cove = 5.2;
  S.light([c0[0] + .05, H + .05, c1[1] - .1], [.09, 0, 0], [0, 0, c0[1] - c1[1] + .2], warm.map((x) => x * cove));
  S.light([c1[0] - .14, H + .05, c1[1] - .1], [.09, 0, 0], [0, 0, c0[1] - c1[1] + .2], warm.map((x) => x * cove));
  S.light([c0[0] + .1, H + .05, c1[1] - .05], [c1[0] - c0[0] - .2, 0, 0], [0, 0, -.09], warm.map((x) => x * cove));
  S.light([c0[0] + .1, H + .05, cz + .09], [c1[0] - c0[0] - .2, 0, 0], [0, 0, -.09], warm.map((x) => x * cove * .7));
  // 前牆（銀幕後）：深色布面＋木框
  S.quad('fabric', [-W, 0, Z0], [2 * W, 0, 0], [0, H, 0]);
  S.box('walnut', [-3.2, 0, Z0], [3.2, .34, Z0 + .42], ['y-', 'z-']);       // 影音矮櫃
  S.light([-3.1, .36, Z0 + .08], [6.2, 0, 0], [0, 0, -.05], [.55, .7, 1].map((x) => x * 2.2));
  // 左牆：胡桃木格柵＋布面吸音板交錯
  S.quad('fabric', [-W, 0, Z1], [0, 0, Z0 - Z1].map((x) => x), [0, H, 0]);
  for (let k = 0; k < 3; k++) {
    const z0 = Z0 + .5 + k * 3.35;
    for (let i = 0; i < 15; i++) S.box('walnut', [-W, .1, z0 + i * .105], [-W + .055, H - .02, z0 + i * .105 + .062], ['x-', 'y-', 'y+'], { d: 18 });
    // 壁燈
    const lz = z0 + 2.35;
    S.lathe('metal', [-W + .1, 1.72, lz], [[0, 0], [.045, 0], [.045, .30], [0, .30]], 16);
    S.light([-W + .16, 2.05, lz + .05], [0, 0, .1].map((x) => -x), [-.1, 0, 0].map((x) => x), warm.map((x) => x * 34));
    S.light([-W + .06, 1.69, lz + .05], [.1, 0, 0].map((x) => x), [0, 0, .1].map((x) => x), warm.map((x) => x * 26));
  }
  S.box('walnut', [-W, 0, Z0], [-W + .07, .1, Z1], ['x-', 'y-']);
  // 右牆：落地窗（夜景由程式另外放）
  const wz0 = -4.6, wz1 = 3.6, wt = 2.95;
  S.quad('fabric', [W, 0, Z0], [0, 0, wz0 - Z0], [0, H, 0]);
  S.quad('fabric', [W, 0, wz1], [0, 0, Z1 - wz1], [0, H, 0]);
  S.quad('ceiling', [W, wt, wz0], [0, 0, wz1 - wz0], [0, H - wt, 0]);
  S.box('metal', [W - .02, 0, wz0], [W + .1, .07, wz1], ['x+', 'y-']);
  for (let i = 0; i <= 4; i++) { const z = wz0 + (wz1 - wz0) * i / 4; S.box('metal', [W - .03, 0, z - .03], [W + .07, wt, z + .03], ['x+', 'y-', 'y+']); }
  S.light([W + .3, .1, wz0], [0, 0, wz1 - wz0], [0, wt - .1, 0], [.05, .07, .13]);   // 夜景微光（朝室內）
  // 後牆：書櫃吧台
  S.quad('walnut', [W, 0, Z1], [-2 * W, 0, 0], [0, H, 0]);
  S.box('walnut', [-3, 0, Z1 - .5], [3, .95, Z1], ['y-', 'z+']);
  S.box('marble', [-3.05, .95, Z1 - .55], [3.05, .99, Z1], ['z+']);
  for (const y of [1.5, 2.05, 2.6]) { S.box('walnut', [-2.8, y, Z1 - .3], [2.8, y + .035, Z1], ['z+']); S.light([-2.7, y - .012, Z1 - .27], [5.4, 0, 0], [0, 0, .04], warm.map((x) => x * 9)); }
  const rng = lcg(7);
  for (const y of [1.535, 2.085, 2.635]) for (let x = -2.6; x < 2.6; x += .16 + rng() * .2) {
    if (rng() < .25) continue;
    const h = .2 + rng() * .1, r = .032 + rng() * .012;
    S.lathe(rng() < .5 ? 'glass_dark' : 'metal', [x, y, Z1 - .16], [[0, 0], [r, .004], [r, h * .6], [r * .35, h * .8], [r * .35, h], [0, h]], 14);
  }
  const sc = furnish(S, {});
  S.info = { screen: sc, eye: [0, 1.17, .38], seats: [[0, 1.17, .38]], room: [[-W, 0, Z0], [W, H, Z1]], window: [W + .02, 0, wz0, wz1, wt], desk: .7205, house: 1.0 };
  return S;
}

export function lcg(s) { return () => ((s = (s * 1664525 + 1013904223) >>> 0) / 4294967296); }

// 公用影廳共用：六排階梯座位（每種場景的座位位置都相同，座位號碼才會一致）
export const TIER = { rows: 6, rise: .62, pitch: 1.55, front: -1.2, aisles: [[-3.95, -2.75], [2.75, 3.95]] };
export const IMAX_SC = { c: [0, 7.3, -16.2], w: 20.4, h: 11.0, R: 26 };
export function seating(S, { leather = 'leather' }) {
  const { rows, rise, front, pitch } = TIER;
  // 座椅：每排 3＋4＋3
  const xs = [-6.5, -5.62, -4.74, -1.32, -.44, .44, 1.32, 4.74, 5.62, 6.5];
  const seats = [];
  for (let r = 0; r < rows; r++) for (let k = 0; k < 10; k++) {
    const x = xs[k], y = r * rise, z = front + r * pitch;
    seat(S, x, y, z, { leather, w: .70, n: 4, noLeftArm: ![0, 3, 7].includes(k) });
    seats.push([x, y + 1.16, z + .02]);
  }
  return seats;
}
// 階梯地面＋走道半階與地燈
export function tiers(S, { W, Z1, mat = 'carpet', edge = 'metal', riser = mat, lamp = [1, .62, .3] }) {
  const { rows, rise, front, pitch, aisles } = TIER;
  for (let r = 0; r < rows; r++) {
    const y = r * rise, z0 = front - .8 + r * pitch, z1 = r === rows - 1 ? Z1 : z0 + pitch;
    S.quad(mat, [-W, y, z1], [2 * W, 0, 0], [0, 0, z0 - z1], { d: 14 });
    if (!r) continue;
    S.quad(riser, [W, y - rise, z0], [-2 * W, 0, 0], [0, rise, 0], { d: 12 });
    for (const [a, b] of aisles) {
      S.box(mat, [a, y - rise, z0 - .42], [b, y - rise / 2, z0], ['y-', 'z+'], { d: 20 });
      for (const [yy, zz] of [[y - rise / 2, z0 - .42], [y, z0]]) {
        S.mbox(edge, [a, yy - .018, zz - .012], [b, yy + .004, zz + .03], ['y-', 'z+']);
        S.light([a + .02, yy - .03, zz - .025], [0, 0, -.02], [b - a - .04, 0, 0], lamp.map((x) => x * 14));
      }
    }
  }
}

// ---------------------------------------------------------------- 公用 IMAX 巨幕廳（60 席、挑高 15 公尺）
export function imax() {
  const S = new Scene('imax', 10), W = 12.5, H = 15, Z0 = -17, Z1 = 9.2;
  const rows = 6, rise = .62, pitch = 1.55, front = -1.2;
  // 地面：前方平地＋六階
  S.quad('carpet', [-W, 0, front - .8], [2 * W, 0, 0], [0, 0, Z0 - (front - .8)]);
  const aisles = [[-3.95, -2.75], [2.75, 3.95]];
  for (let r = 0; r < rows; r++) {
    const y = r * rise, z0 = front - .8 + r * pitch, z1 = r === rows - 1 ? Z1 : z0 + pitch;
    S.quad('carpet', [-W, y, z1], [2 * W, 0, 0], [0, 0, z0 - z1], { d: 14 });
    if (r) S.quad('carpet', [W, y - rise, z0], [-2 * W, 0, 0], [0, rise, 0], { d: 12 });
    // 走道中間加半階＋地燈
    if (r) for (const [a, b] of aisles) {
      S.box('carpet', [a, y - rise, z0 - .42], [b, y - rise / 2, z0], ['y-', 'z+'], { d: 20 });
      for (const [yy, zz] of [[y - rise / 2, z0 - .42], [y, z0]]) {
        S.box('metal', [a, yy - .018, zz - .012], [b, yy + .004, zz + .03], ['y-', 'z+'], { d: 16 });
        S.light([a + .02, yy - .03, zz - .025], [0, 0, -.02], [b - a - .04, 0, 0].map((x) => x), [1, .62, .3].map((x) => x * 14));
      }
    }
  }
  S.quad('ceiling_dark', [-W, H, Z0], [2 * W, 0, 0], [0, 0, Z1 - Z0]);
  S.quad('fabric_dark', [-W, 0, Z0], [2 * W, 0, 0], [0, H, 0]);
  S.quad('fabric', [W, 0, Z1], [-2 * W, 0, 0], [0, H, 0]);
  // 側牆：立體摺板吸音牆，中間壁燈向上向下洗牆
  const warm = [1, .70, .42];
  for (const s of [-1, 1]) {
    S.quad('fabric', s < 0 ? [-W, 0, Z1] : [W, 0, Z0], [0, 0, s < 0 ? Z0 - Z1 : Z1 - Z0], [0, H, 0]);
    const n = 9, dz = (Z1 - Z0 - 1) / n;
    for (let i = 0; i < n; i++) {
      const z = Z0 + .5 + i * dz, a = .52, x = (d) => s * (W - d);
      const y0 = .9, yh = H - 2.2;
      // 斜面朝銀幕的摺板
      const p0 = [x(.02), y0, z], p1 = [x(a), y0, z + dz * .72], p2 = [x(.02), y0, z + dz * .86];
      if (s < 0) { S.quad('fabric_blue', p1, V.sub(p0, p1), [0, yh, 0]); S.quad('fabric_blue', p2, V.sub(p1, p2), [0, yh, 0]); }
      else { S.quad('fabric_blue', p0, V.sub(p1, p0), [0, yh, 0]); S.quad('fabric_blue', p1, V.sub(p2, p1), [0, yh, 0]); }
      const lx = x(.32), lz = z + dz * .93;
      if (i > 1) {
        S.cushion('metal', [x(.14), 4.6, lz], [.16, .42, .13], .02, 0, 4);
        S.light([lx - .06, 4.86, lz + .07], [.12, 0, 0], [0, 0, -.14], warm.map((v) => v * 170));
        S.light([lx - .06, 4.34, lz - .07], [.12, 0, 0], [0, 0, .14], warm.map((v) => v * 120));
      }
    }
    S.box('walnut', s < 0 ? [-W, 0, Z0] : [W - .12, 0, Z0], s < 0 ? [-W + .12, .9, Z1] : [W, .9, Z1], ['y-', s < 0 ? 'x-' : 'x+']);
  }
  // 天花板吊板與筒燈
  for (let i = 0; i < 5; i++) {
    const z = -11 + i * 4.3;
    S.box('ceiling_dark', [-9, H - 1.5, z - 1.5], [9, H - 1.38, z + 1.5], []);
    for (const x of [-7, -3.5, 0, 3.5, 7]) if (i > 0) S.light([x - .16, H - 1.51, z - .16], [.32, 0, 0], [0, 0, .32], [1, .8, .6].map((v) => v * 26));
  }
  // 銀幕框與前方矮台
  S.box('fabric_dark', [-11.4, 0, Z0], [11.4, .75, Z0 + 2.6], ['y-', 'z-']);
  const seats = seating(S, {});
  // 出入口
  for (const s of [-1, 1]) S.box('metal', [s * 10.6 - .75, (rows - 1) * rise, Z1 - .08], [s * 10.6 + .75, (rows - 1) * rise + 2.2, Z1], ['z+', 'y-']);
  const sc = { c: [0, 7.3, -16.2], w: 20.4, h: 11.0, R: 26 };
  for (const q of curved(...sc.c, sc.w, sc.h, sc.R, 10)) S.screenQuad(...q);
  // 後面三階的門要在最後一階的高度
  S.info = { screen: sc, eye: seats[34], seats, room: [[-W, 0, Z0], [W, H, Z1]], exits: [[-10.6, (rows - 1) * rise + 2.45, Z1 - .1], [10.6, (rows - 1) * rise + 2.45, Z1 - .1]], rows, cols: 10, aisles, rise, pitch, front };
  return S;
}
