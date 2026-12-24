"""「我的影片」資料夾與可分段（Range）的檔案傳送：頭盔、電腦版、手機都從這裡看電腦裡的影片。"""
import mimetypes
import os
import re
import subprocess
import sys

from .settings import Settings, data_dir, program_dir

EXTS = (".mp4", ".m4v", ".mkv", ".webm", ".mov", ".avi", ".ts", ".m2ts", ".wmv", ".ogv", ".mpg", ".mpeg")
for _e, _t in ((".mkv", "video/x-matroska"), (".ts", "video/mp2t"), (".m2ts", "video/mp2t"), (".m4v", "video/mp4"), (".heic", "image/heic")):
    mimetypes.add_type(_t, _e)


def library_dir(st: Settings) -> str:
    d = st.extra.get("library") or os.path.join(os.path.expanduser("~"), "Videos" if os.name == "nt" else "Movies", "雙影廳3D電影院")
    try:
        os.makedirs(d, exist_ok=True)
    except OSError:
        d = os.path.join(data_dir(), "我的影片")
        os.makedirs(d, exist_ok=True)
    return d


def library(st: Settings):
    """含子資料夾（最多三層、500 部）"""
    root, out = library_dir(st), []
    for r, ds, fs in os.walk(root):
        rel = os.path.relpath(r, root)
        if rel != "." and rel.count(os.sep) >= 2:
            ds[:] = []
        ds.sort()
        for f in sorted(fs):
            if f.lower().endswith(EXTS) and not f.startswith("."):
                p = os.path.join(r, f)
                try:
                    out.append({"name": os.path.relpath(p, root).replace(os.sep, "/"), "size": os.path.getsize(p)})
                except OSError:
                    continue
                if len(out) >= 500:
                    return out
    return out


def library_file(st: Settings, name: str) -> str:
    """回傳實際路徑；不在資料夾裡（含 ../ 或捷徑跳出去）或不是影片 → 空字串"""
    root = os.path.realpath(library_dir(st))
    p = os.path.realpath(os.path.join(root, name.replace("\\", "/")))
    try:
        ok = os.path.commonpath([root, p]) == root
    except ValueError:
        ok = False
    return p if ok and p.lower().endswith(EXTS) and os.path.isfile(p) else ""


def open_folder(d: str):
    if os.name == "nt":
        os.startfile(d)                                                    # noqa: S606
    else:
        subprocess.Popen(["open" if sys.platform == "darwin" else "xdg-open", d])


def send_file(h, path: str, ctype=""):
    """h＝HTTP Handler。支援 Range，播放器才能跳轉。"""
    size = os.path.getsize(path)
    a, b, code = 0, size - 1, 200
    m = re.fullmatch(r"bytes=(\d*)-(\d*)", (h.headers.get("Range") or "").strip())
    if m and (m.group(1) or m.group(2)):
        if m.group(1):
            a = int(m.group(1))
            b = min(size - 1, int(m.group(2))) if m.group(2) else size - 1
        else:
            a = max(0, size - int(m.group(2)))
        if a >= size or b < a:
            h.send_response(416)
            h.send_header("Content-Range", "bytes */%d" % size)
            h.send_header("Content-Length", "0")
            h.end_headers()
            return
        code = 206
    h.send_response(code)
    h.send_header("Content-Type", ctype or mimetypes.guess_type(path)[0] or "application/octet-stream")
    h.send_header("Accept-Ranges", "bytes")
    h.send_header("Content-Length", str(b - a + 1))
    h.send_header("Access-Control-Allow-Origin", "*")
    if code == 206:
        h.send_header("Content-Range", "bytes %d-%d/%d" % (a, b, size))
    h.end_headers()
    if h.command == "HEAD":
        return
    left = b - a + 1
    try:
        with open(path, "rb") as f:
            f.seek(a)
            while left > 0:
                d = f.read(min(262144, left))
                if not d:
                    break
                h.wfile.write(d)
                left -= len(d)
    except OSError:                                                        # 播放器跳轉或關閉時會中斷連線
        h.close_connection = True


def find_ffmpeg() -> str:
    exe = "ffmpeg.exe" if os.name == "nt" else "ffmpeg"
    here = program_dir()
    for c in (os.environ.get("VRS_FFMPEG", ""), os.path.join(here, "..", exe), os.path.join(here, exe), os.path.join(here, "..", "ffmpeg", exe)):
        if c and os.path.isfile(c):
            return os.path.normpath(c)
    from shutil import which
    return which("ffmpeg") or ""
