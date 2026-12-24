#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""資料助秘雙影廳3D電影院：程式產生所有圖示（原創）。

* 程式圖示：兩面發光銀幕＋立體眼鏡 → icon.png、platform/icon*.png、platform/icon.ico、docs/icon.png、site/icon.png
* App 圖示：assets/icons/<id>.png
用法：python tools/make_art.py
"""
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT = str(ROOT / "assets" / "fonts" / "NotoSansTC.ttf")
ICONS = ROOT / "assets" / "icons"
W = (255, 255, 255, 255)


def font(size, bold=True):
    f = ImageFont.truetype(FONT, size)
    try:
        f.set_variation_by_axes([700 if bold else 400])
    except Exception:
        pass
    return f


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


def vgrad(w, h, top, bottom):
    im = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(im)
    for y in range(h):
        d.line([(0, y), (w, y)], fill=lerp(top, bottom, y / max(1, h - 1)) + (255,))
    return im


def persp(im, quad, S):
    """把圖貼到四邊形（透視）"""
    w, h = im.size
    A, B = [], []
    for (x, y), (u, v) in zip(quad, [(0, 0), (w, 0), (w, h), (0, h)]):
        A += [[x, y, 1, 0, 0, 0, -u * x, -u * y], [0, 0, 0, x, y, 1, -v * x, -v * y]]
        B += [u, v]
    return im.transform((S, S), Image.PERSPECTIVE, np.linalg.solve(np.array(A, float), np.array(B, float)), Image.BICUBIC)


def movie(w, h, warm):
    """銀幕上的畫面：冷色＝星球與星空、暖色＝夕陽海面（原創，程式產生）"""
    y, x = np.mgrid[0:h, 0:w].astype(float)
    x, y = x / h, y / h
    rng = np.random.default_rng(3)
    if warm:
        g = np.clip(y / .62, 0, 1)[..., None]
        c = np.array([.35, .12, .30]) * (1 - g) + np.array([1.0, .55, .16]) * g
        r = np.hypot(x - .62 * w / h, y - .50)
        c = c + np.array([1.0, .75, .4]) * np.exp(-r * r * 16)[..., None]
        c[r < .13] = [1.0, .95, .78]
        sea = y > .62
        n = np.sin(y * 260 + np.sin(x * 21) * 2) * .5 + .5
        k = np.exp(-((x - .62 * w / h) / (.10 + (y - .62) * .5)) ** 2)
        sc = np.array([.22, .08, .16]) + (k * (.35 + .65 * n))[..., None] * np.array([1.0, .6, .25])
        c[sea] = sc[sea]
    else:
        c = np.zeros((h, w, 3)) + np.array([.01, .02, .07])
        for _ in range(170):
            i, j = rng.integers(0, h), rng.integers(0, w)
            c[i:i + 2, j:j + 2] = rng.uniform(.4, 1)
        cx, cy, R = .52 * w / h, .56, .34
        X, Y = (x - cx) / R, (y - cy) / R
        r2 = X * X + Y * Y
        z = np.sqrt(np.clip(1 - r2, 0, 1))
        l = np.clip(-X * .55 - Y * .45 + z * .7, 0, 1)
        t = Y * .9 + X * .25
        band = .5 + .5 * np.sin(t * 13 + np.sin(t * 5 + X * 3) * 1.4)
        pc = (np.array([.18, .45, .85]) * (1 - band[..., None]) + np.array([.75, .90, 1.0]) * band[..., None]) * l[..., None]
        pc += ((1 - z) ** 3)[..., None] * np.array([.3, .7, 1.0]) * .8
        c = np.where((r2 < 1)[..., None], pc, c)
        c += (np.exp(-np.clip(np.sqrt(r2) - 1, 0, 9) * 9) * (r2 >= 1))[..., None] * np.array([.15, .4, .9])
    return Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8)).convert("RGBA")


def app_icon():
    """雙影廳：左右兩面發光的銀幕，前面一副立體眼鏡"""
    S = 1024
    bg = vgrad(S, S, (22, 16, 34), (6, 5, 12))
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.rectangle([60, 190, 500, 560], fill=(50, 130, 255, 190))
    gd.rectangle([524, 190, 964, 560], fill=(255, 130, 50, 190))
    bg = Image.alpha_composite(bg, glow.filter(ImageFilter.GaussianBlur(70)))
    quads = ([(70, 150), (496, 212), (496, 520), (70, 600)], [(528, 212), (954, 150), (954, 600), (528, 520)])
    refl = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    for q, warm in zip(quads, (False, True)):
        m = persp(movie(960, 760, warm), q, S)
        r = m.transpose(Image.FLIP_TOP_BOTTOM)
        lay = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        lay.paste(r, (0, 130))
        refl = Image.alpha_composite(refl, lay)
        bg = Image.alpha_composite(bg, m)
        ImageDraw.Draw(bg).line(q + [q[0]], fill=(235, 240, 255, 150), width=5, joint="curve")
    ra = np.asarray(refl.filter(ImageFilter.GaussianBlur(20))).astype(float)
    yy = np.arange(S)[:, None]
    ra[..., 3] *= np.clip((yy - 560) / 50, 0, 1) * np.clip((980 - yy) / 420, 0, 1) * .42
    bg = Image.alpha_composite(bg, Image.fromarray(ra.astype(np.uint8), "RGBA"))
    # 立體眼鏡
    g = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(g)
    y0, y1 = 610, 860
    d.rounded_rectangle([130, y0, 894, y1 - 60], 60, fill=(245, 246, 250, 255))
    d.rounded_rectangle([130, y0, 500, y1], 84, fill=(245, 246, 250, 255))
    d.rounded_rectangle([524, y0, 894, y1], 84, fill=(245, 246, 250, 255))
    d.pieslice([452, y0 + 120, 572, y0 + 330], 180, 360, fill=(0, 0, 0, 0))
    for x, c1, c2 in ((172, (60, 190, 255), (10, 60, 170)), (566, (255, 110, 90), (170, 16, 30))):
        lens = vgrad(286, 168, c1, c2)
        ld = ImageDraw.Draw(lens)
        sh = Image.new("RGBA", lens.size, (0, 0, 0, 0))
        ImageDraw.Draw(sh).polygon([(30, 168), (130, 0), (196, 0), (96, 168)], fill=(255, 255, 255, 90))
        lens = Image.alpha_composite(lens, sh)
        lm = Image.new("L", lens.size, 0)
        ImageDraw.Draw(lm).rounded_rectangle([0, 0, 285, 167], 56, fill=255)
        g.paste(lens, (x, y0 + 42), lm)
        d.rounded_rectangle([x, y0 + 42, x + 285, y0 + 209], 56, outline=(30, 32, 44, 255), width=8)
    sd = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sd.paste((0, 0, 0, 200), (0, 16), g.split()[3].filter(ImageFilter.GaussianBlur(20)))
    bg = Image.alpha_composite(Image.alpha_composite(bg, sd), g)
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    rm = Image.new("L", (S, S), 0)
    ImageDraw.Draw(rm).rounded_rectangle([0, 0, S - 1, S - 1], 215, fill=255)
    img.paste(bg, (0, 0), rm)
    for p in ("platform", "docs", "site", "server/web"):
        (ROOT / p).mkdir(parents=True, exist_ok=True)
    img.resize((256, 256), Image.LANCZOS).save(ROOT / "icon.png")
    img.resize((512, 512), Image.LANCZOS).save(ROOT / "docs" / "icon.png")
    img.resize((512, 512), Image.LANCZOS).save(ROOT / "site" / "icon.png")
    for s in (16, 32, 48, 64, 128, 180, 192, 256, 512, 1024):
        img.resize((s, s), Image.LANCZOS).save(ROOT / "platform" / f"icon_{s}.png")
    img.save(ROOT / "platform" / "icon.ico", sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    img.resize((256, 256), Image.LANCZOS).save(ROOT / "server" / "web" / "icon.png")


def g_tutor(d, s):
    d.rounded_rectangle([s * .2, s * .24, s * .8, s * .68], s * .1, fill=W)
    d.polygon([(s * .32, s * .66), (s * .3, s * .82), (s * .46, s * .67)], fill=W)
    d.polygon([(s * .43, s * .34), (s * .43, s * .58), (s * .62, s * .46)], fill=(240, 120, 40, 255))


def g_calib(d, s):
    c = s / 2
    for r, w in ((.3, 10), (.18, 10)):
        d.ellipse([c - s * r, c - s * r, c + s * r, c + s * r], outline=W, width=w)
    d.ellipse([c - 12, c - 12, c + 12, c + 12], fill=W)
    for a, b in (((c, s * .12), (c, s * .28)), ((c, s * .72), (c, s * .88)), ((s * .12, c), (s * .28, c)), ((s * .72, c), (s * .88, c))):
        d.line([a, b], fill=W, width=10)


def g_search(d, s):
    d.ellipse([s * .2, s * .2, s * .6, s * .6], outline=W, width=14)
    d.line([(s * .55, s * .55), (s * .78, s * .78)], fill=W, width=20)


def g_account(d, s):
    d.ellipse([s * .36, s * .18, s * .64, s * .46], fill=W)
    d.pieslice([s * .2, s * .5, s * .8, s * 1.1], 180, 360, fill=W)


def g_report(d, s):
    for i, h in enumerate((.3, .5, .4, .62)):
        x = s * (.22 + i * .15)
        d.rounded_rectangle([x, s * (.8 - h), x + s * .1, s * .8], 8, fill=W)
    d.line([(s * .18, s * .82), (s * .82, s * .82)], fill=W, width=8)


def g_settings(d, s):
    c = s / 2
    for i in range(8):
        a = i * math.pi / 4
        x, y = c + math.cos(a) * s * .27, c + math.sin(a) * s * .27
        d.ellipse([x - s * .08, y - s * .08, x + s * .08, y + s * .08], fill=W)
    d.ellipse([c - s * .26, c - s * .26, c + s * .26, c + s * .26], fill=W)
    d.ellipse([c - s * .11, c - s * .11, c + s * .11, c + s * .11], fill=(110, 116, 124, 255))


def g_about(d, s):
    c = s / 2
    d.ellipse([s * .2, s * .2, s * .8, s * .8], outline=W, width=11)
    d.ellipse([c - 13, s * .3, c + 13, s * .3 + 26], fill=W)
    d.rounded_rectangle([c - 11, s * .44, c + 11, s * .7], 8, fill=W)


def g_theater(d, s):
    d.polygon([(s * .14, s * .24), (s * .47, s * .30), (s * .47, s * .56), (s * .14, s * .62)], fill=W)
    d.polygon([(s * .86, s * .24), (s * .53, s * .30), (s * .53, s * .56), (s * .86, s * .62)], fill=(255, 226, 150, 255))
    for i in range(4):
        x = s * (.26 + i * .16)
        d.pieslice([x - s * .06, s * .68, x + s * .06, s * .86], 180, 360, fill=W)


def g_library(d, s):
    d.rounded_rectangle([s * .2, s * .26, s * .8, s * .74], 16, fill=W)
    for i in range(6):
        for y in (.285, .665):
            x = s * (.235 + i * .095)
            d.rounded_rectangle([x, s * y, x + s * .05, s * (y + .05)], 5, fill=(180, 50, 70, 255))
    d.text((s * .5, s * .5), "3D", font=font(int(s * .22)), fill=(180, 50, 70, 255), anchor="mm")


def g_remote(d, s):
    d.polygon([(s * .28, s * .26), (s * .28, s * .60), (s * .56, s * .43)], fill=W)
    for x in (.62, .72):
        d.rounded_rectangle([s * x, s * .27, s * (x + .06), s * .59], 8, fill=W)
    d.rounded_rectangle([s * .22, s * .71, s * .78, s * .75], 8, fill=(255, 255, 255, 140))
    d.ellipse([s * .42, s * .68, s * .52, s * .78], fill=W)


def g_seat(d, s):
    d.rounded_rectangle([s * .32, s * .2, s * .68, s * .56], 34, fill=W)
    for x in (.21, .69):
        d.rounded_rectangle([s * x, s * .42, s * (x + .1), s * .74], 22, fill=W)
    d.rounded_rectangle([s * .30, s * .59, s * .70, s * .75], 18, fill=W)
    d.rectangle([s * .36, s * .75, s * .64, s * .8], fill=(255, 255, 255, 170))


def g_chat(d, s):
    d.rounded_rectangle([s * .16, s * .24, s * .66, s * .56], 40, fill=W)
    d.polygon([(s * .26, s * .54), (s * .24, s * .68), (s * .40, s * .55)], fill=W)
    d.rounded_rectangle([s * .42, s * .47, s * .84, s * .72], 34, fill=(180, 240, 200, 255))
    d.polygon([(s * .70, s * .70), (s * .75, s * .82), (s * .60, s * .71)], fill=(180, 240, 200, 255))
    for i in range(3):
        x = s * (.29 + i * .12)
        d.ellipse([x - 13, s * .385 - 13, x + 13, s * .385 + 13], fill=(30, 130, 90, 255))


def g_cast(d, s):
    d.rounded_rectangle([s * .18, s * .24, s * .82, s * .7], 22, outline=W, width=13)
    d.rectangle([s * .15, s * .44, s * .47, s * .74], fill=(120, 84, 220, 255))
    for r in (.1, .19, .28):
        d.arc([s * (.18 - r), s * (.74 - r), s * (.18 + r), s * (.74 + r)], 270, 360, fill=W, width=14)


def g_ambience(d, s):
    d.pieslice([s * .28, s * .18, s * .72, s * .62], 40, 320 - 60, fill=W)
    d.ellipse([s * .42, s * .14, s * .80, s * .52], fill=(58, 84, 150, 255))
    for x, y in ((.3, .68), (.46, .74), (.62, .66), (.74, .76)):
        d.line([(s * x, s * y), (s * (x - .035), s * (y + .1))], fill=(170, 215, 255, 255), width=12)


def g_sync(d, s):
    d.rounded_rectangle([s * .16, s * .28, s * .56, s * .56], 14, outline=W, width=10)
    d.line([(s * .27, s * .64), (s * .45, s * .64)], fill=W, width=10)
    d.rounded_rectangle([s * .5, s * .5, s * .86, s * .74], 40, fill=W)
    d.ellipse([s * .555, s * .565, s * .655, s * .675], fill=(30, 110, 170, 255))
    d.ellipse([s * .705, s * .565, s * .805, s * .675], fill=(30, 110, 170, 255))
    for r in (.10, .17):
        d.arc([s * (.66 - r), s * (.42 - r), s * (.66 + r), s * (.42 + r)], 290, 355, fill=W, width=9)


APPS = [
    ("tutor", (255, 168, 60), (232, 96, 30), g_tutor),
    ("theater", (190, 60, 80), (90, 14, 40), g_theater),
    ("library", (250, 110, 110), (190, 40, 70), g_library),
    ("search", (110, 220, 160), (20, 150, 110), g_search),
    ("remote", (90, 150, 255), (40, 70, 200), g_remote),
    ("seat", (240, 180, 80), (180, 104, 24), g_seat),
    ("chat", (80, 210, 140), (20, 130, 90), g_chat),
    ("cast", (160, 120, 250), (96, 60, 200), g_cast),
    ("sync", (90, 190, 240), (30, 100, 180), g_sync),
    ("ambience", (80, 110, 180), (24, 34, 84), g_ambience),
    ("calib", (40, 200, 190), (14, 120, 140), g_calib),
    ("account", (130, 150, 180), (70, 86, 120), g_account),
    ("report", (90, 210, 200), (20, 130, 150), g_report),
    ("settings", (168, 174, 182), (100, 106, 116), g_settings),
    ("about", (80, 120, 200), (30, 60, 140), g_about),
]


def t_apps(d, s):
    for i in range(9):
        x, y = s * (.24 + i % 3 * .26), s * (.24 + i // 3 * .26)
        d.ellipse([x - s * .08, y - s * .08, x + s * .08, y + s * .08], fill=W)


def t_pass(d, s):
    d.rounded_rectangle([s * .12, s * .28, s * .88, s * .72], int(s * .16), outline=W, width=int(s * .07))
    d.ellipse([s * .38, s * .38, s * .62, s * .62], fill=W)


def app_icons():
    ICONS.mkdir(parents=True, exist_ok=True)
    s = 512
    for name, a, b, f in APPS:
        im = vgrad(s, s, a, b)
        f(ImageDraw.Draw(im), s)
        hi = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        ImageDraw.Draw(hi).ellipse([-s * .2, -s * .62, s * 1.2, s * .4], fill=(255, 255, 255, 26))
        im = Image.alpha_composite(im, hi)
        m = Image.new("L", (s, s), 0)
        ImageDraw.Draw(m).ellipse([2, 2, s - 3, s - 3], fill=255)
        o = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        o.paste(im, (0, 0), m)
        o.resize((256, 256), Image.LANCZOS).save(ICONS / f"{name}.png")


def tabs():
    for n, f in (("apps", t_apps), ("pass", t_pass), ("user", g_account), ("tutor", g_tutor)):
        im = Image.new("RGBA", (256, 256), (255, 255, 255, 0))
        f(ImageDraw.Draw(im), 256)
        im.resize((128, 128), Image.LANCZOS).save(ICONS / f"tab_{n}.png")


if __name__ == "__main__":
    app_icon()
    app_icons()
    tabs()
    print("ok")
