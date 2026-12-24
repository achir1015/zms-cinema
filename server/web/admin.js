// 資料助秘雙影廳3D電影院管理伺服器 — 管理網頁（片單、投放、帳號與權限、觀影紀錄與報表、眼動校正、頭盔裝置、單位與系統設定、操作紀錄）
"use strict";
const S = { key: "", token: "", me: null, meta: null, tab: "home", hello: null };
const $ = (s, el = document) => el.querySelector(s);
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

(function init() {
  const q = new URLSearchParams(location.search);
  if (q.get("k")) { sessionStorage.setItem("vrs_k", q.get("k")); history.replaceState(null, "", location.pathname); }
  S.key = sessionStorage.getItem("vrs_k") || "";
  S.token = localStorage.getItem("vrs_t") || "";
  $("#btnOut").onclick = logout;
  boot();
})();

async function api(path, body) {
  const h = { "Content-Type": "application/json" };
  if (S.key) h["X-Key"] = S.key;
  if (S.token) h["X-Token"] = S.token;
  const r = await fetch(path, body === undefined ? { headers: h } : { method: "POST", headers: h, body: JSON.stringify(body) });
  const j = await r.json().catch(() => ({ error: "伺服器沒有回應" }));
  if (!r.ok) throw new Error(j.error || "錯誤 " + r.status);
  return j;
}

function toast(msg, err) {
  const t = $("#toast");
  t.textContent = msg; t.className = "show" + (err ? " err" : "");
  clearTimeout(t._h); t._h = setTimeout(() => (t.className = ""), err ? 5000 : 2600);
}

async function boot() {
  try {
    S.hello = await api("/api/hello");
  } catch (e) { $("#main").innerHTML = `<div class="card">${esc(e.message)}</div>`; return; }
  const h = S.hello;
  $("#foot").textContent = `${h.app} ${h.version}　${h.credit}`;
  if (!h.ready) {
    $("#main").innerHTML = `<div class="card"><h3>${h.error ? "資料庫無法啟動" : "資料庫啟動中…"}</h3><p class="muted">${esc(h.error || "第一次使用要建立資料庫，大約 10～30 秒。")}</p></div>`;
    if (!h.error) setTimeout(boot, 1500);
    return;
  }
  $("#company").textContent = h.company;
  S.meta = await api("/api/meta");
  if (h.need_setup && S.key) return setup();
  try {
    const m = await api("/api/me");
    S.me = m.user;
  } catch { S.me = null; }
  if (!S.me) return loginForm();
  $("#who").textContent = S.me.local ? "本機管理員（伺服器電腦）" : `${S.me.name}（${S.me.role_name || ""}）`;
  $("#btnOut").hidden = !!S.me.local;
  nav();
}

function can(func, lvl = 1) { return S.me && (S.me.local || (S.me.perms[func] || 0) >= lvl); }

function nav() {
  const tabs = [["home", "總覽"], ["films", "🎬 片單", "FILM", 1], ["cast", "📺 投放", "USER", 2], ["records", "觀影紀錄"], ["report", "觀影報表", "REPT", 1], ["calib", "👁 眼動校正"], ["users", "帳號與權限", "USER", 2],
    ["devices", "頭盔裝置", "USER", 2], ["company", "單位設定", "USER", 2], ["system", "系統設定", "USER", 2], ["audit", "操作紀錄", "USER", 2], ["own", "我的密碼"]];
  $("#nav").innerHTML = "";
  for (const [id, name, f, l] of tabs) {
    if (f && !can(f, l)) continue;
    if (id === "own" && S.me.local) continue;
    const b = document.createElement("button");
    b.textContent = name; b.className = S.tab === id ? "on" : "";
    b.onclick = () => {
      S.tab = id; nav();
    };
    $("#nav").appendChild(b);
  }
  ({ home, films, cast, calib, users, records, report, devices, company, system, audit, own })[S.tab]().catch((e) => toast(e.message, true));
}

// ------------------------------------------------------------ 第一次使用、登入
function setup() {
  $("#main").innerHTML = `<div class="card login" style="max-width:620px">
    <h2>歡迎使用！先建立您的管理員帳號</h2>
    <p class="muted">資料庫已自動建立，裡面有「虛擬測試用範例帳號」（示範管理員、館長、會員，網頁密碼 demo123、頭盔 PIN 碼 1234，含範例觀影紀錄），可以先拿來練習。正式使用請建立自己的管理員帳號。</p>
    <div class="row"><label class="f" style="flex:1">機構名稱<input id="sCo" value="${esc(S.hello.company)}"></label></div>
    <div class="row"><label class="f">帳號（英文數字）<input id="sUid" value="admin"></label><label class="f" style="flex:1">姓名<input id="sName" placeholder="例如 吳主任"></label></div>
    <div class="row"><label class="f">網頁密碼<input id="sPw" type="text" class="pw" autocomplete="off" spellcheck="false"></label><label class="f">頭盔 PIN 碼（4～6 位數字）<input id="sPin" inputmode="numeric" maxlength="6"></label></div>
    <button id="sGo">建立並開始使用</button></div>`;
  $("#sGo").onclick = async () => {
    try {
      await api("/api/setup", { company: $("#sCo").value, uid: $("#sUid").value, name: $("#sName").value || $("#sUid").value, pw: $("#sPw").value, pin: $("#sPin").value });
      toast("管理員帳號已建立"); boot();
    } catch (e) { toast(e.message, true); }
  };
}

