# TuneTag — Copyright (C) 2026 Matin Zahedi
# Licensed under the GNU General Public License v3.0; see LICENSE.
# -*- coding: utf-8 -*-
"""اصلاح‌گر تگ موزیک — رابط وب محلی فارسی.

اجرا: python app.py   (مرورگر خودش باز می‌شود)
هیچ داده‌ای به بیرون فرستاده نمی‌شود؛ فقط جست‌وجوی اسم آهنگ در
iTunes / MusicBrainz / LRCLIB انجام می‌شود.
"""
import json
import threading
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import engine

BASE = Path(__file__).resolve().parent
STATE = {"folder": "", "rows": [], "progress": {"done": 0, "total": 0,
                                                "phase": "", "running": False}}
LOCK = threading.Lock()


def run_scan(folder):
    with LOCK:
        STATE["folder"] = folder
        STATE["rows"] = []
        STATE["progress"] = {"done": 0, "total": 0, "phase": "اسکن پوشه",
                             "running": True}
    try:
        infos = engine.scan_folder(folder)
        searcher = engine.Searcher(BASE / "search_cache.json")
        with LOCK:
            STATE["progress"]["total"] = len(infos)
            STATE["progress"]["phase"] = "شناسایی آهنگ‌ها"
        rows = []
        for i, info in enumerate(infos, 1):
            rows.append(engine.match_row(info, searcher))
            with LOCK:
                STATE["progress"]["done"] = i
                STATE["rows"] = rows
            if i % 20 == 0:
                searcher.save_cache()
        searcher.save_cache()
        with LOCK:
            STATE["progress"]["phase"] = "تمام شد"
    except Exception as exc:
        with LOCK:
            STATE["progress"]["phase"] = f"خطا: {exc}"
    finally:
        with LOCK:
            STATE["progress"]["running"] = False


def pick_folder():
    try:
        import tkinter as tk
        from tkinter import filedialog
        root = tk.Tk()
        root.withdraw()
        root.attributes("-topmost", True)
        folder = filedialog.askdirectory(title="پوشه‌ی موزیک را انتخاب کن")
        root.destroy()
        return folder or ""
    except Exception:
        return ""


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def _json(self, obj, code=200):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _body(self):
        length = int(self.headers.get("Content-Length") or 0)
        if not length:
            return {}
        try:
            return json.loads(self.rfile.read(length).decode("utf-8"))
        except Exception:
            return {}

    def do_GET(self):
        if self.path == "/":
            body = PAGE.encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        elif self.path == "/api/state":
            with LOCK:
                self._json({"folder": STATE["folder"], "rows": STATE["rows"],
                            "progress": STATE["progress"]})
        else:
            self._json({"error": "not found"}, 404)

    def do_POST(self):
        data = self._body()
        if self.path == "/api/pick":
            self._json({"folder": pick_folder()})
        elif self.path == "/api/scan":
            folder = (data.get("folder") or "").strip()
            if not folder or not Path(folder).is_dir():
                self._json({"error": "پوشه پیدا نشد"}, 400)
                return
            with LOCK:
                if STATE["progress"]["running"]:
                    self._json({"error": "اسکن در حال اجراست"}, 409)
                    return
            threading.Thread(target=run_scan, args=(folder,),
                             daemon=True).start()
            self._json({"ok": True})
        elif self.path in ("/api/apply", "/api/rename"):
            with LOCK:
                folder, rows = STATE["folder"], STATE["rows"]
            selected = []
            for item in data.get("items", []):
                idx = item.get("index")
                if idx is None or not (0 <= idx < len(rows)):
                    continue
                row = dict(rows[idx])
                cand_idx = item.get("candidate")
                if cand_idx is not None and \
                        0 <= cand_idx < len(row.get("candidates", [])):
                    row["proposal"] = row["candidates"][cand_idx]
                if row.get("proposal"):
                    selected.append(row)
            if not selected:
                self._json({"error": "چیزی انتخاب نشده"}, 400)
                return
            if self.path == "/api/apply":
                try:
                    self._json(engine.apply_rows(folder, selected))
                except engine.NetworkError:
                    self._json({"error": "اینترنت قطع شد"}, 503)
            else:
                self._json(engine.rename_rows(folder, selected))
        elif self.path == "/api/restore":
            with LOCK:
                folder = STATE["folder"]
            if not folder:
                self._json({"error": "اول پوشه را اسکن کن"}, 400)
                return
            self._json(engine.restore_backup(folder))
        else:
            self._json({"error": "not found"}, 404)


