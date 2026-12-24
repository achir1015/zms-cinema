// 影廳光照烘焙：多執行緒路徑追蹤，輸出兩套光照（RGB＝室內燈、A＝全白銀幕照亮的量）。
// 執行時：顏色 = 材質 × (室內燈 × 燈光亮度 + 銀幕光 × 影片目前的顏色)，所以銀幕光影會跟著影片即時變化。
// 用法：node tools/bake/bake.mjs vip|imax [每點取樣數]   → assets/halls/<name>.bin、<name>_lm.png、<name>.json
import { Worker, isMainThread, parentPort, workerData } from 'node:worker_threads';
import { writeFileSync, mkdirSync } from 'node:fs';
import { deflateSync, gzipSync } from 'node:zlib';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { vip, imax, V } from './geo.mjs';
import * as MORE from './scenes.mjs';

const ALB = { // 反彈光用的平均反射率
  marble: [.42, .39, .35], carpet_vip: [.10, .095, .10], carpet: [.045, .04, .055], ceiling: [.62, .60, .57], ceiling_dark: [.05, .05, .055], fabric: [.10, .095, .10], fabric_dark: [.02, .02, .022],
  oak: [.36, .25, .17], plaster_w: [.62, .60, .56], log: [.32, .20, .12], stone: [.22, .21, .20], pavers: [.16, .15, .145], velvet: [.15, .03, .03], carpet_red: [.15, .04, .035], gold: [.60, .42, .16], panel: [.58, .59, .60], panel_d: [.12, .125, .135],
  painting: [.2, .16, .22], soot: [.03, .027, .025], mirror: [.5, .5, .5], crystal: [.6, .6, .6], leather_w: [.50, .46, .40], leather_red: [.16, .025, .02], linen: [.50, .46, .40], book_a: [.14, .04, .03], book_b: [.035, .07, .05], book_c: [.04, .05, .10], book_d: [.20, .13, .06], paper: [.55, .48, .36], deck: [.20, .13, .08], mahogany: [.13, .075, .05], globe: [.8, .7, .55], carpet_g: [.09, .10, .115],
  fabric_blue: [.05, .065, .10], walnut: [.17, .095, .05], leather: [.10, .055, .035], metal: [.35, .35, .36], mesh_metal: [.3, .3, .3], brass: [.55, .4, .18], plastic: [.03, .03, .032], glass_dark: [.05, .04, .03],
};
const HERE = path.dirname(fileURLToPath(import.meta.url)), OUT = path.join(HERE, '../../assets/halls');
const LM = 1024, ENC = 4.0;                      // 光照編碼：sqrt(x / ENC)

// ---------------------------------------------------------------- 圖集排列
function pack(S) {
  let k = 1;
  for (let it = 0; it < 40; it++) {
    const qs = S.quads.map((q) => ({ q, w: Math.max(2, Math.ceil(q.lu * q.d * k)) + 1, h: Math.max(2, Math.ceil(q.lv * q.d * k)) + 1 }));
    for (const r of qs) { r.w = Math.min(r.w, LM - 2); r.h = Math.min(r.h, LM - 2); }
    qs.sort((a, b) => b.h - a.h || b.w - a.w);
    let x = 0, y = 0, rowH = 0, ok = true;
    for (const r of qs) {
      if (x + r.w + 2 > LM) { x = 0; y += rowH; rowH = 0; }
      r.x = x + 1; r.y = y + 1; x += r.w + 2; rowH = Math.max(rowH, r.h + 2);
      if (y + rowH > LM) { ok = false; break; }
    }
    if (ok) { for (const r of qs) Object.assign(r.q, { ax: r.x, ay: r.y, aw: r.w, ah: r.h }); console.log(S.name, 'atlas scale', k.toFixed(2), 'used rows', y + rowH); return; }
    k *= .93;
  }
  throw new Error('atlas full');
}

