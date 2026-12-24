"""遠端操作：頭盔把點選、捲動與打字送回「正在投放的視窗」（Windows SendInput）。

安全限制：
* 預設禁止，只有在這台電腦的管理網頁打開才接受。
* 要配對碼，而且只接受「正在接收這個視窗畫面的同一台裝置」。
* 打字前一定先確認目標視窗在最前面；不在最前面就不送，避免打進別的程式。
* 只有白名單內的按鍵；不能按 Windows 鍵、Alt＋Tab、Ctrl＋Alt＋Del。
"""
import ctypes
import os
import threading
import time
from ctypes import wintypes as w

LOCK = threading.Lock()
KEYS = {"enter": 0x0D, "backspace": 0x08, "tab": 0x09, "esc": 0x1B, "delete": 0x2E, "left": 0x25, "up": 0x26, "right": 0x27, "down": 0x28,
        "home": 0x24, "end": 0x23, "pgup": 0x21, "pgdn": 0x22, "space": 0x20}
CTRL = set("acvxzysfp")
EXT = {0x2E, 0x25, 0x26, 0x27, 0x28, 0x24, 0x23, 0x21, 0x22}
LAST = {"t": 0.0, "ip": ""}


class RemoteError(Exception):
    pass


class _MI(ctypes.Structure):
    _fields_ = [("dx", w.LONG), ("dy", w.LONG), ("mouseData", w.DWORD), ("dwFlags", w.DWORD), ("time", w.DWORD), ("dwExtraInfo", ctypes.c_size_t)]


class _KI(ctypes.Structure):
    _fields_ = [("wVk", w.WORD), ("wScan", w.WORD), ("dwFlags", w.DWORD), ("time", w.DWORD), ("dwExtraInfo", ctypes.c_size_t)]


class _U(ctypes.Union):
    _fields_ = [("mi", _MI), ("ki", _KI)]


class _IN(ctypes.Structure):
    _fields_ = [("type", w.DWORD), ("u", _U)]


def _api():
    u = ctypes.WinDLL("user32", use_last_error=True)
    u.GetForegroundWindow.restype = w.HWND
    u.GetAncestor.restype = w.HWND
    u.GetAncestor.argtypes = [w.HWND, w.UINT]
    u.WindowFromPoint.restype = w.HWND
    u.WindowFromPoint.argtypes = [w.POINT]
    u.SetForegroundWindow.argtypes = [w.HWND]
    u.SetThreadDpiAwarenessContext.argtypes = [ctypes.c_void_p]
    u.SetThreadDpiAwarenessContext.restype = ctypes.c_void_p
    u.SetThreadDpiAwarenessContext(ctypes.c_void_p(-4))           # 用實際像素，縮放 150%／175% 也點得準
    return u


def _send(u, items):
    a = (_IN * len(items))(*items)
    if u.SendInput(len(items), a, ctypes.sizeof(_IN)) != len(items):
        raise RemoteError("Windows 不接受這次輸入（可能是系統管理員權限的視窗或鎖定畫面）")


def _k(vk=0, scan=0, flags=0):
    i = _IN(type=1)
    i.u.ki = _KI(vk, scan, flags | (1 if vk in EXT else 0), 0, 0)
    return i


def _m(u, x, y, flags, data=0):
    vx, vy, vw, vh = (u.GetSystemMetrics(n) for n in (76, 77, 78, 79))
    i = _IN(type=0)
    i.u.mi = _MI(int((x - vx) * 65535 / max(vw - 1, 1)), int((y - vy) * 65535 / max(vh - 1, 1)), data & 0xFFFFFFFF, flags | 0x8000 | 0x4000 | 0x0001, 0, 0)
    return i


def _root(u, h):
    return u.GetAncestor(h, 3) or h                                # 3＝含對話框、選單的最上層擁有者


def _front(u, hwnd):
    """把目標視窗帶到最前面；做不到就回傳 False"""
    if _root(u, u.GetForegroundWindow()) == hwnd:
        return True
    k32 = ctypes.windll.kernel32
    for n in range(3):
        cur = u.GetForegroundWindow()
        me, ft = k32.GetCurrentThreadId(), u.GetWindowThreadProcessId(w.HWND(cur), None) if cur else 0
        if n:
            # Windows 不准背景程式切換視窗時：Alt 中間夾一個沒有作用的鍵，才不會打開目標視窗的選單、吃掉後面的字
            _send(u, [_k(0x12), _k(0xE8), _k(0xE8, 0, 2), _k(0x12, 0, 2)])
        at = bool(ft and ft != me and u.AttachThreadInput(me, ft, True))
        u.BringWindowToTop(w.HWND(hwnd))
        u.SetForegroundWindow(hwnd)
        if at:
            u.AttachThreadInput(me, ft, False)
        for _ in range(15):
            if _root(u, u.GetForegroundWindow()) == hwnd:
                time.sleep(0.12)                                   # 等視窗把鍵盤焦點設好
                return _root(u, u.GetForegroundWindow()) == hwnd
            time.sleep(0.02)
    return False