function loginForm() {
  $("#nav").innerHTML = ""; $("#who").textContent = ""; $("#btnOut").hidden = true;
  $("#main").innerHTML = `<div class="card login"><h2>登入管理網頁</h2>
    <p class="muted">請用有「使用報表」或「帳號管理」權限的帳號登入。會員也可以登入看自己的觀影紀錄。</p>
    <div class="row"><label class="f" style="flex:1">帳號<input id="lUid" autocomplete="username"></label></div>
    <div class="row"><label class="f" style="flex:1">密碼<input id="lPw" type="text" class="pw" autocomplete="off" spellcheck="false"></label></div>
    <button id="lGo">登入</button></div>`;
  const go = async () => {
    try {
      const r = await api("/api/login", { uid: $("#lUid").value, pw: $("#lPw").value });
      S.token = r.token; localStorage.setItem("vrs_t", r.token); S.tab = "home"; boot();
    } catch (e) { toast(e.message, true); }
  };
  $("#lGo").onclick = go;
  $("#lPw").onkeydown = (e) => e.key === "Enter" && go();
}

async function logout() {
  try { await api("/api/logout", {}); } catch { /* 已失效 */ }
  S.token = ""; localStorage.removeItem("vrs_t"); boot();
}

// ------------------------------------------------------------ 總覽
async function home() {
  const h = S.hello;
  let stats = "";
  if (can("REPT")) {
    const s = await api("/api/stats");
    stats = `<div class="grid" style="margin-bottom:16px">
      <div class="stat">啟用帳號<b>${s.users}</b></div><div class="stat">觀影紀錄<b>${s.records}</b></div>
      <div class="stat">總觀影時數<b>${s.hours}</b></div><div class="stat">眼動校正<b>${s.calibs}</b></div><div class="stat">單位片單<b>${s.films}</b></div><div class="stat">今天觀影<b>${s.today}</b></div><div class="stat">頭盔裝置<b>${s.devices}</b><span class="muted">目前連線 ${s.online} 台</span></div></div>`;
  }
  $("#main").innerHTML = `<h2>總覽</h2>${stats}
    <div class="card"><h3>Quest Pro 怎麼連到這台電腦</h3>
      <ol><li>Quest Pro 和這台電腦連到<b>同一個 Wi-Fi／區網</b>。</li>
      <li>這個管理視窗保持開著（可以縮小）。第一次開啟時若 Windows 防火牆詢問，請按「允許」（私人網路）。</li>
      <li>戴上 Quest Pro 開啟「資料助秘雙影廳3D電影院」，在主畫面點「帳號」，會自動找到伺服器；點自己的名字、用數字鍵盤輸入 PIN 碼即可登入。</li>
      <li>找不到時可手動輸入這台電腦的位址：</li></ol>
      <p class="ips">${h.ips.map((ip) => `<code>${esc(ip)}:${h.port}</code>`).join(" ") || "（目前沒有區網位址）"}</p>
      <p class="muted">沒有網路時頭盔端也能用：觀影紀錄先存在頭戴裝置裡，下次連上伺服器自動補傳。</p></div>
    <div class="card"><h3>資料庫</h3><p>MariaDB ${esc(h.db.host)}:${h.db.port}／資料庫 ${esc(h.db.database)}（程式開啟時自動啟動、關閉時自動停止）</p>
      ${can("USER", 2) ? `<button id="bBk">立即備份資料庫</button> <button class="warm" id="bDemo">建立範例帳號與紀錄</button> <button class="gray" id="bDemoX">清除範例資料</button>` : ""}</div>`;
  if (can("USER", 2)) {
    $("#bBk").onclick = async () => { try { const r = await api("/api/admin/backup", {}); toast("已備份到 " + r.file); } catch (e) { toast(e.message, true); } };
    $("#bDemo").onclick = async () => { try { toast((await api("/api/admin/demo", { action: "seed" })).message); } catch (e) { toast(e.message, true); } };
    $("#bDemoX").onclick = async () => {
      if (!confirm("清除所有範例帳號（demo_ 開頭與訪客）、範例觀影紀錄與範例片單？自己建立的帳號與紀錄不受影響。")) return;
      try { toast((await api("/api/admin/demo", { action: "remove" })).message); } catch (e) { toast(e.message, true); }
    };
  }
}

