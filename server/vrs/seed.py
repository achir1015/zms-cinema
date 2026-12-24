"""第一次建立資料庫時寫入：單位設定、虛擬測試用範例帳號（與 頭盔端內建的範例帳號相同）、範例觀影紀錄。"""
import json
import random

from . import passwords
from .schema import ROLES

# 範例帳號：網頁密碼 demo123、頭盔 PIN 碼 1234（學習與測試用，管理網頁可一鍵清除）
DEMO_USERS = [
    ("demo_admin", "示範管理員", "admin", "示範"),
    ("demo_teacher", "林曉晴（示範館長）", "teacher", "放映組"),
    ("demo_s1", "王建民（示範會員）", "student", "會員"),
    ("demo_s2", "黃美玲（示範會員）", "student", "會員"),
    ("demo_s3", "陳志豪（示範會員）", "student", "會員"),
    ("guest", "訪客", "guest", ""),
]
DEMO_ITEMS = [("大雄兔 Big Buck Bunny（3D 立體版）", 635), ("帕邁拉古城（左右 3D）", 469), ("太空梭日與夜（左右 3D）", 169)]


def write_perms(db, uid, perms):
    db.exec("DELETE FROM sys_user_perm WHERE uid=%s", (uid,))
    db.exec_many("INSERT INTO sys_user_perm (uid, func, lvl) VALUES (%s,%s,%s)",
                 [(uid, f, int(l)) for f, l in perms.items()])


def seed_demo(db):
    pw = passwords.make("demo123")
    pin = passwords.make("1234")
    for uid, name, role, dept in DEMO_USERS:
        if db.value("SELECT COUNT(*) FROM sys_user WHERE uid=%s", (uid,)):
            continue
        db.exec("INSERT INTO sys_user (uid, name, pw_hash, pin_hash, role, dept, demo) VALUES (%s,%s,%s,%s,%s,%s,1)",
                (uid, name, pw if uid != "guest" else "", pin if uid != "guest" else "", role, dept))
        write_perms(db, uid, ROLES[role][1])
    rng = random.Random(2026)
    rows, cal = [], []
    for uid in ("demo_s1", "demo_s2", "demo_s3"):
        for d in range(8):
            item, total = rng.choice(DEMO_ITEMS)
            rows.append(("demo-%s-%d" % (uid, d), uid, "watch", item, rng.randint(total // 3, total), total,
                         "2026-12-%02d %02d:%02d:00" % (1 + d, 13 + rng.randint(0, 8), rng.randint(0, 59))))
        for d in range(3):
            errs = [round(abs(rng.gauss(1.2, 0.5)), 2) for _ in range(9)]
            cal.append(("demo-c-%s-%d" % (uid, d), uid, "2026-12-%02d 09:%02d:00" % (2 + d * 3, rng.randint(0, 59)),
                        round(sum(errs) / 9, 2), max(errs), json.dumps(errs)))
    db.exec_many("INSERT IGNORE INTO vr_record (rid, uid, kind, item, score, total, at, device_id) "
                 "VALUES (%s,%s,%s,%s,%s,%s,%s,'demo')", rows)
    db.exec_many("INSERT IGNORE INTO eye_calib (rid, uid, at, points, err_deg, max_deg, source, detail, device_id) "
                 "VALUES (%s,%s,%s,9,%s,%s,'sim',%s,'demo')", cal)


def remove_demo(db):
    uids = [r["uid"] for r in db.rows("SELECT uid FROM sys_user WHERE demo=1")]
    for uid in uids:
        db.exec("DELETE FROM sys_user_perm WHERE uid=%s", (uid,))
        db.exec("DELETE FROM sys_session WHERE uid=%s", (uid,))
    db.exec("DELETE FROM vr_record WHERE kind='demo' OR device_id='demo'")
    db.exec("DELETE FROM eye_calib WHERE device_id='demo'")
    db.exec("DELETE FROM cn_film WHERE demo=1")
    db.exec("DELETE FROM sys_user WHERE demo=1")
    return len(uids)


def seed_all(db, first=False):
    if not db.value("SELECT COUNT(*) FROM sys_company"):
        db.exec("INSERT INTO sys_company (id, name) VALUES (1, '資料助秘雙影廳（範例）')")
    if first:
        seed_demo(db)
