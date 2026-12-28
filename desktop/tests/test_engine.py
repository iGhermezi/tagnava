# -*- coding: utf-8 -*-
"""تست واحد موتور روی فایل‌های صوتی مصنوعی (بدون شبکه)."""
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import engine  # noqa: E402

# شبکه در تست خاموش است
engine.fetch_lyrics = lambda *a, **k: "متن تست"
engine.fetch_cover = lambda url, **k: b"\xff\xd8\xff" + b"\x00" * 50


def make_audio(folder, name, codec_args):
    path = Path(folder) / name
    subprocess.run(
        ["ffmpeg", "-y", "-f", "lavfi", "-i",
         "sine=frequency=440:duration=3", *codec_args, str(path)],
        check=True, capture_output=True)
    return path


def main():
    tmp = Path(tempfile.mkdtemp(prefix="musicfixer_test_"))
    mp3 = make_audio(tmp, "song one.mp3", ["-codec:a", "libmp3lame"])
    flac = make_audio(tmp, "song two.flac", ["-codec:a", "flac"])
    m4a = make_audio(tmp, "song three.m4a", ["-codec:a", "aac"])
    misnamed = make_audio(tmp, "song four.mp3",
                          ["-codec:a", "aac", "-f", "mp4"])  # m4a با پسوند mp3

    # تگ اولیه‌ی کثیف
    for p, fmt in ((mp3, "mp3"), (flac, "flac"), (m4a, "m4a"),
                   (misnamed, "m4a")):
        engine._write_tags(p, fmt,
                           {"artist": "Old Artist GahMusic.com",
                            "title": "Old Title", "album": "GahMusic.com",
                            "year": "", "genre": "", "track": ""},
                           None, None, clear_missing=True)

    infos = {i["file"]: i for i in engine.scan_folder(tmp)}
    assert len(infos) == 4, infos
    assert infos["song four.mp3"]["misnamed"] is True
    assert infos["song four.mp3"]["format"] == "m4a"
    assert abs(infos["song one.mp3"]["duration"] - 3) < 0.5
    print("scan + sniff OK")

    # داوری
    cand = {"artist": "Ebi", "title": "Setarehaye Sorbi", "duration": 305}
    tier, _ = engine.judge("Ebi", "Setarehaye Sorbi", 304.8, cand)
    assert tier == "certain", tier
    tier, _ = engine.judge("Ebi", "Setarehaye Sorbi", 200, cand)
    assert tier is None
    tier, _ = engine.judge("Ebi", "Setarehaye Sorbi", 304.8,
                           {**cand, "title": "Setarehaye Sorbi (Live)"})
    assert tier == "uncertain", tier
    assert engine.is_mix("Remix Dor Dor.mp3", {}, 200)
    assert engine.is_mix("concert.mp3", {}, 20 * 60)
    assert not engine.is_mix("Ebi - Tolou Kon.mp3", {}, 240)
    print("judge + mix OK")

    # اعمال + بکاپ
    rows = []
    for name in infos:
        rows.append({"file": name, "path": str(tmp / name), "duration": 3,
                     "old": {"artist": "Old", "title": "Old (Piano Version)"},
                     "format": infos[name]["format"],
                     "proposal": {"artist": "New Artist",
                                  "title": "New Title", "album": "New Album",
                                  "year": "2020", "genre": "Pop",
                                  "track": "1",
                                  "artwork_url": "http://x/cover.jpg",
                                  "via": "iTunes"}})
    progress_calls, stage_calls = [], []
    res = engine.apply_rows(
        tmp, rows,
        progress=lambda i, total: progress_calls.append((i, total)),
        stage=lambda text, row: stage_calls.append((text, row["file"])))
    assert res["applied"] == 4 and not res["errors"], res
    assert progress_calls == [(1, 4), (2, 4), (3, 4), (4, 4)], progress_calls
    # هر آهنگ: بکاپ، کاور، متن، نوشتن تگ — به همین ترتیب
    assert [s for s, _ in stage_calls[:4]] == [
        "گرفتن بکاپ از تگ فعلی", "دانلود کاور آلبوم",
        "پیدا کردن متن آهنگ", "نوشتن تگ روی فایل"], stage_calls
    assert len(stage_calls) == 20, stage_calls  # + تغییر نام خودکار
    print("apply progress/stage callbacks OK")
    assert res["renamed"] == 4, res
    for row in rows:
        name = row["file"]
        info = engine.read_file_info(tmp / name)
        assert engine.unwrap(info["artist"]) == "New Artist", (name, info)
        assert engine.unwrap(info["title"]) == "New Title", (name, info)
        assert info["has_cover"] and info["has_lyrics"], (name, info)
    assert (tmp / engine.BACKUP_DIRNAME / "tags_backup.json").exists()
    print("apply + backup OK")

    # اسکن دوباره بعد از اعمال: درست‌شده، نه قطعی/نامطمئن/تمیزکردن
    class FakeSearcher:
        def itunes_candidates(self, artist, title):
            return [{"artist": "New Artist", "title": "New Title",
                     "album": "New Album", "year": "2020", "genre": "Pop",
                     "track": "1", "artwork_url": "http://x/cover.jpg",
                     "source_url": "", "duration": 3, "via": "iTunes"}]
        def musicbrainz_candidates(self, artist, title):
            return []
    for row in rows:
        info = engine.read_file_info(tmp / row["file"])
        # کاور واقعاً داخل فایل است
        assert engine._extract_cover(tmp / row["file"], info["format"])
        again = engine.match_row(info, FakeSearcher())
        assert again["status"] == "done", (row["file"], again)
    print("rescan after apply -> done + cover embedded OK")

    # بازگردانی
    res = engine.restore_backup(tmp)
    assert res["restored"] == 4 and not res["errors"], res
    for row in rows:
        name = row["file"]
        info = engine.read_file_info(tmp / name)
        assert "Old Artist" in engine.unwrap(info["artist"]), (name, info)
        assert not info["has_cover"] and not info["has_lyrics"], (name, info)
    print("restore OK")

    # تغییر نام خودکار در اعمال انجام شده (لاتین + پسوند نسخه)
    names = sorted(p.name for p in tmp.iterdir() if p.is_file())
    assert "New Artist - New Title (Piano Version).mp3" in names, names
    assert any(n.endswith(".m4a") for n in names), names
    # تغییر نام دستی بعدش چیزی برای عوض‌کردن ندارد
    res = engine.rename_rows(tmp, rows)
    assert res["renamed"] == 0 and not res["errors"], res
    print("rename OK:", names)
    print("ALL TESTS PASSED")


if __name__ == "__main__":
    main()