// ------------------------------------------------------------ 帳號與權限
async function users() {
  const { users } = await api("/api/admin/users");
  const lv = (n) => ["—", "使用", "維護"][n] || "—";
  $("#main").innerHTML = `<h2>帳號與權限</h2>
    <div class="row"><button id="bNew">＋ 新增帳號</button><span class="muted">頭盔裡用「點名字＋PIN 碼」登入；管理網頁用帳號＋密碼登入。</span></div>
    <div class="card" style="overflow:auto"><table><thead><tr><th>帳號</th><th>姓名</th><th>角色</th><th>單位</th><th>狀態</th><th>紀錄</th><th>最近登入</th><th></th></tr></thead><tbody>
    ${users.map((u) => `<tr><td>${esc(u.uid)}</td><td>${esc(u.name)}</td><td>${esc(u.role_name)}</td><td>${esc(u.dept)}</td>
      <td>${u.active ? "" : '<span class="tag off">停用</span>'} ${u.demo ? '<span class="tag demo">範例</span>' : ""} ${u.has_pin ? "" : '<span class="tag off">無 PIN</span>'}</td>
      <td>${u.records}</td><td class="muted">${esc(u.last_login || "")}</td>
      <td><button class="small" data-e="${esc(u.uid)}">修改</button></td></tr>`).join("")}</tbody></table></div>
    <div class="card"><h3>功能權限一覽</h3><div style="overflow:auto"><table class="perm"><thead><tr><th>帳號</th>${S.meta.funcs.map((f) => `<th title="${esc(f.desc)}">${esc(f.name)}</th>`).join("")}</tr></thead>
    <tbody>${users.map((u) => `<tr><td>${esc(u.name)}</td>${S.meta.funcs.map((f) => `<td>${lv(u.perms[f.code])}</td>`).join("")}</tr>`).join("")}</tbody></table></div></div>`;
  $("#bNew").onclick = () => editUser(null);
  document.querySelectorAll("[data-e]").forEach((b) => (b.onclick = () => editUser(users.find((u) => u.uid === b.dataset.e))));
}

function editUser(u) {
  const isNew = !u;
  u = u || { uid: "", name: "", role: "student", dept: "", active: 1, perms: { ...S.meta.roles.student.perms } };
  const d = document.createElement("dialog");
  const roleOpts = Object.entries(S.meta.roles).map(([k, r]) => `<option value="${k}" ${k === u.role ? "selected" : ""}>${r.name}</option>`).join("");
  d.innerHTML = `<div class="hd">${isNew ? "新增帳號" : "修改帳號 " + esc(u.uid)}</div><div class="bd">
    <div class="row"><label class="f">帳號<input id="eUid" value="${esc(u.uid)}" ${isNew ? "" : "disabled"}></label>
      <label class="f" style="flex:1">姓名<input id="eName" value="${esc(u.name)}"></label>
      <label class="f">單位<input id="eDept" value="${esc(u.dept)}"></label></div>
    <div class="row"><label class="f">角色範本<select id="eRole">${roleOpts}</select></label>
      <label class="f">網頁密碼${isNew ? "（空白＝同 PIN 碼）" : "（空白＝不變）"}<input id="ePw" type="text" class="pw" autocomplete="off" spellcheck="false"></label>
      <label class="f">頭盔 PIN 碼${isNew ? "（空白＝1234）" : "（空白＝不變）"}<input id="ePin" inputmode="numeric" maxlength="6"></label>
      <label class="f">狀態<select id="eAct"><option value="1">啟用</option><option value="0" ${u.active ? "" : "selected"}>停用</option></select></label></div>
    <h3>功能權限 <span class="muted" style="font-size:14px">（換角色範本會套用預設值，之後可逐項調整）</span></h3>
    <table class="perm"><thead><tr><th>功能</th><th>無</th><th>使用</th><th>維護</th></tr></thead><tbody>
    ${S.meta.funcs.map((f) => `<tr><td>${esc(f.name)}<br><span class="muted" style="font-size:13px">${esc(f.desc)}</span></td>${[0, 1, 2].map((l) => `<td><input type="radio" name="p_${f.code}" value="${l}" ${+u.perms[f.code] === l ? "checked" : ""}></td>`).join("")}</tr>`).join("")}
    </tbody></table></div>
    <div class="ft">${isNew ? "" : '<button class="bad" id="eDel" style="margin-right:auto">刪除帳號</button>'}<button class="gray" id="eNo">取消</button><button id="eOk">儲存</button></div>`;
  document.body.appendChild(d); d.showModal();
  const setPerms = (p) => S.meta.funcs.forEach((f) => (d.querySelector(`[name=p_${f.code}][value="${p[f.code] || 0}"]`).checked = true));
  $("#eRole", d).onchange = () => setPerms(S.meta.roles[$("#eRole", d).value].perms);
  $("#eNo", d).onclick = () => d.remove();
  if (!isNew) $("#eDel", d).onclick = async () => {
    if (!confirm(`刪除帳號 ${u.uid}？（有觀影紀錄的帳號請改成「停用」）`)) return;
    try { await api("/api/admin/user/delete", { uid: u.uid }); d.remove(); toast("已刪除"); users(); } catch (e) { toast(e.message, true); }
  };
  $("#eOk", d).onclick = async () => {
    const perms = {};
    S.meta.funcs.forEach((f) => (perms[f.code] = +d.querySelector(`[name=p_${f.code}]:checked`).value));
    try {
      await api("/api/admin/user", { is_new: isNew, uid: $("#eUid", d).value.trim(), name: $("#eName", d).value, dept: $("#eDept", d).value,
        role: $("#eRole", d).value, pw: $("#ePw", d).value, pin: $("#ePin", d).value, active: $("#eAct", d).value === "1", perms });
      d.remove(); toast("已儲存"); users();
    } catch (e) { toast(e.message, true); }
  };
}

