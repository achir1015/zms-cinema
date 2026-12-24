"""遠端操作測試用的視窗：把收到的內容寫進指定檔案（只供開發測試，不會打包）。用法：python remote_target.py <輸出檔> [秒數] [標題後綴]"""
import ctypes
import json
import os
import sys
import tkinter as tk

from PIL import Image, ImageDraw, ImageFilter, ImageTk
ctypes.windll.shcore.SetProcessDpiAwareness(2)
W, H = 1120, 680
INK, SUB = "#eef3fa", "#93a4bd"
F = "Microsoft JhengHei UI"


def rr(size, r, top, bottom, rim=70):
    """圓角漸層片（四倍取樣，邊緣平滑、上緣反光）"""
    w, h = size[0] * 3, size[1] * 3
    g = Image.new("RGB", (1, h))
    for y in range(h):
        g.putpixel((0, y), tuple(int(a + (b - a) * y / h) for a, b in zip(top, bottom)))
    m = Image.new("L", (w, h))
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), r * 3, fill=255)
    im = g.resize((w, h)).convert("RGBA")
    e = Image.new("RGBA", (w, h))
    ImageDraw.Draw(e).rounded_rectangle((2, 2, w - 3, h - 3), r * 3, outline=(255, 255, 255, rim), width=4)
    im.alpha_composite(e)
    im.putalpha(m)
    return im.resize(size, Image.LANCZOS)


def scene():
    bg = rr((W, H), 0, (22, 32, 54), (9, 13, 24), 0)
    glow = Image.new("RGBA", (W, H))
    d = ImageDraw.Draw(glow)
    d.ellipse((-200, -260, 520, 260), fill=(46, 120, 220, 90))
    d.ellipse((760, 380, 1360, 900), fill=(232, 150, 60, 60))
    bg.alpha_composite(glow.filter(ImageFilter.GaussianBlur(110)))
    for box, r, a, b in [((40, 40, 1080, 190), 26, (62, 128, 236), (30, 74, 168)), ((40, 220, 1080, 640), 26, (30, 40, 60), (20, 27, 42))]:
        s = Image.new("RGBA", (W, H))
        ImageDraw.Draw(s).rounded_rectangle((box[0], box[1] + 12, box[2], box[3] + 12), r, fill=(0, 0, 0, 170))
        bg.alpha_composite(s.filter(ImageFilter.GaussianBlur(16)))
        bg.alpha_composite(rr((box[2] - box[0], box[3] - box[1]), r, a, b), box[:2])
    return bg.convert("RGB")


r = tk.Tk()
r.title("ZMS 遠端操作測試視窗" + (" " + sys.argv[3] if len(sys.argv) > 3 else ""))
r.geometry("%dx%d+120+90" % (W, H))
r.resizable(False, False)
S = {"btn": 0, "right": 0, "wheel": 0}
c = tk.Canvas(r, width=W, height=H, highlightthickness=0)
c.pack()
IMG = ImageTk.PhotoImage(scene())
c.create_image(0, 0, image=IMG, anchor="nw")
c.create_text(560, 98, text="測試按鈕", font=(F, 26, "bold"), fill="white")
n = c.create_text(560, 146, text="點這裡", font=(F, 13), fill="#d4e3fb")


def hit(e):
    if 40 <= e.x <= 1080 and 40 <= e.y <= 190:
        S["btn"] += 1
        c.itemconfig(n, text="已點 %d 次" % S["btn"])


c.bind("<Button-1>", hit)
c.create_text(72, 250, text="從影廳打進來的文字", font=(F, 13), fill=SUB, anchor="w")
t = tk.Text(r, font=(F, 24), bg="#19212f", fg=INK, insertbackground="#5fd0c8", insertwidth=3, relief="flat", bd=0, highlightthickness=0,
            selectbackground="#2f66c4", spacing1=6, wrap="word")
t.place(x=68, y=280, width=984, height=336)
t.bind("<Button-3>", lambda e: S.update(right=S["right"] + 1))
t.bind("<MouseWheel>", lambda e: S.update(wheel=S["wheel"] + e.delta))


def save():
    x = t.get("1.0", "end-1c").encode("utf-16-le", "surrogatepass").decode("utf-16-le", "replace")
    json.dump(dict(S, text=x), open(sys.argv[1] + ".tmp", "w"))
    try:
        os.replace(sys.argv[1] + ".tmp", sys.argv[1])
    except OSError:
        pass
    r.after(200, save)


save()
r.after(int(float(sys.argv[2]) * 1000) if len(sys.argv) > 2 else 40000, r.destroy)
r.mainloop()
