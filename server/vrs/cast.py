"""投放：把電腦的視窗傳到頭盔（逐格 JPEG），以及手機傳來的網址、文字、照片、影片與遙控。

* 只限區域網路，一律要 6 位配對碼；同一個來源猜錯太多次就暫停 15 分鐘。
* 畫面只在記憶體裡轉送，不存檔。手機傳來的檔案放在暫存資料夾，伺服器關閉時刪除。
"""
import os
import re
import secrets
import shutil
import socket
import struct
import subprocess
import threading
import time

from . import media
from .settings import data_dir

NO_WINDOW = 0x08000000 if os.name == "nt" else 0
LOCK = threading.Lock()
FAILS = {}                       # 來源 IP → [猜錯的時間]
ITEMS = []                       # 手機傳來的項目
FILES = {}                       # 檔案代號 → (路徑, 類型)
STREAMS = {}                     # 目前投放中：{序號: 視窗標題}
WATCH = {}                       # {序號: (視窗代號, 對方位址)}：遠端操作只接受正在看這個視窗的裝置
_seq = [int(time.time()) % 100000000]
LOGGED = set()                   # 已經記過操作紀錄的投放序號
MAX_STREAMS = 6
MAX_UPLOAD = 4 * 1024 ** 3


class CastError(Exception):
    pass


def enabled(st):
    return bool(st.extra.get("cast_on", True))


def control_on(st):
    return enabled(st) and bool(st.extra.get("cast_control", False))


def control(st, wid, evs, ip):
    from . import remote
    if not control_on(st):
        raise CastError("這台電腦沒有開放遠端操作。請在電腦管理網頁「投放」把「遠端操作」改成使用。")
    sid = next((k for k, v in list(WATCH.items()) if v == (wid, ip)), None)
    if sid is None:
        raise CastError("請先投放這個視窗，再操作它")
    if not isinstance(evs, list) or not all(isinstance(e, dict) for e in evs):
        raise CastError("資料格式錯誤")
    try:
        remote.act(wid, evs, ip)
    except remote.RemoteError as e:
        raise CastError(str(e))
    except (TypeError, ValueError):
        raise CastError("資料格式錯誤")
    if sid in LOGGED:
        return ""
    LOGGED.add(sid)
    return STREAMS.get(sid, "")


def code(st):
    c = str(st.extra.get("cast_code") or "")
    if not re.fullmatch(r"\d{6}", c):
        c = new_code(st)
    return c


def new_code(st):
    st.extra["cast_code"] = "%06d" % secrets.randbelow(1000000)
    st.save()
    return st.extra["cast_code"]


def check(st, c, ip):
    if not enabled(st):
        raise CastError("這台電腦關閉了投放功能（管理網頁「投放」可以打開）")
    now = time.time()
    with LOCK:
        f = [t for t in FAILS.get(ip, []) if now - t < 900]
        if len(f) >= 10:
            raise CastError("配對碼錯太多次，請 15 分鐘後再試")
        if secrets.compare_digest(str(c or "").encode(), code(st).encode()):
            FAILS.pop(ip, None)
            return
        if c:
            FAILS[ip] = f + [now]
    raise CastError("配對碼不正確。請看電腦管理網頁「投放」上的 6 位數字。" if c else "請輸入電腦上顯示的 6 位配對碼")