def _rect(u, wid):
    r = w.RECT()
    if wid.isdigit():
        h = w.HWND(int(wid))
        if not u.IsWindow(h) or u.IsIconic(h):
            raise RemoteError("視窗已經關閉或縮到最小")
        ctypes.windll.dwmapi.DwmGetWindowAttribute(h, 9, ctypes.byref(r), ctypes.sizeof(r))
        return r.left, r.top, r.right, r.bottom
    mons = []

    @ctypes.WINFUNCTYPE(w.BOOL, ctypes.c_void_p, ctypes.c_void_p, ctypes.POINTER(w.RECT), w.LPARAM)
    def cb(_a, _b, p, _c):
        mons.append((p.contents.left, p.contents.top, p.contents.right, p.contents.bottom))
        return True
    u.EnumDisplayMonitors(None, None, cb, 0)
    n = int(wid[1:])
    if n >= len(mons):
        raise RemoteError("找不到這個螢幕")
    return mons[n]


def act(wid, evs, ip=""):
    """evs：[{t:click|drag|wheel|text|key, …}]；座標是畫面上的比例 0～1"""
    if os.name != "nt":
        raise RemoteError("遠端操作只支援 Windows")
    with LOCK:
        u = _api()
        hwnd = int(wid) if wid.isdigit() else 0
        for e in evs[:40]:
            l, t, r, b = _rect(u, wid)
            if hwnd and not _front(u, hwnd):
                raise RemoteError("無法把這個視窗帶到最前面，沒有送出。請在電腦上點一下它再試。")
            k = e.get("t")

            def pt(a, c):
                fx, fy = float(e.get(a, 0)), float(e.get(c, 0))
                if not (0 <= fx <= 1 and 0 <= fy <= 1):
                    raise RemoteError("位置錯誤")
                x, y = min(r - 1, l + int(fx * (r - l))), min(b - 1, t + int(fy * (b - t)))
                if hwnd and _root(u, u.WindowFromPoint(w.POINT(x, y))) != hwnd:
                    raise RemoteError("這個位置被電腦上別的視窗擋住了，沒有點下去")
                return x, y
            if k == "click":
                x, y = pt("x", "y")
                dn, up = (8, 16) if e.get("b") == "right" else (2, 4)
                _send(u, [_m(u, x, y, 0), _m(u, x, y, dn), _m(u, x, y, up)])
            elif k == "drag":
                x, y = pt("x", "y")
                x2, y2 = pt("x2", "y2")
                _send(u, [_m(u, x, y, 0), _m(u, x, y, 2)])
                try:
                    for i in range(1, 13):
                        _send(u, [_m(u, x + (x2 - x) * i / 12, y + (y2 - y) * i / 12, 0)])
                        time.sleep(0.012)
                finally:
                    _send(u, [_m(u, x2, y2, 4)])                   # 一定放開，不會卡在按住
            elif k == "wheel":
                x, y = pt("x", "y")
                d = max(-10, min(10, float(e.get("d", 0))))
                _send(u, [_m(u, x, y, 0), _m(u, x, y, 0x0800, int(d * 120))])
            elif k == "text":
                it = []
                for ch in str(e.get("s", ""))[:500]:
                    if ch == "\n":
                        it += [_k(0x0D), _k(0x0D, 0, 2)]
                    elif ch >= " ":
                        d = ch.encode("utf-16-le")
                        for i in range(0, len(d), 2):
                            c = d[i] | d[i + 1] << 8
                            it += [_k(0, c, 4), _k(0, c, 6)]
                if it:
                    _send(u, it)
            elif k == "key":
                n = str(e.get("k", "")).lower()
                if n.startswith("ctrl+") and n[5:] in CTRL and len(n) == 6:
                    v = ord(n[5:].upper())
                    _send(u, [_k(0x11), _k(v), _k(v, 0, 2), _k(0x11, 0, 2)])
                elif n in KEYS:
                    _send(u, [_k(KEYS[n]), _k(KEYS[n], 0, 2)])
                else:
                    raise RemoteError("不支援這個按鍵")
            else:
                raise RemoteError("不支援的操作")
        LAST.update(t=time.time(), ip=ip)
