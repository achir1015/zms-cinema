// 檢查肋骨、岩壁、艙門等曲面的法線是否朝向室內
import { Scene } from '../tools/bake/geo.mjs'; import * as M from '../tools/bake/scenes.mjs';
const orig = Scene.prototype.surf; const name = process.argv[2]; let k = 0;
Scene.prototype.surf = function (mat, nu, nv, f, o = {}) { const m = this.mesh(mat), b = m.p.length; orig.call(this, mat, nu, nv, f, o); if (nu * nv > 20 && !o.wrapU || mat === 'mirror' || mat==='oak' || (mat === 'panel_d' && o.flip)) { let inn = 0, c = 0; const C = name === 'orbit' || name === 'opera' || name === 'starry' ? [0, 5, -3] : [0, 1.6, -.5]; for (let i = b; i < m.p.length; i += 3) { const d = [C[0] - m.p[i], C[1] - m.p[i + 1], C[2] - m.p[i + 2]]; c++; if (d[0] * m.n[i] + d[1] * m.n[i + 1] + d[2] * m.n[i + 2] > 0) inn++; } if (k++ < 400 && inn / c < .5) R[mat + ' ' + nu + 'x' + nv] = (R[mat + ' ' + nu + 'x' + nv] || 0) + 1; } };
const R = {}; M[name](); console.log(name, 'facing away:', JSON.stringify(R));
