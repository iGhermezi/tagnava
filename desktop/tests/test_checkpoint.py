# -*- coding: utf-8 -*-
"""تست چک‌پوینت هر ۳۰ آهنگ + صفحه‌ی پایان. اجرا:
QT_QPA_PLATFORM=offscreen python tests/test_checkpoint.py
"""
import io
import os
import sys
import tempfile
import urllib.error
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import engine  # noqa: E402
import gui  # noqa: E402
from PySide6.QtWidgets import QApplication  # noqa: E402

app = QApplication([])


def fake_row(i, folder="/x"):
    return {"file": f"song{i:02d}.mp3",
            "path": f"{folder}/song{i:02d}.mp3",
            "duration": 200, "format": "mp3", "status": "certain",
            "old": {"artist": "Old", "title": f"T{i}", "album": ""},
            "proposal": {"artist": "A", "title": f"T{i}", "album": "",
                         "artwork_url": "", "via": "iTunes"},
            "candidates": [], "note": ""}


def test_scan_checkpoint_resume():
    with tempfile.TemporaryDirectory() as tmp:
        infos = [{"file": f"song{i:02d}.mp3"} for i in range(65)]
        calls = []

        def flaky_match(info, _searcher):
            calls.append(info["file"])
            if len(calls) == 61:
                raise ConnectionError("net dropped")
            return fake_row(int(info["file"][4:6]))

        orig_scan, orig_match = engine.scan_folder, engine.match_row
        engine.scan_folder = lambda _f: infos
        engine.match_row = flaky_match
        try:
            worker = gui.ScanWorker(tmp)
            failed = []
            worker.failed.connect(
                lambda msg, is_net: failed.append((msg, is_net)))
            worker.run()  # همزمان، بدون نخ
            assert failed and failed[0][1] is True, failed
            cp = engine.load_checkpoint(tmp)
            assert cp and cp["phase"] == "scan", cp
            assert len(cp["scan_rows"]) == 60, len(cp["scan_rows"])

            # ادامه: فقط ۵ تای باقی‌مانده شناسایی می‌شوند
            calls.clear()
            engine.match_row = lambda info, _s: (
                calls.append(info["file"]),
                fake_row(int(info["file"][4:6])))[1]
            worker2 = gui.ScanWorker(tmp, resume_rows=cp["scan_rows"])
            done = []
            worker2.done.connect(done.append)
            worker2.run()
            assert len(done[0]) == 65, len(done[0])
            assert len(calls) == 5, calls
            cp2 = engine.load_checkpoint(tmp)
            assert cp2["phase"] == "scanned"
            assert len(cp2["scan_rows"]) == 65
        finally:
            engine.scan_folder, engine.match_row = orig_scan, orig_match
    print("scan checkpoint/resume OK")


def test_apply_checkpoint_resume():
    with tempfile.TemporaryDirectory() as tmp:
        rows = [fake_row(i, tmp) for i in range(65)]
        applied = []
        holder = {}

        def fake_apply(_folder, batch, progress=None, stage=None, **_kw):
            applied.append(batch[0]["file"])
            if len(applied) == 60:
                holder["worker"].cancel()
            return {"applied": 1, "with_cover": 0, "with_lyrics": 0,
                    "errors": []}

        orig = engine.apply_rows
        engine.apply_rows = fake_apply
        try:
            worker = gui.ApplyWorker(tmp, rows, scan_rows=rows)
            holder["worker"] = worker
            results = []
            worker.all_done.connect(results.append)
            worker.run()
            assert results[0]["cancelled"] and results[0]["applied"] == 60
            cp = engine.load_checkpoint(tmp)
            assert cp["phase"] == "apply", cp
            assert len(cp["applied_files"]) == 60
            assert len(cp["apply_queue"]) == 65

            # ادامه: انجام‌شده‌ها رد می‌شوند، فقط ۵ تای مانده
            applied.clear()
            remaining = [r for r in cp["apply_queue"]
                         if r["path"] not in set(cp["applied_files"])]
            worker2 = gui.ApplyWorker(
                tmp, remaining, scan_rows=cp["scan_rows"],
                applied_files=cp["applied_files"],
                queue_rows=cp["apply_queue"])
            results2 = []
            worker2.all_done.connect(results2.append)
            worker2.run()
            assert results2[0]["applied"] == 5
            assert len(applied) == 5, applied
            cp2 = engine.load_checkpoint(tmp)
            assert len(cp2["applied_files"]) == 65
            engine.clear_checkpoint(tmp)
            assert engine.load_checkpoint(tmp) is None
            assert not (Path(tmp) / engine.CHECKPOINT_DIRNAME).exists()
        finally:
            engine.apply_rows = orig
    print("apply checkpoint/resume OK")


