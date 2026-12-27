# -*- coding: utf-8 -*-
"""تست تشخیص و حذف آهنگ‌های تکراری (بدون شبکه)."""
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import engine  # noqa: E402


def row(folder, name, status="certain", artist="Ebi",
        title="Setarehaye Sorbi", duration=305.0, bitrate=320000,
        content=None, old_title=""):
    path = Path(folder) / name
    path.write_bytes(content if content is not None
                     else (name * 40).encode())
    return {"file": name, "path": str(path), "duration": duration,
            "bitrate": bitrate, "size": path.stat().st_size,
            "format": "mp3", "status": status,
            "old": {"artist": artist, "title": old_title or title,
                    "album": ""},
            "proposal": {"artist": artist, "title": title, "album": "",
                         "artwork_url": "", "via": "iTunes"}
            if status not in ("unknown", "mix-skip") else None,
            "candidates": [], "note": ""}


def main():
    with tempfile.TemporaryDirectory() as tmp:
        # همان آهنگ، بیت‌ریت متفاوت: ۳۲۰ می‌ماند، ۱۲۸ حذف می‌شود
        hi = row(tmp, "Ebi - Setarehaye Sorbi.mp3", bitrate=320000)
        lo = row(tmp, "01 Setarehaye Sorbi (1).mp3", duration=306.5,
                 bitrate=128000)
        # نسخه‌ی لایو تکراریِ استودیو نیست
        live = row(tmp, "Ebi - Setarehaye Sorbi (Live).mp3",
                   title="Setarehaye Sorbi (Live)", duration=305.5)
        # نامطمئن با هویت یکسان هرگز حذف نمی‌شود
        unc = row(tmp, "maybe.mp3", status="uncertain", duration=305.2,
                  bitrate=64000)
        # مدت دور: آهنگ دیگری است
        far = row(tmp, "other.mp3", duration=320.0, bitrate=128000)
        rows = [hi, lo, live, unc, far]
        summary = engine.detect_duplicates(rows)
        assert summary == {"groups": 1, "delete_count": 1}, summary
        assert hi["duplicate"]["delete"] is False
        assert hi["duplicate"]["keep"] == hi["file"]
        assert lo["duplicate"]["delete"] is True
        assert lo["duplicate"]["keep"] == hi["file"]
        assert lo["duplicate"]["reason"] == "identity"
        for r in (live, unc, far):
            assert "duplicate" not in r, r
        print("identity + bitrate keep + live/uncertain safe OK")

        # ناشناخته: فقط هش دقیق
        same = b"identical-audio-bytes" * 100
        u1 = row(tmp, "unknown1.mp3", status="unknown", content=same)
        u2 = row(tmp, "unknown2.mp3", status="unknown", content=same)
        u3 = row(tmp, "unknown3.mp3", status="unknown",
                 content=b"different" * 100)
        summary = engine.detect_duplicates([u1, u2, u3])
        assert summary["delete_count"] == 1, summary
        assert u1["duplicate"]["reason"] == "hash"
        assert u1["duplicate"]["delete"] is False
        assert u2["duplicate"]["delete"] is True
        assert "duplicate" not in u3
        print("unknown exact-hash OK")

        # حذف = انتقال به بکاپ؛ بازگردانی برش می‌گرداند
        stages = []
        res = engine.delete_duplicate(
            tmp, lo, stage=lambda text, _r: stages.append(text))
        assert res["deleted"] == 1 and stages == ["حذف فایل تکراری"]
        assert not (Path(tmp) / lo["file"]).exists()
        assert (Path(tmp) / hi["file"]).exists()  # نگه‌داشته دست نخورد
        assert engine.has_backup(tmp)
        # اجرای دوباره (قطع وسط کار): انجام‌شده حساب می‌شود
        assert engine.delete_duplicate(tmp, lo)["already"] is True
        # نسخه‌ی نگه‌داشته هرگز حذف نمی‌شود
        try:
            engine.delete_duplicate(tmp, hi)
            raise AssertionError("keep copy must not be deletable")
        except ValueError:
            pass
        res = engine.restore_backup(tmp)
        assert res["duplicates_restored"] == 1, res
        assert (Path(tmp) / lo["file"]).exists()
        assert not engine.has_backup(tmp)
        print("delete to backup + restore OK")

        # پسوند نسخه در اسم فایلِ تمیزکردن تگ هم نسخه‌ی جدا حساب می‌شود
        studio = row(tmp, "Shohreh - Kalaghe.mp3", status="cleaned",
                     artist="Shohreh", title="Kalaghe Dom Siyah",
                     duration=240.0)
        piano = row(tmp, "Shohreh - Kalaghe (Piano Version).mp3",
                    status="cleaned", artist="Shohreh",
                    title="Kalaghe Dom Siyah", duration=240.5,
                    old_title="Kalaghe Dom Siyah (Piano Version)")
        summary = engine.detect_duplicates([studio, piano])
        assert summary["delete_count"] == 0, summary
        print("version suffix (piano) not duplicate OK")
    print("ALL DUPLICATE TESTS PASSED")


if __name__ == "__main__":
    main()