// ------------------------------------------------------------ 觀影紀錄
const KINDS = { watch: "觀影", calib: "眼動校正" };
const hms = (t) => { t = Math.max(0, Math.round(+t || 0)); const h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, x = String(t % 60).padStart(2, "0"); return h ? `${h}:${String(m).padStart(2, "0")}:${x}` : `${m}:${x}`; };

async function records() {
  const all = can("REPT");
  let opts = "";
  if (all) {
    const r = await api("/api/report");
    opts = `<label class="f">使用者<select id="fUid"><option value="">全部</option>${r.rows.map((x) => `<option value="${esc(x.uid)}">${esc(x.name)}</option>`).join("")}</select></label>`;
  }
  $("#main").innerHTML = `<h2>觀影紀錄</h2><div class="row">${opts}
    <label class="f">類別<select id="fKind"><option value="">全部</option>${Object.entries(KINDS).map(([k, v]) => `<option value="${k}">${v}</option>`).join("")}</select></label>
    <label class="f">從<input type="date" id="fFrom"></label><label class="f">到<input type="date" id="fTo"></label>
    <button id="fGo">查詢</button>${can("REPT", 2) ? '<a class="btn warm" id="fCsv">匯出 CSV（Excel）</a>' : ""}</div><div id="recs" class="card"></div>`;
  const load = async () => {
    const p = new URLSearchParams({ uid: all ? $("#fUid").value : S.me.uid || "", kind: $("#fKind").value, from: $("#fFrom").value, to: $("#fTo").value });
    const { records: rs } = await api("/api/records?" + p);
    $("#recs").innerHTML = rs.length ? `<table><thead><tr><th>時間</th><th>使用者</th><th>單位</th><th>類別</th><th>影片</th><th>看了／片長</th><th>裝置</th>${can("REPT", 2) ? "<th></th>" : ""}</tr></thead><tbody>
      ${rs.map((r) => { const pct = r.total ? Math.round((r.score * 100) / r.total) : 0;
        return `<tr><td>${esc(r.at)}</td><td>${esc(r.name || r.uid)}</td><td>${esc(r.dept || "")}</td><td>${esc(KINDS[r.kind] || r.kind)}</td><td>${esc(r.item)}</td>
        <td>${hms(r.score)}／${hms(r.total)}（${pct}%）</td><td class="muted">${esc(r.device || "")}</td>
        ${can("REPT", 2) ? `<td><button class="small gray" data-d="${r.id}">刪除</button></td>` : ""}</tr>`; }).join("")}</tbody></table>
      <p class="muted">共 ${rs.length} 筆（最多顯示 500 筆）</p>` : '<p class="muted">沒有紀錄。</p>';
    document.querySelectorAll("[data-d]").forEach((b) => (b.onclick = async () => {
      if (!confirm("刪除這筆觀影紀錄？")) return;
      try { await api("/api/admin/record/delete", { id: +b.dataset.d }); load(); } catch (e) { toast(e.message, true); }
    }));
  };
  $("#fGo").onclick = () => load().catch((e) => toast(e.message, true));
  if ($("#fCsv")) $("#fCsv").onclick = async () => {
    try {
      const h = {}; if (S.key) h["X-Key"] = S.key; if (S.token) h["X-Token"] = S.token;
      const r = await fetch("/api/admin/export.csv", { headers: h });
      if (!r.ok) throw new Error((await r.json()).error);
      const a = document.createElement("a"); a.href = URL.createObjectURL(await r.blob());
      a.download = `雙影廳觀影紀錄_${new Date().toISOString().slice(0, 10)}.csv`; a.click();
    } catch (e) { toast(e.message, true); }
  };
  await load();
}