function buildTris(S) {
  const T = [], A = [];
  const push = (a, b, c, al) => { T.push(...a, ...b, ...c); A.push(...al); };
  for (const q of S.quads) { const a = q.o, b = V.add(a, q.u), d = V.add(a, q.v), c = V.add(b, q.v), al = ALB[q.mat]; push(a, b, c, al); push(a, c, d, al); }
  for (const m in S.meshes) { const g = S.meshes[m], P = (i) => g.p.slice(i * 3, i * 3 + 3), al = ALB[m.split(':').pop()]; for (let i = 0; i < g.i.length; i += 3) push(P(g.i[i]), P(g.i[i + 1]), P(g.i[i + 2]), al); }
  return { T: new Float32Array(T), A: new Float32Array(A) };
}

// ---------------------------------------------------------------- BVH（中位數切分）
function bvh(T) {
  const n = T.length / 9, idx = new Uint32Array(n), cen = new Float32Array(n * 3);
  for (let i = 0; i < n; i++) { idx[i] = i; for (let k = 0; k < 3; k++) cen[i * 3 + k] = (T[i * 9 + k] + T[i * 9 + 3 + k] + T[i * 9 + 6 + k]) / 3; }
  const box = [], meta = [];
  const rec = (s, e) => {
    const id = meta.length / 2; meta.push(0, 0); const b = [1e9, 1e9, 1e9, -1e9, -1e9, -1e9], cb = [1e9, 1e9, 1e9, -1e9, -1e9, -1e9];
    for (let i = s; i < e; i++) { const t = idx[i]; for (let k = 0; k < 3; k++) { for (let j = 0; j < 3; j++) { const v = T[t * 9 + j * 3 + k]; if (v < b[k]) b[k] = v; if (v > b[k + 3]) b[k + 3] = v; } const c = cen[t * 3 + k]; if (c < cb[k]) cb[k] = c; if (c > cb[k + 3]) cb[k + 3] = c; } }
    for (let k = 0; k < 6; k++) box[id * 6 + k] = b[k] + (k < 3 ? -1e-4 : 1e-4);
    let ax = 0; for (let k = 1; k < 3; k++) if (cb[k + 3] - cb[k] > cb[ax + 3] - cb[ax]) ax = k;
    if (e - s <= 4 || cb[ax + 3] - cb[ax] < 1e-6) { meta[id * 2] = s; meta[id * 2 + 1] = -(e - s); return id; }
    // SAH（12 格）
    const B = 12, cnt = new Array(B).fill(0), bb = Array.from({ length: B }, () => [1e9, 1e9, 1e9, -1e9, -1e9, -1e9]), sc = B / (cb[ax + 3] - cb[ax]) * .9999;
    const bin = (t) => Math.floor((cen[t * 3 + ax] - cb[ax]) * sc);
    for (let i = s; i < e; i++) { const t = idx[i], q = bin(t); cnt[q]++; for (let j = 0; j < 9; j++) { const k = j % 3, v = T[t * 9 + j]; if (v < bb[q][k]) bb[q][k] = v; if (v > bb[q][k + 3]) bb[q][k + 3] = v; } }
    const ar = (x) => { const a = x[3] - x[0], c = x[4] - x[1], d = x[5] - x[2]; return a < 0 ? 0 : a * c + c * d + d * a; };
    const mer = (a, c) => a.map((v, k) => k < 3 ? Math.min(v, c[k]) : Math.max(v, c[k]));
    let best = 1e30, cut = -1;
    for (let c = 1; c < B; c++) { let l = bb[0], ln = 0, r = bb[B - 1], rn = 0; for (let q = 0; q < c; q++) { l = mer(l, bb[q]); ln += cnt[q]; } for (let q = c; q < B; q++) { r = mer(r, bb[q]); rn += cnt[q]; } if (ln && rn) { const v = ar(l) * ln + ar(r) * rn; if (v < best) { best = v; cut = c; } } }
    let m = s; for (let i = s; i < e; i++) if (bin(idx[i]) < cut) { const t = idx[i]; idx[i] = idx[m]; idx[m] = t; m++; }
    if (m === s || m === e) m = (s + e) >> 1;
    rec(s, m); meta[id * 2] = rec(m, e); meta[id * 2 + 1] = 1; return id;
  };
  rec(0, n);
  return { box: new Float32Array(box), meta: new Int32Array(meta), idx };
}

