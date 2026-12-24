"""管理伺服器 API 檢查：權限、片單、紀錄、報表、影片分段、投放配對、手機、同步中繼。
用法：python tools/check_api.py（自動用暫存資料夾啟動一份測試伺服器，連接埠 48181／資料庫 4138，結束就停止）"""
import json
import os
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TMP = tempfile.mkdtemp(prefix="zmscinema_test_")
LIB = os.path.join(TMP, "影片")
os.makedirs(os.path.join(LIB, "sub"))
open(os.path.join(LIB, "測試_HSBS.mp4"), "wb").write(bytes(range(256)) * 40)
open(os.path.join(TMP, "secret.mp4"), "wb").write(b"no")
json.dump({"port": 4138, "http_port": 48181, "extra": {"library": LIB, "cast_code": "123456"}}, open(os.path.join(TMP, "settings.json"), "w", encoding="utf-8"))
B = "http://127.0.0.1:48181"
env = dict(os.environ, VRS_DATA_DIR=TMP, VRS_KEY="dev", PYTHONUTF8="1")
srv = subprocess.Popen([sys.executable, "main.py", "--web"], cwd=HERE, env=env, stdin=subprocess.DEVNULL, stdout=open(os.path.join(TMP, "log.txt"), "w"), stderr=subprocess.STDOUT)


def call(p, body=None, tok="", key="", raw=None, head=None):
    h = {"Content-Type": "application/json", "X-Token": tok, "X-Key": key, **(head or {})}
    r = urllib.request.Request(B + p, raw if raw is not None else None if body is None else json.dumps(body).encode(), h)
    try:
        f = urllib.request.urlopen(r, timeout=15)
        d = f.read()
        return f.status, json.loads(d) if "json" in f.headers["Content-Type"] else d
    except urllib.error.HTTPError as e:
        d = e.read()
        return e.code, json.loads(d) if d else {}


def login(uid):
    return call("/api/login", {"uid": uid, "pin": "1234", "device": {"id": "test-api", "platform": "test", "version": "0"}})[1]["token"]


ok = bad = 0


def t(name, cond, info=""):
    global ok, bad
    ok, bad = ok + bool(cond), bad + (not cond)
    print("OK " if cond else "BAD", name, "" if cond else info, flush=True)