# ------------------------------------------------------------ 視窗清單（Windows）
def windows():
    if os.name != "nt":
        return []
    import ctypes
    from ctypes import wintypes as w
    u, dwm = ctypes.windll.user32, ctypes.windll.dwmapi
    out = []

    @ctypes.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)
    def cb(h, _):
        n = u.GetWindowTextLengthW(h)
        if not n or not u.IsWindowVisible(h) or u.IsIconic(h):
            return True
        if u.GetWindowLongW(h, -20) & 0x80:                                # 工具視窗
            return True
        cl = ctypes.c_int(0)
        dwm.DwmGetWindowAttribute(w.HWND(h), 14, ctypes.byref(cl), 4)      # 其他虛擬桌面／背景的市集 App
        if cl.value:
            return True
        b = ctypes.create_unicode_buffer(n + 1)
        u.GetWindowTextW(h, b, n + 1)
        c = ctypes.create_unicode_buffer(64)
        u.GetClassNameW(h, c, 64)
        r = w.RECT()
        dwm.DwmGetWindowAttribute(w.HWND(h), 9, ctypes.byref(r), ctypes.sizeof(r))
        ww, hh = r.right - r.left, r.bottom - r.top
        if ww < 200 or hh < 150 or c.value in ("Progman", "WorkerW", "Shell_TrayWnd"):
            return True
        if b.value == "資料助秘雙影廳3D電影院":                               # 不投放自己（會變成無限鏡）
            return True
        out.append({"id": str(h), "title": b.value[:120], "w": ww, "h": hh})
        return True

    u.EnumWindows(cb, 0)
    mons = []

    @ctypes.WINFUNCTYPE(w.BOOL, ctypes.c_void_p, ctypes.c_void_p, ctypes.POINTER(w.RECT), w.LPARAM)
    def mcb(_m, _dc, r, _l):
        r = r.contents
        mons.append((r.right - r.left, r.bottom - r.top))
        return True

    u.EnumDisplayMonitors(None, None, mcb, 0)
    for i, (ww, hh) in enumerate(mons):
        out.append({"id": "m%d" % i, "title": "整個螢幕" + (" %d" % (i + 1) if len(mons) > 1 else ""), "w": ww, "h": hh})
    return out


def _ffmpeg_cmd(wid):
    src = "hwnd=%d" % int(wid) if wid.isdigit() else "monitor_idx=%d" % int(wid[1:])
    g = "gfxcapture=%s:max_framerate=24:capture_cursor=1:resize_mode=scale_aspect,hwdownload,format=bgra,scale='trunc(min(1920,iw)/2)*2':-2:flags=fast_bilinear,format=yuvj420p" % src
    return [media.find_ffmpeg(), "-hide_banner", "-loglevel", "error", "-nostdin", "-filter_complex", g,
            # 單執行緒＋passthrough：畫面靜止時最後一格也會立刻送出（多執行緒會先扣住一格）
            "-fps_mode", "passthrough", "-c:v", "mjpeg", "-q:v", "4", "-threads", "1", "-flush_packets", "1", "-f", "mpjpeg", "pipe:1"]


def stream(h, wid):
    """h＝HTTP Handler：200 之後連續送「4 位元組大端長度＋JPEG」，直到對方斷線或視窗關閉。"""
    ws = {x["id"]: x for x in windows()}
    if wid not in ws:
        raise CastError("這個視窗已經關閉或縮到最小")
    if not media.find_ffmpeg():
        raise CastError("找不到擷取元件（FFmpeg），請重新安裝")
    with LOCK:
        if len(STREAMS) >= MAX_STREAMS:
            raise CastError("同時投放的視窗太多")
        _seq[0] += 1
        sid = _seq[0]
        STREAMS[sid] = ws[wid]["title"]
        WATCH[sid] = (wid, h._ip())
    p = subprocess.Popen(_ffmpeg_cmd(wid), stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL,
                         creationflags=NO_WINDOW, bufsize=0)
    h.close_connection = True
    box = {"f": None, "end": False}                                        # 只留最新一格：網路慢時跳格，不會越積越慢
    cv = threading.Condition()

    def pump():
        f = p.stdout
        buf = bytearray()

        def need(n):
            while len(buf) < n:
                d = f.read(65536)
                if not d:
                    raise EOFError
                buf.extend(d)
        try:
            while True:
                while True:
                    i = buf.find(b"\r\n\r\n")
                    if i >= 0:
                        break
                    need(len(buf) + 1)
                m = re.search(rb"(?i)content-length:\s*(\d+)", bytes(buf[:i]))
                if not m:
                    del buf[:i + 4]
                    continue
                n = int(m.group(1))
                need(i + 4 + n)
                jpg = bytes(buf[i + 4:i + 4 + n])
                del buf[:i + 4 + n]
                with cv:
                    box["f"] = jpg
                    cv.notify()
        except (EOFError, OSError, ValueError):
            pass
        with cv:
            box["end"] = True
            cv.notify()

    threading.Thread(target=pump, daemon=True).start()
    try:
        h.send_response(200)
        h.send_header("Content-Type", "application/octet-stream")
        h.send_header("Cache-Control", "no-store")
        h.send_header("Connection", "close")
        h.end_headers()
        h.connection.settimeout(15)
        try:
            h.connection.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        except OSError:
            pass
        last, t0 = b"", 0.0
        while True:
            with cv:
                if box["f"] is None and not box["end"]:
                    cv.wait(2.0)
                f, box["f"] = box["f"], None
                end = box["end"]
            if f is None:
                if end:
                    break
                if last and time.time() - t0 > 1.9:                        # 畫面沒有變化：重送一格，讓對方知道還活著
                    f = last
                else:
                    continue
            h.wfile.write(struct.pack(">I", len(f)) + f)
            last, t0 = f, time.time()
    except OSError:
        pass
    finally:
        p.kill()
        p.wait()
        p.stdout.close()
        with LOCK:
            STREAMS.pop(sid, None)
            WATCH.pop(sid, None)