async function report() {
  const [r, p] = await Promise.all([api("/api/report"), api("/api/popular")]);
  const mx = Math.max(1, ...r.rows.map((x) => x.secs)), pm = Math.max(1, ...p.rows.map((x) => x.n));
  $("#main").innerHTML = `<h2>觀影報表</h2><div class="card" style="overflow:auto"><h3>每位會員</h3><table><thead><tr><th>會員</th><th>單位</th><th>觀影次數</th><th>看完（≥90%）</th><th>總時間</th><th></th><th>最近一次</th></tr></thead><tbody>
    ${r.rows.map((x) => `<tr><td>${esc(x.name)} <span class="muted">${esc(x.uid)}</span></td><td>${esc(x.dept)}</td><td>${x.n}</td><td>${x.done}</td>
      <td>${hms(x.secs)}</td><td><div class="bar"><i style="width:${x.secs * 100 / mx}%"></i></div></td><td class="muted">${esc(x.last_at || "")}</td></tr>`).join("")}</tbody></table></div>
    <div class="card" style="overflow:auto"><h3>熱門影片</h3>${p.rows.length ? `<table><thead><tr><th>影片</th><th>次數</th><th></th><th>人數</th><th>總時間</th></tr></thead><tbody>
    ${p.rows.map((x) => `<tr><td>${esc(x.item)}</td><td>${x.n}</td><td><div class="bar"><i style="width:${x.n * 100 / pm}%"></i></div></td><td>${x.people}</td><td>${hms(x.secs)}</td></tr>`).join("")}</tbody></table>` : '<p class="muted">還沒有觀影紀錄。</p>'}</div>`;
}

// ------------------------------------------------------------ 片單
const FMTS = { "": "自動偵測", flat: "平面 2D", sbs_half: "左右 3D（半寬）", sbs_full: "左右 3D（全寬）", ou_half: "上下 3D（半高）", ou_full: "上下 3D（全高）", sbs180: "180° 立體（左右）", ou180: "180° 立體（上下）", mono180: "180° 平面", ou360: "360° 立體（上下）", sbs360: "360° 立體（左右）", mono360: "360° 平面" };
async function films() {
  const { films: fs, files, dir } = await api("/api/admin/films");
  const ed = can("FILM", 2);
  $("#main").innerHTML = `<h2>片單</h2>
    <div class="card"><h3>我的影片（這台電腦的資料夾）</h3><p>把自己的 3D 影片（MP4、MKV、MOV…）放進這個資料夾，頭盔與電腦版的「片單 → 我的影片」就能直接看，不用複製到頭盔。</p>
      <p class="ips"><code>${esc(dir)}</code></p>
      ${S.me.local ? `<div class="row"><button id="lOpen">打開資料夾</button><label class="f" style="flex:1">改用其他資料夾（空白＝恢復預設）<input id="lDir" placeholder="例如 D:\\我的3D影片"></label><button class="gray" id="lSet">變更</button></div>` : ""}
      <p class="muted">檔名加上格式就能自動判斷：<code>片名_HSBS.mp4</code> 左右半寬、<code>_SBS</code> 左右全寬、<code>_HOU</code> 上下半高、<code>_360</code>、<code>_180_SBS</code>。</p>
      ${files.length ? `<table><tbody>${files.map((f) => `<tr><td>${esc(f.name)}</td><td class="muted" style="text-align:right">${(f.size / 1e6).toFixed(0)} MB</td></tr>`).join("")}</tbody></table>` : '<p class="muted">目前沒有影片。</p>'}</div>
    <div class="card" style="overflow:auto"><h3>網路影片</h3><p class="muted">在這裡加免費合法的影片網址（影片檔網址，或 Internet Archive、維基共享資源的影片頁面），所有連線的頭盔都會出現。請填上授權與來源。</p>
      ${ed ? '<div class="row"><button id="fNew">＋ 新增影片</button></div>' : ""}
      <table><thead><tr><th>片名</th><th>格式</th><th>授權</th><th>來源</th><th>狀態</th><th></th></tr></thead><tbody>
      ${fs.map((p) => `<tr><td>${esc(p.title)}<br><span class="muted" style="font-size:13px;word-break:break-all">${esc(p.url)}</span></td><td>${esc(FMTS[p.fmt] || p.fmt)}</td><td>${esc(p.lic)}</td><td>${esc(p.src)}</td>
        <td>${p.active ? "" : '<span class="tag off">停用</span>'}</td><td>${ed ? `<button class="small" data-q="${p.id}">修改</button>` : ""}</td></tr>`).join("") || '<tr><td colspan="6" class="muted">還沒有自己加的影片（程式內建的片單不在這裡）。</td></tr>'}</tbody></table></div>`;
  if (S.me.local) {
    $("#lOpen").onclick = () => api("/api/admin/library/open", {}).catch((e) => toast(e.message, true));
    $("#lSet").onclick = async () => { try { await api("/api/admin/library/dir", { dir: $("#lDir").value }); toast("已變更"); films(); } catch (e) { toast(e.message, true); } };
  }
  if (!ed) return;
  $("#fNew").onclick = () => editFilm(null);
  document.querySelectorAll("[data-q]").forEach((b) => (b.onclick = () => editFilm(fs.find((p) => p.id === +b.dataset.q))));
}