const shared = (a) => { const s = new SharedArrayBuffer(a.byteLength), b = new a.constructor(s); b.set(a); return b; };

// ================================================================ 工作執行緒
if (!isMainThread) {
  const { T, A, box, meta, idx, lights, screen, pts, ctr, buf, ok, ref, QD, QF } = workerData;
  const n = T.length / 9, stack = new Int32Array(128); let seed = (workerData.id * 7919 + 13) >>> 0;
  const R = () => { seed ^= seed << 13; seed >>>= 0; seed ^= seed >>> 17; seed ^= seed << 5; seed >>>= 0; return seed / 4294967296; };
  const E = new Float32Array(n * 6), N = new Float32Array(n * 3);
  for (let i = 0; i < n; i++) { const o = i * 9; for (let k = 0; k < 6; k++) E[i * 6 + k] = T[o + 3 + k] - T[o + k % 3]; const a = E.subarray(i * 6, i * 6 + 3), b = E.subarray(i * 6 + 3, i * 6 + 6); const c = V.norm(V.cross(a, b)); N.set(c, i * 3); }
  let ht = 0, hi = -1;
  function trace(ox, oy, oz, dx, dy, dz, tmax, any) {
    const ix = 1 / dx, iy = 1 / dy, iz = 1 / dz; let sp = 0, nd = 0; ht = tmax; hi = -1;
    for (;;) {
      const b = nd * 6; let a = (box[b] - ox) * ix, c = (box[b + 3] - ox) * ix, lo = a < c ? a : c, up = a < c ? c : a;
      a = (box[b + 1] - oy) * iy; c = (box[b + 4] - oy) * iy; if (a < c) { if (a > lo) lo = a; if (c < up) up = c; } else { if (c > lo) lo = c; if (a < up) up = a; }
      a = (box[b + 2] - oz) * iz; c = (box[b + 5] - oz) * iz; if (a < c) { if (a > lo) lo = a; if (c < up) up = c; } else { if (c > lo) lo = c; if (a < up) up = a; }
      if (up >= lo && up > 0 && lo < ht) {
        const m1 = meta[nd * 2 + 1];
        if (m1 > 0) { stack[sp++] = meta[nd * 2]; nd++; continue; }
        const s = meta[nd * 2];
        for (let i = s; i < s - m1; i++) {
          const t = idx[i], e = t * 6, o = t * 9, e1x = E[e], e1y = E[e + 1], e1z = E[e + 2], e2x = E[e + 3], e2y = E[e + 4], e2z = E[e + 5];
          const px = dy * e2z - dz * e2y, py = dz * e2x - dx * e2z, pz = dx * e2y - dy * e2x, det = e1x * px + e1y * py + e1z * pz;
          if (det > -1e-10 && det < 1e-10) continue;
          const f = 1 / det, tx = ox - T[o], ty = oy - T[o + 1], tz = oz - T[o + 2], u = (tx * px + ty * py + tz * pz) * f; if (u < 0 || u > 1) continue;
          const qx = ty * e1z - tz * e1y, qy = tz * e1x - tx * e1z, qz = tx * e1y - ty * e1x, v = (dx * qx + dy * qy + dz * qz) * f; if (v < 0 || u + v > 1) continue;
          const tt = (e2x * qx + e2y * qy + e2z * qz) * f; if (tt > 1e-4 && tt < ht) { ht = tt; hi = t; if (any) return true; }
        }
      }
      if (!sp) break; nd = stack[--sp];
    }
    return hi >= 0;
  }
  // 直接光：每點依「未遮蔽估計量」決定各燈的取樣機率，再用系統取樣平均分配（變異小）
  const est = new Float64Array(Math.max(lights.length, screen.length));
  const direct = (L, x, y, z, nx, ny, nz, n, o) => {
    let s = 0; o[0] = o[1] = o[2] = 0;
    for (let i = 0; i < L.length; i++) {
      const l = L[i], cx = l.o[0] + (l.u[0] + l.v[0]) / 2 - x, cy = l.o[1] + (l.u[1] + l.v[1]) / 2 - y, cz = l.o[2] + (l.u[2] + l.v[2]) / 2 - z, r2 = l.r * l.r, d2 = cx * cx + cy * cy + cz * cz, d = Math.sqrt(d2) + 1e-6;
      const c1 = (cx * nx + cy * ny + cz * nz + l.r) / d, c2 = (l.r - (cx * l.n[0] + cy * l.n[1] + cz * l.n[2])) / d;
      const e = c1 <= 0 || c2 <= 0 ? 0 : l.pw * Math.min(1, c1 + .05) * Math.min(1, c2 + .05) / (d2 + r2 * .3 + 1e-3); est[i] = e; s += e;
    }
    if (s <= 0) return;
    let acc = 0, i = 0, cur = est[0]; const st = s / n, u0 = R();
    for (let k = 0; k < n; k++) {
      const t = (k + u0) * st; while (acc + cur < t && i < L.length - 1) { acc += cur; i++; cur = est[i]; }
      if (est[i] <= 0) continue;
      const l = L[i], a = R(), b = R(), dx = l.o[0] + l.u[0] * a + l.v[0] * b - x, dy = l.o[1] + l.u[1] * a + l.v[1] * b - y, dz = l.o[2] + l.u[2] * a + l.v[2] * b - z, d2 = dx * dx + dy * dy + dz * dz, d = Math.sqrt(d2);
      const c1 = (dx * nx + dy * ny + dz * nz) / d, c2 = -(dx * l.n[0] + dy * l.n[1] + dz * l.n[2]) / d;
      if (c1 <= 0 || c2 <= 0 || trace(x, y, z, dx / d, dy / d, dz / d, d - 2e-3, true)) continue;
      const g = Math.min(c1 * c2 * l.area / (Math.max(d2, 1e-3) * Math.PI) * s / (est[i] * n), 8); o[0] += l.e[0] * g; o[1] += l.e[1] * g; o[2] += l.e[2] * g;
    }
  };
  // 命中點目前的照度：平面查貼圖格（雙線性）、網格用頂點內插
  const hitE = (t, px, py, pz, E0, o) => {
    const qi = ref[t * 3]; o[0] = o[1] = o[2] = o[3] = 0;
    const add = (i, w) => { i *= 4; o[0] += E0[i] * w; o[1] += E0[i + 1] * w; o[2] += E0[i + 2] * w; o[3] += E0[i + 3] * w; };
    if (qi < 0) {
      const q = (-qi - 1) * 11, rx = px - QD[q], ry = py - QD[q + 1], rz = pz - QD[q + 2], w = QD[q + 9], h = QD[q + 10], f = QF[-qi - 1];
      const a = Math.min(.9999, Math.max(0, rx * QD[q + 3] + ry * QD[q + 4] + rz * QD[q + 5])) * (w - 1), b = Math.min(.9999, Math.max(0, rx * QD[q + 6] + ry * QD[q + 7] + rz * QD[q + 8])) * (h - 1), i = a | 0, j = b | 0, u = a - i, v = b - j, k = f + j * w + i;
      add(k, (1 - u) * (1 - v)); add(k + 1, u * (1 - v)); add(k + w, (1 - u) * v); add(k + w + 1, u * v);
    } else { add(qi, 1 / 3); add(ref[t * 3 + 1], 1 / 3); add(ref[t * 3 + 2], 1 / 3); }
  };
  const l1 = [0, 0, 0], l2 = [0, 0, 0], h4 = [0, 0, 0, 0], np = pts.length / 6;
  parentPort.on('message', ({ pass, n, src, dst }) => {
    const E0 = buf[src], E1 = buf[dst], D = buf[2];
    for (;;) {
      const s = Atomics.add(ctr, 0, 64); if (s >= np) break;
      for (let q = s; q < Math.min(np, s + 64); q++) {
        const P = q * 6, nx = pts[P + 3], ny = pts[P + 4], nz = pts[P + 5], o = q * 4; if (nx === 0 && ny === 0 && nz === 0) continue;
        const x = pts[P] + nx * 3e-3, y = pts[P + 1] + ny * 3e-3, z = pts[P + 2] + nz * 3e-3;
        if (pass === 0) {
          direct(lights, x, y, z, nx, ny, nz, n, l1); direct(screen, x, y, z, nx, ny, nz, n >> 1, l2);
          D[o] = E1[o] = l1[0]; D[o + 1] = E1[o + 1] = l1[1]; D[o + 2] = E1[o + 2] = l1[2]; D[o + 3] = E1[o + 3] = l2[0]; continue;
        }
        let r = 0, g = 0, b = 0, w = 0, ins = 0; const m = Math.round(Math.sqrt(n)), j0 = R(), j1 = R();
        const u0 = Math.abs(ny) < .9 ? 1 : 0; let tx = u0 * nz, ty = u0 ? 0 : -nz, tz = u0 ? -nx : ny; const tl = 1 / Math.sqrt(tx * tx + ty * ty + tz * tz); tx *= tl; ty *= tl; tz *= tl;
        const bx = ny * tz - nz * ty, by = nz * tx - nx * tz, bz = nx * ty - ny * tx;
        for (let i = 0; i < m; i++) for (let j = 0; j < m; j++) {
          const a = (i + (j0 + R() * .5) % 1) / m * 6.2831853, r2 = (j + (j1 + R() * .5) % 1) / m, rr = Math.sqrt(r2), ca = Math.cos(a) * rr, sa = Math.sin(a) * rr, cn = Math.sqrt(1 - r2) + 1e-5;
          const dx = tx * ca + bx * sa + nx * cn, dy = ty * ca + by * sa + ny * cn, dz = tz * ca + bz * sa + nz * cn;
          if (!trace(x, y, z, dx, dy, dz, 1e4, false)) continue;
          const t = hi, ht0 = ht; if (N[t * 3] * dx + N[t * 3 + 1] * dy + N[t * 3 + 2] * dz > 0) { if (ht0 < .06) ins++; continue; }
          hitE(t, x + dx * ht0, y + dy * ht0, z + dz * ht0, E0, h4);
          r += h4[0] * A[t * 3]; g += h4[1] * A[t * 3 + 1]; b += h4[2] * A[t * 3 + 2]; w += h4[3] * (A[t * 3] + A[t * 3 + 1] + A[t * 3 + 2]) / 3;
        }
        const k = 1 / (m * m); E1[o] = D[o] + r * k; E1[o + 1] = D[o + 1] + g * k; E1[o + 2] = D[o + 2] + b * k; E1[o + 3] = D[o + 3] + w * k; ok[q] = ins * k > .4 ? 0 : 1;
      }
    }
    parentPort.postMessage('ok');
  });
} else {
  const name = process.argv[2] || 'vip', spp = +(process.argv[3] || 96), t0 = Date.now(), S = { vip, imax, ...MORE }[name](), CH = 5;
  pack(S);
  const { T, A } = buildTris(S), B = bvh(T);
  console.log(name, 'tris', T.length / 9, 'quads', S.quads.length, 'nodes', B.meta.length / 2);
  // 取樣點：每個貼圖格＋每個頂點
  const pts = [], own = [];
  S.quads.forEach((q) => { q.first = pts.length / 6; for (let j = 0; j < q.ah; j++) for (let i = 0; i < q.aw; i++) { const a = Math.min(.996, Math.max(.004, i / (q.aw - 1))), b = Math.min(.996, Math.max(.004, j / (q.ah - 1))); pts.push(q.o[0] + q.u[0] * a + q.v[0] * b, q.o[1] + q.u[1] * a + q.v[1] * b, q.o[2] + q.u[2] * a + q.v[2] * b, ...q.n); } });
  for (const m in S.meshes) { const g = S.meshes[m]; g.first = pts.length / 6; for (let i = 0; i < g.p.length; i += 3) pts.push(g.p[i], g.p[i + 1], g.p[i + 2], g.n[i], g.n[i + 1], g.n[i + 2]); }
  const np = pts.length / 6, out = new Float32Array(np * CH), ctr = new Int32Array(new SharedArrayBuffer(4)), mk = () => new Float32Array(new SharedArrayBuffer(np * 16));
  const buf = [mk(), mk(), mk()], ok = new Uint8Array(new SharedArrayBuffer(np)).fill(1), ref = new Int32Array(T.length / 3), QD = [], QF = []; let ti = 0;
  S.quads.forEach((q, i) => { ref[ti * 3] = -i - 1; ref[ti * 3 + 3] = -i - 1; ti += 2; QF.push(q.first); QD.push(...q.o, ...V.mul(q.u, 1 / V.dot(q.u, q.u)), ...V.mul(q.v, 1 / V.dot(q.v, q.v)), q.aw, q.ah); });
  for (const m in S.meshes) { const g = S.meshes[m]; for (let i = 0; i < g.i.length; i++) ref[ti * 3 + i] = g.first + g.i[i]; ti += g.i.length / 3; }
  const li = (L) => L.map((l) => ({ ...l, r: (V.len(l.u) + V.len(l.v)) / 2, pw: l.area * (l.e[0] + l.e[1] + l.e[2]) }));
  // 長燈條切段，重點取樣才準
  const split = (L) => L.flatMap((l) => { const nu = Math.min(24, Math.max(1, Math.round(V.len(l.u) / .5))), nv = Math.min(24, Math.max(1, Math.round(V.len(l.v) / .5))), r = []; const cap = nu * nv > 150 ? 3 : 1, a = Math.ceil(nu / cap), b = Math.ceil(nv / cap); for (let i = 0; i < a; i++) for (let j = 0; j < b; j++) r.push({ ...l, o: V.add(l.o, V.add(V.mul(l.u, i / a), V.mul(l.v, j / b))), u: V.mul(l.u, 1 / a), v: V.mul(l.v, 1 / b), area: l.area / a / b }); return r; });
  const wd = { T: shared(T), A: shared(A), box: shared(B.box), meta: shared(B.meta), idx: shared(B.idx), lights: li(split(S.lights)), screen: li(split(S.screen)), pts: shared(new Float32Array(pts)), ctr, buf, ok, ref: shared(ref), QD: shared(new Float64Array(QD)), QF };
  const nw = Math.max(2, Math.min(+(process.env.JOBS || 7), os.cpus().length - 1));
  console.log('points', np, 'workers', nw, 'lights', wd.lights.length, wd.screen.length);
  const W = Array.from({ length: nw }, (_, id) => new Worker(fileURLToPath(import.meta.url), { workerData: { ...wd, id: id + 1 } }));
  const run = async (m) => { ctr[0] = 0; await Promise.all(W.map((w) => new Promise((y, no) => { w.once('message', y); w.once('error', no); w.postMessage(m); }))); console.log('pass', m.pass, m.n, ((Date.now() - t0) / 1000).toFixed(1), 's'); };
  await run({ pass: 0, n: spp, src: 0, dst: 0 });
  await run({ pass: 1, n: 36, src: 0, dst: 1 }); await run({ pass: 2, n: 36, src: 1, dst: 0 }); await run({ pass: 3, n: spp * 2, src: 0, dst: 1 });
  W.forEach((w) => w.terminate());
  // 曝光：室內燈與銀幕光各自以第 85 百分位正規化
  const pct = (f, p) => { const a = []; for (let i = 0; i < np; i += 7) if (ok[i]) a.push(f(i)); a.sort((x, y) => x - y); return a[Math.floor(a.length * p)]; };
  const lum = (i) => (buf[1][i * 4] + buf[1][i * 4 + 1] + buf[1][i * 4 + 2]) / 3, kh = +(process.env.HOUSE || .75) / pct(lum, .85), ks = +(process.env.SCR || .6) / pct((i) => buf[1][i * 4 + 3], .85);
  console.log('exposure', kh.toFixed(2), ks.toFixed(2));
  for (let i = 0; i < np; i++) { for (let k = 0; k < 4; k++) out[i * CH + k] = buf[1][i * 4 + k] * (k < 3 ? kh : ks); out[i * CH + 4] = ok[i]; }
  // 高光柔和收斂、保留色相（壁燈旁不會爆成白或藍）
  for (let i = 0; i < np; i++) { const o = i * CH, m = Math.max(out[o], out[o + 1], out[o + 2]); if (m > .9) { const k = (.9 + 1.5 * (1 - Math.exp(-(m - .9) / 1.5 * .6))) / m; out[o] *= k; out[o + 1] *= k; out[o + 2] *= k; } }
  console.log('traced', ((Date.now() - t0) / 1000).toFixed(1), 's');
  // 貼圖內降噪（à-trous，亮度差太大不混）、組圖
  const img = Buffer.alloc(LM * LM * 4), filled = new Uint8Array(LM * LM), en = (x) => Math.round(255 * Math.sqrt(Math.min(1, Math.max(0, x) / ENC)));
  for (const q of S.quads) {
    const w = q.aw, h = q.ah; let cur = out.slice(q.first * CH, (q.first + w * h) * CH);
    for (const st of [1, 2]) { const nx = cur.slice(); for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const o = (y * w + x) * CH, s = [0, 0, 0, 0]; let ws = 0; const L = cur[o] + cur[o + 1] + cur[o + 2] + cur[o + 3] * 2 + .02; for (let j = -2; j <= 2; j++) for (let i = -2; i <= 2; i++) { const xx = x + i * st, yy = y + j * st; if (xx < 0 || yy < 0 || xx >= w || yy >= h) continue; const p = (yy * w + xx) * CH; if (!cur[p + 4]) continue; const M = cur[p] + cur[p + 1] + cur[p + 2] + cur[p + 3] * 2 + .02, k = Math.exp(-(i * i + j * j) / 3) * Math.exp(-((Math.log(M / L)) ** 2) / .5); ws += k; for (let c = 0; c < 4; c++) s[c] += cur[p + c] * k; } if (ws > 0) for (let c = 0; c < 4; c++) nx[o + c] = s[c] / ws; } cur = nx; }
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const o = (y * w + x) * CH, d = ((q.ay + y) * LM + q.ax + x); for (let c = 0; c < 4; c++) img[d * 4 + c] = en(cur[o + c]); filled[d] = 1; }
    // 外圈多塗一格，避免接縫
    for (let y = -1; y <= h; y++) for (let x = -1; x <= w; x++) if (x < 0 || y < 0 || x >= w || y >= h) { const s = (q.ay + Math.min(h - 1, Math.max(0, y))) * LM + q.ax + Math.min(w - 1, Math.max(0, x)), d = (q.ay + y) * LM + q.ax + x; img.copy(img, d * 4, s * 4, s * 4 + 4); }
  }
  mkdirSync(OUT, { recursive: true });
  // 用兩張 RGB 圖存（PNG 的 alpha 在匯入時會被當透明處理）：上半室內燈、下半銀幕光
  const W2 = LM, H2 = LM * 2, raw = Buffer.alloc((W2 * 3 + 1) * H2);
  for (let y = 0; y < LM; y++) for (let x = 0; x < LM; x++) { const s = (y * LM + x) * 4, a = y * (W2 * 3 + 1) + 1 + x * 3, b = (y + LM) * (W2 * 3 + 1) + 1 + x * 3; raw[a] = img[s]; raw[a + 1] = img[s + 1]; raw[a + 2] = img[s + 2]; raw[b] = raw[b + 1] = raw[b + 2] = img[s + 3]; }
  const crcT = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; }), crc = (b) => { let c = 0xffffffff; for (const x of b) c = crcT[(c ^ x) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (t, d) => { const l = Buffer.alloc(4), td = Buffer.concat([Buffer.from(t), d]), c = Buffer.alloc(4); l.writeUInt32BE(d.length); c.writeUInt32BE(crc(td)); return Buffer.concat([l, td, c]); };
  const ih = Buffer.alloc(13); ih.writeUInt32BE(W2, 0); ih.writeUInt32BE(H2, 4); ih[8] = 8; ih[9] = 2;
  writeFileSync(path.join(OUT, name + '_lm.png'), Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
  // 網格：每個材質一份。格式見 scripts/hall.gd
  const parts = [], bufs = []; let off = 0;
  const put = (a) => { const b = Buffer.from(a.buffer, a.byteOffset, a.byteLength), o = off; bufs.push(b); off += b.length; return [o, b.length]; };
  const byMat = {}; for (const q of S.quads) (byMat[q.mat] = byMat[q.mat] || []).push(q);
  for (const m in byMat) {
    const p = [], n = [], uv = [], uv2 = [], ix = [];
    for (const q of byMat[m]) {
      const b = p.length / 3, h = q.lv > q.lu;
      for (const [i, j] of [[0, 0], [1, 0], [1, 1], [0, 1]]) {
        const P = V.add(q.o, V.add(V.mul(q.u, i), V.mul(q.v, j))); p.push(...P); n.push(...q.n);
        // 世界座標貼圖（公尺），同一面牆的紋路才會連續
        const a = Math.abs(q.n[1]) > .7 ? [P[0], P[2]] : Math.abs(q.n[0]) > Math.abs(q.n[2]) ? [P[2], P[1]] : [P[0], P[1]]; { const wd = Math.min(q.lu, q.lv) < .6 && /oak|log|mahogany|walnut|deck/.test(q.mat); if (wd) { const l = q.lu > q.lv ? q.u : q.v, k = Math.abs(l[0]) > .5 * V.len(l) ? 0 : Math.abs(l[1]) > .5 * V.len(l) ? 1 : 2, h = Math.abs(q.n[1]) > .7 ? 0 : Math.abs(q.n[0]) > Math.abs(q.n[2]) ? 2 : 0; if (k === h) a.reverse(); } uv.push(...a); }
        uv2.push((q.ax + .5 + i * (q.aw - 1)) / LM, (q.ay + .5 + j * (q.ah - 1)) / LM);
      }
      ix.push(b, b + 2, b + 1, b, b + 3, b + 2);           // Godot 正面＝順時針
    }
    parts.push({ mat: m, kind: 'lm', nv: p.length / 3, p: put(new Float32Array(p)), n: put(new Float32Array(n)), uv: put(new Float32Array(uv)), uv2: put(new Float32Array(uv2)), i: put(new Int32Array(ix)) });
  }
  for (const m in S.meshes) {
    const g = S.meshes[m], nv = g.p.length / 3, c = new Float32Array(nv * 4);
    for (let i = 0; i < nv; i++) for (let k = 0; k < 4; k++) c[i * 4 + k] = Math.sqrt(Math.min(1, out[(g.first + i) * CH + k] / ENC));
    const ix = new Int32Array(g.i.length); for (let i = 0; i < ix.length; i += 3) { ix[i] = g.i[i]; ix[i + 1] = g.i[i + 2]; ix[i + 2] = g.i[i + 1]; }
    parts.push({ mat: m.split(':').pop(), group: m.includes(':') ? m.split(':')[0] : '', kind: 'vtx', nv, p: put(new Float32Array(g.p)), n: put(new Float32Array(g.n)), uv: put(new Float32Array(g.uv)), c: put(c), i: put(ix) });
  }
  const all = Buffer.concat(bufs); S.info.bytes = all.length; writeFileSync(path.join(OUT, name + '.bin'), gzipSync(all, { level: 9 }));
  writeFileSync(path.join(OUT, name + '.json'), JSON.stringify({ enc: ENC, info: S.info, lights: S.lights.map((l) => ({ o: l.o, u: l.u, v: l.v, e: l.e, ...(l.hide ? { h: 1 } : {}) })), parts }));
  console.log(name, 'done', ((Date.now() - t0) / 1000).toFixed(1), 's', (off / 1e6).toFixed(1), 'MB');
}