# ------------------------------------------------------------ 手機
def _tmp():
    d = os.path.join(data_dir(), "phone_tmp")
    os.makedirs(d, exist_ok=True)
    return d


def add_item(kind, text="", title="", url=""):
    if kind not in ("url", "text", "image", "video", "cmd"):
        raise CastError("不支援的內容")
    if kind == "url" and not re.match(r"^https?://\S+$", url):
        raise CastError("網址要以 http:// 或 https:// 開頭")
    if kind == "cmd" and text not in ("toggle", "back", "fwd", "volup", "voldown", "throw"):
        raise CastError("不支援的遙控動作")
    with LOCK:
        _seq[0] += 1
        ITEMS.append({"id": _seq[0], "type": kind, "text": text[:2000], "title": title[:200], "url": url[:2000], "at": time.time()})
        del ITEMS[:-60]
        return _seq[0]


def poll(after):
    now = time.time()
    with LOCK:
        return [{**{k: v for k, v in it.items() if k != "at"}, "age": round(now - it["at"], 1)} for it in ITEMS if it["id"] > after and now - it["at"] < 3600]


def upload(h, name):
    """手機照片／影片：直接把請求內容寫進暫存檔"""
    n = int(h.headers.get("Content-Length") or 0)
    ext = os.path.splitext(name)[1].lower()
    ctype = (h.headers.get("Content-Type") or "").split(";")[0]
    kind = "image" if ctype in ("image/jpeg", "image/png", "image/webp") else "video" if ctype.startswith("video/") or ext in media.EXTS else ""
    if not kind:
        raise CastError("只能傳照片或影片")
    if n <= 0 or n > MAX_UPLOAD:
        raise CastError("檔案太大（上限 4 GB）")
    if shutil.disk_usage(_tmp()).free < n + 2 * 1024 ** 3:
        raise CastError("電腦磁碟空間不足")
    fid = secrets.token_hex(8)
    p = os.path.join(_tmp(), fid + (ext if re.fullmatch(r"\.[a-z0-9]{1,5}", ext) else ""))
    left = n
    try:
        with open(p, "wb") as f:
            while left > 0:
                d = h.rfile.read(min(262144, left))
                if not d:
                    raise CastError("傳送中斷，請再試一次")
                f.write(d)
                left -= len(d)
    except Exception:
        if os.path.isfile(p):
            os.remove(p)
        raise
    FILES[fid] = (p, ctype)
    add_item(kind, title=os.path.splitext(os.path.basename(name))[0], url="/phone/file/" + fid)
    return kind


def clear():
    ITEMS.clear()
    FILES.clear()
    shutil.rmtree(_tmp(), ignore_errors=True)                              # 只刪本程式自己的暫存資料夾


def qr_svg(text):
    import io
    import segno
    b = io.BytesIO()
    segno.make(text, error="m").save(b, kind="svg", scale=6, border=2, xmldecl=False, svgns=True)
    return b.getvalue().decode("utf-8")