function editFilm(p) {
  const isNew = !p;
  p = p || { title: "", url: "", fmt: "", cat: "3D", lic: "", src: "", active: 1 };
  const d = document.createElement("dialog");
  d.innerHTML = `<div class="hd">${isNew ? "新增影片" : "修改影片"}</div><div class="bd">
    <label class="f">片名<input id="qT" value="${esc(p.title)}"></label><label class="f">網址<input id="qU" value="${esc(p.url)}" placeholder="https://…"></label>
    <div class="row"><label class="f">立體格式<select id="qF">${Object.entries(FMTS).map(([k, v]) => `<option value="${k}" ${k === p.fmt ? "selected" : ""}>${v}</option>`).join("")}</select></label>
      <label class="f">分類<select id="qC"><option value="3D">立體 3D</option><option value="360" ${p.cat === "360" ? "selected" : ""}>360° 全景</option></select></label>
      <label class="f">狀態<select id="qA"><option value="1">啟用</option><option value="0" ${p.active ? "" : "selected"}>停用</option></select></label></div>
    <div class="row"><label class="f" style="flex:1">授權<input id="qL" value="${esc(p.lic)}" placeholder="例如 CC BY 3.0、公眾領域、自己拍攝"></label><label class="f" style="flex:1">來源／作者<input id="qS" value="${esc(p.src)}"></label></div>
    <p class="muted">YouTube、Netflix 等串流平台不能加入；請在電腦打開後用「投放」放到巨幕。</p></div>
    <div class="ft">${isNew ? "" : '<button class="bad" id="qDel" style="margin-right:auto">刪除</button>'}<button class="gray" id="qNo">取消</button><button id="qOk">儲存</button></div>`;
  document.body.appendChild(d); d.showModal();
  $("#qNo", d).onclick = () => d.remove();
  if (!isNew) $("#qDel", d).onclick = async () => {
    if (!confirm(`從片單刪除「${p.title}」？`)) return;
    try { await api("/api/admin/film/delete", { id: p.id }); d.remove(); toast("已刪除"); films(); } catch (e) { toast(e.message, true); }
  };
  $("#qOk", d).onclick = async () => {
    try {
      await api("/api/admin/film", { id: p.id || 0, title: $("#qT", d).value, url: $("#qU", d).value, fmt: $("#qF", d).value, cat: $("#qC", d).value, lic: $("#qL", d).value, src: $("#qS", d).value, active: $("#qA", d).value === "1" });
      d.remove(); toast("已儲存"); films();
    } catch (e) { toast(e.message, true); }
  };
}

// ------------------------------------------------------------ 投放
async function cast() {
  const show = (c) => {
    $("#main").innerHTML = `<h2>投放電腦與手機</h2>
      <div class="card"><div class="row" style="align-items:center"><label><input type="checkbox" id="cOn" ${c.on ? "checked" : ""}> 允許投放</label><span class="muted">關閉後，頭盔看不到這台電腦的視窗，手機也不能傳送。</span></div>
      <div class="row" style="align-items:center"><label><input type="checkbox" id="cCtl" ${c.control ? "checked" : ""} ${c.on && c.win ? "" : "disabled"}> 遠端操作：${c.control ? "使用" : "禁止"}</label><span class="muted">使用時，頭盔可以點選投放中的視窗，並用虛擬鍵盤打字。只接受有配對碼、正在看這個視窗的裝置；不用時請改回禁止。</span></div>
      ${c.on ? `<div class="row" style="align-items:center;gap:36px"><div><div class="muted">配對碼</div><div class="code6">${esc(c.code.slice(0, 3))} ${esc(c.code.slice(3))}</div><button class="gray small" id="cNew">換一組新的</button></div>
        <div style="width:210px" id="qr">${c.qr}</div><div style="flex:1;min-width:240px"><b>手機掃這個 QR Code</b><p class="muted">手機要連同一個 Wi-Fi。打開後可以把網址、照片、影片、文字傳到影廳桌上的虛擬手機，也能當遙控器。</p><p class="ips"><code>${esc(c.url)}</code></p></div></div>` : ""}</div>
      <div class="card"><h3>把電腦視窗放到巨幕左右</h3><ol><li>在電腦打開要看的視窗（不要縮到最小）。</li><li>戴上頭盔，打開「投放」，選這台電腦並輸入上面的 6 位配對碼。</li><li>選視窗，再選「左側」「右側」或「巨幕」；要打字或點選就選「正前方操作」。</li></ol>
      ${c.win ? `<p class="muted">現在可投放 ${c.windows} 個項目${c.ffmpeg ? "" : "；<b>找不到擷取元件 FFmpeg，請重新安裝</b>"}。</p>` : '<p class="muted">視窗投放只支援 Windows；Mac 請用桌機版的螢幕分享。</p>'}
      <p>${c.streams.length ? "正在投放：" + c.streams.map((x) => `<span class="tag demo">${esc(x)}</span>`).join(" ") : "目前沒有投放中的視窗。"}</p>
      <p class="muted">畫面只在區域網路內直接傳送，不經過網際網路、不存檔。受版權保護的平台（例如 Netflix）可能只顯示黑畫面，這是平台的限制。</p></div>`;
    const set = async (b) => { try { show(await api("/api/cast/set", b)); } catch (e) { toast(e.message, true); } };
    $("#cOn").onchange = () => set({ on: $("#cOn").checked });
    $("#cCtl").onchange = () => { const v = $("#cCtl").checked; if (v && !confirm("開放後，知道配對碼的頭盔可以操作您投放的視窗，包含點選、打字與刪除內容。確定開放嗎？")) return ($("#cCtl").checked = false); set({ control: v }); };
    if (c.on) $("#cNew").onclick = () => set({ new: true });
  };
  show(await api("/api/cast/info"));
}

