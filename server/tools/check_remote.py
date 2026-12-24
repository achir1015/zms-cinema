"""遠端操作檢查：開一個測試視窗，確認禁止、未投放、點選、右鍵、捲動、打字、按鍵。用法：python tools/check_remote.py（需已啟動的伺服器網址與管理金鑰由環境變數提供）"""
import json, os, socket, subprocess, sys, tempfile, time, urllib.error, urllib.request
sys.stdout.reconfigure(encoding="utf-8")
B, PORT = os.environ["URL"], int(os.environ["URL"].rsplit(":", 1)[1])
C = "code=123456"


def call(p, body=None):
    r = urllib.request.Request(B + p, None if body is None else json.dumps(body).encode(), {"X-Key": os.environ["VRS_KEY"]})
    try:
        return 200, json.load(urllib.request.urlopen(r, timeout=15))
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")


bad = 0


def t(n, ok, info=""):
    global bad
    bad += not ok
    print("OK " if ok else "BAD", n, "" if ok else info, flush=True)


out = os.path.join(tempfile.mkdtemp(), "o.json")
p = subprocess.Popen([sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "remote_target.py"), out, "70"])
try:
    time.sleep(2)
    call("/api/cast/set", {"on": True, "control": False})
    ws = call("/api/cast/windows?" + C)[1]
    wid = [x["id"] for x in ws["windows"] if x["title"] == "ZMS 遠端操作測試視窗"][0]
    inp = lambda *ev: call("/api/cast/input?" + C, {"id": wid, "ev": list(ev)})
    t("預設禁止", ws["control"] is False and "沒有開放" in inp({"t": "text", "s": "x"})[1].get("error", ""))
    call("/api/cast/set", {"control": True})
    t("沒在投放就不能操作", "先投放" in inp({"t": "text", "s": "x"})[1].get("error", ""))
    s = socket.create_connection(("127.0.0.1", PORT))
    s.sendall(("GET /cast/stream?id=%s&%s HTTP/1.1\r\nHost: x\r\n\r\n" % (wid, C)).encode())
    s.recv(100)
    st = lambda: (time.sleep(.6), json.load(open(out, encoding="utf-8")))[1]
    r = inp({"t": "click", "x": .5, "y": .2})
    t("點按鈕", st()["btn"] == 1, (r, st()))
    r = inp({"t": "click", "x": .5, "y": .7}, {"t": "text", "s": "你好 Hello 😀"}, {"t": "key", "k": "enter"}, {"t": "text", "s": "第二行x"}, {"t": "key", "k": "backspace"})
    want = "你好 Hello 😀\n第二行"
    t("中英文打字與按鍵", any(st()["text"] == want for _ in range(4)), (r, st()))
    inp({"t": "click", "x": .5, "y": .7, "b": "right"}, {"t": "wheel", "x": .5, "y": .7, "d": -2})
    t("右鍵、捲動", st()["right"] == 1 and st()["wheel"] == -240, st())
    inp({"t": "key", "k": "ctrl+a"}, {"t": "key", "k": "delete"})
    t("全選刪除", any(st()["text"] == "" for _ in range(4)), st())
    for n in range(3):                                         # 別的視窗蓋在上面：要先帶到最前面，字一個都不能少
        cov = subprocess.Popen([sys.executable, "-c", "import tkinter as t;r=t.Tk();r.title('遮住');r.geometry('1100x800+60+60');r.after(100,r.focus_force);r.after(9000,r.destroy);r.mainloop()"])
        time.sleep(1.5)
        inp({"t": "click", "x": .5, "y": .7})
        for ch in "abc":
            r = inp({"t": "text", "s": ch})
        good = any(st()["text"] == "abc" for _ in range(4))
        cov.kill()
        t("被別的視窗蓋住時 第 %d 次" % (n + 1), good, (r, st()))
        inp({"t": "key", "k": "ctrl+a"}, {"t": "key", "k": "delete"})
        time.sleep(.5)
    t("不接受 Windows 鍵", inp({"t": "key", "k": "win"})[0] == 400 and inp({"t": "key", "k": "ctrl+esc"})[0] == 400)
    t("位置超出擋下", inp({"t": "click", "x": 1.5, "y": .5})[0] == 400)
    call("/api/cast/set", {"control": False})
    t("改回禁止立即生效", inp({"t": "text", "s": "x"})[0] == 400 and st()["text"] == "")
    s.close()
finally:
    p.kill()
print("失敗", bad)
