"""影廳窗外／露天的 360° 全景（4096×2048）：以 Poly Haven 天空（CC0）與 NASA Blue Marble（公眾領域）為底，離線算繪海面、雪山、極光、銀河。
方向：圖中央＝正前方（-Z），右四分之一處＝右邊（+X）。用法：python tools/make_sky.py sea|snow|earth|galaxy|lake"""
import sys, numpy as np, cv2
VR = 'E:/Meta Quest Pro/zms-vrcenter/assets/sky/'; EARTH = 'E:/meta quest pro 眼動遊戲設計/zms-eyeglobe/assets/earth/day_8k.jpg'
W, H = 4096, 2048; F = np.float32
rng = np.random.default_rng(11)
az = ((np.arange(W, dtype=F) + .5) / W - .5) * 2 * np.pi
el = (.5 - (np.arange(H, dtype=F) + .5) / H) * np.pi
def dirs():
    a, e = np.meshgrid(az, el); c = np.cos(e); return np.dstack([np.sin(a) * c, np.sin(e), -np.cos(a) * c]).astype(F)
def rd(p, fl=cv2.IMREAD_UNCHANGED): return cv2.imdecode(np.fromfile(p, np.uint8), fl)
def hdr(n): im = rd(VR + n + '.hdr').astype(F)[..., ::-1]; return cv2.resize(im, (W, H), interpolation=cv2.INTER_CUBIC).clip(0)
_g = {}
def noise(x, y, seed=0):
    if seed not in _g: g = np.random.default_rng(seed).random((512, 512)).astype(F); _g[seed] = np.pad(g, 2, 'wrap')
    sh = x.shape; x = np.asarray(x, F).reshape(-1, sh[-1]); y = np.asarray(y, F).reshape(-1, sh[-1])
    fx, fy = x - np.floor(x), y - np.floor(y); s = lambda t: t * t * (3 - 2 * t)
    return cv2.remap(_g[seed], (np.floor(x) % 512 + s(fx) + 2).astype(F), (np.floor(y) % 512 + s(fy) + 2).astype(F), cv2.INTER_LINEAR).reshape(sh)
def fbm(x, y, o=6, seed=0, gain=.5):
    r = 0; a = 1; t = 0
    for i in range(o): r = r + a * noise(x * 2 ** i + i * 17.3, y * 2 ** i + i * 9.1, seed + i); t += a; a *= gain
    return r / t
def samp(im, d):
    u = (np.arctan2(d[..., 0], -d[..., 2]) / (2 * np.pi) + .5) * W - .5; v = (.5 - np.arcsin(d[..., 1].clip(-1, 1)) / np.pi) * H - .5
    return cv2.remap(np.pad(im, ((0, 0), (4, 4), (0, 0)), 'wrap'), (u + 4).astype(F), v.astype(F).clip(0, H - 1), cv2.INTER_LINEAR)
def norm(d): return d / np.linalg.norm(d, axis=-1, keepdims=True)
def stars(D, n=16000, k=1.0):
    im = np.zeros((H, W, 3), F); v = rng.normal(size=(n, 3)); v /= np.linalg.norm(v, axis=1)[:, None]
    m = .05 + .9 * rng.random(n) ** 15; t = rng.random(n)
    for (x, y, z), b, q in zip(v, m, t):
        if y < -.2: pass
        px = int((np.arctan2(x, -z) / (2 * np.pi) + .5) * W) % W; py = int((.5 - np.arcsin(y) / np.pi) * H) % H
        c = np.array([1, .9 + .1 * q, .82 + .3 * q]) * b * k; im[py, px] = np.maximum(im[py, px], c)
    g = cv2.GaussianBlur(im, (0, 0), .75) * 2.6
    return g + cv2.GaussianBlur(np.where(im > .5, im, 0), (0, 0), 3) * 5
def clouds(warm):
    c = hdr('day'); c = c / (1 + c); mx, mn = c.max(-1), c.min(-1); w = np.clip((mn - .22) * 2.6, 0, 1) * np.clip(1.4 - (mx - mn) * 5, 0, 1)
    return cv2.GaussianBlur(np.roll(w, 700, 1), (0, 0), 1.2)
