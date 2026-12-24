"""由現有 CC0 貼圖與程式雜訊產生可無縫拼貼的材質：原木、淺色皮革、砌石。用法：python tools/make_tex.py"""
import numpy as np, cv2
N = 1024; F = np.float32
def pn(px, py, seed):
    """週期性數值雜訊：橫向 px 格、縱向 py 格"""
    g = np.random.default_rng(seed).random((py, px)).astype(F); y, x = np.mgrid[0:N, 0:N].astype(F); x = x / N * px; y = y / N * py
    i, j = x.astype(int), y.astype(int); s = lambda t: t * t * (3 - 2 * t); fx, fy = s(x - i), s(y - j); a = lambda q, w: g[q % py, w % px]
    return (a(j, i) * (1 - fx) + a(j, i + 1) * fx) * (1 - fy) + (a(j + 1, i) * (1 - fx) + a(j + 1, i + 1) * fx) * fy
def fb(px, py, o, seed): return sum(pn(px * 2 ** i, py * 2 ** i, seed + i) * .5 ** i for i in range(o)) / sum(.5 ** i for i in range(o))
def warp(im, dx, dy): y, x = np.mgrid[0:N, 0:N].astype(F); return cv2.remap(np.pad(im, 64, 'wrap').astype(F), ((x + dx * N) % N + 64).astype(F), ((y + dy * N) % N + 64).astype(F), cv2.INTER_LINEAR)
def wr(n, im): cv2.imencode('.jpg', im.clip(0, 255).astype(np.uint8)[..., ::-1], [1, 92])[1].tofile('assets/tex/%s.jpg' % n); print(n, im.mean((0, 1)).round(0))
def rd(n): return cv2.imdecode(np.fromfile('assets/tex/%s.jpg' % n, np.uint8), 1)[..., ::-1].astype(F)
def nor(n, h, k):
    p = np.pad(h, 1, 'wrap'); dx = (p[1:-1, 2:] - p[1:-1, :-2]) * k; dy = (p[2:, 1:-1] - p[:-2, 1:-1]) * k; v = np.dstack([-dx, dy, np.ones_like(h)]); v /= np.linalg.norm(v, axis=-1, keepdims=True); wr(n, (v * .5 + .5) * 255)
def mix(a, b, t): return np.array(a, F) * (1 - t[..., None]) + np.array(b, F) * t[..., None]
# 原木：沿 v 方向的木紋、樹節、乾裂細縫
y, x = np.mgrid[0:N, 0:N].astype(F) / N; kn = np.zeros((N, N), F); bend = np.zeros((N, N), F); r = np.random.default_rng(4)
for _ in range(5):
    cx, cy, s = r.random(), r.random(), .018 + r.random() * .018; dx = (x - cx + .5) % 1 - .5; dy = (y - cy + .5) % 1 - .5; d = np.hypot(dx, dy * .55); kn = np.maximum(kn, np.clip(1.3 - d / s, 0, 1)); bend += np.sign(dx) * -s * 1.1 * np.exp(-(np.abs(dx) / s / 2.2) ** 1.2 - (dy / s / 3.2) ** 2)
g = warp(fb(24, 1, 5, 10), bend, 0); fine = warp(fb(150, 3, 3, 30), bend, 0); big = fb(4, 2, 3, 50); cr = warp(np.clip(1 - np.abs(fb(30, 1, 1, 70) - .5) * 14, 0, 1) * np.clip((fb(5, 3, 2, 80) - .52) * 9, 0, 1), bend, 0)
t = np.clip((g - .5) * 1.5 + .5, 0, 1); c = mix((176, 126, 80), (120, 78, 44), t) * (.80 + .40 * fine)[..., None] * (.80 + .40 * big)[..., None]
c = c * (1 - kn[..., None] * .62) * (1 - cr[..., None] * .72); wr('log_diff', c); nor('log_nor', fine * .35 + g * .6 - cr * 1.6 - kn * .3, 3.2)
# 淺色皮革：只留皮紋明暗
L = rd('leather_diff').mean(-1); L = L / cv2.GaussianBlur(L, (0, 0), 90); wr('leather_l_diff', np.array([222, 212, 198], F) * np.clip(1 + (L - 1) * .55, .5, 1.12)[..., None])
# 橡木：由木地板去除過飽和的紅橙色並提亮
w = rd('wood_diff'); l = w.mean(-1, keepdims=True); wr('oak_diff', (l + (w - l) * .58) * 1.42 * np.array([1.0, .99, .95], F))
# 岩石：壓低黑白反差、偏灰
s = rd('cliff_diff'); l = s.mean(-1, keepdims=True); q = (l + (s - l) * .45); m = q.mean(); wr('stone_diff', (m + (q - m) * .55) * (128 / m) * np.array([1.0, .97, .93], F))
