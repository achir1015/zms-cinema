"""語音辨識（faster-whisper，在這台電腦離線執行，聲音不會傳到網路上）。
模型不隨程式附帶：管理員在管理網頁「系統設定」按下載（來源 Hugging Face：Systran/faster-whisper-*，MIT 授權）。"""
import base64
import os
import threading

from .settings import data_dir

MODELS = {"base": ("基本（約 145 MB，較快）", 148e6), "small": ("標準（約 485 MB，較準，建議）", 487e6)}
S = {"model": None, "name": "", "state": "", "error": ""}
LOCK = threading.Lock()


def _dir(n):
    return os.path.join(data_dir(), "stt", n)


def installed():
    for n in ("small", "base"):
        if os.path.isfile(os.path.join(_dir(n), ".ok")):
            return n
    return ""


def status():
    n = S["name"]
    out = {"ready": bool(installed()), "model": installed(), "state": S["state"], "error": S["error"],
           "models": [{"id": k, "name": v[0], "installed": os.path.isfile(os.path.join(_dir(k), ".ok"))} for k, v in MODELS.items()]}
    if S["state"] == "download":
        sz = sum(os.path.getsize(os.path.join(r, f)) for r, _, fs in os.walk(_dir(n)) for f in fs if os.path.exists(os.path.join(r, f)))
        out["progress"] = min(99, int(sz * 100 / MODELS[n][1]))
    return out


def download(n):
    if n not in MODELS:
        raise ValueError("沒有這個模型")
    with LOCK:
        if S["state"] == "download":
            return
        S.update(state="download", name=n, error="")

    def run():
        try:
            from faster_whisper import download_model
            os.makedirs(_dir(n), exist_ok=True)
            download_model(n, output_dir=_dir(n))
            open(os.path.join(_dir(n), ".ok"), "w").close()
            S["model"] = None
            S["state"] = ""
        except Exception as e:                                             # noqa: BLE001
            S.update(state="", error="下載失敗：%s" % e)
    threading.Thread(target=run, daemon=True).start()


def text(pcm64):
    if not installed():
        raise ValueError("還沒有語音辨識模型")
    import numpy as np
    a = np.frombuffer(base64.b64decode(pcm64), dtype="<i2").astype("float32") / 32768.0
    if a.size < 3200:
        return ""
    with LOCK:
        if S["model"] is None:
            from faster_whisper import WhisperModel
            S["model"] = WhisperModel(_dir(installed()), device="cpu", compute_type="int8", cpu_threads=max(2, (os.cpu_count() or 4) // 2))
        seg, _ = S["model"].transcribe(a[:16000 * 30], language="zh", beam_size=3, vad_filter=False, condition_on_previous_text=False,
                                       initial_prompt="以下是台灣繁體中文，內容是電影名稱或搜尋關鍵字。")
        return "".join(s.text for s in seg if s.no_speech_prob < .8).strip(" 。，,.")