// ------------------------------------------------------------ 系統設定
async function system() {
  const s = await api("/api/stt");
  $("#main").innerHTML = `<h2>系統設定</h2><div class="card"><h3>語音辨識（對桌上麥克風說片名）</h3>
    <p>辨識在這台電腦上離線執行，聲音不會傳到網路上。第一次使用要先下載模型（來源：Hugging Face Systran/faster-whisper，MIT 授權，免費）。</p>
    <p>目前狀態：<b>${s.state === "download" ? `下載中… ${s.progress || 0}%` : s.ready ? "可以使用（" + esc(s.model) + "）" : "還沒有模型，頭盔請先用虛擬鍵盤輸入"}</b> ${s.error ? `<span class="fail">${esc(s.error)}</span>` : ""}</p>
    <div class="row">${s.models.map((m) => m.installed ? `<span class="tag demo">已下載：${esc(m.name)}</span>` : `<button data-m="${m.id}" ${s.state ? "disabled" : ""}>下載語音辨識模型：${esc(m.name)}</button>`).join(" ")}</div></div>`;
  document.querySelectorAll("[data-m]").forEach((b) => (b.onclick = async () => { try { await api("/api/admin/stt", { model: b.dataset.m }); system(); } catch (e) { toast(e.message, true); } }));
  if (s.state === "download") setTimeout(() => S.tab === "system" && system(), 1500);
}

// ------------------------------------------------------------ 裝置、單位、紀錄、密碼
async function devices() {
  const { devices } = await api("/api/admin/devices");
  $("#main").innerHTML = `<h2>頭盔裝置</h2><p class="muted">Quest Pro 或電腦版第一次登入時自動登記。可改名（例如「Quest Pro 1 號機」）或停用連線。</p>
    <div class="card" style="overflow:auto"><table><thead><tr><th>名稱</th><th>平台</th><th>版本</th><th>位址</th><th>最近使用者</th><th>最近連線</th><th>允許</th><th></th></tr></thead><tbody>
    ${devices.map((d) => `<tr><td><input value="${esc(d.name)}" data-n="${esc(d.device_id)}"></td><td>${esc(d.platform)}</td><td>${esc(d.version)}</td><td>${esc(d.ip)}</td>
      <td>${esc(d.uname || d.uid)}</td><td class="muted">${esc(d.last_seen || "")}</td><td><input type="checkbox" data-a="${esc(d.device_id)}" ${d.allowed ? "checked" : ""}></td>
      <td><button class="small" data-s="${esc(d.device_id)}">儲存</button></td></tr>`).join("") || '<tr><td colspan="8" class="muted">還沒有裝置連線過。</td></tr>'}</tbody></table></div>`;
  document.querySelectorAll("[data-s]").forEach((b) => (b.onclick = async () => {
    const id = b.dataset.s;
    try {
      await api("/api/admin/device", { device_id: id, name: document.querySelector(`[data-n="${id}"]`).value, allowed: document.querySelector(`[data-a="${id}"]`).checked });
      toast("已儲存");
    } catch (e) { toast(e.message, true); }
  }));
}