def tests():
    a, te, st = login("demo_admin"), login("demo_teacher"), login("demo_s1")
    me = call("/api/me", tok=st)[1]["user"]
    t("會員權限 13 項", len(me["perms"]) == 13 and me["perms"]["FILM"] == 0 and me["perms"]["CAST"] == 1, me)
    t("錯 PIN 擋下", call("/api/login", {"uid": "demo_s1", "pin": "9999"})[0] == 400)
    t("會員不能看片單管理", call("/api/admin/films", tok=st)[0] == 400)
    t("會員、館長不能管帳號", call("/api/admin/users", tok=st)[0] == 400 and call("/api/admin/users", tok=te)[0] == 400)
    t("沒登入不能看紀錄", call("/api/records")[0] == 400)
    t("會員不能看別人紀錄", call("/api/records?uid=demo_s2", tok=st)[0] == 400)
    t("會員不能看報表", call("/api/report", tok=st)[0] == 400 and call("/api/popular", tok=st)[0] == 400)
    P = {"title": "測試片_API", "url": "https://example.org/a.mp4", "fmt": "sbs_half", "lic": "CC0"}
    t("網址錯擋下", call("/api/admin/film", dict(P, url="abc"), te)[0] == 400)
    t("串流平台擋下", call("/api/admin/film", dict(P, url="https://www.youtube.com/watch?v=1"), te)[0] == 400)
    t("館長新增片單", call("/api/admin/film", P, te)[0] == 200)
    row = [x for x in call("/api/admin/films", tok=te)[1]["films"] if x["title"] == "測試片_API"][0]
    t("程式拿得到片單", any(x["title"] == "測試片_API" and x["fmt"] == "sbs_half" for x in call("/api/films")[1]["films"]))
    call("/api/admin/film", dict(P, id=row["id"], active=False), te)
    t("停用後不出現", not call("/api/films")[1]["films"])
    t("刪除片單", call("/api/admin/film/delete", {"id": row["id"]}, te)[0] == 200)
    R = {"rid": "test-api-1", "kind": "watch", "item": "測試片", "score": 60, "total": 100, "at": "2026-12-01 10:00:00"}
    t("上傳紀錄", call("/api/records", {"records": [R]}, st)[1]["saved"] == ["test-api-1"])
    n = len(call("/api/records", tok=st)[1]["records"])
    call("/api/records", {"records": [R]}, st)
    t("重送不重複", len(call("/api/records", tok=st)[1]["records"]) == n)
    rp = call("/api/report", tok=te)[1]["rows"]
    t("報表有時數", [x for x in rp if x["uid"] == "demo_s1"][0]["secs"] >= 60, rp)
    t("熱門影片", call("/api/popular", tok=te)[1]["rows"][0]["n"] > 0)
    t("CSV 匯出權限", call("/api/admin/export.csv", tok=te)[0] == 400 and call("/api/admin/export.csv", tok=a)[0] == 200)
    # 我的影片
    t("我的影片清單", call("/api/library", tok=st)[1]["files"] == [{"name": "測試_HSBS.mp4", "size": 10240}])
    q = urllib.parse.quote("測試_HSBS.mp4")
    t("沒登入不能讀影片", call("/media/" + q)[0] == 401)
    t("影片分段", call("/media/%s?t=%s" % (q, st), head={"Range": "bytes=256-259"}) == (206, b"\0\1\2\3"))
    t("影片結尾分段", call("/media/%s?t=%s" % (q, st), head={"Range": "bytes=-2"})[1] == b"\xfe\xff")
    t("不能跳出資料夾", call("/media/..%2Fsecret.mp4?t=" + st)[0] == 404 and call("/media/../secret.mp4?t=" + st)[0] == 404)
    # 投放、手機
    t("沒有配對碼不能看視窗", call("/api/cast/windows")[0] == 400 and call("/api/cast/windows?code=000000")[0] == 400)
    ws = call("/api/cast/windows?code=123456")
    t("視窗清單", ws[0] == 200 and any(x["id"] == "m0" for x in ws[1]["windows"]), ws)
    t("會員看不到配對碼", call("/api/cast/info", tok=st)[0] == 400)
    t("管理員看得到配對碼與 QR", "<svg" in call("/api/cast/info", tok=a)[1]["qr"])
    t("手機文字", call("/api/phone/send?code=123456", {"type": "text", "text": "海底"})[0] == 200)
    t("手機照片", call("/api/phone/upload?code=123456&name=a.jpg", raw=b"\xff\xd8abc", head={"Content-Type": "image/jpeg"})[1].get("kind") == "image")
    t("手機不能傳程式", call("/api/phone/upload?code=123456&name=a.exe", raw=b"MZ", head={"Content-Type": "application/x-msdownload"})[0] == 400)
    it = call("/api/phone/poll?after=0&code=123456")[1]["items"]
    t("頭盔收到手機項目", [x["type"] for x in it] == ["text", "image"], it)
    t("讀回手機照片", call(it[1]["url"] + "?code=123456") == (200, b"\xff\xd8abc"))
    if os.environ.get("CAST", "1") == "1":
        s = socket.create_connection(("127.0.0.1", 48181), 10)
        s.settimeout(12)
        s.sendall(b"GET /cast/stream?id=m0&code=123456 HTTP/1.1\r\nHost: x\r\n\r\n")
        f = s.makefile("rb")
        h = f.readline()
        while f.readline().strip():
            pass
        fr, t0 = [], time.time()
        try:
            while len(fr) < 12 and time.time() - t0 < 10:
                n = struct.unpack(">I", f.read(4))[0]
                d = f.read(n)
                fr.append(d[:2] == b"\xff\xd8" and d[-2:] == b"\xff\xd9")
        except (OSError, struct.error) as e:
            fr.append(repr(e))
        s.close()
        t("螢幕投放 %d 格／%.1f 秒" % (len(fr), time.time() - t0), b"200" in h and len(fr) > 2 and all(x is True for x in fr), (h, fr))
    for _ in range(12):
        call("/api/cast/windows?code=999999")
    t("猜配對碼會被暫停", "太多次" in call("/api/cast/windows?code=123456")[1].get("error", ""))
    # 語音、同步
    s = call("/api/stt")[1]
    t("語音模型狀態", s["ready"] is False and len(s["models"]) == 2, s)
    t("沒模型時說明清楚", call("/api/stt", {"pcm": ""})[0] == 400)
    room = "ab" * 12
    t("同步中繼", call("/api/sync", {"room": room, "side": "host", "d": "QUJD"})[0] == 200 and call("/api/sync?room=%s&side=host" % room)[1]["d"] == "QUJD")
    t("同步格式錯擋下", call("/api/sync", {"room": "../x", "side": "host", "d": "Q"})[0] == 400)
    t("清除範例資料", "已清除" in call("/api/admin/demo", {"action": "remove"}, key="dev")[1]["message"])


try:
    for _ in range(60):
        time.sleep(1)
        try:
            h = call("/api/hello")[1]
            if h["ready"] or h["error"]:
                break
        except OSError:
            continue
    t("資料庫就緒", h["ready"], h)
    tests()
finally:
    # 先正常關閉測試用的 MariaDB，再停止自己啟動的測試伺服器
    st = json.load(open(os.path.join(TMP, "settings.json"), encoding="utf-8"))
    subprocess.run([os.path.join(st["mariadb_bin"], "mariadb-admin"), "-h127.0.0.1", "-P4138", "-uroot", "-p" + st["password"], "shutdown"], capture_output=True)
    srv.kill()
    srv.wait()
    print(open(os.path.join(TMP, "log.txt"), encoding="utf-8", errors="replace").read()[-1500:])
    time.sleep(1)
    shutil.rmtree(TMP, ignore_errors=True)
print("通過 %d、失敗 %d" % (ok, bad))
sys.exit(bad > 0)