PAGE = r"""<!DOCTYPE html>
<html lang="fa" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>TuneTag</title>
<style>
  :root{--bg:#101014;--card:#1a1a21;--line:#2a2a35;--text:#ececf1;
        --muted:#9a9aa8;--accent:#e8b34b;--green:#3fb96f;--amber:#e0a23c;
        --red:#d9534f;--gray:#6b6b78;--blue:#4b8fe8}
  *{box-sizing:border-box}
  body{margin:0;background:var(--bg);color:var(--text);
       font-family:Tahoma,"Segoe UI",sans-serif;font-size:14px}
  .wrap{max-width:1180px;margin:0 auto;padding:28px 18px 60px}
  h1{font-size:24px;margin:0 0 6px}
  .sub{color:var(--muted);margin:0 0 22px;line-height:1.9}
  .card{background:var(--card);border:1px solid var(--line);
        border-radius:14px;padding:18px;margin-bottom:16px}
  .row{display:flex;gap:10px;flex-wrap:wrap;align-items:center}
  input[type=text]{flex:1;min-width:260px;background:#121218;color:var(--text);
    border:1px solid var(--line);border-radius:10px;padding:11px 14px;
    font-family:inherit;font-size:14px;direction:ltr;text-align:left}
  button{background:#26262f;color:var(--text);border:1px solid var(--line);
    border-radius:10px;padding:11px 18px;font-family:inherit;font-size:14px;
    cursor:pointer;transition:.15s}
  button:hover{border-color:var(--accent)}
  button.primary{background:var(--accent);color:#1a1405;border-color:var(--accent);
    font-weight:bold}
  button:disabled{opacity:.45;cursor:not-allowed}
  .bar{height:10px;background:#121218;border-radius:6px;overflow:hidden;
       margin-top:14px;display:none}
  .bar>div{height:100%;background:var(--accent);width:0;transition:width .3s}
  .phase{color:var(--muted);margin-top:8px;font-size:13px}
  .stats{display:flex;gap:10px;flex-wrap:wrap;margin-bottom:14px}
  .stat{background:#121218;border:1px solid var(--line);border-radius:10px;
        padding:8px 14px;font-size:13px}
  table{width:100%;border-collapse:collapse;font-size:13px}
  th,td{padding:9px 8px;border-bottom:1px solid var(--line);
        vertical-align:top;text-align:right}
  th{color:var(--muted);font-weight:normal}
  .ltr{direction:ltr;text-align:left;unicode-bidi:plaintext}
  .badge{display:inline-block;padding:2px 10px;border-radius:20px;
         font-size:12px;white-space:nowrap}
  .certain{background:rgba(63,185,111,.15);color:var(--green)}
  .uncertain{background:rgba(224,162,60,.15);color:var(--amber)}
  .cleaned{background:rgba(75,143,232,.15);color:var(--blue)}
  .unknown{background:rgba(217,83,79,.15);color:var(--red)}
  .mix-skip{background:rgba(107,107,120,.2);color:var(--muted)}
  .muted{color:var(--muted);font-size:12px;line-height:1.8}
  select{background:#121218;color:var(--text);border:1px solid var(--line);
         border-radius:8px;padding:6px;max-width:340px;font-family:inherit}
  .actions{position:sticky;bottom:0;background:var(--bg);padding:14px 0;
           display:flex;gap:10px;flex-wrap:wrap}
  #msg{white-space:pre-wrap;line-height:2}
</style>
</head>
<body>
<div class="wrap">
  <h1>🎵 TuneTag</h1>
  <p class="sub">پوشه‌ی موزیکت را انتخاب کن. برنامه هر آهنگ را از روی تگ فعلی و اسم فایل
  در iTunes و MusicBrainz پیدا می‌کند و مدت آهنگ داور نهایی است.
  فقط تطابق‌های <b>قطعی</b> خودکار تیک می‌خورند؛ نامطمئن‌ها را خودت انتخاب می‌کنی.
  قبل از هر تغییری بکاپ گرفته می‌شود و بازگردانی ممکن است.</p>

  <div class="card">
    <div class="row">
      <input type="text" id="folder" placeholder="C:\Users\...\Music">
      <button onclick="pick()">انتخاب پوشه…</button>
      <button class="primary" id="scanBtn" onclick="scan()">اسکن و شناسایی</button>
    </div>
    <div class="bar" id="bar"><div id="barFill"></div></div>
    <div class="phase" id="phase"></div>
  </div>

  <div id="result" style="display:none">
    <div class="stats" id="stats"></div>
    <div class="card" style="overflow-x:auto">
      <table>
        <thead><tr>
          <th></th><th>فایل</th><th>وضعیت</th><th>تگ فعلی</th>
          <th>پیشنهاد</th><th>توضیح</th>
        </tr></thead>
        <tbody id="tbody"></tbody>
      </table>
    </div>
    <div class="actions">
      <button class="primary" onclick="act('/api/apply')">اعمال تگ‌های انتخاب‌شده</button>
      <button onclick="act('/api/rename')">تغییر نام انتخاب‌شده‌ها</button>
      <button onclick="restore()">بازگردانی از بکاپ</button>
    </div>
  </div>
  <div class="card" id="msgCard" style="display:none"><div id="msg"></div></div>
</div>

<script>
const $ = id => document.getElementById(id);
let rows = [], timer = null;
const LABEL = {certain:"قطعی", uncertain:"نامطمئن", cleaned:"تمیزکردن تگ",
               unknown:"ناشناخته", "mix-skip":"ریمیکس/میکس"};

async function pick(){
  const r = await fetch("/api/pick",{method:"POST",body:"{}"});
  const d = await r.json();
  if(d.folder) $("folder").value = d.folder;
}
async function scan(){
  const folder = $("folder").value.trim();
  if(!folder){ show("اول پوشه را انتخاب کن."); return; }
  const r = await fetch("/api/scan",{method:"POST",
    headers:{"Content-Type":"application/json"},
    body:JSON.stringify({folder})});
  const d = await r.json();
  if(d.error){ show(d.error); return; }
  $("scanBtn").disabled = true;
  $("bar").style.display = "block";
  timer = setInterval(poll, 600); poll();
}
async function poll(){
  const d = await (await fetch("/api/state")).json();
  const p = d.progress;
  $("phase").textContent = p.phase + (p.total ? ` — ${p.done} از ${p.total}` : "");
  $("barFill").style.width = p.total ? (100*p.done/p.total)+"%" : "0";
  if(!p.running){
    clearInterval(timer); $("scanBtn").disabled = false;
    rows = d.rows; render();
  }
}
function esc(s){ return String(s||"").replace(/[&<>"]/g,
  c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"}[c])); }
function render(){
  $("result").style.display = "block";
  const counts = {};
  rows.forEach(r=>counts[r.status]=(counts[r.status]||0)+1);
  $("stats").innerHTML = Object.keys(LABEL)
    .filter(k=>counts[k])
    .map(k=>`<span class="stat"><span class="badge ${k}">${LABEL[k]}</span> ${counts[k]}</span>`)
    .join("");
  $("tbody").innerHTML = rows.map((r,i)=>{
    const selectable = !!r.proposal;
    const checked = r.status==="certain" ? "checked" : "";
    let proposal = "—";
    if(r.candidates && r.candidates.length>1){
      proposal = `<select id="cand-${i}">` + r.candidates.map((c,j)=>
        `<option value="${j}">${esc(c.artist)} — ${esc(c.title)} (${esc(c.via)})</option>`
      ).join("") + "</select>";
    } else if(r.proposal){
      proposal = `<span class="ltr">${esc(r.proposal.artist)} — ${esc(r.proposal.title)}</span>`
        + (r.proposal.album?`<div class="muted ltr">${esc(r.proposal.album)}</div>`:"");
    }
    return `<tr>
      <td>${selectable?`<input type="checkbox" id="chk-${i}" ${checked}>`:""}</td>
      <td class="ltr">${esc(r.file)}${r.misnamed?' <span class="muted">(پسوند اشتباه)</span>':""}</td>
      <td><span class="badge ${r.status}">${LABEL[r.status]}</span></td>
      <td class="ltr">${esc(r.old.artist)} — ${esc(r.old.title)}</td>
      <td>${proposal}</td>
      <td class="muted">${esc(r.note)}</td></tr>`;
  }).join("");
}
function selected(){
  const items = [];
  rows.forEach((r,i)=>{
    const chk = $("chk-"+i);
    if(chk && chk.checked){
      const sel = $("cand-"+i);
      items.push({index:i, candidate: sel?Number(sel.value):null});
    }
  });
  return items;
}
async function act(url){
  const items = selected();
  if(!items.length){ show("چیزی انتخاب نشده."); return; }
  show("در حال انجام…");
  const r = await fetch(url,{method:"POST",
    headers:{"Content-Type":"application/json"},
    body:JSON.stringify({items})});
  const d = await r.json();
  if(d.error){ show(d.error); return; }
  let text = "";
  if(d.applied!==undefined)
    text = `اعمال شد: ${d.applied} آهنگ (با کاور: ${d.with_cover}، با متن: ${d.with_lyrics})`;
  if(d.renamed!==undefined) text = `تغییر نام شد: ${d.renamed} فایل`;
  if(d.errors && d.errors.length)
    text += "\nخطاها:\n" + d.errors.join("\n");
  show(text);
}
async function restore(){
  if(!confirm("تگ‌ها به حالت قبل از اصلاح برگردند؟")) return;
  const r = await fetch("/api/restore",{method:"POST",body:"{}"});
  const d = await r.json();
  show(d.error || `بازگردانی شد: ${d.restored} فایل` +
    (d.errors.length ? "\nخطاها:\n"+d.errors.join("\n") : ""));
}
function show(text){
  $("msgCard").style.display = "block";
  $("msg").textContent = text;
}
</script>
</body>
</html>
"""


def main():
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    port = server.server_address[1]
    url = f"http://127.0.0.1:{port}/"
    print(f"اصلاح‌گر تگ موزیک: {url}")
    print("برای بستن برنامه این پنجره را ببند یا Ctrl+C بزن.")
    webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