async function company() {
  const { company: c } = await api("/api/admin/company");
  $("#main").innerHTML = `<h2>單位設定</h2><div class="card">
    <div class="row"><label class="f" style="flex:1">機構名稱（頭盔畫面與報表顯示）<input id="cName" value="${esc(c.name)}"></label></div>
    <div class="row"><label class="f">電話<input id="cPhone" value="${esc(c.phone)}"></label><label class="f">聯絡人<input id="cContact" value="${esc(c.contact)}"></label>
      <label class="f" style="flex:1">地址<input id="cAddr" value="${esc(c.address)}"></label></div>
    <div class="row"><label class="f">頭盔登入畫面<select id="cShow"><option value="1">顯示帳號清單（點名字＋PIN 碼）</option><option value="0" ${c.show_users ? "" : "selected"}>不顯示（只能用電腦版登入）</option></select></label></div>
    <button id="cSave">儲存</button></div>`;
  $("#cSave").onclick = async () => {
    try {
      await api("/api/admin/company", { name: $("#cName").value, phone: $("#cPhone").value, contact: $("#cContact").value, address: $("#cAddr").value,
        show_users: $("#cShow").value === "1" });
      toast("已儲存"); boot();
    } catch (e) { toast(e.message, true); }
  };
}

async function audit() {
  const { log } = await api("/api/admin/audit");
  $("#main").innerHTML = `<h2>操作紀錄</h2><div class="card" style="overflow:auto"><table><thead><tr><th>時間</th><th>使用者</th><th>動作</th><th>對象</th><th>內容</th></tr></thead><tbody>
    ${log.map((l) => `<tr><td class="muted">${esc(l.at)}</td><td>${esc(l.uid)}</td><td>${esc(l.action)}</td><td>${esc(l.target)}</td><td>${esc(l.detail)}</td></tr>`).join("")}</tbody></table></div>`;
}

async function own() {
  $("#main").innerHTML = `<h2>我的密碼與 PIN 碼</h2><div class="card login" style="margin:0;max-width:520px">
    <div class="row"><label class="f" style="flex:1">目前密碼<input id="oOld" type="text" class="pw" autocomplete="off" spellcheck="false"></label></div>
    <div class="row"><label class="f">新密碼（空白＝不變）<input id="oPw" type="text" class="pw" autocomplete="off" spellcheck="false"></label><label class="f">新頭盔 PIN 碼（空白＝不變）<input id="oPin" inputmode="numeric" maxlength="6"></label></div>
    <button id="oGo">儲存</button></div>`;
  $("#oGo").onclick = async () => {
    try { await api("/api/own", { old: $("#oOld").value, pw: $("#oPw").value, pin: $("#oPin").value }); toast("已更新"); } catch (e) { toast(e.message, true); }
  };
}

// ------------------------------------------------------------ 眼動校正
const SRC = { eyes: "真實眼動", head: "頭部方向", mouse: "滑鼠", sim: "模擬", tobii: "Tobii 眼動儀" };
async function userPicker(func) {
  if (!(can(func, 2) || can("REPT"))) return "";
  const r = await api("/api/report").catch(() => ({ rows: [] }));
  return `<label class="f">使用者<select id="fUid"><option value="">全部</option>${r.rows.map((x) => `<option value="${esc(x.uid)}">${esc(x.name)}</option>`).join("")}</select></label>`;
}
async function calib() {
  $("#main").innerHTML = `<h2>眼動校正紀錄</h2><p class="muted">頭盔裡打開「眼動校正」App，依序注視 9 個點；平均誤差（度）越小越準。一般 Quest Pro 約 1～2 度。</p>
    <div class="row">${await userPicker("CALIB")}<button id="fGo">查詢</button></div><div id="list" class="card"></div>`;
  const load = async () => {
    const uid = $("#fUid") ? $("#fUid").value : "";
    const { rows } = await api("/api/calib?" + new URLSearchParams({ uid }));
    $("#list").innerHTML = rows.length ? `<table><thead><tr><th>時間</th><th>使用者</th><th>單位</th><th>點數</th><th>平均誤差</th><th></th><th>最大誤差</th><th>來源</th><th>裝置</th></tr></thead><tbody>
      ${rows.map((r) => `<tr><td>${esc(r.at)}</td><td>${esc(r.name || r.uid)}</td><td>${esc(r.dept || "")}</td><td>${r.points}</td>
        <td class="${r.err_deg <= 2 ? "pass" : "fail"}">${(+r.err_deg).toFixed(2)}°</td><td><div class="bar"><i style="width:${Math.max(4, 100 - r.err_deg * 25)}%"></i></div></td>
        <td>${(+r.max_deg).toFixed(2)}°</td><td>${esc(SRC[r.source] || r.source)}</td><td class="muted">${esc(r.device || "")}</td></tr>`).join("")}</tbody></table>
      <p class="muted">共 ${rows.length} 筆。綠色＝平均誤差 2 度以內。</p>` : '<p class="muted">沒有校正紀錄。</p>';
  };
  $("#fGo").onclick = () => load().catch((e) => toast(e.message, true));
  await load();
}