def test_finish_page_always_and_open_folder():
    with tempfile.TemporaryDirectory() as tmp:
        win = gui.MainWindow()
        win.folder = tmp
        win.rows = [fake_row(0)]
        win.render_rows(win.rows)
        win.apply_queue = [dict(win.rows[0], _idx=0)]
        win._build_queue(win.apply_queue)
        # همه ناموفق، صفر اعمال‌شده: صفحه‌ی پایان با هر سه گزینه
        win._on_apply_done({"applied": 0, "failed": 1, "skipped": 0,
                            "with_cover": 0, "with_lyrics": 0,
                            "errors": ["song00.mp3: خطا"],
                            "cancelled": False})
        assert win.stack.currentWidget() is win.done_page
        for btn in (win.done_results_btn, win.done_restore_btn,
                    win.done_finish_btn):
            assert not btn.isHidden(), btn.text()
        # «نمایش نتایج» پوشه را باز می‌کند و روی صفحه‌ی پایان می‌ماند
        opened = []
        orig = getattr(gui.os, "startfile", None)
        gui.os.startfile = opened.append
        try:
            win._open_results_folder()
        finally:
            if orig is None:
                del gui.os.startfile
            else:
                gui.os.startfile = orig
        assert opened == [tmp], opened
        assert win.stack.currentWidget() is win.done_page
    print("finish page always + open folder OK")


def test_network_error_distinguished():
    # قطع انتقال شبکه = NetworkError؛ جواب HTTP یعنی نت هست
    orig = engine.urllib.request.urlopen
    try:
        def dropped(*_a, **_k):
            raise urllib.error.URLError("connection reset")
        engine.urllib.request.urlopen = dropped
        searcher = engine.Searcher()
        try:
            searcher._http_json("https://example.invalid/x")
            raise AssertionError("باید NetworkError بدهد")
        except engine.NetworkError:
            pass
        for fetch in (lambda: engine.fetch_cover("https://x.invalid/c.jpg"),
                      lambda: engine.fetch_lyrics("A", "T", 200)):
            try:
                fetch()
                raise AssertionError("باید NetworkError بدهد")
            except engine.NetworkError:
                pass

        def not_found(req, *_a, **_k):
            raise urllib.error.HTTPError(
                req.full_url, 404, "not found", {}, io.BytesIO(b""))
        engine.urllib.request.urlopen = not_found
        data, _cached = searcher._http_json("https://example.invalid/y")
        assert data == {"_http_error": 404}, data
        assert engine.fetch_cover("https://x.invalid/c.jpg") is None
        assert engine.fetch_lyrics("A", "T", 200) is None
        assert not engine.is_network_error(
            urllib.error.HTTPError("u", 500, "err", {}, None))
        assert engine.is_network_error(ConnectionError("down"))
    finally:
        engine.urllib.request.urlopen = orig
    print("network error distinguished OK")


def test_apply_network_drop_immediate_resume():
    with tempfile.TemporaryDirectory() as tmp:
        rows = [fake_row(i, tmp) for i in range(65)]
        applied = []

        def flaky_apply(_folder, batch, progress=None, stage=None, **_kw):
            if len(applied) == 60:
                raise ConnectionError("net dropped")
            applied.append(batch[0]["file"])
            return {"applied": 1, "with_cover": 0, "with_lyrics": 0,
                    "errors": []}

        orig = engine.apply_rows
        engine.apply_rows = flaky_apply
        try:
            worker = gui.ApplyWorker(tmp, rows, scan_rows=rows)
            net, done = [], []
            worker.network_failed.connect(net.append)
            worker.all_done.connect(done.append)
            worker.run()
            # همان لحظه متوقف می‌شود؛ صفحه‌ی پایان نمی‌آید
            assert net and net[0]["network_error"], net
            assert net[0]["applied"] == 60 and not done
            cp = engine.load_checkpoint(tmp)
            assert len(cp["applied_files"]) == 60, cp

            # ادامه ولی نت هنوز قطع است: دوباره همان سیگنال
            remaining = [r for r in cp["apply_queue"]
                         if r["path"] not in set(cp["applied_files"])]
            worker2 = gui.ApplyWorker(
                tmp, remaining, scan_rows=cp["scan_rows"],
                applied_files=cp["applied_files"],
                queue_rows=cp["apply_queue"])
            net2 = []
            worker2.network_failed.connect(net2.append)
            worker2.run()
            assert net2 and len(applied) == 60
            assert len(engine.load_checkpoint(tmp)["applied_files"]) == 60

            # نت برگشت: فقط ۵ تای مانده اعمال می‌شوند
            engine.apply_rows = lambda _f, batch, progress=None, \
                stage=None, **_kw: (applied.append(batch[0]["file"]),
                             {"applied": 1, "with_cover": 0,
                              "with_lyrics": 0, "errors": []})[1]
            worker3 = gui.ApplyWorker(
                tmp, remaining, scan_rows=cp["scan_rows"],
                applied_files=cp["applied_files"],
                queue_rows=cp["apply_queue"])
            done3 = []
            worker3.all_done.connect(done3.append)
            worker3.run()
            assert done3[0]["applied"] == 5 and len(applied) == 65
        finally:
            engine.apply_rows = orig
    print("apply network drop + immediate resume OK")