def water(sky, D, h, amp, deep, sc=.35, seed=40, refl=1.0):
    y0 = H // 2 + 3; d = D[y0:]; t = h / -d[..., 1]; px, pz = d[..., 0] * t, d[..., 2] * t; out = np.zeros_like(d); dist = np.hypot(px, pz)
    e = np.maximum(.06, dist * .0012); f = lambda x, z: fbm(x * sc, z * sc * 1.6, 5, seed, .55) + .5 * noise(x * .06, z * .09, seed + 9)
    b = f(px, pz); fade = 1 / (1 + dist * .004); a = amp * fade
    n = norm(np.dstack([-(f(px + e, pz) - b) / e * a, np.ones_like(b), -(f(px, pz + e) - b) / e * a]))
    c = np.clip(-(d * n).sum(-1), .02, 1); r = d + 2 * c[..., None] * n; r[..., 1] = np.abs(r[..., 1]) + .002; r = norm(r)
    fr = .02 + .98 * (1 - c) ** 5; s = samp(sky, r); o = sky.copy(); o[y0:] = s * (fr * refl)[..., None] + np.array(deep, F) * (1 - fr)[..., None]
    k = np.exp(-((np.arange(H) - H / 2 - 2) / 5.0) ** 2)[:, None, None]; hz = sky[H // 2 - 8:H // 2 - 7]; return (o * (1 - k * .5) + hz * k * .5).astype(F)
def terrain(sky, height, eye, shade, r0=250., r1=40000., n=900):
    """逐方位往遠處掃，畫出有遮蔽關係的山"""
    R = np.geomspace(r0, r1, n).astype(F); s, c = np.sin(az)[None], -np.cos(az)[None]; X, Z = R[:, None] * s, R[:, None] * c
    h = height(X, Z); e = R * .004 + 4; hx = (height(X + e[:, None], Z) - h) / e[:, None]; hz = (height(X, Z + e[:, None]) - h) / e[:, None]
    ang = np.arctan2(h - eye, R[:, None]); mx = np.maximum.accumulate(ang, 0); col = shade(X, Z, h, hx, hz, R[:, None]); out = sky.copy()
    for x in range(W):
        k = np.searchsorted(mx[:, x], el[::-1], 'left')[::-1]; m = k < n; out[m, x] = col[k[m], x]
    al = cv2.GaussianBlur(out, (0, 0), .7); return al
def save(n, im, k=1.0, sat=1.0):
    im = im * k; l = im.mean(-1, keepdims=True); im = (l + (im - l) * sat).clip(0); im = im * (1 + im / 9) / (1 + im)
    im = np.where(im < .0031308, im * 12.92, 1.055 * im ** (1 / 2.4) - .055); im = im + rng.normal(size=im.shape) * .004
    im = (im.clip(0, 1) * 255).astype(np.uint8); cv2.imencode('.jpg', im[..., ::-1], [1, 90])[1].tofile('assets/sky/%s.jpg' % n); print(n, 'ok', (im / 255.).mean((0, 1)).round(2))
def sundir(a, e): return np.array([np.sin(a) * np.cos(e), np.sin(e), -np.cos(a) * np.cos(e)], F)

def sea():
    D = dirs(); e = D[..., 1]; S = sundir(np.radians(63), np.radians(4.5)); cs = (D * S).sum(-1); up = np.clip(e, 0, 1)
    g = np.exp(-up * 5.5)[..., None]; near = np.clip(cs * .5 + .5, 0, 1) ** 3
    sky = np.array([.10, .17, .40], F) * (1 - g) + g * (np.array([.75, .30, .22], F) * (1 - near[..., None]) + np.array([2.1, .85, .26], F) * near[..., None])
    sky = sky + np.exp((cs - 1) * 60)[..., None] * np.array([2.6, 1.2, .4], F) + np.exp((cs - 1) * 900)[..., None] * np.array([9, 5.5, 2.5], F) + (cs > .99992)[..., None] * 25
    c = clouds(1); under = np.exp(-up * 3.2) * (.35 + 1.4 * near); lit = np.array([2.2, .72, .34], F) * under[..., None] + np.array([.22, .17, .30], F)
    a = c[..., None] * .82; sky = sky * (1 - a) + lit * a
    save('sea', water(sky.astype(F), D, 9., .42, [.012, .035, .055], refl=1.0), .62, 1.05)

def lake():
    D = dirs(); up = np.clip(D[..., 1], 0, 1); S = sundir(np.radians(-28), np.radians(-2)); cs = np.clip((D * S).sum(-1) * .5 + .5, 0, 1); g = np.exp(-up * 4.2)[..., None]; n = (cs ** 4)[..., None]
    sky = np.array([.035, .07, .24], F) * (1 - g) + g * (np.array([.30, .22, .46], F) * (1 - n) + np.array([1.5, .55, .38], F) * n)
    c = clouds(1)[..., None] * .75; sky = sky * (1 - c) + (np.array([.95, .40, .42], F) * (.25 + 1.5 * n) * np.exp(-up * 2.2)[..., None] + np.array([.10, .10, .22], F)) * c
    sky = sky + stars(D, 9000, .9) * np.clip(up * 2 - .25, 0, 1)[..., None] * (1 - c)
    ht = lambda x, z: 2200 * np.clip(fbm(x / 9000 + 3, z / 9000 + 8, 6, 71) - .43, 0, 1) * np.clip((np.hypot(x, z) - 9000) / 9000, 0, 1) - 3
    def sh(x, z, h, hx, hz, r): f = np.exp(-r / 16000)[..., None]; q = np.arctan2(x, -z); w = np.exp(-((q + .49) / .8) ** 2)[..., None]; return (np.array([.02, .025, .06], F) * f + (np.array([.17, .15, .33], F) * (1 - w) + np.array([.75, .33, .33], F) * w) * (1 - f)).astype(F)
    sky = terrain(sky.astype(F), ht, 2., sh, 8000., 60000., 500); save('lake', water(sky, D, 2.2, .035, [.006, .012, .03], .9), .95, 1.05)

def ridge(x, z, seed):
    """多重脊狀雜訊：尖銳的稜線、越高越崎嶇"""
    wx = (fbm(x / 6000, z / 6000, 3, seed + 60) - .5) * 1.1; wz = (fbm(x / 6000 + 9, z / 6000, 3, seed + 70) - .5) * 1.1; r = 0; w = 1; a = .5; f = 1 / 5200.
    for i in range(9):
        n = 1 - np.abs(2 * noise(x * f + wx + i * 7.7, z * f + wz + i * 3.1, seed + i) - 1); n = n * n * w; r = r + n * a; w = np.clip(n * 1.7, 0, 1); a *= .52; f *= 2.07
    return r
def snow():
    D = dirs(); up = np.clip(D[..., 1], 0, 1); a, e = np.meshgrid(az, el)
    sky = np.array([.010, .022, .060], F) + np.exp(-up * 6)[..., None] * np.array([.02, .055, .085], F) + stars(D, 15000, .75) * np.clip(up * 4, 0, 1)[..., None]
    for k, (az0, w, b, hh) in enumerate([(1.2, 1.1, 1.0, .16), (.25, .9, .7, .26), (1.9, .8, .75, .34)]):    # 極光簾幕
        wob = np.sin(a * 3.1 + k) * .07 + (fbm(a * 2.2 + 5 * k, a * 0 + k, 4, 90 + k) - .5) * .30; base = hh + wob; t = e - base
        ray = fbm(a * 26 + 3 * k, e * .8, 4, 95 + k) ** 1.7 * 2.2 + .25; cur = np.where(t > 0, np.exp(-t * 5.2), np.exp(t * 42)) * ray * np.exp(-((a - az0) / w) ** 2) * b
        col = np.array([.06, .95, .42], F) * np.exp(-np.clip(t, 0, 9) * 3)[..., None] + np.array([.50, .12, .62], F) * (1 - np.exp(-np.clip(t, 0, 9) * 3))[..., None]; sky = sky + cur[..., None] * col * .55
    L = sundir(np.radians(20), np.radians(38))
    forest = lambda x, z: np.clip((fbm(x / 700 + 3, z / 700, 4, 66) - .42) * 7, 0, 1)
    def spike(x, z): a, b = x * .83 + z * .56 + 34 * noise(x / 41, z / 41, 81) + 8 * noise(x / 11, z / 11, 83), z * .83 - x * .56 + 34 * noise(x / 41 + 7, z / 41, 82) + 8 * noise(x / 11, z / 11 + 5, 84); return cone(a, b)
    def cone(x, z): return np.clip(1 - 2.3 * np.hypot((x / 9) % 1 - .5 + .3 * (noise(np.floor(x / 9), np.floor(z / 9), 68) - .5), (z / 9) % 1 - .5), 0, 1) * (.55 + .6 * noise(np.floor(x / 9) + 5, np.floor(z / 9), 69))
    def base(x, z): r = np.hypot(x, z); return ridge(x, z, 5) * 3300 * np.clip((r - 2300) / 8000, 0, 1) - 300 * np.clip((9000 - r) / 9000, 0, 1) + 90 * fbm(x / 900, z / 900, 4, 33)
    def ht(x, z): h = base(x, z); return h + 23 * spike(x, z) * forest(x, z) * (h < 700) * (np.hypot(x, z) < 6000)
    def sh(x, z, h, hx, hz, r):
        e = r * .004 + 4; b0 = base(x, z); bx = (base(x + e, z) - b0) / e; bz = (base(x, z + e) - b0) / e; n = norm(np.dstack([-bx, np.ones_like(bx), -bz])); d = np.clip((n * L).sum(-1), 0, 1)
        rock = np.clip((np.hypot(bx, bz) - 1.0 + .7 * (fbm(x / 130, z / 130, 4, 61) - .5)) * 3, 0, 1)[..., None]; al = np.array([.82, .87, .94], F) * (1 - rock) + np.array([.09, .10, .12], F) * rock
        tr = np.maximum(np.where(r < 6000, np.clip((h - b0) / 5, 0, 1), 0), forest(x, z) * (b0 < 700) * (.45 + .5 * np.clip((r - 500) / 1500, 0, 1)))[..., None]; al = al * (1 - tr) + np.array([.030, .042, .042], F) * tr + (np.clip((h - b0) / 23 - .55, 0, 1) * np.exp(-r / 1100))[..., None] * .6
        c = al * (d[..., None] * np.array([.32, .40, .54], F) + np.array([.025, .060, .075], F)); f = np.exp(-r / 24000)[..., None]; return (c * f + np.array([.030, .070, .100], F) * (1 - f)).astype(F)
    save('snow', terrain(sky.astype(F), ht, 40., sh, 160., 40000., 1100), 1.55, 1.05)

def milky(D, k=1.0):
    n = norm(np.array([.55, .52, .65], F)); ax = norm(np.array([0, 1, 0], F) - n * n[1]); ay = np.cross(n, ax); h = (D * n).sum(-1); q = np.arctan2((D * ay).sum(-1), (D * ax).sum(-1))
    x, y = q * 3, h * 9; h = (h + (fbm(q * 4, h * 6, 5, 170) - .5) * .16) * 1.35; f = fbm(x * 2.0 + 40, y * 2 + 9, 7, 120); band = np.exp(-(h / .17) ** 2) * (.10 + 3.2 * np.clip(f - .28, 0, 1)) * (.55 + .75 * np.cos(q * .5) ** 2)
    du = np.clip((fbm(x * 1.6 + 7, y * 2.6 + 3, 7, 140) - .455) * 7, 0, 1) * np.exp(-(h / .11) ** 2); fine = noise(x * 210, y * 210, 7) ** 14 * 2.5
    c = band[..., None] * (np.array([.36, .33, .40], F) + np.exp(-(h / .06) ** 2)[..., None] * np.array([.75, .48, .22], F)) * (1 - du[..., None] * .86) + (band * fine * (1 - du))[..., None]
    red = np.clip(fbm(x * 2.4 + 70, y * 2.4, 5, 160) - .60, 0, 1) * np.exp(-(h / .12) ** 2); return (c + red[..., None] * np.array([1.3, .22, .40], F)) * k
def galaxy():
    D = dirs(); up = np.clip(D[..., 1], 0, 1); sky = np.array([.004, .007, .018], F) + np.exp(-up * 9)[..., None] * np.array([.030, .036, .050], F) + milky(D, .62) + stars(D, 24000, .85)
    def ht(x, z): r = np.hypot(x, z); return ridge(x + 900, z, 15) * 1700 * np.clip((r - 2500) / 9000, 0, 1) - 60 + 8 * fbm(x / 60, z / 60, 5, 44)
    def sh(x, z, h, hx, hz, r): n = norm(np.dstack([-hx, np.ones_like(hx), -hz])); f = np.exp(-r / 13000)[..., None]; return ((.35 + n[..., 1:2]) * np.array([.0035, .0042, .0065], F) * (.7 + fbm(x / 90, z / 90, 4, 77)[..., None]) * f + np.array([.022, .028, .042], F) * (1 - f)).astype(F)
    save('galaxy', terrain(sky.astype(F), ht, 25., sh, 400., 40000., 700), 1.7, 1.12)

def earth():
    D = dirs(); R0, alt = 6371., 760.; tilt = np.radians(38); ct, st = np.cos(tilt), np.sin(tilt); up = np.array([-st * .9, ct, -st * .44], F); up /= np.linalg.norm(up); cu = (D * up).sum(-1); r = R0 + alt; S = norm(np.array([.75, .50, .15], F))
    b = r * cu; disc = b * b - (r * r - R0 * R0); hit = (disc > 0) & (cu < 0); t = np.where(hit, -b - np.sqrt(np.maximum(disc, 0)), 0); P = up * r + D * t[..., None]; N = P / R0
    a1 = np.radians(-28); lat0, lon0 = np.radians(20), np.radians(122); xx = norm(np.cross(np.array([0, 0, 1.]), up)); zz = np.cross(up, xx); nx, nz, ny = (N * xx).sum(-1), (N * zz).sum(-1), (N * up).sum(-1); nx, nz = nx * np.cos(a1) - nz * np.sin(a1), nx * np.sin(a1) + nz * np.cos(a1)
    lat = np.arcsin((ny * np.sin(lat0) + nz * np.cos(lat0)).clip(-1, 1)); lon = lon0 + np.arctan2(nx, ny * np.cos(lat0) - nz * np.sin(lat0)); T = rd(EARTH, 1)[..., ::-1]; th, tw = T.shape[:2]
    c = cv2.remap(T, (((lon / (2 * np.pi) + .5) % 1) * (tw - 1)).astype(F), ((.5 - lat / np.pi) * (th - 1)).astype(F), cv2.INTER_CUBIC).astype(F) / 255; c = c ** 2.2
    X, Y = lon * 26, lat * 26; w = fbm(X * .5, Y * .5, 4, 210); q = fbm(X * .7 + w * 3.0, Y * 1.0 + w * 2.2, 9, 220, .56); cl = np.clip((q - .50) * 6.0, 0, 1) ** 1.15; sh = np.clip((fbm((X - .05) * .7 + w * 3.0, (Y + .05) * 1.0 + w * 2.2, 7, 220, .56) - .50) * 6.0, 0, 1)
    nl = np.clip((N * S).sum(-1) * 1.1 + .06, 0, 1); hv = norm(S - D); sp = np.clip((N * hv).sum(-1), 0, 1) ** 120 * (c[..., 2] > c[..., 0] * 1.5) * 1.6
    g = c * 1.5 * (1 - sh[..., None] * .45); g = g * (1 - cl[..., None]) + cl[..., None] * np.array([.92, .95, 1.0], F) * (.65 + .5 * q[..., None]); g = g + (sp * (1 - cl))[..., None] * np.array([1, .9, .7], F)
    vw = np.clip(-(N * D).sum(-1), 0, 1); at = (1 - vw) ** 3.2; g = g * nl[..., None] * (1 - at[..., None] * .72) + (at * nl)[..., None] * np.array([.24, .50, 1.05], F) * .9
    lim = np.sqrt(np.maximum(0, r * r * (1 - cu * cu))) - R0; gl = np.where(cu < 0, np.exp(-np.maximum(lim, 0) / 32.), 0); nn = norm(D * (-b)[..., None] + up * r); ln = np.clip((nn * S).sum(-1) * 1.3 + .1, 0, 1)
    sky = milky(D, .10) + stars(D, 11000, .55); sky = sky + (gl * ln)[..., None] * np.array([.22, .52, 1.25], F) * 1.1
    m = cv2.GaussianBlur(hit.astype(F), (0, 0), .8)[..., None]; save('earth', (sky * (1 - m) + g * m).astype(F), 1.25, 1.12)

{'sea': sea, 'snow': snow, 'earth': earth, 'galaxy': galaxy, 'lake': lake}[sys.argv[1]]()