def test_network_dialog_immediate_both_phases():
    with tempfile.TemporaryDirectory() as tmp:
        win = gui.MainWindow()
        win.folder = tmp
        win.folder_edit.setText(tmp)
        rows = [fake_row(i, tmp) for i in range(65)]

        # شناسایی: دیالوگ همان لحظه، ادامه با چک‌پوینت ۶۰تایی
        engine.save_checkpoint(tmp, {"phase": "scan",
                                     "scan_rows": rows[:60]})
        asked, resumed = [], []
        win._ask_network_resume = lambda: asked.append(1) or True
        win.start_scan = lambda resume=None: resumed.append(resume)
        win._on_scan_failed("net dropped", True)
        assert asked and len(resumed[0]["scan_rows"]) == 60

        # لغو در شناسایی: چک‌پوینت برای بعد می‌ماند
        win._ask_network_resume = lambda: False
        win._on_scan_failed("net dropped", True)
        assert engine.load_checkpoint(tmp) is not None
        assert win.stack.currentWidget() is win.empty_page

        # خطای غیرشبکه‌ای دیالوگ اینترنت نمی‌آورد
        messages = []
        win._message = messages.append
        win._ask_resume = lambda: False
        win._ask_network_resume = lambda: (_ for _ in ()).throw(
            AssertionError("نباید دیالوگ اینترنت بیاید"))
        win._on_scan_failed("disk full", False)
        assert messages and "disk full" in messages[0]

        # اعمال: دیالوگ همان لحظه، ادامه از چک‌پوینت اعمال
        engine.save_checkpoint(tmp, {
            "phase": "apply", "scan_rows": rows,
            "apply_queue": rows,
            "applied_files": [r["file"] for r in rows[:60]]})
        win.rows = rows
        win.render_rows(rows)
        asked2, resumed2 = [], []
        win._ask_network_resume = lambda: asked2.append(1) or True
        win._resume_apply = resumed2.append
        win._on_apply_network_failed({"applied": 60})
        assert asked2 and len(resumed2[0]["applied_files"]) == 60

        # لغو در اعمال: چک‌پوینت می‌ماند، برگشت به حالت اول
        win._ask_network_resume = lambda: False
        win._on_apply_network_failed({"applied": 60})
        assert engine.load_checkpoint(tmp) is not None
        assert win.stack.currentWidget() is win.empty_page
    print("network dialog immediate (scan+apply) OK")


def test_delete_duplicates_checkpoint_resume():
    with tempfile.TemporaryDirectory() as tmp:
        rows = [dict(fake_row(i, tmp), _delete_duplicate=True,
                     duplicate={"group": 1, "keep": "keep.mp3",
                                "delete": True, "reason": "identity"})
                for i in range(35)]
        deleted, holder = [], {}

        def fake_delete(_folder, row, stage=None):
            if stage:
                stage("حذف فایل تکراری", row)
            deleted.append(row["file"])
            if len(deleted) == 30:
                holder["worker"].cancel()
            return {"deleted": 1, "already": False}

        orig = engine.delete_duplicate
        engine.delete_duplicate = fake_delete
        try:
            worker = gui.ApplyWorker(tmp, rows, scan_rows=rows)
            holder["worker"] = worker
            results, stages = [], []
            worker.all_done.connect(results.append)
            worker.stage_changed.connect(
                lambda _i, text: stages.append(text))
            worker.run()
            assert results[0]["deleted"] == 30, results
            assert results[0]["applied"] == 0
            assert set(stages) == {"حذف فایل تکراری"}
            cp = engine.load_checkpoint(tmp)
            assert len(cp["applied_files"]) == 30
            assert all(r["_delete_duplicate"]
                       for r in cp["apply_queue"])

            remaining = [r for r in cp["apply_queue"]
                         if r["path"] not in set(cp["applied_files"])]
            worker2 = gui.ApplyWorker(
                tmp, remaining, scan_rows=cp["scan_rows"],
                applied_files=cp["applied_files"],
                queue_rows=cp["apply_queue"])
            results2 = []
            worker2.all_done.connect(results2.append)
            worker2.run()
            assert results2[0]["deleted"] == 5
            assert len(deleted) == 35
        finally:
            engine.delete_duplicate = orig
    print("delete duplicates checkpoint/resume OK")


if __name__ == "__main__":
    test_scan_checkpoint_resume()
    test_apply_checkpoint_resume()
    test_finish_page_always_and_open_folder()
    test_network_error_distinguished()
    test_apply_network_drop_immediate_resume()
    test_network_dialog_immediate_both_phases()
    test_delete_duplicates_checkpoint_resume()
    print("ALL CHECKPOINT TESTS PASSED")
